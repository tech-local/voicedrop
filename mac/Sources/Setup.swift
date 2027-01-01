import AVFoundation
import AppKit

struct SetupStatus: Equatable {
  enum Action: String {
    case request = "Allow…"
    case settings = "Open Settings…"
    case granted = "Manage…"
    case off = "Off"
    case setUp = "Set Up…"
  }
  var microphone: AVAuthorizationStatus
  var pasteOnRelease: Bool
  var trusted: Bool
  var accessRequested = false
  var transcribing = false
  var fn: FnSettings?

  func instructions(active: ShortcutChoice?) -> String {
    guard let active else { return "Choose an available recording shortcut." }
    let start =
      fn != nil && active != .fn
      ? "While you set up Fn, hold \(active.spoken) to record.\n"
      : "Hold \(active.spoken) and wait for the meter to move.\n"
    return start
      + (pasteOnRelease && trusted
        ? "Speak, then release to paste. You choose when to send."
        : "Speak, then release. Paste with ⌘V when you’re ready.")
  }

  var micAction: Action {
    switch microphone {
    case .authorized: return .granted
    case .notDetermined: return .request
    default: return .settings
    }
  }

  var micDetail: String {
    switch microphone {
    case .authorized: return "Allowed. Records only while held."
    case .notDetermined: return "Required to record your voice."
    case .restricted: return "Microphone access is restricted on this Mac."
    default: return "Enable VoiceDrop in Microphone settings."
    }
  }

  var accessAction: Action {
    guard pasteOnRelease || fn != nil else { return .off }
    let allowed = pasteOnRelease ? trusted : fn?.trusted == true
    return allowed ? .granted : (accessRequested ? .settings : .request)
  }

  var accessDetail: String {
    if let fn {
      if !pasteOnRelease {
        return fn.trusted ? "Allowed for Fn. Paste with ⌘V." : "Needed for Fn. Paste with ⌘V."
      }
      if trusted { return "Allowed for Fn and automatic paste." }
      if fn.trusted { return "Fn has access. Allow automatic paste." }
      return "Needed for Fn and automatic paste."
    }
    switch accessAction {
    case .granted: return "Allowed. VoiceDrop presses ⌘V for you."
    case .off: return "Copy only. Press ⌘V to paste."
    case .settings: return "Enable VoiceDrop or paste with ⌘V."
    case .request, .setUp: return "Optional. Without access, paste with ⌘V."
    }
  }

  var transcriptionAction: Action { transcribing ? .granted : .setUp }
  var transcriptionDetail: String {
    transcribing
      ? "On. Text modes send audio to ElevenLabs." : "Off. Recordings stay on this Mac."
  }
}

enum KeyChoice: Equatable {
  case turnOn(String?)
  case remove, cancel
}

// All state comes from the delegate. Opening the window never requests access.
final class SetupWindow: NSWindow {
  let microphone = NSButton(title: "", target: nil, action: nil)
  let accessibility = NSButton(title: "", target: nil, action: nil)
  let transcription = NSButton(title: "", target: nil, action: nil)
  let modes = NSButton(title: "Edit Defaults…", target: nil, action: nil)
  private let modeDetail = NSTextField(labelWithString: "")
  let shortcut = NSPopUpButton()
  let keyboard = NSButton(title: "Keyboard Settings…", target: nil, action: nil)
  private lazy var globeRow = Self.row(
    "globe", "Globe key in macOS",
    NSTextField(labelWithString: "Choose “Do Nothing” for the 🌐 key."), keyboard)
  let paste = NSButton(checkboxWithTitle: "Paste on release", target: nil, action: nil)
  private let instructions = NSTextField(labelWithString: "")
  private let micDetail = NSTextField(labelWithString: "")
  private let accessDetail = NSTextField(labelWithString: "")
  private let keyDetail = NSTextField(labelWithString: "")
  private let transcriptionDetail = NSTextField(labelWithString: "")

  init(icon: NSImage) {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 546, height: 552),
      styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
    isReleasedWhenClosed = false
    title = "Set Up VoiceDrop"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isMovableByWindowBackground = true

    let logo = NSImageView(image: icon)
    logo.imageScaling = .scaleProportionallyUpOrDown
    logo.setAccessibilityElement(false)
    logo.widthAnchor.constraint(equalToConstant: 68).isActive = true
    logo.heightAnchor.constraint(equalToConstant: 68).isActive = true
    let name = NSTextField(labelWithString: "VoiceDrop")
    name.font = .systemFont(ofSize: 25, weight: .bold)
    instructions.textColor = .secondaryLabelColor
    instructions.maximumNumberOfLines = 2
    let header = NSStackView(views: [logo, Self.column([name, instructions], spacing: 4)])
    header.distribution = .fill
    header.spacing = 12

    shortcut.autoenablesItems = false
    shortcut.addItem(withTitle: "Choose…")
    shortcut.item(at: 0)?.isEnabled = false
    for choice in ShortcutChoice.allCases {
      shortcut.addItem(withTitle: choice.spoken)
      shortcut.lastItem?.representedObject = choice.rawValue
    }
    shortcut.setAccessibilityLabel("Recording shortcut")
    keyboard.setAccessibilityHelp("Set the Fn or Globe key to Do Nothing in Keyboard settings.")
    let rows = Self.column(
      [
        Self.row("keyboard", "Recording shortcut", keyDetail, shortcut),
        Self.row("mic.fill", "Microphone", micDetail, microphone),
        Self.row("accessibility", "Accessibility", accessDetail, accessibility),
        globeRow,
        Self.row("text.bubble", "Transcription", transcriptionDetail, transcription),
        Self.row("slider.horizontal.3", "Paste modes", modeDetail, modes),
      ], spacing: 0)
    let group = NSBox()
    group.boxType = .custom
    group.borderWidth = 1
    group.cornerRadius = 12
    group.borderColor = .separatorColor
    group.fillColor = .controlBackgroundColor
    rows.translatesAutoresizingMaskIntoConstraints = false
    group.contentView?.addSubview(rows)
    rows.centerXAnchor.constraint(equalTo: group.centerXAnchor).isActive = true
    rows.centerYAnchor.constraint(equalTo: group.centerYAnchor).isActive = true
    group.widthAnchor.constraint(equalToConstant: 490).isActive = true
    group.heightAnchor.constraint(equalTo: rows.heightAnchor, constant: 6).isActive = true

    let privacy = NSTextField(
      labelWithString:
        "Clips replace the clipboard and move to the Bin after \(Clips.days) days on this Mac.")
    privacy.font = .systemFont(ofSize: 12)
    privacy.textColor = .secondaryLabelColor
    let options = Self.column([paste, privacy], spacing: 5)
    let tray = NSImageView()
    tray.image = NSImage(systemSymbolName: "waveform.circle", accessibilityDescription: "Waveform")
    tray.contentTintColor = .secondaryLabelColor
    let hint = NSTextField(labelWithString: "Find VoiceDrop in your menu bar.")
    hint.textColor = .secondaryLabelColor
    let done = NSButton(title: "Done", target: self, action: #selector(performClose(_:)))
    done.keyEquivalent = "\r"
    done.widthAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
    let footer = NSStackView(views: [tray, hint, NSView(), done])
    footer.widthAnchor.constraint(equalToConstant: 490).isActive = true

    let body = Self.column([header, group, options, footer], spacing: 16)
    body.translatesAutoresizingMaskIntoConstraints = false
    guard let contentView else { return }
    contentView.addSubview(body)
    NSLayoutConstraint.activate([
      body.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
      body.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 33),
    ])
    initialFirstResponder = microphone
  }

  private static func column(_ children: [NSView], spacing: CGFloat) -> NSStackView {
    let stack = NSStackView(views: children)
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.distribution = .fill
    stack.spacing = spacing
    return stack
  }

  private static func row(
    _ symbol: String, _ title: String, _ detail: NSTextField, _ action: NSButton
  ) -> NSStackView {
    let icon = NSImageView()
    icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    icon.symbolConfiguration = .init(pointSize: 18, weight: .medium)
    icon.contentTintColor = .secondaryLabelColor
    icon.widthAnchor.constraint(equalToConstant: 24).isActive = true
    let heading = NSTextField(labelWithString: title)
    heading.font = .systemFont(ofSize: 13, weight: .semibold)
    detail.font = .systemFont(ofSize: 12)
    detail.textColor = .secondaryLabelColor
    let row = NSStackView(views: [icon, column([heading, detail], spacing: 3), NSView(), action])
    row.distribution = .fill
    row.spacing = 9
    row.widthAnchor.constraint(equalToConstant: 460).isActive = true
    row.heightAnchor.constraint(equalToConstant: 62).isActive = true
    return row
  }

  func refresh(_ state: SetupStatus, active: ShortcutChoice?, voiceOver: Bool, note: String?) {
    func update(_ button: NSButton, action: SetupStatus.Action, permission: String, text: String) {
      button.title = action.rawValue
      button.isEnabled = action != .off
      button.setAccessibilityLabel("\(permission), \(action.rawValue)")
      button.setAccessibilityHelp(text)
    }
    let showGlobe = state.fn?.systemActionOff == false
    globeRow.isHidden = !showGlobe
    let height: CGFloat = showGlobe ? 614 : 552
    if contentView?.bounds.height != height { setContentSize(NSSize(width: 546, height: height)) }
    instructions.stringValue = state.instructions(active: active)
    micDetail.stringValue = state.micDetail
    accessDetail.stringValue = state.accessDetail
    update(microphone, action: state.micAction, permission: "Microphone", text: state.micDetail)
    update(
      accessibility, action: state.accessAction, permission: "Accessibility",
      text: state.accessDetail
    )
    transcriptionDetail.stringValue = state.transcriptionDetail
    update(
      transcription, action: state.transcriptionAction, permission: "Transcription",
      text: state.transcriptionDetail)
    modeDetail.stringValue =
      state.transcribing
      ? (active == .fn
        ? "Tap Control or click the mode icon."
        : "Click the mode icon while recording.")
      : "Voice only. Turn on transcription for text."
    modes.setAccessibilityLabel("Edit paste mode defaults")
    modes.setAccessibilityHelp(modeDetail.stringValue)
    paste.state = state.pasteOnRelease ? .on : .off
    for (index, choice) in ShortcutChoice.allCases.enumerated() {
      shortcut.item(at: index + 1)?.isEnabled = choice.allowed(voiceOver: voiceOver)
    }
    let selected = state.fn == nil ? active : .fn
    shortcut.selectItem(withTitle: selected?.spoken ?? "Choose…")
    if let note {
      keyDetail.stringValue = note
    } else if state.fn != nil {
      keyDetail.stringValue = "If another app uses Fn, switch keys."
    } else {
      keyDetail.stringValue =
        voiceOver ? "VoiceOver uses Control Option." : "Press Esc while recording to discard."
    }
    shortcut.setAccessibilityHelp(instructions.stringValue + " " + keyDetail.stringValue)
  }

  // Say where audio goes before anything can be sent there.
  static func keyRequest(saved: Bool) -> (alert: NSAlert, field: NSSecureTextField) {
    let alert = NSAlert()
    alert.messageText = "Transcribe with ElevenLabs"
    alert.informativeText =
      "For text modes, VoiceDrop sends your audio and dictionary to ElevenLabs while you speak or on release. Switching to Voice only stops streaming but can’t undo earlier uploads. "
      + "They may keep them and charge your account.\n\n"
      + "Use your own API key. It stays in your keychain on this Mac."
    alert.addButton(withTitle: saved ? "Save" : "Turn On")
    alert.addButton(withTitle: "Cancel")
    if saved { alert.addButton(withTitle: "Remove Key") }
    let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    field.placeholderString = saved ? "Key saved. Paste a new one to replace it." : "API key"
    field.setAccessibilityLabel("ElevenLabs API key")
    alert.accessoryView = field
    alert.window.initialFirstResponder = field
    // An open key request must not stop someone quitting, logging out or updating.
    alert.window.preventsApplicationTerminationWhenModal = false
    return (alert, field)
  }

  func askForKey(saved: Bool, done: @escaping (KeyChoice) -> Void) {
    let (alert, field) = Self.keyRequest(saved: saved)
    alert.beginSheetModal(for: self) { response in
      let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      switch response {
      case .alertFirstButtonReturn where saved || !key.isEmpty:
        done(.turnOn(key.isEmpty ? nil : key))
      case .alertThirdButtonReturn: done(.remove)
      default: done(.cancel)
      }
    }
  }
}
