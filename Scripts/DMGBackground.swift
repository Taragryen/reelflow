import AppKit

// Match the Finder window and icon centers in create-dmg.sh.
let size = NSSize(width: 660, height: 340)
let iconY: CGFloat = size.height - 156

func drawBackground() {
    NSColor.white.setFill()
    NSRect(origin: .zero, size: size).fill()

    // Echo the overlapping indigo and blue washes on the welcome screen.
    let washes: [(NSColor, NSRect)] = [
        (.systemIndigo, NSRect(x: -110, y: 28, width: 620, height: 410)),
        (.systemBlue, NSRect(x: 240, y: -135, width: 630, height: 445))
    ]
    for (color, rect) in washes {
        NSGradient(starting: color.withAlphaComponent(0.16), ending: color.withAlphaComponent(0))?
            .draw(in: NSBezierPath(ovalIn: rect), relativeCenterPosition: .zero)
    }

    let hint = NSMutableAttributedString(string: "Drag Reelflow to Applications", attributes: [
        .font: NSFont.systemFont(ofSize: 16),
        .foregroundColor: NSColor(white: 0.32, alpha: 1)
    ])
    for name in ["Reelflow", "Applications"] {
        hint.addAttributes([
            .font: NSFont.systemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: NSColor(white: 0.13, alpha: 1)
        ], range: (hint.string as NSString).range(of: name))
    }
    hint.draw(at: NSPoint(x: round((size.width - hint.size().width) / 2), y: size.height - 56))

    let blue = NSColor(srgbRed: 0.16, green: 0.35, blue: 0.92, alpha: 1)
    for (offset, opacity) in [CGFloat(0.25), 0.55, 1].enumerated() {
        let x = size.width / 2 + CGFloat(offset - 1) * 16
        let chevron = NSBezierPath()
        chevron.move(to: NSPoint(x: x - 3.5, y: iconY + 9))
        chevron.line(to: NSPoint(x: x + 3.5, y: iconY))
        chevron.line(to: NSPoint(x: x - 3.5, y: iconY - 9))
        chevron.lineWidth = 3.5
        chevron.lineCapStyle = .round
        chevron.lineJoinStyle = .round
        blue.withAlphaComponent(opacity).setStroke()
        chevron.stroke()
    }
}

// Supply both resolutions so Finder can render the text sharply on Retina displays.
let images = [1, 2].map { scale -> NSBitmapImageRep in
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
                                  pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    drawBackground()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap
}
let data = NSBitmapImageRep.tiffRepresentationOfImageReps(in: images, using: .lzw, factor: 1)!
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
