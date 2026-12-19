import AVFoundation
// Isolated, offline paste target for a manual integration test. No network or send action.
import Cocoa

final class Receiver: NSView {
  let label = NSTextField(labelWithString: "Waiting for a recording")
  let detail = NSTextField(labelWithString: "Hold your VoiceDrop shortcut   ·   Release to paste")
  let check = NSImageView()
  override var acceptsFirstResponder: Bool { true }
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.backgroundColor = NSColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1).cgColor
    let header = NSTextField(labelWithString: "VOICEDROP    /    LOCAL PASTE TEST")
    header.font = .systemFont(ofSize: 12, weight: .bold)
    header.textColor = .secondaryLabelColor
    header.frame = NSRect(x: 48, y: 315, width: 600, height: 22)
    addSubview(header)
    let card = NSView(frame: NSRect(x: 44, y: 166, width: 552, height: 128))
    card.wantsLayer = true
    card.layer?.backgroundColor = NSColor.white.cgColor
    card.layer?.cornerRadius = 19
    addSubview(card)
    check.frame = NSRect(x: 25, y: 36, width: 51, height: 56)
    check.imageScaling = .scaleProportionallyUpOrDown
    check.contentTintColor = .systemPink
    check.image = NSImage(
      systemSymbolName: "waveform.circle.fill", accessibilityDescription: "Waiting")
    card.addSubview(check)
    label.font = .systemFont(ofSize: 19, weight: .semibold)
    label.frame = NSRect(x: 92, y: 67, width: 435, height: 28)
    card.addSubview(label)
    detail.font = .systemFont(ofSize: 15, weight: .regular)
    detail.textColor = .secondaryLabelColor
    detail.frame = NSRect(x: 92, y: 36, width: 441, height: 25)
    card.addSubview(detail)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.keyCode == 9 && event.modifierFlags.contains(.command) {
      readFile()
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  override func keyDown(with event: NSEvent) {
    if event.keyCode == 9 && event.modifierFlags.contains(.command) {
      readFile()
    } else if event.keyCode == 53 {
      NSApp.terminate(nil)
    } else if event.keyCode == 15 {
      reset()
    } else if event.keyCode == 49 {
      label.stringValue = "Space reached the receiver"
    }
  }
  func reset() {
    label.stringValue = "Waiting for a recording"
    detail.stringValue = "Hold your VoiceDrop shortcut   ·   Release to paste"
    check.image = NSImage(
      systemSymbolName: "waveform.circle.fill", accessibilityDescription: "Waiting")
    check.contentTintColor = .systemPink
  }
  func readFile() {
    guard
      let url = NSPasteboard.general.readObjects(
        forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])?.first as? URL,
      url.lastPathComponent.hasPrefix("VoiceDrop-"), url.pathExtension == "m4a",
      let audio = try? AVAudioFile(forReading: url)
    else {
      label.stringValue = "No readable audio attachment"
      return
    }
    let seconds = Double(audio.length) / audio.fileFormat.sampleRate
    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    label.stringValue = url.lastPathComponent
    label.font = .systemFont(ofSize: 16, weight: .semibold)
    detail.stringValue = String(
      format: "Received  ·  %.1f s  ·  %d kB  ·  %.0f kHz  ·  AAC", seconds, size / 1000,
      audio.fileFormat.sampleRate / 1000)
    check.image = NSImage(
      systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Received")
    check.contentTintColor = .systemGreen
  }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let screen = NSScreen.main!.visibleFrame
let window = NSWindow(
  contentRect: NSRect(x: screen.midX - 320, y: screen.minY, width: 640, height: 384),
  styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "VoiceDrop Test Receiver"
window.appearance = NSAppearance(named: .aqua)
let receiver = Receiver(frame: NSRect(x: 0, y: 0, width: 640, height: 384))
window.contentView = receiver
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(receiver)
app.activate(ignoringOtherApps: true)
app.run()
