import AppKit
import ApplicationServices
import Carbon

enum Paste {
  enum Readiness { case wait, copy, send }

  // Don't turn ⌘V into another app's shortcut if Space is released before the modifiers.
  static func readiness(flags: CGEventFlags, elapsed: TimeInterval) -> Readiness {
    let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
    if elapsed >= 1.25 { return .copy }
    return flags.intersection(modifiers).isEmpty ? .send : .wait
  }

  static var trusted: Bool { AXIsProcessTrusted() && CGPreflightPostEventAccess() }

  // Keep a Finder-compatible file on this Mac. Never read the user's previous clipboard.
  static func copy(_ file: URL, board: NSPasteboard = .general) -> Int? {
    copy([file], board: board)
  }

  static func copy(_ files: [URL], board: NSPasteboard = .general) -> Int? {
    guard !files.isEmpty, files.allSatisfy(Clips.readable) else { return nil }
    return write(files.map(\.absoluteString), as: .fileURL, to: board)
  }

  static func copy(text: String, board: NSPasteboard = .general) -> Int? {
    write([text], as: .string, to: board)
  }

  private static func write(
    _ values: [String], as type: NSPasteboard.PasteboardType, to board: NSPasteboard
  ) -> Int? {
    let items = values.map { value in
      let item = NSPasteboardItem()
      item.setString(value, forType: type)
      return item
    }
    let stamp = board.prepareForNewContents(with: [.currentHostOnly])
    guard board.writeObjects(items), board.changeCount == stamp else { return nil }
    return stamp
  }

  static func send(to pid: pid_t) -> Bool {
    guard let source = CGEventSource(stateID: .privateState),
      let down = CGEvent(
        keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
      let up = CGEvent(
        keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
    else { return false }
    for event in [down, up] {
      event.flags = .maskCommand
      event.postToPid(pid)
    }
    return true
  }
}

// A PID alone cannot establish which window or field will receive the paste.
struct Focus<Element: Equatable>: Equatable {
  let pid: pid_t
  let window: Element?
  let field: Element?
  var model: String?
  var failed = false

  func matches(_ other: Self) -> Bool {
    !failed && (window != nil || field != nil) && self == other
  }

  // Only a missing model can be filled in. A different field, window,
  // process or failed lookup must still block an automatic paste.
  func retryResult(_ next: Self?) -> Self? {
    guard model == nil, field != nil, var comparison = next else { return nil }
    comparison.model = nil
    return matches(comparison) ? next : nil
  }
}

final class Destination {
  let pid: pid_t
  private var start: Focus<AXUIElement>?

  private let client: Client?

  init?(app: NSRunningApplication?, inspectModel: Bool) {
    guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
      return nil
    }
    pid = app.processIdentifier
    client = inspectModel ? app.bundleIdentifier.flatMap(Client.init) : nil
  }

  // Keep AX calls off the event loop, including the final check before ⌘V.
  private func inspect(_ done: @escaping (Focus<AXUIElement>?) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async { [pid, client] in
      let app = AXUIElementCreateApplication(pid)
      AXUIElementSetMessagingTimeout(app, 0.06)
      var failed = false
      func element(_ attribute: String) -> AXUIElement? {
        var object: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, attribute as CFString, &object)
        if status == .attributeUnsupported || status == .noValue { return nil }
        guard status == .success, let value = object, CFGetTypeID(value) == AXUIElementGetTypeID()
        else {
          failed = true
          return nil
        }
        return (value as! AXUIElement)
      }
      func focus() -> Focus<AXUIElement> {
        Focus(
          pid: pid, window: element(kAXFocusedWindowAttribute),
          field: element(kAXFocusedUIElementAttribute), failed: failed)
      }
      var current: Focus<AXUIElement>? = focus()
      if current?.failed == false, let client, let field = current?.field {
        let model = ModelPicker.selected(near: field, client: client)
        // The user might have changed fields during the lookup.
        current = current == focus() ? current : nil
        current?.model = model
      }
      let snapshot = current
      DispatchQueue.main.async {
        done(NSWorkspace.shared.frontmostApplication?.processIdentifier == pid ? snapshot : nil)
      }
    }
  }

  func capture(_ done: @escaping (String?) -> Void) {
    inspect { [self] snapshot in
      // A composer can be rebuilding its controls after the last attachment.
      // Retry once inside the existing deadline, keeping the original focus.
      guard let snapshot, !snapshot.failed, snapshot.field != nil, snapshot.model == nil,
        client == .codex || client == .chatGPT || client == .t3
      else {
        start = snapshot
        return done(snapshot?.model)
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [self] in
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
          return done(nil)
        }
        inspect { [self] next in
          start = snapshot.retryResult(next)
          done(start?.model)
        }
      }
    }
  }

  func check(_ done: @escaping (Bool) -> Void) {
    guard let start, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
    else { return done(false) }
    inspect { current in done(current.map(start.matches) == true) }
  }
}
