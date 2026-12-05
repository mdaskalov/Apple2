import Foundation
import Network

/// The *Images* screen's listener: while started, advertises
/// `TVTransfer`'s Bonjour service under the Apple TV's name, reads each file
/// sent and hands it to `store` (on the listener's queue), which keeps it or
/// throws to refuse it.
nonisolated final class ImageReceiver: @unchecked Sendable {
    enum State: Equatable {
        case starting
        /// Advertised, as the name (the Apple TV's).
        case ready(String?)
        case failed(String)
    }

    private let queue = DispatchQueue(label: "ImageReceiver")
    private var listener: NWListener?
    /// The name the service was registered under (on `queue`).
    private var name: String?
    private let store: @Sendable (String, Data) throws -> Void
    private let stateChanged: @Sendable (State) -> Void

    init(store: @escaping @Sendable (String, Data) throws -> Void,
         stateChanged: @escaping @Sendable (State) -> Void) {
        self.store = store
        self.stateChanged = stateChanged
    }

    func start() {
        stateChanged(.starting)
        do {
            let listener = try NWListener(using: .tcp)
            listener.service = NWListener.Service(type: TVTransfer.serviceType)
            // ready when the listener is, with the name once the service is
            // registered under it (that may come later, or not at all)
            listener.stateUpdateHandler = { [weak self, stateChanged] state in
                switch state {
                case .ready: stateChanged(.ready(self?.name))
                case let .failed(error), let .waiting(error): stateChanged(.failed(error.localizedDescription))
                default: break
                }
            }
            listener.serviceRegistrationUpdateHandler = { [weak self, stateChanged] change in
                guard case let .add(endpoint) = change else { return }
                if case let .service(name, _, _, _) = endpoint { self?.name = name }
                stateChanged(.ready(self?.name))
            }
            listener.newConnectionHandler = { [weak self] connection in self?.receive(on: connection) }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            stateChanged(.failed(error.localizedDescription))
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func receive(on connection: NWConnection) {
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 60) { connection.cancel() } // a sender that stalls
        read(connection, 6) { [self] header in
            guard header.prefix(4).elementsEqual(TVTransfer.magic) else { return answer(connection, ok: false) }
            let nameLength = Int(header[4]) << 8 | Int(header[5])
            read(connection, nameLength + 4) { [self] rest in
                let name = String(decoding: rest.prefix(nameLength), as: UTF8.self)
                let size = rest.suffix(4).reduce(0) { $0 << 8 | Int($1) }
                guard size > 0, size <= TVTransfer.maxSize else { return answer(connection, ok: false) }
                read(connection, size) { [self] data in
                    do {
                        try store(name, Data(data))
                        answer(connection, ok: true)
                    } catch {
                        answer(connection, ok: false)
                    }
                }
            }
        }
    }

    /// Exactly `count` bytes, else the connection is dropped.
    private func read(_ connection: NWConnection, _ count: Int, _ done: @escaping ([UInt8]) -> Void) {
        connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
            guard error == nil, let data, data.count == count else { return connection.cancel() }
            done([UInt8](data))
        }
    }

    private func answer(_ connection: NWConnection, ok: Bool) {
        connection.send(content: Data([ok ? 0 : 1]), completion: .contentProcessed { _ in connection.cancel() })
    }
}
