import Foundation
import CoreAudio
import AudioToolbox
import DualSenseMacCore

/// Lock-free single-producer / single-consumer stereo ring buffer for real-time CoreAudio callbacks.
private final class StereoRingBuffer: @unchecked Sendable {
    private let capacity: Int
    private let mask: Int
    private var leftBuf: UnsafeMutablePointer<Float>
    private var rightBuf: UnsafeMutablePointer<Float>
    private var writeIndex: Int = 0
    private var readIndex: Int = 0

    init(powerOfTwoCapacity: Int = 16_384) {
        self.capacity = powerOfTwoCapacity
        self.mask = powerOfTwoCapacity - 1
        self.leftBuf = .allocate(capacity: powerOfTwoCapacity)
        self.rightBuf = .allocate(capacity: powerOfTwoCapacity)
        self.leftBuf.initialize(repeating: 0, count: powerOfTwoCapacity)
        self.rightBuf.initialize(repeating: 0, count: powerOfTwoCapacity)
    }

    deinit {
        leftBuf.deallocate()
        rightBuf.deallocate()
    }

    func reset() {
        writeIndex = 0
        readIndex = 0
    }

    @inline(__always)
    func push(left: Float, right: Float) {
        let nextWrite = (writeIndex &+ 1) & mask
        if nextWrite == readIndex {
            // Drop oldest sample to prevent stale latency buildup
            readIndex = (readIndex &+ 1) & mask
        }
        leftBuf[writeIndex] = left
        rightBuf[writeIndex] = right
        writeIndex = nextWrite
    }

    @inline(__always)
    func pop() -> (Float, Float)? {
        if readIndex == writeIndex {
            return nil
        }
        let l = leftBuf[readIndex]
        let r = rightBuf[readIndex]
        readIndex = (readIndex &+ 1) & mask
        return (l, r)
    }

    var availableFrames: Int {
        (writeIndex &- readIndex) & mask
    }
}

/// Captures macOS system / game / Wine audio via native CoreAudio Process Tap (macOS 14.2+, zero BlackHole needed)
/// and streams DSP-processed stereo haptics directly into DualSense USB audio channels 3 & 4.
public final class AudioHapticsEngine: @unchecked Sendable {

    public struct Status: Equatable, Sendable {
        public var dualSenseAudioDeviceFound: Bool = false
        public var dualSenseDeviceName: String = L10n.t(
            en: "No DualSense USB audio found",
            de: "Kein DualSense USB-Audio gefunden",
            fr: "Aucun audio USB DualSense détecté"
        )
        public var outputChannelCount: Int = 0
        public var isRunning: Bool = false
        public var captureDescription: String = L10n.t(
            en: "Inactive",
            de: "Inaktiv",
            fr: "Inactif"
        )
        public var leftLevel: Float = 0
        public var rightLevel: Float = 0
        public var lastError: String? = nil
    }

    private let controlQueue = DispatchQueue(label: "de.dualsensemac.audiohaptics", qos: .userInitiated)
    private let ringBuffer = StereoRingBuffer(powerOfTwoCapacity: 16_384)
    private let dsp = AudioHapticsDSP(sampleRate: 48_000)

    private var config = AudioHapticsConfig()
    private var targetPIDs: [pid_t] = []

    // CoreAudio handles
    private var dualSenseDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var dualSenseDeviceName: String = L10n.t(
        en: "No DualSense USB audio found",
        de: "Kein DualSense USB-Audio gefunden",
        fr: "Aucun audio USB DualSense détecté"
    )
    private var dualSenseChannelCount: Int = 0
    private var dualSenseSampleRate: Double = 48_000
    private var tapSampleRate: Double = 48_000
    private var resamplePhase: Double = 0.0
    private var lastSampleL: Float = 0
    private var lastSampleR: Float = 0
    private var nextSampleL: Float = 0
    private var nextSampleR: Float = 0
    private var hasPrimedResampler: Bool = false

    private var processTapID: AudioObjectID = kAudioObjectUnknown
    private var aggregateTapDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var tapIOProcID: AudioDeviceIOProcID?
    private var outputIOProcID: AudioDeviceIOProcID?
    private var isStreaming: Bool = false

    // Test pulse state (read/written only in output IOProc & atomically triggered)
    private var testPulseFramesRemaining: Int = 0
    private var testPulsePhase: Double = 0
    private var peakLeft: Float = 0
    private var peakRight: Float = 0
    private var meterTimer: DispatchSourceTimer?
    private var lastError: String?
    private var currentCaptureDesc: String = L10n.t(en: "Inactive", de: "Inaktiv", fr: "Inactif")
    private var lastEmittedStatus: Status?

    public var onStatusChange: (@Sendable (Status) -> Void)?

    public init() {}

    deinit {
        stop()
    }

    public func refreshAudioDevices() {
        controlQueue.async { [weak self] in
            self?.discoverDualSenseAudioDeviceLocked()
            self?.emitStatusLocked()
        }
    }

    public func updateConfig(_ newConfig: AudioHapticsConfig, targetPIDs: [pid_t]) {
        controlQueue.async { [weak self] in
            guard let self else { return }
            let wasEnabled = self.config.enabled
            let scopeChanged = self.config.scope != newConfig.scope
            let pidsChanged = Set(self.targetPIDs) != Set(targetPIDs)

            self.config = newConfig
            self.targetPIDs = targetPIDs
            self.dsp.configure(config: newConfig, sampleRate: self.dualSenseSampleRate)

            if newConfig.enabled {
                let needsRestart = !self.isStreaming || !wasEnabled || scopeChanged || (newConfig.scope != .entireSystem && pidsChanged)
                if needsRestart {
                    self.stopLocked()
                    self.startLocked()
                }
            } else if self.isStreaming {
                self.stopLocked()
            }
            self.emitStatusLocked()
        }
    }

    public func stop() {
        controlQueue.sync {
            stopLocked()
            emitStatusLocked()
        }
    }

    /// Fires a crisp 0.45s 65Hz -> 115Hz haptic sweep directly into USB channels 3 & 4
    /// so the user can immediately verify physical actuator output even without a game running.
    public func triggerHapticTestPulse() {
        controlQueue.async { [weak self] in
            guard let self else { return }
            self.discoverDualSenseAudioDeviceLocked()
            guard self.dualSenseDeviceID != kAudioObjectUnknown else {
                self.lastError = L10n.t(
                    en: "DualSense USB audio device not found. Please connect via USB-C cable.",
                    de: "DualSense USB-Audiogerät nicht gefunden. Bitte per USB-C Kabel verbinden.",
                    fr: "Périphérique audio USB DualSense introuvable. Veuillez le connecter par câble USB-C."
                )
                self.emitStatusLocked()
                return
            }

            if self.isStreaming {
                self.testPulsePhase = 0
                self.testPulseFramesRemaining = Int(self.dualSenseSampleRate * 0.45)
                return
            }

            // Temporarily open output IOProc just for the pulse test
            self.testPulsePhase = 0
            self.testPulseFramesRemaining = Int(self.dualSenseSampleRate * 0.45)
            do {
                try self.startDualSenseOutputOnlyLocked()
                self.controlQueue.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                    guard let self, !self.config.enabled else { return }
                    self.stopOutputLocked()
                    self.emitStatusLocked()
                }
            } catch {
                self.lastError = L10n.t(
                    en: "Haptic test failed: \(error.localizedDescription)",
                    de: "Haptik-Test fehlgeschlagen: \(error.localizedDescription)",
                    fr: "Échec du test haptique : \(error.localizedDescription)"
                )
                self.emitStatusLocked()
            }
        }
    }

    // MARK: - Device Discovery

    private func discoverDualSenseAudioDeviceLocked() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr else {
            dualSenseDeviceID = kAudioObjectUnknown
            return
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceIDs) == noErr else {
            dualSenseDeviceID = kAudioObjectUnknown
            return
        }

        var bestDevice: AudioDeviceID = kAudioObjectUnknown
        var bestName = L10n.t(
            en: "No DualSense USB audio found",
            de: "Kein DualSense USB-Audio gefunden",
            fr: "Aucun audio USB DualSense détecté"
        )
        var bestChannels = 0
        var bestSampleRate: Double = 48_000

        for devID in deviceIDs {
            guard let name = getDeviceStringProperty(devID, selector: kAudioObjectPropertyName) else { continue }
            let lower = name.lowercased()
            let isDualSenseName = lower.contains("dualsense") || lower.contains("wireless controller")
            guard isDualSenseName else { continue }

            let outChannels = getOutputChannelCount(devID)
            guard outChannels >= 4 else { continue } // DualSense USB audio always exposes 4 output channels (ch 3&4 = haptics)

            bestDevice = devID
            bestName = name
            bestChannels = outChannels
            bestSampleRate = getNominalSampleRate(devID) ?? 48_000
            break
        }

        dualSenseDeviceID = bestDevice
        dualSenseDeviceName = bestName
        dualSenseChannelCount = bestChannels
        dualSenseSampleRate = bestSampleRate
    }

    // MARK: - Pipeline Start / Stop

    private func startLocked() {
        discoverDualSenseAudioDeviceLocked()
        guard dualSenseDeviceID != kAudioObjectUnknown else {
            lastError = L10n.t(
                en: "No 4-channel DualSense USB audio device found. Please connect via USB-C.",
                de: "Kein 4-Kanal DualSense USB-Audiogerät gefunden. Bitte per USB-C anschließen.",
                fr: "Aucun périphérique audio USB DualSense à 4 canaux détecté. Veuillez le connecter par USB-C."
            )
            currentCaptureDesc = L10n.t(
                en: "Waiting for USB DualSense",
                de: "Warte auf USB-DualSense",
                fr: "En attente d'une DualSense USB"
            )
            return
        }

        ringBuffer.reset()
        resamplePhase = 0.0
        hasPrimedResampler = false
        dsp.reset()
        dsp.configure(config: config, sampleRate: dualSenseSampleRate)

        do {
            try startProcessTapLocked()
            try startDualSenseOutputOnlyLocked()
            isStreaming = true
            lastError = nil
            startMeterTimerLocked()
        } catch {
            stopLocked()
            lastError = error.localizedDescription
            currentCaptureDesc = L10n.t(en: "Startup failed", de: "Fehler beim Start", fr: "Échec du démarrage")
        }
    }

    private func stopLocked() {
        meterTimer?.cancel()
        meterTimer = nil
        isStreaming = false
        peakLeft = 0
        peakRight = 0
        currentCaptureDesc = L10n.t(en: "Inactive", de: "Inaktiv", fr: "Inactif")

        stopOutputLocked()
        stopTapLocked()
        ringBuffer.reset()
    }

    private func startProcessTapLocked() throws {
        let tapDesc: CATapDescription

        switch config.scope {
        case .entireSystem:
            var exclude: [AudioObjectID] = []
            if let ownObj = translatePIDToAudioProcessObject(getpid()) {
                exclude.append(ownObj)
            }
            tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: exclude)
            currentCaptureDesc = L10n.t(en: "All Mac audio", de: "Gesamtes Mac-Audio", fr: "Tout l'audio du Mac")

        case .activeGameOrWine, .wineOnly:
            let processObjects = targetPIDs.compactMap { translatePIDToAudioProcessObject($0) }
            if !processObjects.isEmpty {
                tapDesc = CATapDescription(stereoMixdownOfProcesses: processObjects)
                let count = processObjects.count
                currentCaptureDesc = config.scope == .wineOnly
                    ? L10n.t(
                        en: "Wine/Whisky only (\(count) \(count == 1 ? "process" : "processes"))",
                        de: "Nur Wine/Whisky (\(count) Prozess\(count == 1 ? "" : "e"))",
                        fr: "Wine/Whisky uniquement (\(count) processus)"
                    )
                    : L10n.t(
                        en: "Active game / Wine (\(count) audio \(count == 1 ? "process" : "processes"))",
                        de: "Aktives Spiel / Wine (\(count) Audio-Prozess\(count == 1 ? "" : "e"))",
                        fr: "Jeu actif / Wine (\(count) processus audio)"
                    )
            } else {
                // Fallback to system audio when no specific game audio process is active yet
                var exclude: [AudioObjectID] = []
                if let ownObj = translatePIDToAudioProcessObject(getpid()) {
                    exclude.append(ownObj)
                }
                tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: exclude)
                currentCaptureDesc = L10n.t(
                    en: "Fallback: System audio (no game audio process detected)",
                    de: "Fallback: System-Audio (kein Spiel-Audio-Prozess erkannt)",
                    fr: "Secours : audio système (aucun processus audio de jeu détecté)"
                )
            }
        }

        tapDesc.name = "DualSenseMac Haptics Tap"
        tapDesc.isPrivate = true
        tapDesc.muteBehavior = .unmuted

        var newTapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &newTapID)
        guard tapStatus == noErr, newTapID != kAudioObjectUnknown else {
            throw makeCoreAudioError(
                L10n.t(
                    en: "System audio tap failed (OSStatus \(tapStatus)). Please allow Screen & System Audio Recording in System Settings → Privacy & Security.",
                    de: "System-Audio-Tap fehlgeschlagen (OSStatus \(tapStatus)). Bitte unter Systemeinstellungen → Datenschutz & Sicherheit → Bildschirm- & Systemaudioaufnahme erlauben.",
                    fr: "Échec de la capture audio système (OSStatus \(tapStatus)). Veuillez autoriser « Enregistrement de l'écran et de l'audio du système » dans Réglages Système → Confidentialité et sécurité."
                ),
                status: tapStatus
            )
        }
        self.processTapID = newTapID

        // Query tap's actual sample rate for clean resampling (e.g. 44.1 kHz / 96 kHz -> 48 kHz DualSense)
        var tapFormat = AudioStreamBasicDescription()
        var fmtAddr = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var fmtSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        if AudioObjectGetPropertyData(newTapID, &fmtAddr, 0, nil, &fmtSize, &tapFormat) == noErr,
           tapFormat.mSampleRate >= 8_000 {
            self.tapSampleRate = tapFormat.mSampleRate
        } else {
            self.tapSampleRate = self.dualSenseSampleRate
        }

        let tapUID = tapDesc.uuid.uuidString
        let aggUID = "de.dualsensemac.tap.aggregate.\(UUID().uuidString)"
        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey as String: "DualSenseMac Haptics Tap Aggregate",
            kAudioAggregateDeviceUIDKey as String: aggUID,
            kAudioAggregateDeviceIsPrivateKey as String: true,
            kAudioAggregateDeviceIsStackedKey as String: false,
            kAudioAggregateDeviceTapAutoStartKey as String: true,
            kAudioAggregateDeviceTapListKey as String: [
                [
                    kAudioSubTapDriftCompensationKey as String: true,
                    kAudioSubTapUIDKey as String: tapUID
                ]
            ]
        ]

        var newAggID: AudioDeviceID = kAudioObjectUnknown
        let aggStatus = AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &newAggID)
        guard aggStatus == noErr, newAggID != kAudioObjectUnknown else {
            AudioHardwareDestroyProcessTap(newTapID)
            self.processTapID = kAudioObjectUnknown
            throw makeCoreAudioError(
                L10n.t(
                    en: "Could not create audio aggregate device (OSStatus \(aggStatus))",
                    de: "Audio-Aggregate konnte nicht erstellt werden (OSStatus \(aggStatus))",
                    fr: "Impossible de créer le périphérique audio agrégé (OSStatus \(aggStatus))"
                ),
                status: aggStatus
            )
        }
        self.aggregateTapDeviceID = newAggID

        // Attach capture IOProc to read tapped stereo audio into lock-free ring buffer
        var procID: AudioDeviceIOProcID?
        let createProcStatus = AudioDeviceCreateIOProcIDWithBlock(&procID, newAggID, nil) { [weak self] _, inInputData, _, _, _ in
            guard let self else { return }
            let bufList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
            guard !bufList.isEmpty else { return }

            if bufList.count == 1 {
                let buf = bufList[0]
                guard let mData = buf.mData else { return }
                let channels = max(Int(buf.mNumberChannels), 1)
                let totalFloats = Int(buf.mDataByteSize) / MemoryLayout<Float>.size
                let frames = totalFloats / channels
                let ptr = mData.assumingMemoryBound(to: Float.self)
                for f in 0..<frames {
                    let l = ptr[f * channels]
                    let r = channels > 1 ? ptr[f * channels + 1] : l
                    self.ringBuffer.push(left: l, right: r)
                }
            } else {
                // Non-interleaved stereo buffers
                let bufL = bufList[0]
                let bufR = bufList.count > 1 ? bufList[1] : bufList[0]
                guard let dataL = bufL.mData, let dataR = bufR.mData else { return }
                let frames = min(Int(bufL.mDataByteSize), Int(bufR.mDataByteSize)) / MemoryLayout<Float>.size
                let ptrL = dataL.assumingMemoryBound(to: Float.self)
                let ptrR = dataR.assumingMemoryBound(to: Float.self)
                for f in 0..<frames {
                    self.ringBuffer.push(left: ptrL[f], right: ptrR[f])
                }
            }
        }

        guard createProcStatus == noErr, let validProcID = procID else {
            throw makeCoreAudioError(
                L10n.t(
                    en: "Could not register tap IOProc (OSStatus \(createProcStatus))",
                    de: "Tap IOProc konnte nicht registriert werden (OSStatus \(createProcStatus))",
                    fr: "Impossible d'enregistrer l'IOProc de capture (OSStatus \(createProcStatus))"
                ),
                status: createProcStatus
            )
        }
        self.tapIOProcID = validProcID

        let startStatus = AudioDeviceStart(newAggID, validProcID)
        guard startStatus == noErr else {
            throw makeCoreAudioError(
                L10n.t(
                    en: "Could not start audio tap (OSStatus \(startStatus))",
                    de: "Tap konnte nicht gestartet werden (OSStatus \(startStatus))",
                    fr: "Impossible de démarrer la capture audio (OSStatus \(startStatus))"
                ),
                status: startStatus
            )
        }
    }

    private func startDualSenseOutputOnlyLocked() throws {
        guard dualSenseDeviceID != kAudioObjectUnknown else {
            throw makeCoreAudioError(
                L10n.t(
                    en: "DualSense audio device missing",
                    de: "DualSense Audiogerät fehlt",
                    fr: "Périphérique audio DualSense introuvable"
                ),
                status: -1
            )
        }

        stopOutputLocked()

        let sr = dualSenseSampleRate
        var outProcID: AudioDeviceIOProcID?
        let status = AudioDeviceCreateIOProcIDWithBlock(&outProcID, dualSenseDeviceID, nil) { [weak self] _, _, _, outOutputData, _ in
            guard let self else { return }
            let bufList = UnsafeMutableAudioBufferListPointer(outOutputData)
            guard !bufList.isEmpty else { return }

            var localPeakL: Float = 0
            var localPeakR: Float = 0

            // Helper to produce next stereo haptic frame (channels 3 & 4)
            @inline(__always)
            func nextHapticFrame() -> (Float, Float) {
                if self.testPulseFramesRemaining > 0 {
                    self.testPulseFramesRemaining -= 1
                    let progress = 1.0 - (Double(self.testPulseFramesRemaining) / max(sr * 0.45, 1.0))
                    let freq = 62.0 + 55.0 * progress
                    let env = sin(progress * Double.pi) // smooth fade in/out
                    let sample = Float(sin(self.testPulsePhase) * env * 0.72)
                    self.testPulsePhase += 2.0 * Double.pi * freq / sr
                    return (sample, sample)
                }

                // Resample from tapSampleRate -> dualSenseSampleRate (allocation-free linear interpolation)
                let ratio = self.tapSampleRate / max(sr, 8_000.0)
                if abs(ratio - 1.0) < 0.0005 {
                    guard let (inL, inR) = self.ringBuffer.pop() else {
                        return (0, 0)
                    }
                    return self.dsp.processSample(left: inL, right: inR)
                } else {
                    if !self.hasPrimedResampler {
                        guard let first = self.ringBuffer.pop(), let second = self.ringBuffer.pop() else {
                            return (0, 0)
                        }
                        self.lastSampleL = first.0; self.lastSampleR = first.1
                        self.nextSampleL = second.0; self.nextSampleR = second.1
                        self.resamplePhase = 0.0
                        self.hasPrimedResampler = true
                    }
                    while self.resamplePhase >= 1.0 {
                        guard let popped = self.ringBuffer.pop() else {
                            return (0, 0)
                        }
                        self.lastSampleL = self.nextSampleL
                        self.lastSampleR = self.nextSampleR
                        self.nextSampleL = popped.0
                        self.nextSampleR = popped.1
                        self.resamplePhase -= 1.0
                    }
                    let frac = Float(self.resamplePhase)
                    let inL = self.lastSampleL + (self.nextSampleL - self.lastSampleL) * frac
                    let inR = self.lastSampleR + (self.nextSampleR - self.lastSampleR) * frac
                    self.resamplePhase += ratio
                    return self.dsp.processSample(left: inL, right: inR)
                }
            }

            if bufList.count == 1 {
                // Interleaved 4-channel buffer: [ch1(spkrL), ch2(spkrR), ch3(hapticL), ch4(hapticR)]
                let buf = bufList[0]
                guard let mData = buf.mData else { return }
                let channels = Int(buf.mNumberChannels)
                guard channels >= 4 else { return }
                let frames = (Int(buf.mDataByteSize) / MemoryLayout<Float>.size) / channels
                let ptr = mData.assumingMemoryBound(to: Float.self)

                for f in 0..<frames {
                    let base = f * channels
                    let (hL, hR) = nextHapticFrame()
                    ptr[base + 0] = 0 // Keep controller speaker/headphone silent
                    ptr[base + 1] = 0
                    ptr[base + 2] = hL // Channel 3 = Left Haptic Voice-Coil
                    ptr[base + 3] = hR // Channel 4 = Right Haptic Voice-Coil
                    for extra in 4..<channels { ptr[base + extra] = 0 }
                    localPeakL = max(localPeakL, abs(hL))
                    localPeakR = max(localPeakR, abs(hR))
                }
            } else if bufList.count >= 4 {
                // Non-interleaved 4 separate buffers: [0]=spkrL, [1]=spkrR, [2]=hapticL, [3]=hapticR
                guard let d0 = bufList[0].mData,
                      let d1 = bufList[1].mData,
                      let d2 = bufList[2].mData,
                      let d3 = bufList[3].mData else { return }
                let frames = Int(bufList[2].mDataByteSize) / MemoryLayout<Float>.size
                let p0 = d0.assumingMemoryBound(to: Float.self)
                let p1 = d1.assumingMemoryBound(to: Float.self)
                let p2 = d2.assumingMemoryBound(to: Float.self)
                let p3 = d3.assumingMemoryBound(to: Float.self)

                for f in 0..<frames {
                    let (hL, hR) = nextHapticFrame()
                    p0[f] = 0
                    p1[f] = 0
                    p2[f] = hL
                    p3[f] = hR
                    localPeakL = max(localPeakL, abs(hL))
                    localPeakR = max(localPeakR, abs(hR))
                }
            }

            let decayedL = max(localPeakL, self.peakLeft * 0.85)
            let decayedR = max(localPeakR, self.peakRight * 0.85)
            self.peakLeft = decayedL < 0.002 ? 0 : decayedL
            self.peakRight = decayedR < 0.002 ? 0 : decayedR
        }

        guard status == noErr, let validOutID = outProcID else {
            throw makeCoreAudioError(
                L10n.t(
                    en: "DualSense audio output IOProc failed (OSStatus \(status))",
                    de: "DualSense Audio-Output IOProc fehlgeschlagen (OSStatus \(status))",
                    fr: "Échec de l'IOProc de sortie audio DualSense (OSStatus \(status))"
                ),
                status: status
            )
        }
        self.outputIOProcID = validOutID

        let startStatus = AudioDeviceStart(dualSenseDeviceID, validOutID)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(dualSenseDeviceID, validOutID)
            self.outputIOProcID = nil
            throw makeCoreAudioError(
                L10n.t(
                    en: "DualSense 4-channel audio start failed (OSStatus \(startStatus))",
                    de: "DualSense 4-Kanal Audio-Start fehlgeschlagen (OSStatus \(startStatus))",
                    fr: "Échec du démarrage audio 4 canaux DualSense (OSStatus \(startStatus))"
                ),
                status: startStatus
            )
        }
    }

    private func stopOutputLocked() {
        if let procID = outputIOProcID, dualSenseDeviceID != kAudioObjectUnknown {
            AudioDeviceStop(dualSenseDeviceID, procID)
            AudioDeviceDestroyIOProcID(dualSenseDeviceID, procID)
        }
        outputIOProcID = nil
    }

    private func stopTapLocked() {
        if let procID = tapIOProcID, aggregateTapDeviceID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateTapDeviceID, procID)
            AudioDeviceDestroyIOProcID(aggregateTapDeviceID, procID)
        }
        tapIOProcID = nil

        if aggregateTapDeviceID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateTapDeviceID)
            aggregateTapDeviceID = kAudioObjectUnknown
        }

        if processTapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(processTapID)
            processTapID = kAudioObjectUnknown
        }
    }

    private func startMeterTimerLocked() {
        meterTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: controlQueue)
        timer.schedule(deadline: .now() + 0.08, repeating: 0.08)
        timer.setEventHandler { [weak self] in
            self?.emitStatusLocked()
        }
        timer.resume()
        meterTimer = timer
    }

    private func emitStatusLocked() {
        // Quantize levels to 0.005 steps so silent / imperceptible fluctuations never wake SwiftUI.
        let quantizedL = (peakLeft * 200).rounded() / 200
        let quantizedR = (peakRight * 200).rounded() / 200
        let status = Status(
            dualSenseAudioDeviceFound: dualSenseDeviceID != kAudioObjectUnknown,
            dualSenseDeviceName: dualSenseDeviceID != kAudioObjectUnknown
                ? dualSenseDeviceName
                : L10n.t(
                    en: "No DualSense USB audio found",
                    de: "Kein DualSense USB-Audio gefunden",
                    fr: "Aucun audio USB DualSense détecté"
                ),
            outputChannelCount: dualSenseChannelCount,
            isRunning: isStreaming,
            captureDescription: currentCaptureDesc,
            leftLevel: quantizedL,
            rightLevel: quantizedR,
            lastError: lastError
        )
        guard status != lastEmittedStatus else { return }
        lastEmittedStatus = status
        onStatusChange?(status)
    }

    // MARK: - CoreAudio Property Helpers

    private func translatePIDToAudioProcessObject(_ pid: pid_t) -> AudioObjectID? {
        var mutablePID = pid
        var processObj: AudioObjectID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = withUnsafePointer(to: &mutablePID) { pidPtr in
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                UInt32(MemoryLayout<pid_t>.size),
                pidPtr,
                &size,
                &processObj
            )
        }
        guard status == noErr, processObj != kAudioObjectUnknown else { return nil }
        return processObj
    }

    private func getDeviceStringProperty(_ deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &cfStr)
        guard status == noErr, let unmanaged = cfStr else { return nil }
        return unmanaged.takeRetainedValue() as String
    }

    private func getOutputChannelCount(_ deviceID: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr, size > 0 else {
            return 0
        }
        let rawPtr = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { rawPtr.deallocate() }
        let bufListPtr = rawPtr.assumingMemoryBound(to: AudioBufferList.self)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, bufListPtr) == noErr else {
            return 0
        }
        let buffers = UnsafeMutableAudioBufferListPointer(bufListPtr)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private func getNominalSampleRate(_ deviceID: AudioDeviceID) -> Double? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var rate: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &rate) == noErr else {
            return nil
        }
        return rate
    }

    private func makeCoreAudioError(_ message: String, status: OSStatus) -> NSError {
        NSError(domain: "de.dualsensemac.audio", code: Int(status), userInfo: [NSLocalizedDescriptionKey: message])
    }
}
