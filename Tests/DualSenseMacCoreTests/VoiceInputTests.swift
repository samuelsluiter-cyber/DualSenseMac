import Foundation
import Testing
@testable import DualSenseMacCore

@Suite("Spracheingabe: VAD, Halluzinations-Filter, Whisper-CLI/Server & Schnellmodus")
struct VoiceInputTests {

    // MARK: - PCM Test Helpers

    private static let sampleRate = 16_000

    private static func encodePCM(_ samples: [Int16]) -> Data {
        var data = Data(capacity: samples.count * 2)
        for sample in samples {
            var le = sample.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        return data
    }

    /// Deterministic LCG pseudo-random stationary noise (uniform in `[-amplitude, +amplitude]`).
    private static func makeNoiseSamples(count: Int, peakAmplitude: Double, seed: UInt64 = 0x1234_5678) -> [Int16] {
        var state = seed
        var samples = [Int16]()
        samples.reserveCapacity(count)
        let scale = max(0, min(1, peakAmplitude)) * 32767.0
        for _ in 0..<count {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let u = Double((state >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) // 0...1
            let v = (u * 2.0 - 1.0) * scale
            samples.append(Int16(max(Double(Int16.min), min(Double(Int16.max), v.rounded()))))
        }
        return samples
    }

    private static func addSineBurst(
        to samples: inout [Int16],
        startMS: Int,
        durationMS: Int,
        frequencyHz: Double = 320,
        amplitude: Double
    ) {
        let start = max(0, (sampleRate * startMS) / 1000)
        let length = max(0, (sampleRate * durationMS) / 1000)
        let end = min(samples.count, start + length)
        let amp = amplitude * 32767.0
        for i in start..<end {
            let t = Double(i - start) / Double(sampleRate)
            let sine = sin(2.0 * .pi * frequencyHz * t) * amp
            let mixed = Double(samples[i]) + sine
            samples[i] = Int16(max(Double(Int16.min), min(Double(Int16.max), mixed.rounded())))
        }
    }

    // MARK: - 1. Frame-Based Speech / Silence Detection

    @Test("Stille: reine Nullen werden sicher vor Whisper verworfen")
    func vadRejectsPureSilence() {
        let silence = Self.encodePCM([Int16](repeating: 0, count: Self.sampleRate * 2))
        let analysis = VoiceAudioDSP.analyzeSpeechActivity(int16PCM: silence, sampleRate: Self.sampleRate)
        #expect(analysis.totalFrames == 100)
        #expect(analysis.speechFrames == 0)
        #expect(analysis.noiseFloorRMS == 0)
        #expect(!analysis.hasSpeech)
    }

    @Test("Rauschen: stationäres leises und lauteres Raumrauschen wird verworfen")
    func vadRejectsStationaryRoomNoise() {
        // Low AKG-style room noise (peak ~0.006, RMS ~0.0035)
        let quietNoise = Self.encodePCM(Self.makeNoiseSamples(count: Self.sampleRate * 2, peakAmplitude: 0.006))
        let quietAnalysis = VoiceAudioDSP.analyzeSpeechActivity(int16PCM: quietNoise, sampleRate: Self.sampleRate)
        #expect(!quietAnalysis.hasSpeech)
        #expect(quietAnalysis.speechFrames == 0)

        // Louder stationary fan/room noise (peak ~0.04, RMS ~0.023) – adaptive 20%-percentile floor must reject it
        let loudNoise = Self.encodePCM(Self.makeNoiseSamples(count: Self.sampleRate * 2, peakAmplitude: 0.04, seed: 99))
        let loudAnalysis = VoiceAudioDSP.analyzeSpeechActivity(int16PCM: loudNoise, sampleRate: Self.sampleRate)
        #expect(loudAnalysis.noiseFloorRMS > 0.015)
        #expect(loudAnalysis.speechFrames == 0)
        #expect(!loudAnalysis.hasSpeech)
    }

    @Test("Kurzes Klicken (40 ms Impuls auf Raumrauschen) reicht nicht für Sprache")
    func vadRejectsShortClick() {
        var samples = Self.makeNoiseSamples(count: Self.sampleRate * 2, peakAmplitude: 0.005)
        Self.addSineBurst(to: &samples, startMS: 600, durationMS: 40, frequencyHz: 1200, amplitude: 0.5)
        let analysis = VoiceAudioDSP.analyzeSpeechActivity(int16PCM: Self.encodePCM(samples), sampleRate: Self.sampleRate)
        #expect(analysis.speechFrames >= 1 && analysis.speechFrames <= 4)
        #expect(analysis.speechDuration < 0.25)
        #expect(!analysis.hasSpeech)
    }

    @Test("Echte Sprache (Sinus-Bursts >= 250 ms über Rauschboden) wird akzeptiert")
    func vadAcceptsSpeechSineBursts() {
        // Two syllable-like bursts (220 ms + 240 ms = 460 ms speech) over low room noise
        var samples = Self.makeNoiseSamples(count: Self.sampleRate * 2, peakAmplitude: 0.005)
        Self.addSineBurst(to: &samples, startMS: 300, durationMS: 220, frequencyHz: 260, amplitude: 0.08)
        Self.addSineBurst(to: &samples, startMS: 900, durationMS: 240, frequencyHz: 340, amplitude: 0.09)
        let analysis = VoiceAudioDSP.analyzeSpeechActivity(int16PCM: Self.encodePCM(samples), sampleRate: Self.sampleRate)
        #expect(analysis.hasSpeech)
        #expect(analysis.speechDuration >= 0.40)

        // Quiet speech on quiet room noise (noise peak 0.0025 -> RMS ~0.0014; speech amplitude 0.015 -> RMS ~0.0106)
        var quietSpeech = Self.makeNoiseSamples(count: Self.sampleRate * 2, peakAmplitude: 0.0025, seed: 7)
        Self.addSineBurst(to: &quietSpeech, startMS: 400, durationMS: 360, frequencyHz: 280, amplitude: 0.015)
        let quietResult = VoiceAudioDSP.analyzeSpeechActivity(int16PCM: Self.encodePCM(quietSpeech), sampleRate: Self.sampleRate)
        #expect(quietResult.hasSpeech)

        // Ultra-faint burst below absolute minimum RMS (0.005) is still rejected even over pure silence
        var tooFaint = [Int16](repeating: 0, count: Self.sampleRate * 2)
        Self.addSineBurst(to: &tooFaint, startMS: 400, durationMS: 500, frequencyHz: 280, amplitude: 0.002)
        let faintResult = VoiceAudioDSP.analyzeSpeechActivity(int16PCM: Self.encodePCM(tooFaint), sampleRate: Self.sampleRate)
        #expect(!faintResult.hasSpeech)
    }

    // MARK: - 2. Hallucination Filter

    @Test("Halluzinations-Filter verwirft reine Zahlen/Satzzeichen und typische Whisper-Floskeln (DE/EN)")
    func hallucinationFilterRejectsArtifactsAndBoilerplate() {
        let rejected = [
            ", 2020",
            "1.",
            "...",
            "2020",
            "—",
            "00:00",
            "  , . ! ?  ",
            "Untertitel im Auftrag des ZDF",
            "Untertitel im Auftrag des ZDF, 2020",
            "Untertitelung",
            "Untertitelung des ZDF",
            "Untertitelung: BR 2021",
            "Copyright",
            "Copyright WDR 2021",
            "© 2020 ZDF",
            "Musik",
            "Musik.",
            "[Musik]",
            "*Musik*",
            "(Musik)",
            "♪ Musik ♪",
            "Amara.org",
            "Untertitel der Amara.org-Community",
            "Vielen Dank fürs Zuschauen",
            "Vielen Dank fürs Zuschauen!",
            "Danke fürs Zuschauen.",
            "Vielen Dank.",
            "[BLANK_AUDIO]",
            "[ Silence ]",
            "Thanks for watching!",
            "Thank you for watching.",
            "Subtitles by the Amara.org community",
            "Music",
            "[Music]",
            "*Music*",
            "(Music)",
            "Thank you.",
            "You"
        ]
        for raw in rejected {
            #expect(VoiceTranscriptFilter.clean(raw) == "", "Expected '\(raw)' to be filtered out")
        }
    }

    @Test("Halluzinations-Filter erhält echte diktierte Sätze und entfernt nur eingebettete Non-Speech-Tags")
    func hallucinationFilterKeepsRealSpeech() {
        #expect(VoiceTranscriptFilter.clean("  Hallo Welt, das ist ein Test.\n") == "Hallo Welt, das ist ein Test.")
        #expect(VoiceTranscriptFilter.clean("Treffen um 14 Uhr am 20. Mai 2026.") == "Treffen um 14 Uhr am 20. Mai 2026.")
        #expect(VoiceTranscriptFilter.clean("Ich höre heute Abend Musik.") == "Ich höre heute Abend Musik.")
        #expect(VoiceTranscriptFilter.clean("Das Copyright liegt beim Verlag.") == "Das Copyright liegt beim Verlag.")
        #expect(VoiceTranscriptFilter.clean("[Musik] Hallo zusammen\nwie geht es dir?") == "Hallo zusammen wie geht es dir?")
    }

    // MARK: - 3. Whisper CLI & Server Arguments

    @Test("WhisperCommandBuilder setzt --suppress-nst, --no-speech-thold und optionales --vad")
    func whisperCommandBuilder() {
        let withoutVAD = WhisperCommandBuilder.cliArguments(
            modelPath: "/models/ggml-large-v3-turbo-q5_0.bin",
            wavPath: "/tmp/in.wav",
            language: "de",
            prompt: "Hallo.",
            vadModelPath: nil
        )
        #expect(withoutVAD.contains("--suppress-nst"))
        #expect(withoutVAD.contains("--no-speech-thold"))
        #expect(withoutVAD.contains("--prompt"))
        #expect(!withoutVAD.contains("--vad"))
        #expect(!withoutVAD.contains("--vad-model"))

        let withVAD = WhisperCommandBuilder.cliArguments(
            modelPath: "/models/ggml-large-v3-turbo-q5_0.bin",
            wavPath: "/tmp/in.wav",
            language: "de",
            prompt: "",
            vadModelPath: "/models/ggml-silero-v5.1.2.bin"
        )
        #expect(withVAD.contains("--vad"))
        #expect(withVAD.contains("--vad-model"))
        #expect(withVAD.contains("/models/ggml-silero-v5.1.2.bin"))
        #expect(!withVAD.contains("--prompt"))

        let serverArgs = WhisperCommandBuilder.serverArguments(
            modelPath: "/models/ggml-large-v3-turbo-q5_0.bin",
            port: 18765,
            vadModelPath: nil
        )
        #expect(serverArgs.contains("--host"))
        #expect(serverArgs.contains("127.0.0.1"))
        #expect(serverArgs.contains("--port"))
        #expect(serverArgs.contains("18765"))
        #expect(serverArgs.contains("--suppress-nst"))
        #expect(serverArgs.contains("--no-speech-thold"))
    }

    // MARK: - 4. Whisper HTTP Multipart & Response Parsing

    @Test("WhisperHTTPProtocol baut gültigen Multipart-Body und parst /inference JSON")
    func whisperHTTPProtocol() throws {
        let wav = Data("RIFFtestWAVE".utf8)
        let body = WhisperHTTPProtocol.buildMultipartBody(
            wavData: wav,
            language: "de",
            prompt: "Hallo Welt",
            boundary: "TESTBOUNDARY"
        )
        let bodyString = String(decoding: body, as: UTF8.self)
        #expect(bodyString.contains("--TESTBOUNDARY\r\n"))
        #expect(bodyString.contains("name=\"file\"; filename=\"audio.wav\""))
        #expect(bodyString.contains("Content-Type: audio/wav"))
        #expect(bodyString.contains("RIFFtestWAVE"))
        #expect(bodyString.contains("name=\"language\"\r\n\r\nde\r\n"))
        #expect(bodyString.contains("name=\"response_format\"\r\n\r\njson\r\n"))
        #expect(bodyString.contains("name=\"prompt\"\r\n\r\nHallo Welt\r\n"))
        #expect(bodyString.hasSuffix("--TESTBOUNDARY--\r\n"))

        let parsed = try WhisperHTTPProtocol.parseInferenceResponse(Data(#"{"text":" Hallo Welt.\n"}"#.utf8))
        #expect(parsed == " Hallo Welt.\n")

        #expect(throws: WhisperHTTPProtocol.ParseError.serverError("decode failed")) {
            _ = try WhisperHTTPProtocol.parseInferenceResponse(Data(#"{"error":"decode failed"}"#.utf8))
        }
        #expect(throws: WhisperHTTPProtocol.ParseError.missingTextField) {
            _ = try WhisperHTTPProtocol.parseInferenceResponse(Data("{}".utf8))
        }
        #expect(throws: WhisperHTTPProtocol.ParseError.invalidJSON) {
            _ = try WhisperHTTPProtocol.parseInferenceResponse(Data("not json".utf8))
        }
    }

    // MARK: - 5. Fast Mode Setting (Tolerant Decoding)

    @Test("Schnellmodus (voiceFastMode) ist standardmäßig an und überlebt tolerantes Decoding & Roundtrip")
    func voiceFastModeTolerantDecoding() throws {
        let oldJSON = try JSONDecoder().decode(DesktopControlSettings.self, from: Data("{}".utf8))
        #expect(oldJSON.voiceFastMode == true)

        var custom = DesktopControlSettings()
        custom.voiceFastMode = false
        let encoded = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(DesktopControlSettings.self, from: encoded)
        #expect(decoded.voiceFastMode == false)
    }

    // MARK: - 6. Whisper Server PID Guard, Idle-Activity Tracker, Temp Cleanup & KERN_PROCARGS2

    @Test("WhisperServerOrphanGuard erkennt nur eigenen whisper-server mit passendem Port & Modell")
    func whisperServerOrphanGuard() throws {
        let model = "/Users/test/models/ggml-large-v3-turbo-q5_0.bin"
        let record = WhisperServerPIDRecord(
            pid: 4242,
            port: 18999,
            modelPath: model,
            serverPath: "/opt/homebrew/bin/whisper-server",
            startedAt: 1_700_000_000
        )

        let matchingArgs = ["/opt/homebrew/bin/whisper-server"] + WhisperCommandBuilder.serverArguments(
            modelPath: model,
            port: 18999
        )
        #expect(WhisperServerOrphanGuard.matchesOwnedServer(record: record, commandLineArguments: matchingArgs, currentPID: 9999))

        // PID-Wiederverwendung durch fremden Prozess darf niemals beendet werden
        #expect(!WhisperServerOrphanGuard.matchesOwnedServer(
            record: record,
            commandLineArguments: ["/Applications/Safari.app/Contents/MacOS/Safari"],
            currentPID: 9999
        ))
        // Falscher Port → kein Match
        let wrongPortArgs = ["/opt/homebrew/bin/whisper-server"] + WhisperCommandBuilder.serverArguments(
            modelPath: model,
            port: 19000
        )
        #expect(!WhisperServerOrphanGuard.matchesOwnedServer(record: record, commandLineArguments: wrongPortArgs, currentPID: 9999))

        // Falsches Modell → kein Match
        let wrongModelArgs = ["/opt/homebrew/bin/whisper-server"] + WhisperCommandBuilder.serverArguments(
            modelPath: "/other/model.bin",
            port: 18999
        )
        #expect(!WhisperServerOrphanGuard.matchesOwnedServer(record: record, commandLineArguments: wrongModelArgs, currentPID: 9999))

        // Eigene PID oder PID <= 1 → nie matchen
        #expect(!WhisperServerOrphanGuard.matchesOwnedServer(record: record, commandLineArguments: matchingArgs, currentPID: 4242))
        let pid1 = WhisperServerPIDRecord(pid: 1, port: 18999, modelPath: model, serverPath: "/opt/homebrew/bin/whisper-server", startedAt: 0)
        #expect(!WhisperServerOrphanGuard.matchesOwnedServer(record: pid1, commandLineArguments: matchingArgs, currentPID: 9999))

        // PID-Datei Roundtrip
        let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent("dsm-test-pid-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmpURL) }
        try record.save(to: tmpURL)
        #expect(WhisperServerPIDRecord.load(from: tmpURL) == record)
    }

    @Test("WhisperServerActivityTracker verhindert Idle-Timeout-Abbruch während laufender Anfrage")
    func whisperServerActivityTrackerPreventsIdleRace() {
        var tracker = WhisperServerActivityTracker()

        // Anfrage A läuft und endet → Idle-Timer wird mit tokenA scharfgeschaltet
        tracker.beginRequest()
        let endA = tracker.endRequest()
        #expect(endA.shouldArmIdle == true)
        #expect(tracker.shouldStopForIdle(token: endA.token) == true)

        // Anfrage B startet, bevor der verzögerte Idle-Task von A den Actor betritt
        tracker.beginRequest()
        #expect(tracker.inFlightRequests == 1)
        // Veralteter Idle-Task von A darf laufende Anfrage B NICHT abbrechen!
        #expect(tracker.shouldStopForIdle(token: endA.token) == false)

        // Parallele Anfrage C zusätzlich zu B
        tracker.beginRequest()
        #expect(tracker.inFlightRequests == 2)
        let endB = tracker.endRequest()
        #expect(endB.shouldArmIdle == false)
        #expect(tracker.shouldStopForIdle(token: endB.token) == false)

        // Erst wenn auch C endet, darf der neue Idle-Timer scharfgeschaltet werden
        let endC = tracker.endRequest()
        #expect(endC.shouldArmIdle == true)
        #expect(tracker.shouldStopForIdle(token: endA.token) == false)
        #expect(tracker.shouldStopForIdle(token: endC.token) == true)
    }

    @Test("TempAudioCleanupPolicy löscht ausschließlich eigene dsm-voice-/dsm-selftest-WAVs älter als 1 Stunde")
    func tempAudioCleanupPolicy() {
        let now = Date(timeIntervalSince1970: 10_000)
        let old = now.addingTimeInterval(-3601)
        let recent = now.addingTimeInterval(-3500)

        #expect(TempAudioCleanupPolicy.shouldDelete(fileName: "dsm-voice-12412AE4.wav", isRegularFile: true, modificationDate: old, now: now))
        #expect(TempAudioCleanupPolicy.shouldDelete(fileName: "dsm-selftest-ABC.wav", isRegularFile: true, modificationDate: old, now: now))

        // Jünger als 1 Stunde → behalten
        #expect(!TempAudioCleanupPolicy.shouldDelete(fileName: "dsm-voice-12412AE4.wav", isRegularFile: true, modificationDate: recent, now: now))
        // Kein reguläres File (Verzeichnis/Symlink) → behalten
        #expect(!TempAudioCleanupPolicy.shouldDelete(fileName: "dsm-voice-12412AE4.wav", isRegularFile: false, modificationDate: old, now: now))
        // Fremde oder ungültige Dateinamen → niemals löschen
        #expect(!TempAudioCleanupPolicy.shouldDelete(fileName: "other-voice-123.wav", isRegularFile: true, modificationDate: old, now: now))
        #expect(!TempAudioCleanupPolicy.shouldDelete(fileName: "dsm-voice-123.txt", isRegularFile: true, modificationDate: old, now: now))
        #expect(!TempAudioCleanupPolicy.shouldDelete(fileName: "dsm-voice-.wav", isRegularFile: true, modificationDate: old, now: now))
        #expect(!TempAudioCleanupPolicy.shouldDelete(fileName: "../dsm-voice-123.wav", isRegularFile: true, modificationDate: old, now: now))
    }

    @Test("ProcArgsParser dekodiert KERN_PROCARGS2-Puffer (synthetisch und echter macOS-Prozess)")
    func procArgsParser() throws {
        // Synthetischer KERN_PROCARGS2-Puffer: argc(Int32 LE) + exec_path + NUL-Padding + argv[0..argc-1]
        var buf = Data()
        var argc: Int32 = Int32(4).littleEndian
        buf.append(Data(bytes: &argc, count: 4))
        buf.append(Data("/opt/homebrew/bin/whisper-server".utf8))
        buf.append(contentsOf: [0, 0, 0, 0]) // exec_path NUL + alignment padding
        for arg in ["/opt/homebrew/bin/whisper-server", "--port", "18765", "-m", "ignored-env=1"] {
            buf.append(Data(arg.utf8))
            buf.append(0)
        }
        let parsed = ProcArgsParser.parseKERNProcArgs2(buf)
        #expect(parsed == ["/opt/homebrew/bin/whisper-server", "--port", "18765", "-m"])

        // Ungültige / zu kurze Puffer liefern nil statt Crash
        #expect(ProcArgsParser.parseKERNProcArgs2(Data()) == nil)
        #expect(ProcArgsParser.parseKERNProcArgs2(Data([0, 0, 0, 0])) == nil)

        // Live-Probe gegen eigenen Test-Prozess via sysctl(KERN_PROCARGS2)
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, getpid()]
        var size: Int = 0
        #expect(Darwin.sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0)
        #expect(size >= 4)
        var liveBuf = Data(count: size)
        var actualSize = size
        let rc = liveBuf.withUnsafeMutableBytes { raw -> Int32 in
            Darwin.sysctl(&mib, UInt32(mib.count), raw.baseAddress, &actualSize, nil, 0)
        }
        #expect(rc == 0)
        liveBuf.count = actualSize
        let liveArgs = try #require(ProcArgsParser.parseKERNProcArgs2(liveBuf))
        let firstArg = try #require(liveArgs.first)
        #expect(!firstArg.isEmpty)
    }

    @Test("WhisperServerStartupPolicy bricht Port-Retry ab, sobald stopServer die Generation erhöht hat")
    func whisperServerStartupPolicyStopsRetryOnExplicitStop() {
        // Normale Port-Kollision bei Versuch 1 mit unveränderter Generation & lesbarem Modell → Retry erlaubt
        #expect(WhisperServerStartupPolicy.shouldRetryAfterExit(
            attempt: 1,
            maxAttempts: 3,
            startedAtGeneration: 0,
            currentGeneration: 0,
            modelReadable: true
        ))
        // Externer Stop (z. B. Schnellmodus aus / Modellwechsel / Beenden) erhöht Generation → KEIN Retry!
        #expect(!WhisperServerStartupPolicy.shouldRetryAfterExit(
            attempt: 1,
            maxAttempts: 3,
            startedAtGeneration: 0,
            currentGeneration: 1,
            modelReadable: true
        ))
        // Letzter Versuch oder fehlendes Modell → KEIN Retry
        #expect(!WhisperServerStartupPolicy.shouldRetryAfterExit(
            attempt: 3,
            maxAttempts: 3,
            startedAtGeneration: 0,
            currentGeneration: 0,
            modelReadable: true
        ))
        #expect(!WhisperServerStartupPolicy.shouldRetryAfterExit(
            attempt: 1,
            maxAttempts: 3,
            startedAtGeneration: 0,
            currentGeneration: 0,
            modelReadable: false
        ))
    }
}
