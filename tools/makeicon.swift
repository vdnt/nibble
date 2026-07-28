// Renders the Nibble app icon (Twin Rings — concentric battery gauges)
// into an .iconset directory.
// Usage: swift tools/makeicon.swift <output.iconset>

import AppKit

let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    fputs("usage: swift makeicon.swift <output.iconset>\n", stderr)
    exit(1)
}
let outDir = URL(fileURLWithPath: arguments[1])
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let ink = NSColor(srgbRed: 0.941, green: 0.937, blue: 0.914, alpha: 1)     // #F0EFE9
let accent = NSColor(srgbRed: 0.525, green: 0.851, blue: 0.298, alpha: 1)  // #86D94C
let dim = NSColor(srgbRed: 0.227, green: 0.251, blue: 0.282, alpha: 1)     // #3A4048
let background = NSColor(srgbRed: 0.090, green: 0.106, blue: 0.129, alpha: 1) // #171B21

func renderIcon(px: Int) -> Data {
    let S = CGFloat(px)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx

    // Standard macOS icon: rounded square on ~80% of the canvas.
    let side = 0.80 * S
    let origin = (S - side) / 2
    let squircle = NSBezierPath(
        roundedRect: NSRect(x: origin, y: origin, width: side, height: side),
        xRadius: 0.225 * side, yRadius: 0.225 * side
    )
    background.setFill()
    squircle.fill()

    // Twin Rings artwork: outer gauge r34 / inner gauge r18, stroke 10,
    // in a 120-unit box (content extent ~78) — fit to 62% of the squircle.
    let s = side * 0.62 / 78.0
    let center = NSPoint(x: S / 2, y: S / 2)

    // Compass angles: 0° = up, increasing clockwise (visually).
    // The context is y-up, so math angle = 90° − compass, sweeping clockwise.
    func gaugeArc(radius: CGFloat, fromCompass: CGFloat, toCompass: CGFloat,
                  width: CGFloat, color: NSColor) {
        let path = NSBezierPath()
        path.appendArc(
            withCenter: center, radius: radius * s,
            startAngle: 90 - fromCompass, endAngle: 90 - toCompass,
            clockwise: true
        )
        path.lineWidth = width * s
        path.lineCapStyle = .round
        color.setStroke()
        path.stroke()
    }
    func dimRing(radius: CGFloat, width: CGFloat) {
        let r = radius * s
        let path = NSBezierPath(ovalIn: NSRect(
            x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
        path.lineWidth = width * s
        dim.setStroke()
        path.stroke()
    }

    if px <= 32 {
        // Small sizes: outer ring only, heavier stroke.
        dimRing(radius: 34, width: 16)
        gaugeArc(radius: 34, fromCompass: 75, toCompass: 375, width: 16, color: ink)
    } else {
        dimRing(radius: 34, width: 10)
        dimRing(radius: 18, width: 10)
        gaugeArc(radius: 34, fromCompass: 75, toCompass: 375, width: 10, color: ink)
        gaugeArc(radius: 18, fromCompass: 180, toCompass: 300, width: 10, color: accent)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let entries: [(name: String, px: Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for entry in entries {
    let data = renderIcon(px: entry.px)
    try data.write(to: outDir.appendingPathComponent("\(entry.name).png"))
}
print("iconset written to \(outDir.path)")
