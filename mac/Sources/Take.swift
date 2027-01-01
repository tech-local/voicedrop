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
  private var selected = false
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

  func whenResolved(_ done: @escaping () -> Void) {
    if resolved { done() } else { pending = done }
  }

  func resolve(_ model: String?) {
    guard !resolved else { return }
    resolved = true
    context = ModeContext(bundle: context.bundle, model: model)
    if canTranscribe {
      if selected { rules.set(mode, for: context) } else { mode = rules.preferred(context) }
    }
    if mode == .voice { cancel() } else { stream?.start() }
    let done = pending
    pending = nil
    done?()
  }

  func cycle() {
    guard canTranscribe else { return }
    selected = true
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
    mode = .voice
  }

  func delivery() -> SpeechStream? {
    guard mode != .voice else { return nil }
    // Once voice-only has cut off a stream it can no longer represent
    // the whole recording. Transcribe the finished M4A once at release.
    return stream ?? makeSpeech?()
  }
}
