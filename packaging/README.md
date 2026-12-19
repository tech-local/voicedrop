# macOS disk image

Use macOS with Apple’s command-line tools and Python 3.11+ with `venv` and `pip`. Set `PYTHON` to select another interpreter. A temporary environment installs the two hash-pinned build dependencies from PyPI. An offline build can use `PIP_NO_INDEX=1` and `PIP_FIND_LINKS` pointing at a local wheel directory.

Run from the repository root. Substitute the signed app, a new output path and the exact `CFBundleShortVersionString`.

```sh
packaging/build-dmg.sh --test
packaging/build-dmg.sh build/Example.app dist/Example-1.0.0.dmg 1.0.0
packaging/verify-dmg.sh build/Example.app dist/Example-1.0.0.dmg 1.0.0
```

The builder renders 1× and 2× artwork off screen and writes Finder’s icon positions into the image. It preserves the app’s binaries and internal symlinks while omitting source filesystem metadata. The two visible items are the app and an `/Applications` symlink.

Before creating the output, the builder remounts the compressed HFS+ image read-only and checks its checksum, layout, artwork, link, app contents and code signature. The independent verifier repeats those checks. Neither command opens Finder or launches the app.

Use an ad hoc signature only for local testing. For distribution, sign, notarise and staple the app first. Notarise and staple the resulting DMG separately. The release script also supports an optional container signature with a local Developer ID identity. The packaging checks do not establish Developer ID trust or notarisation.
