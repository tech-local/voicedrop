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
      item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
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

  func matches(_ other: Self) -> Bool {
    (window != nil || field != nil) && self == other
  }
}

final class Destination {
  let pid: pid_t
  private var start: Focus<AXUIElement>?

  private static func focus(_ pid: pid_t) -> Focus<AXUIElement> {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.12)
    func element(_ attribute: String) -> AXUIElement? {
      var object: CFTypeRef?
      guard AXUIElementCopyAttributeValue(app, attribute as CFString, &object) == .success,
        let value = object, CFGetTypeID(value) == AXUIElementGetTypeID()
      else { return nil }
      return (value as! AXUIElement)
    }
    return Focus(
      pid: pid, window: element(kAXFocusedWindowAttribute),
      field: element(kAXFocusedUIElementAttribute))
  }

  init?() {
    guard let app = NSWorkspace.shared.frontmostApplication,
      app.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else { return nil }
    pid = app.processIdentifier
    // An unresponsive target must not delay key-up. Only request opaque focus identities.
    DispatchQueue.global(qos: .userInitiated).async { [weak self, pid] in
      let focus = Self.focus(pid)
      DispatchQueue.main.async { [weak self] in self?.start = focus }
    }
  }

  func isCurrent() -> Bool {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
      let start, start.matches(Self.focus(pid))
    else { return false }
    return NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
  }
}
