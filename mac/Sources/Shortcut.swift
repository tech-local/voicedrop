import AppKit
import Carbon

enum ShortcutChoice: String, CaseIterable {
  case fn, controlOptionSpace, controlShiftSpace, controlShiftM, controlOptionM

  private var usesOption: Bool { self == .controlOptionSpace || self == .controlOptionM }
  private var space: Bool { self == .controlOptionSpace || self == .controlShiftSpace }
  private var key: String { space ? "Space" : "M" }
  var name: String { self == .fn ? "Fn" : (usesOption ? "⌃⌥" : "⌃⇧") + key }
  var spoken: String {
    self == .fn ? "Fn (Globe)" : (usesOption ? "Control Option " : "Control Shift ") + key
  }
  var code: UInt32 { UInt32(space ? kVK_Space : kVK_ANSI_M) }
  var modifiers: CGEventFlags {
    self == .fn ? .maskSecondaryFn : [.maskControl, usesOption ? .maskAlternate : .maskShift]
  }
  var carbonModifiers: UInt32 { UInt32(controlKey | (usesOption ? optionKey : shiftKey)) }
  var escapeModifiers: [UInt32] {
    // A plain Esc hotkey doesn't fire while Fn is down, and Esc would reach the app in front.
    self == .fn
      ? [UInt32(kEventKeyModifierFnMask | controlKey), UInt32(kEventKeyModifierFnMask), 0]
      : [carbonModifiers, UInt32(controlKey), UInt32(usesOption ? optionKey : shiftKey), 0]
  }

  func allowed(voiceOver: Bool) -> Bool { !voiceOver || !usesOption }
  func isHeld(in flags: CGEventFlags) -> Bool { flags.contains(modifiers) }

  static func pick(
    _ preferred: Self, voiceOver: Bool, current: Self? = nil, fnReady: Bool = false,
    register: (Self) -> Bool
  ) -> Self? {
    // Never fall back to a bare modifier. Keep a working chord while setting up Fn.
    if preferred == .fn {
      if fnReady && register(.fn) { return .fn }
      if let current, current != .fn, current.allowed(voiceOver: voiceOver) { return current }
    } else if preferred.allowed(voiceOver: voiceOver) && register(preferred) {
      return preferred
    }
    return allCases.first {
      $0 != .fn && $0 != preferred && $0.allowed(voiceOver: voiceOver) && register($0)
    }
  }
}

struct ShortcutPreference: Equatable {
  let choice: ShortcutChoice
  // Earlier versions let users explicitly choose Fn alongside a macOS action. Honour that choice.
  var legacyFn = false
  private static let automatic = "fnIfAvailable"

  static func load(from store: UserDefaults) -> Self {
    if let raw = store.string(forKey: "shortcut") {
      if raw == automatic { return Self(choice: .fn) }
      let saved = ShortcutChoice(rawValue: raw) ?? .controlOptionSpace
      return Self(choice: saved, legacyFn: saved == .fn)
    }
    // Before 1.2.2, opening setup without picking a shortcut left no saved preference.
    if store.bool(forKey: "openedSetup") { return Self(choice: .controlOptionSpace) }
    let initial = Self(choice: .fn)
    initial.save(to: store)
    return initial
  }

  func save(to store: UserDefaults) {
    let value = choice == .fn && !legacyFn ? Self.automatic : choice.rawValue
    store.set(value, forKey: "shortcut")
  }

  func canUseFn(_ settings: FnSettings?) -> Bool {
    guard choice == .fn, let settings else { return false }
    return settings.trusted && (settings.systemActionOff || legacyFn)
  }
}

// Keep the physical key separate from the recording. Esc must not let key repeat start a new take.
struct ShortcutLatch {
  private var held = false
  mutating func update(_ down: Bool) -> Bool {
    guard down != held else { return false }
    held = down
    return true
  }
  mutating func reset() { held = false }
}

private let signature: OSType = 0x5644_5250
final class Shortcut {
  private var handle: EventHandlerRef?
  private var sequence: UInt32 = 0
  private var latch = ShortcutLatch()
  private var releaseCheck: Timer?
  private var shortcut: (id: UInt32, ref: EventHotKeyRef)?
  private var escapes: [UInt32: EventHotKeyRef] = [:]
  private var fn: FnKey?
  private(set) var active: ShortcutChoice?
  var pressed: (Bool) -> Void = { _ in }
  var cancel: () -> Void = {}
  var cycle: () -> Void = {}
  var cyclingEnabled: Bool {
    get { fn?.cyclingEnabled ?? false }
    set { fn?.cyclingEnabled = newValue }
  }
  // Esc while Fn is held. The Esc hotkey can report the same press.
  var escaped: () -> Void = {}

  init() {
    var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
    }
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }
        var key = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr, key.signature == signature
        else {
          return OSStatus(eventNotHandledErr)
        }
        let this = Unmanaged<Shortcut>.fromOpaque(context).takeUnretainedValue()
        let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
        if key.id == this.shortcut?.id {
          this.transition(down)
        } else if down && this.escapes[key.id] != nil {
          this.cancel()
        }
        return noErr
      }, 2, &events, Unmanaged.passUnretained(self).toOpaque(), &handle)
  }

  private func transition(_ down: Bool) {
    guard let active, latch.update(down) else { return }
    if down {
      // Carbon key-up is primary. Also stop on either modifier release, even if focus changed.
      let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
        if !active.isHeld(in: CGEventSource.flagsState(.combinedSessionState)) {
          self?.transition(false)
        }
      }
      releaseCheck = timer
      RunLoop.main.add(timer, forMode: .common)
    } else {
      reset()
    }
    pressed(down)
  }

  func reset() {
    releaseCheck?.invalidate()
    releaseCheck = nil
    latch.reset()
    fn?.reset()
  }

  private func register(_ code: UInt32, _ flags: UInt32) -> (id: UInt32, ref: EventHotKeyRef)? {
    guard handle != nil else { return nil }
    sequence &+= 1
    var ref: EventHotKeyRef?
    // Non-exclusive hotkeys can invoke multiple apps for a single press.
    guard
      RegisterEventHotKey(
        code, flags, EventHotKeyID(signature: signature, id: sequence),
        GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref) == noErr, let ref
    else { return nil }
    return (sequence, ref)
  }

  func configure(preferred: ShortcutPreference, voiceOver: Bool, settings: FnSettings?) {
    let ready = preferred.canUseFn(settings)
    if active?.allowed(voiceOver: voiceOver) == false || (active == .fn && !ready) { clear() }
    _ = ShortcutChoice.pick(
      preferred.choice, voiceOver: voiceOver, current: active, fnReady: ready
    ) { select($0, voiceOver: voiceOver) }
  }

  // On a conflict keep the working shortcut. Ignore queued events from the old registration.
  func select(_ choice: ShortcutChoice, voiceOver: Bool) -> Bool {
    guard choice.allowed(voiceOver: voiceOver) else { return false }
    if choice == active { return true }
    if choice == .fn {
      let next = FnKey { [weak self] change in
        switch change {
        case .press: self?.pressed(true)
        case .release: self?.pressed(false)
        case .escape: self?.escaped()
        case .cycle: self?.cycle()
        }
      }
      guard let next else { return false }
      clear()
      fn = next
      active = .fn
      return true
    }
    guard let next = register(choice.code, choice.carbonModifiers) else { return false }
    clear()
    shortcut = next
    active = choice
    return true
  }

  func allowEscape(_ enable: Bool) {
    for ref in escapes.values { UnregisterEventHotKey(ref) }
    escapes.removeAll()
    guard enable, let active else { return }
    for flags in active.escapeModifiers {
      if let binding = register(UInt32(kVK_Escape), flags) {
        escapes[binding.id] = binding.ref
      }
    }
  }

  private func clear() {
    reset()
    allowEscape(false)
    if let shortcut { UnregisterEventHotKey(shortcut.ref) }
    shortcut = nil
    fn = nil
    active = nil
  }

  deinit {
    clear()
    if let handle { RemoveEventHandler(handle) }
  }
}
