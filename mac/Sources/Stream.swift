import AVFoundation

// Used only when transcription is on. One capture feeds both the saved clip and the live stream.
final class StreamRecorder: NSObject, RecordingDevice, AVCaptureAudioDataOutputSampleBufferDelegate
{
  static let rate = 24000
  let queue = DispatchQueue(label: "co.za.techlocal.voicedrop.stream", qos: .userInitiated)
  var isMeteringEnabled = false
  private let session = AVCaptureSession()
  private let sink: (Data) -> Void
  private var file: AVAudioFile?
  private var active = false
  private var frames = 0
  private var limit = 0
  private var heard: TimeInterval = 0
  private var squares = 0.0
  private var highest = 0.0
  private var samples = 0
  private var levels: (average: Float, peak: Float) = (-160, -160)

  init(url: URL, sink: @escaping (Data) -> Void) throws {
    file = try AVAudioFile(
      forWriting: url, settings: Capture.settings, commonFormat: .pcmFormatInt16, interleaved: true)
    self.sink = sink
  }

  var isRecording: Bool { queue.sync { active } && session.isRunning }
  var currentTime: TimeInterval { queue.sync { Double(frames) / Double(Self.rate) } }

  func prepareToRecord() -> Bool {
    guard let mic = AVCaptureDevice.default(for: .audio),
      let input = try? AVCaptureDeviceInput(device: mic), session.canAddInput(input)
    else { return false }
    session.addInput(input)
    let output = AVCaptureAudioDataOutput()
    output.audioSettings = [
      AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Double(Self.rate),
      AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
    ]
    output.setSampleBufferDelegate(self, queue: queue)
    guard session.canAddOutput(output) else { return false }
    session.addOutput(output)
    return true
  }

  func record(forDuration duration: TimeInterval) -> Bool {
    begin(limit: duration)
    session.startRunning()
    return session.isRunning
  }

  func begin(limit duration: TimeInterval) {
    queue.sync {
      limit = Int(duration * Double(Self.rate))
      active = true
    }
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sample: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let block = CMSampleBufferGetDataBuffer(sample) else { return }
    let size = CMBlockBufferGetDataLength(block)
    guard size > 0 else { return }
    var pcm = Data(count: size)
    let status = pcm.withUnsafeMutableBytes {
      CMBlockBufferCopyDataBytes(
        block, atOffset: 0, dataLength: size, destination: $0.baseAddress!)
    }
    if status == kCMBlockBufferNoErr { receive(pcm) }
  }

  // Call on `queue`. Mono 16-bit samples at `rate`.
  func receive(_ pcm: Data) {
    let count = pcm.count / 2
    guard active, count > 0, let file,
      let buffer = AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(count))
    else { return }
    buffer.frameLength = buffer.frameCapacity
    pcm.withUnsafeBytes { raw in
      UnsafeMutableRawPointer(buffer.int16ChannelData![0]).copyMemory(
        from: raw.baseAddress!, byteCount: count * 2)
    }
    do { try file.write(from: buffer) } catch {
      active = false
      return
    }
    for i in 0..<count {
      let value = abs(Double(buffer.int16ChannelData![0][i])) / 32768
      squares += value * value
      highest = max(highest, value)
    }
    samples += count
    frames += count
    heard = ProcessInfo.processInfo.systemUptime
    sink(pcm)
    if frames >= limit { active = false }
  }

  func updateMeters() {
    queue.sync {
      func decibels(_ value: Double) -> Float {
        value > 0 ? Float(min(0, max(-160, 20 * log10(value)))) : -160
      }
      if samples > 0 {
        levels = (decibels((squares / Double(samples)).squareRoot()), decibels(highest))
      } else if ProcessInfo.processInfo.systemUptime - heard > 0.5 {
        levels = (-160, -160)
      }
      (squares, highest, samples) = (0, 0, 0)
    }
  }
  func averagePower(forChannel channelNumber: Int) -> Float { queue.sync { levels.average } }
  func peakPower(forChannel channelNumber: Int) -> Float { queue.sync { levels.peak } }

  func stop() {
    if session.isRunning { session.stopRunning() }
    // Drain delivered samples, then close the file so it can be reopened and checked.
    queue.sync {
      active = false
      file = nil
    }
  }
}
