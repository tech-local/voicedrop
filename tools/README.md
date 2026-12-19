# Website assets

The site is static. No 3D software, deployment secrets, JavaScript build tools or external fonts are needed to serve it. All render steps are optional.

- `scripts/icons.sh` creates the favicon and app icons from the Swift icon renderer. It requires ImageMagick and macOS.
- `python3 tools/chime.py` uses the macOS audio converter to generate the three ascending notes and their amplitude envelope.
- `python3 tools/studio.py` renders six physical key positions in Blender Cycles. Run `python3 tools/pack.py` to create the web assets, including the screen projection. For development use a separate virtual environment with Python 3.13, bpy 5.3.1, Pillow 13, fonttools and Brotli. The intermediate typeface never ships. Run `xcrun swift tools/share.swift` afterwards to recreate the social preview.
- `node scripts/check-site.mjs` validates local files and core page invariants. Serve with `python3 -m http.server 50827 --bind 127.0.0.1 --directory docs` to test on a Mac.

Geist variable is bundled from @fontsource-variable/geist. Interface icons come from Lucide and the brand icons from Simple Icons. See the respective licences in `docs/licences`. Brand marks belong to their owners. The keyboard is an original demonstration of the shortcut, not a physical product.
