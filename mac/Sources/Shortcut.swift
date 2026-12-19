import AppKit
import Carbon

enum ShortcutChoice: String, CaseIterable {
  case controlOptionSpace, controlShiftSpace, controlShiftM, controlOptionM

  private var usesOption: Bool { self == .controlOptionSpace || self == .controlOptionM }
  private var space: Bool { self == .controlOptionSpace || self == .controlShiftSpace }
  private var key: String { space ? "Space" : "M" }
  var name: String { (usesOption ? "⌃⌥" : "⌃⇧") + key }
  var spoken: String { (usesOption ? "Control Option " : "Control Shift ") + key }
  var code: UInt32 { UInt32(space ? kVK_Space : kVK_ANSI_M) }
  var modifiers: CGEventFlags { [.maskControl, usesOption ? .maskAlternate : .maskShift] }
  var carbonModifiers: UInt32 { UInt32(controlKey | (usesOption ? optionKey : shiftKey)) }
  var escapeModifiers: [UInt32] {
    [carbonModifiers, UInt32(controlKey), UInt32(usesOption ? optionKey : shiftKey), 0]
  }

  func allowed(voiceOver: Bool) -> Bool { !voiceOver || !usesOption }
  func isHeld(in flags: CGEventFlags) -> Bool { flags.contains(modifiers) }

  static func pick(
    _ preferred: Self, voiceOver: Bool, register: (Self) -> Bool
  ) -> Self? {
    let options = [preferred] + allCases.filter { $0 != preferred }
    return options.first { $0.allowed(voiceOver: voiceOver) && register($0) }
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
  private(set) var active: ShortcutChoice?
  var pressed: (Bool) -> Void = { _ in }
  var cancel: () -> Void = {}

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

  func configure(preferred: ShortcutChoice, voiceOver: Bool) {
    if active?.allowed(voiceOver: voiceOver) == false { clear() }
    _ = ShortcutChoice.pick(preferred, voiceOver: voiceOver) { select($0, voiceOver: voiceOver) }
  }

  // On a conflict keep the working shortcut. Ignore queued events from the old registration.
  func select(_ choice: ShortcutChoice, voiceOver: Bool) -> Bool {
    guard choice.allowed(voiceOver: voiceOver) else { return false }
    if choice == active { return true }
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
    active = nil
  }

  deinit {
    clear()
    if let handle { RemoveEventHandler(handle) }
  }
}
