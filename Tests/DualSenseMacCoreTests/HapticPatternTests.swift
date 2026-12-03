import Foundation
import Testing
@testable import DualSenseMacCore

@Suite("Haptik-Muster, Skalierung, Randkontakt, Akku-Warnung & Settings")
struct HapticPatternTests {

    @Test("Alle 11 vordefinierten Muster haben Namen, Schritte und passende Profile")
    func allPatternsDefinedAndCharacterized() {
        #expect(HapticPattern.allCases.count == 11)
        for pattern in HapticPattern.allCases {
            #expect(!pattern.displayName.isEmpty)
            #expect(!pattern.subtitle.isEmpty)
            #expect(!pattern.symbolName.isEmpty)
            #expect(!pattern.steps.isEmpty)
            #expect(pattern.totalDurationMS > 0)
        }

        // .confirm: zwei kräftige kurze Stöße ~220/220, 45 ms, Pause 50 ms, 220/220, 45 ms
        let confirm = HapticPattern.confirm.steps
        #expect(confirm.count == 2)
        #expect(confirm[0] == HapticStep(left: 220, right: 220, durationMS: 45, pauseMS: 50))
        #expect(confirm[1] == HapticStep(left: 220, right: 220, durationMS: 45, pauseMS: 0))
        #expect(HapticPattern.confirm.totalDurationMS == 140)

        // .tab: kräftiger Stoß rechts-betont ~120/230, 55 ms
        let tab = HapticPattern.tab.steps
        #expect(tab.count == 1)
        #expect(tab[0] == HapticStep(left: 120, right: 230, durationMS: 55, pauseMS: 0))
        #expect(tab[0].right > tab[0].left)

        // .modeSwitch: 3 aufsteigende Stufen
        let mode = HapticPattern.modeSwitch.steps
        #expect(mode.count == 3)
        #expect(mode[0].left < mode[1].left && mode[1].left < mode[2].left)
        #expect(mode[0].right < mode[1].right && mode[1].right < mode[2].right)

        // .error: zweimal lang-tief links
        let err = HapticPattern.error.steps
        #expect(err.count == 2)
        #expect(err.allSatisfy { $0.left > $0.right && $0.durationMS >= 100 })

        // .voiceStart ansteigend, .voiceStop abfallend
        let vs = HapticPattern.voiceStart.steps
        let ve = HapticPattern.voiceStop.steps
        #expect(vs.count == 2 && vs[0].right < vs[1].right)
        #expect(ve.count == 2 && ve[0].right > ve[1].right)

        // .macroDone: Doppel-Tick
        #expect(HapticPattern.macroDone.steps.count == 2)

        // .edge: leichter als .tick und .click
        let edge = HapticPattern.edge.steps[0]
        let tick = HapticPattern.tick.steps[0]
        let click = HapticPattern.click.steps[0]
        #expect(edge.right < tick.right && tick.right < click.right)
        #expect(edge.durationMS <= tick.durationMS)

        // .lowBattery: drei langsame Pulse
        let low = HapticPattern.lowBattery.steps
        #expect(low.count == 3)
        #expect(low.allSatisfy { $0.durationMS >= 100 })
    }

    @Test("Globaler Intensitätsfaktor 0.3…1.5 skaliert sauber und klemmt auf 0…255")
    func intensityScalingAndClamping() {
        #expect(HapticPattern.clampIntensity(0.1) == 0.3)
        #expect(HapticPattern.clampIntensity(2.5) == 1.5)
        #expect(HapticPattern.clampIntensity(.nan) == 1.0)
        #expect(HapticPattern.clampIntensity(.infinity) == 1.0)

        // 220 * 1.5 = 330 → clamped to 255
        let loudConfirm = HapticPattern.confirm.scaledSteps(intensity: 1.5)
        #expect(loudConfirm[0].left == 255)
        #expect(loudConfirm[0].right == 255)
        #expect(loudConfirm[0].durationMS == 45)
        #expect(loudConfirm[0].pauseMS == 50)

        // 220 * 0.3 = 66
        let softConfirm = HapticPattern.confirm.scaledSteps(intensity: 0.3)
        #expect(softConfirm[0].left == 66)
        #expect(softConfirm[0].right == 66)

        // Values outside 0.3...1.5 are clamped before scaling
        #expect(HapticPattern.confirm.scaledSteps(intensity: 0.0) == softConfirm)
        #expect(HapticPattern.confirm.scaledSteps(intensity: 5.0) == loudConfirm)
    }

    @Test("HID-Rumble-Timeline fügt Pausen ein und gibt am Ende immer Audio-Haptik frei")
    func hidTimelineReleasesAudioHaptics() {
        #expect(HapticTimelineBuilder.buildHIDTimeline(for: []).isEmpty)

        let confirmTimeline = HapticTimelineBuilder.buildHIDTimeline(for: HapticPattern.confirm.steps)
        #expect(confirmTimeline == [
            HapticRumbleEvent(offsetMS: 0, action: .rumble(left: 220, right: 220)),
            HapticRumbleEvent(offsetMS: 45, action: .rumble(left: 0, right: 0)),
            HapticRumbleEvent(offsetMS: 95, action: .rumble(left: 220, right: 220)),
            HapticRumbleEvent(offsetMS: 140, action: .releaseForAudioHaptics)
        ])

        // Every predefined pattern must finish with .releaseForAudioHaptics at its total duration
        for pattern in HapticPattern.allCases {
            let timeline = HapticTimelineBuilder.buildHIDTimeline(for: pattern.steps)
            #expect(timeline.last == HapticRumbleEvent(offsetMS: pattern.totalDurationMS, action: .releaseForAudioHaptics))
        }
    }

    @Test("CursorEdgeHapticTracker feuert einmal pro Randkontakt und respektiert 400 ms Cooldown")
    func cursorEdgeTracker() {
        var tracker = CursorEdgeHapticTracker()

        // First hit at left edge → triggers
        #expect(tracker.recordMove(dx: -5, dy: 0, clampedEdges: .left, now: 1.0) == true)
        // Continued pushing against left edge → does NOT re-trigger
        #expect(tracker.recordMove(dx: -5, dy: 0, clampedEdges: .left, now: 1.05) == false)
        #expect(tracker.recordMove(dx: -5, dy: 0, clampedEdges: .left, now: 2.0) == false)

        // Sliding purely vertically along left edge keeps left contact active
        #expect(tracker.recordMove(dx: 0, dy: 4, clampedEdges: [], now: 2.1) == false)
        #expect(tracker.recordMove(dx: -1, dy: 4, clampedEdges: .left, now: 2.2) == false)

        // Move away from left edge, then hit again within 400 ms cooldown (last trigger was 1.0 → move away at 1.1, hit at 1.2)
        var fastTracker = CursorEdgeHapticTracker()
        #expect(fastTracker.recordMove(dx: -5, dy: 0, clampedEdges: .left, now: 1.0) == true)
        #expect(fastTracker.recordMove(dx: 5, dy: 0, clampedEdges: [], now: 1.1) == false)
        #expect(fastTracker.recordMove(dx: -5, dy: 0, clampedEdges: .left, now: 1.25) == false) // 250 ms < 400 ms
        // Still holding after cooldown expires → does not spuriously fire without leaving edge
        #expect(fastTracker.recordMove(dx: -5, dy: 0, clampedEdges: .left, now: 1.6) == false)
        // Leave and re-hit after >= 400 ms → fires
        #expect(fastTracker.recordMove(dx: 5, dy: 0, clampedEdges: [], now: 1.65) == false)
        #expect(fastTracker.recordMove(dx: -5, dy: 0, clampedEdges: .left, now: 1.7) == true)

        // Hitting a second perpendicular edge (corner) after cooldown triggers
        #expect(fastTracker.recordMove(dx: 0, dy: -5, clampedEdges: .top, now: 2.2) == true)
        #expect(fastTracker.recordMove(dx: 0, dy: -5, clampedEdges: .top, now: 2.8) == false)
    }

    @Test("LowBatteryHapticTracker warnt einmalig unter 15 % bei verfügbarem Akkustand")
    func lowBatteryTracker() {
        var tracker = LowBatteryHapticTracker()

        // Unavailable battery (nil or 0) never alerts
        #expect(tracker.update(batteryPercent: nil, isCharging: false) == false)
        #expect(tracker.update(batteryPercent: 0, isCharging: false) == false)

        // Healthy battery or exact 15 % does not alert
        #expect(tracker.update(batteryPercent: 35, isCharging: false) == false)
        #expect(tracker.update(batteryPercent: 15, isCharging: false) == false)

        // Charging suppresses alert even below 15 %
        #expect(tracker.update(batteryPercent: 10, isCharging: true) == false)

        // Dropping below 15 % while not charging alerts once
        #expect(tracker.update(batteryPercent: 10, isCharging: false) == true)
        #expect(tracker.update(batteryPercent: 10, isCharging: false) == false)
        #expect(tracker.update(batteryPercent: 5, isCharging: false) == false)

        // Recharging to >= 20 % re-arms the tracker
        #expect(tracker.update(batteryPercent: 25, isCharging: true) == false)
        #expect(tracker.update(batteryPercent: 10, isCharging: false) == true)

        // Disconnect reset allows alerting once again on reconnect with low battery
        tracker.reset()
        #expect(tracker.update(batteryPercent: 5, isCharging: false) == true)

        // Game mode / passthrough (allowAlert: false) defers without consuming the alert
        var deferred = LowBatteryHapticTracker()
        #expect(deferred.update(batteryPercent: 10, isCharging: false, allowAlert: false) == false)
        #expect(deferred.update(batteryPercent: 10, isCharging: false, allowAlert: true) == true)
        #expect(deferred.update(batteryPercent: 10, isCharging: false, allowAlert: true) == false)
    }

    @Test("Haptik-Settings: tolerantes Decoding, Defaults, Clamping & Schalter-Logik")
    func hapticSettingsDecodingAndGating() throws {
        // Old JSON without the new haptic fields falls back to defaults
        let oldJSON = Data(#"{"enabled": true, "hapticFeedback": true, "settingsVersion": 6}"#.utf8)
        let decoded = try JSONDecoder().decode(DesktopControlSettings.self, from: oldJSON)
        #expect(decoded.hapticFeedback == true)
        #expect(decoded.hapticIntensity == 1.0)
        #expect(decoded.hapticOnConfirm == true)
        #expect(decoded.hapticOnVoice == true)
        #expect(decoded.hapticOnEdges == true)
        #expect(decoded.hapticOnBattery == true)

        // Out-of-range intensity in JSON is clamped safely
        let clampedJSON = Data(#"{"hapticIntensity": 9.5, "hapticOnEdges": false}"#.utf8)
        let clamped = try JSONDecoder().decode(DesktopControlSettings.self, from: clampedJSON)
        #expect(clamped.hapticIntensity == 1.5)
        #expect(clamped.hapticOnEdges == false)

        // Roundtrip
        var custom = DesktopControlSettings()
        custom.hapticIntensity = 0.75
        custom.hapticOnConfirm = false
        custom.hapticOnVoice = false
        custom.hapticOnEdges = false
        custom.hapticOnBattery = false
        let encoded = try JSONEncoder().encode(custom)
        let roundTripped = try JSONDecoder().decode(DesktopControlSettings.self, from: encoded)
        #expect(roundTripped.hapticIntensity == 0.75)
        #expect(roundTripped.hapticOnConfirm == false)
        #expect(roundTripped.hapticOnVoice == false)
        #expect(roundTripped.hapticOnEdges == false)
        #expect(roundTripped.hapticOnBattery == false)

        // Gating logic
        #expect(custom.shouldPlayHaptic(.confirm) == false)
        #expect(custom.shouldPlayHaptic(.tab) == false)
        #expect(custom.shouldPlayHaptic(.voiceStart) == false)
        #expect(custom.shouldPlayHaptic(.voiceStop) == false)
        #expect(custom.shouldPlayHaptic(.error, isVoiceContext: true) == false)
        #expect(custom.shouldPlayHaptic(.error, isVoiceContext: false) == true)
        #expect(custom.shouldPlayHaptic(.edge) == false)
        #expect(custom.shouldPlayHaptic(.lowBattery) == false)
        #expect(custom.shouldPlayHaptic(.click) == true)
        #expect(custom.shouldPlayHaptic(.tick) == true)
        #expect(custom.shouldPlayHaptic(.macroDone) == true)

        // Master switch off disables everything
        custom.hapticFeedback = false
        for pattern in HapticPattern.allCases {
            #expect(custom.shouldPlayHaptic(pattern) == false)
        }
    }
}
