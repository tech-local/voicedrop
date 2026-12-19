import AVFoundation
import AppKit

// Run with ./test.sh --ui on a Mac with a WindowServer. Never present or activate the window.
func checkSetup() {
  let app = NSApplication.shared
  app.setActivationPolicy(.prohibited)
  let window = SetupWindow(icon: NSImage(size: NSSize(width: 128, height: 128)))
  func inspect(_ view: NSView) {
    precondition(!view.hasAmbiguousLayout, "Ambiguous setup layout")
    if let label = view as? NSTextField {
      precondition(
        label.intrinsicContentSize.width <= label.frame.width + 1,
        "Clipped setup label: \(label.stringValue)")
    }
    for child in view.subviews { inspect(child) }
  }

  for appearance in [NSAppearance.Name.aqua, .darkAqua] {
    window.appearance = NSAppearance(named: appearance)
    for mic in [AVAuthorizationStatus.notDetermined, .authorized, .denied, .restricted] {
      for (active, voiceOver) in [
        (ShortcutChoice?.some(.controlOptionSpace), false), (.controlShiftSpace, true),
        (nil, false),
      ] {
        for paste in [true, false] {
          let state = SetupStatus(
            microphone: mic, pasteOnRelease: paste, trusted: mic == .authorized,
            pasteRequested: mic == .denied)
          window.refresh(
            state, active: active, voiceOver: voiceOver,
            note: active == nil ? "All busy. Choose a shortcut to retry." : nil)
          window.layoutIfNeeded()
          window.contentView!.layoutSubtreeIfNeeded()
          inspect(window.contentView!)
          precondition(!window.isVisible)
          precondition(
            (window.shortcut.selectedItem?.representedObject as? String) == active?.rawValue)
          precondition(window.shortcut.item(at: 1)?.isEnabled == !voiceOver)
          precondition(window.paste.state == (paste ? .on : .off))
          precondition(window.microphone.accessibilityLabel()?.contains("Microphone") == true)
          precondition(window.accessibility.accessibilityLabel()?.contains("Accessibility") == true)
          if !window.microphone.isEnabled || window.accessibility.isEnabled != paste {
            print("FAIL · granted permissions should allow opening settings")
            exit(1)
          }
        }
      }
    }
  }
  print(
    "PASS · 48 offscreen light/dark setup states, control labels, VoiceOver, permissions and layout"
  )
}
