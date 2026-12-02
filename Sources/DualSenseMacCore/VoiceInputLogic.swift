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
}
