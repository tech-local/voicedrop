import AppKit
import Carbon

// Synthetic modifier transitions only. Never install a monitor or send a keystroke in tests.
func checkFn() {
  let fn = CGEventFlags.maskSecondaryFn
  let ctrl: CGEventFlags = [fn, .maskControl]
  let escape = UInt32(kEventKeyModifierFnMask | controlKey)
  precondition(ShortcutChoice.fn.escapeModifiers.contains(escape))
  for choice in ShortcutChoice.allCases where choice != .fn {
    precondition(!choice.escapeModifiers.contains(escape))
  }

  var gate = FnGate()
  func step(_ time: Double, held: Bool = true, esc: Bool = false) -> FnGate.Change? {
    gate.update(held: held, alone: true, lastKey: esc ? time : 0, escape: esc, now: time)
  }
  func control(_ flags: CGEventFlags, key: Int = kVK_Control) -> FnGate.Control {
    gate.modifier(key: key, flags: flags)
  }

  precondition(control(ctrl) == .pass && gate.isIdle)
  // A chord that starts and finishes between two polls must still suppress the initial hold.
  precondition(step(1) == nil && control(ctrl) == .pass && control(fn) == .pass)
  precondition(step(1.2) == nil && step(1.3, held: false) == nil && gate.isIdle)
  precondition(step(2) == nil && step(2.2) == .press)
  for key in [kVK_Control, kVK_RightControl, kVK_Control] {
    precondition(control(ctrl, key: key) == .cycle)
    precondition(control(ctrl, key: key) == .consume)
    precondition(control(fn, key: key) == .consume)
    precondition(control(fn, key: key) == .pass)
  }
  // Two physical keys still count as one Control hold.
  precondition(control(ctrl) == .cycle && control(ctrl, key: kVK_RightControl) == .consume)
  precondition(control(ctrl) == .consume && control(fn, key: kVK_RightControl) == .consume)
  for modifier in [CGEventFlags.maskCommand, .maskAlternate, .maskShift] {
    precondition(control(ctrl.union(modifier)) == .pass)
    precondition(control(ctrl) == .pass && control(fn) == .pass)
  }
  precondition(control(.maskControl) == .pass)
  // A normal Control tap stays private. A subsequent Option event reports the still-held
  // Control to the front app, so Control-up must reach that app too.
  precondition(control(ctrl) == .cycle)
  precondition(control(ctrl.union(.maskAlternate), key: kVK_Option) == .pass)
  precondition(control(fn.union(.maskAlternate)) == .pass)
  precondition(control(fn, key: kVK_Option) == .pass)
  precondition(control(ctrl) == .cycle && control(fn) == .consume)
  precondition(step(3) == nil && step(3.1, held: false) == .release)
  precondition(control(ctrl) == .pass && gate.isIdle)

  precondition(step(4) == nil && step(4.2) == .press && control(ctrl) == .cycle)
  precondition(step(4.3, esc: true) == .escape)
  precondition(control(ctrl) == .pass && step(4.6) == nil && step(4.7, held: false) == nil)
  precondition(step(5) == nil && step(5.2) == .press && control(ctrl) == .cycle)
  gate.finish()  // Interruption while still holding Fn.
  precondition(step(5.5) == nil && control(ctrl) == .pass && step(6) == nil)
  precondition(step(7, held: false) == nil && gate.isIdle)
  precondition(step(8) == nil && step(8.2) == .press && control(ctrl) == .cycle)
  precondition(step(8.3, held: false) == .release && control([]) == .pass)
  // Polls following an automatic stop must never produce a second press while still held.
  precondition(step(9) == nil && step(9.2) == .press && step(1010) == nil)
  precondition(step(1010.5) == nil && step(1011, held: false) == .release)
  print("PASS · Fn Control presses, repeats, both sides, chords, Escape and timeout until release")
}
