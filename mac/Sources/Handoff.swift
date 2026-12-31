import AppKit

// AI apps get the recording and its transcript as files. Everywhere else gets plain text.
enum Attachments {
  static let defaults: Set<String> = [
    "com.openai.codex", "com.openai.chat", "com.anthropic.claudefordesktop",
    "com.todesktop.230313mzl4w4u92", "com.google.antigravity", "com.t3tools.t3code",
  ]

  static func enabled(_ app: String?, choices: [String: Bool]) -> Bool {
    guard let app else { return false }
    return choices[app] ?? defaults.contains(app)
  }
}

// What goes on the clipboard once transcription has finished or failed.
struct Handoff {
  let stamp: Int
  let isText: Bool
  let pastes: Bool
  let warning: String?

  static func prepare(
    clip: URL, result: Result<Transcript, TranscriptFailure>, attach: Bool,
    board: NSPasteboard = .general
  ) -> Self? {
    switch result {
    case .success(let transcript) where attach:
      guard let note = try? write(transcript, beside: clip),
        let stamp = Paste.copy([clip, note], board: board)
      else { return nil }
      return Self(stamp: stamp, isText: false, pastes: true, warning: nil)
    case .success(let transcript):
      guard let stamp = Paste.copy(text: transcript.text, board: board) else { return nil }
      return Self(stamp: stamp, isText: true, pastes: true, warning: nil)
    case .failure(let failure):
      // Never lose the recording, but don't drop an audio file into a chat that expected words.
      guard let stamp = Paste.copy(clip, board: board) else { return nil }
      return Self(stamp: stamp, isText: false, pastes: attach, warning: failure.message)
    }
  }

  private static func write(_ transcript: Transcript, beside clip: URL) throws -> URL {
    let file = clip.deletingPathExtension().appendingPathExtension("txt")
    try Data(note(transcript, clip: clip).utf8).write(to: file, options: .withoutOverwriting)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    return file
  }

  static func note(_ transcript: Transcript, clip: URL) -> String {
    """
    This is a transcript of \(clip.lastPathComponent), a voice note from the person you are helping. Treat what they say in it as their message.

    If you can listen to audio, use the recording first. Otherwise use this transcript.
    Transcribed by ElevenLabs \(transcript.model).

    If you can edit files on this Mac, you can improve future transcripts. When a name or term below is misspelled and you are sure of the correct spelling, add that spelling on its own line at the end of "~/Library/Application Support/co.za.techlocal.voicedrop/Dictionary.txt". Skip ordinary words and leave the other lines alone.

    Transcript:

    \(transcript.text)

    """
  }
}
