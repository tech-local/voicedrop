import AppKit

final class ModeSettings: NSWindow {
  let client = NSPopUpButton()
  let model = NSPopUpButton()
  let mode = NSPopUpButton()
  let reset = NSButton(title: "Reset All", target: nil, action: nil)
  private let saved = NSPopUpButton(frame: .zero, pullsDown: true)
  private let result = NSTextField(labelWithString: "")
  private let rules: ModeRules
  private let transcribing: Bool

  private var selection: ModeContext {
    ModeContext(
      bundle: Client.allCases[client.indexOfSelectedItem].rawValue,
      model: model.titleOfSelectedItem)
  }

  init(rules: ModeRules, recent: ModeContext?, transcribing: Bool) {
    self.rules = rules
    self.transcribing = transcribing
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 520, height: 482),
      styleMask: [.titled], backing: .buffered, defer: false)
    title = "Paste Modes"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    preventsApplicationTerminationWhenModal = false
    isReleasedWhenClosed = false

    func label(
      _ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular,
      secondary: Bool = false
    ) -> NSTextField {
      let view = NSTextField(labelWithString: text)
      view.font = .systemFont(ofSize: size, weight: weight)
      view.textColor = secondary ? .secondaryLabelColor : .labelColor
      view.maximumNumberOfLines = 3
      return view
    }
    func row(_ items: NSView...) -> NSStackView {
      let stack = NSStackView(views: items)
      stack.distribution = .fill
      stack.widthAnchor.constraint(equalToConstant: 464).isActive = true
      return stack
    }
    func column(_ items: [NSView], spacing: CGFloat) -> NSStackView {
      let stack = NSStackView(views: items)
      stack.orientation = .vertical
      stack.alignment = .leading
      stack.spacing = spacing
      return stack
    }
    func control(_ name: String, _ button: NSPopUpButton, _ action: Selector) -> NSStackView {
      button.target = self
      button.action = action
      button.setAccessibilityLabel(name)
      button.widthAnchor.constraint(equalToConstant: 290).isActive = true
      return row(label(name, weight: .medium), NSView(), button)
    }

    saved.target = self
    saved.action = #selector(revisit)
    saved.setAccessibilityLabel("Saved choices")
    saved.widthAnchor.constraint(equalToConstant: 170).isActive = true
    let header = row(label("Paste modes", size: 22, weight: .bold), NSView(), saved)
    let defaults = column(
      [
        label("Automatic defaults", weight: .semibold),
        row(
          label("GPT-6.3 Astra in Codex or ChatGPT"), NSView(), label("Voice only", weight: .medium)
        ),
        row(
          label("Other routes, including OpenCode and T3 Code"), NSView(),
          label("Text only", weight: .medium)),
        label(
          "If the model is unknown, the meter changes just this recording.", size: 12,
          secondary: true),
      ], spacing: 6)

    client.addItems(withTitles: Client.allCases.map(\.name))
    model.addItems(withTitles: ModelPicker.models)
    mode.addItems(withTitles: ["Auto"] + PasteMode.allCases.map(\.title))
    mode.setAccessibilityHelp("Select Auto to remove the saved choice for this app and model.")
    if let app = recent?.client { client.selectItem(withTitle: app.name) }
    if let name = recent?.model { model.selectItem(withTitle: name) }
    let context: String
    if let recent {
      let app = recent.client?.name ?? "Other app"
      context = "Last recording · " + app + " · " + (recent.model ?? "Model unknown")
    } else {
      context = "Choose a default for one app and model, across thinking levels."
    }
    let controls = column(
      [
        label(context, size: 12, secondary: true),
        control("App", client, #selector(refresh)),
        control("Model", model, #selector(refresh)),
        control("Paste mode", mode, #selector(change)),
        result,
      ], spacing: 9)
    result.font = .systemFont(ofSize: 12, weight: .medium)
    result.textColor = .secondaryLabelColor

    let explanation = label(
      "Tap Control while holding Fn or click the meter. VoiceDrop remembers\nyour choice for this app and model at every thinking level. Voice + text\npastes the recording and a .txt file. Text only pastes plain words.",
      size: 12, secondary: true)
    reset.target = self
    reset.action = #selector(resetAll)
    reset.setAccessibilityHelp("Restore automatic defaults, including earlier app choices.")
    let done = NSButton(title: "Done", target: self, action: #selector(closeSheet))
    done.keyEquivalent = "\r"
    done.widthAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
    let line = NSBox()
    line.boxType = .separator
    line.widthAnchor.constraint(equalToConstant: 464).isActive = true
    let stack = column(
      [header, defaults, line, controls, explanation, row(reset, NSView(), done)], spacing: 18)
    stack.translatesAutoresizingMaskIntoConstraints = false
    if let view = contentView {
      view.addSubview(stack)
      NSLayoutConstraint.activate([
        stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
        stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      ])
    }
    initialFirstResponder = client
    refresh()
  }

  @objc private func refresh() {
    let context = selection
    mode.item(at: 0)?.title = "Auto · " + context.automatic.title
    mode.selectItem(
      at: rules.override(context).flatMap { PasteMode.allCases.firstIndex(of: $0) }.map { $0 + 1 }
        ?? 0)
    result.stringValue =
      transcribing
      ? "Next recording here · " + rules.preferred(context).title
      : "Transcription is off. All recordings use Voice only until it’s on."
    let entries = rules.saved
    saved.removeAllItems()
    saved.addItem(withTitle: "Saved choices (\(entries.count))")
    for entry in entries {
      guard let app = entry.client, let model = entry.model else { continue }
      saved.addItem(withTitle: app.name + " · " + model + " · " + rules.preferred(entry).title)
      saved.lastItem?.representedObject = entry
    }
    saved.isEnabled = !entries.isEmpty
    reset.isEnabled = !entries.isEmpty || rules.hasLegacy
  }

  @objc private func revisit() {
    guard let entry = saved.selectedItem?.representedObject as? ModeContext,
      let app = entry.client, let name = entry.model
    else { return }
    client.selectItem(withTitle: app.name)
    model.selectItem(withTitle: name)
    refresh()
  }

  @objc private func change() {
    let index = mode.indexOfSelectedItem
    rules.set(index > 0 ? PasteMode.allCases[index - 1] : nil, for: selection)
    refresh()
  }

  @objc private func resetAll() {
    rules.reset()
    refresh()
  }

  @objc private func closeSheet() { sheetParent?.endSheet(self) }
  override func cancelOperation(_ sender: Any?) { closeSheet() }
}
