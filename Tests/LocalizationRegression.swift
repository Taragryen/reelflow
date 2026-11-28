import AppKit

func runLocalizationRegression(_ delegate: AppDelegate) {
    func check(_ value: @autoclosure () -> Bool, _ message: String) {
        guard value() else { fputs("FAIL: \(message)\n", stderr); exit(1) }
        print("PASS: \(message)")
    }
    func settle() {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        delegate.window.contentView!.layoutSubtreeIfNeeded()
        delegate.settingsPopover.contentViewController?.view.layoutSubtreeIfNeeded()
    }
    let suite = "reelflow.localization-test." + UUID().uuidString
    delegate.preferences = UserDefaults(suiteName: suite)!
    defer { delegate.preferences.removePersistentDomain(forName: suite) }
    let bundle = delegate.localizer.bundle
    func table(_ language: String) -> [String: String] {
        let path = bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: language)!
        let data = try! Data(contentsOf: URL(fileURLWithPath: path))
        return try! PropertyListSerialization.propertyList(from: data, format: nil) as! [String: String]
    }
    let english = table("en"), chinese = table("zh-Hans")
    check(Set(english.keys) == Set(chinese.keys) && !english.isEmpty, "translation tables have matching keys")
    for key in english.keys {
        check(delegate.localizer.text(key, selection: "en") == english[key] &&
              delegate.localizer.text(key, selection: "zh-Hans") == chinese[key], "bundled translation: \(key)")
    }
    check(delegate.localizer.language(nil, preferredLanguages: ["en-US"]) == "en", "English system language")
    check(delegate.localizer.language(nil, preferredLanguages: ["zh-Hans-CN"]) == "zh-Hans", "Simplified Chinese system language")
    check(delegate.localizer.language(nil, preferredLanguages: ["fr-FR"]) == "en", "unsupported language falls back to English")
    check(delegate.localizer.language("en", preferredLanguages: ["zh-Hans"]) == "en", "manual preference overrides system")
    delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    delegate.window.setContentSize(NSSize(width: 720, height: 400))
    delegate.interval.selectItem(at: 4)
    delegate.intervalChanged()
    for (selection, title) in [(1, "Choose Folders…"), (2, "选择文件夹…")] {
        delegate.languagePicker.selectItem(at: selection)
        delegate.languageChanged()
        settle()
        check(delegate.chooseButton.title == title, "switch updates visible controls")
        check(delegate.interval.indexOfSelectedItem == 4, "switch preserves photo duration")
        let content = delegate.window.contentView!
        check(content.bounds.contains(content.subviews.last!.frame), "localized controls fit minimum window")
        delegate.showSettings()
        settle()
        let settings = delegate.settingsPopover.contentViewController!.view
        for control in [delegate.durationTitle, delegate.interval, delegate.resizeToggle, delegate.languageTitle, delegate.languagePicker] {
            check(settings.bounds.contains(control.convert(control.bounds, to: settings)), "settings control fits localized popover")
        }
        delegate.settingsPopover.performClose(nil)
        delegate.scanningFolderCount = 3
        delegate.updateStatus()
        check(delegate.status.stringValue.contains("3") && !delegate.status.stringValue.contains("%"), "scan count is formatted")
        delegate.scanningFolderCount = nil
        delegate.emptyStatusKey = "empty"
        delegate.updateStatus()
        check(delegate.status.stringValue == delegate.tr("empty"), "empty state follows language")
        delegate.files = [URL(fileURLWithPath: "/demo/photo.png")]
        delegate.mediaFailed = true
        delegate.currentIsVideo = false
        delegate.updateStatus()
        check(delegate.status.stringValue.hasSuffix(delegate.tr("image_error")), "image error follows language")
        delegate.currentIsVideo = true
        delegate.updateStatus()
        check(delegate.status.stringValue.hasSuffix(delegate.tr("video_error")), "video error follows language")
        delegate.files = []
    }
    check(UserDefaults(suiteName: suite)!.string(forKey: "appLanguage") == "zh-Hans", "language preference persists")
    delegate.window.orderOut(nil)
}
