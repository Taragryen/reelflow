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
        let appMenu = NSApp.mainMenu?.items.first?.submenu
        let updates = appMenu?.items.first { $0.action == #selector(AppDelegate.checkForUpdates) }
        check(updates?.title == (selection == 1 ? "Check for Updates…" : "检查更新…") &&
              updates?.target === delegate, "update command follows language and targets the delegate")
        check(delegate.tr("update_available", "1.10.0").contains("1.10.0"), "update version is formatted")
        check(delegate.chooseButton.toolTip == title && delegate.chooseButton.title.isEmpty && delegate.welcomeView.chooseButton.title == title, "switch updates visible controls")
        check(!delegate.welcomeView.isHidden && delegate.playbackPanel.isHidden, "empty launch shows welcome instead of playback controls")
        check(delegate.interval.indexOfSelectedItem == 4, "switch preserves photo duration")
        let content = delegate.window.contentView!
        check(content.bounds.contains(content.subviews.last!.frame), "localized controls fit minimum window")
        delegate.showSettings()
        settle()
        let settings = delegate.settingsPopover.contentViewController!.view
        check(delegate.loopTitle.stringValue == delegate.tr("loop_playback") &&
              delegate.loopSwitch.accessibilityLabel() == delegate.loopTitle.stringValue, "loop control follows language")
        func frame(_ view: NSView) -> NSRect { view.convert(view.bounds, to: settings) }
        check(abs(frame(delegate.loopTitle).minX - frame(delegate.durationTitle).minX) < 1 &&
              abs(frame(delegate.loopSwitch).maxX - frame(delegate.interval).maxX) < 4 &&
              abs(frame(delegate.loopSwitch).maxX - (settings.bounds.maxX - 20)) < 4,
              "loop label and switch align with settings edges")
        for control in [delegate.durationTitle, delegate.interval, delegate.loopTitle, delegate.loopSwitch, delegate.resizeMode, delegate.languageTitle, delegate.languagePicker, delegate.appearanceTitle, delegate.appearancePicker] {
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
    for (selection, name) in [(2, NSAppearance.Name.darkAqua), (1, NSAppearance.Name.aqua)] {
        let request = delegate.generation
        delegate.appearancePicker.selectItem(at: selection)
        delegate.appearanceChanged()
        settle()
        check(delegate.window.appearance?.name == name && delegate.settingsPopover.appearance?.name == name,
              "appearance applies to window and settings")
        check(delegate.generation == request, "appearance change does not reload media")
        delegate.languagePicker.selectItem(at: 1)
        delegate.languageChanged()
        check(delegate.appearancePicker.indexOfSelectedItem == selection, "language switch preserves appearance")
        check(UserDefaults(suiteName: suite)!.string(forKey: "appAppearance") == delegate.appearanceChoices[selection],
              "appearance preference persists")
        delegate.window.appearance = nil
        delegate.restoreSettings()
        check(delegate.window.appearance?.name == name, "saved appearance restores")
    }
    delegate.appearancePicker.selectItem(at: 0)
    delegate.appearanceChanged()
    check(NSApp.appearance == nil && delegate.window.appearance == nil && delegate.settingsPopover.appearance == nil,
          "follow system removes appearance overrides")
    delegate.window.orderOut(nil)
}
