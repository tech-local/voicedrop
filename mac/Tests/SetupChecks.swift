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
      for (active, voiceOver, note) in [
        (ShortcutChoice?.some(.controlOptionSpace), false, String?.none),
        (.controlShiftSpace, true, nil),
        (.fn, false, "Set 🌐 to Do Nothing in Settings."),
        (nil, false, "All busy. Choose a shortcut to retry."),
      ] {
        for (paste, transcribing) in [(true, false), (true, true), (false, false), (false, true)] {
          let state = SetupStatus(
            microphone: mic, pasteOnRelease: paste, trusted: mic == .authorized,
            pasteRequested: mic == .denied, transcribing: transcribing)
          window.refresh(state, active: active, voiceOver: voiceOver, note: note)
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
          precondition(window.transcription.isEnabled)
          precondition(
            window.transcription.accessibilityLabel()?.contains("Transcription") == true)
          precondition(
            window.transcription.accessibilityHelp()?.contains("ElevenLabs") == transcribing)
          if !window.microphone.isEnabled || window.accessibility.isEnabled != paste {
            print("FAIL · granted permissions should allow opening settings")
            exit(1)
          }
        }
      }
    }
  }
  // A quick mic goes straight to the meter. Only a slow one gets a message.
  let badge = BadgeView(frame: NSRect(x: 0, y: 0, width: 244, height: 54))
  badge.elapsed = 42
  badge.begin()
  precondition(badge.detail == nil && badge.elapsed == 0)
  precondition(badge.sample(0, average: -160, peak: -160) == nil && badge.detail == nil)
  precondition(badge.sample(0.08, average: -40, peak: -30) == "Recording" && badge.detail == nil)
  precondition(badge.sample(0.12, average: -40, peak: -30) == nil)
  badge.begin()
  badge.waiting()
  precondition(badge.sample(0, average: -160, peak: -160) == nil)
  precondition(badge.detail == "Starting microphone…")
  precondition(badge.sample(0.08, average: -40, peak: -30) == "Recording" && badge.detail == nil)
  badge.begin()
  precondition(badge.sample(1.8, average: -160, peak: -160) == "No microphone signal")
  precondition(badge.detail == "No signal   0:01")
  print("PASS · meter from the first frame, slow microphone notice, no signal")

  // Nobody can turn this on without being told where the audio goes.
  for saved in [false, true] {
    let (alert, field) = SetupWindow.keyRequest(saved: saved)
    precondition(alert.informativeText.contains("sends your audio and dictionary to ElevenLabs"))
    precondition(alert.buttons.map(\.title).contains("Remove Key") == saved)
    precondition(!alert.window.preventsApplicationTerminationWhenModal)
    precondition(field.stringValue.isEmpty && field.accessibilityLabel() == "ElevenLabs API key")
  }
  print(
    "PASS · 128 offscreen light/dark setup states, control labels, VoiceOver, permissions and layout"
  )
}
