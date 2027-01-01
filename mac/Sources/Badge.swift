import AppKit
import QuartzCore

func clockText(_ t: Double) -> String {
  guard t >= 0, t < Double(Int.max) else { return "0:00" }
  let s = Int(t)
  return String(format: "%d:%02d", s / 60, s % 60)
}

private let coral = NSColor(srgbRed: 1, green: 0.34, blue: 0.36, alpha: 1)
private let mint = NSColor(srgbRed: 0.38, green: 0.88, blue: 0.74, alpha: 1)

private func symbol(_ name: String, size: CGFloat, color: NSColor, at centre: NSPoint) {
  let config = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
    .applying(.init(paletteColors: [color]))
  guard
    let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(config)
  else { return }
  image.draw(
    at: NSPoint(
      x: round(centre.x - image.size.width / 2), y: round(centre.y - image.size.height / 2)),
    from: .zero, operation: .sourceOver, fraction: 1)
}

// A click must leave keyboard focus in the app receiving the recording.
private final class BadgePanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

// Resize the panel and the hit target together, from the current width even if
// another Control press arrives mid-slide.
private final class ModeSlide: NSAnimation {
  var resize: (CGFloat) -> Void = { _ in }
  override var currentProgress: NSAnimation.Progress {
    didSet { resize(CGFloat(currentValue)) }
  }
}

final class ModeButton: NSView {
  var onCycle: () -> Void = {}
  var onHover: (Bool) -> Void = { _ in }
  var fn = false
  var transcribing = false
  var showingHint = false {
    didSet { needsDisplay = true }
  }
  private(set) var mode: PasteMode?
  var title: String { mode?.title ?? "Checking…" }
  private var explain = false
  private let titleFont = NSFont.systemFont(ofSize: 14, weight: .semibold)

  var nameWidth: CGFloat {
    42 + ceil((title as NSString).size(withAttributes: [.font: titleFont]).width) + 18
  }

  var hint: String? {
    guard showingHint else { return nil }
    if transcribing { return fn ? "⌃ Control or click" : "Click to switch" }
    return explain ? "Enable in Setup" : "Transcription off"
  }

  override func mouseEntered(with event: NSEvent) {
    if !isHidden { onHover(true) }
  }

  override func mouseExited(with event: NSEvent) {
    if !isHidden { onHover(false) }
  }

  // Act on the press without a tracking loop that could delay the recording shortcut's release.
  override var needsPanelToBecomeKey: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { _ = accessibilityPerformPress() }
  override func rightMouseDown(with event: NSEvent) {
    // The other recording shortcuts already include Control.
    if event.modifierFlags.contains(.control) { _ = accessibilityPerformPress() }
  }
  override func accessibilityPerformPress() -> Bool {
    guard !isHidden else { return false }
    onCycle()
    return true
  }
  override func resetCursorRects() {
    addCursorRect(bounds, cursor: .pointingHand)
  }

  var helpText: String {
    guard transcribing else { return "Transcription is off. Turn it on in Set Up VoiceDrop." }
    let action = fn ? "Press Control or click" : "Click"
    guard let mode else { return action + " to change paste mode." }
    return action + " to switch to " + mode.next.title + "."
  }

  func show(_ selected: PasteMode?, animated: Bool, explain: Bool = false) {
    mode = transcribing ? selected : .voice
    self.explain = explain
    setAccessibilityLabel(mode.map { "Paste mode, " + $0.title } ?? "Checking paste mode")
    setAccessibilityHelp(helpText)
    layer?.removeAnimation(forKey: "mode")
    layer?.removeAnimation(forKey: kCATransition)
    if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      let tint = CATransition()
      tint.type = .fade
      tint.duration = 0.12
      layer?.add(tint, forKey: kCATransition)
      let settle = CAKeyframeAnimation(keyPath: "transform.scale")
      settle.values = [0.96, 1.014, 1.0]
      settle.timingFunctions = [.init(name: .easeOut), .init(name: .easeInEaseOut)]
      settle.duration = 0.26
      layer?.add(settle, forKey: "mode")
    }
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    let glyph: String
    let color: NSColor
    switch mode {
    case nil:
      glyph = "ellipsis"
      color = .lightGray
    case .voice:
      glyph = "waveform"
      color = explain ? .systemOrange : mint
    case .both:
      glyph = "waveform.badge.plus"
      color = NSColor(srgbRed: 0.79, green: 0.68, blue: 1, alpha: 1)
    case .text:
      glyph = "text.alignleft"
      color = NSColor(srgbRed: 0.45, green: 0.8, blue: 1, alpha: 1)
    }
    let expanded = bounds.width > bounds.height
    let background = bounds.insetBy(dx: 4, dy: 4)
    color.withAlphaComponent(expanded ? 0.12 : 0.15).setFill()
    NSBezierPath(roundedRect: background, xRadius: 18, yRadius: 18).fill()
    symbol(glyph, size: 16, color: color, at: NSPoint(x: 22, y: bounds.midY))
    guard expanded else { return }
    // Reveal the name from behind the stationary icon without scaling the text.
    let hint = self.hint
    let offset = min(0, bounds.width - nameWidth)
    let alpha = min(1, (bounds.width - bounds.height) / (nameWidth - bounds.height))
    NSBezierPath(rect: NSRect(x: 38, y: 0, width: bounds.width - 38, height: bounds.height))
      .addClip()
    (title as NSString).draw(
      at: NSPoint(x: 42 + offset, y: hint == nil ? 14 : 21),
      withAttributes: [
        .font: titleFont, .foregroundColor: NSColor.white.withAlphaComponent(alpha),
      ])
    guard let hint else { return }
    (hint as NSString).draw(
      at: NSPoint(x: 42, y: 7),
      withAttributes: [
        .font: NSFont.systemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white.withAlphaComponent(0.78),
      ])
  }
}

struct SignalMeter {
  enum Phase { case starting, live, silent }
  private(set) var phase = Phase.starting
  private(set) var peaks = [CGFloat](repeating: 0, count: 22)
  private(set) var hasSignal = false
  // About a second of readings, one every 40 ms.
  private static let patience = 25
  private var missed = 0

  static func detected(_ seconds: Double, peak: Float) -> Bool {
    seconds.isFinite && seconds > 0.04 && peak.isFinite && peak > -115 && peak <= 0
  }

  mutating func sample(_ seconds: Double, average: Float, peak: Float) {
    let detected = Self.detected(seconds, peak: peak)
    hasSignal = hasSignal || detected
    missed = detected ? 0 : missed + 1
    let power = 0.62 * average + 0.38 * peak
    peaks.removeFirst()
    peaks.append(detected && power.isFinite ? CGFloat(min(1, max(0, (power + 68) / 58))) : 0)
    if !hasSignal && seconds < 1.5 {
      phase = .starting
    } else if !hasSignal || missed >= Self.patience {
      phase = .silent
    } else {
      phase = .live
    }
  }
}

final class BadgeView: NSView {
  private let icon = NSRect(x: 9, y: 9, width: 36, height: 36)
  var tint = coral
  var glyph = "mic.fill"
  var detail: String?
  var flashWidth: CGFloat?
  var detailX: CGFloat {
    guard let flashWidth else { return 55 }
    return round((icon.maxX + bounds.maxX - flashWidth) / 2)
  }
  var elapsed: Double = 0
  var meter = SignalMeter()

  // Start on the meter, flat until there is sound, so nothing is swapped out as the mic opens.
  func begin() {
    tint = coral
    glyph = "mic.fill"
    detail = nil
    flashWidth = nil
    elapsed = 0
    meter = SignalMeter()
    needsDisplay = true
  }

  func waiting() {
    tint = .systemOrange
    detail = "Starting microphone…"
    needsDisplay = true
  }

  // Returns what VoiceOver should say when the state changes.
  func sample(_ seconds: Double, average: Float, peak: Float) -> String? {
    let previous = meter.phase
    meter.sample(seconds, average: average, peak: peak)
    elapsed = seconds
    guard meter.phase != .starting else { return nil }
    let live = meter.phase == .live
    tint = live ? coral : .systemOrange
    detail = live ? nil : "No signal   " + clockText(seconds)
    needsDisplay = true
    guard meter.phase != previous else { return nil }
    return live ? "Recording" : "No microphone signal"
  }

  override func draw(_ dirtyRect: NSRect) {
    let region = NSBezierPath(
      roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2,
      yRadius: bounds.height / 2)
    NSColor(srgbRed: 0.08, green: 0.085, blue: 0.107, alpha: 0.985).setFill()
    region.fill()
    NSColor.white.withAlphaComponent(0.16).setStroke()
    region.stroke()
    tint.withAlphaComponent(0.18).setFill()
    NSBezierPath(ovalIn: icon).fill()
    let font = NSFont.systemFont(ofSize: 14, weight: .medium)
    symbol(glyph, size: 16, color: tint, at: NSPoint(x: icon.midX, y: icon.midY))
    func label(_ str: String, x: CGFloat, font: NSFont) {
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
      let size = (str as NSString).size(withAttributes: attrs)
      (str as NSString).draw(
        at: NSPoint(x: x, y: round(bounds.midY - size.height / 2)), withAttributes: attrs)
    }
    if let detail {
      label(detail, x: detailX, font: font)
    } else {
      for (i, amplitude) in meter.peaks.enumerated() {
        let h = 3.5 + amplitude * 26
        tint.withAlphaComponent(0.36 + CGFloat(i) * 0.03).setFill()
        NSBezierPath(
          roundedRect: NSRect(x: 57 + CGFloat(i) * 5, y: 27 - h / 2, width: 3.1, height: h),
          xRadius: 1.55, yRadius: 1.55
        ).fill()
      }
      label(
        clockText(elapsed), x: 180, font: .monospacedDigitSystemFont(ofSize: 15, weight: .semibold))
    }
  }
}

final class Badge {
  private let panel = BadgePanel(
    contentRect: NSRect(x: 0, y: 0, width: 244, height: 54),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  private let view = BadgeView()
  private let button = ModeButton(frame: NSRect(x: 235, y: 5, width: 44, height: 44))
  private let present: (NSPanel) -> Void
  var onCycle: () -> Void {
    get { button.onCycle }
    set { button.onCycle = newValue }
  }
  // Meter updates may cancel the slow microphone notice, never the mode name.
  private var pending: DispatchWorkItem?
  private var hideName: DispatchWorkItem?
  private var slide: ModeSlide?
  private var hovered = false
  init(present: @escaping (NSPanel) -> Void = { $0.orderFrontRegardless() }) {
    self.present = present
    button.isHidden = true
    button.wantsLayer = true
    button.setAccessibilityElement(true)
    button.setAccessibilityRole(.button)
    button.addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
        owner: button, userInfo: nil))
    button.onHover = { [weak self] entered in
      guard let self else { return }
      self.hovered = entered
      if self.hideName == nil { self.restoreHover() }
    }
    view.addSubview(button)
    panel.contentView = view
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.isFloatingPanel = true
    panel.becomesKeyOnlyIfNeeded = true
    panel.hidesOnDeactivate = false
    panel.hasShadow = true
    panel.level = .statusBar
    panel.isReleasedWhenClosed = false
    panel.ignoresMouseEvents = true
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    panel.animationBehavior = .none
  }
  // Extend only the right edge. The meter, clock and icon stay under the same
  // screen coordinates and the panel never needs to become key.
  private func resizeButton(_ width: CGFloat) {
    guard width != button.frame.width else { return }
    button.setFrameSize(NSSize(width: width, height: button.frame.height))
    var frame = panel.frame
    frame.size.width = button.frame.maxX + 5
    button.needsDisplay = true
    view.needsDisplay = true
    panel.setFrame(frame, display: true)
  }
  private func resize(to width: CGFloat, animated: Bool) {
    slide?.stop()
    slide = nil
    let start = button.frame.width
    guard start != width else { return }
    guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      return resizeButton(width)
    }
    let animation = ModeSlide(duration: 0.2, animationCurve: .easeInOut)
    animation.animationBlockingMode = .nonblocking
    animation.frameRate = Float(max(60, panel.screen?.maximumFramesPerSecond ?? 60))
    animation.resize = { [weak self, weak animation] progress in
      guard let self, self.slide === animation else { return }
      self.resizeButton(round(start + (width - start) * progress))
    }
    slide = animation
    animation.start()
  }
  private func restoreHover(animated: Bool = false) {
    hideName?.cancel()
    hideName = nil
    button.showingHint = hovered
    resize(to: hovered ? 156 : button.frame.height, animated: animated)
  }
  private func show(width: CGFloat) {
    pending?.cancel()
    pending = nil
    let screen = NSScreen.main ?? NSScreen.screens.first
    guard let rect = screen?.visibleFrame else { return }
    panel.setFrame(
      NSRect(x: round(rect.midX - width / 2), y: rect.minY + 68, width: width, height: 54),
      display: true)
    view.needsDisplay = true
    present(panel)
  }
  private func announce(_ message: String) {
    view.setAccessibilityLabel(message)
    guard panel.isVisible, NSWorkspace.shared.isVoiceOverEnabled else { return }
    NSAccessibility.post(
      element: panel, notification: .announcementRequested,
      userInfo: [
        .announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue,
      ])
  }
  private func later(_ seconds: Double, _ change: @escaping () -> Void) {
    let task = DispatchWorkItem(block: change)
    pending = task
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: task)
  }
  // Most mics open too quickly to read about it. Explain only a slow one, such as Bluetooth.
  func warm(mode: PasteMode?, fn: Bool, transcribing: Bool) {
    hovered = false
    restoreHover()
    view.begin()
    view.setAccessibilityLabel("Starting microphone")
    button.fn = fn
    button.transcribing = transcribing
    button.show(mode, animated: false)
    button.isHidden = false
    panel.ignoresMouseEvents = false
    show(width: button.frame.maxX + 5)
    later(0.6) { [weak self] in
      self?.view.waiting()
      self?.announce("Starting microphone")
    }
  }
  func setMode(_ mode: PasteMode, animated: Bool = true) {
    guard !button.isHidden else { return }
    restoreHover()
    button.show(mode, animated: animated)
    announce(button.title)
  }
  func revealMode(_ mode: PasteMode) {
    guard !button.isHidden, button.transcribing else { return }
    hideName?.cancel()
    button.showingHint = false
    button.show(mode, animated: false)
    announce(button.title)
    let task = DispatchWorkItem { [weak self] in self?.restoreHover(animated: true) }
    hideName = task
    DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: task)
    resize(to: button.nameWidth, animated: true)
  }
  func transcriptionOff() {
    guard !button.isHidden else { return }
    restoreHover()
    button.transcribing = false
    button.show(.voice, animated: true, explain: true)
    announce(button.helpText)
  }
  func endRecording() {
    guard !button.isHidden else { return }
    pending?.cancel()
    pending = nil
    panel.ignoresMouseEvents = true
    button.isHidden = true
    panel.orderOut(nil)
    hovered = false
    restoreHover()
  }
  func update(_ seconds: Double, _ db: Float, _ peak: Float) {
    guard !button.isHidden else { return }
    let news = view.sample(seconds, average: db, peak: peak)
    guard view.meter.phase != .starting else { return }
    pending?.cancel()
    guard let news else { return }
    guard view.meter.phase == .live, let mode = button.mode else { return announce(news) }
    announce(news + ", " + mode.title + ". " + button.helpText)
  }
  func flash(
    _ text: String, symbol: String = "checkmark", warning: Bool = false, cancelled: Bool = false,
    seconds: Double = 1.65
  ) {
    guard button.isHidden else { return }
    view.tint = cancelled ? coral : (warning ? .systemOrange : mint)
    view.glyph = symbol
    view.detail = text
    let width = (text as NSString).size(withAttributes: [
      .font: NSFont.systemFont(ofSize: 14, weight: .medium)
    ]).width
    view.flashWidth = width
    show(width: max(176, ceil(width) + 78))
    announce(text)
    later(seconds) { [weak self] in self?.panel.orderOut(nil) }
  }
}
