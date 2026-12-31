import AppKit

func clockText(_ t: Double) -> String {
  guard t >= 0, t < Double(Int.max) else { return "0:00" }
  let s = Int(t)
  return String(format: "%d:%02d", s / 60, s % 60)
}

private let coral = NSColor(srgbRed: 1, green: 0.34, blue: 0.36, alpha: 1)
private let mint = NSColor(srgbRed: 0.38, green: 0.88, blue: 0.74, alpha: 1)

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
  var tint = coral
  var glyph = "mic.fill"
  var detail: String?
  var elapsed: Double = 0
  var meter = SignalMeter()

  // Start on the meter, flat until there is sound, so nothing is swapped out as the mic opens.
  func begin() {
    tint = coral
    glyph = "mic.fill"
    detail = nil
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
    let bg = NSRect(x: 9, y: 9, width: 36, height: 36)
    tint.withAlphaComponent(0.18).setFill()
    NSBezierPath(ovalIn: bg).fill()
    let font = NSFont.systemFont(ofSize: 14, weight: .medium)
    let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
      .applying(.init(paletteColors: [tint]))
    if let icon = NSImage(systemSymbolName: glyph, accessibilityDescription: nil)?
      .withSymbolConfiguration(config)
    {
      icon.draw(
        at: NSPoint(
          x: round(bg.midX - icon.size.width / 2), y: round(bg.midY - icon.size.height / 2)),
        from: .zero, operation: .sourceOver, fraction: 1)
    }
    func label(_ str: String, x: CGFloat, font: NSFont) {
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
      let size = (str as NSString).size(withAttributes: attrs)
      (str as NSString).draw(
        at: NSPoint(x: x, y: round(bounds.midY - size.height / 2)), withAttributes: attrs)
    }
    if let detail {
      label(detail, x: 55, font: font)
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
  private let panel = NSPanel(
    contentRect: NSRect(x: 0, y: 0, width: 244, height: 54),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  private let view = BadgeView()
  // One scheduled change at a time, either the slow microphone notice or hiding the badge.
  private var pending: DispatchWorkItem?
  init() {
    panel.contentView = view
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.isFloatingPanel = true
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
  private func show(width: CGFloat = 244) {
    pending?.cancel()
    pending = nil
    let screen = NSScreen.main ?? NSScreen.screens.first
    guard let rect = screen?.visibleFrame else { return }
    panel.setFrame(
      NSRect(x: round(rect.midX - width / 2), y: rect.minY + 68, width: width, height: 54),
      display: true)
    view.needsDisplay = true
    panel.orderFrontRegardless()
  }
  private func announce(_ message: String) {
    view.setAccessibilityLabel(message)
    guard NSWorkspace.shared.isVoiceOverEnabled else { return }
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
  func warm() {
    view.begin()
    show()
    later(0.6) { [weak self] in
      self?.view.waiting()
      self?.announce("Starting microphone")
    }
  }
  func update(_ seconds: Double, _ db: Float, _ peak: Float) {
    let news = view.sample(seconds, average: db, peak: peak)
    guard view.meter.phase != .starting else { return }
    pending?.cancel()
    if let news { announce(news) }
  }
  func flash(
    _ text: String, symbol: String = "checkmark", warning: Bool = false, seconds: Double = 1.65
  ) {
    view.tint = warning ? .systemOrange : mint
    view.glyph = symbol
    view.detail = text
    let width = (text as NSString).size(withAttributes: [
      .font: NSFont.systemFont(ofSize: 14, weight: .medium)
    ]).width
    show(width: max(176, ceil(width) + 78))
    announce(text)
    later(seconds) { [weak self] in self?.panel.orderOut(nil) }
  }
}
