import Foundation
import AVFoundation
import CoreAudio
import AudioToolbox
import Darwin
import DualSenseMacCore

/// Push-to-talk speech input that runs fully on-device with whisper.cpp (no Apple dictation, no cloud).
/// Records the microphone as 16 kHz mono WAV, transcribes via local `whisper-server` (fast mode) or `whisper-cli`, returns plain text.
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
    /// Loudest level seen in the current recording (for diagnostics).
    private(set) var peakLevel: Float = 0

    private var recorder: QueueRecorder?
    private var recordingURL: URL?
    private var startedAt: TimeInterval = 0
    private var levelTimer: Timer?
    private let serverManager = WhisperServerManager()

    // MARK: Discovery

    static let cliCandidates = ["/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli", "/opt/homebrew/bin/whisper-cpp"]
    static let serverCandidates = ["/opt/homebrew/bin/whisper-server", "/usr/local/bin/whisper-server"]

    static var cliPath: String? {
        cliCandidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var serverPath: String? {
        serverCandidates.first { FileManager.default.isExecutableFile(atPath: $0) }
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
            for item in items where item.hasPrefix("ggml-") && item.hasSuffix(".bin") && !item.lowercased().contains("silero") {
                let path = dir.appendingPathComponent(item).path
                if isReadableNonEmptyFile(path) {
                    found.append(path)
                }
            }
        }
        let ranking = ["large-v3-turbo", "large-v3", "large", "medium", "small", "base", "tiny"]
        return found.min { a, b in
            let ra = ranking.firstIndex { a.contains($0) } ?? 99
            let rb = ranking.firstIndex { b.contains($0) } ?? 99
            return ra < rb
        }
    }

    /// Resolves either the user-configured model path or the best auto-detected model,
    /// returning `nil` if the file does not exist, is unreadable, or is empty.
    static func resolvedModelPath(configuredPath: String?) -> String? {
        if let configuredPath, !configuredPath.isEmpty {
            return isReadableNonEmptyFile(configuredPath) ? configuredPath : nil
        }
        return findModel()
    }

    nonisolated static func isReadableNonEmptyFile(_ path: String) -> Bool {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir),
              !isDir.boolValue,
              fm.isReadableFile(atPath: path),
              let attrs = try? fm.attributesOfItem(atPath: path),
              let size = attrs[.size] as? NSNumber else {
            return false
        }
        return size.int64Value > 0
    }

    nonisolated static var serverPIDFileURL: URL {
        ProfilePersistenceDir.url.appendingPathComponent("whisper-server.pid.json")
    }

    /// Reads `argv` for a running process via `sysctl(KERN_PROCARGS2)` without spawning `/bin/ps`.
    nonisolated static func readCommandLineArguments(for pid: pid_t) -> [String]? {
        guard pid > 0 else { return nil }
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size: Int = 0
        guard Darwin.sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size >= 4 else {
            return nil
        }
        let clampedSize = min(size, 256 * 1024)
        var buffer = Data(count: clampedSize)
        var actualSize = clampedSize
        let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let base = raw.baseAddress else { return false }
            return Darwin.sysctl(&mib, UInt32(mib.count), base, &actualSize, nil, 0) == 0
        }
        guard ok, actualSize >= 4 else { return nil }
        if actualSize < buffer.count {
            buffer.count = actualSize
        }
        return ProcArgsParser.parseKERNProcArgs2(buffer)
    }

    /// One-shot background maintenance on app launch:
    /// 1) Terminates an orphaned `whisper-server` left behind by a previous crash (verified via PID file + port + model).
    /// 2) Removes stale temporary `dsm-voice-*.wav` / `dsm-selftest-*.wav` files older than 1 hour.
    static func cleanupOrphansOnLaunch() {
        let pidFileURL = serverPIDFileURL
        let tempDir = FileManager.default.temporaryDirectory
        Task.detached(priority: .utility) {
            await cleanupOrphanedWhisperServer(pidFileURL: pidFileURL)
            cleanupStaleTempWAVFiles(in: tempDir)
        }
    }

    nonisolated private static func cleanupOrphanedWhisperServer(pidFileURL: URL) async {
        guard let record = WhisperServerPIDRecord.load(from: pidFileURL) else { return }
        let currentPID = getpid()
        if let args = readCommandLineArguments(for: record.pid),
           WhisperServerOrphanGuard.matchesOwnedServer(record: record, commandLineArguments: args, currentPID: currentPID) {
            DiagLog.write(L10n.t(
                en: "Orphaned whisper-server detected (PID \(record.pid), port \(record.port)) → terminating",
                de: "Verwaister whisper-server erkannt (PID \(record.pid), Port \(record.port)) → beende",
                fr: "whisper-server orphelin détecté (PID \(record.pid), port \(record.port)) → arrêt"
            ))
            _ = Darwin.kill(record.pid, SIGTERM)
            let deadline = ContinuousClock.now + .milliseconds(1500)
            while ContinuousClock.now < deadline {
                if Darwin.kill(record.pid, 0) != 0 && errno == ESRCH {
                    break
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
            if Darwin.kill(record.pid, 0) == 0 {
                _ = Darwin.kill(record.pid, SIGKILL)
                DiagLog.write(L10n.t(
                    en: "Orphaned whisper-server (PID \(record.pid)) terminated via SIGKILL",
                    de: "Verwaister whisper-server (PID \(record.pid)) per SIGKILL beendet",
                    fr: "whisper-server orphelin (PID \(record.pid)) arrêté par SIGKILL"
                ))
            }
        }
        try? FileManager.default.removeItem(at: pidFileURL)
    }

    nonisolated private static func cleanupStaleTempWAVFiles(in directory: URL) {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        guard let items = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsSubdirectoryDescendants]
        ) else { return }

        let now = Date()
        var deletedCount = 0
        for item in items {
            let fileName = item.lastPathComponent
            guard TempAudioCleanupPolicy.isManagedTempAudioFile(fileName) else { continue }
            guard let values = try? item.resourceValues(forKeys: Set(keys)),
                  let modDate = values.contentModificationDate else { continue }
            let isRegular = values.isRegularFile ?? false
            if TempAudioCleanupPolicy.shouldDelete(
                fileName: fileName,
                isRegularFile: isRegular,
                modificationDate: modDate,
                now: now
            ) {
                if (try? fm.removeItem(at: item)) != nil {
                    deletedCount += 1
                }
            }
        }
        if deletedCount > 0 {
            DiagLog.write(L10n.t(
                en: "Temp cleanup: removed \(deletedCount) orphaned WAV file(s)",
                de: "Temp-Cleanup: \(deletedCount) verwaiste WAV-Datei(en) entfernt",
                fr: "Nettoyage temporaire : \(deletedCount) fichier(s) WAV orphelin(s) supprimé(s)"
            ))
        }
    }

    /// Finds an optional Silero VAD model (`ggml-silero*.bin`) in the known model directories.
    static func findVADModel() -> String? {
        let fm = FileManager.default
        for dir in modelSearchDirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir.path) else { continue }
            if let match = items.sorted().first(where: { $0.lowercased().hasPrefix("ggml-silero") && $0.lowercased().hasSuffix(".bin") }) {
                let path = dir.appendingPathComponent(match).path
                if fm.fileExists(atPath: path) { return path }
            }
        }
        return nil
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
    func stopAndTranscribe(language: String, modelPath: String?, prompt: String, fastMode: Bool = true) async throws -> String {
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

        let activity = VoiceAudioDSP.analyzeSpeechActivity(
            int16PCM: result.pcm,
            sampleRate: result.sampleRate
        )

        guard duration >= 0.30, activity.hasSpeech else {
            DiagLog.write(L10n.t(
                en: "Recording discarded · Device: \(result.activeDeviceDescription) · Samples: \(result.sampleCount) (\(String(format: "%.2f", duration)) s) · Speech frames: \(activity.speechFrames)/\(activity.totalFrames) (\(Int((activity.speechDuration * 1000).rounded())) ms) · Noise floor RMS: \(String(format: "%.4f", activity.noiseFloorRMS)) · Threshold: \(String(format: "%.4f", activity.speechThresholdRMS)) · Peak frame RMS: \(String(format: "%.4f", activity.peakFrameRMS)) · Raw peak: \(String(format: "%.4f", rawPeakSample))\(convNote)",
                de: "Aufnahme verworfen · Gerät: \(result.activeDeviceDescription) · Samples: \(result.sampleCount) (\(String(format: "%.2f", duration)) s) · Sprach-Frames: \(activity.speechFrames)/\(activity.totalFrames) (\(Int((activity.speechDuration * 1000).rounded())) ms) · Rauschboden-RMS: \(String(format: "%.4f", activity.noiseFloorRMS)) · Schwelle: \(String(format: "%.4f", activity.speechThresholdRMS)) · Peak-Frame-RMS: \(String(format: "%.4f", activity.peakFrameRMS)) · Roh-Peak: \(String(format: "%.4f", rawPeakSample))\(convNote)",
                fr: "Enregistrement ignoré · Appareil : \(result.activeDeviceDescription) · Échantillons : \(result.sampleCount) (\(String(format: "%.2f", duration)) s) · Trames vocales : \(activity.speechFrames)/\(activity.totalFrames) (\(Int((activity.speechDuration * 1000).rounded())) ms) · Bruit de fond RMS : \(String(format: "%.4f", activity.noiseFloorRMS)) · Seuil : \(String(format: "%.4f", activity.speechThresholdRMS)) · Crête trame RMS : \(String(format: "%.4f", activity.peakFrameRMS)) · Crête brute : \(String(format: "%.4f", rawPeakSample))\(convNote)"
            ))
            return ""
        }

        let normalized = VoiceAudioDSP.normalizeInt16PCM(result.pcm, targetPeak: 0.5, maxGain: 20.0)
        DiagLog.write(L10n.t(
            en: "Recording ready · Device: \(result.activeDeviceDescription) · Samples: \(result.sampleCount) (\(String(format: "%.2f", duration)) s) · Speech frames: \(activity.speechFrames)/\(activity.totalFrames) (\(Int((activity.speechDuration * 1000).rounded())) ms) · Noise floor RMS: \(String(format: "%.4f", activity.noiseFloorRMS)) · Peak frame RMS: \(String(format: "%.4f", activity.peakFrameRMS)) · Raw peak: \(String(format: "%.4f", normalized.rawPeak)) · Gain: \(String(format: "%.1f", normalized.gain))×\(convNote)",
            de: "Aufnahme bereit · Gerät: \(result.activeDeviceDescription) · Samples: \(result.sampleCount) (\(String(format: "%.2f", duration)) s) · Sprach-Frames: \(activity.speechFrames)/\(activity.totalFrames) (\(Int((activity.speechDuration * 1000).rounded())) ms) · Rauschboden-RMS: \(String(format: "%.4f", activity.noiseFloorRMS)) · Peak-Frame-RMS: \(String(format: "%.4f", activity.peakFrameRMS)) · Roh-Peak: \(String(format: "%.4f", normalized.rawPeak)) · Verstärkung: \(String(format: "%.1f", normalized.gain))×\(convNote)",
            fr: "Enregistrement prêt · Appareil : \(result.activeDeviceDescription) · Échantillons : \(result.sampleCount) (\(String(format: "%.2f", duration)) s) · Trames vocales : \(activity.speechFrames)/\(activity.totalFrames) (\(Int((activity.speechDuration * 1000).rounded())) ms) · Bruit de fond RMS : \(String(format: "%.4f", activity.noiseFloorRMS)) · Crête trame RMS : \(String(format: "%.4f", activity.peakFrameRMS)) · Crête brute : \(String(format: "%.4f", normalized.rawPeak)) · Gain : \(String(format: "%.1f", normalized.gain))×\(convNote)"
        ))

        let wavData = QueueRecorder.makeWAVData(pcm: normalized.pcm, sampleRate: result.sampleRate)
        guard let model = Self.resolvedModelPath(configuredPath: modelPath) else {
            throw VoiceError.noModel
        }
        let vadModel = Self.findVADModel()

        state = .transcribing
        let transcribeStarted = ProcessInfo.processInfo.systemUptime

        // Fast mode: try persistent local whisper-server on 127.0.0.1 first, then automatically fall back to whisper-cli on any error.
        if fastMode, let serverBin = Self.serverPath {
            do {
                let raw = try await serverManager.transcribe(
                    wavData: wavData,
                    serverPath: serverBin,
                    modelPath: model,
                    vadModelPath: vadModel,
                    language: language,
                    prompt: prompt
                )
                let elapsed = ProcessInfo.processInfo.systemUptime - transcribeStarted
                DiagLog.write(L10n.t(
                    en: "Transcribed via whisper-server in \(String(format: "%.2f", elapsed)) s\(vadModel != nil ? " (VAD)" : "")",
                    de: "Transkribiert via whisper-server in \(String(format: "%.2f", elapsed)) s\(vadModel != nil ? " (VAD)" : "")",
                    fr: "Transcrit via whisper-server en \(String(format: "%.2f", elapsed)) s\(vadModel != nil ? " (VAD)" : "")"
                ))
                return Self.clean(raw)
            } catch {
                DiagLog.write(L10n.t(
                    en: "whisper-server failed (\(error.localizedDescription)) → falling back to whisper-cli",
                    de: "whisper-server fehlgeschlagen (\(error.localizedDescription)) → Fallback auf whisper-cli",
                    fr: "Échec de whisper-server (\(error.localizedDescription)) → bascule vers whisper-cli"
                ))
            }
        }

        guard let cli = Self.cliPath else { throw VoiceError.noWhisper }
        try wavData.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let args = WhisperCommandBuilder.cliArguments(
            modelPath: model,
            wavPath: url.path,
            language: language,
            prompt: prompt,
            vadModelPath: vadModel
        )
        let raw = try await Self.run(cli, args, timeout: 90)
        let elapsed = ProcessInfo.processInfo.systemUptime - transcribeStarted
        DiagLog.write(L10n.t(
            en: "Transcribed via whisper-cli in \(String(format: "%.2f", elapsed)) s\(vadModel != nil ? " (VAD)" : "")",
            de: "Transkribiert via whisper-cli in \(String(format: "%.2f", elapsed)) s\(vadModel != nil ? " (VAD)" : "")",
            fr: "Transcrit via whisper-cli en \(String(format: "%.2f", elapsed)) s\(vadModel != nil ? " (VAD)" : "")"
        ))
        return Self.clean(raw)
    }

    /// Diagnostics: transcribes a WAV file 2× via whisper-server (cold + warm) and 1× via whisper-cli.
    func selfTestTranscribe(wavData: Data, language: String, prompt: String) async -> String {
        var report = ""
        guard let model = Self.resolvedModelPath(configuredPath: nil) else {
            return L10n.t(en: "no model\n", de: "kein Modell\n", fr: "aucun modèle\n")
        }
        if let serverBin = Self.serverPath {
            let labels = [
                L10n.t(en: "server-cold", de: "server-kalt", fr: "serveur-froid"),
                L10n.t(en: "server-warm", de: "server-warm", fr: "serveur-chaud")
            ]
            for label in labels {
                let t0 = ProcessInfo.processInfo.systemUptime
                do {
                    let raw = try await serverManager.transcribe(wavData: wavData, serverPath: serverBin, modelPath: model,
                                                                 vadModelPath: Self.findVADModel(), language: language, prompt: prompt)
                    report += String(format: "%@ %.2fs: %@\n", label, ProcessInfo.processInfo.systemUptime - t0, Self.clean(raw))
                } catch {
                    report += L10n.t(
                        en: "\(label) ERROR: \(error.localizedDescription)\n",
                        de: "\(label) FEHLER: \(error.localizedDescription)\n",
                        fr: "\(label) ERREUR : \(error.localizedDescription)\n"
                    )
                }
            }
        }
        if let cli = Self.cliPath {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("dsm-selftest-\(UUID().uuidString).wav")
            try? wavData.write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            let t0 = ProcessInfo.processInfo.systemUptime
            let args = WhisperCommandBuilder.cliArguments(modelPath: model, wavPath: url.path, language: language,
                                                          prompt: prompt, vadModelPath: Self.findVADModel())
            do {
                let raw = try await Self.run(cli, args, timeout: 90)
                report += String(format: "cli %.2fs: %@\n", ProcessInfo.processInfo.systemUptime - t0, Self.clean(raw))
            } catch {
                report += L10n.t(
                    en: "cli ERROR: \(error.localizedDescription)\n",
                    de: "cli FEHLER: \(error.localizedDescription)\n",
                    fr: "cli ERREUR : \(error.localizedDescription)\n"
                )
            }
        }
        return report
    }

    /// RMS below this for the whole recording = nobody spoke (kept for reference / legacy diagnostics).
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

    /// Stops the background whisper-server immediately to free RAM (safe during app shutdown).
    func stopServer() {
        if serverManager.terminateImmediately() {
            DiagLog.write(L10n.t(
                en: "whisper-server stopped (manual / app exit)",
                de: "whisper-server beendet (manuell / App-Ende)",
                fr: "whisper-server arrêté (manuel / fermeture de l'app)"
            ))
        }
    }

    /// Cancels any active recording and terminates any running whisper-server synchronously.
    func shutdown() {
        cancel()
        stopServer()
    }

    /// Removes whisper's silence hallucinations and normalizes whitespace.
    nonisolated static func clean(_ raw: String) -> String {
        VoiceTranscriptFilter.clean(raw)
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
                    let pid = process.processIdentifier
                    process.terminate()
                    try? await Task.sleep(for: .milliseconds(300))
                    if process.isRunning, pid > 1 {
                        _ = Darwin.kill(pid, SIGKILL)
                    }
                }
                box.resume(.failure(VoiceError.timeout))
            }

            process.terminationHandler = { p in
                timeoutTask.cancel()
                readHandle.readabilityHandler = nil
                if let remaining = try? readHandle.readToEnd(), !remaining.isEmpty {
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
            case .noMicPermission:
                return L10n.t(
                    en: "Microphone not permitted (System Settings → Privacy & Security → Microphone)",
                    de: "Mikrofon nicht erlaubt (Systemeinstellungen → Datenschutz & Sicherheit → Mikrofon)",
                    fr: "Micro non autorisé (Réglages Système → Confidentialité et sécurité → Micro)"
                )
            case .noMicrophone:
                return L10n.t(
                    en: "No microphone found",
                    de: "Kein Mikrofon gefunden",
                    fr: "Aucun microphone trouvé"
                )
            case .noWhisper:
                return L10n.t(
                    en: "whisper-cli missing — in Terminal: brew install whisper-cpp",
                    de: "whisper-cli fehlt – im Terminal: brew install whisper-cpp",
                    fr: "whisper-cli manquant — dans le Terminal : brew install whisper-cpp"
                )
            case .noModel:
                return L10n.t(
                    en: "No Whisper model found — download under Mac Control → Voice",
                    de: "Kein Whisper-Modell gefunden – unter Mac-Steuerung → Sprache laden",
                    fr: "Aucun modèle Whisper trouvé — téléchargez-le dans Contrôle Mac → Voix"
                )
            case .timeout:
                return L10n.t(
                    en: "Transcription took too long",
                    de: "Transkription hat zu lange gedauert",
                    fr: "La transcription a pris trop de temps"
                )
            case .whisperFailed(let code):
                return L10n.t(
                    en: "Whisper error (code \(code))",
                    de: "Whisper-Fehler (Code \(code))",
                    fr: "Erreur Whisper (code \(code))"
                )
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
    private var activeDeviceDescription: String = L10n.t(en: "unknown", de: "unbekannt", fr: "inconnu")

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
                    DiagLog.write(L10n.t(
                        en: "AudioQueueEnqueueBuffer (callback) ERROR: \(QueueRecorder.formatStatus(st))",
                        de: "AudioQueueEnqueueBuffer (Callback) FEHLER: \(QueueRecorder.formatStatus(st))",
                        fr: "AudioQueueEnqueueBuffer (rappel) ERREUR : \(QueueRecorder.formatStatus(st))"
                    ))
                }
            }
        }, context, nil, nil, 0, &q)
        guard newStatus == noErr, let q else {
            DiagLog.write(L10n.t(
                en: "AudioQueueNewInput ERROR: \(Self.formatStatus(newStatus))",
                de: "AudioQueueNewInput FEHLER: \(Self.formatStatus(newStatus))",
                fr: "AudioQueueNewInput ERREUR : \(Self.formatStatus(newStatus))"
            ))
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
                    DiagLog.write(L10n.t(
                        en: "AudioQueue CurrentDevice ERROR (\(Self.formatStatus(setStatus))) for “\(requested.name)” [\(deviceUID)] → falling back to system default",
                        de: "AudioQueue CurrentDevice FEHLER (\(Self.formatStatus(setStatus))) für „\(requested.name)“ [\(deviceUID)] → Fallback auf Systemstandard",
                        fr: "AudioQueue CurrentDevice ERREUR (\(Self.formatStatus(setStatus))) pour « \(requested.name) » [\(deviceUID)] → bascule sur le réglage système"
                    ))
                    var nilUID: Unmanaged<CFString>? = nil
                    _ = AudioQueueSetProperty(q, kAudioQueueProperty_CurrentDevice, &nilUID, UInt32(MemoryLayout<Unmanaged<CFString>?>.size))
                    usedFallback = true
                }
            } else {
                DiagLog.write(L10n.t(
                    en: "AudioQueue: selected microphone not connected [\(deviceUID)] → falling back to system default",
                    de: "AudioQueue: gewähltes Mikrofon nicht verbunden [\(deviceUID)] → Fallback auf Systemstandard",
                    fr: "AudioQueue : microphone sélectionné non connecté [\(deviceUID)] → bascule sur le réglage système"
                ))
                usedFallback = true
            }
        }

        var enqueued = 0
        for _ in 0..<3 {
            var buffer: AudioQueueBufferRef?
            let allocStatus = AudioQueueAllocateBuffer(q, 3_200, &buffer)
            guard allocStatus == noErr, let buffer else {
                DiagLog.write(L10n.t(
                    en: "AudioQueueAllocateBuffer ERROR: \(Self.formatStatus(allocStatus))",
                    de: "AudioQueueAllocateBuffer FEHLER: \(Self.formatStatus(allocStatus))",
                    fr: "AudioQueueAllocateBuffer ERREUR : \(Self.formatStatus(allocStatus))"
                ))
                continue
            }
            let enqueueStatus = AudioQueueEnqueueBuffer(q, buffer, 0, nil)
            if enqueueStatus == noErr {
                enqueued += 1
            } else {
                DiagLog.write(L10n.t(
                    en: "AudioQueueEnqueueBuffer ERROR: \(Self.formatStatus(enqueueStatus))",
                    de: "AudioQueueEnqueueBuffer FEHLER: \(Self.formatStatus(enqueueStatus))",
                    fr: "AudioQueueEnqueueBuffer ERREUR : \(Self.formatStatus(enqueueStatus))"
                ))
            }
        }
        guard enqueued > 0 else {
            AudioQueueDispose(q, true)
            if allowFallback && !usedFallback {
                DiagLog.write(L10n.t(
                    en: "AudioQueue: no buffers enqueued → falling back to system default",
                    de: "AudioQueue: keine Puffer eingereiht → Fallback auf Systemstandard",
                    fr: "AudioQueue : aucun tampon mis en file → bascule sur le réglage système"
                ))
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
                DiagLog.write(L10n.t(
                    en: "AudioQueueStart ERROR (\(Self.formatStatus(startStatus))) for [\(deviceUID)] → falling back to system default",
                    de: "AudioQueueStart FEHLER (\(Self.formatStatus(startStatus))) für [\(deviceUID)] → Fallback auf Systemstandard",
                    fr: "AudioQueueStart ERREUR (\(Self.formatStatus(startStatus))) pour [\(deviceUID)] → bascule sur le réglage système"
                ))
                try startInternal(deviceUID: "", allowFallback: false)
                return
            }
            DiagLog.write(L10n.t(
                en: "AudioQueueStart ERROR (\(Self.formatStatus(startStatus)))",
                de: "AudioQueueStart FEHLER (\(Self.formatStatus(startStatus)))",
                fr: "AudioQueueStart ERREUR (\(Self.formatStatus(startStatus)))"
            ))
            throw VoiceInputService.VoiceError.noMicrophone
        }

        let active = Self.readActiveDevice(queue: q, knownDevices: devices)
        let hwRate = Self.readDeviceSampleRate(queue: q)
        let hwChannels = Self.readDeviceChannels(queue: q)
        let queueFmt = Self.readStreamDescription(queue: q)
        actualSampleRate = (queueFmt.mSampleRate >= 8_000) ? Int(queueFmt.mSampleRate.rounded()) : 16_000
        activeDeviceDescription = active.description

        if !deviceUID.isEmpty && !usedFallback && active.uid != deviceUID {
            DiagLog.write(L10n.t(
                en: "AudioQueue WARNING: requested [\(deviceUID)], but active is \(active.description)",
                de: "AudioQueue WARNUNG: angefordert [\(deviceUID)], aktiv ist jedoch \(active.description)",
                fr: "AudioQueue AVERTISSEMENT : [\(deviceUID)] demandé, mais \(active.description) est actif"
            ))
        }
        let hwInfo = hwRate > 0 ? "\(Int(hwRate.rounded())) Hz / \(hwChannels) ch" : L10n.t(en: "unknown", de: "unbekannt", fr: "inconnu")
        DiagLog.write(L10n.t(
            en: "AudioQueue started · Device: \(active.description) · HW \(hwInfo) · Queue \(actualSampleRate) Hz / \(queueFmt.mChannelsPerFrame) ch / \(queueFmt.mBitsPerChannel)-bit",
            de: "AudioQueue gestartet · Gerät: \(active.description) · HW \(hwInfo) · Queue \(actualSampleRate) Hz / \(queueFmt.mChannelsPerFrame) ch / \(queueFmt.mBitsPerChannel)-bit",
            fr: "AudioQueue démarrée · Appareil : \(active.description) · Matériel \(hwInfo) · File \(actualSampleRate) Hz / \(queueFmt.mChannelsPerFrame) ch / \(queueFmt.mBitsPerChannel) bits"
        ))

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
            return (def.uid, L10n.t(
                en: "System Default → \(def.name) [\(def.uid)]",
                de: "Systemstandard → \(def.name) [\(def.uid)]",
                fr: "Réglage système → \(def.name) [\(def.uid)]"
            ))
        }
        return (nil, status == noErr
            ? L10n.t(en: "System Default", de: "Systemstandard", fr: "Réglage système")
            : L10n.t(en: "unknown (\(formatStatus(status)))", de: "unbekannt (\(formatStatus(status)))", fr: "inconnu (\(formatStatus(status)))"))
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

    static func makeWAVData(pcm: Data, sampleRate: Int) -> Data {
        var header = Data()
        func append<T: FixedWidthInteger>(_ value: T) { var v = value.littleEndian; header.append(Data(bytes: &v, count: MemoryLayout<T>.size)) }
        header.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + pcm.count))
        header.append(contentsOf: Array("WAVE".utf8)); header.append(contentsOf: Array("fmt ".utf8))
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1)); append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2)); append(UInt16(2)); append(UInt16(16))
        header.append(contentsOf: Array("data".utf8)); append(UInt32(pcm.count))
        return header + pcm
    }

    static func writeWAV(pcm: Data, sampleRate: Int, to url: URL) throws {
        try makeWAVData(pcm: pcm, sampleRate: sampleRate).write(to: url)
    }
}

// MARK: - Local whisper-server Manager (127.0.0.1 only)

/// Runs a local `whisper-server` child process on `127.0.0.1` so the Whisper model stays warm in RAM.
/// Automatically stops after 10 minutes of inactivity and terminates synchronously on app shutdown.
private actor WhisperServerManager {
    enum ServerError: LocalizedError {
        case portAllocationFailed
        case exitedDuringStartup(Int32)
        case startupTimeout
        case httpStatus(Int)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .portAllocationFailed:
                return L10n.t(
                    en: "No free local port available",
                    de: "Kein freier lokaler Port verfügbar",
                    fr: "Aucun port local libre disponible"
                )
            case .exitedDuringStartup(let code):
                return L10n.t(
                    en: "whisper-server exited during startup (code \(code))",
                    de: "whisper-server beim Start beendet (Code \(code))",
                    fr: "whisper-server s'est arrêté au démarrage (code \(code))"
                )
            case .startupTimeout:
                return L10n.t(
                    en: "whisper-server did not respond in time",
                    de: "whisper-server hat nicht rechtzeitig geantwortet",
                    fr: "whisper-server n'a pas répondu à temps"
                )
            case .httpStatus(let code):
                return L10n.t(
                    en: "whisper-server HTTP error \(code)",
                    de: "whisper-server HTTP-Fehler \(code)",
                    fr: "Erreur HTTP whisper-server \(code)"
                )
            case .invalidResponse:
                return L10n.t(
                    en: "Invalid response from whisper-server",
                    de: "Ungültige Antwort von whisper-server",
                    fr: "Réponse invalide de whisper-server"
                )
            }
        }
    }

    private struct RunningConfig: Equatable {
        let serverPath: String
        let modelPath: String
        let vadModelPath: String?
        let port: UInt16
    }

    private static let idleTimeout: Duration = .seconds(600) // 10 minutes
    private static let maxPortAttempts = 3

    private let processBox = LockedProcessBox(pidFileURL: VoiceInputService.serverPIDFileURL)
    private var runningConfig: RunningConfig?
    private var activity = WhisperServerActivityTracker()
    private var idleTask: Task<Void, Never>?
    private var startupTask: Task<UInt16, Error>?
    private var startupTargetConfig: (serverPath: String, modelPath: String, vadModelPath: String?)?
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:] // Never proxy 127.0.0.1
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 90
        self.session = URLSession(configuration: config)
    }

    deinit {
        idleTask?.cancel()
        startupTask?.cancel()
        processBox.terminateIfRunning()
    }

    /// Synchronously terminates the running server process (safe from `applicationWillTerminate`).
    @discardableResult
    nonisolated func terminateImmediately() -> Bool {
        processBox.terminateIfRunning()
    }

    func transcribe(
        wavData: Data,
        serverPath: String,
        modelPath: String,
        vadModelPath: String?,
        language: String,
        prompt: String
    ) async throws -> String {
        idleTask?.cancel()
        idleTask = nil
        activity.beginRequest()
        defer {
            let result = activity.endRequest()
            if result.shouldArmIdle && processBox.isRunning {
                armIdleTimer(expectedToken: result.token)
            }
        }

        let port = try await ensureRunning(
            serverPath: serverPath,
            modelPath: modelPath,
            vadModelPath: vadModelPath
        )

        let boundary = "DualSenseMac-\(UUID().uuidString)"
        let body = WhisperHTTPProtocol.buildMultipartBody(
            wavData: wavData,
            language: language,
            prompt: prompt,
            boundary: boundary
        )

        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/inference")!)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        request.timeoutInterval = 60

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ServerError.invalidResponse
            }
            guard http.statusCode == 200 else {
                throw ServerError.httpStatus(http.statusCode)
            }
            return try WhisperHTTPProtocol.parseInferenceResponse(data)
        } catch {
            // Reset unhealthy server so the next attempt can start cleanly (and caller falls back to whisper-cli).
            stopRunningProcess(reason: L10n.t(en: "request error", de: "Fehler bei Anfrage", fr: "erreur de requête"))
            throw error
        }
    }

    private func ensureRunning(
        serverPath: String,
        modelPath: String,
        vadModelPath: String?
    ) async throws -> UInt16 {
        guard VoiceInputService.isReadableNonEmptyFile(modelPath) else {
            stopRunningProcess(reason: L10n.t(en: "model missing", de: "Modell fehlt", fr: "modèle manquant"))
            throw VoiceInputService.VoiceError.noModel
        }

        if let current = runningConfig,
           current.serverPath == serverPath,
           current.modelPath == modelPath,
           current.vadModelPath == vadModelPath,
           processBox.isRunning {
            return current.port
        }

        // Coalesce concurrent startup calls targeting the same configuration so we never spawn two servers.
        if let existingStartup = startupTask,
           let target = startupTargetConfig,
           target.serverPath == serverPath,
           target.modelPath == modelPath,
           target.vadModelPath == vadModelPath {
            return try await existingStartup.value
        }

        startupTask?.cancel()
        startupTask = nil
        startupTargetConfig = (serverPath, modelPath, vadModelPath)

        let task = Task<UInt16, Error> {
            try await self.startServerWithPortRetry(
                serverPath: serverPath,
                modelPath: modelPath,
                vadModelPath: vadModelPath
            )
        }
        startupTask = task
        defer {
            startupTask = nil
            startupTargetConfig = nil
        }
        return try await task.value
    }

    private func startServerWithPortRetry(
        serverPath: String,
        modelPath: String,
        vadModelPath: String?
    ) async throws -> UInt16 {
        let startGeneration = processBox.currentStopGeneration
        var lastError: Error = ServerError.portAllocationFailed
        for attempt in 1...Self.maxPortAttempts {
            guard !Task.isCancelled, processBox.currentStopGeneration == startGeneration else {
                throw CancellationError()
            }
            stopRunningProcess(
                reason: attempt == 1
                    ? L10n.t(en: "restart", de: "Neustart", fr: "redémarrage")
                    : L10n.t(en: "port collision retry \(attempt)", de: "Port-Kollision Retry \(attempt)", fr: "collision de port, essai \(attempt)"),
                bumpStopGeneration: false
            )

            guard VoiceInputService.isReadableNonEmptyFile(modelPath) else {
                throw VoiceInputService.VoiceError.noModel
            }
            guard let port = LocalPortFinder.findFreeLoopbackPort() else {
                throw ServerError.portAllocationFailed
            }
            guard !Task.isCancelled, processBox.currentStopGeneration == startGeneration else {
                throw CancellationError()
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: serverPath)
            process.arguments = WhisperCommandBuilder.serverArguments(
                modelPath: modelPath,
                port: port,
                vadModelPath: vadModelPath
            )
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            let box = processBox
            process.terminationHandler = { p in
                box.clearIfMatches(p)
            }

            try process.run()
            let record = WhisperServerPIDRecord(
                pid: process.processIdentifier,
                port: port,
                modelPath: modelPath,
                serverPath: serverPath,
                startedAt: Date().timeIntervalSince1970
            )
            guard processBox.set(process, record: record, expectedGeneration: startGeneration) else {
                runningConfig = nil
                throw CancellationError()
            }
            activity.invalidateIdleTimers()
            runningConfig = RunningConfig(serverPath: serverPath, modelPath: modelPath, vadModelPath: vadModelPath, port: port)

            let healthURL = URL(string: "http://127.0.0.1:\(port)/health")!
            let deadline = ContinuousClock.now + .seconds(25)
            var exitedCode: Int32?
            while ContinuousClock.now < deadline {
                if Task.isCancelled || processBox.currentStopGeneration != startGeneration {
                    stopRunningProcess(reason: L10n.t(en: "startup cancelled", de: "Start abgebrochen", fr: "démarrage annulé"), bumpStopGeneration: false)
                    throw CancellationError()
                }
                if !process.isRunning {
                    exitedCode = process.terminationStatus
                    break
                }
                var req = URLRequest(url: healthURL)
                req.httpMethod = "GET"
                req.timeoutInterval = 1.5
                if let (_, resp) = try? await session.data(for: req),
                   let http = resp as? HTTPURLResponse,
                   http.statusCode == 200 {
                    if processBox.currentStopGeneration != startGeneration {
                        stopRunningProcess(reason: L10n.t(en: "startup cancelled", de: "Start abgebrochen", fr: "démarrage annulé"), bumpStopGeneration: false)
                        throw CancellationError()
                    }
                    DiagLog.write(L10n.t(
                        en: "whisper-server started on 127.0.0.1:\(port) (PID \(record.pid)) · Model: \((modelPath as NSString).lastPathComponent)",
                        de: "whisper-server gestartet auf 127.0.0.1:\(port) (PID \(record.pid)) · Modell: \((modelPath as NSString).lastPathComponent)",
                        fr: "whisper-server démarré sur 127.0.0.1:\(port) (PID \(record.pid)) · Modèle : \((modelPath as NSString).lastPathComponent)"
                    ))
                    return port
                }
                try? await Task.sleep(for: .milliseconds(150))
            }

            if let code = exitedCode {
                stopRunningProcess(
                    reason: L10n.t(
                        en: "exited early (code \(code))",
                        de: "vorzeitig beendet (Code \(code))",
                        fr: "arrêt prématuré (code \(code))"
                    ),
                    bumpStopGeneration: false
                )
                if processBox.currentStopGeneration != startGeneration {
                    throw CancellationError()
                }
                lastError = ServerError.exitedDuringStartup(code)
                // Only retry on another ephemeral port if not explicitly stopped and the model is still readable.
                if WhisperServerStartupPolicy.shouldRetryAfterExit(
                    attempt: attempt,
                    maxAttempts: Self.maxPortAttempts,
                    startedAtGeneration: startGeneration,
                    currentGeneration: processBox.currentStopGeneration,
                    modelReadable: VoiceInputService.isReadableNonEmptyFile(modelPath)
                ) {
                    DiagLog.write(L10n.t(
                        en: "whisper-server startup attempt \(attempt) on port \(port) failed (code \(code)) → trying new port",
                        de: "whisper-server Startversuch \(attempt) auf Port \(port) fehlgeschlagen (Code \(code)) → neuer Port",
                        fr: "Tentative de démarrage \(attempt) de whisper-server sur le port \(port) échouée (code \(code)) → nouveau port"
                    ))
                    continue
                }
                throw lastError
            }

            stopRunningProcess(reason: L10n.t(en: "startup timeout", de: "Start-Timeout", fr: "délai de démarrage dépassé"), bumpStopGeneration: false)
            throw ServerError.startupTimeout
        }
        throw lastError
    }

    private func armIdleTimer(expectedToken: UInt64) {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            try? await Task.sleep(for: Self.idleTimeout)
            guard !Task.isCancelled, let self else { return }
            await self.stopIfIdle(
                expectedToken: expectedToken,
                reason: L10n.t(
                    en: "10 min idle (RAM freed)",
                    de: "10 Min. Inaktivität (RAM freigegeben)",
                    fr: "10 min d'inactivité (RAM libérée)"
                )
            )
        }
    }

    private func stopIfIdle(expectedToken: UInt64, reason: String) {
        guard activity.shouldStopForIdle(token: expectedToken) else { return }
        stopRunningProcess(reason: reason)
    }

    private func stopRunningProcess(reason: String, bumpStopGeneration: Bool = true) {
        idleTask?.cancel()
        idleTask = nil
        activity.invalidateIdleTimers()
        let hadProcess = processBox.terminateIfRunning(bumpStopGeneration: bumpStopGeneration)
        if hadProcess {
            DiagLog.write(L10n.t(
                en: "whisper-server stopped (\(reason))",
                de: "whisper-server beendet (\(reason))",
                fr: "whisper-server arrêté (\(reason))"
            ))
        }
        runningConfig = nil
    }
}

private final class LockedProcessBox: @unchecked Sendable {
    private let lock = NSLock()
    private let pidFileURL: URL
    private var process: Process?
    private var trackedPID: Int32 = 0
    private var stopGeneration: UInt64 = 0

    init(pidFileURL: URL) {
        self.pidFileURL = pidFileURL
    }

    var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return process?.isRunning ?? false
    }

    var currentStopGeneration: UInt64 {
        lock.lock(); defer { lock.unlock() }
        return stopGeneration
    }

    @discardableResult
    func set(_ newProcess: Process, record: WhisperServerPIDRecord, expectedGeneration: UInt64) -> Bool {
        lock.lock()
        guard stopGeneration == expectedGeneration else {
            lock.unlock()
            if newProcess.isRunning {
                newProcess.terminate()
            }
            return false
        }
        let old = process
        process = newProcess
        trackedPID = record.pid
        lock.unlock()
        try? record.save(to: pidFileURL)
        if let old, old.isRunning {
            old.terminate()
        }
        return true
    }

    func clearIfMatches(_ finished: Process) {
        var shouldRemovePIDFile = false
        lock.lock()
        if process === finished {
            process = nil
            trackedPID = 0
            shouldRemovePIDFile = true
        }
        lock.unlock()
        if shouldRemovePIDFile {
            try? FileManager.default.removeItem(at: pidFileURL)
        }
    }

    @discardableResult
    func terminateIfRunning(bumpStopGeneration: Bool = true) -> Bool {
        lock.lock()
        if bumpStopGeneration {
            stopGeneration &+= 1
        }
        let current = process
        let hadPID = trackedPID > 0
        process = nil
        trackedPID = 0
        lock.unlock()
        if hadPID {
            try? FileManager.default.removeItem(at: pidFileURL)
        }
        guard let current else { return false }
        let wasRunning = current.isRunning
        if wasRunning {
            current.terminate()
        }
        return wasRunning
    }
}

private enum LocalPortFinder {
    /// Binds an ephemeral IPv4 socket on `127.0.0.1:0` to obtain a free port from macOS, then closes it.
    static func findFreeLoopbackPort() -> UInt16? {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: UInt32(INADDR_LOOPBACK).bigEndian)

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else { return nil }

        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &bound) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.getsockname(fd, sa, &len)
            }
        }
        guard nameResult == 0 else { return nil }
        let port = UInt16(bigEndian: bound.sin_port)
        return port > 0 ? port : nil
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
