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
  let centre = NSPoint(x: meter.bounds.maxX - 86, y: meter.bounds.midY)
  let button = meter.hitTest(centre)!
  precondition(
    button !== meter && !button.needsPanelToBecomeKey && button.acceptsFirstMouse(for: nil))
  precondition(
    button.accessibilityRole() == .button && button.accessibilityHelp()!.contains("Control"))
  precondition(button.accessibilityLabel()!.contains(mode.title))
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
  badge.flash("A previous result")
  precondition(meter.detail == nil && meter.elapsed == 3.9 && !button.isHidden)
  precondition(button.accessibilityPerformPress())
  precondition(changes == 2 && mode == .text && button.accessibilityLabel()!.contains(mode.title))
  badge.endRecording()
  click(.leftMouseDown, .function)
  precondition(!button.accessibilityPerformPress() && changes == 2 && panel.ignoresMouseEvents)
  badge.flash("Saved")
  badge.setMode(.both)
  badge.update(4.1, -34, -12)
  precondition(meter.detail == "Saved" && button.isHidden && panel.ignoresMouseEvents)
  precondition(meter.accessibilityLabel() == "Saved")

  // Some AppKit paths deliver a Control-click as a secondary click. Both chord families work.
  badge.warm(mode: mode, fn: false, transcribing: true)
  precondition(!button.accessibilityHelp()!.contains("Control"))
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
    "PASS · offscreen meter, Fn and chord clicks, VoiceOver, focus, late updates, transcription off"
  )
}
