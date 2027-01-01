# Security and privacy

VoiceDrop records the current Mac microphone only during the shortcut. By default it keeps the audio on the Mac, writes a file URL to the clipboard and can ask the focused application to paste it. It uploads audio only if you turn on transcription. It does not send messages, read your draft, collect analytics or implement remote controls.

Microphone access is required. Accessibility is optional. With automatic paste enabled, VoiceDrop uses Accessibility to compare focused elements and posts Command–V to the destination process. For recognised clients, VoiceDrop can also check the nearby model selector and store an app identifier, a known model name and your paste mode in local preferences. It never reads the contents of the editor. macOS grants broader privileges than these operations. You can leave it off and paste manually. Multi-key shortcuts use Carbon hotkey registration, without a global key logger or Input Monitoring permission. New installs prefer Fn. It needs Accessibility and the macOS Globe key action set to Do Nothing. VoiceDrop offers a multi-key shortcut during setup. It doesn’t change your system preferences. It watches modifier keys and checks how long ago any key was pressed, so that Fn–Delete and similar shortcuts don’t start a recording. During an Fn recording it also checks for Esc and filters modifier changes so that a Control tap can switch modes. It does not see which other key was typed.

## Optional transcription

Transcription is off by default and needs your own ElevenLabs API key. The key is stored in your login keychain and sent only to ElevenLabs. When transcription is enabled, the selected paste mode determines when audio is sent.

- Voice only from start to finish keeps the audio local until you paste it. If VoiceDrop cannot recognise the app and model, the automatic fallback with transcription enabled is Text only.
- Text modes can send audio to `api.elevenlabs.io` as you speak. Pressing Esc or switching to Voice only stops the stream. ElevenLabs may already have received part of the recording. Switching from Voice only to a text mode can send the complete recording on release.
- If the live connection fails, the finished clip is uploaded once instead.
- Up to 100 dictionary terms are sent with a transcription request.
- ElevenLabs can retain audio and transcripts under its own policy. Zero retention is limited to its enterprise customers.

After successful transcription, VoiceDrop saves an owner-only transcript beside the clip and lists both under **History**. Voice + text pastes both files. Text only pastes the spoken words as editable text. The transcript asks AI agents to add misspelled names to `Dictionary.txt`. Any app that can write to that file can change the spelling hints. VoiceDrop reads it as a list of short terms and never runs it.

To stop, turn off **Transcribe with ElevenLabs** in the waveform menu. To delete the key, choose **Transcription** in the setup window and then **Remove Key**.

## Files and other apps

**Name Files by Topic** is on by default. With compatible speech resources installed on macOS 26 or newer, VoiceDrop processes up to the first 26 seconds locally and can generate a title using Apple’s on-device model. It can also extract a phrase from an existing transcription. Naming makes no additional network request. A name may reveal what you said, including sensitive information. Turn this option off in the menu bar to keep new filenames date-based.

VoiceDrop writes local clipboard items that are eligible for clipboard history. A clipboard manager, backup system, shared folder or receiving application can retain copies. An app can upload a file as soon as it is attached. VoiceDrop cannot control what a receiving app does on paste. Review the destination before holding the shortcut. For sensitive clips, use manual paste.

The default recording location is `~/Library/Application Support/co.za.techlocal.voicedrop/Recordings`. Completed files are owner-only. On launch and after a new recording, VoiceDrop attempts to move its own files older than 30 days to the Bin. This is not secure erasure. Pressing Esc or choosing Cancel Recording deletes the current recording. If your Mac sleeps or locks, or you quit VoiceDrop, the recording so far is kept. To keep a clip, copy it elsewhere. To remove a clip, use Show Recordings in Finder and review any copies in the Bin or other apps.

Use [GitHub private vulnerability reporting](https://github.com/tech-local/voicedrop/security/advisories/new) for sensitive reports. Include the OS and app version and a synthetic reproduction. Keep recordings, credentials, personal messages and identifying screenshots out of public issues.
