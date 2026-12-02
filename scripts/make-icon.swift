// Renders icon.svg into an .iconset on the macOS icon grid: an 824 pt rounded square
// with a drop shadow, centred on a transparent 1024 pt canvas.
// Usage: swift scripts/make-icon.swift <icon.svg> <out.iconset>
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let art = NSImage(contentsOfFile: args[1]) else {
  FileHandle.standardError.write("usage: make-icon.swift <icon.svg> <out.iconset>\n".data(using: .utf8)!)
  exit(1)
}
let outDir = URL(fileURLWithPath: args[2])
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func render(pixels: Int) -> Data {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0
  )!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  let scale = CGFloat(pixels) / 1024
  let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    .applying(.init(scaleX: scale, y: scale))
  let shape = NSBezierPath(roundedRect: body, xRadius: 185 * scale, yRadius: 185 * scale)

  NSGraphicsContext.saveGraphicsState()
  let shadow = NSShadow()
  shadow.shadowColor = .black.withAlphaComponent(0.3)
  shadow.shadowOffset = NSSize(width: 0, height: -10 * scale)
  shadow.shadowBlurRadius = 20 * scale
  shadow.set()
  NSColor.black.setFill()
  shape.fill()
  NSGraphicsContext.restoreGraphicsState()

  shape.addClip()
  art.draw(in: body)
  NSGraphicsContext.restoreGraphicsState()
  return rep.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
  try render(pixels: points).write(to: outDir.appendingPathComponent("icon_\(points)x\(points).png"))
  try render(pixels: points * 2).write(to: outDir.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
