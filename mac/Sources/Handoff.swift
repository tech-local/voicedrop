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
    case .success(let transcript):
      // Keep the words for History, even when only text is pasted.
      let note = try? SavedNote(clip: clip).save(transcript)
      if attach {
        guard let note, let stamp = Paste.copy([clip, note], board: board) else { return nil }
        return Self(stamp: stamp, isText: false, pastes: true, warning: nil)
      }
      guard let stamp = Paste.copy(text: transcript.text, board: board) else { return nil }
      return Self(stamp: stamp, isText: true, pastes: true, warning: nil)
    case .failure(let failure):
      // Never lose the recording, but don't drop an audio file into a chat that expected words.
      guard let stamp = Paste.copy(clip, board: board) else { return nil }
      return Self(stamp: stamp, isText: false, pastes: attach, warning: failure.message)
    }
  }
}
