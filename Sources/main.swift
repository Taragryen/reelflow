import AppKit
import AVKit
import ImageIO
import UniformTypeIdentifiers

// Decode a screen-sized thumbnail rather than retaining full-resolution photos.
func loadImage(_ url: URL) -> NSImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 3840
          ] as CFDictionary) else { return nil }
    return NSImage(cgImage: image, size: .zero)
}

func collectMedia(_ folders: [URL]) -> [URL] {
    var urls = Set<URL>()
    for folder in folders {
        guard let iterator = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey, .contentTypeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { continue }
        for case let url as URL in iterator {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentTypeKey]),
                  values.isRegularFile == true,
                  (values.contentType?.conforms(to: .image) == true || isVideo(url)) else { continue }
            urls.insert(url.resolvingSymlinksInPath())
        }
    }
    return urls.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
}

struct MediaFolder {
    let url: URL
    let files: [URL]
}

func collectMediaFolders(_ folders: [URL]) -> [MediaFolder] {
    let roots = Set(folders.map { $0.resolvingSymlinksInPath() }).sorted {
        $0.path.localizedStandardCompare($1.path) == .orderedAscending
    }
    var seen = Set<URL>()
    return roots.compactMap { root in
        let files = collectMedia([root]).filter { seen.insert($0).inserted }
        return files.isEmpty ? nil : MediaFolder(url: root, files: files)
    }
}

func isVideo(_ url: URL) -> Bool {
    let type = UTType(filenameExtension: url.pathExtension)
    return type?.conforms(to: .movie) == true ||
        ["mp4", "mov", "m4v", "avi", "mkv", "webm"].contains(url.pathExtension.lowercased())
}

final class ReelflowVideoView: AVPlayerView {
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }
}

// Image dimensions must never become a minimum size for the window.
final class ReelflowImageView: NSImageView {
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }
}

final class VideoProgressSlider: NSSlider {
    var beginTracking: (() -> Void)?
    var endTracking: (() -> Void)?
    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        beginTracking?()
        super.mouseDown(with: event)
        endTracking?()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow!
    var imageView = ReelflowImageView()
    var videoView = ReelflowVideoView()
    var player = AVPlayer()
    let mediaStage = NSView()
    var activeMediaView = NSView()
    var outgoingMediaView: NSView?
    var mediaLoading = false
    var transitionStarted = false
    let transitionDuration = 0.4
    var videoDisplayObservation: NSKeyValueObservation?
    var videoStatusObservation: NSKeyValueObservation?
    var videoSizeObservation: NSKeyValueObservation?
    var videoNotifications: [NSObjectProtocol] = []
    var timeObserver: Any?
    var durationObservation: NSKeyValueObservation?
    let progressSlider = VideoProgressSlider()
    let elapsedLabel = NSTextField(labelWithString: "0:00")
    let durationLabel = NSTextField(labelWithString: "--:--")
    let progressRow = NSStackView()
    var panelHeight: NSLayoutConstraint!
    var playbackPanel: NSView!
    var welcomeView: WelcomeView!
    let settingsPopover = NSPopover()
    let settingsButton = NSButton(title: "", target: nil, action: nil)
    var scrubbing = false
    var seekPending = false
    var seekSequence = 0
    var currentIsVideo = false
    var mediaFailed = false
    var videoEnded = false
    var playbackEnded = false
    let loopTitle = NSTextField(labelWithString: "")
    let loopSwitch = NSSwitch()
    var loopEnabled: Bool { preferences.object(forKey: "loopPlayback") as? Bool ?? true }
    var localizer = Localizer()
    var localizedButtons: [(NSButton, String)] = []
    let durationTitle = NSTextField(labelWithString: "")
    let languageTitle = NSTextField(labelWithString: "")
    let languagePicker = NSPopUpButton()
    let appearanceTitle = NSTextField(labelWithString: "")
    let appearancePicker = NSPopUpButton()
    let appearanceChoices = ["system", "light", "dark"]
    var emptyStatusKey = "welcome"
    var scanningFolderCount: Int?
    let status = NSTextField(labelWithString: "")
    let playButton = NSButton(title: "", target: nil, action: nil)
    let chooseButton = NSButton(title: "", target: nil, action: nil)
    let nextFolderButton = NSButton(title: "", target: nil, action: nil)
    var folderStarts: [(url: URL, index: Int)] = []
    var preferences = UserDefaults.standard
    let imageDurations: [Double] = [1, 2, 3, 5, 10, 30]
    let interval = NSPopUpButton()
    let resizeTitle = NSTextField(labelWithString: "")
    let resizeMode = NSPopUpButton()
    var files: [URL] = []
    var index = 0
    var playing = false
    var timer: Timer?
    var generation = 0
    var keyMonitor: Any?
    let worker = DispatchQueue(label: "reelflow.scanner", qos: .userInitiated)
    let mediaLoader = MediaLoader()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Use the bundled artwork directly in the Dock. Newer macOS versions
        // may otherwise place legacy ICNS artwork inside an extra gray tile.
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = icon
        }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 720),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Reelflow"
        window.delegate = self
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.minSize = NSSize(width: 720, height: 400)
        window.collectionBehavior = [.fullScreenPrimary]
        window.backgroundColor = .black
        let content = window.contentView!
        mediaStage.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(mediaStage)
        NSLayoutConstraint.activate([
            mediaStage.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            mediaStage.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            mediaStage.topAnchor.constraint(equalTo: content.topAnchor),
            mediaStage.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        createMediaView()
        let icon = localizer.bundle.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
        welcomeView = WelcomeView(icon: icon)
        welcomeView.translatesAutoresizingMaskIntoConstraints = false
        welcomeView.chooseButton.target = self
        welcomeView.chooseButton.action = #selector(chooseFolders)
        welcomeView.settingsButton.target = self
        welcomeView.settingsButton.action = #selector(showSettings)
        content.addSubview(welcomeView)
        NSLayoutConstraint.activate([
            welcomeView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            welcomeView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            welcomeView.topAnchor.constraint(equalTo: content.topAnchor),
            welcomeView.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])

        chooseButton.target = self
        chooseButton.action = #selector(chooseFolders)
        nextFolderButton.target = self
        nextFolderButton.action = #selector(nextFolder)
        nextFolderButton.isEnabled = false
        settingsButton.target = self
        settingsButton.action = #selector(showSettings)
        playButton.target = self
        playButton.action = #selector(togglePlay)
        let previous = NSButton(title: "", target: self, action: #selector(previousImage))
        let next = NSButton(title: "", target: self, action: #selector(nextImage))
        let fullScreen = NSButton(title: "", target: self, action: #selector(toggleFullScreen))
        for (button, symbol, label) in [
            (chooseButton, "folder.badge.plus", "choose_folders"),
            (previous, "backward.end.fill", "previous"),
            (playButton, "pause.fill", "play_shortcut"),
            (next, "forward.end.fill", "next"),
            (nextFolderButton, "folder.fill", "next_folder"),
            (fullScreen, "arrow.up.left.and.arrow.down.right", "fullscreen"),
            (settingsButton, "gearshape", "settings")
        ] {
            localizedButtons.append((button, label))
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tr(label))
            button.title = ""
            button.imagePosition = .imageOnly
            button.bezelStyle = .rounded
            button.isBordered = false
            button.controlSize = .large
            button.toolTip = label
            button.setAccessibilityLabel(label)
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
            button.heightAnchor.constraint(equalToConstant: 32).isActive = true
        }
        interval.addItems(withTitles: imageDurations.map { tr("seconds", Int($0)) })
        restoreSettings()
        interval.target = self
        interval.action = #selector(intervalChanged)
        resizeMode.target = self
        resizeMode.action = #selector(resizeModeChanged)

        resizeMode.addItems(withTitles: [tr("window_fixed"), tr("window_fit")])
        resizeMode.selectItem(at: preferences.bool(forKey: "resizeWindowToMedia") ? 1 : 0)
        let settingsController = NSViewController()
        settingsController.view = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 244))
        let intervalRow = NSStackView(views: [durationTitle, interval])
        languagePicker.target = self
        languagePicker.action = #selector(languageChanged)
        let languageRow = NSStackView(views: [languageTitle, languagePicker])
        let resizeRow = NSStackView(views: [resizeTitle, resizeMode])
        appearancePicker.target = self
        appearancePicker.action = #selector(appearanceChanged)
        let appearanceRow = NSStackView(views: [appearanceTitle, appearancePicker])
        for picker in [interval, resizeMode, languagePicker, appearancePicker] {
            picker.widthAnchor.constraint(equalToConstant: 150).isActive = true
        }
        loopSwitch.target = self
        loopSwitch.action = #selector(loopChanged)
        let loopRow = NSStackView(views: [loopTitle, loopSwitch])
        loopSwitch.setContentHuggingPriority(.required, for: .horizontal)
        let rows = [intervalRow, loopRow, resizeRow, languageRow, appearanceRow]
        let settingsContent = NSStackView(views: rows)
        for row in rows {
            row.spacing = 16
            row.alignment = .centerY
            row.distribution = .fill
            row.widthAnchor.constraint(equalTo: settingsContent.widthAnchor).isActive = true
        }
        loopRow.heightAnchor.constraint(equalTo: intervalRow.heightAnchor).isActive = true
        settingsContent.orientation = .vertical
        settingsContent.alignment = .leading
        settingsContent.spacing = 16
        settingsContent.translatesAutoresizingMaskIntoConstraints = false
        settingsController.view.addSubview(settingsContent)
        NSLayoutConstraint.activate([
            settingsContent.leadingAnchor.constraint(equalTo: settingsController.view.leadingAnchor, constant: 20),
            settingsContent.trailingAnchor.constraint(equalTo: settingsController.view.trailingAnchor, constant: -20),
            settingsContent.centerYAnchor.constraint(equalTo: settingsController.view.centerYAnchor)
        ])
        settingsPopover.contentViewController = settingsController
        settingsPopover.contentSize = NSSize(width: 360, height: 244)
        settingsPopover.behavior = .transient
        let controls = NSStackView(views: [chooseButton, previous, playButton, next, nextFolderButton,
                                           fullScreen, settingsButton])
        controls.spacing = 12
        controls.alignment = .centerY
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingMiddle
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        status.alignment = .center
        status.font = .systemFont(ofSize: 11, weight: .medium)
        progressSlider.target = self
        progressSlider.action = #selector(seekVideo)
        progressSlider.isContinuous = true
        progressSlider.minValue = 0
        progressSlider.maxValue = 1
        progressSlider.setAccessibilityLabel(tr("video_progress"))
        progressSlider.beginTracking = { [weak self] in self?.beginScrubbing() }
        progressSlider.endTracking = { [weak self] in self?.endScrubbing() }
        progressRow.spacing = 8
        progressRow.alignment = .centerY
        for label in [elapsedLabel, durationLabel] {
            label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            label.textColor = .secondaryLabelColor
            label.widthAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        }
        durationLabel.alignment = .right
        for view in [elapsedLabel, progressSlider, durationLabel] { progressRow.addArrangedSubview(view) }
        progressRow.isHidden = true
        let panelContent = NSView()
        let effect: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = 28
            glass.contentView = panelContent
            if #available(macOS 27.0, *) {
                // The release runner builds with the macOS 26 SDK.
                glass.setValue(true, forKey: "effectIsInteractive")
            }
            effect = glass
        } else {
            let blur = NSVisualEffectView()
            blur.material = .hudWindow
            blur.blendingMode = .withinWindow
            blur.state = .active
            blur.wantsLayer = true
            blur.layer?.cornerRadius = 28
            blur.layer?.masksToBounds = true
            panelContent.autoresizingMask = [.width, .height]
            blur.addSubview(panelContent)
            effect = blur
        }
        let panel = NSView()
        effect.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(effect)
        NSLayoutConstraint.activate([
            effect.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            effect.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            effect.topAnchor.constraint(equalTo: panel.topAnchor),
            effect.bottomAnchor.constraint(equalTo: panel.bottomAnchor)
        ])
        playbackPanel = panel
        panel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(panel)
        for view in [controls, status, progressRow] {
            view.translatesAutoresizingMaskIntoConstraints = false
            panelContent.addSubview(view)
        }
        panelHeight = panel.heightAnchor.constraint(equalToConstant: 84)
        NSLayoutConstraint.activate([
            panel.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            panel.widthAnchor.constraint(equalTo: controls.widthAnchor, constant: 40),
            panel.leadingAnchor.constraint(greaterThanOrEqualTo: content.leadingAnchor, constant: 20),
            panel.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -20),
            panel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            panelHeight,
            controls.centerXAnchor.constraint(equalTo: panelContent.centerXAnchor),
            controls.topAnchor.constraint(equalTo: panelContent.topAnchor, constant: 12),
            progressRow.topAnchor.constraint(equalTo: controls.bottomAnchor, constant: 6),
            progressRow.leadingAnchor.constraint(equalTo: panelContent.leadingAnchor, constant: 20),
            progressRow.trailingAnchor.constraint(equalTo: panelContent.trailingAnchor, constant: -20),
            progressRow.heightAnchor.constraint(equalToConstant: 24),
            status.leadingAnchor.constraint(equalTo: panelContent.leadingAnchor, constant: 20),
            status.trailingAnchor.constraint(equalTo: panelContent.trailingAnchor, constant: -20),
            status.bottomAnchor.constraint(equalTo: panelContent.bottomAnchor, constant: -12)
        ])
        playButton.isEnabled = false
        applyLocalization()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window.isKeyWindow, NSApp.modalWindow == nil,
                  event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return event }
            switch event.keyCode {
            case 49: self.togglePlay()
            case 123: self.previousImage()
            case 124: self.nextImage()
            case 3: self.toggleFullScreen()
            case 53 where self.window.styleMask.contains(.fullScreen): self.toggleFullScreen()
            default: return event
            }
            return nil
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func tr(_ key: String, _ arguments: CVarArg...) -> String {
        localizer.text(key, selection: preferences.string(forKey: "appLanguage"), arguments: arguments)
    }

    func applyLocalization() {
        for (button, key) in localizedButtons {
            button.toolTip = tr(key)
            button.setAccessibilityLabel(tr(key))
        }
        chooseButton.title = ""
        welcomeView.chooseButton.title = tr("choose_folders")
        welcomeView.chooseButton.setAccessibilityLabel(tr("choose_folders"))
        welcomeView.hint.stringValue = tr("welcome_hint")
        welcomeView.settingsButton.toolTip = tr("settings")
        welcomeView.settingsButton.setAccessibilityLabel(tr("settings"))
        durationTitle.stringValue = tr("photo_duration")
        loopTitle.stringValue = tr("loop_playback")
        loopTitle.toolTip = tr("loop_help")
        loopSwitch.toolTip = loopTitle.toolTip
        loopSwitch.setAccessibilityLabel(loopTitle.stringValue)
        resizeTitle.stringValue = tr("window_size")
        let selectedResizeMode = max(0, resizeMode.indexOfSelectedItem)
        resizeMode.removeAllItems()
        resizeMode.addItems(withTitles: [tr("window_fixed"), tr("window_fit")])
        resizeMode.selectItem(at: selectedResizeMode)
        resizeMode.toolTip = tr("resize_help")
        resizeMode.setAccessibilityLabel(tr("window_size"))
        let selectedInterval = max(0, interval.indexOfSelectedItem)
        interval.removeAllItems()
        interval.addItems(withTitles: imageDurations.map { tr("seconds", Int($0)) })
        interval.selectItem(at: selectedInterval)
        languageTitle.stringValue = tr("language")
        languagePicker.removeAllItems()
        languagePicker.addItems(withTitles: [tr("system"), "English", "简体中文"])
        languagePicker.selectItem(at: Localizer.choices.firstIndex(of: preferences.string(forKey: "appLanguage") ?? "system") ?? 0)
        languagePicker.toolTip = tr("language_help")
        appearanceTitle.stringValue = tr("appearance")
        appearancePicker.removeAllItems()
        appearancePicker.addItems(withTitles: [tr("system"), tr("appearance_light"), tr("appearance_dark")])
        appearancePicker.selectItem(at: appearanceChoices.firstIndex(of: preferences.string(forKey: "appAppearance") ?? "system") ?? 0)
        appearancePicker.setAccessibilityLabel(tr("appearance"))
        progressSlider.setAccessibilityLabel(tr("video_progress"))
        interval.setAccessibilityLabel(tr("photo_duration"))
        languagePicker.setAccessibilityLabel(tr("language"))
        buildMenu()
        updatePlayIcon()
        updateStatus()
    }

    @objc func languageChanged() {
        guard Localizer.choices.indices.contains(languagePicker.indexOfSelectedItem) else { return }
        preferences.set(Localizer.choices[languagePicker.indexOfSelectedItem], forKey: "appLanguage")
        applyLocalization()
    }

    @objc func appearanceChanged() {
        guard appearanceChoices.indices.contains(appearancePicker.indexOfSelectedItem) else { return }
        preferences.set(appearanceChoices[appearancePicker.indexOfSelectedItem], forKey: "appAppearance")
        applyAppearance()
    }

    func applyAppearance() {
        let appearance: NSAppearance?
        switch preferences.string(forKey: "appAppearance") {
        case "light": appearance = NSAppearance(named: .aqua)
        case "dark": appearance = NSAppearance(named: .darkAqua)
        default: appearance = nil
        }
        NSApp.appearance = appearance
        window?.appearance = appearance
        settingsPopover.appearance = appearance
    }

    func updateStatus() {
        let isWelcome = files.isEmpty
        welcomeView?.isHidden = !isWelcome
        playbackPanel?.isHidden = isWelcome
        playbackPanel?.alphaValue = isWelcome ? 0 : 1
        mediaStage.isHidden = isWelcome
        if let welcomeView {
            welcomeView.chooseButton.isEnabled = scanningFolderCount == nil
            if let count = scanningFolderCount {
                welcomeView.subtitle.stringValue = tr("scanning", count)
            } else {
                welcomeView.subtitle.stringValue = tr(emptyStatusKey == "empty" ? "empty" : "welcome_tagline")
            }
        }
        if let count = scanningFolderCount {
            status.stringValue = tr("scanning", count)
            status.toolTip = nil
        } else if files.indices.contains(index) {
            let url = files[index]
            status.stringValue = "\(index + 1) / \(files.count) · \(url.lastPathComponent)"
            if let folder = folderStarts.last(where: { $0.index <= index }) {
                status.stringValue += " · " + folder.url.lastPathComponent
            }
            if mediaFailed { status.stringValue += " · " + tr(currentIsVideo ? "video_error" : "image_error") }
            status.toolTip = url.path
        } else {
            status.stringValue = tr(emptyStatusKey)
            status.toolTip = nil
        }
    }

    func buildMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        let updates = appMenu.addItem(withTitle: tr("check_updates"), action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: tr("quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let fileItem = NSMenuItem()
        menu.addItem(fileItem)
        let fileMenu = NSMenu(title: tr("file"))
        let open = fileMenu.addItem(withTitle: tr("choose_folders"), action: #selector(chooseFolders), keyEquivalent: "o")
        open.target = self
        fileItem.submenu = fileMenu
        NSApp.mainMenu = menu
    }

    @objc func checkForUpdates() {
        guard window.attachedSheet == nil else { return }
        let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let progress = NSAlert()
        progress.messageText = tr("checking_updates")
        progress.addButton(withTitle: tr("cancel")).keyEquivalent = "\u{1b}"
        let task = Task { @MainActor in
            let result = await UpdateChecker.check(current: current)
            guard !Task.isCancelled, window.attachedSheet === progress.window else { return }
            window.endSheet(progress.window)
            showUpdateResult(result, current: current)
        }
        progress.beginSheetModal(for: window) { _ in task.cancel() }
    }

    func showUpdateResult(_ result: UpdateChecker.Result, current: String) {
        let alert = NSAlert()
        switch result {
        case .available(let latest):
            alert.messageText = tr("update_available", latest)
            alert.informativeText = tr("update_details", current)
        case .upToDate:
            alert.messageText = tr("up_to_date")
            alert.informativeText = tr("current_version", current)
            alert.addButton(withTitle: tr("ok"))
            alert.beginSheetModal(for: window)
            return
        case .failed:
            alert.alertStyle = .warning
            alert.messageText = tr("update_failed")
            alert.informativeText = tr("update_failed_help")
        }
        alert.addButton(withTitle: tr("view_release"))
        alert.addButton(withTitle: tr("cancel"))
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn {
                NSWorkspace.shared.open(UpdateChecker.latestURL)
            }
        }
    }

    @objc func chooseFolders() {
        let wasPlaying = playing
        playing = false
        player.pause()
        timer?.invalidate()
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = true
        picker.prompt = tr("start")
        picker.message = tr("picker_help")
        guard picker.runModal() == .OK else {
            playing = wasPlaying
            if playing, currentIsVideo, !mediaFailed, !mediaLoading {
                if videoEnded { advancePlayback() } else { player.play() }
            }
            scheduleTimer()
            return
        }
        mediaLoader.cancelAll()
        stopVideo()
        outgoingMediaView?.removeFromSuperview()
        outgoingMediaView = nil
        activeMediaView.removeFromSuperview()
        createMediaView()
        mediaLoading = false
        generation += 1
        let request = generation
        let folders = picker.urls
        playing = false
        files = []
        folderStarts = []
        nextFolderButton.isEnabled = false
        imageView.image = nil
        playButton.isEnabled = false
        updatePlayIcon()
        scanningFolderCount = folders.count
        updateStatus()
        worker.async {
            let groups = collectMediaFolders(folders)
            DispatchQueue.main.async {
                guard self.generation == request else { return }
                self.scanningFolderCount = nil
                self.emptyStatusKey = "empty"
                self.setMediaFolders(groups)
                self.index = 0
                self.playing = !self.files.isEmpty
                self.playButton.isEnabled = !self.files.isEmpty
                self.updatePlayIcon()
                if self.files.isEmpty {
                    self.updateStatus()
                } else { self.showImage() }
            }
        }
    }

    func createMediaView() {
        activeMediaView = NSView(frame: mediaStage.bounds)
        activeMediaView.autoresizingMask = [.width, .height]
        activeMediaView.wantsLayer = true
        activeMediaView.layer?.backgroundColor = NSColor.black.cgColor
        mediaStage.addSubview(activeMediaView)
        imageView = ReelflowImageView(frame: activeMediaView.bounds)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.autoresizingMask = [.width, .height]
        activeMediaView.addSubview(imageView)
        player = AVPlayer()
        videoView = ReelflowVideoView(frame: activeMediaView.bounds)
        videoView.player = player
        videoView.controlsStyle = .none
        videoView.videoGravity = .resizeAspect
        videoView.isHidden = true
        videoView.autoresizingMask = [.width, .height]
        activeMediaView.addSubview(videoView)
    }

    func prepareTransition() {
        stopVideo(preserveFrame: true)
        // Keep the last visible media while the next item decodes. If navigation
        // interrupts loading, discard only the invisible pending item.
        if !mediaLoading || transitionStarted {
            outgoingMediaView?.removeFromSuperview()
            activeMediaView.layer?.removeAllAnimations()
            activeMediaView.alphaValue = 1
            outgoingMediaView = activeMediaView
        } else {
            activeMediaView.removeFromSuperview()
        }
        createMediaView()
        activeMediaView.alphaValue = 0
        mediaLoading = true
        transitionStarted = false
    }

    func revealMedia(request: Int) {
        guard generation == request, mediaLoading, !transitionStarted else { return }
        transitionStarted = true
        let incoming = activeMediaView
        let outgoing = outgoingMediaView
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : transitionDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            incoming.animator().alphaValue = 1
        } completionHandler: { [weak self] in
            guard let self, self.generation == request else { return }
            outgoing?.removeFromSuperview()
            self.outgoingMediaView = nil
            self.mediaLoading = false
            self.updateVideoProgress()
            self.transitionStarted = false
            if self.currentIsVideo, !self.mediaFailed, self.playing { self.player.play() }
            self.scheduleTimer()
            self.preloadNext()
        }
    }

    func preloadNext() {
        guard files.count > 1 else { mediaLoader.clearPrefetch(); return }
        mediaLoader.preload(files[(index + 1) % files.count])
    }

    func showImage() {
        timer?.invalidate()
        guard !files.isEmpty else { return }
        playbackEnded = false
        generation += 1
        let request = generation
        let url = files[index]
        prepareTransition()
        currentIsVideo = isVideo(url)
        progressRow.isHidden = !currentIsVideo
        panelHeight.constant = currentIsVideo ? 116 : 84
        mediaFailed = false
        imageView.image = nil
        imageView.isHidden = currentIsVideo
        videoView.isHidden = !currentIsVideo
        updateStatus()
        if currentIsVideo {
            showVideo(url, request: request)
            return
        }
        mediaLoader.load(url) { [weak self] image in
            guard let self, self.generation == request else { return }
            self.imageView.image = image
            self.adjustWindowForImage()
            if image == nil { self.mediaFailed = true; self.updateStatus() }
            self.revealMedia(request: request)
        }
    }

    func stopVideo(preserveFrame: Bool = false) {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        durationObservation = nil
        scrubbing = false
        seekPending = false
        seekSequence += 1
        progressSlider.isEnabled = false
        progressSlider.doubleValue = 0
        elapsedLabel.stringValue = "0:00"
        durationLabel.stringValue = "--:--"
        progressRow.isHidden = true
        panelHeight?.constant = 84
        videoStatusObservation = nil
        videoSizeObservation = nil
        videoDisplayObservation = nil
        videoNotifications.forEach { NotificationCenter.default.removeObserver($0) }
        videoNotifications.removeAll()
        if !preserveFrame {
            player.replaceCurrentItem(with: nil)
            videoView.isHidden = true
        }
        videoEnded = false
    }

    func showVideo(_ url: URL, request: Int) {
        if let prepared = mediaLoader.takePlayer(for: url) {
            player = prepared
            videoView.player = prepared
        } else {
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
        }
        guard let item = player.currentItem else { return }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.2, preferredTimescale: 600), queue: .main) { [weak self] _ in
            guard let self, self.generation == request else { return }
            self.updateVideoProgress()
        }
        durationObservation = item.observe(\.duration, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self, self.generation == request else { return }
                self.updateVideoProgress()
            }
        }
        videoDisplayObservation = videoView.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] view, _ in
            guard view.isReadyForDisplay else { return }
            DispatchQueue.main.async {
                self?.revealMedia(request: request)
            }
        }
        videoStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self, self.generation == request else { return }
                if item.status == .failed { self.videoFailed() }
                self.updateVideoProgress()
            }
        }
        videoSizeObservation = item.observe(\.presentationSize, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self, self.generation == request else { return }
                self.adjustWindowForImage()
            }
        }
        videoNotifications.append(NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            guard let self, self.generation == request else { return }
            self.videoEnded = true
            if self.playing, !self.scrubbing, !self.seekPending { self.advancePlayback() }
        })
        videoNotifications.append(NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            guard let self, self.generation == request else { return }
            self.videoFailed()
        })
    }

    func videoFailed() {
        guard !mediaFailed else { return }
        mediaFailed = true
        player.pause()
        updateStatus()
        if mediaLoading { revealMedia(request: generation) } else { scheduleTimer() }
    }

    func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "--:--" }
        let value = Int(seconds)
        return value >= 3600 ? String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
                            : String(format: "%d:%02d", value / 60, value % 60)
    }

    func updateVideoProgress() {
        guard currentIsVideo else { return }
        let duration = player.currentItem?.duration.seconds ?? .nan
        let valid = duration.isFinite && duration > 0
        progressSlider.isEnabled = valid && player.currentItem?.status == .readyToPlay && !mediaFailed && !mediaLoading
        durationLabel.stringValue = valid ? timeText(duration) : "--:--"
        guard !scrubbing, !seekPending else { return }
        progressSlider.maxValue = valid ? duration : 1
        let time = player.currentTime().seconds
        progressSlider.doubleValue = valid && time.isFinite ? min(duration, max(0, time)) : 0
        elapsedLabel.stringValue = timeText(time)
    }

    func beginScrubbing() {
        guard progressSlider.isEnabled else { return }
        scrubbing = true
        player.pause()
    }

    func endScrubbing() {
        guard scrubbing else { return }
        scrubbing = false
        seekVideo()
    }

    @objc func seekVideo() {
        guard currentIsVideo, progressSlider.isEnabled else { return }
        let target = progressSlider.doubleValue
        let request = generation
        seekSequence += 1
        let sequence = seekSequence
        seekPending = true
        videoEnded = false
        playbackEnded = false
        player.pause()
        elapsedLabel.stringValue = timeText(target)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            DispatchQueue.main.async {
                guard let self, self.generation == request, self.seekSequence == sequence else { return }
                self.seekPending = false
                guard !self.scrubbing else { return }
                self.updateVideoProgress()
                if finished, self.playing, !self.mediaLoading, !self.mediaFailed { self.player.play() }
            }
        }
    }

    @objc func showSettings() {
        if settingsPopover.isShown {
            settingsPopover.performClose(nil)
        } else {
            let anchor = welcomeView.isHidden ? settingsButton : welcomeView.settingsButton
            settingsPopover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: welcomeView.isHidden ? .maxY : .minY)
        }
    }

    func restoreSettings() {
        // Preserve preferences when upgrading from the app's original bundle ID.
        if preferences === UserDefaults.standard,
           !preferences.bool(forKey: "legacySettingsMigrated") {
            let legacy = preferences.persistentDomain(forName: "local.ricardo.yinglan") ?? [:]
            for key in ["imageDisplayDuration", "resizeWindowToMedia"] where preferences.object(forKey: key) == nil {
                if let value = legacy[key] { preferences.set(value, forKey: key) }
            }
            preferences.set(true, forKey: "legacySettingsMigrated")
        }
        applyAppearance()
        loopSwitch.state = loopEnabled ? .on : .off
        let seconds = preferences.double(forKey: "imageDisplayDuration")
        interval.selectItem(at: imageDurations.firstIndex(of: seconds) ?? 2)
        resizeMode.selectItem(at: preferences.bool(forKey: "resizeWindowToMedia") ? 1 : 0)
    }

    @objc func resizeModeChanged() {
        preferences.set(resizeMode.indexOfSelectedItem == 1, forKey: "resizeWindowToMedia")
        adjustWindowForImage()
    }

    func adjustWindowForImage() {
        guard resizeMode.indexOfSelectedItem == 1, !window.styleMask.contains(.fullScreen),
              let mediaSize = currentIsVideo ? player.currentItem?.presentationSize : imageView.image?.size,
              mediaSize.width > 0, mediaSize.height > 0,
              let screen = window.screen ?? NSScreen.main else { return }
        let available = screen.visibleFrame.insetBy(dx: 16, dy: 16)
        let maxWidth = min(1000, available.width)
        let maxHeight = min(800, available.height)
        let scale = min(maxWidth / mediaSize.width, maxHeight / mediaSize.height)
        let size = NSSize(width: min(available.width, max(window.minSize.width, mediaSize.width * scale)),
                          height: min(available.height, max(window.minSize.height, mediaSize.height * scale)))
        var frame = NSRect(x: window.frame.midX - size.width / 2,
                           y: window.frame.midY - size.height / 2, width: size.width, height: size.height)
        frame.origin.x = max(available.minX, min(frame.minX, available.maxX - size.width))
        frame.origin.y = max(available.minY, min(frame.minY, available.maxY - size.height))
        window.setFrame(frame, display: true)
    }

    func scheduleTimer() {
        timer?.invalidate()
        guard playing, !mediaLoading, !files.isEmpty, (files.count > 1 || !loopEnabled), !currentIsVideo || mediaFailed else { return }
        let seconds = imageDurations[interval.indexOfSelectedItem]
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.advancePlayback()
        }
    }

    @objc func loopChanged() {
        preferences.set(loopSwitch.state == .on, forKey: "loopPlayback")
        scheduleTimer()
    }

    func advancePlayback() {
        guard !files.isEmpty else { return }
        if index == files.count - 1, !loopEnabled {
            playing = false
            playbackEnded = true
            player.pause()
            timer?.invalidate()
            timer = nil
            updatePlayIcon()
        } else {
            nextImage()
        }
    }

    @objc func togglePlay() {
        guard !files.isEmpty else { return }
        if playbackEnded {
            index = 0
            playing = true
            showImage()
            updatePlayIcon()
            return
        }
        playing.toggle()
        if currentIsVideo, !mediaFailed, !mediaLoading, !scrubbing, !seekPending {
            if playing {
                if videoEnded { nextImage() } else { player.play() }
            } else { player.pause() }
        }
        updatePlayIcon()
        scheduleTimer()
    }
    func updatePlayIcon() {
        playButton.title = ""
        playButton.alternateTitle = ""
        playButton.image = NSImage(systemSymbolName: playing ? "pause.fill" : "play.fill",
                                   accessibilityDescription: tr(playing ? "pause" : "play"))
        playButton.imagePosition = .imageOnly
        playButton.toolTip = tr(playing ? "pause_shortcut" : "play_shortcut")
        playButton.setAccessibilityLabel(tr(playing ? "pause" : "play"))
    }
    func setMediaFolders(_ groups: [MediaFolder]) {
        files = []
        folderStarts = []
        for group in groups where !group.files.isEmpty {
            folderStarts.append((group.url, files.count))
            files.append(contentsOf: group.files)
        }
        nextFolderButton.isEnabled = folderStarts.count > 1
    }

    @objc func nextFolder() {
        guard folderStarts.count > 1, !files.isEmpty else { return }
        index = folderStarts.first(where: { $0.index > index })?.index ?? 0
        showImage()
    }

    @objc func nextImage() {
        guard !files.isEmpty else { return }
        index = (index + 1) % files.count
        showImage()
    }
    @objc func previousImage() {
        guard !files.isEmpty else { return }
        index = (index + files.count - 1) % files.count
        showImage()
    }
    @objc func intervalChanged() {
        preferences.set(imageDurations[interval.indexOfSelectedItem], forKey: "imageDisplayDuration")
        scheduleTimer()
    }
    @objc func toggleFullScreen() { window.toggleFullScreen(nil) }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === window, !files.isEmpty || scanningFolderCount != nil else { return true }
        returnToWelcome()
        return false
    }

    func returnToWelcome() {
        // Invalidate pending scans, decodes, and transitions before clearing playback.
        generation += 1
        playing = false
        timer?.invalidate()
        timer = nil
        mediaLoader.cancelAll()
        stopVideo()
        settingsPopover.performClose(nil)
        outgoingMediaView?.removeFromSuperview()
        outgoingMediaView = nil
        activeMediaView.removeFromSuperview()
        createMediaView()
        mediaLoading = false
        transitionStarted = false
        currentIsVideo = false
        playbackEnded = false
        mediaFailed = false
        files = []
        folderStarts = []
        index = 0
        scanningFolderCount = nil
        emptyStatusKey = "welcome"
        playButton.isEnabled = false
        nextFolderButton.isEnabled = false
        updatePlayIcon()
        updateStatus()
        if window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegate = AppDelegate()
#if WELCOME_PREVIEW || LOCALIZATION_TEST || LAYOUT_TEST || MEDIA_TEST || DEMO_EXPORT
// Standalone regression tools read the same resources as the built app.
if let resources = Bundle(path: "build/Reelflow.app") { delegate.localizer = Localizer(bundle: resources) }
#endif
app.setActivationPolicy(.regular)
#if WELCOME_PREVIEW
exportWelcome(delegate)
#elseif LOCALIZATION_TEST
runLocalizationRegression(delegate)
#elseif UPDATE_TEST
runUpdateRegression()
#elseif DEMO_EXPORT
exportDemo(delegate)
#elseif LAYOUT_TEST
runLayoutRegression(delegate)
#elseif LOADER_TEST
do { try runLoaderRegression() }
catch { fputs("FAIL: \(error)\n", stderr); exit(1) }
#elseif MEDIA_TEST
do { try runMediaRegression(delegate) }
catch { fputs("FAIL: \(error)\n", stderr); exit(1) }
#else
app.delegate = delegate
app.run()
#endif
