import AppKit
import SwiftUI

// Fit the existing artwork to the macOS icon grid. Stray pixels outside
// the rounded square can cause Finder to put the icon on a second tile.
let artwork = NSImage(contentsOfFile: CommandLine.arguments[1])!
artwork.size = NSSize(width: 1254, height: 1254)
// Bounds just inside the blue edge of Icon.png, measured from bottom left.
let source = NSRect(x: 86, y: 100, width: 1066, height: 1048)
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                              isPlanar: false, colorSpaceName: .deviceRGB,
                              bytesPerRow: 0, bitsPerPixel: 0)!
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high
let mask = RoundedRectangle(cornerRadius: tile.width * 0.225, style: .continuous)
context.cgContext.addPath(mask.path(in: tile).cgPath)
context.cgContext.clip()
NSColor(srgbRed: 0.08, green: 0.24, blue: 0.88, alpha: 1).setFill()
tile.fill()
artwork.draw(in: tile, from: source, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
