import AppKit

enum LoaderTestError: Error { case failed(String) }

func runLoaderRegression() throws {
    func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else { throw LoaderTestError.failed(message) }
        print("PASS: \(message)")
    }
    func wait(_ condition: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: 5)
        while !condition(), Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        return condition()
    }
    let lock = NSLock()
    var decoded: [URL] = []
    func record(_ url: URL) { lock.lock(); decoded.append(url); lock.unlock() }
    func calls() -> [URL] { lock.lock(); defer { lock.unlock() }; return decoded }
    let first = URL(fileURLWithPath: "/test/first.png")
    let last = URL(fileURLWithPath: "/test/last.png")
    let started = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    let loader = MediaLoader { url in
        record(url)
        if url == first { started.signal(); _ = release.wait(timeout: .now() + 5) }
        return NSImage(size: NSSize(width: 64, height: 64))
    }
    var staleDeliveries = 0
    var latestDelivered = false
    loader.load(first) { _ in staleDeliveries += 1 }
    try check(started.wait(timeout: .now() + 5) == .success, "first decode in flight")
    for number in 0..<100 {
        loader.load(URL(fileURLWithPath: "/test/\(number).png")) { _ in staleDeliveries += 1 }
    }
    loader.load(last) { _ in latestDelivered = true }
    release.signal()
    try check(wait { latestDelivered }, "latest request finishes after rapid navigation")
    try check(calls() == [first, last], "100 obsolete queued requests skip decoding")
    try check(staleDeliveries == 0, "in-flight canceled result is not delivered")
    loader.cancelAll()

    let prefetchStarted = DispatchSemaphore(value: 0)
    let finishPrefetch = DispatchSemaphore(value: 0)
    let promoted = MediaLoader { url in
        record(url)
        prefetchStarted.signal()
        _ = finishPrefetch.wait(timeout: .now() + 5)
        return NSImage(size: NSSize(width: 64, height: 64))
    }
    let pending = URL(fileURLWithPath: "/test/pending.png")
    promoted.preload(pending)
    try check(prefetchStarted.wait(timeout: .now() + 5) == .success, "prefetch starts in background")
    var promotedDelivered = false
    promoted.load(pending) { _ in promotedDelivered = true }
    finishPrefetch.signal()
    try check(wait { promotedDelivered }, "in-flight prefetch promoted to current image")
    try check(calls().filter { $0 == pending }.count == 1, "promotion avoids duplicate decode")
    promoted.cancelAll()

    let cachedURL = URL(fileURLWithPath: "/test/cached.png")
    let cached = MediaLoader { url in record(url); return NSImage(size: NSSize(width: 64, height: 64)) }
    cached.preload(cachedURL)
    try check(wait { calls().contains(cachedURL) }, "next image decoded ahead of navigation")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
    var cacheDelivered = false
    cached.load(cachedURL) { _ in cacheDelivered = true }
    try check(cacheDelivered, "completed prefetch delivered synchronously")
    try check(calls().filter { $0 == cachedURL }.count == 1, "cached image does not decode again")
    try check(cached.prefetchedURL == nil, "consumed cache is cleared")

    let speculativeStarted = DispatchSemaphore(value: 0)
    let speculativeRelease = DispatchSemaphore(value: 0)
    let independent = MediaLoader { url in
        if url == first { speculativeStarted.signal(); _ = speculativeRelease.wait(timeout: .now() + 5) }
        return NSImage(size: NSSize(width: 64, height: 64))
    }
    independent.preload(first)
    try check(speculativeStarted.wait(timeout: .now() + 5) == .success, "slow prefetch running")
    var foregroundFinished = false
    independent.load(last) { _ in foregroundFinished = true }
    let foregroundDidFinish = wait { foregroundFinished }
    speculativeRelease.signal()
    try check(foregroundDidFinish, "foreground does not wait for canceled speculative decode")
    independent.cancelAll()
    cached.cancelAll()
}
