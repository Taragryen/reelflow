import AppKit

// Exercise real window layout after replacing the image, including large portraits.
func runLayoutRegression(_ delegate: AppDelegate) {
    let suite = "reelflow.settings-test." + UUID().uuidString
    delegate.preferences = UserDefaults(suiteName: suite)!
    defer { delegate.preferences.removePersistentDomain(forName: suite) }
    delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    let window = delegate.window!
    let content = window.contentView!
    func settle() {
        content.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
        content.layoutSubtreeIfNeeded()
    }
    settle()
    for windowSize in [NSSize(width: 1000, height: 720), NSSize(width: 720, height: 400)] {
        window.setContentSize(windowSize)
        settle()
        let expected = window.frame.size
        for imageSize in [NSSize(width: 3840, height: 2160), NSSize(width: 2160, height: 3840),
                          NSSize(width: 8000, height: 6000), NSSize(width: 100, height: 100)] {
            delegate.imageView.image = NSImage(size: imageSize, flipped: false) { rect in
                NSColor.systemOrange.setFill()
                rect.fill()
                return true
            }
            delegate.adjustWindowForImage()
            settle()
            let actual = window.frame.size
            guard abs(actual.width - expected.width) < 1, abs(actual.height - expected.height) < 1 else {
                fputs("FAIL: image \(imageSize) resized window from \(expected) to \(actual)\n", stderr)
                exit(1)
            }
            guard let panel = content.subviews.last,
                  content.bounds.contains(panel.frame), panel.frame.width > 100, panel.frame.height > 40,
                  let buttonParent = delegate.chooseButton.superview,
                  content.bounds.contains(buttonParent.convert(delegate.chooseButton.frame, to: content)) else {
                fputs("FAIL: controls outside window\n", stderr)
                exit(1)
            }
            print("PASS: image \(imageSize), window \(actual), controls visible")
        }
    }
    delegate.showSettings()
    settle()
    guard delegate.settingsPopover.isShown,
          let settingsView = delegate.settingsPopover.contentViewController?.view,
          settingsView.bounds.contains(delegate.interval.convert(delegate.interval.bounds, to: settingsView)),
          settingsView.bounds.contains(delegate.resizeMode.convert(delegate.resizeMode.bounds, to: settingsView)) else {
        fputs("FAIL: settings controls outside popover\n", stderr)
        exit(1)
    }
    delegate.settingsPopover.performClose(nil)
    print("PASS: settings popover opens and contains both controls")
    delegate.resizeMode.selectItem(at: 1)
    var resizedFrames: [NSRect] = []
    for imageSize in [NSSize(width: 8000, height: 4000), NSSize(width: 4000, height: 8000)] {
        delegate.imageView.image = NSImage(size: imageSize)
        delegate.resizeModeChanged()
        settle()
        guard let screen = window.screen, screen.visibleFrame.contains(window.frame),
              let panel = content.subviews.last, content.bounds.contains(panel.frame) else {
            fputs("FAIL: automatic sizing moved window or controls off screen\n", stderr)
            exit(1)
        }
        resizedFrames.append(window.frame)
        print("PASS: automatic sizing for \(imageSize), frame \(window.frame)")
    }
    guard resizedFrames[0].size != resizedFrames[1].size else {
        fputs("FAIL: toggle did not resize window for different image proportions\n", stderr)
        exit(1)
    }
    delegate.resizeMode.selectItem(at: 0)
    let frozenFrame = window.frame
    delegate.imageView.image = NSImage(size: NSSize(width: 9000, height: 1000))
    delegate.resizeModeChanged()
    settle()
    guard window.frame == frozenFrame else {
        fputs("FAIL: disabling automatic sizing did not preserve window\n", stderr)
        exit(1)
    }
    print("PASS: disabling automatic sizing preserves current window")
    delegate.interval.selectItem(at: 4)
    delegate.intervalChanged()
    delegate.resizeMode.selectItem(at: 1)
    delegate.resizeModeChanged()
    let restored = AppDelegate()
    restored.preferences = UserDefaults(suiteName: suite)!
    restored.interval.addItems(withTitles: delegate.interval.itemTitles)
    restored.resizeMode.addItems(withTitles: ["Fixed", "Fit"])
    restored.restoreSettings()
    guard restored.interval.indexOfSelectedItem == 4, restored.resizeMode.indexOfSelectedItem == 1 else {
        fputs("FAIL: settings did not survive a fresh instance\n", stderr)
        exit(1)
    }
    restored.preferences.set(999, forKey: "imageDisplayDuration")
    restored.restoreSettings()
    guard restored.interval.indexOfSelectedItem == 2 else {
        fputs("FAIL: invalid saved duration did not use default\n", stderr)
        exit(1)
    }
    print("PASS: settings restore in a fresh instance; invalid duration defaults to 3 seconds")
    window.orderOut(nil)
}
