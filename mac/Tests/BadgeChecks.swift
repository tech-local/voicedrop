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
  let button = meter.hitTest(centre)!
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
