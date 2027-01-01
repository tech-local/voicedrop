![VoiceDrop — Paste your voice.](docs/assets/share.jpg)

# VoiceDrop

**Paste your voice.** A free, open-source menu bar app for macOS. Hold <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>Space</kbd>, speak, then release. An M4A lands in your draft, ready to send. No waiting for dictation. No transcript to correct.

[Download for Mac](https://github.com/tech-local/voicedrop/releases/latest/download/VoiceDrop.dmg) · [Website](https://voicedrop.cool/) · [Privacy](SECURITY.md) · [Report an issue](https://github.com/tech-local/voicedrop/issues)

## Try it

[Download VoiceDrop.dmg](https://github.com/tech-local/voicedrop/releases/latest/download/VoiceDrop.dmg), open it and drag VoiceDrop to Applications. Launch it from there. Requires macOS 14 Sonoma or newer on Apple silicon or Intel. The app is signed by Tech Local and notarised by Apple. [Release notes and checksum](https://github.com/tech-local/voicedrop/releases/tag/v1.2.1).

1. Choose a shortcut and grant microphone access. Accessibility is optional. Without it, paste the file yourself with <kbd>⌘</kbd> + <kbd>V</kbd>.
2. Focus a draft that accepts pasted audio files. Hold the shortcut and wait for the meter to move, especially with Bluetooth headphones.
3. Speak, then release all the keys. Review your note before sending. Press <kbd>Esc</kbd> while recording to cancel. Nothing else discards a recording.

Your existing Fn dictation shortcut stays available. To use Fn for VoiceDrop instead, choose it in the setup window, allow Accessibility and turn it off in your other dictation app. If the default shortcut is taken, VoiceDrop tries an alternative. The waveform menu shows the active keys and lets you change them, open your history or open at login.

<img src=".github/setup.png" width="546" alt="VoiceDrop setup window with the shortcut, microphone, accessibility, transcription and paste controls">

## What gets pasted?

By default you get an audio file, with the sound intact. If you switch apps, the destination changes, or you keep holding modifier keys, VoiceDrop falls back to manual paste. It never presses Send. Your receiving app decides how to handle the attachment and may upload it before you send.

We’ve tested a voice note in the Codex desktop app with an audio-capable model. T3 Code accepted a file in a draft, but that doesn’t guarantee its provider sends the audio to the model. Try [these three notes](docs/assets/three-notes.m4a) and ask which way the pitch goes.

## Optional transcription

Transcription is off until you turn it on. Choose **Transcription** in the setup window and add your own [ElevenLabs](https://elevenlabs.io/) API key. The key stays in your keychain. ElevenLabs may charge your account.

With transcription enabled, hover over the icon on the right of the meter to see your current mode. Click it to switch. If Fn is your recording shortcut, you can also **hold Fn and tap Control** once the meter appears. Each tap shows the selected mode for a second. Keep holding Fn until you’re ready to paste.

<img src=".github/mode-switch.png" width="380" alt="Control briefly reveals Voice + text beside its icon">

<img src=".github/meter.png" width="396" alt="The Voice only icon expands on hover to show Control or click">

| Mode | What lands in the draft |
| --- | --- |
| Voice only | The original M4A |
| Voice + text | Two attachments, an M4A and its matching TXT file |
| Text only | Plain text, ready to edit |

VoiceDrop starts with **Voice only** when it recognises GPT-6.3 Astra in Codex or ChatGPT. It starts with **Text only** in other apps, including T3 Code and OpenCode, even when the same model is selected. When the picker is unavailable or ambiguous, text is the fallback and any change applies to that recording alone. With transcription off, every recording is voice only.

**Paste Modes…** in the waveform menu shows the last detected combination and the automatic defaults. A change during recording is remembered for that app and model across thinking levels. Choose **Auto** to remove one override or **Reset All** to clear them all, including older app choices. Recognition needs Accessibility and a supported model picker next to the focused editor. Some clients and layouts hide the model.

<img src=".github/modes.png" width="520" alt="Paste Modes with a saved Voice + text choice for GPT-6.3 Astra in Codex">

If a recording starts and stays in Voice only, VoiceDrop sends no audio to ElevenLabs. Text modes can stream audio while you speak. Switching back to Voice only stops the stream, but audio already sent can’t be recalled. Choosing text after starting in Voice only sends the finished clip on release. If no words are heard, VoiceDrop keeps the audio. In Voice + text it still pastes the recording if the destination is safe. Your saved choice stays the same for the next take.

Esc during a recording discards it. Esc while a transcript is pending cancels the text and leaves the finished audio in History.

<img src=".github/recording-cancelled.png" width="213" alt="Recording cancelled"> <img src=".github/transcription-cancelled.png" width="266" alt="Text cancelled, audio saved">

**Edit Dictionary…** opens a list of names and terms, one per line. The newest 100 are sent as spelling hints. The transcript also asks AI agents that can edit files on your Mac to add names it got wrong.

## On your Mac

- VoiceDrop uses the system input and records locally. It makes no network requests unless you turn on transcription.
- VoiceDrop writes ordinary file references or plain text to the local clipboard. Clipboard managers can retain them according to their settings. A delayed transcript won’t replace a newer copy.
- **Name Files by Topic** puts a short description first, so a clip is easier to find in clipboard history. On macOS 26 or newer, VoiceDrop uses installed speech resources and, when available, Apple’s on-device language model while you speak. It requests a title in your Mac’s language and can use words from an available transcript. It never waits for a title before pasting. If it has too little information, it keeps the date-based name.
- Topics can be visible to other apps. Turn off **Name Files by Topic** in the waveform menu for date-based names on future recordings.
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
