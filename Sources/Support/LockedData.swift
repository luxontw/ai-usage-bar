// Thread-safe byte buffer.

import Foundation

final class LockedData {
    private let lock = NSLock()
    private var data = Data()
    private let limit: Int

    init(limit: Int = 4_000_000) { self.limit = limit }

    func append(_ chunk: Data) {
        lock.lock()
        data.append(chunk)
        if data.count > limit { data = Data(data.suffix(limit / 2)) }
        lock.unlock()
    }

    var value: Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }

    func tail(_ count: Int) -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data.count > count ? Data(data.suffix(count)) : data
    }
}
