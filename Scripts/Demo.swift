import AppKit

// Render the real app window with original, procedural demo artwork.
func exportDemo(_ delegate: AppDelegate) {
    let suite = "reelflow.demo." + UUID().uuidString
    delegate.preferences = UserDefaults(suiteName: suite)!
    delegate.preferences.set("en", forKey: "appLanguage")
    defer { delegate.preferences.removePersistentDomain(forName: suite) }
    let artwork = NSImage(size: NSSize(width: 1600, height: 1000), flipped: false) { rect in
        NSGradient(colors: [NSColor(calibratedRed: 0.95, green: 0.65, blue: 0.48, alpha: 1),
                            NSColor(calibratedRed: 0.32, green: 0.37, blue: 0.60, alpha: 1),
                            NSColor(calibratedRed: 0.10, green: 0.18, blue: 0.34, alpha: 1)])!.draw(in: rect, angle: 90)
        NSColor(calibratedRed: 1, green: 0.86, blue: 0.64, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 1060, y: 590, width: 130, height: 130)).fill()
        let ridges: [[NSPoint]] = [
            [.init(x: 0,y: 350), .init(x: 190,y: 540), .init(x: 350,y: 420), .init(x: 640,y: 750), .init(x: 890,y: 440), .init(x: 1190,y: 520), .init(x: 1600,y: 330)],
            [.init(x: 0,y: 300), .init(x: 320,y: 380), .init(x: 580,y: 260), .init(x: 930,y: 470), .init(x: 1220,y: 330), .init(x: 1600,y: 420)],
            [.init(x: 0,y: 180), .init(x: 280,y: 270), .init(x: 600,y: 160), .init(x: 980,y: 260), .init(x: 1300,y: 170), .init(x: 1600,y: 290)]
        ]
        let colors = [NSColor(calibratedRed: 0.32, green: 0.36, blue: 0.51, alpha: 1),
                      NSColor(calibratedRed: 0.16, green: 0.25, blue: 0.38, alpha: 1),
                      NSColor(calibratedRed: 0.07, green: 0.16, blue: 0.26, alpha: 1)]
        for (points, color) in zip(ridges, colors) {
            let path = NSBezierPath()
            path.move(to: .zero)
            for point in points { path.line(to: point) }
            path.line(to: NSPoint(x: 1600, y: 0)); path.close()
            color.setFill(); path.fill()
        }
        return true
    }
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("Reelflow-Demo-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    let url = temp.appendingPathComponent("Mountain dusk.png")
    let bitmap = NSBitmapImageRep(data: artwork.tiffRepresentation!)!
    try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
    delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    delegate.window.setContentSize(NSSize(width: 1000, height: 650))
    delegate.window.appearance = NSAppearance(named: .darkAqua)
    delegate.setMediaFolders([MediaFolder(url: URL(fileURLWithPath: "/Demo/Landscapes"), files: [url, url]),
                              MediaFolder(url: URL(fileURLWithPath: "/Demo/Travel"), files: [url])])
    delegate.playButton.isEnabled = true
    delegate.showImage()
    let deadline = Date(timeIntervalSinceNow: 5)
    while delegate.mediaLoading && Date() < deadline {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
    }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
    let view = delegate.window.contentView!.superview!
    view.layoutSubtreeIfNeeded()
    let snapshot = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: snapshot)
    try! snapshot.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/demo.png"))
    delegate.stopVideo()
    delegate.mediaLoader.cancelAll()
    delegate.window.orderOut(nil)
    print("Saved docs/demo.png")
}
