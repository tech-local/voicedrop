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

  static func detected(_ seconds: Double, peak: Float) -> Bool {
    seconds.isFinite && seconds > 0.04 && peak.isFinite && peak > -115 && peak <= 0
  }

  mutating func sample(_ seconds: Double, average: Float, peak: Float) {
    let detected = Self.detected(seconds, peak: peak)
    hasSignal = hasSignal || detected
    let power = 0.62 * average + 0.38 * peak
    peaks.removeFirst()
    peaks.append(detected && power.isFinite ? CGFloat(min(1, max(0, (power + 68) / 58))) : 0)
    if !hasSignal && seconds < 1.5 {
      phase = .starting
    } else if !detected && peaks.allSatisfy({ $0 == 0 }) {
      phase = .silent
    } else {
      phase = .live
    }
  }
}

private final class BadgeView: NSView {
  var tint = coral
  var glyph = "mic.fill"
  var detail: String?
  var elapsed: Double = 0
  var meter = SignalMeter()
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
  private var hide: DispatchWorkItem?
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
    hide?.cancel()
    hide = nil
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
  func warm() {
    view.tint = .systemOrange
    view.glyph = "mic.fill"
    view.detail = "Starting microphone…"
    view.meter = SignalMeter()
    show()
    announce("Starting microphone")
  }
  func update(_ seconds: Double, _ db: Float, _ peak: Float) {
    let previous = view.meter.phase
    view.meter.sample(seconds, average: db, peak: peak)
    view.elapsed = seconds
    switch view.meter.phase {
    case .starting: return
    case .live:
      view.tint = coral
      view.detail = nil
      if previous != .live { announce("Recording") }
    case .silent:
      view.tint = .systemOrange
      view.detail = "No signal   " + clockText(seconds)
      if previous != .silent { announce("No microphone signal") }
    }
    view.needsDisplay = true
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
    let task = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
    hide = task
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: task)
  }
}
