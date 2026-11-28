import AppKit

let size = NSSize(width: 660, height: 400)
let background = NSImage(size: size, flipped: false) { rect in
    NSColor(calibratedRed: 0.96, green: 0.97, blue: 1, alpha: 1).setFill()
    rect.fill()
    let title = "Reelflow" as NSString
    let titleStyle: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 26, weight: .semibold),
        .foregroundColor: NSColor(calibratedWhite: 0.16, alpha: 1)
    ]
    let titleSize = title.size(withAttributes: titleStyle)
    title.draw(at: NSPoint(x: (size.width - titleSize.width) / 2, y: 315), withAttributes: titleStyle)
    let hint = "Drag Reelflow to Applications to install" as NSString
    let hintStyle: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 14),
        .foregroundColor: NSColor(calibratedWhite: 0.40, alpha: 1)
    ]
    let hintSize = hint.size(withAttributes: hintStyle)
    hint.draw(at: NSPoint(x: (size.width - hintSize.width) / 2, y: 282), withAttributes: hintStyle)
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 305, y: 210)); arrow.line(to: NSPoint(x: 355, y: 210))
    arrow.move(to: NSPoint(x: 343, y: 222)); arrow.line(to: NSPoint(x: 355, y: 210)); arrow.line(to: NSPoint(x: 343, y: 198))
    arrow.lineWidth = 3
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor(calibratedRed: 0.40, green: 0.44, blue: 0.70, alpha: 1).setStroke()
    arrow.stroke()
    return true
}
let bitmap = NSBitmapImageRep(data: background.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
