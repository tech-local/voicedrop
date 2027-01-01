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

func checkModeSettings() {
  let suite = "VoiceDrop.tests." + UUID().uuidString
  let store = UserDefaults(suiteName: suite)!
  defer { store.removePersistentDomain(forName: suite) }
  let rules = ModeRules(store: store)
  let codex = ModeContext(bundle: Client.codex.rawValue, model: "GPT-6.3 Astra")
  func select(_ menu: NSPopUpButton, _ index: Int) {
    menu.selectItem(at: index)
    precondition(menu.sendAction(menu.action, to: menu.target))
  }
  for appearance in [NSAppearance.Name.aqua, .darkAqua] {
    for enabled in [true, false] {
      let editor = ModeSettings(
        rules: rules, recent: enabled ? codex : ModeContext(bundle: Client.codex.rawValue),
        transcribing: enabled)
      editor.appearance = NSAppearance(named: appearance)
      editor.layoutIfNeeded()
      editor.contentView!.layoutSubtreeIfNeeded()
      precondition(!editor.isVisible)
      precondition(editor.contentView!.bounds.contains(editor.contentView!.subviews.first!.frame))
      precondition(editor.client.accessibilityLabel() == "App")
      precondition(editor.model.accessibilityLabel() == "Model")
      precondition(editor.mode.accessibilityLabel() == "Paste mode")
      if !enabled {
        precondition(!editor.mode.isEnabled && editor.mode.title.contains("Text only"))
        select(editor.model, 0)
      }
      precondition(editor.mode.isEnabled && editor.mode.title.contains("Voice only"))
      select(editor.mode, 2)
      precondition(rules.preferred(codex) == .both)
      select(editor.client, Client.allCases.firstIndex(of: .openCode)!)
      precondition(editor.mode.title.contains("Text only"))
      precondition(editor.saved.isEnabled)
      select(editor.saved, 1)
      precondition(editor.client.title == "Codex")
      precondition(editor.mode.title == "Voice + text")
      select(editor.mode, 0)
      precondition(rules.override(codex) == nil)
      select(editor.model, 2)
      select(editor.mode, 1)
      precondition(editor.reset.isEnabled && rules.preferred(codex) == .voice)
      editor.reset.performClick(nil)
      precondition(!editor.reset.isEnabled && editor.mode.title.contains("Text only"))
      precondition(!editor.isVisible)
    }
  }
  print(
    "PASS · light/dark paste settings, model isolation, transcription off, return to Auto and reset"
  )
}
