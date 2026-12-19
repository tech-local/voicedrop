"""Create a Finder-ready disk image, then remount and check it before publishing it locally."""

import argparse
import hashlib
import os
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

from ds_store import DSStore
from mac_alias import Alias

WIDTH, HEIGHT = 640, 358
ICON_X, ICON_Y, ICON_SIZE = 150, 222, 112
BACKGROUND = Path(".background/install.tiff")
HDIUTIL = "/usr/bin/hdiutil"


def run(*args):
    result = subprocess.run(args, capture_output=True, stdin=subprocess.DEVNULL)
    if result.returncode:
        message = (result.stderr or result.stdout).decode(errors="replace").strip()
        raise RuntimeError(f"{Path(args[0]).name} failed ({result.returncode})\n{message}")
    return result.stdout


def validate(app, image, version):
    if not app.is_dir() or app.suffix != ".app" or app.name.startswith("."):
        raise ValueError("Expected a visible .app bundle")
    if ":" in app.name or any(ord(c) < 32 for c in app.name):
        raise ValueError("Invalid app name")
    if image.suffix != ".dmg" or image.resolve().is_relative_to(app.resolve()):
        raise ValueError("Output must be a .dmg outside the app bundle")
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    valid_version = re.fullmatch(r"[0-9]+(?:\.[0-9]+){0,2}", version)
    if not valid_version or info.get("CFBundleShortVersionString") != version:
        raise ValueError("Expected the app's CFBundleShortVersionString as its version")
    return info


def manifest(app):
    """Compare every bundle entry including embedded framework links and execute bits."""
    entries = {}
    for path in app.rglob("*"):
        key = str(path.relative_to(app))
        if path.is_symlink():
            target = path.readlink()
            if target.is_absolute() or not path.resolve().is_relative_to(app):
                raise ValueError(f"External app symlink: {key}")
            entries[key] = ("link", str(target))
        elif path.is_dir():
            entries[key] = ("dir",)
        elif path.is_file():
            with path.open("rb") as file:
                digest = hashlib.file_digest(file, "sha256").digest()
            entries[key] = (digest, path.stat().st_mode & 0o111)
        else:
            raise ValueError(f"Unsupported bundle entry: {key}")
    return entries


def layout(app_name, alias):
    return {
        (".", "vSrn"): (b"long", 1),
        (".", "icvl"): (b"type", b"icnv"),
        (".", "bwsp"): {
            "WindowBounds": f"{{{{120, 120}}, {{{WIDTH}, {HEIGHT}}}}}",
            "ShowToolbar": False, "ShowSidebar": False, "ContainerShowSidebar": False,
            "ShowStatusBar": False, "ShowTabView": False, "ShowPathbar": False,
            "PreviewPaneVisibility": False, "SidebarWidth": 0,
        },
        (".", "icvp"): {
            "viewOptionsVersion": 1, "arrangeBy": "none", "labelOnBottom": True,
            "backgroundType": 2, "backgroundImageAlias": alias,
            "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
            "iconSize": float(ICON_SIZE), "textSize": 14.0,
            "showIconPreview": False, "showItemInfo": False,
            "scrollPositionX": 0.0, "scrollPositionY": 0.0,
            "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0,
        },
        (app_name, "Iloc"): (ICON_X, ICON_Y),
        ("Applications", "Iloc"): (WIDTH - ICON_X, ICON_Y),
    }


def finder_settings(root, app, volume):
    alias = Alias.for_file(str(root / BACKGROUND))
    if alias.volume.name.decode() != volume:
        raise ValueError("Unexpected disk image volume name")
    # Keep the real HFS+ volume/file IDs but never include the private build directory.
    alias.volume.posix_path = f"/Volumes/{volume}"
    return layout(app.name, alias.to_bytes())


@contextmanager
def mounted(image, root, *, readonly):
    # Only ever detach our unique mount point. A user may have another image
    # with the same public volume name mounted at /Volumes.
    if root.exists():
        raise FileExistsError(f"Mount point already exists: {root}")
    options = ["-readonly"] if readonly else []
    try:
        run(HDIUTIL, "attach", "-nobrowse", "-noautoopen", "-mountpoint", root, *options, image)
        if not root.is_mount() or bool(os.statvfs(root).f_flag & os.ST_RDONLY) != readonly:
            raise ValueError("Unexpected disk image mount or access mode")
        yield
    finally:
        for delay in (0, 1, 2, 4):
            if not root.is_mount():
                break
            time.sleep(delay)
            try:
                run(HDIUTIL, "detach", root)
                break
            except RuntimeError:
                if delay == 4:
                    raise


def volume_icon(app, info):
    filename = info.get("CFBundleIconFile")
    if not filename:
        return None
    if Path(filename).name != filename:
        raise ValueError("Expected a bundle icon filename")
    icon = app / "Contents/Resources" / filename
    return icon if icon.suffix == ".icns" else icon.with_suffix(".icns")


def artwork(name, destination):
    run("/usr/bin/xcrun", "swift", Path(__file__).with_name("background.swift"),
        name, str(WIDTH), str(HEIGHT), str(ICON_Y), destination)


def create(app, image, volume, icon, root):
    raw = root.parent / "writable.dmg"
    background = root.parent / "install.tiff"
    artwork(app.stem, background)

    size = sum(path.lstat().st_size + 4096 for path in app.rglob("*"))
    run(HDIUTIL, "create", "-volname", volume, "-fs", "HFS+", "-layout", "NONE",
        "-size", f"{32 + size // 1048576}m", "-nospotlight", raw)
    with mounted(raw, root, readonly=False):
        run("/usr/bin/ditto", "--norsrc", "--noextattr", "--noacl", app, root / app.name)
        (root / "Applications").symlink_to("/Applications")
        (root / BACKGROUND).parent.mkdir()
        shutil.copyfile(background, root / BACKGROUND)
        if icon:
            shutil.copyfile(icon, root / ".VolumeIcon.icns")
            run("/usr/bin/SetFile", "-a", "C", root)
        with DSStore.open(str(root / ".DS_Store"), "w+") as store:
            for (name, code), value in finder_settings(root, app, volume).items():
                store[name][code] = value
    run(HDIUTIL, "convert", raw, "-format", "UDZO", "-o", image)


def verify(app, image, volume, icon, root):
    run(HDIUTIL, "verify", image)
    if plistlib.loads(run(HDIUTIL, "imageinfo", "-plist", image))["Format"] != "UDZO":
        raise ValueError("Expected a compressed read-only UDZO disk image")
    with mounted(image, root, readonly=True):
        visible = {p.name for p in root.iterdir() if not p.name.startswith(".")}
        if visible != {app.name, "Applications"} or os.readlink(root / "Applications") != "/Applications":
            raise ValueError("Expected only the app and Applications link")
        copy = root / app.name
        if copy.is_symlink() or manifest(copy) != manifest(app):
            raise ValueError("Bundle contents differ from the source app")
        run("/usr/bin/codesign", "--verify", "--deep", "--strict", copy)
        if icon:
            if run("/usr/bin/GetFileInfo", "-aC", root).strip() != b"1":
                raise ValueError("Volume icon is disabled")
            if (root / ".VolumeIcon.icns").read_bytes() != icon.read_bytes():
                raise ValueError("Volume icon differs from the app icon")
        artwork("--verify", root / BACKGROUND)
        with DSStore.open(str(root / ".DS_Store"), "r") as store:
            for (name, code), value in finder_settings(root, app, volume).items():
                if store[name][code] != value:
                    raise ValueError(f"Finder setting mismatch: {name} {code}")


def package(app, image, version, verify_only=False):
    app, image = app.resolve(), image.absolute()
    info = validate(app, image, version)
    volume = f"{app.stem} {version}"
    icon = volume_icon(app, info)
    if not verify_only and (image.exists() or image.is_symlink()):
        raise FileExistsError(f"Choose a new output path: {image}")
    # Synced build folders may put FinderInfo on the source. Check the signature
    # here, then strictly verify the metadata-clean, byte-matched app on the DMG.
    run("/usr/bin/codesign", "--verify", "--deep", app)
    manifest(app)
    if not verify_only:
        image.parent.mkdir(parents=True, exist_ok=True)
    parent = None if verify_only else image.parent
    stage = Path(tempfile.mkdtemp(prefix=".build-dmg-", dir=parent)).resolve()
    root, pending = stage / "mount", stage / "result.dmg"
    try:
        if not verify_only:
            create(app, pending, volume, icon, root)
        verify(app, image if verify_only else pending, volume, icon, root)
        if not verify_only:
            os.link(pending, image)  # Publish only a verified DMG. Do not replace another release.
        print(f"Verified {image.name}: {volume}, Finder layout, /Applications, bundle and signature")
    finally:
        if root.is_mount():
            print(f"Detach failed. Preserved mounted staging directory: {stage}", file=sys.stderr)
        else:
            shutil.rmtree(stage)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true", help="check an existing image read-only")
    parser.add_argument("app", type=Path)
    parser.add_argument("image", type=Path)
    parser.add_argument("version")
    args = parser.parse_args()
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    try:
        package(args.app, args.image, args.version, args.verify)
    except (OSError, ValueError, RuntimeError, KeyError, plistlib.InvalidFileException) as error:
        sys.exit(f"DMG error: {error}")
