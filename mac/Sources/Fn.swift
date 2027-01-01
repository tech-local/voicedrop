import AppKit
import Carbon

// Fn is also part of Fn–Delete, Fn–arrows and system shortcuts. Start only when it is held alone.
// Once recording, Control cycles the mode and Esc discards. A bumped key can't lose a note.
struct FnGate {
  enum Change { case press, release, escape, cycle }
  enum Control { case pass, cycle, consume }
  private enum State: Equatable {
    case idle
    case waiting(TimeInterval)
    case recording(TimeInterval)
    case ignored
  }
  static let delay: TimeInterval = 0.15
  static let others: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
  private var state = State.idle
  private var control: Control?
  var isIdle: Bool { state == .idle }
  var isWaiting: Bool {
    if case .waiting = state { return true }
    return false
  }
  var isRecording: Bool {
    if case .recording = state { return true }
    return false
  }

  // Left and right Control share a flag. Wait for both to lift before accepting another press.
  mutating func modifier(key: Int, flags: CGEventFlags) -> Control {
    if isWaiting && !flags.isDisjoint(with: Self.others) { state = .ignored }
    guard isRecording, flags.contains(.maskSecondaryFn) else { return .pass }
    guard key == kVK_Control || key == kVK_RightControl else {
      // If a chord exposed Control to the front app, let it see the release as well.
      if flags.contains(.maskControl) { control = .pass }
      return .pass
    }
    guard flags.contains(.maskControl) else {
      defer { control = nil }
      return control ?? .pass
    }
    if let control { return control }
    guard flags.intersection(Self.others) == .maskControl else {
      control = .pass
      return .pass
    }
    control = .consume
    return .cycle
  }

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
        reset()
        return .release
      }
      if escape && lastKey > start {
        finish()
        return .escape
      }
    case .ignored:
      if !held { state = .idle }
    }
    return nil
  }

  // An interruption can finish a take while Fn is still down.
  mutating func finish() {
    if !isIdle { state = .ignored }
    control = nil
  }

  mutating func reset() { self = FnGate() }
}

struct FnSettings: Equatable {
  let trusted: Bool
  let systemActionOff: Bool

  static var current: Self {
    // A missing preference isn't confirmation that the Globe key is set to Do Nothing.
    let action =
      CFPreferencesCopyAppValue(
        "AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int
    return Self(trusted: AXIsProcessTrusted(), systemActionOff: action == 0)
  }
}

// Carbon can't register a bare modifier. This watches modifiers and Esc, never typed keys.
final class FnKey {
  private var monitors: [Any] = []
  private var controlTap: CFMachPort?
  private var gate = FnGate()
  private var poll: Timer?
  private let changed: (FnGate.Change) -> Void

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
    let fn = event.keyCode == UInt16(kVK_Function)
    guard fn || gate.isWaiting else { return }
    let flags = CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue))
    if fn {
      step(held: flags.contains(.maskSecondaryFn), flags: flags)
    } else {
      // Catch short initial chords even if the other modifier is released between polls.
      _ = gate.modifier(key: Int(event.keyCode), flags: flags)
    }
  }

  // AppKit's global monitor cannot suppress events. Filter only modifier changes during a
  // live Fn recording. If macOS refuses, Fn keeps working and the selector remains clickable.
  var cyclingEnabled: Bool {
    get { controlTap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }
    set {
      // Disabling the selector must never disarm Fn release or rearm a timed-out hold.
      guard newValue else { return removeTap() }
      guard gate.isRecording, controlTap == nil, AXIsProcessTrusted(),
        let tap = CGEvent.tapCreate(
          tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
          eventsOfInterest: CGEventMask(1) << CGEventType.flagsChanged.rawValue,
          callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let key = Unmanaged<FnKey>.fromOpaque(context).takeUnretainedValue()
            return key.consume(type, event) ? nil : Unmanaged.passUnretained(event)
          }, userInfo: Unmanaged.passUnretained(self).toOpaque()),
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
      else { return }
      controlTap = tap
      CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }
  }

  private func consume(_ type: CGEventType, _ event: CGEvent) -> Bool {
    if type == .tapDisabledByTimeout, let controlTap {
      CGEvent.tapEnable(tap: controlTap, enable: true)
    }
    guard type == .flagsChanged else { return false }
    let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
    let action = gate.modifier(key: code, flags: event.flags)
    if action == .cycle { changed(.cycle) }
    return action != .pass
  }

  private func removeTap() {
    if let controlTap { CFMachPortInvalidate(controlTap) }
    controlTap = nil
  }

  private func step(held: Bool, flags: CGEventFlags) {
    let now = ProcessInfo.processInfo.systemUptime
    let escape =
      held && gate.isRecording
      && CGEventSource.keyState(.hidSystemState, key: CGKeyCode(kVK_Escape))
    // How long ago any key went down, not which one. Hardware only, so our own ⌘V doesn't count.
    let quiet =
      gate.isWaiting || escape
      ? CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) : .infinity
    let change = gate.update(
      held: held, alone: flags.isDisjoint(with: FnGate.others), lastKey: now - quiet,
      escape: escape, now: now)
    if gate.isIdle {
      poll?.invalidate()
      poll = nil
    } else if poll == nil {
      let timer = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
        // Key-up is primary. This catches a release lost to a focus change.
        let flags = CGEventSource.flagsState(.combinedSessionState)
        let held =
          flags.contains(.maskSecondaryFn)
          || CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_Function))
        self?.step(held: held, flags: flags)
      }
      poll = timer
      RunLoop.main.add(timer, forMode: .common)
    }
    if let change {
      if change == .release || change == .escape { removeTap() }
      changed(change)
    }
  }

  func reset() {
    // Keep polling an interrupted hold until physical release, including across sleep.
    removeTap()
    gate.finish()
  }

  deinit {
    removeTap()
    poll?.invalidate()
    for monitor in monitors { NSEvent.removeMonitor(monitor) }
  }
}
