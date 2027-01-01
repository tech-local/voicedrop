import ApplicationServices
import Foundation

// Search only the editor's immediate control strip, with room for one
// wrapper and a toolbar. Never walk the window, web area or conversation.
struct PickerReader<Node: Equatable> {
  let role: (Node) -> String?
  let parent: (Node) -> Node?
  let children: (Node) -> [Node]
  let isModelButton: (Node) -> Bool
  let labels: (Node) -> [String]

  func model(near field: Node, client: Client? = nil) -> String? {
    guard let focused = role(field), [kAXTextAreaRole, kAXTextFieldRole].contains(focused)
    else { return nil }
    var editor = field
    for _ in 0..<2 {
      guard let strip = parent(editor), role(strip) == kAXGroupRole else { return nil }
      let items = children(strip)
      guard let fieldIndex = items.firstIndex(of: editor) else { return nil }
      let kinds = items.map(role)
      // The desktop OpenAI composer exposes no AXIdentifier on its model
      // popup. The preceding provider image distinguishes it from the
      // permissions menu. Never inspect that other popup or guess by title.
      let openAI = client == .codex || client == .chatGPT
      // A row of attachments may precede the editor. Ignore only groups
      // before it, without inspecting their contents or widening the lookup.
      let composer =
        openAI && editor == field && kinds.prefix(fieldIndex).allSatisfy { $0 == kAXGroupRole }
        && kinds.dropFirst(fieldIndex).starts(with: [
          kAXTextAreaRole, kAXButtonRole, kAXPopUpButtonRole,
          kAXImageRole, kAXPopUpButtonRole, kAXButtonRole,
        ])
      // T3 Code wraps the editor, then exposes Attach, Model, Submit.
      // Only this exact strip qualifies without an accessibility marker.
      let t3 =
        client == .t3 && items.first == editor
        && kinds == [kAXGroupRole, kAXButtonRole, kAXPopUpButtonRole, kAXButtonRole]
      var matches = Set<String>()
      func check(_ item: Node, _ kind: String?, known: Bool = false) {
        guard kind == kAXPopUpButtonRole || kind == kAXMenuButtonRole || kind == kAXButtonRole,
          known || isModelButton(item)
        else { return }
        matches.formUnion(labels(item).compactMap(ModelPicker.match))
      }
      for (i, item) in items.enumerated() where item != editor {
        if kinds[i] == kAXToolbarRole {
          for control in children(item) { check(control, role(control)) }
        } else {
          check(item, kinds[i], known: (composer && i == fieldIndex + 4) || (t3 && i == 2))
        }
      }
      if !matches.isEmpty { return matches.count == 1 ? matches.first : nil }
      editor = strip
    }
    return nil
  }
}

extension ModelPicker {
  static func selected(near field: AXUIElement, client: Client) -> String? {
    let deadline = ProcessInfo.processInfo.systemUptime + 0.18
    var budget = 72
    var incomplete = false
    func allow(_ node: AXUIElement) -> Bool {
      guard budget > 0, ProcessInfo.processInfo.systemUptime < deadline else {
        incomplete = true
        return false
      }
      budget -= 1
      AXUIElementSetMessagingTimeout(node, 0.035)
      return true
    }
    func read(_ node: AXUIElement, _ name: String) -> CFTypeRef? {
      guard allow(node) else { return nil }
      var value: CFTypeRef?
      let result = AXUIElementCopyAttributeValue(node, name as CFString, &value)
      if result == .cannotComplete || result == .invalidUIElement { incomplete = true }
      return result == .success ? value : nil
    }
    let picker = PickerReader<AXUIElement>(
      role: { read($0, kAXRoleAttribute) as? String },
      parent: {
        guard let value = read($0, kAXParentAttribute), CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
      },
      children: { node in
        guard allow(node) else { return [] }
        var items: CFArray?
        guard
          AXUIElementCopyAttributeValues(node, kAXChildrenAttribute as CFString, 0, 17, &items)
            == .success,
          let children = items as? [AXUIElement], children.count <= 16
        else {
          incomplete = true
          return []
        }
        return children
      },
      isModelButton: {
        if let id = read($0, kAXIdentifierAttribute) as? String,
          [
            "model-picker", "model-selector", "model-switcher", "model-button", "modelPicker",
            "modelSelector", "select-model", "chat.modelPicker",
          ].contains(id)
        {
          return true
        }
        guard let help = read($0, kAXHelpAttribute) as? String, help.utf8.count <= 40 else {
          return false
        }
        return [
          "model", "choose model", "select model", "switch model", "change model", "pick model",
          "select language model", "switch language model",
        ].contains(help.lowercased())
      },
      labels: { node in
        [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { read(node, $0) as? String }
      })
    let model = picker.model(near: field, client: client)
    return incomplete ? nil : model
  }
}
