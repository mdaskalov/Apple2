import Foundation
import Network

/// Disk images (and binaries) sent straight to the Apple TV over the local
/// network.  While its *Images* screen is open, the Apple TV
/// advertises a Bonjour service (`serviceType`); the Mac, iPhone or iPad
/// finds it, connects and sends one file:
///
///     "A2E1"  name's length (UInt16, big endian)  name (UTF-8)
///             data's length (UInt32, big endian)  data
///
/// The Apple TV answers one byte, 0: kept, else refused, and closes.
nonisolated enum TVTransfer {
    static let serviceType = "_apple2._tcp"
    static let magic = Data("A2E1".utf8)
    /// The most the Apple TV takes: a 32M hard disk (65535 blocks), with a
    /// .2mg's header.
    static let maxSize = 33 << 20
    static let maxNameLength = 255

    enum Failure: LocalizedError {
        case noReceiver
        case localNetworkDenied
        case refused
        case closed
        case timedOut

        var errorDescription: String? {
            switch self {
            case .noReceiver:
                "No Apple TV is receiving images. On the Apple TV, choose Images… in Apple2's menu; both devices must be on the same network."
            case .localNetworkDenied:
                "Apple2 may not use the local network. Allow it in Settings (Privacy & Security ▸ Local Network)."
            case .refused: "The Apple TV refused it: not an image it can read."
            case .closed: "The Apple TV closed the connection."
            case .timedOut: "The Apple TV didn't answer."
            }
        }
    }

    // MARK: sending

    /// Sends `data` as `name` to the first Apple TV found receiving; its name.
    static func send(name: String, data: Data) async throws -> String {
        let endpoint = try await findReceiver(timeout: 5)
        try await deliver(message(name: name, data: data), to: endpoint)
        if case let .service(name, _, _, _) = endpoint { return name }
        return "the Apple TV"
    }

    /// The bytes sent for a file.
    static func message(name: String, data: Data) -> Data {
        var name = name
        while name.utf8.count > maxNameLength { name.removeFirst() } // keeps the extension
        var message = magic
        message.append(contentsOf: bigEndian(UInt16(name.utf8.count)))
        message.append(contentsOf: Data(name.utf8))
        message.append(contentsOf: bigEndian(UInt32(data.count)))
        message.append(data)
        return message
    }

    private static func bigEndian<T: FixedWidthInteger>(_ value: T) -> [UInt8] {
        withUnsafeBytes(of: value.bigEndian, Array.init)
    }

    /// Browses for `timeout` seconds at most.  The local network permission
    /// prompt shows as `.waiting` until answered, so that only counts at the end.
    private static func findReceiver(timeout: TimeInterval) async throws -> NWEndpoint {
        let browser = NWBrowser(for: .bonjour(type: serviceType, domain: nil), using: .tcp)
        let queue = DispatchQueue(label: "TVTransfer.browse")
        return try await withCheckedThrowingContinuation { continuation in
            let once = Once(continuation) { browser.cancel() }
            let denied = Flag()
            browser.browseResultsChangedHandler = { results, _ in
                if let first = results.first { once.resume(.success(first.endpoint)) }
            }
            browser.stateUpdateHandler = { state in
                switch state {
                case let .failed(error): once.resume(.failure(error))
                case .waiting: denied.value = true
                default: break
                }
            }
            queue.asyncAfter(deadline: .now() + timeout) {
                once.resume(.failure(denied.value ? Failure.localNetworkDenied : Failure.noReceiver))
            }
            browser.start(queue: queue)
        }
    }

    private static func deliver(_ message: Data, to endpoint: NWEndpoint) async throws {
        let connection = NWConnection(to: endpoint, using: .tcp)
        let queue = DispatchQueue(label: "TVTransfer.send")
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let once = Once(continuation) { connection.cancel() }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connection.send(content: message, completion: .contentProcessed { error in
                        if let error { once.resume(.failure(error)) }
                    })
                    connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { data, _, _, error in
                        if let error { return once.resume(.failure(error)) }
                        guard let answer = data?.first else { return once.resume(.failure(Failure.closed)) }
                        once.resume(answer == 0 ? .success(()) : .failure(Failure.refused))
                    }
                case let .failed(error), let .waiting(error):
                    once.resume(.failure(error))
                default:
                    break
                }
            }
            queue.asyncAfter(deadline: .now() + 30) { once.resume(.failure(Failure.timedOut)) }
            connection.start(queue: queue)
        }
    }
}

/// A continuation resumed once, by whichever callback comes first; then `finish`.
private nonisolated final class Once<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Error>?
    private let finish: () -> Void

    init(_ continuation: CheckedContinuation<T, Error>, finish: @escaping () -> Void) {
        self.continuation = continuation
        self.finish = finish
    }

    func resume(_ result: Result<T, Error>) {
        lock.lock()
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        guard let continuation else { return }
        finish()
        continuation.resume(with: result)
    }
}

private nonisolated final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = false
    var value: Bool {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}
