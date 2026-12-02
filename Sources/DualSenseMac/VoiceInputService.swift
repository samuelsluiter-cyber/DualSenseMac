import Foundation
import AVFoundation

/// Push-to-talk speech input that runs fully on-device with whisper.cpp (no Apple dictation, no cloud).
/// Records the microphone as 16 kHz mono WAV, transcribes with `whisper-cli`, returns plain text.
@MainActor
final class VoiceInputService {
    enum State: Equatable {
        case idle
        case recording
        case transcribing
    }

    private(set) var state: State = .idle
    /// Smoothed input level 0...1 while recording (for the HUD).
    private(set) var level: Float = 0

    private var engine: AVAudioEngine?
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private var recordingURL: URL?
    private var startedAt: TimeInterval = 0
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!

    // MARK: Discovery

    static let cliCandidates = ["/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli", "/opt/homebrew/bin/whisper-cpp"]

    static var cliPath: String? {
        cliCandidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Folders searched for ggml Whisper models (best model wins).
    static var modelSearchDirs: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            ProfilePersistenceDir.url.appendingPathComponent("models"),
            home.appendingPathComponent(".cache/whisper"),
            home.appendingPathComponent("lern-toolkit/models"),
            home.appendingPathComponent("models"),
            URL(fileURLWithPath: "/opt/homebrew/share/whisper-cpp"),
            URL(fileURLWithPath: "/opt/homebrew/share/whisper.cpp/models")
        ]
    }

    /// Picks the best available model: large-v3-turbo > large > medium > small > base.
    static func findModel() -> String? {
        let fm = FileManager.default
        var found: [String] = []
        for dir in modelSearchDirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir.path) else { continue }
            for item in items where item.hasPrefix("ggml-") && item.hasSuffix(".bin") && !item.contains("silero") {
                found.append(dir.appendingPathComponent(item).path)
            }
        }
        let ranking = ["large-v3-turbo", "large-v3", "large", "medium", "small", "base", "tiny"]
        return found.min { a, b in
            let ra = ranking.firstIndex { a.contains($0) } ?? 99
            let rb = ranking.firstIndex { b.contains($0) } ?? 99
            return ra < rb
        }
    }

    static var defaultModelDownloadURL: URL {
        URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin")!
    }

    static var downloadedModelPath: URL {
        ProfilePersistenceDir.url.appendingPathComponent("models/ggml-large-v3-turbo-q5_0.bin")
    }

    // MARK: Permissions

    static var micAuthorized: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    static func requestMic() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    // MARK: Recording

    func start() async throws {
        guard state == .idle else { return }
        if !Self.micAuthorized {
            guard await Self.requestMic() else { throw VoiceError.noMicPermission }
        }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw VoiceError.noMicrophone
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dsm-voice-\(UUID().uuidString).wav")
        let fileSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let file = try AVAudioFile(forWriting: url, settings: fileSettings, commonFormat: .pcmFormatFloat32, interleaved: false)

        let target = targetFormat
        let tapHandler = TapHandler(converter: converter, file: file, targetFormat: target) { [weak self] rms in
            Task { @MainActor in
                guard let self else { return }
                self.level = self.level * 0.6 + min(rms * 6, 1) * 0.4
            }
        }
        input.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { buffer, _ in
            tapHandler.process(buffer)
        }
        try engine.start()

        self.engine = engine
        self.file = file
        self.converter = converter
        self.recordingURL = url
        self.startedAt = ProcessInfo.processInfo.systemUptime
        self.state = .recording
    }

    /// Stops recording and returns the transcript (empty if nothing was said).
    func stopAndTranscribe(language: String, modelPath: String?, prompt: String) async throws -> String {
        guard state == .recording, let url = recordingURL else { return "" }
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        file = nil // closes the WAV
        converter = nil
        level = 0
        let duration = ProcessInfo.processInfo.systemUptime - startedAt
        defer { try? FileManager.default.removeItem(at: url) }

        guard duration > 0.35 else {
            state = .idle
            return ""
        }
        guard let cli = Self.cliPath else { state = .idle; throw VoiceError.noWhisper }
        guard let model = (modelPath?.isEmpty == false ? modelPath : nil) ?? Self.findModel(),
              FileManager.default.fileExists(atPath: model) else {
            state = .idle
            throw VoiceError.noModel
        }

        state = .transcribing
        defer { state = .idle }
        var args = ["-m", model, "-f", url.path, "-l", language, "-nt", "-np", "-t", "8"]
        if !prompt.isEmpty { args += ["--prompt", prompt] }
        let raw = try await Self.run(cli, args, timeout: 90)
        return Self.clean(raw)
    }

    func cancel() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        file = nil
        if let url = recordingURL { try? FileManager.default.removeItem(at: url) }
        recordingURL = nil
        level = 0
        state = .idle
    }

    /// Removes whisper's silence hallucinations and normalizes whitespace.
    nonisolated static func clean(_ raw: String) -> String {
        var text = raw
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let junk = ["[BLANK_AUDIO]", "[ Silence ]", "(Musik)", "[Musik]", "*Musik*", "Untertitel im Auftrag des ZDF", "Untertitel der Amara.org-Community", "Vielen Dank fürs Zuschauen", "Untertitelung des ZDF"]
        for j in junk { text = text.replacingOccurrences(of: j, with: "") }
        while text.contains("  ") { text = text.replacingOccurrences(of: "  ", with: " ") }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated static func run(_ path: String, _ args: [String], timeout: TimeInterval) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = args
            let out = Pipe()
            process.standardOutput = out
            process.standardError = FileHandle.nullDevice
            let box = ResumeOnce(continuation)
            process.terminationHandler = { p in
                let data = out.fileHandleForReading.readDataToEndOfFile()
                if p.terminationStatus == 0 {
                    box.resume(.success(String(decoding: data, as: UTF8.self)))
                } else {
                    box.resume(.failure(VoiceError.whisperFailed(Int(p.terminationStatus))))
                }
            }
            do {
                try process.run()
            } catch {
                box.resume(.failure(error))
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if process.isRunning {
                    process.terminate()
                    box.resume(.failure(VoiceError.timeout))
                }
            }
        }
    }

    enum VoiceError: LocalizedError {
        case noMicPermission, noMicrophone, noWhisper, noModel, timeout
        case whisperFailed(Int)

        var errorDescription: String? {
            switch self {
            case .noMicPermission: return "Mikrofon nicht erlaubt (Systemeinstellungen → Datenschutz → Mikrofon)"
            case .noMicrophone: return "Kein Mikrofon gefunden"
            case .noWhisper: return "whisper-cli fehlt – im Terminal: brew install whisper-cpp"
            case .noModel: return "Kein Whisper-Modell gefunden – im Tab „Spracheingabe“ laden"
            case .timeout: return "Transkription hat zu lange gedauert"
            case .whisperFailed(let code): return "Whisper-Fehler (Code \(code))"
            }
        }
    }
}

/// Converts mic buffers to 16 kHz mono and writes them (runs on the audio thread).
private final class TapHandler: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let file: AVAudioFile
    private let targetFormat: AVAudioFormat
    private let onLevel: @Sendable (Float) -> Void
    private var lastLevel: TimeInterval = 0

    init(converter: AVAudioConverter, file: AVAudioFile, targetFormat: AVAudioFormat, onLevel: @escaping @Sendable (Float) -> Void) {
        self.converter = converter
        self.file = file
        self.targetFormat = targetFormat
        self.onLevel = onLevel
    }

    func process(_ buffer: AVAudioPCMBuffer) {
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }
        var consumed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0 else { return }
        try? file.write(from: out)

        let now = ProcessInfo.processInfo.systemUptime
        if now - lastLevel > 0.05, let data = out.floatChannelData?[0] {
            lastLevel = now
            var sum: Float = 0
            for i in 0..<Int(out.frameLength) { sum += data[i] * data[i] }
            onLevel((sum / Float(out.frameLength)).squareRoot())
        }
    }
}

private final class ResumeOnce: @unchecked Sendable {
    private var continuation: CheckedContinuation<String, Error>?
    private let lock = NSLock()
    init(_ c: CheckedContinuation<String, Error>) { continuation = c }
    func resume(_ result: Result<String, Error>) {
        lock.lock(); defer { lock.unlock() }
        continuation?.resume(with: result)
        continuation = nil
    }
}

enum ProfilePersistenceDir {
    static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DualSenseMac", isDirectory: true)
    }
}
