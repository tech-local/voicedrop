import AppKit

func paint(_ size: Int, _ scale: Int) {
  let n = size * scale
  let b = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
    bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: b)
  NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
  let tile = NSBezierPath(
    roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 190, yRadius: 190)
  NSGraphicsContext.saveGraphicsState()
  let shadow = NSShadow()
  shadow.shadowBlurRadius = 30
  shadow.shadowOffset = NSSize(width: 0, height: -14)
  shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
  shadow.set()
  tile.fill()
  NSGraphicsContext.restoreGraphicsState()
  NSGradient(
    starting: NSColor(srgbRed: 1, green: 0.48, blue: 0.3, alpha: 1),
    ending: NSColor(srgbRed: 0.87, green: 0.045, blue: 0.27, alpha: 1))!.draw(in: tile, angle: -60)
  NSColor.white.set()
  func pill(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
    NSBezierPath(
      roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: CGFloat(w) / 2,
      yRadius: CGFloat(w) / 2
    ).fill()
  }
  pill(408, 456, 208, 346)
  let arc = NSBezierPath()
  arc.move(to: NSPoint(x: 334, y: 558))
  arc.line(to: NSPoint(x: 334, y: 552))
  arc.appendArc(withCenter: NSPoint(x: 512, y: 552), radius: 178, startAngle: 180, endAngle: 360)
  arc.line(to: NSPoint(x: 690, y: 558))
  arc.lineWidth = 51
  arc.lineCapStyle = .round
  arc.stroke()
  pill(486, 240, 52, 135)
  for x in [231, 747] { pill(x, 464, 46, 180) }
  NSGraphicsContext.restoreGraphicsState()
  let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
  try! b.representation(using: .png, properties: [:])!.write(
    to: URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name))
}
for size in [16, 32, 128, 256, 512] { for scale in [1, 2] { paint(size, scale) } }
