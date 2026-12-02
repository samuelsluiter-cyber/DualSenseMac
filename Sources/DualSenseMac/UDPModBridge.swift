import Foundation
import Network
import DualSenseMacCore

/// Listens on localhost UDP (default port 6969) for DSX / DualSenseY compatible JSON mod packets.
/// Because Wine/Whisky shares `127.0.0.1` with macOS, Windows NexusMods DualSense plugins work out of the box!
public final class UDPModBridge: @unchecked Sendable {

    public struct LogEntry: Identifiable, Equatable, Sendable {
        public let id = UUID()
        public let timestamp: Date
        public let summary: String
    }

    public struct Status: Equatable, Sendable {
        public var isListening: Bool = false
        public var port: UInt16 = 6969
        public var packetCount: UInt64 = 0
        public var lastPacketTime: Date? = nil
        public var recentLogs: [LogEntry] = []
        public var lastError: String? = nil
    }

    private let queue = DispatchQueue(label: "de.dualsensemac.udp", qos: .userInteractive)
    private var listener: NWListener?
    private var currentPort: UInt16 = 6969
    private var packetCount: UInt64 = 0
    private var lastPacketTime: Date?
    private var logs: [LogEntry] = []
    private var lastError: String?
    private var isListening = false

    public var onActionsReceived: (@Sendable ([DSXUDPAction]) -> Void)?
    public var onStatusChange: (@Sendable (Status) -> Void)?

    public init() {}

    deinit {
        stop()
    }

    public func start(port: UInt16) {
        queue.async { [weak self] in
            guard let self else { return }
            self.stopLocked()
            self.currentPort = port

            guard let nwPort = NWEndpoint.Port(rawValue: port) else {
                self.lastError = "Ungültiger Port: \(port)"
                self.emitStatusLocked()
                return
            }

            let params = NWParameters.udp
            params.allowLocalEndpointReuse = true

            do {
                let listener = try NWListener(using: params, on: nwPort)
                listener.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isListening = true
                        self.lastError = nil
                        self.appendLogLocked("UDP-Server aktiv auf 127.0.0.1:\(port)")
                        self.emitStatusLocked()
                    case .failed(let error):
                        self.isListening = false
                        self.lastError = "UDP-Fehler: \(error.localizedDescription)"
                        self.emitStatusLocked()
                    case .cancelled:
                        self.isListening = false
                        self.emitStatusLocked()
                    default:
                        break
                    }
                }

                listener.newConnectionHandler = { [weak self] connection in
                    self?.handleConnection(connection)
                }

                listener.start(queue: self.queue)
                self.listener = listener
            } catch {
                self.isListening = false
                self.lastError = "UDP-Start fehlgeschlagen: \(error.localizedDescription)"
                self.emitStatusLocked()
            }
        }
    }

    public func stop() {
        queue.sync {
            stopLocked()
            emitStatusLocked()
        }
    }

    /// Sends a local test DSX UDP packet to verify the Wine/Mod bridge end-to-end.
    public func sendSelfTestPacket() {
        let port = currentPort
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }
        let conn = NWConnection(host: "127.0.0.1", port: nwPort, using: .udp)
        conn.start(queue: queue)
        let payload = """
        {"instructions":[{"type":1,"parameters":[0,2,16,2,6,7]},{"type":2,"parameters":[0,0,220,255]}]}
        """
        conn.send(content: Data(payload.utf8), completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    private func stopLocked() {
        listener?.cancel()
        listener = nil
        isListening = false
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveNext(on: connection)
    }

    private func receiveNext(on connection: NWConnection) {
        connection.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                let actions = DSXUDPParser.parse(data: data)
                if !actions.isEmpty {
                    self.packetCount &+= 1
                    self.lastPacketTime = Date()
                    self.appendLogLocked("Mod-Paket #\(self.packetCount): \(actions.count) Befehl(e)")
                    self.emitStatusLocked()
                    self.onActionsReceived?(actions)
                } else {
                    self.appendLogLocked("Unbekanntes UDP-Paket (\(data.count) Bytes)")
                    self.emitStatusLocked()
                }
            }
            if error == nil && self.isListening {
                self.receiveNext(on: connection)
            } else {
                connection.cancel()
            }
        }
    }

    private func appendLogLocked(_ text: String) {
        logs.insert(LogEntry(timestamp: Date(), summary: text), at: 0)
        if logs.count > 25 {
            logs.removeLast(logs.count - 25)
        }
    }

    private func emitStatusLocked() {
        let status = Status(
            isListening: isListening,
            port: currentPort,
            packetCount: packetCount,
            lastPacketTime: lastPacketTime,
            recentLogs: logs,
            lastError: lastError
        )
        onStatusChange?(status)
    }
}
