import AVFoundation
import Foundation

struct Clip {
  let url: URL
  let seconds: Double
  let automatic: Bool
}

struct Clips {
  // How long recordings and transcripts stay in History before they move to the Bin.
  static let days = 30
  let folder: URL
  static let local = Clips(
    folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("co.za.techlocal.voicedrop/Recordings", isDirectory: true))

  private static func hasType(_ url: URL, _ type: FileAttributeType) -> Bool {
    guard url.isFileURL, let info = try? FileManager.default.attributesOfItem(atPath: url.path)
    else { return false }
    return info[.type] as? FileAttributeType == type
  }

  // Never follow an alias substituted for the app directory, Recordings, or a saved clip.
  private var isDirectory: Bool {
    Self.hasType(folder.deletingLastPathComponent(), .typeDirectory)
      && Self.hasType(folder, .typeDirectory)
  }

  static func readable(_ url: URL) -> Bool {
    Clips(folder: url.deletingLastPathComponent()).isDirectory
      && hasType(url, .typeRegular) && FileManager.default.isReadableFile(atPath: url.path)
  }

  func prepare() throws {
    let manager = FileManager.default
    let attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
    for dir in [folder.deletingLastPathComponent(), folder] {
      try manager.createDirectory(
        at: dir, withIntermediateDirectories: true, attributes: attributes)
      guard Self.hasType(dir, .typeDirectory) else { throw CocoaError(.fileWriteNoPermission) }
    }
    try manager.setAttributes(attributes, ofItemAtPath: folder.path)
  }
  static let stamp: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd-HHmmss"
    return f
  }()
  func newURL() -> URL {
    folder.appendingPathComponent(
      "VoiceDrop-\(Self.stamp.string(from: Date()))-\(UUID().uuidString.prefix(8)).m4a")
  }
  func pendingURL() -> URL {
    folder.appendingPathComponent(".VoiceDrop-\(UUID().uuidString).m4a")
  }

  // Publish only a finished, playable file. A second instance must never replace an existing clip.
  func publish(_ temporary: URL, as url: URL) throws {
    guard Self.readable(temporary) else { throw CocoaError(.fileReadNoSuchFile) }
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
    try FileManager.default.moveItem(at: temporary, to: url)
  }

  func files(includePending: Bool = false, includeTranscripts: Bool = false) -> [URL] {
    guard isDirectory else { return [] }
    let entries =
      (try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])) ?? []
    return entries.filter {
      let name = $0.lastPathComponent
      let saved =
        name.range(
          of: #"^VoiceDrop-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}-[A-F0-9]{8}\.m4a$"#,
          options: .regularExpression) != nil
      let unfinished =
        includePending
        && name.range(
          of: #"^\.VoiceDrop-[A-F0-9]{8}(-[A-F0-9]{4}){3}-[A-F0-9]{12}\.m4a$"#,
          options: .regularExpression) != nil
      let transcript =
        includeTranscripts
        && name.range(
          of: #"^VoiceDrop-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}-[A-F0-9]{8}\.txt$"#,
          options: .regularExpression) != nil
      guard saved || unfinished || transcript,
        let meta = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      else { return false }
      return meta.isRegularFile == true && meta.isSymbolicLink == false
    }.sorted { $0.lastPathComponent > $1.lastPathComponent }
  }
  func prune(
    now: Date = Date(),
    trash: (URL) throws -> Void = {
      try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
    }
  ) {
    for url in files(includePending: true, includeTranscripts: true) {
      guard let date = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate,
        now.timeIntervalSince(date) > Double(Self.days) * 86400
      else { continue }
      try? trash(url)
    }
  }
}

protocol RecordingDevice: AnyObject {
  var isMeteringEnabled: Bool { get set }
  var isRecording: Bool { get }
  var currentTime: TimeInterval { get }
  func prepareToRecord() -> Bool
  func record(forDuration duration: TimeInterval) -> Bool
  func updateMeters()
  func averagePower(forChannel channelNumber: Int) -> Float
  func peakPower(forChannel channelNumber: Int) -> Float
  func stop()
}

extension AVAudioRecorder: RecordingDevice {}

// All device and encoder work is serial. Bluetooth startup must not block key-up or the HUD.
final class Capture {
  // The native mono AAC encoder supports up to 64 kb/s at 24 kHz.
  static let settings: [String: Any] = [
    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 24000,
    AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000,
    AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
  ]
  static let fileRecorder: (URL) throws -> RecordingDevice = {
    try AVAudioRecorder(url: $0, settings: Capture.settings)
  }
  private let queue = DispatchQueue(label: "co.za.techlocal.voicedrop.capture", qos: .userInitiated)
  private let makeRecorder: (URL) throws -> RecordingDevice
  private var recorder: RecordingDevice?
  private var meter: DispatchSourceTimer?
  private var peak: Float = -160
  private var file: URL?
  private var done = false
  private let cancelled = DispatchSemaphore(value: 0)
  private let clips: Clips
  private let level: (Double, Float, Float) -> Void
  private let finished: (Clip?, String?) -> Void

  init(
    clips: Clips = .local,
    makeRecorder: @escaping (URL) throws -> RecordingDevice = Capture.fileRecorder,
    level: @escaping (Double, Float, Float) -> Void,
    finished: @escaping (Clip?, String?) -> Void
  ) {
    self.clips = clips
    self.makeRecorder = makeRecorder
    self.level = level
    self.finished = finished
  }

  func start() {
    queue.async { [self] in
      do {
        guard cancelled.wait(timeout: .now()) == .timedOut else {
          return finish("Hold a little longer")
        }
        try clips.prepare()
        let url = clips.pendingURL()
        file = url
        guard cancelled.wait(timeout: .now()) == .timedOut else {
          return finish("Hold a little longer")
        }
        let mic = try makeRecorder(url)
        mic.isMeteringEnabled = true
        recorder = mic
        guard mic.prepareToRecord() else { return finish("Mic unavailable") }
        guard cancelled.wait(timeout: .now()) == .timedOut else {
          return finish("Hold a little longer")
        }
        guard mic.record(forDuration: 15 * 60) else { return finish("Mic unavailable") }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        meter = timer
        timer.schedule(deadline: .now(), repeating: .milliseconds(40))
        timer.setEventHandler { [weak self] in self?.sample() }
        timer.resume()
      } catch {
        finish("Couldn’t start mic")
      }
    }
  }
  private func sample() {
    guard let mic = recorder, !done else { return }
    guard mic.isRecording else { return finish(nil, automatic: true) }
    mic.updateMeters()
    let p = mic.peakPower(forChannel: 0)
    let t = mic.currentTime
    let power = mic.averagePower(forChannel: 0)
    if SignalMeter.detected(t, peak: p) { peak = max(peak, p) }
    DispatchQueue.main.async { [level] in level(t, power, p) }
  }
  func stop(discard: Bool = false) {
    cancelled.signal()
    queue.async { [self] in finish(discard ? "Cancelled" : nil) }
  }
  private func finish(_ error: String?, automatic: Bool = false) {
    guard !done else { return }
    done = true
    meter?.cancel()
    meter = nil
    recorder?.stop()
    recorder = nil
    var result: Clip?
    var message = error
    if message == nil, let url = file, let read = try? AVAudioFile(forReading: url) {
      let duration = Double(read.length) / read.fileFormat.sampleRate
      if duration < 0.32 {
        message = "Hold a little longer"
      } else if !SignalMeter.detected(duration, peak: peak) {
        message = "No mic signal"
      } else {
        do {
          let saved = clips.newURL()
          try clips.publish(url, as: saved)
          result = Clip(url: saved, seconds: duration, automatic: automatic)
        } catch { message = "Couldn’t save recording" }
      }
    }
    if result == nil, let file { try? FileManager.default.removeItem(at: file) }
    let clip = result
    let reason = message
    DispatchQueue.main.async { [finished] in finished(clip, reason) }
  }
}
