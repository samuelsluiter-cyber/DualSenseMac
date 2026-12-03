import Foundation
import AVFoundation
import CoreAudio
import AudioToolbox
import DualSenseMacCore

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
    /// Loudest level seen in the current recording – used to skip Whisper on pure silence
    /// (it would otherwise hallucinate phrases like „Vielen Dank.“).
    private(set) var peakLevel: Float = 0

    private var recorder: QueueRecorder?
    private var recordingURL: URL?
    private var startedAt: TimeInterval = 0
    private var levelTimer: Timer?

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

    func start(deviceUID: String = "") async throws {
        guard state == .idle else { return }
        if !Self.micAuthorized {
            guard await Self.requestMic() else { throw VoiceError.noMicPermission }
        }
        try startRecording(deviceUID: deviceUID)
    }

    /// Synchronous recording start once microphone authorization is already granted.
    func startRecording(deviceUID: String = "") throws {
        guard state == .idle else { return }
        guard Self.micAuthorized else { throw VoiceError.noMicPermission }
        let recorder = QueueRecorder()
        // AudioQueue records straight from the chosen device and converts to 16 kHz mono itself –
        // robust against device/format switches (AirPods ⇄ USB mic) that break AVAudioEngine.
        try recorder.start(deviceUID: deviceUID)
        self.recorder = recorder
        self.recordingURL = FileManager.default.temporaryDirectory.appendingPathComponent("dsm-voice-\(UUID().uuidString).wav")
        self.startedAt = ProcessInfo.processInfo.systemUptime
        self.peakLevel = 0
        self.level = 0
        self.state = .recording
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let r = self.recorder else { return }
                let rms = r.currentRMS
                self.level = self.level * 0.6 + min(rms * 6, 1) * 0.4
                self.peakLevel = max(self.peakLevel, r.peakRMS)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        levelTimer = timer
    }

    /// Stops recording and returns the transcript (empty if nothing was said).
    func stopAndTranscribe(language: String, modelPath: String?, prompt: String) async throws -> String {
        guard state == .recording, let url = recordingURL, let recorder else { return "" }
        defer {
            state = .idle
            recordingURL = nil
        }
        levelTimer?.invalidate()
        levelTimer = nil
        let result = recorder.stop()
        let rawPeakRMS = max(peakLevel, result.peakRMS)
        peakLevel = rawPeakRMS
        self.recorder = nil
        level = 0
        let duration = ProcessInfo.processInfo.systemUptime - startedAt
        let rawPeakSample = VoiceAudioDSP.peakAmplitude(int16PCM: result.pcm)
        let convNote = result.converterError != 0 ? " · ConverterError \(result.converterError)" : ""

        guard VoiceAudioDSP.shouldAcceptRecording(
            duration: duration,
            rawPeakRMS: rawPeakRMS,
            minDuration: 0.35,
            silenceThreshold: Self.silenceThreshold
        ) else {
            DiagLog.write(
                "Aufnahme verworfen · Gerät: \(result.activeDeviceDescription) · Samples: \(result.sampleCount) (\(String(format: "%.2f", duration)) s) · Roh-Peak-RMS: \(String(format: "%.4f", rawPeakRMS)) (Schwelle \(Self.silenceThreshold)) · Roh-Peak: \(String(format: "%.4f", rawPeakSample))\(convNote)"
            )
            return ""
        }

        let normalized = VoiceAudioDSP.normalizeInt16PCM(result.pcm, targetPeak: 0.5, maxGain: 20.0)
        DiagLog.write(
            "Aufnahme bereit · Gerät: \(result.activeDeviceDescription) · Samples: \(result.sampleCount) (\(String(format: "%.2f", duration)) s) · Roh-Peak-RMS: \(String(format: "%.4f", rawPeakRMS)) · Roh-Peak: \(String(format: "%.4f", normalized.rawPeak)) · Verstärkung: \(String(format: "%.1f", normalized.gain))×\(convNote)"
        )

        try QueueRecorder.writeWAV(pcm: normalized.pcm, sampleRate: result.sampleRate, to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        guard let cli = Self.cliPath else { throw VoiceError.noWhisper }
        guard let model = (modelPath?.isEmpty == false ? modelPath : nil) ?? Self.findModel(),
              FileManager.default.fileExists(atPath: model) else {
            throw VoiceError.noModel
        }

        state = .transcribing
        var args = ["-m", model, "-f", url.path, "-l", language, "-nt", "-np", "-t", "8"]
        if !prompt.isEmpty { args += ["--prompt", prompt] }
        let raw = try await Self.run(cli, args, timeout: 90)
        return Self.clean(raw)
    }

    /// RMS below this for the whole recording = nobody spoke.
    static let silenceThreshold: Float = 0.0015

    func cancel() {
        levelTimer?.invalidate()
        levelTimer = nil
        _ = recorder?.stop()
        recorder = nil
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
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Whisper's classic silence hallucinations – drop them when they are the *whole* transcript
        let bare = text.lowercased().trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespaces))
        let hallucinations: Set<String> = [
            "vielen dank", "danke", "danke schön", "dankeschön", "tschüss", "bis zum nächsten mal",
            "vielen dank fürs zuschauen", "danke fürs zuschauen", "untertitel", "thank you", "thanks for watching", "you"
        ]
        return hallucinations.contains(bare) ? "" : text
    }

    nonisolated static func run(_ path: String, _ args: [String], timeout: TimeInterval) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = args
            let out = Pipe()
            process.standardOutput = out
            process.standardError = FileHandle.nullDevice
            let readHandle = out.fileHandleForReading
            let buffer = PipeAccumulator()
            let box = ResumeOnce(continuation)

            // Drain stdout while the process runs so > 64 KB output can never deadlock the pipe.
            readHandle.readabilityHandler = { handle in
                let chunk = handle.availableData
                if chunk.isEmpty {
                    handle.readabilityHandler = nil
                } else {
                    buffer.append(chunk)
                }
            }

            let timeoutTask = Task.detached {
                try? await Task.sleep(for: .seconds(timeout))
                guard !Task.isCancelled else { return }
                readHandle.readabilityHandler = nil
                if process.isRunning {
                    process.terminate()
                }
                box.resume(.failure(VoiceError.timeout))
            }

            process.terminationHandler = { p in
                timeoutTask.cancel()
                readHandle.readabilityHandler = nil
                let remaining = readHandle.readDataToEndOfFile()
                if !remaining.isEmpty {
                    buffer.append(remaining)
                }
                try? readHandle.close()
                let data = buffer.snapshot()
                if p.terminationStatus == 0 {
                    box.resume(.success(String(decoding: data, as: UTF8.self)))
                } else {
                    box.resume(.failure(VoiceError.whisperFailed(Int(p.terminationStatus))))
                }
            }

            do {
                try process.run()
                try? out.fileHandleForWriting.close()
            } catch {
                timeoutTask.cancel()
                readHandle.readabilityHandler = nil
                try? readHandle.close()
                try? out.fileHandleForWriting.close()
                box.resume(.failure(error))
                return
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

/// Records 16 kHz mono Int16 PCM with AudioQueue from a specific device (by CoreAudio UID).
final class QueueRecorder: @unchecked Sendable {
    struct RecordingResult: Sendable {
        let pcm: Data
        let sampleCount: Int
        let peakRMS: Float
        let sampleRate: Int
        let activeDeviceDescription: String
        let converterError: UInt32
    }

    private var queue: AudioQueueRef?
    private let lock = NSLock()
    private var pcm = Data()
    private var running = false
    private var _currentRMS: Float = 0
    private var _peakRMS: Float = 0
    private var actualSampleRate: Int = 16_000
    private var activeDeviceDescription: String = "unbekannt"

    var currentRMS: Float { lock.lock(); defer { lock.unlock() }; return _currentRMS }
    var peakRMS: Float { lock.lock(); defer { lock.unlock() }; return _peakRMS }

    deinit {
        _ = stop()
    }

    func start(deviceUID: String) throws {
        try startInternal(deviceUID: deviceUID, allowFallback: !deviceUID.isEmpty)
    }

    private func startInternal(deviceUID: String, allowFallback: Bool) throws {
        var format = AudioStreamBasicDescription(
            mSampleRate: 16_000,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 2,
            mFramesPerPacket: 1,
            mBytesPerFrame: 2,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 16,
            mReserved: 0
        )
        var q: AudioQueueRef?
        let context = Unmanaged.passUnretained(self).toOpaque()
        let newStatus = AudioQueueNewInput(&format, { userData, queue, buffer, _, _, _ in
            guard let userData else { return }
            let recorder = Unmanaged<QueueRecorder>.fromOpaque(userData).takeUnretainedValue()
            recorder.consume(buffer)
            if recorder.isRunning {
                let st = AudioQueueEnqueueBuffer(queue, buffer, 0, nil)
                if st != noErr {
                    DiagLog.write("AudioQueueEnqueueBuffer (Callback) FEHLER: \(QueueRecorder.formatStatus(st))")
                }
            }
        }, context, nil, nil, 0, &q)
        guard newStatus == noErr, let q else {
            DiagLog.write("AudioQueueNewInput FEHLER: \(Self.formatStatus(newStatus))")
            throw VoiceInputService.VoiceError.noMicrophone
        }

        let devices = AudioInputDevices.all()
        var usedFallback = false
        if !deviceUID.isEmpty {
            if let requested = devices.first(where: { $0.uid == deviceUID }) {
                let cfUID = deviceUID as CFString
                let setStatus = withExtendedLifetime(cfUID) {
                    var unmanaged: Unmanaged<CFString>? = Unmanaged.passUnretained(cfUID)
                    return AudioQueueSetProperty(
                        q,
                        kAudioQueueProperty_CurrentDevice,
                        &unmanaged,
                        UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
                    )
                }
                if setStatus != noErr {
                    DiagLog.write("AudioQueue CurrentDevice FEHLER (\(Self.formatStatus(setStatus))) für „\(requested.name)“ [\(deviceUID)] → Fallback auf Systemstandard")
                    var nilUID: Unmanaged<CFString>? = nil
                    _ = AudioQueueSetProperty(q, kAudioQueueProperty_CurrentDevice, &nilUID, UInt32(MemoryLayout<Unmanaged<CFString>?>.size))
                    usedFallback = true
                }
            } else {
                DiagLog.write("AudioQueue: gewähltes Mikrofon nicht verbunden [\(deviceUID)] → Fallback auf Systemstandard")
                usedFallback = true
            }
        }

        var enqueued = 0
        for _ in 0..<3 {
            var buffer: AudioQueueBufferRef?
            let allocStatus = AudioQueueAllocateBuffer(q, 3_200, &buffer)
            guard allocStatus == noErr, let buffer else {
                DiagLog.write("AudioQueueAllocateBuffer FEHLER: \(Self.formatStatus(allocStatus))")
                continue
            }
            let enqueueStatus = AudioQueueEnqueueBuffer(q, buffer, 0, nil)
            if enqueueStatus == noErr {
                enqueued += 1
            } else {
                DiagLog.write("AudioQueueEnqueueBuffer FEHLER: \(Self.formatStatus(enqueueStatus))")
            }
        }
        guard enqueued > 0 else {
            AudioQueueDispose(q, true)
            if allowFallback && !usedFallback {
                DiagLog.write("AudioQueue: keine Puffer eingereiht → Fallback auf Systemstandard")
                try startInternal(deviceUID: "", allowFallback: false)
                return
            }
            throw VoiceInputService.VoiceError.noMicrophone
        }

        lock.lock()
        pcm.removeAll(keepingCapacity: true)
        _currentRMS = 0
        _peakRMS = 0
        running = true
        lock.unlock()

        let startStatus = AudioQueueStart(q, nil)
        guard startStatus == noErr else {
            lock.lock(); running = false; lock.unlock()
            AudioQueueDispose(q, true)
            if allowFallback && !usedFallback {
                DiagLog.write("AudioQueueStart FEHLER (\(Self.formatStatus(startStatus))) für [\(deviceUID)] → Fallback auf Systemstandard")
                try startInternal(deviceUID: "", allowFallback: false)
                return
            }
            DiagLog.write("AudioQueueStart FEHLER (\(Self.formatStatus(startStatus)))")
            throw VoiceInputService.VoiceError.noMicrophone
        }

        let active = Self.readActiveDevice(queue: q, knownDevices: devices)
        let hwRate = Self.readDeviceSampleRate(queue: q)
        let hwChannels = Self.readDeviceChannels(queue: q)
        let queueFmt = Self.readStreamDescription(queue: q)
        actualSampleRate = (queueFmt.mSampleRate >= 8_000) ? Int(queueFmt.mSampleRate.rounded()) : 16_000
        activeDeviceDescription = active.description

        if !deviceUID.isEmpty && !usedFallback && active.uid != deviceUID {
            DiagLog.write("AudioQueue WARNUNG: angefordert [\(deviceUID)], aktiv ist jedoch \(active.description)")
        }
        let hwInfo = hwRate > 0 ? "\(Int(hwRate.rounded())) Hz / \(hwChannels) ch" : "unbekannt"
        DiagLog.write("AudioQueue gestartet · Gerät: \(active.description) · HW \(hwInfo) · Queue \(actualSampleRate) Hz / \(queueFmt.mChannelsPerFrame) ch / \(queueFmt.mBitsPerChannel)-bit")

        queue = q
    }

    private var isRunning: Bool { lock.lock(); defer { lock.unlock() }; return running }

    private func consume(_ buffer: AudioQueueBufferRef) {
        let bytes = Int(buffer.pointee.mAudioDataByteSize)
        let count = bytes / 2
        guard count > 0 else { return }
        let evenBytes = count * 2
        let samples = buffer.pointee.mAudioData.assumingMemoryBound(to: Int16.self)
        var sum: Float = 0
        for i in 0..<count {
            let v = Float(samples[i]) / 32768
            sum += v * v
        }
        let rms = (sum / Float(count)).squareRoot()
        lock.lock()
        pcm.append(Data(bytes: buffer.pointee.mAudioData, count: evenBytes))
        _currentRMS = rms
        _peakRMS = max(_peakRMS, rms)
        lock.unlock()
    }

    /// Stops and returns the recorded raw PCM together with diagnostics.
    func stop() -> RecordingResult {
        lock.lock(); running = false; lock.unlock()
        var converterError: UInt32 = 0
        if let queue {
            var errSize = UInt32(MemoryLayout<UInt32>.size)
            _ = AudioQueueGetProperty(queue, kAudioQueueProperty_ConverterError, &converterError, &errSize)
            AudioQueueStop(queue, true)
            AudioQueueDispose(queue, true)
        }
        queue = nil
        lock.lock(); defer { lock.unlock() }
        return RecordingResult(
            pcm: pcm,
            sampleCount: pcm.count / 2,
            peakRMS: _peakRMS,
            sampleRate: actualSampleRate,
            activeDeviceDescription: activeDeviceDescription,
            converterError: converterError
        )
    }

    private static func readActiveDevice(queue: AudioQueueRef, knownDevices: [AudioInputDevices.Device]) -> (uid: String?, description: String) {
        var rawUID: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioQueueGetProperty(queue, kAudioQueueProperty_CurrentDevice, &rawUID, &size)
        if status == noErr, let uid = rawUID?.takeRetainedValue() as String?, !uid.isEmpty {
            if let dev = knownDevices.first(where: { $0.uid == uid }) {
                return (uid, "\(dev.name) [\(uid)]")
            }
            return (uid, "[\(uid)]")
        }
        if let def = AudioInputDevices.defaultInput() {
            return (def.uid, "Systemstandard → \(def.name) [\(def.uid)]")
        }
        return (nil, status == noErr ? "Systemstandard" : "unbekannt (\(formatStatus(status)))")
    }

    private static func readDeviceSampleRate(queue: AudioQueueRef) -> Float64 {
        var rate: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        return AudioQueueGetProperty(queue, kAudioQueueDeviceProperty_SampleRate, &rate, &size) == noErr ? rate : 0
    }

    private static func readDeviceChannels(queue: AudioQueueRef) -> UInt32 {
        var channels: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioQueueGetProperty(queue, kAudioQueueDeviceProperty_NumberChannels, &channels, &size) == noErr ? channels : 0
    }

    private static func readStreamDescription(queue: AudioQueueRef) -> AudioStreamBasicDescription {
        var desc = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        _ = AudioQueueGetProperty(queue, kAudioQueueProperty_StreamDescription, &desc, &size)
        return desc
    }

    private static func formatStatus(_ status: OSStatus) -> String {
        let u = UInt32(bitPattern: status)
        let bytes = [
            UInt8((u >> 24) & 0xFF),
            UInt8((u >> 16) & 0xFF),
            UInt8((u >> 8) & 0xFF),
            UInt8(u & 0xFF)
        ]
        if bytes.allSatisfy({ $0 >= 32 && $0 <= 126 }), let fourCC = String(bytes: bytes, encoding: .ascii) {
            return "OSStatus \(status) ('\(fourCC)')"
        }
        return "OSStatus \(status)"
    }

    static func writeWAV(pcm: Data, sampleRate: Int, to url: URL) throws {
        var header = Data()
        func append<T: FixedWidthInteger>(_ value: T) { var v = value.littleEndian; header.append(Data(bytes: &v, count: MemoryLayout<T>.size)) }
        header.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + pcm.count))
        header.append(contentsOf: Array("WAVE".utf8)); header.append(contentsOf: Array("fmt ".utf8))
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1)); append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2)); append(UInt16(2)); append(UInt16(16))
        header.append(contentsOf: Array("data".utf8)); append(UInt32(pcm.count))
        try (header + pcm).write(to: url)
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

private final class PipeAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    func append(_ chunk: Data) {
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }
    func snapshot() -> Data {
        lock.lock(); defer { lock.unlock() }
        return data
    }
}

/// Lists microphones via CoreAudio (id, persistent UID, name).
enum AudioInputDevices {
    struct Device: Identifiable, Hashable {
        let id: AudioDeviceID
        let uid: String
        let name: String
    }

    static func all() -> [Device] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            guard inputChannels(id) > 0 else { return nil }
            return Device(id: id, uid: string(id, kAudioDevicePropertyDeviceUID), name: string(id, kAudioObjectPropertyName))
        }
    }

    static func defaultInput() -> Device? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID) == noErr,
              deviceID != kAudioObjectUnknown else { return nil }
        return Device(id: deviceID, uid: string(deviceID, kAudioDevicePropertyDeviceUID), name: string(deviceID, kAudioObjectPropertyName))
    }

    private static func inputChannels(_ id: AudioDeviceID) -> Int {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func string(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> String {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr, let v = value else { return "" }
        return v.takeRetainedValue() as String
    }
}

enum ProfilePersistenceDir {
    static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DualSenseMac", isDirectory: true)
    }
}
