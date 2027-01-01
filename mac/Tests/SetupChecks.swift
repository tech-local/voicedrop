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
      let globe = FnSettings(trusted: true, systemActionOff: false)
      let ready = FnSettings(trusted: true, systemActionOff: true)
      let denied = FnSettings(trusted: false, systemActionOff: true)
      let initial = FnSettings(trusted: false, systemActionOff: false)
      for (active, voiceOver, fn, note) in [
        (ShortcutChoice?.some(.controlOptionSpace), false, FnSettings?.none, String?.none),
        (.controlShiftSpace, true, nil, nil),
        (.controlOptionSpace, false, initial, nil),
        (.controlShiftSpace, true, denied, nil),
        (.controlShiftM, false, globe, nil),
        (.fn, false, globe, nil),
        (.fn, true, ready, nil),
        (.controlOptionM, false, ready, "Fn unavailable. Choose Fn to retry."),
        (nil, true, initial, "All busy. Choose a shortcut to retry."),
        (nil, false, nil, "All busy. Choose a shortcut to retry."),
      ] {
        for (paste, transcribing) in [(true, false), (true, true), (false, false), (false, true)] {
          let state = SetupStatus(
            microphone: mic, pasteOnRelease: paste,
            trusted: paste && mic == .authorized && fn?.trusted != false,
            accessRequested: mic == .denied, transcribing: transcribing, fn: fn)
          window.refresh(state, active: active, voiceOver: voiceOver, note: note)
          window.layoutIfNeeded()
          window.contentView!.layoutSubtreeIfNeeded()
          inspect(window.contentView!)
          precondition(!window.isVisible)
          precondition(
            window.contentView!.bounds.contains(window.contentView!.subviews.first!.frame))
          let selected = fn == nil ? active : .fn
          precondition(
            (window.shortcut.selectedItem?.representedObject as? String) == selected?.rawValue)
          for (index, choice) in ShortcutChoice.allCases.enumerated() {
            precondition(
              window.shortcut.item(at: index + 1)?.isEnabled == choice.allowed(voiceOver: voiceOver)
            )
          }
          if let active {
            precondition(window.shortcut.accessibilityHelp()!.contains(active.spoken))
          }
          let globeVisible =
            window.keyboard.window != nil && !window.keyboard.isHiddenOrHasHiddenAncestor
          precondition(globeVisible == (fn?.systemActionOff == false))
          if let fn {
            precondition(window.accessibility.accessibilityHelp()!.contains("Fn"))
            if note == nil {
              precondition(window.shortcut.accessibilityHelp()!.contains("another app uses Fn"))
            }
            if !paste {
              precondition(state.accessDetail.contains("⌘V"))
              precondition((state.accessAction == .granted) == fn.trusted)
              precondition(state.instructions(active: active).contains("release to paste") == false)
            }
          }
          precondition(window.paste.state == (paste ? .on : .off))
          precondition(window.microphone.accessibilityLabel()?.contains("Microphone") == true)
          precondition(window.accessibility.accessibilityLabel()?.contains("Accessibility") == true)
          precondition(window.transcription.isEnabled)
          precondition(
            window.transcription.accessibilityLabel()?.contains("Transcription") == true)
          precondition(
            window.transcription.accessibilityHelp()?.contains("ElevenLabs") == transcribing)
          if !window.microphone.isEnabled || window.accessibility.isEnabled != (paste || fn != nil)
          {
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
    "PASS · 320 offscreen light/dark setup states, control labels, VoiceOver, permissions and layout"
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
