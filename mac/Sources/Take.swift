import Foundation

protocol SpeechStream: AnyObject {
  var partial: String? { get }
  func start()
  func add(_ pcm: Data)
  func cancel()
  func finish(clip: URL, done: @escaping (Result<Transcript, TranscriptFailure>) -> Void)
}

// One per hold, confined to the main thread. A late picker result never
// overwrites a deliberate choice or changes an already released recording.
final class Take {
  private let rules: ModeRules
  private var makeSpeech: (() -> SpeechStream)?
  private var stream: SpeechStream?
  private var earlyCycles = 0
  private(set) var revealOnResolution = false
  private var pending: (() -> Void)?
  private(set) var resolved = false
  private(set) var partial: String?
  private(set) var context: ModeContext
  private(set) var mode: PasteMode
  var canTranscribe: Bool { makeSpeech != nil }

  init(bundle: String?, rules: ModeRules, makeSpeech: (() -> SpeechStream)?) {
    context = ModeContext(bundle: bundle)
    self.rules = rules
    self.makeSpeech = makeSpeech
    mode = makeSpeech == nil ? .voice : rules.preferred(context)
    // No socket yet. Keep early samples locally until we know the model.
    stream = makeSpeech?()
  }

  func recorder(observe: ((Data) -> Void)? = nil) -> (URL) throws -> RecordingDevice {
    guard stream != nil || observe != nil else { return Capture.fileRecorder }
    return { [weak stream] url in
      try StreamRecorder(url: url) { [weak stream] pcm in
        observe?(pcm)
        stream?.add(pcm)
      }
    }
  }

  func whenResolved(hasClip: Bool = true, _ done: @escaping () -> Void) {
    // A silent take can finish before the app has answered. Save the user's
    // pending choice, but don't open a socket for a nonexistent recording.
    if !hasClip { cancel() }
    if resolved || (!hasClip && earlyCycles == 0) { done() } else { pending = done }
  }

  func resolve(_ model: String?) {
    guard !resolved else { return }
    resolved = true
    context = ModeContext(bundle: context.bundle, model: model)
    if canTranscribe {
      mode = rules.preferred(context)
      // A provisional Text default is not the user's starting choice. Replay
      // taps against the real preference, then start at most one stream.
      if earlyCycles > 0 {
        for _ in 0..<earlyCycles { mode = mode.next }
        rules.set(mode, for: context)
      }
    }
    if mode == .voice { cancel() } else { stream?.start() }
    let done = pending
    pending = nil
    done?()
  }

  func cycle(keyboard: Bool = false) {
    guard canTranscribe else { return }
    guard resolved else {
      earlyCycles += 1
      revealOnResolution = keyboard
      return
    }
    mode = mode.next
    rules.set(mode, for: context)
    if mode == .voice { cancel() }
  }

  func cancel() {
    guard let stream else { return }
    partial = stream.partial
    stream.cancel()
    self.stream = nil
  }

  func disableTranscription() {
    cancel()
    makeSpeech = nil
    earlyCycles = 0
    revealOnResolution = false
    mode = .voice
  }

  func delivery() -> SpeechStream? {
    guard mode != .voice else { return nil }
    // Once voice-only has cut off a stream it can no longer represent
    // the whole recording. Transcribe the finished M4A once at release.
    return stream ?? makeSpeech?()
  }
}
