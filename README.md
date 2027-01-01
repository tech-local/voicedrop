[![VoiceDrop — Paste your voice. Hold Fn. Speak. Release to paste.](docs/assets/share.jpg)](https://voicedrop.cool/)

# VoiceDrop for Mac

Hold <kbd>Fn</kbd> while you talk. Let go and your voice note lands in the draft. Your tone, your timing, your accent. No waiting for dictation.

[**Download for Mac**](https://github.com/tech-local/voicedrop/releases/latest/download/VoiceDrop.dmg) · [Watch the 13-second demo](https://voicedrop.cool/assets/voicedrop-demo.mp4) · [Try the modes](https://voicedrop.cool/#modes) · [Privacy](SECURITY.md)

Free and open source. macOS 14 or newer, Apple silicon and Intel. Signed by Tech Local and notarised by Apple. [Release notes and checksum](https://github.com/tech-local/voicedrop/releases/tag/v1.2.2).

## Your first voice note

1. Open the DMG, drag VoiceDrop to Applications and launch it. Allow Microphone to record and Accessibility for Fn and automatic paste.
2. In **System Settings → Keyboard**, set **Press 🌐 key to** to **Do Nothing**. If another app already uses Fn, choose another shortcut in VoiceDrop. The waveform menu shows which shortcut is active.
3. Click a draft that accepts audio files. Hold <kbd>Fn</kbd>, wait for the meter to move and speak. Release to paste. Review your draft and send it when you’re ready.

New installs start with Fn. While you set it up, VoiceDrop offers an available shortcut, usually <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>Space</kbd>. Without Accessibility you can use that shortcut and paste manually with <kbd>⌘</kbd> + <kbd>V</kbd>. Updates preserve your existing shortcut.

<details>
<summary>See setup on a new Mac</summary>

<img src=".github/setup.png" width="546" alt="VoiceDrop setup showing Fn, the active fallback shortcut, microphone and Accessibility permissions, and Globe key settings">

</details>

## What gets pasted?

By default you get the original M4A recording. We’ve tested voice notes with GPT-6.3 Astra in Codex. An app can accept a file without forwarding the sound to its model.

If you switch drafts or keep holding other keys, VoiceDrop can leave the clip on your clipboard for manual paste. It never presses Send. The receiving app may upload an attachment as soon as it’s pasted.

## Optional transcription

Transcription is off until you turn it on. Choose **Transcription** in the setup window and add your own [ElevenLabs](https://elevenlabs.io/) API key. The key stays in your keychain. ElevenLabs may charge your account.

**Hold Fn and tap Control** to cycle modes. Each tap shows the selected name for a second. You can also hover over the icon to see the mode or click to change it.

<img src=".github/mode-switch.png" width="380" alt="Control briefly reveals Voice + text beside its icon">

<img src=".github/meter.png" width="396" alt="The Voice only icon expands on hover to show Control or click">

| Mode | What lands in the draft |
| --- | --- |
| Voice only | The original M4A |
| Voice + text | Two attachments, an M4A and its matching TXT file |
| Text only | Plain text, ready to edit |

With transcription enabled, VoiceDrop picks **Voice only** when it recognises GPT-6.3 Astra in Codex or ChatGPT. It starts with **Text only** in other apps, including T3 Code and OpenCode, even when the same model is selected. When the picker is unavailable or ambiguous, text is the fallback and any change applies to that recording alone. With transcription off, every recording is voice only.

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

[Native build and signing](mac/README.md) · [DMG layout and validation](packaging/README.md) · [Security](SECURITY.md) · [Operations](OPERATIONS.md) · [Report an issue](https://github.com/tech-local/voicedrop/issues)

Built in South Africa by [Tech Local](https://techlocal.co.za/). [MIT licence](LICENSE).
