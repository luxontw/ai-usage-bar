// Blocking HTTP GET, for background queues.

import Foundation

final class HTTPResultBox {
    var status = 0
    var data: Data?
    var error: String?
}

enum HTTP {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    /// Blocking GET. Call it from a background queue only.
    static func get(_ url: URL, headers: [String: String] = [:], timeout: TimeInterval = 20) -> (status: Int, data: Data?, error: String?) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = timeout
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }

        let box = HTTPResultBox()
        let done = DispatchSemaphore(value: 0)
        let task = session.dataTask(with: request) { data, response, error in
            box.status = (response as? HTTPURLResponse)?.statusCode ?? 0
            box.data = data
            box.error = error?.localizedDescription
            done.signal()
        }
        task.resume()
        if done.wait(timeout: .now() + timeout + 5) == .timedOut {
            task.cancel()
            return (0, nil, localized("error.timeout"))
        }
        return (box.status, box.data, box.error)
    }
}
