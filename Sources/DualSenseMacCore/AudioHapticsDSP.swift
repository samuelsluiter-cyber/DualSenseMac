import Foundation

/// Real-time audio-to-haptics DSP processor targeting DualSense USB channels 3 & 4 (48 kHz voice-coil actuators).
/// Allocation-free in `processStereo(left:right:)` so it is 100% safe inside CoreAudio real-time IOProcs.
public final class AudioHapticsDSP: @unchecked Sendable {

    private struct BiquadState {
        var b0: Float = 1
        var b1: Float = 0
        var b2: Float = 0
        var a1: Float = 0
        var a2: Float = 0
        var z1: Float = 0
        var z2: Float = 0

        mutating func reset() {
            z1 = 0
            z2 = 0
        }

        @inline(__always)
        mutating func process(_ x: Float) -> Float {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }
    }

    private var sampleRate: Double
    private var hpL = BiquadState()
    private var hpR = BiquadState()
    private var lpL = BiquadState()
    private var lpR = BiquadState()
    private var shelfL = BiquadState()
    private var shelfR = BiquadState()

    // One-pole noise-gate time constants (equivalent to ~0.08 / ~0.002 per sample at 48 kHz).
    private static let gateAttackTau: Double = 0.00025 // ~0.25 ms fast transient attack
    private static let gateReleaseTau: Double = 0.0104 // ~10.4 ms smooth release

    private var gain: Float = 1.35
    private var noiseGate: Float = 0.015
    private var stereoSeparation: Float = 0.85
    private var gateAttackCoeff: Float = 0.08
    private var gateReleaseCoeff: Float = 0.002
    private var gateEnvelope: Float = 0.0

    public init(sampleRate: Double = 48_000.0, config: AudioHapticsConfig = AudioHapticsConfig()) {
        self.sampleRate = max(sampleRate, 8_000.0)
        configure(config: config, sampleRate: self.sampleRate)
    }

    public func configure(config: AudioHapticsConfig, sampleRate: Double? = nil) {
        if let sr = sampleRate, sr >= 8_000.0 {
            self.sampleRate = sr
        }
        self.gain = Float(min(max(config.gain, 0.0), 4.0))
        self.noiseGate = Float(min(max(config.noiseGate, 0.0), 0.5))
        self.stereoSeparation = Float(min(max(config.stereoSeparation, 0.0), 1.0))

        // Derive per-sample smoothing coefficients from active sampleRate so envelope timing
        // stays identical at 44.1 / 48 / 96 kHz even if DSP is used outside the 48 kHz DualSense path.
        self.gateAttackCoeff = Float(1.0 - exp(-1.0 / (self.sampleRate * Self.gateAttackTau)))
        self.gateReleaseCoeff = Float(1.0 - exp(-1.0 / (self.sampleRate * Self.gateReleaseTau)))

        let hpFreq = min(max(config.highPassHz, 12.0), 120.0)
        let lpFreq = min(max(config.lowPassHz, hpFreq + 25.0), min(sampleRate ?? self.sampleRate, 48_000.0) * 0.45)

        applyHighPass(freq: hpFreq, q: 0.7071, to: &hpL)
        applyHighPass(freq: hpFreq, q: 0.7071, to: &hpR)

        applyLowPass(freq: lpFreq, q: 0.7071, to: &lpL)
        applyLowPass(freq: lpFreq, q: 0.7071, to: &lpR)

        applyLowShelf(freq: 68.0, gainDB: min(max(config.bassBoostDB, 0.0), 18.0), to: &shelfL)
        applyLowShelf(freq: 68.0, gainDB: min(max(config.bassBoostDB, 0.0), 18.0), to: &shelfR)
    }

    public func reset() {
        hpL.reset(); hpR.reset()
        lpL.reset(); lpR.reset()
        shelfL.reset(); shelfR.reset()
        gateEnvelope = 0.0
    }

    /// Processes a single stereo sample pair and outputs haptic actuator L/R signals in [-0.95, 0.95].
    @inline(__always)
    public func processSample(left: Float, right: Float) -> (Float, Float) {
        // 1. High-pass (removes DC / sub-audible drift that wastes actuator excursion)
        var l = hpL.process(left)
        var r = hpR.process(right)

        // 2. Low-pass (isolates impacts, gunshots, explosions, engines; rejects speech/sibilance)
        l = lpL.process(l)
        r = lpR.process(r)

        // 3. Low-shelf bass boost around DualSense actuator resonant sweet spot (~55-90 Hz)
        l = shelfL.process(l)
        r = shelfR.process(r)

        // 4. Stereo width control (0 = pure mono rumble, 1 = full stereo haptics)
        let mid = 0.5 * (l + r)
        let sideL = (l - mid) * stereoSeparation
        let sideR = (r - mid) * stereoSeparation
        l = mid + sideL
        r = mid + sideR

        // 5. Smooth noise gate (prevents quiet ambient hiss from constantly buzzing the grips)
        let peak = max(abs(l), abs(r))
        let targetGate: Float = peak >= noiseGate ? 1.0 : 0.0
        let coeff: Float = targetGate > gateEnvelope ? gateAttackCoeff : gateReleaseCoeff
        gateEnvelope += coeff * (targetGate - gateEnvelope)

        l *= gain * gateEnvelope
        r *= gain * gateEnvelope

        // 6. Smooth soft-clipper (`tanh`) to prevent mechanical rattle / clipping on voice coils
        l = 0.92 * tanhf(l)
        r = 0.92 * tanhf(r)

        return (l, r)
    }

    private func applyHighPass(freq: Double, q: Double, to state: inout BiquadState) {
        let w0 = 2.0 * Double.pi * freq / sampleRate
        let cosW0 = cos(w0)
        let alpha = sin(w0) / (2.0 * q)
        let a0 = 1.0 + alpha
        state.b0 = Float(((1.0 + cosW0) / 2.0) / a0)
        state.b1 = Float((-(1.0 + cosW0)) / a0)
        state.b2 = Float(((1.0 + cosW0) / 2.0) / a0)
        state.a1 = Float((-2.0 * cosW0) / a0)
        state.a2 = Float((1.0 - alpha) / a0)
    }

    private func applyLowPass(freq: Double, q: Double, to state: inout BiquadState) {
        let w0 = 2.0 * Double.pi * freq / sampleRate
        let cosW0 = cos(w0)
        let alpha = sin(w0) / (2.0 * q)
        let a0 = 1.0 + alpha
        state.b0 = Float(((1.0 - cosW0) / 2.0) / a0)
        state.b1 = Float((1.0 - cosW0) / a0)
        state.b2 = Float(((1.0 - cosW0) / 2.0) / a0)
        state.a1 = Float((-2.0 * cosW0) / a0)
        state.a2 = Float((1.0 - alpha) / a0)
    }

    private func applyLowShelf(freq: Double, gainDB: Double, to state: inout BiquadState) {
        let a = pow(10.0, gainDB / 40.0)
        let w0 = 2.0 * Double.pi * freq / sampleRate
        let cosW0 = cos(w0)
        let sinW0 = sin(w0)
        let alpha = sinW0 / 2.0 * sqrt(2.0) // S = 1.0
        let twoSqrtAAlpha = 2.0 * sqrt(a) * alpha

        let a0 = (a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha
        state.b0 = Float((a * ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha)) / a0)
        state.b1 = Float((2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0)) / a0)
        state.b2 = Float((a * ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha)) / a0)
        state.a1 = Float((-2.0 * ((a - 1.0) + (a + 1.0) * cosW0)) / a0)
        state.a2 = Float(((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha) / a0)
    }
}
