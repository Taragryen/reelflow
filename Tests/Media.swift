import AppKit
import AVFoundation

enum MediaTestError: Error { case failed(String) }

func runMediaRegression(_ delegate: AppDelegate) throws {
    func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else { throw MediaTestError.failed(message) }
        print("PASS: \(message)")
    }
    func wait(_ seconds: Double, until condition: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: seconds)
        while !condition(), Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        return condition()
    }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let videoURL = folder.appendingPathComponent("02-video.mp4")
    let writer = try AVAssetWriter(outputURL: videoURL, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 180
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
        kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 180
    ])
    writer.add(input)
    try check(writer.startWriting(), "start synthetic video writer")
    writer.startSession(atSourceTime: .zero)
    for frame in 0..<20 {
        guard wait(5, until: { input.isReadyForMoreMediaData }) else { throw MediaTestError.failed("writer stalled") }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        let pixels = buffer!
        CVPixelBufferLockBaseAddress(pixels, [])
        memset(CVPixelBufferGetBaseAddress(pixels), 128, CVPixelBufferGetDataSize(pixels))
        CVPixelBufferUnlockBaseAddress(pixels, [])
        guard adaptor.append(pixels, withPresentationTime: CMTime(value: Int64(frame), timescale: 10)) else {
            throw MediaTestError.failed("frame write failed")
        }
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(seconds: 2, preferredTimescale: 10))
    writer.finishWriting {}
    try check(wait(10, until: { writer.status != .writing }) && writer.status == .completed, "generate real H.264 video")
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 80, pixelsHigh: 60,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                 isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let imageURL = folder.appendingPathComponent("01-image.png")
    try image.representation(using: .png, properties: [:])!.write(to: imageURL)
    let invalidURL = folder.appendingPathComponent("03-broken.mp4")
    try Data("invalid movie".utf8).write(to: invalidURL)
    try Data("ignored".utf8).write(to: folder.appendingPathComponent("notes.txt"))
    try check(collectMedia([folder, folder]) == [imageURL, videoURL, invalidURL], "mixed scan sorted, deduplicated, excludes text")

    let suite = "reelflow.media-test." + UUID().uuidString
    delegate.preferences = UserDefaults(suiteName: suite)!
    defer { delegate.preferences.removePersistentDomain(forName: suite) }
    delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    try check(delegate.loopEnabled && delegate.loopButton.state == .on, "loop defaults to enabled")
    delegate.files = [imageURL, videoURL]
    delegate.index = 0
    delegate.playing = true
    delegate.interval.selectItem(at: 0)
    delegate.showImage()
    try check(wait(5, until: { delegate.imageView.image != nil }), "image loads")
    try check(delegate.welcomeView.isHidden && !delegate.playbackPanel.isHidden, "loaded media replaces welcome with playback controls")
    try check(wait(5, until: { delegate.currentIsVideo && delegate.player.currentItem?.status == .readyToPlay }), "image timer advances to playable video")
    try check(delegate.timer?.isValid != true, "image timer does not truncate video")
    try check(wait(5, until: { delegate.player.currentTime().seconds > 0.15 }), "video advances")
    delegate.togglePlay()
    let pausedTime = delegate.player.currentTime().seconds
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
    try check(delegate.player.rate == 0 && abs(delegate.player.currentTime().seconds - pausedTime) < 0.1, "pause freezes video")
    let playingItem = delegate.player.currentItem
    let request = delegate.generation
    for languageIndex in [1, 2, 0] {
        delegate.languagePicker.selectItem(at: languageIndex)
        delegate.languageChanged()
        try check(delegate.player.currentItem === playingItem && delegate.generation == request &&
                  delegate.player.rate == 0 && abs(delegate.player.currentTime().seconds - pausedTime) < 0.1,
                  "language switch preserves video position and paused state")
    }
    delegate.togglePlay()
    try check(wait(5, until: { delegate.index == 0 && !delegate.currentIsVideo }), "video end automatically advances to image")
    delegate.playing = false
    delegate.nextImage()
    try check(wait(5, until: { delegate.player.currentItem?.status == .readyToPlay }), "manual next loads video while paused")
    try check(delegate.player.rate == 0, "manual next preserves pause")
    delegate.previousImage()
    try check(delegate.player.currentItem == nil && delegate.videoView.isHidden, "leaving video removes item and stops playback")

    delegate.files = [videoURL]
    delegate.index = 0
    delegate.playing = true
    delegate.showImage()
    let firstItem = delegate.player.currentItem
    try check(wait(6, until: { delegate.player.currentItem !== firstItem }), "single video loops after completion")

    delegate.files = [invalidURL, imageURL]
    delegate.index = 0
    delegate.showImage()
    try check(wait(5, until: { delegate.mediaFailed }), "corrupt video reports failure")
    try check(wait(5, until: { delegate.index == 1 && delegate.imageView.image != nil }), "corrupt video skipped to image")
    delegate.playing = false
    delegate.timer?.invalidate()
    delegate.files = [imageURL, imageURL, videoURL, videoURL]
    delegate.index = 0
    delegate.showImage()
    try check(wait(5, until: { !delegate.mediaLoading }), "initial transition completes")
    for label in ["image to image", "image to video", "video to video", "video to image"] {
        let outgoing = delegate.activeMediaView
        let oldPlayer = delegate.player
        let preparedPlayer = delegate.mediaLoader.cachedPlayer
        delegate.nextImage()
        if let preparedPlayer {
            try check(delegate.player === preparedPlayer, "\(label) reuses preloaded video player")
        }
        try check(delegate.outgoingMediaView === outgoing && outgoing.superview != nil,
                  "\(label) retains outgoing view while loading")
        try check(oldPlayer.rate == 0, "\(label) pauses outgoing audio")
        try check(wait(5, until: { !delegate.mediaLoading }), "\(label) transition completes while paused")
        try check(delegate.mediaStage.subviews.count == 1 && delegate.outgoingMediaView == nil &&
                  delegate.activeMediaView.alphaValue == 1, "\(label) removes outgoing layer")
        if delegate.currentIsVideo {
            try check(delegate.videoView.isReadyForDisplay && delegate.player.rate == 0,
                      "\(label) reveals ready frame without resuming playback")
        }
    }
    for _ in 0..<12 { delegate.nextImage() }
    try check(delegate.mediaStage.subviews.count <= 2, "rapid navigation keeps at most two media views")
    try check(wait(5, until: { !delegate.mediaLoading }), "latest item completes after rapid navigation")
    try check(delegate.index == 0 && !delegate.currentIsVideo && delegate.mediaStage.subviews.count == 1,
              "stale callbacks cannot replace latest item")
    delegate.files = [videoURL, imageURL]
    delegate.index = 0
    delegate.playing = false
    delegate.showImage()
    try check(wait(5, until: { delegate.progressSlider.isEnabled }), "video progress becomes seekable after loading")
    try check(!delegate.progressRow.isHidden && abs(delegate.progressSlider.maxValue - 2) < 0.1,
              "video shows duration and progress")
    delegate.window.setContentSize(NSSize(width: 720, height: 400))
    delegate.window.contentView!.layoutSubtreeIfNeeded()
    let content = delegate.window.contentView!
    try check(content.bounds.contains(delegate.progressRow.convert(delegate.progressRow.bounds, to: content)),
              "video progress fits minimum window")
    delegate.beginScrubbing()
    delegate.progressSlider.doubleValue = 1.2
    delegate.seekVideo()
    delegate.endScrubbing()
    try check(wait(5, until: { !delegate.seekPending && abs(delegate.player.currentTime().seconds - 1.2) < 0.1 }),
              "drag seeks to requested position")
    try check(delegate.player.rate == 0 && !delegate.playing, "seeking preserves paused state")
    delegate.togglePlay()
    delegate.beginScrubbing()
    try check(delegate.player.rate == 0, "drag temporarily pauses playing video")
    delegate.progressSlider.doubleValue = 0.3
    delegate.endScrubbing()
    try check(wait(5, until: { !delegate.seekPending && delegate.player.rate > 0 }), "drag resumes previously playing video")
    delegate.beginScrubbing()
    delegate.progressSlider.doubleValue = 1.8
    delegate.seekVideo()
    delegate.nextImage()
    try check(wait(5, until: { !delegate.mediaLoading }), "switching during seek completes")
    try check(delegate.progressRow.isHidden && delegate.timeObserver == nil && delegate.player.currentItem == nil,
              "image hides progress and removes old video observer")
    delegate.timer?.invalidate()
    let groupA = folder.appendingPathComponent("A")
    let groupB = folder.appendingPathComponent("B")
    let empty = folder.appendingPathComponent("Empty")
    for root in [groupA, groupB, empty] {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    let nested = groupA.appendingPathComponent("nested")
    try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
    let groupedImage = nested.appendingPathComponent("image.png")
    let groupedVideo = groupB.appendingPathComponent("video.mp4")
    try FileManager.default.copyItem(at: imageURL, to: groupedImage)
    try FileManager.default.copyItem(at: videoURL, to: groupedVideo)
    let groups = collectMediaFolders([groupB, empty, groupA, groupA, nested])
    try check(groups.map { $0.url } == [groupA, groupB].map { $0.resolvingSymlinksInPath() } && groups.flatMap { $0.files } == [groupedImage, groupedVideo].map { $0.resolvingSymlinksInPath() },
              "folder groups sort, include subfolders, skip empty and deduplicate overlap")
    delegate.setMediaFolders(groups)
    delegate.index = 0
    delegate.playing = false
    delegate.showImage()
    delegate.nextFolder()
    try check(delegate.index == 1 && delegate.currentIsVideo && delegate.nextFolderButton.isEnabled,
              "next folder jumps to its first media")
    try check(wait(5, until: { !delegate.mediaLoading }) && delegate.player.rate == 0 && !delegate.playing,
              "folder jump preserves paused state")
    delegate.playing = true
    delegate.nextFolder()
    try check(delegate.index == 0 && !delegate.currentIsVideo && delegate.playing,
              "last folder wraps to first and preserves playing state")
    delegate.playing = false
    delegate.nextFolder()
    delegate.nextFolder()
    try check(wait(5, until: { !delegate.mediaLoading }) && delegate.index == 0 && delegate.player.currentItem == nil,
              "rapid folder skips discard stale video callbacks")
    delegate.setMediaFolders([groups[0]])
    delegate.nextFolder()
    try check(!delegate.nextFolderButton.isEnabled && delegate.index == 0,
              "single folder disables folder skip")
    delegate.loopButton.state = .off
    delegate.loopChanged()
    delegate.restoreSettings()
    try check(!delegate.loopEnabled && delegate.loopButton.state == .off &&
              delegate.preferences.object(forKey: "loopPlayback") as? Bool == false,
              "loop setting persists and restores")
    delegate.files = [imageURL, videoURL]
    delegate.index = 0
    delegate.playing = true
    delegate.showImage()
    try check(wait(8, until: { delegate.playbackEnded }), "non-looping mixed playlist finishes")
    try check(delegate.index == 1 && !delegate.playing && delegate.player.rate == 0,
              "non-looping video stops on last item")
    delegate.togglePlay()
    try check(delegate.index == 0 && delegate.playing && !delegate.playbackEnded,
              "play after completion restarts playlist")
    delegate.files = [imageURL]
    delegate.showImage()
    try check(wait(5, until: { delegate.playbackEnded }) && !delegate.playing && delegate.timer == nil,
              "single photo completes with loop disabled")
    delegate.loopButton.state = .on
    delegate.loopChanged()
    delegate.playing = true
    delegate.showImage()
    delegate.window.performClose(nil)
    try check(delegate.window.isVisible && !delegate.welcomeView.isHidden && delegate.playbackPanel.isHidden,
              "close during loading keeps window open and returns home")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
    try check(delegate.files.isEmpty && !delegate.playing && !delegate.mediaLoading &&
              delegate.timer == nil && delegate.player.currentItem == nil && delegate.outgoingMediaView == nil,
              "return home stops playback and ignores pending media callbacks")
    delegate.files = [videoURL]
    delegate.playing = true
    delegate.showImage()
    try check(wait(5, until: { !delegate.mediaLoading }), "playback can restart after returning home")
    let previousPlayer = delegate.player
    delegate.window.performClose(nil)
    try check(previousPlayer.rate == 0 && previousPlayer.currentItem == nil && !delegate.welcomeView.isHidden,
              "close during video playback stops video and returns home")
    delegate.scanningFolderCount = 2
    delegate.updateStatus()
    let scanGeneration = delegate.generation
    delegate.window.performClose(nil)
    try check(delegate.scanningFolderCount == nil && delegate.generation > scanGeneration &&
              delegate.welcomeView.chooseButton.isEnabled, "close during scan cancels request and restores home")
    try check(delegate.windowShouldClose(delegate.window), "close on home retains normal window close behavior")
    delegate.window.orderOut(nil)
}
