// One recording at a time. Escape and session locks also cancel a clip still being finalised.
enum Hold {
  case idle, recording, released, cancelling
  enum Result { case paste, copy, discard }
  init() { self = .idle }

  var isRecording: Bool { self == .recording }

  mutating func begin() -> Bool {
    guard self == .idle else { return false }
    self = .recording
    return true
  }

  mutating func stop(discard: Bool = false) -> Bool {
    let wasRecording = isRecording
    if discard && self != .idle {
      self = .cancelling
    } else if wasRecording {
      self = .released
    }
    return wasRecording
  }

  mutating func finish(automatic: Bool = false) -> Result {
    defer { self = .idle }
    switch self {
    case .released: return automatic ? .copy : .paste
    case .recording: return .copy  // Recorder timeout or device interruption.
    case .idle, .cancelling: return .discard
    }
  }
}
