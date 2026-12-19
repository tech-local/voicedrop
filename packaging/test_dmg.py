"""Regression tests for release metadata. No GUI, signing or disk access beyond temp files."""

import os
import plistlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import dmg


class PackagingTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.app = self.root / "Example.app"
        self.out = self.root / "Example.dmg"
        (self.app / "Contents").mkdir(parents=True)
        (self.app / "Contents/Info.plist").write_bytes(
            plistlib.dumps({"CFBundleShortVersionString": "1.2.3"})
        )

    def test_version_must_match_the_bundle(self):
        dmg.validate(self.app, self.out, "1.2.3")
        with self.assertRaisesRegex(ValueError, "version"):
            dmg.validate(self.app, self.out, "1.2.4")

    def test_output_must_be_an_external_disk_image(self):
        for target in (self.app / "nested.dmg", self.root / "out.zip"):
            with self.subTest(target=target), self.assertRaises(ValueError):
                dmg.validate(self.app, target, "1.2.3")

    def test_existing_output_is_preserved(self):
        self.out.write_bytes(b"release")
        with self.assertRaises(FileExistsError):
            dmg.package(self.app, self.out, "1.2.3")
        self.assertEqual(self.out.read_bytes(), b"release")

    def test_failed_verification_cleans_stage_and_publishes_nothing(self):
        def stage_image(_app, image, *_):
            image.write_bytes(b"unverified")

        with (
            patch.object(dmg, "run"),
            patch.object(dmg, "create", side_effect=stage_image),
            patch.object(dmg, "verify", side_effect=ValueError("damaged")),
            self.assertRaisesRegex(ValueError, "damaged"),
        ):
            dmg.package(self.app, self.out, "1.2.3")
        self.assertEqual(list(self.root.iterdir()), [self.app])

    def test_alias_keeps_volume_identity_without_build_path(self):
        with patch.object(dmg.Alias, "for_file") as factory:
            alias = factory.return_value
            alias.volume.name = b"Example 1.2.3"
            alias.volume.posix_path = str(self.root)
            dmg.finder_settings(self.root, self.app, "Example 1.2.3")
            self.assertEqual(alias.volume.posix_path, "/Volumes/Example 1.2.3")

    def test_finder_layout(self):
        for name in ("Example.app", "Another App.app"):
            layout = dmg.layout(name, b"alias")
            view = layout[".", "icvp"]
            self.assertEqual(view["backgroundImageAlias"], b"alias")
            self.assertEqual(view["backgroundType"], 2)
            self.assertEqual(view["arrangeBy"], "none")
            self.assertEqual(layout[".", "icvl"], (b"type", b"icnv"))
            self.assertFalse(layout[".", "bwsp"]["ShowToolbar"])
            (x, y), (x2, y2) = layout[name, "Iloc"], layout["Applications", "Iloc"]
            self.assertEqual(y, y2)
            self.assertGreater(x2 - x, view["iconSize"] * 2)
            self.assertEqual(x + x2, dmg.WIDTH)

    def test_integrity_covers_content_modes_and_symlinks(self):
        file = self.app / "Contents/Example"
        file.write_text("abc")
        a = dmg.manifest(self.app)
        file.write_text("xyz")
        b = dmg.manifest(self.app)
        self.assertNotEqual(a, b)
        file.chmod(0o755)
        self.assertNotEqual(b, dmg.manifest(self.app))
        link = self.app / "Example"
        os.symlink("Contents/Example", link)
        self.assertEqual(dmg.manifest(self.app)["Example"], ("link", "Contents/Example"))
        link.unlink()
        os.symlink("/Applications", link)
        with self.assertRaisesRegex(ValueError, "symlink"):
            dmg.manifest(self.app)


if __name__ == "__main__":
    unittest.main()
