import Foundation

// MARK: - Push-to-Talk & Toggle Policy

/// Pure push-to-talk / toggle rules for `.voiceInput` buttons (tested independently of macOS hardware).
public enum VoicePushToTalkPolicy {
    /// Releases at or after this duration stop & transcribe; shorter taps toggle continuous recording.
    public static let holdToStopThreshold: TimeInterval = 0.4

    /// Buttons with `.voiceInput` as `tap` must always start immediately on press, even if a `hold` action
    /// is also configured in an older saved settings file (such as the legacy `.mute` default).
    public static func shouldStartImmediatelyOnPress(binding: ButtonBinding) -> Bool {
        binding.hold == .none || binding.tap == .voiceInput
    }

    /// Hold detection must not hijack a button that is already running a momentary action or `.voiceInput`.
    public static func shouldTriggerHold(binding: ButtonBinding, hasActiveMomentary: Bool) -> Bool {
        binding.hold != .none && binding.tap != .voiceInput && !hasActiveMomentary
    }
}

/// Tracks press/release state for push-to-talk (hold >= 0.4 s) vs. toggle (short tap < 0.4 s) across any button.
public struct VoiceTriggerMachine: Equatable, Sendable {
    public enum PressAction: Equatable, Sendable {
        case startRecording
        case stopRecording
        case ignore
    }

    public enum ReleaseAction: Equatable, Sendable {
        case stopRecording(held: TimeInterval)
        case keepRecordingToggle(held: TimeInterval)
        case ignore
    }

    public private(set) var activePressButton: ControllerButton?
    public private(set) var pressedAt: TimeInterval = 0

    public init() {}

    public mutating func handlePress(
        button: ControllerButton?,
        isRecording: Bool,
        isBusy: Bool,
        now: TimeInterval
    ) -> PressAction {
        if isBusy {
            activePressButton = nil
            return .ignore
        }
        if isRecording {
            activePressButton = nil
            return .stopRecording
        }
        activePressButton = button
        pressedAt = now
        return .startRecording
    }

    public mutating func handleRelease(
        button: ControllerButton,
        now: TimeInterval,
        holdThreshold: TimeInterval = VoicePushToTalkPolicy.holdToStopThreshold
    ) -> ReleaseAction {
        guard activePressButton == button else { return .ignore }
        activePressButton = nil
        let held = max(0, now - pressedAt)
        if held >= holdThreshold {
            return .stopRecording(held: held)
        }
        return .keepRecordingToggle(held: held)
    }

    public mutating func reset() {
        activePressButton = nil
    }
}

// MARK: - Voice PCM DSP (Peak & Gain Normalization)

/// Pure 16-bit signed little-endian PCM helpers for speech input silence gating and gain normalization.
public enum VoiceAudioDSP {
    public struct NormalizationResult: Equatable, Sendable {
        public let pcm: Data
        public let sampleCount: Int
        public let rawPeak: Float
        public let gain: Float
    }

    /// Returns the normalized peak sample amplitude in `0...1` for signed 16-bit little-endian PCM.
    public static func peakAmplitude(int16PCM data: Data) -> Float {
        let count = data.count / 2
        guard count > 0 else { return 0 }
        var maxAbs: Int32 = 0
        data.withUnsafeBytes { raw in
            for i in 0..<count {
                let sample = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))
                let absVal = abs(Int32(sample))
                if absVal > maxAbs { maxAbs = absVal }
            }
        }
        return Float(maxAbs) / 32768.0
    }

    /// Applies the silence gate against the raw (pre-normalization) peak RMS and minimum duration.
    public static func shouldAcceptRecording(
        duration: TimeInterval,
        rawPeakRMS: Float,
        minDuration: TimeInterval = 0.35,
        silenceThreshold: Float = 0.0015
    ) -> Bool {
        duration > minDuration && rawPeakRMS >= silenceThreshold
    }

    /// Amplifies quiet Int16 little-endian PCM so its peak approaches `targetPeak` (default 0.5),
    /// capped at `maxGain` (default 20×). Already-loud signals (>= `targetPeak`) are returned unchanged.
    public static func normalizeInt16PCM(
        _ data: Data,
        targetPeak: Float = 0.5,
        maxGain: Float = 20.0
    ) -> NormalizationResult {
        let count = data.count / 2
        guard count > 0 else {
            return NormalizationResult(pcm: data, sampleCount: 0, rawPeak: 0, gain: 1.0)
        }
        let rawPeak = peakAmplitude(int16PCM: data)
        guard rawPeak > 0, targetPeak > 0, maxGain > 1.0, rawPeak < targetPeak else {
            return NormalizationResult(pcm: data, sampleCount: count, rawPeak: rawPeak, gain: 1.0)
        }
        let gain = min(maxGain, targetPeak / rawPeak)
        guard gain > 1.001 else {
            return NormalizationResult(pcm: data, sampleCount: count, rawPeak: rawPeak, gain: 1.0)
        }

        var output = Data(count: count * 2)
        data.withUnsafeBytes { src in
            output.withUnsafeMutableBytes { dst in
                for i in 0..<count {
                    let offset = i * 2
                    let sample = Int16(littleEndian: src.loadUnaligned(fromByteOffset: offset, as: Int16.self))
                    let scaled = (Float(sample) * gain).rounded()
                    let clamped = Int16(max(Float(Int16.min), min(Float(Int16.max), scaled)))
                    var le = clamped.littleEndian
                    withUnsafeBytes(of: &le) { bytes in
                        dst[offset] = bytes[0]
                        dst[offset + 1] = bytes[1]
                    }
                }
            }
        }
        return NormalizationResult(pcm: output, sampleCount: count, rawPeak: rawPeak, gain: gain)
    }

    // MARK: - Frame-Based Speech / Silence Detection

    public struct SpeechActivityAnalysis: Equatable, Sendable {
        public let totalFrames: Int
        public let speechFrames: Int
        public let frameDuration: TimeInterval
        public let noiseFloorRMS: Float
        public let speechThresholdRMS: Float
        public let peakFrameRMS: Float
        public let hasSpeech: Bool

        public var totalDuration: TimeInterval {
            Double(totalFrames) * frameDuration
        }

        public var speechDuration: TimeInterval {
            Double(speechFrames) * frameDuration
        }
    }

    /// Detects whether signed 16-bit little-endian mono PCM contains actual speech before normalization/Whisper.
    /// Computes RMS per 20 ms frame, estimates the noise floor via the 20th percentile, and counts frames that
    /// clearly exceed both the noise floor (`noiseFloorRMS * noiseFloorMultiplier`) and `minAbsoluteRMS`.
    /// Only accepts the recording when enough speech frames (default >= 250 ms) are present.
    public static func analyzeSpeechActivity(
        int16PCM data: Data,
        sampleRate: Int = 16_000,
        frameDurationMS: Int = 20,
        noiseFloorPercentile: Double = 0.20,
        noiseFloorMultiplier: Float = 2.5,
        minAbsoluteRMS: Float = 0.005,
        minSpeechDuration: TimeInterval = 0.25,
        clearlyLoudRMS: Float = 0.03
    ) -> SpeechActivityAnalysis {
        guard sampleRate > 0, frameDurationMS > 0 else {
            return SpeechActivityAnalysis(
                totalFrames: 0,
                speechFrames: 0,
                frameDuration: 0,
                noiseFloorRMS: 0,
                speechThresholdRMS: minAbsoluteRMS,
                peakFrameRMS: 0,
                hasSpeech: false
            )
        }
        let frameSize = max(1, (sampleRate * frameDurationMS) / 1000)
        let frameDuration = Double(frameSize) / Double(sampleRate)
        let totalSamples = data.count / 2
        let totalFrames = totalSamples / frameSize
        guard totalFrames > 0 else {
            return SpeechActivityAnalysis(
                totalFrames: 0,
                speechFrames: 0,
                frameDuration: frameDuration,
                noiseFloorRMS: 0,
                speechThresholdRMS: minAbsoluteRMS,
                peakFrameRMS: 0,
                hasSpeech: false
            )
        }

        var frameRMS = [Float]()
        frameRMS.reserveCapacity(totalFrames)
        var peakFrameRMS: Float = 0

        data.withUnsafeBytes { raw in
            for frame in 0..<totalFrames {
                let baseSample = frame * frameSize
                var sumSq: Double = 0
                for s in 0..<frameSize {
                    let sample = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: (baseSample + s) * 2, as: Int16.self))
                    let norm = Double(sample) / 32768.0
                    sumSq += norm * norm
                }
                let rms = Float((sumSq / Double(frameSize)).squareRoot())
                frameRMS.append(rms)
                if rms > peakFrameRMS { peakFrameRMS = rms }
            }
        }

        let sorted = frameRMS.sorted()
        let clampedPercentile = max(0.0, min(1.0, noiseFloorPercentile))
        let pctIndex = Int((Double(sorted.count - 1) * clampedPercentile).rounded(.down))
        let noiseFloorRMS = sorted[pctIndex]
        // Continuous speech without pauses lifts the 20 % percentile into the speech range – frames that are
        // clearly loud in absolute terms therefore always count as speech.
        let speechThresholdRMS = min(max(minAbsoluteRMS, noiseFloorRMS * max(1.0, noiseFloorMultiplier)), max(clearlyLoudRMS, minAbsoluteRMS))

        var speechFrames = 0
        for rms in frameRMS where rms > speechThresholdRMS {
            speechFrames += 1
        }
        let speechDuration = Double(speechFrames) * frameDuration
        let hasSpeech = speechDuration + 1e-9 >= minSpeechDuration

        return SpeechActivityAnalysis(
            totalFrames: totalFrames,
            speechFrames: speechFrames,
            frameDuration: frameDuration,
            noiseFloorRMS: noiseFloorRMS,
            speechThresholdRMS: speechThresholdRMS,
            peakFrameRMS: peakFrameRMS,
            hasSpeech: hasSpeech
        )
    }
}

// MARK: - Whisper Transcript Hallucination Filter

/// Cleans Whisper output and filters known silence hallucinations, subtitle boilerplate, and punctuation/number-only artifacts.
public enum VoiceTranscriptFilter {
    /// Non-speech tags enclosed in `[...]`, `(...)`, or `*...*` (case-insensitive).
    private static let inlineTagPatterns: [String] = [
        #"\[(?:\s*(?:blank_audio|silence|stille|musik|music|applaus|applause|lachen|laughter|inaudible|unverständlich|geräusch|rauschen|sound|no_speech)\s*)\]"#,
        #"\((?:\s*(?:blank_audio|silence|stille|musik|music|applaus|applause|lachen|laughter|inaudible|unverständlich|geräusch|rauschen|sound|no_speech)\s*)\)"#,
        #"\*(?:\s*(?:musik|music|applaus|applause|lachen|laughter|stille|silence)\s*)\*"#,
        #"[♪♫]+"#
    ]

    /// Classic Whisper silence hallucinations when they form the entire transcript (lowercased, punctuation-stripped).
    private static let exactHallucinations: Set<String> = [
        // German
        "vielen dank",
        "danke",
        "danke schön",
        "dankeschön",
        "vielen dank für ihre aufmerksamkeit",
        "danke für ihre aufmerksamkeit",
        "vielen dank fürs zuschauen",
        "danke fürs zuschauen",
        "vielen dank für's zuschauen",
        "danke für's zuschauen",
        "vielen dank für das zuschauen",
        "vielen dank fürs zuhören",
        "danke fürs zuhören",
        "tschüss",
        "bis zum nächsten mal",
        "untertitel",
        "untertitelung",
        "musik",
        "stille",
        "applaus",
        "copyright",
        "amara.org",
        "amara org",
        "abonniert meinen kanal",
        "abonnieren sie meinen kanal",
        // English
        "thank you",
        "thank you very much",
        "thank you so much",
        "thanks",
        "thanks for watching",
        "thank you for watching",
        "thanks for listening",
        "thank you for listening",
        "you",
        "bye",
        "bye bye",
        "see you next time",
        "music",
        "silence",
        "applause",
        "subtitles",
        "subtitling",
        "please subscribe",
        "subscribe to my channel",
        "like and subscribe",
        // French
        "merci",
        "merci beaucoup",
        "merci d'avoir regardé",
        "merci de votre attention",
        "sous-titres",
        "sous-titrage",
        "musique",
        "applaudissements",
        "au revoir",
        "à bientôt",
        "abonnez-vous"
    ]

    /// Boilerplate substrings that Whisper emits from German/English broadcast & YouTube subtitle corpora.
    private static let boilerplateSubstrings: [String] = [
        "untertitel im auftrag",
        "untertitelung des zdf",
        "untertitelung:",
        "untertitel der amara.org",
        "untertitel von amara.org",
        "amara.org",
        "subtitles by the amara",
        "subtitles by amara",
        "subtitled by",
        "captioned by",
        "closed captions",
        "vielen dank fürs zuschauen",
        "danke fürs zuschauen",
        "vielen dank für's zuschauen",
        "danke für's zuschauen",
        "thanks for watching",
        "thank you for watching"
    ]

    /// Broadcaster / copyright boilerplate prefixes (e.g. "Copyright WDR 2020", "Untertitelung BR 2021").
    private static let boilerplatePrefixPatterns: [String] = [
        #"^copyright\b"#,
        #"^©\s*"#,
        #"^untertitelung\b"#,
        #"^untertitel\s*[:\-–]"#,
        #"^subtitles?\s*[:\-–]"#,
        #"^(?:swr|wdr|zdf|ard|ndr|mdr|rbb|br|hr|orf|srf|arte)\s+\d{4}\b"#
    ]

    /// Cleans whitespace/tags and returns `""` if the transcript is a likely hallucination or has no letters.
    public static func clean(_ raw: String) -> String {
        var text = raw
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        for pattern in inlineTagPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(text.startIndex..., in: text)
                text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: " ")
            }
        }

        text = collapseSpaces(text)
        guard !text.isEmpty else { return "" }

        // Discard transcripts containing only digits, punctuation, symbols, or whitespace (e.g. ", 2020", "1.", "...").
        let hasLetter = text.unicodeScalars.contains { CharacterSet.letters.contains($0) }
        guard hasLetter else { return "" }

        let trimChars = CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines).union(.symbols)
        let bare = collapseSpaces(text.lowercased().trimmingCharacters(in: trimChars))
        guard !bare.isEmpty else { return "" }

        if exactHallucinations.contains(bare) {
            return ""
        }

        let lowered = text.lowercased()
        for phrase in boilerplateSubstrings where lowered.contains(phrase) {
            return ""
        }

        let wordCount = bare.split(whereSeparator: \.isWhitespace).count
        if wordCount <= 8 {
            for candidate in [lowered, bare] {
                for pattern in boilerplatePrefixPatterns {
                    if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                        let range = NSRange(candidate.startIndex..., in: candidate)
                        if regex.firstMatch(in: candidate, options: [], range: range) != nil {
                            return ""
                        }
                    }
                }
            }
        }

        return text
    }

    private static func collapseSpaces(_ s: String) -> String {
        var result = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while result.contains("  ") {
            result = result.replacingOccurrences(of: "  ", with: " ")
        }
        return result
    }
}

// MARK: - Whisper CLI / Server Arguments & HTTP Helpers

public enum WhisperCommandBuilder {
    /// Slightly stricter than whisper.cpp's 0.60 default so silence/noise segments are rejected earlier.
    public static let defaultNoSpeechThreshold = "0.50"

    /// Builds `whisper-cli` arguments including `--suppress-nst`, `--no-speech-thold`, and optional Silero VAD.
    public static func cliArguments(
        modelPath: String,
        wavPath: String,
        language: String,
        prompt: String,
        vadModelPath: String? = nil,
        threads: Int = 8,
        noSpeechThreshold: String = defaultNoSpeechThreshold
    ) -> [String] {
        var args = [
            "-m", modelPath,
            "-f", wavPath,
            "-l", language,
            "-nt",
            "-np",
            "-t", String(max(1, threads)),
            "--suppress-nst",
            "--no-speech-thold", noSpeechThreshold
        ]
        if let vad = vadModelPath, !vad.isEmpty {
            args += ["--vad", "--vad-model", vad]
        }
        if !prompt.isEmpty {
            args += ["--prompt", prompt]
        }
        return args
    }

    /// Builds `whisper-server` arguments bound strictly to `127.0.0.1`.
    public static func serverArguments(
        modelPath: String,
        port: UInt16,
        vadModelPath: String? = nil,
        threads: Int = 8,
        noSpeechThreshold: String = defaultNoSpeechThreshold
    ) -> [String] {
        var args = [
            "-m", modelPath,
            "--host", "127.0.0.1",
            "--port", String(port),
            "-t", String(max(1, threads)),
            "-nt",
            "--suppress-nst",
            "--no-speech-thold", noSpeechThreshold
        ]
        if let vad = vadModelPath, !vad.isEmpty {
            args += ["--vad", "--vad-model", vad]
        }
        return args
    }
}

public enum WhisperHTTPProtocol {
    public enum ParseError: Error, Equatable, Sendable {
        case invalidJSON
        case serverError(String)
        case missingTextField
    }

    private struct InferenceResponse: Decodable {
        let text: String?
        let error: String?
    }

    /// Encodes a `multipart/form-data` body for `whisper-server`'s `POST /inference` endpoint.
    public static func buildMultipartBody(
        wavData: Data,
        fileName: String = "audio.wav",
        language: String,
        prompt: String,
        responseFormat: String = "json",
        boundary: String
    ) -> Data {
        var body = Data()
        func append(_ string: String) {
            body.append(Data(string.utf8))
        }
        func appendField(name: String, value: String) {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
            append("\(value)\r\n")
        }

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n")
        append("Content-Type: audio/wav\r\n\r\n")
        body.append(wavData)
        append("\r\n")

        if !language.isEmpty {
            appendField(name: "language", value: language)
        }
        appendField(name: "response_format", value: responseFormat)
        if !prompt.isEmpty {
            appendField(name: "prompt", value: prompt)
        }
        append("--\(boundary)--\r\n")
        return body
    }

    /// Extracts the `text` field from `whisper-server`'s JSON response.
    public static func parseInferenceResponse(_ data: Data) throws -> String {
        guard let decoded = try? JSONDecoder().decode(InferenceResponse.self, from: data) else {
            throw ParseError.invalidJSON
        }
        if let err = decoded.error, !err.isEmpty {
            throw ParseError.serverError(err)
        }
        guard let text = decoded.text else {
            throw ParseError.missingTextField
        }
        return text
    }
}

// MARK: - Whisper Server PID Tracking, Orphan Guard, Idle Activity & Temp WAV Cleanup

/// Metadata persisted to `~/Library/Application Support/DualSenseMac/whisper-server.pid.json`
/// so orphaned `whisper-server` processes left behind after a crash can be safely identified and stopped on next launch.
public struct WhisperServerPIDRecord: Codable, Equatable, Sendable {
    public let pid: Int32
    public let port: UInt16
    public let modelPath: String
    public let serverPath: String
    public let startedAt: TimeInterval

    public init(
        pid: Int32,
        port: UInt16,
        modelPath: String,
        serverPath: String,
        startedAt: TimeInterval
    ) {
        self.pid = pid
        self.port = port
        self.modelPath = modelPath
        self.serverPath = serverPath
        self.startedAt = startedAt
    }

    public static func load(from url: URL) -> WhisperServerPIDRecord? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WhisperServerPIDRecord.self, from: data)
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: url, options: .atomic)
    }
}

/// Verifies that a live PID still belongs to our own `whisper-server` instance (same port + model + loopback host)
/// before sending SIGTERM/SIGKILL, so PID reuse can never terminate an unrelated process.
public enum WhisperServerOrphanGuard {
    public static func matchesOwnedServer(
        record: WhisperServerPIDRecord,
        commandLineArguments args: [String],
        currentPID: Int32
    ) -> Bool {
        guard record.pid > 1,
              record.pid != currentPID,
              record.port > 0,
              !record.modelPath.isEmpty,
              let executable = args.first,
              !executable.isEmpty else {
            return false
        }

        let exeName = (executable as NSString).lastPathComponent.lowercased()
        guard exeName == "whisper-server" else {
            return false
        }

        func valueAfter(_ flags: [String]) -> String? {
            for idx in 0..<args.count {
                if flags.contains(args[idx]), idx + 1 < args.count {
                    return args[idx + 1]
                }
            }
            return nil
        }

        guard valueAfter(["--host"]) == "127.0.0.1",
              valueAfter(["--port"]) == String(record.port),
              valueAfter(["-m", "--model"]) == record.modelPath else {
            return false
        }
        return true
    }
}

/// Race-free tracker for active `whisper-server` HTTP requests vs. delayed idle shutdowns.
public struct WhisperServerActivityTracker: Equatable, Sendable {
    public private(set) var inFlightRequests: Int = 0
    public private(set) var activityToken: UInt64 = 0

    public init() {}

    @discardableResult
    public mutating func beginRequest() -> UInt64 {
        inFlightRequests += 1
        activityToken &+= 1
        return activityToken
    }

    public mutating func endRequest() -> (shouldArmIdle: Bool, token: UInt64) {
        if inFlightRequests > 0 {
            inFlightRequests -= 1
        }
        return (inFlightRequests == 0, activityToken)
    }

    public mutating func invalidateIdleTimers() {
        activityToken &+= 1
    }

    public func shouldStopForIdle(token: UInt64) -> Bool {
        inFlightRequests == 0 && activityToken == token
    }
}

/// Pure retry guard for `whisper-server` startup so an explicit stop/model-switch never triggers a port-retry respawn.
public enum WhisperServerStartupPolicy {
    public static func shouldRetryAfterExit(
        attempt: Int,
        maxAttempts: Int,
        startedAtGeneration: UInt64,
        currentGeneration: UInt64,
        modelReadable: Bool
    ) -> Bool {
        startedAtGeneration == currentGeneration
            && attempt < maxAttempts
            && modelReadable
    }
}

/// Strictly scoped cleanup policy for temporary WAV recordings created by DualSenseMac (`dsm-voice-*.wav`, `dsm-selftest-*.wav`).
public enum TempAudioCleanupPolicy {
    public static let defaultMaxAge: TimeInterval = 3600

    public static func isManagedTempAudioFile(_ fileName: String) -> Bool {
        guard !fileName.contains("/"), !fileName.contains(".."), fileName.hasSuffix(".wav") else {
            return false
        }
        let prefixes = ["dsm-voice-", "dsm-selftest-"]
        for prefix in prefixes where fileName.hasPrefix(prefix) {
            return fileName.count > prefix.count + 4 // at least 1 char before ".wav"
        }
        return false
    }

    public static func shouldDelete(
        fileName: String,
        isRegularFile: Bool,
        modificationDate: Date,
        now: Date,
        maxAge: TimeInterval = defaultMaxAge
    ) -> Bool {
        guard isRegularFile, isManagedTempAudioFile(fileName) else { return false }
        return now.timeIntervalSince(modificationDate) > maxAge
    }
}

/// Parses macOS `sysctl([CTL_KERN, KERN_PROCARGS2, pid])` buffers into `argv` without spawning `/bin/ps`.
public enum ProcArgsParser {
    /// Extracts `[argv0, argv1, ...]` from a `KERN_PROCARGS2` buffer.
    public static func parseKERNProcArgs2(_ data: Data) -> [String]? {
        guard data.count >= 4 else { return nil }
        let argc = data.withUnsafeBytes { raw -> Int32 in
            Int32(littleEndian: raw.loadUnaligned(fromByteOffset: 0, as: Int32.self))
        }
        guard argc >= 1, argc <= 4096 else { return nil }

        let bytes = [UInt8](data)
        var i = 4
        // 1. Skip exec_path up to its terminating NUL
        while i < bytes.count && bytes[i] != 0 {
            i += 1
        }
        // 2. Skip NUL padding between exec_path and argv[0]
        while i < bytes.count && bytes[i] == 0 {
            i += 1
        }
        guard i < bytes.count else { return nil }

        var args: [String] = []
        args.reserveCapacity(Int(argc))
        for _ in 0..<Int(argc) {
            guard i < bytes.count else { break }
            let start = i
            while i < bytes.count && bytes[i] != 0 {
                i += 1
            }
            let slice = bytes[start..<i]
            args.append(String(decoding: slice, as: UTF8.self))
            if i < bytes.count {
                i += 1 // consume terminating NUL
            }
        }
        return args.isEmpty ? nil : args
    }
}
