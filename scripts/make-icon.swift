// Draws the app icon and fills Assets.xcassets/AppIcon.appiconset.
// Usage: swift scripts/make-icon.swift   (from the repository root)
import AppKit

let folder = "pSSO Migration/Assets.xcassets/AppIcon.appiconset"
let files: [(String, Int)] = [("16", 16), ("32", 32), ("32 1", 32), ("64", 64), ("128", 128), ("256", 256),
                              ("256 1", 256), ("512", 512), ("512 1", 512), ("1024", 1024)]

for (name, pixels) in files {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(pixels) / 1024)
    scale.concat()

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.23, green: 0.51, blue: 0.96, alpha: 1),
               ending: NSColor(srgbRed: 0.12, green: 0.23, blue: 0.54, alpha: 1))!.draw(in: tile, angle: -60)

    // A key: ring, shaft and two teeth, tilted by 45 degrees.
    let turn = NSAffineTransform()
    turn.translateX(by: 512, yBy: 512)
    turn.rotate(byDegrees: -45)
    turn.concat()
    NSColor.white.set()
    let ring = NSBezierPath(ovalIn: NSRect(x: -290, y: -120, width: 240, height: 240))
    ring.lineWidth = 72
    ring.stroke()
    NSBezierPath(roundedRect: NSRect(x: -40, y: -36, width: 350, height: 72), xRadius: 24, yRadius: 24).fill()
    NSBezierPath(roundedRect: NSRect(x: 130, y: -130, width: 66, height: 120), xRadius: 20, yRadius: 20).fill()
    NSBezierPath(roundedRect: NSRect(x: 240, y: -130, width: 70, height: 120), xRadius: 20, yRadius: 20).fill()

    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
}
