import AVFoundation
import AppKit

struct SetupStatus: Equatable {
  enum Action: String {
    case request = "Allow…"
    case settings = "Open Settings…"
    case granted = "Manage…"
    case off = "Off"
  }
  var microphone: AVAuthorizationStatus
  var pasteOnRelease: Bool
  var trusted: Bool
  var pasteRequested = false

  var instructions: String {
    let start = "Hold your shortcut and wait for the meter to move.\n"
    switch pasteAction {
    case .granted: return start + "Speak, then release to paste. You choose when to send."
    case .request: return start + "Speak, then release. VoiceDrop can paste into your draft."
    default: return start + "Speak, then release. Paste with ⌘V when you’re ready."
    }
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

  var pasteAction: Action {
    guard pasteOnRelease else { return .off }
    return trusted ? .granted : (pasteRequested ? .settings : .request)
  }

  var pasteDetail: String {
    switch pasteAction {
    case .granted: return "Allowed. VoiceDrop presses ⌘V for you."
    case .off: return "Copy only. Press ⌘V to paste the file."
    case .settings: return "Enable VoiceDrop or paste with ⌘V."
    case .request: return "Optional. Without access, paste with ⌘V."
    }
  }
}

// All state comes from the delegate. Opening the window never requests access.
final class SetupWindow: NSWindow {
  let microphone = NSButton(title: "", target: nil, action: nil)
  let accessibility = NSButton(title: "", target: nil, action: nil)
  let shortcut = NSPopUpButton()
  let paste = NSButton(checkboxWithTitle: "Paste on release", target: nil, action: nil)
  private let instructions = NSTextField(labelWithString: "")
  private let micDetail = NSTextField(labelWithString: "")
  private let pasteDetail = NSTextField(labelWithString: "")
  private let keyDetail = NSTextField(labelWithString: "")

  init(icon: NSImage) {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 546, height: 428),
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
    let rows = Self.column(
      [
        Self.row("keyboard", "Recording shortcut", keyDetail, shortcut),
        Self.row("mic.fill", "Microphone", micDetail, microphone),
        Self.row("accessibility", "Accessibility", pasteDetail, accessibility),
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
    group.heightAnchor.constraint(equalToConstant: 192).isActive = true

    let privacy = NSTextField(
      labelWithString:
        "Clips replace the clipboard and move to the Bin after 7 days on this Mac.")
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
    instructions.stringValue = state.instructions
    micDetail.stringValue = state.micDetail
    pasteDetail.stringValue = state.pasteDetail
    update(microphone, action: state.micAction, permission: "Microphone", text: state.micDetail)
    update(
      accessibility, action: state.pasteAction, permission: "Accessibility", text: state.pasteDetail
    )
    paste.state = state.pasteOnRelease ? .on : .off
    for (index, choice) in ShortcutChoice.allCases.enumerated() {
      shortcut.item(at: index + 1)?.isEnabled = choice.allowed(voiceOver: voiceOver)
    }
    shortcut.selectItem(withTitle: active?.spoken ?? "Choose…")
    keyDetail.stringValue =
      note
      ?? (voiceOver ? "VoiceOver uses Control Option." : "Press Esc while recording to discard.")
    shortcut.setAccessibilityHelp(keyDetail.stringValue)
  }
}
