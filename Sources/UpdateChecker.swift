import Foundation

enum UpdateChecker {
    enum Result: Equatable {
        case available(String)
        case upToDate
        case failed
    }

    private static let releases = "https://github.com/Taragryen/reelflow/releases"
    static let latestURL = URL(string: releases + "/latest")!

    static func check(current: String) async -> Result {
        // GitHub redirects /latest to /tag/vX.Y.Z. HEAD avoids downloading the release page.
        var request = URLRequest(url: latestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "HEAD"
        request.httpShouldHandleCookies = false
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return .failed }
        return result(current: current, response: http)
    }

    static func result(current: String, response: HTTPURLResponse) -> Result {
        let prefix = releases + "/tag/"
        guard response.statusCode == 200, let url = response.url?.absoluteString,
              url.hasPrefix(prefix) else { return .failed }
        let tag = url.dropFirst(prefix.count)
        let latest = String(tag.first == "v" ? tag.dropFirst() : tag)
        guard let installed = components(current), let published = components(latest) else { return .failed }
        return installed.lexicographicallyPrecedes(published) ? .available(latest) : .upToDate
    }

    private static func components(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var numbers = [0, 0, 0]
        for (index, part) in parts.enumerated() {
            guard part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part) else { return nil }
            numbers[index] = number
        }
        return numbers
    }
}
