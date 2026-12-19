![VoiceDrop — Paste your voice.](docs/assets/share.jpg)

# VoiceDrop

**Paste your voice.** A free, open-source menu bar app for macOS. Hold <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>Space</kbd>, speak, then release. An M4A lands in your draft, ready to send. No waiting for dictation. No transcript to correct.

[Website](https://tech-local.github.io/voicedrop/) · [Privacy](SECURITY.md) · [Report an issue](https://github.com/tech-local/voicedrop/issues)

## Try it

You’ll need macOS 14 Sonoma or newer on Apple silicon or Intel. For now, build the app locally with Xcode installed.

```sh
git clone https://github.com/tech-local/voicedrop.git
cd voicedrop
mac/build.sh
open mac/build/VoiceDrop.app
```

1. Choose a shortcut and grant microphone access. Accessibility is optional. Without it, paste the file yourself with <kbd>⌘</kbd> + <kbd>V</kbd>.
2. Focus a draft that accepts pasted audio files. Hold the shortcut and wait for the meter to move, especially with Bluetooth headphones.
3. Speak, then release all the keys. Review your note before sending. Press <kbd>Esc</kbd> while recording to cancel.

Your existing Fn dictation shortcut stays available. If the default shortcut is taken, VoiceDrop tries an alternative. The waveform menu shows the active keys and lets you change them, recover the last recording or open at login.

<img src=".github/setup.png" width="546" alt="VoiceDrop setup window with the shortcut, microphone, accessibility and paste controls">

## What gets pasted?

A file, with the sound intact. If you switch apps, the destination changes, or you keep holding modifier keys, VoiceDrop falls back to manual paste. It never presses Send. Your receiving app decides how to handle the attachment and may upload it before you send.

We’ve tested a voice note in the Codex desktop app with an audio-capable model. T3 Code accepted a file in a draft, but that doesn’t guarantee its provider sends the audio to the model. Try [these three notes](docs/assets/three-notes.m4a) and ask which way the pitch goes.

## On your Mac

- VoiceDrop uses the system input, records locally and makes no network requests.
- Each clip replaces the current clipboard. VoiceDrop does not read the previous contents.
- Recordings are mono AAC at 24 kHz, up to 15 minutes. At the limit the file is copied for manual paste.
- Clips over seven days old are moved to the Bin on launch and after new recordings. Use **Show Recordings in Finder** to keep a copy elsewhere.

## Development

```sh
mac/test.sh --ui
mac/build.sh
packaging/build-dmg.sh --test
```

[Native build and signing](mac/README.md) · [DMG layout and validation](packaging/README.md) · [Security](SECURITY.md) · [Operations](OPERATIONS.md)

Built in South Africa by [Tech Local](https://techlocal.co.za/). [MIT licence](LICENSE).
