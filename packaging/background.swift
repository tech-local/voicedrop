// Draw off screen. No NSApplication, Finder automation or user preferences.
import AppKit

let arguments = CommandLine.arguments
let name = arguments[1]
let width = CGFloat(Int(arguments[2])!)
let height = CGFloat(Int(arguments[3])!)
let iconY = CGFloat(Int(arguments[4])!)
let destination = URL(fileURLWithPath: arguments[5])

if name == "--verify" {
  let images = NSBitmapImageRep.imageReps(with: try Data(contentsOf: destination))
  let valid =
    images.count == 2
    && images.enumerated().allSatisfy { index, image in
      image.size == NSSize(width: width, height: height)
        && image.pixelsWide == Int(width) * (index + 1)
        && image.pixelsHigh == Int(height) * (index + 1)
    }
  if !valid {
    FileHandle.standardError.write(Data("Expected 1× and 2× installer artwork.".utf8))
    exit(1)
  }
  exit(0)
}

func colour(_ rgb: Int, alpha: CGFloat = 1) -> NSColor {
  NSColor(
    srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
    blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

func drawBackground() {
  let header: CGFloat = 126
  colour(0xFAF9F8).setFill()
  NSRect(x: 0, y: 0, width: width, height: height).fill()
  let banner = NSRect(x: 0, y: height - header, width: width, height: header)
  NSGradient(starting: colour(0x20212A), ending: colour(0x302632))!
    .draw(in: banner, angle: 0)

  func label(_ string: String, size: CGFloat, weight: NSFont.Weight, top: CGFloat, ink: NSColor) {
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
    let title = NSAttributedString(string: string, attributes: attributes)
    title.draw(at: NSPoint(x: 40, y: height - top - title.size().height))
  }
  label("Install \(name)", size: 30, weight: .bold, top: 27, ink: .white)
  label(
    "Drag the app to Applications.", size: 17, weight: .regular, top: 72,
    ink: colour(0xE3DEE6))

  // Echo the microphone's waveform without adding another draggable-looking icon.
  let bars = [6, 14, 10, 24, 37, 19, 10, 17, 34, 54, 38, 64, 46, 23, 33, 14, 8, 17, 25, 10, 6]
  for (index, bar) in bars.enumerated() {
    let rect = NSRect(
      x: width - 225 + CGFloat(index) * 9,
      y: height - (header + CGFloat(bar)) / 2, width: 5, height: CGFloat(bar))
    colour(0xFF7866).blended(
      withFraction: CGFloat(index) / CGFloat(bars.count),
      of: colour(0xFF415F))!.setFill()
    NSBezierPath(roundedRect: rect, xRadius: 2.5, yRadius: 2.5).fill()
  }

  let x = width / 2
  let y = height - iconY
  let arrow = NSBezierPath()
  arrow.lineWidth = 5.5
  arrow.lineCapStyle = .round
  arrow.lineJoinStyle = .round
  arrow.move(to: NSPoint(x: x - 29, y: y))
  arrow.line(to: NSPoint(x: x + 40, y: y))
  arrow.move(to: NSPoint(x: x + 23, y: y - 17))
  arrow.line(to: NSPoint(x: x + 40, y: y))
  arrow.line(to: NSPoint(x: x + 23, y: y + 17))
  colour(0xED4554).setStroke()
  arrow.stroke()
  for index in 0...1 {
    colour(0xED4554, alpha: index == 0 ? 0.35 : 0.7).setFill()
    NSBezierPath(ovalIn: NSRect(x: x - 53 + CGFloat(index) * 11, y: y - 3, width: 6, height: 6))
      .fill()
  }
}

let representations = [1, 2].map { scale -> NSBitmapImageRep in
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(width) * scale, pixelsHigh: Int(height) * scale,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = graphics
  graphics.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
  drawBackground()
  NSGraphicsContext.restoreGraphicsState()
  bitmap.size = NSSize(width: width, height: height)
  return bitmap
}
let tiff = NSBitmapImageRep.representationOfImageReps(
  in: representations, using: .tiff,
  properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue]
)!
try tiff.write(to: destination)
