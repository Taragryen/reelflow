import AppKit
import AVFoundation

// ImageIO cannot interrupt a decode already inside the system decoder. Check
// cancellation before and after it, so canceled queued work never decodes and
// an in-flight result cannot overwrite a newer request.
final class ImageLoadOperation: Operation, @unchecked Sendable {
    let url: URL
    let decode: (URL) -> NSImage?
    // Read and replaced only on the main thread, including promotion of prefetch.
    var deliver: (NSImage?) -> Void

    init(url: URL, decode: @escaping (URL) -> NSImage?, deliver: @escaping (NSImage?) -> Void) {
        self.url = url
        self.decode = decode
        self.deliver = deliver
    }

    override func main() {
        guard !isCancelled else { return }
        autoreleasepool {
            let image = decode(url)
            guard !isCancelled else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.isCancelled else { return }
                self.deliver(image)
            }
        }
    }
}

// Main-thread-owned, one-item look-ahead cache. Foreground and speculative
// decoding have separate serial queues so a prefetch cannot block a new request.
final class MediaLoader {
    private let foregroundQueue = OperationQueue()
    private let prefetchQueue = OperationQueue()
    private let decode: (URL) -> NSImage?
    private var foreground: ImageLoadOperation?
    private var prefetch: ImageLoadOperation?
    private(set) var prefetchedURL: URL?
    private var cachedImage: NSImage?
    private var imageFinished = false
    private(set) var cachedPlayer: AVPlayer?

    init(decode: @escaping (URL) -> NSImage? = loadImage) {
        self.decode = decode
        foregroundQueue.maxConcurrentOperationCount = 1
        foregroundQueue.qualityOfService = .userInitiated
        prefetchQueue.maxConcurrentOperationCount = 1
        prefetchQueue.qualityOfService = .utility
    }

    func cancelForeground() {
        foreground?.cancel()
        foreground = nil
        foregroundQueue.cancelAllOperations()
    }

    func clearPrefetch() {
        prefetch?.cancel()
        prefetch = nil
        prefetchQueue.cancelAllOperations()
        cachedPlayer?.pause()
        cachedPlayer?.replaceCurrentItem(with: nil)
        cachedPlayer = nil
        prefetchedURL = nil
        cachedImage = nil
        imageFinished = false
    }

    func cancelAll() {
        cancelForeground()
        clearPrefetch()
    }

    func load(_ url: URL, completion: @escaping (NSImage?) -> Void) {
        cancelForeground()
        if prefetchedURL == url, imageFinished {
            let image = cachedImage
            clearPrefetch()
            completion(image)
            return
        }
        if prefetchedURL == url, let pending = prefetch {
            // Reuse the in-flight decode rather than decoding the image twice.
            prefetch = nil
            prefetchedURL = nil
            pending.deliver = completion
            pending.queuePriority = .veryHigh
            foreground = pending
            return
        }
        clearPrefetch()
        let operation = ImageLoadOperation(url: url, decode: decode, deliver: completion)
        foreground = operation
        foregroundQueue.addOperation(operation)
    }

    func preload(_ url: URL) {
        guard prefetchedURL != url else { return }
        clearPrefetch()
        prefetchedURL = url
        if isVideo(url) {
            // A paused player prepares its item without playing audio. Transfer
            // this same player on navigation instead of attaching one item twice.
            cachedPlayer = AVPlayer(playerItem: AVPlayerItem(url: url))
            cachedPlayer?.pause()
        } else {
            let operation = ImageLoadOperation(url: url, decode: decode) { [weak self] image in
                guard let self, self.prefetchedURL == url else { return }
                self.cachedImage = image
                self.imageFinished = true
                self.prefetch = nil
            }
            prefetch = operation
            prefetchQueue.addOperation(operation)
        }
    }

    func takePlayer(for url: URL) -> AVPlayer? {
        cancelForeground()
        let result = prefetchedURL == url ? cachedPlayer : nil
        if result != nil { cachedPlayer = nil }
        clearPrefetch()
        return result
    }

    deinit {
        foregroundQueue.cancelAllOperations()
        prefetchQueue.cancelAllOperations()
        cachedPlayer?.pause()
    }
}
