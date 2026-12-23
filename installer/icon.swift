// The installer's icon: the lens of the DCTL row, large, on the grey of Resolve's panels. Writes an .iconset folder.
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func draw(_ side: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let t = NSAffineTransform(); t.scale(by: CGFloat(side) / 1024); t.concat()
    NSColor(deviceRed: 40 / 255.0, green: 40 / 255.0, blue: 46 / 255.0, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186).fill()
    NSColor(deviceWhite: 0.60, alpha: 1).setStroke()
    let ring = NSBezierPath(ovalIn: NSRect(x: 272, y: 352, width: 400, height: 400)); ring.lineWidth = 72; ring.stroke()
    let handle = NSBezierPath(); handle.move(to: NSPoint(x: 620, y: 404)); handle.line(to: NSPoint(x: 748, y: 276))
    handle.lineWidth = 90; handle.lineCapStyle = .round; handle.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return r.representation(using: .png, properties: [:])!
}
for size in [16, 32, 128, 256, 512] {
    try! draw(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try! draw(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
