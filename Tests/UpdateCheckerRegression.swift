import Foundation

func runUpdateRegression() {
    let prefix = "https://github.com/Taragryen/reelflow/releases/tag/"
    func check(_ current: String, _ url: String, _ expected: UpdateChecker.Result, status: Int = 200) {
        let response = HTTPURLResponse(url: URL(string: url)!, statusCode: status, httpVersion: nil, headerFields: nil)!
        let actual = UpdateChecker.result(current: current, response: response)
        guard actual == expected else {
            fputs("FAIL: \(current) vs \(url) (HTTP \(status)), got \(actual), expected \(expected)\n", stderr)
            exit(1)
        }
    }
    check("1.4.0", prefix + "v1.10.0", .available("1.10.0"))
    check("1.4.9", prefix + "1.4.10", .available("1.4.10"))
    check("1.4.0", prefix + "v1.4.0", .upToDate)
    check("1.4", prefix + "v1.4.0", .upToDate)
    check("2.0.0", prefix + "v1.9.9", .upToDate)
    check("", prefix + "v1.4.0", .failed)
    check("1.4.0", prefix + "v2.0.0", .failed, status: 403)
    check("1.4.0", UpdateChecker.latestURL.absoluteString, .failed)
    check("1.4.0", "https://example.org/releases/tag/v9.9.9", .failed)
    for tag in ["v", "v2..0", "v2.0.0-beta", "v2.0.0.1", "v2.-1.0", "v2.0.0/other"] {
        check("1.4.0", prefix + tag, .failed)
    }
    print("PASS: release redirects, version comparisons and invalid responses")
}
