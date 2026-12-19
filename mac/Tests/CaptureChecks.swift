import AVFoundation

// A controllable microphone stand-in. Use the native encoded test tone as its output.
private final class TestRecorder: RecordingDevice {
  var isMeteringEnabled = false
  var isRecording = false
  var currentTime = 0.6
  var peak: Float = -20
  var prepare: () -> Bool = { true }
  var automatic = false
  var started = false
  var stopped = false
  func prepareToRecord() -> Bool { prepare() }
  func record(forDuration duration: TimeInterval) -> Bool {
    precondition(isMeteringEnabled && duration == 15 * 60)
    started = true
    isRecording = true
    return true
  }
  func updateMeters() { if automatic { isRecording = false } }
  func averagePower(forChannel channelNumber: Int) -> Float { peak - 5 }
  func peakPower(forChannel channelNumber: Int) -> Float { peak }
  func stop() {
    stopped = true
    isRecording = false
  }
}

func checkCapture(in folder: URL, tone: URL) {
  enum Test: CaseIterable {
    case releasedDuringStartup, denied, tap, silent, escape, timeout, normal
  }
  for (index, test) in Test.allCases.enumerated() {
    let clips = Clips(folder: folder.appendingPathComponent("Capture-\(index)"))
    let recorder = TestRecorder()
    let preparing = DispatchSemaphore(value: 0)
    let resume = DispatchSemaphore(value: 0)
    if test == .releasedDuringStartup {
      recorder.prepare = {
        preparing.signal()
        return resume.wait(timeout: .now() + 4) == .success
      }
    }
    if test == .denied { recorder.prepare = { false } }
    if test == .silent { recorder.peak = -160 }
    recorder.automatic = test == .timeout
    var session: Capture!
    var completed = false
    var received: Clip?
    session = Capture(
      clips: clips,
      makeRecorder: { output in
        if test == .tap {
          let source = try AVAudioFile(forReading: tone)
          let file = try AVAudioFile(forWriting: output, settings: Capture.settings)
          let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: 2400)!
          try source.read(into: buffer)
          try file.write(from: buffer)
        } else {
          try FileManager.default.copyItem(at: tone, to: output)
        }
        return recorder
      },
      level: { _, _, _ in
        precondition(Thread.isMainThread)
        if test != .timeout { session.stop(discard: test == .escape) }
      },
      finished: { clip, _ in
        precondition(Thread.isMainThread && !completed)
        received = clip
        completed = true
      })
    session.start()
    if test == .releasedDuringStartup {
      precondition(preparing.wait(timeout: .now() + 4) == .success)
      session.stop()
      resume.signal()
    }
    let deadline = Date().addingTimeInterval(5)
    while !completed && Date() < deadline {
      RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    session = nil
    precondition(completed && recorder.stopped)
    precondition(recorder.started == (test != .releasedDuringStartup && test != .denied))
    let expected = test == .normal || test == .timeout
    precondition((received != nil) == expected)
    precondition(clips.files(includePending: true).count == (expected ? 1 : 0))
    if let received {
      precondition(received.seconds >= 1 && received.automatic == (test == .timeout))
      precondition((try? AVAudioFile(forReading: received.url)) != nil)
    }
  }
  print(
    "PASS · simulated recorder startup release, failed preparation, short tap, silence, discard, timeout and release"
  )
}
