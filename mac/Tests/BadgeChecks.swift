import AppKit
import QuartzCore

// Exercise the actual panel and hit target without showing it or synthesising system input.
func checkBadge() {
  NSApplication.shared.setActivationPolicy(.prohibited)
  var presented: NSPanel?
  let badge = Badge { presented = $0 }
  var mode = PasteMode.voice
  var changes = 0
  badge.onCycle = { [weak badge] in
    changes += 1
    mode = mode.next
    badge?.setMode(mode)
  }
  badge.warm(mode: mode, fn: true, transcribing: true)
  let panel = presented!
  let meter = panel.contentView as! BadgeView
  precondition(!panel.isVisible && panel.styleMask.contains(.nonactivatingPanel))
  precondition(!panel.canBecomeKey && !panel.canBecomeMain && !panel.ignoresMouseEvents)
  let compact = panel.frame
  precondition(compact.width < 290, "Show only the mode icon until hover")
  let centre = NSPoint(x: meter.bounds.maxX - 27, y: meter.bounds.midY)
  let button = meter.hitTest(centre) as! ModeButton
  precondition(
    button !== meter && !button.needsPanelToBecomeKey && button.acceptsFirstMouse(for: nil))
  precondition(
    button.accessibilityRole() == .button && button.accessibilityHelp()!.contains("Control"))
  precondition(button.accessibilityLabel()!.contains(mode.title))
  func hover(_ entered: Bool) {
    let event = NSEvent.enterExitEvent(
      with: entered ? .mouseEntered : .mouseExited, location: centre, modifierFlags: .function,
      timestamp: 0, windowNumber: panel.windowNumber, context: nil, eventNumber: 1,
      trackingNumber: 0, userData: nil)!
    if entered { button.mouseEntered(with: event) } else { button.mouseExited(with: event) }
  }
  precondition(button.frame.width == 44 && button.frame.height == 44)
  precondition(
    button.trackingAreas.contains { $0.options.contains([.activeAlways, .mouseEnteredAndExited]) })
  hover(true)
  let expanded = panel.frame
  precondition(button.hint == "⌃ Control or click")
  precondition(expanded.width > compact.width && expanded.origin == compact.origin)
  precondition(meter.hitTest(centre) === button && button.frame.width > 140)
  func click(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags) {
    let event = NSEvent.mouseEvent(
      with: type, location: centre, modifierFlags: flags, timestamp: 0,
      windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    if type == .leftMouseDown {
      button.mouseDown(with: event)
    } else {
      button.rightMouseDown(with: event)
    }
  }
  badge.update(3.9, -35, -18)
  precondition(meter.accessibilityLabel()!.contains(mode.title))
  click(.leftMouseDown, .function)
  precondition(changes == 1 && mode == .both && button.accessibilityLabel()!.contains(mode.title))
  let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  precondition((button.layer?.animation(forKey: "mode") == nil) == reduceMotion)
  precondition(panel.frame == expanded && meter.hitTest(centre) === button)
  hover(false)
  precondition(panel.frame == compact && button.frame.width == 44)
  badge.flash("A previous result")
  precondition(meter.detail == nil && meter.elapsed == 3.9 && !button.isHidden)
  precondition(button.accessibilityPerformPress())
  precondition(changes == 2 && mode == .text && button.accessibilityLabel()!.contains(mode.title))
  precondition(panel.frame == compact)
  hover(true)
  badge.endRecording()
  click(.leftMouseDown, .function)
  precondition(!button.accessibilityPerformPress() && changes == 2 && panel.ignoresMouseEvents)
  badge.flash("Saved")
  let saved = panel.frame
  hover(true)
  hover(false)
  precondition(panel.frame == saved)
  badge.setMode(.both)
  badge.update(4.1, -34, -12)
  precondition(meter.detail == "Saved" && button.isHidden && panel.ignoresMouseEvents)
  precondition(meter.accessibilityLabel() == "Saved")

  // Equal padding in the space after the 36pt icon, including short flashes
  // that use the minimum panel width. Recording messages retain their own layout.
  func checkCentred(_ text: String) {
    let width = (text as NSString).size(withAttributes: [
      .font: NSFont.systemFont(ofSize: 14, weight: .medium)
    ]).width
    let left = meter.detailX - 45
    let right = meter.bounds.maxX - (meter.detailX + width)
    precondition(meter.detail == text && left >= 16 && abs(left - right) <= 1)
  }
  checkCentred("Saved")
  let success = meter.tint
  badge.flash("Recording cancelled", symbol: "xmark", cancelled: true, seconds: 1.4)
  checkCentred("Recording cancelled")
  precondition(meter.glyph == "xmark" && meter.tint != success)
  precondition(meter.accessibilityLabel() == "Recording cancelled" && button.isHidden)
  badge.flash("Text cancelled · Audio saved", symbol: "waveform", seconds: 1.8)
  checkCentred("Text cancelled · Audio saved")
  precondition(meter.glyph == "waveform" && meter.tint == success)
  precondition(meter.accessibilityLabel() == "Text cancelled · Audio saved" && button.isHidden)

  // A tap shows just the new name, independently of meter updates and hover.
  func advance(_ seconds: Double) {
    RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
  }
  func checkName(_ selected: PasteMode) {
    precondition(button.mode == selected && button.hint == nil)
    precondition(button.frame.width == button.nameWidth && button.frame.width > 44)
    precondition(button.accessibilityLabel() == "Paste mode, " + selected.title)
    precondition(meter.accessibilityLabel() == selected.title)
    precondition(panel.frame.origin == compact.origin && meter.hitTest(centre) === button)
    precondition(
      button.frame.minX + 22 == centre.x && panel.frame.maxX == compact.minX + button.frame.maxX + 5
    )
    precondition(
      !panel.canBecomeKey && !panel.isVisible && button.layer?.animation(forKey: "mode") == nil)
  }
  badge.warm(mode: nil, fn: true, transcribing: true)
  precondition(meter.detailX == 55)
  precondition(button.mode == nil && button.accessibilityLabel() == "Checking paste mode")
  precondition(button.accessibilityHelp() == "Press Control or click to change paste mode.")
  hover(true)
  precondition(button.title == "Checking…" && button.hint == "⌃ Control or click")
  hover(false)
  badge.update(1, -35, -18)
  precondition(meter.accessibilityLabel() == "Recording")
  badge.setMode(.text, animated: false)
  precondition(button.mode == .text && meter.accessibilityLabel() == "Text only")
  precondition(panel.frame == compact)
  badge.endRecording()
  badge.warm(mode: nil, fn: true, transcribing: true)
  let cycle = badge.onCycle
  var queued = false
  badge.onCycle = { queued = true }
  click(.leftMouseDown, .function)
  precondition(queued && button.mode == nil)
  badge.onCycle = cycle
  badge.update(1, -35, -18)
  badge.revealMode(.both)
  precondition(reduceMotion ? button.frame.width == button.nameWidth : panel.frame == compact)
  advance(0.3)
  checkName(.both)
  hover(true)
  checkName(.both)
  badge.revealMode(.text)
  hover(false)
  advance(0.3)
  checkName(.text)
  badge.revealMode(.both)
  badge.revealMode(.voice)
  badge.update(2, -30, -11)
  advance(0.8)  // The earlier taps' timers must not shorten this one.
  checkName(.voice)
  advance(0.5)
  precondition(panel.frame == compact && button.hint == nil)
  hover(true)
  badge.revealMode(.text)
  advance(0.3)
  checkName(.text)
  advance(1)
  precondition(panel.frame == expanded && button.hint == "⌃ Control or click")
  hover(false)
  badge.revealMode(.voice)
  badge.endRecording()
  badge.flash("Saved")
  let afterRelease = panel.frame
  badge.revealMode(.text)
  advance(0.3)
  precondition(panel.frame == afterRelease && meter.detail == "Saved")
  print("PASS · pending picker, temporary names, rapid taps, hover recovery, centred cancellation")

  // Some AppKit paths deliver a Control-click as a secondary click. Both chord families work.
  badge.warm(mode: mode, fn: false, transcribing: true)
  precondition(!button.accessibilityHelp()!.contains("Control"))
  precondition(panel.frame == compact && button.frame.width == 44)
  click(.rightMouseDown, [])
  precondition(changes == 2)
  click(.rightMouseDown, [.control, .option])
  precondition(changes == 3 && mode == .voice)
  click(.leftMouseDown, [.control, .shift])
  precondition(changes == 4 && mode == .both)
  badge.setMode(.voice, animated: false)
  precondition(button.accessibilityLabel()!.contains(PasteMode.voice.title))
  precondition(button.layer?.animation(forKey: "mode") == nil)
  precondition(button.layer?.animation(forKey: kCATransition) == nil)
  badge.endRecording()

  badge.warm(mode: .text, fn: true, transcribing: false)
  badge.revealMode(.both)
  precondition(panel.frame == compact)
  precondition(button.accessibilityLabel()!.contains(PasteMode.voice.title))
  precondition(button.accessibilityHelp()!.contains("Transcription is off"))
  badge.onCycle = { [weak badge] in badge?.transcriptionOff() }
  click(.leftMouseDown, .function)
  precondition(button.accessibilityLabel()!.contains(PasteMode.voice.title))
  precondition(meter.accessibilityLabel() == button.accessibilityHelp())
  precondition(!panel.isVisible && meter.detail == nil && !button.isHidden)
  badge.endRecording()
  print(
    "PASS · compact meter, stationary hover, Fn and chord clicks, VoiceOver, focus, late updates, transcription off"
  )
}
