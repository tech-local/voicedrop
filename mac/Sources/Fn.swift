import AppKit
import Carbon

// Fn is also part of Fn–Delete, Fn–arrows and system shortcuts. Start only when it is held alone.
// After that other keys are ignored, so a bumped key can't lose a note. Only Esc discards one.
struct FnGate {
  enum Change { case press, release, escape }
  private enum State: Equatable {
    case idle
    case waiting(TimeInterval)
    case recording(TimeInterval)
    case ignored
  }
  static let delay: TimeInterval = 0.15
  private var state = State.idle
  var isIdle: Bool { state == .idle }

  mutating func update(
    held: Bool, alone: Bool, lastKey: TimeInterval, escape: Bool, now: TimeInterval
  ) -> Change? {
    switch state {
    case .idle:
      if held { state = alone ? .waiting(now) : .ignored }
    case .waiting(let start):
      if !held {
        state = .idle
      } else if !alone || lastKey > start {
        state = .ignored
      } else if now - start >= Self.delay {
        state = .recording(start)
        return .press
      }
    case .recording(let start):
      if !held {
        state = .idle
        return .release
      }
      if escape && lastKey > start {
        state = .ignored
        return .escape
      }
    case .ignored:
      if !held { state = .idle }
    }
    return nil
  }

  mutating func reset() { state = .idle }
}

// Carbon can't register a bare modifier. This watches modifiers and Esc, never typed keys.
final class FnKey {
  private var monitors: [Any] = []
  private var gate = FnGate()
  private var poll: Timer?
  private let changed: (FnGate.Change) -> Void

  // macOS has its own action for this key, such as the emoji picker. Zero is Do Nothing.
  static var systemActionOff: Bool {
    CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString)
      as? Int == 0
  }

  init?(changed: @escaping (FnGate.Change) -> Void) {
    self.changed = changed
    guard AXIsProcessTrusted() else { return nil }
    let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] in
      self?.receive($0)
    }
    let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] in
      self?.receive($0)
      return $0
    }
    monitors = [global, local].compactMap { $0 }
    guard monitors.count == 2 else { return nil }
  }

  private func receive(_ event: NSEvent) {
    guard event.keyCode == UInt16(kVK_Function) else { return }
    step(held: event.modifierFlags.contains(.function))
  }

  private func step(held: Bool) {
    let others: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
    let flags = CGEventSource.flagsState(.combinedSessionState)
    let now = ProcessInfo.processInfo.systemUptime
    // How long ago any key went down, not which one. Hardware only, so our own ⌘V doesn't count.
    let quiet = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
    let change = gate.update(
      held: held, alone: flags.isDisjoint(with: others), lastKey: now - quiet,
      escape: CGEventSource.keyState(.hidSystemState, key: CGKeyCode(kVK_Escape)), now: now)
    if gate.isIdle {
      poll?.invalidate()
      poll = nil
    } else if poll == nil {
      let timer = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
        // Key-up is primary. This catches a release lost to a focus change.
        self?.step(
          held: CGEventSource.flagsState(.combinedSessionState).contains(.maskSecondaryFn)
            || CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_Function)))
      }
      poll = timer
      RunLoop.main.add(timer, forMode: .common)
    }
    if let change { changed(change) }
  }

  func reset() {
    poll?.invalidate()
    poll = nil
    gate.reset()
  }

  deinit {
    poll?.invalidate()
    monitors.forEach { NSEvent.removeMonitor($0) }
  }
}
