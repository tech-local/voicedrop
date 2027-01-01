// Standalone Open Graph artwork using the website's own product render.
import AppKit
import CoreText

let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let fontURL = dir.appendingPathComponent("build/studio/Medium.ttf")
guard CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil) else {
  fatalError("Render the Fn key first")
}
let typeSpec = CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as! [CTFontDescriptor]
let fontName = CTFontDescriptorCopyAttribute(typeSpec.first!, kCTFontNameAttribute) as! String
let art = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 630, bitsPerSample: 8, samplesPerPixel: 4,
  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: art)
let g = NSGraphicsContext.current!.cgContext
NSGradient(
  starting: NSColor(srgbRed: 0.047, green: 0.047, blue: 0.052, alpha: 1),
  ending: NSColor(srgbRed: 0.082, green: 0.079, blue: 0.094, alpha: 1))!.draw(
    in: NSRect(x: 0, y: 0, width: 1200, height: 630), angle: 12)
let hue = NSColor(srgbRed: 1, green: 0.37, blue: 0.31, alpha: 1)
for j in 0...29 {
  let path = NSBezierPath()
  let shift = Double(j) / 30
  for x in 0...460 {
    let p = Double(x) / 460
    let y = 246 + 78 * sin(p * 7 + shift * 1.6) + 26 * cos(p * 16 + shift * 2.4)
    let pt = NSPoint(x: 455 + p * 855, y: y)
    if x == 0 { path.move(to: pt) } else { path.line(to: pt) }
  }
  hue.withAlphaComponent(0.54 - 0.45 * shift).setStroke()
  path.lineWidth = 0.7
  path.stroke()
}
let bg = NSGradient(
  starting: NSColor(srgbRed: 0.06, green: 0.058, blue: 0.063, alpha: 1),
  ending: NSColor(srgbRed: 0.061, green: 0.059, blue: 0.064, alpha: 0))!
bg.draw(in: NSRect(x: 454, y: 170, width: 165, height: 220), angle: 0)
func title(
  _ line: String, _ size: CGFloat, _ kern: CGFloat, _ x: CGFloat, _ y: CGFloat,
  _ colour: NSColor = .white
) {
  (line as NSString).draw(
    at: NSPoint(x: x, y: y),
    withAttributes: [
      .font: NSFont(name: fontName, size: size)!, .foregroundColor: colour, .kern: kern,
    ])
}
func asset(_ path: String, _ r: NSRect) {
  let im = NSImage(contentsOf: dir.appendingPathComponent(path))!
  im.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
}
asset("docs/assets/mark-192.png", NSRect(x: 72, y: 508, width: 52, height: 52))
title("VoiceDrop", 31, -1.4, 138, 513)
title("Paste your", 92, -4.5, 65, 308)
title("voice.", 92, -4.5, 65, 218)
title("Hold Fn. Speak. Release to paste.", 24, -0.6, 72, 125, NSColor(white: 0.78, alpha: 1))
let x = 552.0
let y = 42.0
let w = 582.0
let h = w * 0.94
g.saveGState()
g.setShadow(
  offset: CGSize(width: 0, height: -24), blur: 29,
  color: NSColor.black.withAlphaComponent(0.65).cgColor)
asset("build/studio/hi0.png", NSRect(x: x, y: y, width: w, height: h))
g.restoreGState()
struct Projection: Decodable { let topLeft, topRight, bottomLeft: [Double] }
let meta = try! JSONDecoder().decode(
  Projection.self, from: Data(contentsOf: dir.appendingPathComponent("build/studio/hi.json")))
let a = meta.topLeft
let b = meta.topRight
let c = meta.bottomLeft
g.saveGState()
g.concatenate(
  CGAffineTransform(
    a: (b[0] - a[0]) * w / 660, b: (a[1] - b[1]) * h / 660, c: (a[0] - c[0]) * w / 98,
    d: (c[1] - a[1]) * h / 98, tx: x + c[0] * w, ty: y + (1 - c[1]) * h))
hue.setFill()
for i in 0..<48 {
  let f = Double(i) / 48
  let bar =
    8 + 59 * sqrt(sin(Double.pi * f)) * pow(sin(12 * f + 0.8), 2)
    * (0.4 + 0.6 * pow(cos(Double(i) * 2.15), 2))
  NSBezierPath(
    roundedRect: NSRect(x: 14 + Double(i) * 10, y: 49 - bar / 2, width: 6, height: bar), xRadius: 3,
    yRadius: 3
  ).fill()
}
title("0:04", 50, -2, 526, 17)
g.restoreGState()
try! art.representation(using: .jpeg, properties: [.compressionFactor: 0.93])!.write(
  to: dir.appendingPathComponent("docs/assets/share.jpg"))
