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

  func model(near field: Node) -> String? {
    guard let focused = role(field), [kAXTextAreaRole, kAXTextFieldRole].contains(focused)
    else { return nil }
    var editor = field
    for _ in 0..<2 {
      guard let strip = parent(editor), role(strip) == kAXGroupRole else { return nil }
      let items = children(strip)
      guard items.contains(editor) else { return nil }
      var matches = Set<String>()
      func check(_ item: Node, _ kind: String?) {
        guard
          kind == kAXPopUpButtonRole || kind == kAXMenuButtonRole
            || (kind == kAXButtonRole && isModelButton(item))
        else { return }
        matches.formUnion(labels(item).compactMap(ModelPicker.match))
      }
      for item in items where item != editor {
        let kind = role(item)
        if kind == kAXToolbarRole {
          for control in children(item) { check(control, role(control)) }
        } else {
          check(item, kind)
        }
      }
      if !matches.isEmpty { return matches.count == 1 ? matches.first : nil }
      editor = strip
    }
    return nil
  }
}

extension ModelPicker {
  static func selected(near field: AXUIElement) -> String? {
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
        guard let id = read($0, kAXIdentifierAttribute) as? String else { return false }
        return ["model-picker", "model-selector", "model-switcher", "model-button"].contains(id)
      },
      labels: { node in
        [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { read(node, $0) as? String }
      })
    let model = picker.model(near: field)
    return incomplete ? nil : model
  }
}
