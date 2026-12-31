# VoiceDrop

- Keep the app local by default. Transcription is the only network feature. It stays off until the user adds their own ElevenLabs key, and the setup window must say where audio goes. Never bundle a key, read one from another tool or log one. A failed transcription must still leave the recording on the clipboard.
- Recording starts on a deliberate shortcut press and ends on release, interruption or timeout. Preserve Esc cancellation, copy-only mode, stable focus checks, clash handling and VoiceOver. Never send a message or read the draft.
- Test native changes with `mac/test.sh --ui` and `mac/build.sh`. The fixture uses fake audio input and an isolated pasteboard, with no network or key. Use only synthetic speech for a live transcription check. Keep manual tests in the offline receiver. Do not capture other apps, user audio or clipboard content in test artefacts.
- Run `packaging/build-dmg.sh --test` for installer changes. Mounted images must be read-only during verification. Keep credentials, private keys and notarisation receipts outside the repository.
- Build locally without credentials. The public download needs a verified Tech Local Developer ID app, Apple notarisation, tickets on both the app and the image, and a clean Gatekeeper assessment. See `mac/README.md`.
- `docs/` is the public site served from this directory on main. Never stage private notes there. Preserve relative links for project hosting. Use `node scripts/check-site.mjs` and inspect the interactive pad, audio playback, keyboard focus and responsive layout. Compare a live deployment with `python3 scripts/check-live.py`.
- The site demo has no microphone or clipboard access. Use its original synthetic audio and locally hosted assets. Review reduced motion and loading failures.
