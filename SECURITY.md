# Security and privacy

VoiceDrop records the current Mac microphone only during the shortcut. By default it keeps the audio on the Mac, writes a file URL to the clipboard and can ask the focused application to paste it. It uploads audio only if you turn on transcription. It does not send messages, read your draft, collect analytics or implement remote controls.

Microphone access is required. Accessibility is optional. With automatic paste enabled, VoiceDrop uses Accessibility to compare focused elements and posts Command–V to the destination process. macOS grants broader privileges than those two operations. You can leave it off and paste manually. The standard shortcuts use Carbon hotkey registration, without a global key logger or Input Monitoring permission. The optional Fn shortcut needs Accessibility. It watches modifier keys and checks how long ago any key was pressed, so that Fn–Delete and similar shortcuts don’t start a recording. While you record, it also checks whether Esc is down. It does not see which other key was typed.

## Optional transcription

Transcription is off by default and needs your own ElevenLabs API key. The key is stored in your login keychain and sent only to ElevenLabs. While it is on:

- Audio is sent to `api.elevenlabs.io` as you speak. Pressing Esc stops the upload, but ElevenLabs may already have received part of the recording.
- If the live connection fails, the finished clip is uploaded once instead.
- Up to 100 terms from your dictionary are sent with each recording.
- ElevenLabs can retain audio and transcripts under its own policy. Zero retention is limited to its enterprise customers.

VoiceDrop saves an owner-only transcript beside each clip and lists both under **History**. In AI apps it pastes both files. The transcript asks AI agents to add misspelled names to `Dictionary.txt`. Any app that can write to that file can change the spelling hints. VoiceDrop reads it as a list of short terms and never runs it.

To stop, turn off **Transcribe with ElevenLabs** in the waveform menu. To delete the key, choose **Transcription** in the setup window and then **Remove Key**.

## Files and other apps

A clipboard manager, backup system, shared folder or receiving application can retain copies. An app can upload a file as soon as it is attached. VoiceDrop cannot control what a receiving app does on paste. Review the destination before holding the shortcut. For sensitive clips, use manual paste.

The default recording location is `~/Library/Application Support/co.za.techlocal.voicedrop/Recordings`. Completed files are owner-only. On launch and after a new recording, VoiceDrop attempts to move its own files older than seven days to the Bin. This is not secure erasure. Pressing Esc or choosing Cancel Recording deletes the current recording. If your Mac sleeps or locks, or you quit VoiceDrop, the recording so far is kept. To keep a clip, copy it elsewhere. To remove a clip, use Show Recordings in Finder and review any copies in the Bin or other apps.

Use [GitHub private vulnerability reporting](https://github.com/tech-local/voicedrop/security/advisories/new) for sensitive reports. Include the OS and app version and a synthetic reproduction. Keep recordings, credentials, personal messages and identifying screenshots out of public issues.
