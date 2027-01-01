# VoiceDrop release checks

Tech Local maintains this public project. The app has no Tech Local server or account. Optional transcription uses each person’s own ElevenLabs key. Keep all signing material outside the repository. A GitHub Pages deployment runs from the `docs/` directory on the default branch. The site has no account service, tracking pixel, analytics or visitor error collector.

## Checks for a change

- Run `mac/test.sh --ui`, `mac/build.sh`, `packaging/build-dmg.sh --test`, and `node scripts/check-site.mjs`. See [native signing](mac/README.md) for signing and notarisation. Confirm the app is universal, the expected Team ID is in the signature and the downloaded DMG passes `scripts/assess-release.sh`.
- Inspect [GitHub Pages deployments](https://github.com/tech-local/voicedrop/deployments) and run `python3 scripts/check-live.py` from the matching commit. For a custom hostname, supply the HTTPS URL with its base path as an argument. The read-only probe compares the document, static assets and MIME types, with no cookies, keys or uploads.
- Try the live demo with pointer, touch, keyboard and reduced motion, test the mode sequence, manual selection, video and focus return and ensure every CTA reaches its advertised destination. Check the signed download in a clean environment. A page returning HTTP 200 by itself does not prove that a file can be installed.
- Check the operating system’s privacy prompts, an occupied shortcut, a cold Bluetooth mic, release with modifiers held, switching drafts, manual paste and cancellation. Check a fresh Fn setup and an upgrade with the previous default. For Fn, also check a tap, a quick Fn–Delete and Fn–arrow, another key during a recording and Esc. Check that History shows the recording and its transcript. With transcription on, check a text app, an AI app and a dropped connection. A host may upload a file before its user presses Send. Keep live tests synthetic and non-sensitive.
- In the offline fixture, cycle all three modes with Control and click the icon. Check the temporary label and hover separately. Cover early taps, empty transcripts, app and model isolation across thinking levels, and the unknown picker fallback. Confirm that stopping transcription keeps the audio and cancelling a recording discards it. Verify a voice-only take starts no network connection. Check that topic names keep paired files together and delayed transcripts respect newer clipboard entries.
- The public issue tracker and private security reports are the support routes. Attach only the version, macOS version, app name, selected shortcut, permission state and non-sensitive reproduction. Do not attach recordings, private text or clipboard data.

## Responding to failures

For a failed site, first compare the serving commit with the expected release. Revert only the faulty site commit, redeploy and compare live files again. For signing failure, retain the last trusted version or link to the source instructions. Never publish a local build as a trusted replacement. If a binary is suspect, remove its download link, quarantine the affected release and investigate via private reporting.

GitHub supplies build events and deployment history. The independent probe is operator-run. No recurring alert service, analytics subscription or remote crash capture is active. Hardware, signing membership and domain renewal are separate from hosting. Use an approved monitoring destination before introducing recurring checks or outbound alerts.
