![VoiceDrop — Paste your voice.](docs/assets/share.jpg)

# VoiceDrop

**Paste your voice.** A free, open-source menu bar app for macOS. Hold <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>Space</kbd>, speak, then release. An M4A lands in your draft, ready to send. No waiting for dictation. No transcript to correct.

[Download for Mac](https://github.com/tech-local/voicedrop/releases/latest/download/VoiceDrop.dmg) · [Website](https://voicedrop.cool/) · [Privacy](SECURITY.md) · [Report an issue](https://github.com/tech-local/voicedrop/issues)

## Try it

[Download VoiceDrop.dmg](https://github.com/tech-local/voicedrop/releases/latest/download/VoiceDrop.dmg), open it and drag VoiceDrop to Applications. Launch it from there. Requires macOS 14 Sonoma or newer on Apple silicon or Intel. The app is signed by Tech Local and notarised by Apple. [Release notes and checksum](https://github.com/tech-local/voicedrop/releases/tag/v1.1.1).

1. Choose a shortcut and grant microphone access. Accessibility is optional. Without it, paste the file yourself with <kbd>⌘</kbd> + <kbd>V</kbd>.
2. Focus a draft that accepts pasted audio files. Hold the shortcut and wait for the meter to move, especially with Bluetooth headphones.
3. Speak, then release all the keys. Review your note before sending. Press <kbd>Esc</kbd> while recording to cancel. Nothing else discards a recording.

Your existing Fn dictation shortcut stays available. To use Fn for VoiceDrop instead, choose it in the setup window, allow Accessibility and turn it off in your other dictation app. If the default shortcut is taken, VoiceDrop tries an alternative. The waveform menu shows the active keys and lets you change them, open your history or open at login.

<img src=".github/setup.png" width="546" alt="VoiceDrop setup window with the shortcut, microphone, accessibility, transcription and paste controls">

## What gets pasted?

A file, with the sound intact. If you switch apps, the destination changes, or you keep holding modifier keys, VoiceDrop falls back to manual paste. It never presses Send. Your receiving app decides how to handle the attachment and may upload it before you send.

We’ve tested a voice note in the Codex desktop app with an audio-capable model. T3 Code accepted a file in a draft, but that doesn’t guarantee its provider sends the audio to the model. Try [these three notes](docs/assets/three-notes.m4a) and ask which way the pitch goes.

## Optional transcription

Transcription is off until you turn it on. Choose **Transcription** in the setup window and add your own [ElevenLabs](https://elevenlabs.io/) API key. The key stays in your keychain. ElevenLabs may charge your account.

While you hold the shortcut, your audio goes to ElevenLabs as you speak. On release, VoiceDrop pastes plain text. In AI apps such as Codex and Claude it pastes two files, the recording and a transcript. The transcript asks the model to use the recording first if it can listen. To change this for the app in front, use **Attach Recording in…** in the waveform menu. If transcription fails, VoiceDrop still copies the recording.

**Edit Dictionary…** opens a list of names and terms, one per line. The newest 100 are sent as spelling hints. The transcript also asks AI agents that can edit files on your Mac to add names it got wrong.

## On your Mac

- VoiceDrop uses the system input and records locally. It makes no network requests unless you turn on transcription.
- Each clip replaces the current clipboard. VoiceDrop does not read the previous contents.
- Recordings are mono AAC at 24 kHz, up to 15 minutes. At the limit the file is copied for manual paste.
- **History** in the waveform menu lists your recordings and transcripts by day, so you can copy them again.
- Clips and transcripts over 30 days old are moved to the Bin on launch and after new recordings. Use **Show Recordings in Finder** to keep a copy elsewhere.

## Development

To build from source on a Mac with Xcode installed, run the following commands.

```sh
git clone https://github.com/tech-local/voicedrop.git
cd voicedrop
mac/build.sh
open mac/build/VoiceDrop.app
```

To check the app, site and packaging, run the tests from the repository root.

```sh
mac/test.sh --ui
node scripts/check-site.mjs
packaging/build-dmg.sh --test
```

[Native build and signing](mac/README.md) · [DMG layout and validation](packaging/README.md) · [Security](SECURITY.md) · [Operations](OPERATIONS.md)

Built in South Africa by [Tech Local](https://techlocal.co.za/). [MIT licence](LICENSE).
