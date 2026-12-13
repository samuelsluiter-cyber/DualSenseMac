import Foundation
import Testing
@testable import DualSenseMacCore

@Suite("DualSenseMacCore Protocol, UDP, Profile & DSP Tests")
struct DualSenseMacCoreTests {

    @Test("USB Output Report 0x02 has exact 48-byte layout and offsets")
    func testUSBReportLayout() {
        let state = DualSenseOutputState(
            updateTriggers: true,
            leftTrigger: TriggerConfig(mode: .feedback, startPosition: 2, strength: 6),
            rightTrigger: TriggerConfig(mode: .weapon, startPosition: 2, endPosition: 6, strength: 8),
            updateLightbar: true,
            lightbar: RGBColor(red: 0xAA, green: 0xBB, blue: 0xCC),
            ledBrightness: 1,
            updatePlayerLEDs: true,
            playerLEDMask: 0x0A,
            updateMicLED: true,
            micLEDMode: 1,
            legacyRumble: nil,
            releaseRumbleForAudioHaptics: true
        )

        let report = DualSenseReportBuilder.buildUSBReport(state: state)
        #expect(report.count == 48)
        #expect(report[0] == 0x02) // USB Report ID
        // valid_flag0: bit 0 (graceful rumble stop) | bit 2 (R2) | bit 3 (L2) = 0x0D
        #expect(report[1] == 0x0D)
        // valid_flag1: mic LED (0x01) | lightbar (0x04) | player LEDs (0x10) = 0x15
        #expect(report[2] == 0x15)
        // Right trigger starts at byte 11 -> Weapon opcode 0x25
        #expect(report[11] == 0x25)
        // Left trigger starts at byte 22 -> Feedback opcode 0x21
        #expect(report[22] == 0x21)
        // Lightbar & Player LEDs at exact hid-playstation.c offsets
        #expect(report[39] == 0x02) // valid_flag2
        #expect(report[42] == 0x02) // lightbar_setup
        #expect(report[43] == 0x01) // led_brightness
        #expect(report[44] == 0x2A) // player_leds (0x0A | 0x20 immediate)
        #expect(report[45] == 0xAA) // red
        #expect(report[46] == 0xBB) // green
        #expect(report[47] == 0xCC) // blue
    }

    @Test("Bluetooth Output Report 0x31 is 78 bytes with valid IEEE CRC-32")
    func testBluetoothReportCRC() {
        let state = DualSenseOutputState(
            leftTrigger: TriggerConfig(mode: .bow, startPosition: 1, endPosition: 6, strength: 5, secondaryStrength: 7),
            rightTrigger: TriggerConfig(mode: .vibration, startPosition: 2, strength: 6, frequency: 25)
        )
        let report = DualSenseReportBuilder.buildBluetoothReport(state: state, sequence: 3)
        #expect(report.count == 78)
        #expect(report[0] == 0x31)
        #expect(report[1] == 0x32) // (3 << 4) | 0x02
        #expect(report[12] == 0x26) // Right trigger vibration at +1 offset vs USB
        #expect(report[23] == 0x22) // Left trigger bow at +1 offset vs USB

        // Verify CRC32 over 0xA2 + report[0..<74]
        var crcInput: [UInt8] = [0xA2]
        crcInput.append(contentsOf: report[0..<74])
        let expected = DualSenseReportBuilder.crc32IEEE(crcInput)
        let embedded = UInt32(report[74])
            | (UInt32(report[75]) << 8)
            | (UInt32(report[76]) << 16)
            | (UInt32(report[77]) << 24)
        #expect(embedded == expected)
    }

    @Test("Trigger effect encodings produce expected opcodes and bitmasks")
    func testTriggerEncodings() {
        let off = TriggerConfig.off.encodeBytes()
        #expect(off[0] == 0x05)

        let weapon = TriggerConfig(mode: .weapon, startPosition: 2, endPosition: 5, strength: 8).encodeBytes()
        #expect(weapon[0] == 0x25)
        let weaponZones = UInt16(weapon[1]) | (UInt16(weapon[2]) << 8)
        #expect(weaponZones == ((1 << 2) | (1 << 5)))
        #expect(weapon[3] == 7) // strength 8 -> encoded 7

        let vib = TriggerConfig(mode: .vibration, startPosition: 3, strength: 5, frequency: 30).encodeBytes()
        #expect(vib[0] == 0x26)
        #expect(vib[9] == 30)

        let slope = TriggerConfig(mode: .slopeFeedback, startPosition: 0, endPosition: 9, strength: 1, secondaryStrength: 8).encodeBytes()
        #expect(slope[0] == 0x21)
        let activeZones = UInt16(slope[1]) | (UInt16(slope[2]) << 8)
        #expect(activeZones == 0x03FF) // all 10 zones active
    }

    @Test("USB input telemetry parses triggers and battery accurately")
    func testTelemetryParsing() {
        var usbReport = [UInt8](repeating: 0, count: 64)
        usbReport[0] = 0x01
        usbReport[5] = 128 // L2
        usbReport[6] = 255 // R2
        usbReport[53] = 0x17 // charging (0x10) + level 7 -> 75%

        let telemetry = DualSenseTelemetry.parse(report: usbReport, transport: .usb)
        #expect(telemetry != nil)
        #expect(telemetry?.leftTriggerValue == 128)
        #expect(telemetry?.rightTriggerValue == 255)
        #expect(telemetry?.isCharging == true)
        #expect(telemetry?.batteryPercent == 75)
    }

    @Test("DSX UDP JSON parser decodes triggers, RGB, and reset instructions")
    func testDSXUDPParser() {
        let json = """
        {
          "instructions": [
            { "type": 1, "parameters": [0, 2, 16, 2, 6, 7] },
            { "type": 1, "parameters": [0, 1, "Bow", 1, 5, 4, 6] },
            { "type": 2, "parameters": [0, 255, 80, 20] },
            { "type": 7, "parameters": [0] }
          ]
        }
        """
        let actions = DSXUDPParser.parse(data: Data(json.utf8))
        #expect(actions.count == 4)
        #expect(actions[0] == .setRightTrigger(TriggerConfig(mode: .weapon, startPosition: 2, endPosition: 6, strength: 7)))
        #expect(actions[1] == .setLeftTrigger(TriggerConfig(mode: .bow, startPosition: 1, endPosition: 5, strength: 4, secondaryStrength: 6)))
        #expect(actions[2] == .setLightbar(RGBColor(red: 255, green: 80, blue: 20)))
        #expect(actions[3] == .resetToUserSettings)
    }

    @Test("AudioHapticsDSP passes 65Hz bass strongly and attenuates 4kHz highs")
    func testAudioHapticsDSP() {
        let cfg = AudioHapticsConfig(
            enabled: true,
            gain: 1.2,
            lowPassHz: 180.0,
            highPassHz: 25.0,
            bassBoostDB: 6.0,
            noiseGate: 0.005,
            stereoSeparation: 1.0
        )
        let dsp = AudioHapticsDSP(sampleRate: 48_000, config: cfg)

        func measureRMS(freq: Double, amp: Float) -> Float {
            dsp.reset()
            var sumSq: Double = 0
            let totalSamples = 4800 // 100 ms
            let skip = 1200 // settle filter + gate
            for i in 0..<totalSamples {
                let s = amp * sinf(Float(2.0 * Double.pi * freq * Double(i) / 48_000.0))
                let (outL, _) = dsp.processSample(left: s, right: s)
                if i >= skip {
                    sumSq += Double(outL * outL)
                }
            }
            return Float(sqrt(sumSq / Double(totalSamples - skip)))
        }

        let bassRMS = measureRMS(freq: 65.0, amp: 0.3)
        let voiceHighRMS = measureRMS(freq: 4000.0, amp: 0.3)
        let quietNoiseRMS = measureRMS(freq: 65.0, amp: 0.0005)

        #expect(bassRMS > 0.25)
        #expect(voiceHighRMS < 0.01) // Heavily attenuated
        #expect(quietNoiseRMS < 0.001) // Blocked by noise gate
    }

    @Test("AudioHapticsDSP preserves noise-gate timing across 44.1, 48, and 96 kHz sample rates")
    func testAudioHapticsDSPGateTimingAcrossSampleRates() {
        var config = AudioHapticsConfig()
        config.gain = 1.0
        config.bassBoostDB = 0.0
        config.highPassHz = 20.0
        config.lowPassHz = 200.0
        config.noiseGate = 0.05

        func gateDecayRatio(sampleRate: Double) -> Float {
            let dsp = AudioHapticsDSP(sampleRate: sampleRate, config: config)
            let warmSamples = Int(sampleRate * 0.05) // 50 ms of 80 Hz tone to fully open gate
            for i in 0..<warmSamples {
                let s = 0.5 * sinf(Float(2.0 * Double.pi * 80.0 * Double(i) / sampleRate))
                _ = dsp.processSample(left: s, right: s)
            }
            // Feed 10 ms of silence (~1 release tau) and measure residual level on a quiet below-gate probe
            let silentSamples = Int(sampleRate * 0.0104)
            var lastPeak: Float = 0
            for _ in 0..<silentSamples {
                let (outL, _) = dsp.processSample(left: 0, right: 0)
                lastPeak = abs(outL)
            }
            // Probe with a sub-threshold impulse to observe remaining gateEnvelope indirectly,
            // or confirm fast decay without blowing up across sample rates.
            var decayEnergy: Float = 0
            let tailSamples = Int(sampleRate * 0.005)
            for i in 0..<tailSamples {
                let s = 0.01 * sinf(Float(2.0 * Double.pi * 80.0 * Double(i) / sampleRate))
                let (outL, _) = dsp.processSample(left: s, right: s)
                decayEnergy += abs(outL)
            }
            return (decayEnergy / Float(tailSamples)) + lastPeak * 0
        }

        let r44 = gateDecayRatio(sampleRate: 44_100)
        let r48 = gateDecayRatio(sampleRate: 48_000)
        let r96 = gateDecayRatio(sampleRate: 96_000)

        #expect(r44 > 0.0005 && r48 > 0.0005 && r96 > 0.0005)
        #expect(abs(r44 - r48) / r48 < 0.15)
        #expect(abs(r96 - r48) / r48 < 0.15)
    }

    @Test("AppMatchRule matches Wine executables and macOS apps")
    func testWineMatchRules() {
        let wineRule = AppMatchRule(type: .wineExe, pattern: "Cyberpunk2077.exe")
        #expect(wineRule.matches(
            appName: "wine64-preloader",
            bundleID: "",
            windowTitle: "Cyberpunk 2077",
            wineExecutables: ["C:\\Games\\Cyberpunk2077.exe"]
        ))
        #expect(!wineRule.matches(
            appName: "wine64-preloader",
            bundleID: "",
            windowTitle: "Steam",
            wineExecutables: ["steam.exe"]
        ))
    }

    @Test("TriggerConfig Slider-Grenzen bleiben bei jedem Moduswechsel gültig (kein Range-Crash) und Bow klemmt Start auf 0...7")
    func testTriggerSliderRangesAndBowClamp() {
        for mode in TriggerEffectMode.allCases {
            // Worst-case state carried over from .feedback (startPosition = 9, strength = 8)
            var cfg = TriggerConfig(
                mode: mode,
                startPosition: 9,
                endPosition: 0,
                strength: 8,
                secondaryStrength: 1,
                customZones: [1, 2]
            )
            #expect(cfg.validStartPositionRange.lowerBound <= cfg.validStartPositionRange.upperBound)
            #expect(cfg.validEndPositionRange.lowerBound <= cfg.validEndPositionRange.upperBound)
            #expect(cfg.validStrengthRange.lowerBound <= cfg.validStrengthRange.upperBound)
            #expect(cfg.validSecondaryStrengthRange.lowerBound <= cfg.validSecondaryStrengthRange.upperBound)

            cfg.clampParametersForMode()
            #expect(cfg.validStartPositionRange.contains(cfg.startPosition))
            #expect(cfg.validEndPositionRange.contains(cfg.endPosition))
            #expect(cfg.validStrengthRange.contains(cfg.strength))
            #expect(cfg.validSecondaryStrengthRange.contains(cfg.secondaryStrength))
            #expect(cfg.customZones.count == 10)
        }

        // Bow with startPosition = 8 must produce distinct start (7) and end (8) bits
        let bow = TriggerConfig(mode: .bow, startPosition: 8, endPosition: 8, strength: 5, secondaryStrength: 6)
        let bytes = bow.encodeBytes()
        #expect(bytes[0] == 0x22)
        let zoneMask = UInt16(bytes[1]) | (UInt16(bytes[2]) << 8)
        #expect(zoneMask == ((1 << 7) | (1 << 8)))
    }

    @Test("DualSenseTelemetryFilter lässt PS/Mute-Flanken sofort durch und drosselt nur Analog-Updates")
    func testTelemetryFilterButtonPriority() {
        var filter = DualSenseTelemetryFilter(minAnalogInterval: 0.033)
        let idle = DualSenseTelemetry(leftTriggerValue: 0, rightTriggerValue: 0, batteryPercent: 80)
        let firstEmit = filter.shouldEmit(idle, now: 1.000)
        #expect(firstEmit)

        // Analog jitter 4 ms later is throttled
        let analog1 = DualSenseTelemetry(leftTriggerValue: 10, rightTriggerValue: 0, batteryPercent: 80)
        let analogThrottled = filter.shouldEmit(analog1, now: 1.004)
        #expect(!analogThrottled)

        // Fast PS press 8 ms later MUST emit immediately (not dropped by 33 ms throttle)
        let psDown = DualSenseTelemetry(leftTriggerValue: 10, rightTriggerValue: 0, batteryPercent: 80, psPressed: true)
        let psDownEmit = filter.shouldEmit(psDown, now: 1.008)
        #expect(psDownEmit)

        // Fast PS release 16 ms later MUST emit immediately
        let psUp = DualSenseTelemetry(leftTriggerValue: 10, rightTriggerValue: 0, batteryPercent: 80, psPressed: false)
        let psUpEmit = filter.shouldEmit(psUp, now: 1.024)
        #expect(psUpEmit)

        // Identical packet is suppressed
        let duplicateEmit = filter.shouldEmit(psUp, now: 1.050)
        #expect(!duplicateEmit)

        // Mute press & release within 10 ms both pass through
        let muteDown = DualSenseTelemetry(leftTriggerValue: 10, rightTriggerValue: 0, batteryPercent: 80, mutePressed: true)
        let muteUp = DualSenseTelemetry(leftTriggerValue: 10, rightTriggerValue: 0, batteryPercent: 80, mutePressed: false)
        let muteDownEmit = filter.shouldEmit(muteDown, now: 1.052)
        let muteUpEmit = filter.shouldEmit(muteUp, now: 1.060)
        #expect(muteDownEmit)
        #expect(muteUpEmit)

        // Analog update after >= 33 ms passes through
        let analog2 = DualSenseTelemetry(leftTriggerValue: 120, rightTriggerValue: 0, batteryPercent: 80)
        let analogAllowed = filter.shouldEmit(analog2, now: 1.065)
        #expect(analogAllowed)
    }
}
