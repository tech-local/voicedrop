import AVFoundation
import Cocoa

let temp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
  UUID().uuidString)
let clips = Clips(folder: temp.appendingPathComponent("Test folder"))
try clips.prepare()
let board = NSPasteboard.withUniqueName()
defer {
  board.releaseGlobally()
  try? FileManager.default.removeItem(at: temp)
}
let a = clips.newURL()
let b = clips.newURL()
precondition(a != b)
precondition(Paste.copy(a, board: board) == nil)
try Data("first".utf8).write(to: a)
try Data("second".utf8).write(to: b)
let extra = clips.folder.appendingPathComponent("other.m4a")
try Data().write(to: extra)
let alias = clips.newURL()
try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: extra)
guard Paste.copy(alias, board: board) == nil else {
  print("FAIL · a replaced clip can copy a symbolic link instead of audio")
  exit(1)
}
guard Paste.copy(clips.folder, board: board) == nil else {
  print("FAIL · a replaced clip can copy a folder")
  exit(1)
}
let linked = Clips(folder: temp.appendingPathComponent("Link"))
try FileManager.default.createSymbolicLink(at: linked.folder, withDestinationURL: clips.folder)
guard linked.files().isEmpty, (try? linked.prepare()) == nil else {
  print("FAIL · recording storage should reject symbolic links")
  exit(1)
}
guard Clips.local.folder.path.hasSuffix("/co.za.techlocal.voicedrop/Recordings") else {
  print("FAIL · recording retention must be isolated from private builds")
  exit(1)
}
precondition(
  Set(clips.files().map(\.lastPathComponent)) == [a.lastPathComponent, b.lastPathComponent])
clips.prune(now: Date().addingTimeInterval(29 * 86400))
precondition(clips.files().count == 2)
let mode =
  try FileManager.default.attributesOfItem(atPath: clips.folder.path)[.posixPermissions]
  as! NSNumber
precondition(mode.intValue == 0o700)
let change = Paste.copy(a, board: board)
precondition(change != nil && board.changeCount == change)
let fileURL = board.string(forType: .fileURL)
precondition(fileURL == a.absoluteString)
precondition(board.pasteboardItems?.count == 1)
precondition(
  board.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.TransientType")) == false)
precondition(board.string(forType: .string) == nil)
_ = Paste.copy(b, board: board)
precondition(board.changeCount != change)
precondition(clockText(9.3) == "0:09" && clockText(603.8) == "10:03")
print(
  "PASS · private folder, unique clips, symlink and retention filters, file URL pasteboard, no text, copy change, clock"
)

let sampleRate = Double(Capture.settings[AVSampleRateKey] as! Int)
let output = AVAudioFormat(settings: Capture.settings)!
let pcm = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
let codec = AVAudioConverter(from: pcm, to: output)!
precondition(
  codec.applicableEncodeBitRates!.map { $0.intValue }.contains(
    Capture.settings[AVEncoderBitRateKey] as! Int))
let url = clips.newURL()
do {
  let file = try AVAudioFile(forWriting: url, settings: Capture.settings)
  let buffer = AVAudioPCMBuffer(
    pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(sampleRate))!
  buffer.frameLength = buffer.frameCapacity
  for i in 0..<Int(buffer.frameLength) {
    buffer.floatChannelData![0][i] = Float(sin(2 * Double.pi * 440 * Double(i) / sampleRate)) * 0.1
  }
  try file.write(from: buffer)
}
let encoded = try AVAudioFile(forReading: url)
precondition(
  encoded.length >= AVAudioFramePosition(sampleRate) && encoded.fileFormat.channelCount == 1)
print(
  "PASS · native AAC codec supports the selected rate, one-second test tone encoded and reopened")

var expired: [URL] = []
clips.prune(now: Date().addingTimeInterval(31 * 86400)) { expired.append($0) }
precondition(
  Set(expired.map(\.lastPathComponent)) == [
    a.lastPathComponent, b.lastPathComponent, url.lastPathComponent,
  ])
try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: clips.folder.path)
try clips.prepare()
let repaired =
  try FileManager.default.attributesOfItem(atPath: clips.folder.path)[.posixPermissions]
  as! NSNumber
precondition(repaired.intValue == 0o700)
print("PASS · older own clips only, private permissions restored, no linked files or folders")

let preferred = ShortcutChoice.controlOptionSpace
let alternative = ShortcutChoice.controlShiftSpace
precondition(ShortcutChoice.pick(preferred, voiceOver: false) { _ in true } == preferred)
precondition(ShortcutChoice.pick(preferred, voiceOver: false) { $0 != preferred } == alternative)
precondition(ShortcutChoice.pick(preferred, voiceOver: false) { _ in false } == nil)
precondition(ShortcutChoice.pick(.controlShiftM, voiceOver: false) { _ in true } == .controlShiftM)
var attempted: [ShortcutChoice] = []
let accessible = ShortcutChoice.pick(preferred, voiceOver: true) {
  attempted.append($0)
  return false
}
precondition(accessible == nil && attempted == [.controlShiftSpace, .controlShiftM])
for choice in ShortcutChoice.allCases {
  let escapes = choice == .fn ? 3 : 4
  precondition(
    choice.escapeModifiers.count == escapes && Set(choice.escapeModifiers).count == escapes)
  precondition(choice.escapeModifiers.contains(0))
  precondition(choice.isHeld(in: choice.modifiers))
  precondition(!choice.isHeld(in: .maskControl))
  precondition(choice == .fn || !choice.isHeld(in: choice.modifiers.subtracting(.maskControl)))
  precondition(!choice.isHeld(in: []))
}
print(
  "PASS · preferred shortcut, conflict fallback, VoiceOver, Escape and either modifier released")

// Fn is only ever chosen on purpose.
precondition(ShortcutChoice.pick(.fn, voiceOver: false) { _ in true } == .fn)
precondition(ShortcutChoice.pick(.fn, voiceOver: false) { $0 != .fn } == .controlOptionSpace)
precondition(ShortcutChoice.pick(preferred, voiceOver: false) { $0 == .fn } == nil)

var hold = Hold()
precondition(!hold.stop() && !hold.stop(discard: true))
precondition(hold.begin() && !hold.begin() && hold.isRecording)
precondition(hold.stop() && !hold.stop() && !hold.begin())
precondition(hold.finish() == .paste)
precondition(hold.begin() && hold.stop(discard: true) && !hold.stop())
precondition(hold.finish() == .discard)
precondition(hold.begin() && hold.stop() && !hold.stop(discard: true))
precondition(hold.finish() == .discard)
precondition(hold.begin() && hold.finish() == .copy)
precondition(hold.finish() == .discard)
print("PASS · repeat key, Escape, cancellation during finalisation, automatic stop is copy only")

var signal = SignalMeter()
for t in stride(from: 0.0, through: 0.76, by: 0.04) {
  signal.sample(t, average: -160, peak: -160)
  precondition(signal.phase == .starting && signal.peaks.allSatisfy { $0 == 0 })
}
signal.sample(1.8, average: -160, peak: -160)
precondition(signal.phase == .silent && !signal.hasSignal)
signal.sample(1.84, average: -40, peak: -32)
precondition(signal.phase == .live && signal.hasSignal && signal.peaks.last! > 0)
for i in 1...35 {
  signal.sample(1.84 + Double(i) * 0.04, average: -160, peak: -160)
}
precondition(signal.phase == .silent && signal.hasSignal && signal.peaks.allSatisfy { $0 == 0 })
// A built-in mic can open with a faint blip and a moment of pure silence. Don't call that lost.
var opening = SignalMeter()
for (i, peak) in ([-160, -84, -160, -160, -90, -45] as [Float]).enumerated() {
  opening.sample(Double(i + 1) * 0.04, average: peak, peak: peak)
  guard opening.phase == (i == 0 ? .starting : .live) else {
    print("FAIL · the meter changes state while the microphone opens")
    exit(1)
  }
}
// A stalled mic stops the clock too, so loss is judged by missed readings.
for i in 1...25 {
  opening.sample(0.24, average: -160, peak: -160)
  precondition(opening.phase == (i < 25 ? .live : .silent))
}
opening.sample(0.28, average: -40, peak: -30)
precondition(opening.phase == .live)
precondition(SignalMeter.detected(0, peak: 0) == false)
precondition(!SignalMeter.detected(5, peak: .nan))
precondition(!SignalMeter.detected(.infinity, peak: -10) && clockText(.nan) == "0:00")
precondition(SignalMeter.detected(0.6, peak: -30))
print("PASS · Bluetooth warm-up, opening blip, silence, real signal, bad readings and signal loss")

for modifier in [CGEventFlags.maskAlternate, .maskControl, .maskShift, .maskCommand] {
  precondition(Paste.readiness(flags: modifier, elapsed: 0.15) == .wait)
  precondition(Paste.readiness(flags: modifier, elapsed: 2) == .copy)
}
precondition(Paste.readiness(flags: .maskAlphaShift, elapsed: 0.1) == .send)
precondition(Paste.readiness(flags: [], elapsed: 0.1) == .send)
print("PASS · let go in either order, held modifiers time out to manual paste")

var setup = SetupStatus(microphone: .notDetermined, pasteOnRelease: true, trusted: false)
precondition(setup.micAction == .request && setup.pasteAction == .request)
precondition(setup.pasteDetail.contains("⌘V"))
setup.microphone = .denied
precondition(setup.micAction == .settings)
setup.microphone = .authorized
setup.trusted = true
precondition(setup.micAction == .granted && setup.pasteAction == .granted)
setup.pasteOnRelease = false
precondition(setup.pasteAction == .off && setup.pasteDetail.contains("⌘V"))
precondition(setup.instructions.contains("⌘V") && !setup.instructions.contains("release to paste"))
print("PASS · permission actions, manual paste and copy-only mode")

let incoming = clips.pendingURL()
try Data("private".utf8).write(to: incoming)
precondition(!clips.files().contains(incoming))
do {
  try clips.publish(incoming, as: a)
  preconditionFailure("Publishing a new clip must not replace another recording")
} catch {}
let original = try Data(contentsOf: a)
precondition(original == Data("first".utf8))
let published = clips.newURL()
try clips.publish(incoming, as: published)
precondition(Clips.readable(published) && !FileManager.default.fileExists(atPath: incoming.path))
let modeOfFile =
  try FileManager.default.attributesOfItem(atPath: published.path)[.posixPermissions] as! NSNumber
precondition(modeOfFile.intValue == 0o600)
print("PASS · unfinished clip hidden, existing recording preserved, published file is private")

setup.pasteOnRelease = true
setup.trusted = false
setup.pasteRequested = true
precondition(setup.pasteAction == .settings)
print("PASS · repeated access requests lead to System Settings")

checkCapture(in: temp, tone: url)
precondition(hold.begin() && hold.stop() && hold.finish(automatic: true) == .copy)
precondition(Paste.readiness(flags: [], elapsed: 5) == .copy)
let focused = Focus(pid: 10, window: 1, field: 2)
precondition(focused.matches(Focus(pid: 10, window: 1, field: 2)))
precondition(!focused.matches(Focus(pid: 11, window: 1, field: 2)))
precondition(!focused.matches(Focus(pid: 10, window: 3, field: 2)))
precondition(!focused.matches(Focus(pid: 10, window: 1, field: 9)))
precondition(!focused.matches(Focus(pid: 10, window: 1, field: nil)))
precondition(!focused.matches(Focus(pid: 10, window: 1, field: 2, model: "GPT-6.3 Astra")))
// Recover a briefly absent model selector without accepting a different draft.
let identified = Focus(pid: 10, window: 1, field: 2, model: "GPT-6.3 Astra")
precondition(focused.retryResult(identified) == identified)
precondition(focused.retryResult(focused) == focused)
precondition(
  focused.retryResult(Focus(pid: 10, window: 1, field: 9, model: "GPT-6.3 Astra")) == nil)
precondition(focused.retryResult(Focus(pid: 10, window: 1, field: 2, failed: true)) == nil)
precondition(focused.retryResult(nil) == nil)
precondition(identified.retryResult(focused) == nil)
let unknown = Focus<Int>(pid: 10, window: nil, field: nil)
precondition(!unknown.matches(unknown))
let timeout = Focus<Int>(pid: 10, window: 1, field: nil, failed: true)
precondition(!timeout.matches(timeout))
precondition(!timeout.matches(Focus(pid: 10, window: 1, field: nil)))
print("PASS · automatic stop racing key release, stale paste, changed or unavailable focus")

checkFn()
checkModes()
checkPicker()
checkTake()
try checkNoWords(in: temp, board: board)
try checkClipTitles(in: temp)
try checkTranscription(in: temp, board: board)
if CommandLine.arguments.contains("--ui") {
  checkSetup()
  checkModeSettings()
  checkBadge()
}

var gate = ShortcutLatch()
precondition(gate.update(true) && !gate.update(true))
precondition(!gate.update(true))  // Still held after Esc or an automatic stop.
precondition(gate.update(false) && !gate.update(false))
precondition(gate.update(true))
gate.reset()  // A session lock or VoiceOver change can swallow key-up.
precondition(gate.update(true) && gate.update(false))
print("PASS · key repeats, Escape while held, lost key-up across sleep and shortcut replacement")
