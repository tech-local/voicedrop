# Security and privacy

VoiceDrop records the current Mac microphone only during the shortcut. It keeps the audio on the Mac, writes a file URL to the clipboard and can ask the focused application to paste it. It does not send messages, upload audio, read your draft, collect analytics or implement remote controls.

Microphone access is required. Accessibility is optional. With automatic paste enabled, VoiceDrop uses Accessibility to compare focused elements and posts Command–V to the destination process. macOS grants broader privileges than those two operations. You can leave it off and paste manually. The shortcut uses Carbon hotkey registration, without a global key logger or Input Monitoring permission.

A clipboard manager, backup system, shared folder or receiving application can retain copies. An app can upload a file as soon as it is attached. VoiceDrop cannot control what a receiving app does on paste. Review the destination before holding the shortcut. For sensitive clips, use manual paste.

The default recording location is `~/Library/Application Support/co.za.techlocal.voicedrop/Recordings`. Completed files are owner-only. On launch and after a new recording, VoiceDrop attempts to move its own files older than seven days to the Bin. This is not secure erasure. To keep a clip, copy it elsewhere. To remove a clip, use Show Recordings in Finder and review any copies in the Bin or other apps.

Use [GitHub private vulnerability reporting](https://github.com/tech-local/voicedrop/security/advisories/new) for sensitive reports. Include the OS and app version and a synthetic reproduction. Keep recordings, credentials, personal messages and identifying screenshots out of public issues.
