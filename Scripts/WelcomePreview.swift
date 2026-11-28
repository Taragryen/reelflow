import AppKit

func exportWelcome(_ delegate: AppDelegate) {
    let suite = "reelflow.welcome-preview." + UUID().uuidString
    delegate.preferences = UserDefaults(suiteName: suite)!
    delegate.preferences.set("en", forKey: "appLanguage")
    defer { delegate.preferences.removePersistentDomain(forName: suite) }
    delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    delegate.window.setContentSize(NSSize(width: 1000, height: 650))
    for name in ["light", "dark"] {
        delegate.preferences.set(name, forKey: "appAppearance")
        delegate.applyAppearance()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.4))
        let view = delegate.window.contentView!.superview!
        view.layoutSubtreeIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/welcome-\(name).png"))
    }
    delegate.window.orderOut(nil)
}
