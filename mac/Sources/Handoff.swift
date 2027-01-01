import AppKit

// What goes on the clipboard once transcription has finished or failed.
struct Handoff {
  let stamp: Int
  let isText: Bool
  let pastes: Bool
  let warning: String?

  static func prepare(
    clip: URL, result: Result<Transcript, TranscriptFailure>? = nil, mode: PasteMode,
    superseded: Bool = false, expectedStamp: Int? = nil, board: NSPasteboard = .general
  ) -> Self? {
    // Do not overwrite a newer copy while waiting for a remote transcript.
    if superseded || (expectedStamp != nil && expectedStamp != board.changeCount) {
      if case .success(let words) = result { _ = try? SavedNote(clip: clip).save(words) }
      return nil
    }
    func audio(_ warning: String? = nil) -> Self? {
      guard let stamp = Paste.copy(clip, board: board) else { return nil }
      return Self(stamp: stamp, isText: false, pastes: mode != .text, warning: warning)
    }
    guard mode != .voice else { return audio() }
    switch result ?? .failure(.unavailable) {
    case .success(let transcript):
      // Keep the words for History, even when only text is pasted.
      let note = try? SavedNote(clip: clip).save(transcript)
      if mode == .both {
        guard let note, let stamp = Paste.copy([clip, note], board: board) else {
          return audio("Can’t attach transcript")
        }
        return Self(stamp: stamp, isText: false, pastes: true, warning: nil)
      }
      guard let stamp = Paste.copy(text: transcript.text, board: board) else {
        return audio("Can’t copy transcript")
      }
      return Self(stamp: stamp, isText: true, pastes: true, warning: nil)
    case .failure(let failure):
      // Never lose the recording, but don't drop an audio file into a chat that expected words.
      return audio(failure.message)
    }
  }
}
