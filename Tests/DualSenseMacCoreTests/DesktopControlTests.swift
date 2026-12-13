import Foundation
import Testing
@testable import DualSenseMacCore

@Suite("Mac-Steuerung: Stick-Mathe, Belegung & Persistenz")
struct DesktopControlTests {

    @Test("Totzone schluckt kleine Ausschläge und skaliert ab Rand weich")
    func deadzone() {
        let inside = StickMath.applyDeadzone(x: 0.05, y: 0.05, deadzone: 0.12)
        #expect(inside.x == 0 && inside.y == 0)

        let full = StickMath.applyDeadzone(x: 1, y: 0, deadzone: 0.12)
        #expect(abs(full.x - 1) < 1e-9)

        let justOutside = StickMath.applyDeadzone(x: 0.13, y: 0, deadzone: 0.12)
        #expect(justOutside.x > 0 && justOutside.x < 0.02)
    }

    @Test("Cursor-Geschwindigkeit: Richtung, Bildschirm-Y nach unten, Präzision/Turbo")
    func velocity() {
        let settings = DesktopControlSettings(cursorSpeed: 1000, curveExponent: 1, deadzone: 0, rimAcceleration: 0)
        let up = StickMath.cursorVelocity(x: 0, y: 1, settings: settings)
        #expect(abs(up.dy + 1000) < 1e-6) // stick up = cursor moves up (negative screen Y)
        #expect(abs(up.dx) < 1e-6)

        let precision = StickMath.speedMultiplier(precision: 1, turbo: 0, settings: settings)
        #expect(abs(precision - settings.precisionFactor) < 1e-9)
        let turbo = StickMath.speedMultiplier(precision: 0, turbo: 1, settings: settings)
        #expect(abs(turbo - settings.turboFactor) < 1e-9)
        #expect(StickMath.speedMultiplier(precision: 0, turbo: 0, settings: settings) == 1)
    }

    @Test("Kurve macht kleine Ausschläge feiner, volle Auslenkung bleibt voll")
    func curve() {
        let half = StickMath.applyCurve(x: 0.5, y: 0, exponent: 2)
        #expect(abs(half.x - 0.25) < 1e-9)
        let full = StickMath.applyCurve(x: 1, y: 0, exponent: 2)
        #expect(abs(full.x - 1) < 1e-9)
    }

    @Test("Rand-Beschleunigung greift erst nach Haltezeit")
    func rimAcceleration() {
        let settings = DesktopControlSettings(cursorSpeed: 1000, curveExponent: 1, deadzone: 0, rimAcceleration: 1)
        let start = StickMath.cursorVelocity(x: 1, y: 0, settings: settings, rimTime: 0)
        let later = StickMath.cursorVelocity(x: 1, y: 0, settings: settings, rimTime: 2)
        #expect(abs(start.dx - 1000) < 1e-6)
        #expect(abs(later.dx - 2000) < 1e-6)
    }

    @Test("Jede Taste hat genau eine Standardbelegung")
    func defaultBindingsComplete() {
        let buttons = ButtonBinding.defaults.map(\.button)
        #expect(Set(buttons).count == buttons.count)
        #expect(Set(buttons) == Set(ControllerButton.allCases))
    }

    @Test("Einstellungen überleben Roundtrip inkl. eigener Shortcuts und Apps")
    func roundTrip() throws {
        var settings = DesktopControlSettings()
        settings.cursorSpeed = 2222
        settings.setBinding(ButtonBinding(.triangle, tap: .keyCombo(KeyCombo(17, command: true, shift: true)), hold: .openApp(path: "/Applications/Safari.app")))
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(DesktopControlSettings.self, from: data)
        #expect(decoded == settings)
    }

    @Test("Alte/teilweise Settings-Datei wird tolerant mit Standardwerten ergänzt")
    func tolerantDecoding() throws {
        let json = #"{"cursorSpeed": 900, "bindings": [{"button":"cross","tap":{"rightClick":{}},"hold":{"none":{}},"layer":{"none":{}}}]}"#
        let decoded = try JSONDecoder().decode(DesktopControlSettings.self, from: Data(json.utf8))
        #expect(decoded.cursorSpeed == 900)
        #expect(decoded.enabled == true)
        #expect(decoded.bindings.count == ControllerButton.allCases.count)
        #expect(decoded.binding(for: .cross).tap == .rightClick)
        #expect(decoded.binding(for: .square).tap == .rightClick) // default filled in
    }

    @Test("Bildschirmtastatur hat QWERTZ-Layout mit Umlauten")
    func keyboardLayout() {
        let rows = OnScreenKeyboardLayout.rows(symbols: false)
        #expect(rows.count == 5)
        #expect(rows[1].contains(.character("z")))
        #expect(rows[2].contains(.character("ä")))
        #expect(rows.last?.contains(.space) == true)
    }

    @Test("Entsperr-Folge: nur exaktes Ende zählt, mindestens 4 Tasten")
    func unlockSequence() {
        let seq: [ControllerButton] = [.dpadUp, .dpadUp, .dpadDown, .dpadDown, .cross]
        #expect(UnlockSequenceMatcher.matches(recent: [.circle, .dpadUp, .dpadUp, .dpadDown, .dpadDown, .cross], sequence: seq))
        #expect(!UnlockSequenceMatcher.matches(recent: [.dpadUp, .dpadDown, .dpadDown, .cross], sequence: seq))
        #expect(!UnlockSequenceMatcher.matches(recent: [.dpadUp, .dpadUp, .dpadDown, .dpadDown, .cross, .circle], sequence: seq))
        #expect(!UnlockSequenceMatcher.matches(recent: [.cross, .cross, .cross], sequence: [.cross, .cross, .cross]))
    }

    @Test("Neue Felder (Scroll-Kurve, Entsperren) haben sichere Standardwerte in alten Dateien")
    func newFieldDefaults() throws {
        let decoded = try JSONDecoder().decode(DesktopControlSettings.self, from: Data(#"{"scrollSpeed": 300}"#.utf8))
        #expect(decoded.scrollSpeed == 300)
        #expect(decoded.unlockEnabled == false)
        #expect(decoded.unlockSequence.count >= 4)
        #expect(decoded.scrollCurve > 1)
    }

    @Test("PS- und Mute-Taste werden aus dem USB-HID-Report gelesen")
    func psAndMuteFromHID() {
        var report = [UInt8](repeating: 0, count: 64)
        report[0] = 0x01
        report[10] = 0x05 // PS + mute
        let t = DualSenseTelemetry.parse(report: report, transport: .usb)
        #expect(t?.psPressed == true)
        #expect(t?.mutePressed == true)
        report[10] = 0x02 // only touchpad click
        let t2 = DualSenseTelemetry.parse(report: report, transport: .usb)
        #expect(t2?.psPressed == false && t2?.mutePressed == false)
    }

    @Test("PS im Spiel: Standard Home, Auswahl überlebt Speichern")
    func gamePSTap() throws {
        let old = try JSONDecoder().decode(DesktopControlSettings.self, from: Data("{}".utf8))
        #expect(old.gamePSTap == .gameHome)
        var s = DesktopControlSettings()
        s.gamePSTap = .media(.playPause)
        let back = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(s))
        #expect(back.gamePSTap == .media(.playPause))
    }

    @Test("Voice Push-to-Talk startet sofort beim Drücken – auch bei altem Hold-Binding")
    func voiceImmediatePressPolicy() {
        let muteDefault = ButtonBinding.defaults.first { $0.button == .mute }!
        #expect(muteDefault.tap == .voiceInput)
        #expect(muteDefault.hold == .none)

        // Saved JSON from older version may still have hold: .media(.mute) on Mute or any other button
        for button in [ControllerButton.mute, .l3, .dpadDown] {
            let legacy = ButtonBinding(button, tap: .voiceInput, hold: .media(.mute), layer: .media(.playPause))
            #expect(VoicePushToTalkPolicy.shouldStartImmediatelyOnPress(binding: legacy))
            #expect(!VoicePushToTalkPolicy.shouldTriggerHold(binding: legacy, hasActiveMomentary: true))
            #expect(!VoicePushToTalkPolicy.shouldTriggerHold(binding: legacy, hasActiveMomentary: false))
        }

        // Normal button with hold still waits for hold / release
        let options = ButtonBinding(.options, tap: .spotlight, hold: .fullscreen)
        #expect(!VoicePushToTalkPolicy.shouldStartImmediatelyOnPress(binding: options))
        #expect(VoicePushToTalkPolicy.shouldTriggerHold(binding: options, hasActiveMomentary: false))
    }

    @Test("Voice Push-to-Talk (>= 0.4 s) vs. Toggle (< 0.4 s) auf mute, l3, dpadDown")
    func voiceTriggerMachinePushToTalkAndToggle() {
        for button in [ControllerButton.mute, .l3, .dpadDown] {
            var machine = VoiceTriggerMachine()

            // Push-to-talk: press starts, hold >= 0.4 s, release stops
            #expect(machine.handlePress(button: button, isRecording: false, isBusy: false, now: 10.0) == .startRecording)
            if case .stopRecording(let held) = machine.handleRelease(button: button, now: 10.4) {
                #expect(abs(held - 0.4) < 1e-6)
            } else {
                Issue.record("Expected push-to-talk stop for >= 0.4 s hold on \(button.rawValue)")
            }
            // Extra release is ignored
            #expect(machine.handleRelease(button: button, now: 11.0) == .ignore)

            // Short tap (< 0.4 s): toggle keeps recording until next press
            #expect(machine.handlePress(button: button, isRecording: false, isBusy: false, now: 20.0) == .startRecording)
            if case .keepRecordingToggle(let held) = machine.handleRelease(button: button, now: 20.15) {
                #expect(abs(held - 0.15) < 1e-6)
            } else {
                Issue.record("Expected toggle keep-recording for short tap on \(button.rawValue)")
            }

            // Next press stops recording; releasing that stop-press (even after > 0.4 s) must be ignored
            #expect(machine.handlePress(button: button, isRecording: true, isBusy: false, now: 23.0) == .stopRecording)
            #expect(machine.handleRelease(button: button, now: 23.8) == .ignore)
        }
    }

    @Test("VoiceAudioDSP normalisiert leise Aufnahme auf Peak ~0.5 (max. 20x) und wendet Schwelle auf Roh-Peak an")
    func voiceAudioNormalizationAndSilenceGate() {
        func makePCM(_ samples: [Int16]) -> Data {
            var data = Data(capacity: samples.count * 2)
            for s in samples {
                var le = s.littleEndian
                withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
            }
            return data
        }

        // Silence gate checks RAW peak RMS (0.0015) before normalization
        #expect(!VoiceAudioDSP.shouldAcceptRecording(duration: 1.0, rawPeakRMS: 0.0014))
        #expect(!VoiceAudioDSP.shouldAcceptRecording(duration: 0.30, rawPeakRMS: 0.05))
        #expect(VoiceAudioDSP.shouldAcceptRecording(duration: 1.0, rawPeakRMS: 0.0015))

        // Quiet signal: peak 0.05 (1638) -> gain 10x -> peak ~0.5
        let quiet = makePCM([0, 1638, -1638, 819])
        let normQuiet = VoiceAudioDSP.normalizeInt16PCM(quiet, targetPeak: 0.5, maxGain: 20.0)
        #expect(abs(normQuiet.gain - 10.0) < 0.02)
        let newPeak = VoiceAudioDSP.peakAmplitude(int16PCM: normQuiet.pcm)
        #expect(abs(newPeak - 0.5) < 0.005)

        // Very quiet signal: peak 0.01 (328) -> capped at maxGain 20x -> peak ~0.2
        let veryQuiet = makePCM([328, -328])
        let normVeryQuiet = VoiceAudioDSP.normalizeInt16PCM(veryQuiet, targetPeak: 0.5, maxGain: 20.0)
        #expect(abs(normVeryQuiet.gain - 20.0) < 1e-5)
        let cappedPeak = VoiceAudioDSP.peakAmplitude(int16PCM: normVeryQuiet.pcm)
        #expect(abs(cappedPeak - 0.2) < 0.005)

        // Already loud signal (including Int16.min safety): untouched, gain 1.0
        let loud = makePCM([Int16.min, 20_000, -10_000])
        let normLoud = VoiceAudioDSP.normalizeInt16PCM(loud, targetPeak: 0.5, maxGain: 20.0)
        #expect(normLoud.gain == 1.0)
        #expect(normLoud.pcm == loud)
    }

    @Test("L1-Ebene: gleichzeitiges Drücken von L1 + ✕ im selben Tick löst keinen L1-Tap aus")
    func layerSimultaneousPressOrder() {
        // L1 must be processed before face buttons like .cross/.circle/.square/.triangle
        #expect(ControllerButton.orderedForInput.first == desktopLayerButton)
        #expect(Set(ControllerButton.orderedForInput) == Set(ControllerButton.allCases))
        #expect(ControllerButton.orderedForInput.count == ControllerButton.allCases.count)

        // Simulate same-tick press of L1 + cross using orderedForInput
        var layer = LayerButtonState()
        let simultaneous: Set<ControllerButton> = [.l1, .cross]
        for button in ControllerButton.orderedForInput where simultaneous.contains(button) {
            if button == desktopLayerButton {
                layer.onPress(at: 10.0)
            } else {
                layer.markUsedAsModifier()
            }
        }
        #expect(layer.usedAsModifier == true)
        let firedAfterChord = layer.onRelease(at: 10.12)
        #expect(firedAfterChord == false) // L1 tap must NOT fire after L1+cross chord

        // Standalone quick tap of L1 (< 0.6 s) DOES fire
        layer.onPress(at: 20.0)
        let firedOnTap = layer.onRelease(at: 20.15)
        #expect(firedOnTap == true)

        // Standalone long hold of L1 (>= 0.6 s) does NOT fire
        layer.onPress(at: 30.0)
        let firedOnHold = layer.onRelease(at: 30.7)
        #expect(firedOnHold == false)
    }

    @Test("App-Profile: Override greift, andere Tasten und unbekannte Apps nutzen globale Belegung")
    func appProfileEffectiveBinding() {
        var settings = DesktopControlSettings()
        let spotify = AppBindingProfile(
            bundleID: "com.spotify.client",
            appName: "Spotify",
            overrides: [
                ButtonBinding(.dpadLeft, tap: .media(.previous)),
                ButtonBinding(.dpadRight, tap: .media(.next), hold: .media(.playPause), layer: .spaceRight)
            ]
        )
        settings.appProfiles = [spotify]

        // Override greift in Spotify
        let leftInSpotify = settings.effectiveBinding(for: .dpadLeft, frontmostBundleID: "com.spotify.client")
        #expect(leftInSpotify.tap == .media(.previous))
        #expect(leftInSpotify.layer == .none)

        let rightInSpotify = settings.effectiveBinding(for: .dpadRight, frontmostBundleID: "com.spotify.client")
        #expect(rightInSpotify.tap == .media(.next))
        #expect(rightInSpotify.hold == .media(.playPause))
        #expect(rightInSpotify.layer == .spaceRight)

        // Groß-/Kleinschreibung in Bundle-ID wird tolerant erkannt
        #expect(settings.effectiveBinding(for: .dpadLeft, frontmostBundleID: "COM.SPOTIFY.CLIENT").tap == .media(.previous))

        // Nicht überschriebene Tasten in Spotify fallen auf global zurück
        #expect(settings.effectiveBinding(for: .cross, frontmostBundleID: "com.spotify.client") == settings.binding(for: .cross))
        #expect(settings.effectiveBinding(for: .l2, frontmostBundleID: "com.spotify.client") == settings.binding(for: .l2))

        // Unbekannte App / leer / nil nutzen überall global
        for unknown in ["com.google.Chrome", "", nil] as [String?] {
            #expect(settings.effectiveBinding(for: .dpadLeft, frontmostBundleID: unknown) == settings.binding(for: .dpadLeft))
            #expect(settings.effectiveBinding(for: .dpadRight, frontmostBundleID: unknown) == settings.binding(for: .dpadRight))
            #expect(settings.effectiveBindings(for: unknown) == settings.bindings)
        }

        // effectiveBindings liefert vollständige Liste inkl. Overrides (für Cheat-Sheet)
        let effectiveAll = settings.effectiveBindings(for: "com.spotify.client")
        #expect(effectiveAll.count == ControllerButton.allCases.count)
        #expect(effectiveAll.first(where: { $0.button == .dpadLeft })?.tap == .media(.previous))
        #expect(effectiveAll.first(where: { $0.button == .cross }) == settings.binding(for: .cross))

        // Override ändern & zurücksetzen
        var mutableProfile = spotify
        mutableProfile.setOverride(ButtonBinding(.dpadLeft, tap: .arrowLeft))
        #expect(mutableProfile.overrides.count == 2)
        #expect(mutableProfile.override(for: .dpadLeft)?.tap == .arrowLeft)
        mutableProfile.removeOverride(for: .dpadLeft)
        #expect(mutableProfile.override(for: .dpadLeft) == nil)
        settings.appProfiles = [mutableProfile]
        #expect(settings.effectiveBinding(for: .dpadLeft, frontmostBundleID: "com.spotify.client") == settings.binding(for: .dpadLeft))
    }

    @Test("App-Profile: Roundtrip-Persistenz und tolerantes Decoding ohne appProfiles-Feld")
    func appProfilePersistenceAndTolerantDecoding() throws {
        // Altes JSON ohne appProfiles-Feld → Standard leer
        let legacy = try JSONDecoder().decode(DesktopControlSettings.self, from: Data(#"{"cursorSpeed": 1200}"#.utf8))
        #expect(legacy.cursorSpeed == 1200)
        #expect(legacy.appProfiles.isEmpty)

        // Roundtrip inkl. eigener Tastenkombination und Makro
        let macroID = UUID()
        var settings = DesktopControlSettings()
        settings.appProfiles = [
            AppBindingProfile(
                bundleID: "org.videolan.vlc",
                appName: "VLC",
                overrides: [
                    ButtonBinding(.dpadLeft, tap: .arrowLeft),
                    ButtonBinding(.dpadRight, tap: .arrowRight),
                    ButtonBinding(.cross, tap: .keyCombo(KeyCombo(KeyCodes.space)), hold: .macro(id: macroID, name: "Kino"))
                ]
            )
        ]
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(DesktopControlSettings.self, from: data)
        #expect(decoded == settings)
        #expect(decoded.appProfiles.count == 1)
        #expect(decoded.appProfiles[0].overrides.count == 3)
        #expect(decoded.effectiveBinding(for: .cross, frontmostBundleID: "org.videolan.vlc").tap == .keyCombo(KeyCombo(KeyCodes.space)))
    }

    @Test("App-Profil-Vorlagen enthalten Spotify, VLC und IINA mit erwarteten Overrides")
    func appProfileTemplates() {
        let templates = AppBindingProfile.templates
        let spotify = templates.first { $0.bundleID == "com.spotify.client" }
        #expect(spotify != nil)
        #expect(spotify?.override(for: .dpadLeft)?.tap == .media(.previous))
        #expect(spotify?.override(for: .dpadRight)?.tap == .media(.next))
        #expect(spotify?.override(for: .dpadUp)?.tap == .media(.volumeUp))
        #expect(spotify?.override(for: .dpadDown)?.tap == .media(.volumeDown))

        for bundleID in ["org.videolan.vlc", "com.colliderli.iina"] {
            let player = templates.first { $0.bundleID == bundleID }
            #expect(player != nil)
            #expect(player?.override(for: .dpadLeft)?.tap == .arrowLeft)
            #expect(player?.override(for: .dpadRight)?.tap == .arrowRight)
            #expect(player?.override(for: .cross)?.tap == .keyCombo(KeyCombo(KeyCodes.space)))
        }
        #expect(!templates.contains { $0.bundleID == "com.google.Chrome" })
    }

    @Test("App-Wechsel ändert nur tatsächlich überschriebene Tasten (Fenster-Drag zwischen normalen Apps bleibt intakt)")
    func changedBindingsAcrossAppSwitch() {
        var settings = DesktopControlSettings()
        settings.appProfiles = AppBindingProfile.templates

        // Finder → Safari: beide ohne Profil → keine Taste geändert (Drag/Click wird nicht abgebrochen)
        #expect(settings.buttonsWithChangedBindings(from: "com.apple.finder", to: "com.apple.Safari").isEmpty)

        // Finder → Spotify: nur die 4 D-Pad-Tasten von Spotify haben sich geändert, nicht Kreuz/L2/R2
        let toSpotify = settings.buttonsWithChangedBindings(from: "com.apple.finder", to: "com.spotify.client")
        #expect(toSpotify == [.dpadLeft, .dpadRight, .dpadUp, .dpadDown])
        #expect(!toSpotify.contains(.cross))
        #expect(!toSpotify.contains(.l2))

        // Spotify → VLC: D-Pad + Kreuz geändert
        let spotifyToVLC = settings.buttonsWithChangedBindings(from: "com.spotify.client", to: "org.videolan.vlc")
        #expect(spotifyToVLC.contains(.cross))
        #expect(spotifyToVLC.contains(.dpadLeft))
        #expect(spotifyToVLC.contains(.dpadUp))
        #expect(!spotifyToVLC.contains(.r2))

        // Profil-Bearbeitung für aktive App erkennt genau die geänderte Taste
        var edited = settings
        edited.appProfiles[0].setOverride(ButtonBinding(.r2, tap: .zoomIn))
        let diff = DesktopControlSettings.buttonsWithChangedBindings(
            from: settings,
            to: edited,
            frontmostBundleID: "com.spotify.client"
        )
        #expect(diff == [.r2])
    }

    @Test("EngineTimerPolicy drosselt Leerlauf-Timer und ignoriert Stick-Drift innerhalb der Totzone")
    func engineTimerPolicyAndIdleDetection() {
        // Ohne Controller: seltener 0,5-Hz-Check statt 150-ms-Polling
        let disconnected = EngineTimerPolicy.schedule(controllerConnected: false, mode: .desktop, isIdle: false, screenLocked: false)
        #expect(disconnected.intervalMS >= 1000)

        // Desktop aktiv vs. Leerlauf
        let activeDesktop = EngineTimerPolicy.schedule(controllerConnected: true, mode: .desktop, isIdle: false, screenLocked: false)
        let idleDesktop = EngineTimerPolicy.schedule(controllerConnected: true, mode: .desktop, isIdle: true, screenLocked: false)
        #expect(activeDesktop.intervalMS == 8)
        #expect(idleDesktop.intervalMS == 50)

        // Spielmodus Leerlauf spart Energie gegenüber aktiv
        let activeGame = EngineTimerPolicy.schedule(controllerConnected: true, mode: .game, isIdle: false, screenLocked: false)
        let idleGame = EngineTimerPolicy.schedule(controllerConnected: true, mode: .game, isIdle: true, screenLocked: false)
        #expect(activeGame.intervalMS == 50)
        #expect(idleGame.intervalMS == 100)

        // Minimales Stick-Rauschen innerhalb der Totzone (0.12) zählt NICHT als Aktivität
        #expect(!EngineTimerPolicy.hasActiveInput(
            pressedCount: 0,
            leftStick: (0.04, -0.03),
            rightStick: (0.02, 0.02),
            l2: 0.01,
            r2: 0.0,
            hasTouch: false,
            deadzone: 0.12
        ))

        // Echte Stick-Auslenkung, Taste, Trigger oder Touchpad weckt sofort
        #expect(EngineTimerPolicy.hasActiveInput(
            pressedCount: 0,
            leftStick: (0.15, 0),
            rightStick: (0, 0),
            l2: 0,
            r2: 0,
            hasTouch: false,
            deadzone: 0.12
        ))
        #expect(EngineTimerPolicy.hasActiveInput(
            pressedCount: 1,
            leftStick: (0, 0),
            rightStick: (0, 0),
            l2: 0,
            r2: 0,
            hasTouch: false,
            deadzone: 0.12
        ))
        #expect(EngineTimerPolicy.hasActiveInput(
            pressedCount: 0,
            leftStick: (0, 0),
            rightStick: (0, 0),
            l2: 0.1,
            r2: 0,
            hasTouch: false,
            deadzone: 0.12
        ))
        #expect(EngineTimerPolicy.hasActiveInput(
            pressedCount: 0,
            leftStick: (0, 0),
            rightStick: (0, 0),
            l2: 0,
            r2: 0,
            hasTouch: true,
            deadzone: 0.12
        ))
    }

    @Test("Cheat-Sheet-Labels: Makro-Namen (auch mit Klammern), analoges Scrollen und Spracheingabe")
    func cheatSheetShortLabels() {
        L10n.withLanguage(.de) {
            #expect(DesktopAction.analogScrollUp.shortLabel == "Scrollen ↑ (analog)")
            #expect(DesktopAction.analogScrollDown.shortLabel == "Scrollen ↓ (analog)")
            #expect(DesktopAction.voiceInput.shortLabel == "Spracheingabe")
            #expect(DesktopAction.dictation.shortLabel == "Apple-Diktat")
            #expect(DesktopAction.macro(id: UUID(), name: "Morgenroutine (Arbeit)").shortLabel == "Makro: Morgenroutine (Arbeit)")
            #expect(DesktopAction.macro(id: UUID(), name: "  ").shortLabel == "Makro")
            #expect(DesktopAction.openApp(path: "/Applications/Visual Studio Code (Insiders).app").shortLabel == "App: Visual Studio Code (Insiders)")
            #expect(DesktopAction.keyCombo(KeyCombo(KeyCodes.space)).shortLabel == "␣ Leertaste")
        }
    }

    @Test("CheatSheetPresentation zeigt globales Profil, aktives App-Profil, Makros, L1-Ebene und Tipps")
    func cheatSheetPresentationBuild() {
        L10n.withLanguage(.de) {
            var settings = DesktopControlSettings()
            let macroID = UUID()
            settings.macros = [Macro(id: macroID, name: "Feierabend (Mac)")]
            settings.appProfiles = [
                AppBindingProfile(
                    bundleID: "com.spotify.client",
                    appName: "Spotify",
                    overrides: [
                        ButtonBinding(.dpadLeft, tap: .media(.previous)),
                        ButtonBinding(.triangle, tap: .onScreenKeyboard, hold: .macro(id: macroID, name: "Feierabend (Mac)"))
                    ]
                ),
                AppBindingProfile(
                    bundleID: "com.example.nameless",
                    appName: "",
                    overrides: [ButtonBinding(.cross, tap: .enter)]
                )
            ]

            // Globale Ansicht (App ohne Profil)
            let global = CheatSheetPresentation.build(settings: settings, frontmostBundleID: "com.apple.Safari", frontmostAppName: "Safari")
            #expect(!global.hasActiveAppProfile)
            #expect(global.profileBadge == "Profil: Global")
            #expect(global.rows.count == ControllerButton.allCases.count)
            #expect(global.rows.allSatisfy { !$0.isAppProfileOverride })
            #expect(global.rows.first(where: { $0.button == .l1 })?.holdLabel == "2. Ebene (L1 + Taste)")
            #expect(global.rows.first(where: { $0.button == .l2 })?.tapLabel == "Scrollen ↑ (analog)")
            #expect(global.rows.first(where: { $0.button == .r2 })?.tapLabel == "Scrollen ↓ (analog)")
            #expect(global.rows.first(where: { $0.button == .l3 })?.tapLabel == "Spracheingabe")
            #expect(global.rows.first(where: { $0.button == .mute })?.tapLabel == "Spracheingabe")
            #expect(global.triggerAndVoiceSummary?.contains("L2/R2") == true)
            #expect(global.triggerAndVoiceSummary?.contains("Spracheingabe") == true)
            #expect(global.sticksSummary == "Links: Maus · Rechts: Scrollen")

            // Aktives App-Profil (Spotify) hebt Overrides hervor und zeigt Makro-Namen
            let spotify = CheatSheetPresentation.build(settings: settings, frontmostBundleID: "com.spotify.client", frontmostAppName: "Spotify")
            #expect(spotify.hasActiveAppProfile)
            #expect(spotify.profileBadge == "App-Profil: Spotify")
            let dpadLeft = spotify.rows.first(where: { $0.button == .dpadLeft })
            #expect(dpadLeft?.isAppProfileOverride == true)
            #expect(dpadLeft?.tapLabel == "Vorheriger Titel")
            let triangle = spotify.rows.first(where: { $0.button == .triangle })
            #expect(triangle?.isAppProfileOverride == true)
            #expect(triangle?.holdLabel == "Makro: Feierabend (Mac)")
            #expect(spotify.rows.first(where: { $0.button == .cross })?.isAppProfileOverride == false)

            // Leerer Profilname fällt auf frontmostAppName bzw. Bundle-ID zurück
            let fallbackName = CheatSheetPresentation.build(settings: settings, frontmostBundleID: "com.example.nameless", frontmostAppName: "Beispiel-App")
            #expect(fallbackName.profileBadge == "App-Profil: Beispiel-App")
            let fallbackBundle = CheatSheetPresentation.build(settings: settings, frontmostBundleID: "com.example.nameless", frontmostAppName: "")
            #expect(fallbackBundle.profileBadge == "App-Profil: com.example.nameless")

            // Vertauschte Sticks spiegeln sich in Sticks-, Combo- und Radial-Hinweis wider
            settings.swapSticks = true
            let swapped = CheatSheetPresentation.build(settings: settings, frontmostBundleID: nil)
            #expect(swapped.sticksSummary == "Rechts: Maus · Links: Scrollen")
            #expect(swapped.comboSummary.contains("linker Stick"))
            #expect(swapped.triggerAndVoiceSummary?.contains("Radial-Menü (R3): linker Stick zeigt") == true)
            #expect(global.rows.first(where: { $0.button == .r3 })?.tapLabel == "Radial-Menü")
            #expect(global.triggerAndVoiceSummary?.contains("Radial-Menü (R3): rechter Stick zeigt") == true)
        }
    }

    @Test("RadialMenuMath: Totzone ~0,5 und Winkel→Segment (0° = oben, im Uhrzeigersinn)")
    func radialMenuMathAnglesAndDeadzone() {
        // Totzone (< 0.5) → nil (Mitte = abbrechen)
        #expect(RadialMenuMath.segmentIndex(x: 0, y: 0) == nil)
        #expect(RadialMenuMath.segmentIndex(x: 0.2, y: 0.2) == nil)
        #expect(RadialMenuMath.segmentIndex(x: 0, y: 0.49) == nil)
        #expect(RadialMenuMath.segmentIndex(x: 0, y: 0.5) == 0)

        // Alle 8 Richtungen im Uhrzeigersinn ab oben (0°)
        #expect(RadialMenuMath.segmentIndex(x: 0, y: 1) == 0)         // 0° Oben
        #expect(RadialMenuMath.segmentIndex(x: 0.7, y: 0.7) == 1)     // 45° Oben rechts
        #expect(RadialMenuMath.segmentIndex(x: 1, y: 0) == 2)         // 90° Rechts
        #expect(RadialMenuMath.segmentIndex(x: 0.7, y: -0.7) == 3)    // 135° Unten rechts
        #expect(RadialMenuMath.segmentIndex(x: 0, y: -1) == 4)        // 180° Unten
        #expect(RadialMenuMath.segmentIndex(x: -0.7, y: -0.7) == 5)   // 225° Unten links
        #expect(RadialMenuMath.segmentIndex(x: -1, y: 0) == 6)        // 270° Links
        #expect(RadialMenuMath.segmentIndex(x: -0.7, y: 0.7) == 7)    // 315° Oben links

        // Grenzwerte bei 22,5° und 337,5° sowie negative Winkel
        #expect(RadialMenuMath.segmentIndex(angleDegrees: 0) == 0)
        #expect(RadialMenuMath.segmentIndex(angleDegrees: 22.4) == 0)
        #expect(RadialMenuMath.segmentIndex(angleDegrees: 22.5) == 1)
        #expect(RadialMenuMath.segmentIndex(angleDegrees: 337.4) == 7)
        #expect(RadialMenuMath.segmentIndex(angleDegrees: 337.5) == 0)
        #expect(RadialMenuMath.segmentIndex(angleDegrees: 359.9) == 0)
        #expect(RadialMenuMath.segmentIndex(angleDegrees: -10) == 0)
    }

    @Test("Radial-Menü: isAllowedInRadial schließt Momentary/Analog-Aktionen und radialMenu selbst aus")
    func radialAllowedActions() {
        let forbidden: [DesktopAction] = [
            .leftClick, .rightClick, .middleClick,
            .voiceInput,
            .precisionCursor, .turboCursor,
            .analogScrollUp, .analogScrollDown,
            .radialMenu
        ]
        for action in forbidden {
            #expect(!action.isAllowedInRadial, "Erwartet verboten im Radial-Menü: \(action)")
        }

        let allowed: [DesktopAction] = [
            .none, .missionControl, .showDesktop, .newTab, .spotlight,
            .screenshotTool, .media(.playPause), .onScreenKeyboard, .gameHub,
            .closeWindow, .keyCombo(KeyCombo(KeyCodes.space, command: true)),
            .openApp(path: "/Applications/Safari.app"),
            .openURL("https://example.com"),
            .macro(id: UUID(), name: "Test")
        ]
        for action in allowed {
            #expect(action.isAllowedInRadial, "Erwartet erlaubt im Radial-Menü: \(action)")
        }

        // Standardbelegung hat genau 8 erlaubte Einträge ohne App-Pfade
        #expect(RadialItem.defaults.count == 8)
        for item in RadialItem.defaults {
            #expect(item.action.isAllowedInRadial)
            if case .openApp = item.action {
                Issue.record("Standard-Radial-Eintrag darf keinen App-Pfad enthalten")
            }
        }
        L10n.withLanguage(.de) {
            #expect(DesktopAction.radialMenu.displayName == "Radial-Menü (Stick wählt)")
        }
    }

    @Test("Radial-Menü: Migration v5 setzt R3.hold nur wenn es noch .none war")
    func radialMigrationV5() throws {
        // Standard-Defaults: R3 tap = middleClick, hold = radialMenu
        let defaults = DesktopControlSettings()
        #expect(defaults.settingsVersion == DesktopControlSettings.currentVersion)
        #expect(defaults.binding(for: .r3).tap == .radialMenu)
        #expect(defaults.binding(for: .r3).hold == .middleClick)

        // 1) Alte v4-Datei mit R3.hold == .none → wird auf .radialMenu migriert
        var legacyV4 = DesktopControlSettings()
        legacyV4.settingsVersion = 4
        legacyV4.setBinding(ButtonBinding(.r3, tap: .middleClick, hold: .none, layer: .media(.playPause)))
        let migrated = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(legacyV4))
        #expect(migrated.settingsVersion == DesktopControlSettings.currentVersion)
        // v5 setzt hold = Radial-Menü, v6 tauscht dann auf Tap = Radial-Menü / Hold = Mittelklick
        #expect(migrated.binding(for: .r3).tap == .radialMenu)
        #expect(migrated.binding(for: .r3).hold == .middleClick)
        #expect(migrated.binding(for: .r3).layer == .media(.playPause))

        // 2) Alte v4-Datei mit eigenem R3.hold (z. B. .fullscreen) → bleibt unberührt
        var customV4 = DesktopControlSettings()
        customV4.settingsVersion = 4
        customV4.setBinding(ButtonBinding(.r3, tap: .middleClick, hold: .fullscreen, layer: .media(.playPause)))
        let keptCustom = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(customV4))
        #expect(keptCustom.settingsVersion == DesktopControlSettings.currentVersion)
        #expect(keptCustom.binding(for: .r3).hold == .fullscreen)

        // 3) Bereits v5-Datei mit bewusst leerem R3.hold = .none → bleibt .none
        var clearedV5 = DesktopControlSettings()
        clearedV5.setBinding(ButtonBinding(.r3, tap: .middleClick, hold: .none, layer: .media(.playPause)))
        let keptNone = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(clearedV5))
        #expect(keptNone.binding(for: .r3).hold == .none)
    }

    @Test("Radial-Menü: tolerantes Decoding (genau 8 Slots), eigene Labels und Makro-Sync")
    func radialItemsPersistenceAndMacroSync() throws {
        // Fehlende radialItems → 8 Defaults
        let emptyJSON = try JSONDecoder().decode(DesktopControlSettings.self, from: Data("{}".utf8))
        #expect(emptyJSON.radialItems.count == 8)
        #expect(emptyJSON.radialItems == RadialItem.defaults)

        // Zu wenige Einträge + verbotene Aktion → fehlende auffüllen, verbotene auf .none bereinigen
        let partialJSON = """
        {
          "settingsVersion": 5,
          "radialItems": [
            {"action": {"closeWindow": {}}, "label": "Zu"},
            {"action": {"voiceInput": {}}, "label": "Ungültig"}
          ]
        }
        """
        let partial = try JSONDecoder().decode(DesktopControlSettings.self, from: Data(partialJSON.utf8))
        #expect(partial.radialItems.count == 8)
        #expect(partial.radialItems[0].action == .closeWindow)
        #expect(partial.radialItems[0].effectiveLabel == "Zu")
        #expect(partial.radialItems[1].action == .none)
        #expect(partial.radialItems[2] == RadialItem.defaults[2])
        #expect(partial.radialItems[7] == RadialItem.defaults[7])

        // Leeres Label fällt auf shortLabel zurück
        #expect(RadialItem(action: .missionControl, label: "").effectiveLabel == DesktopAction.missionControl.shortLabel)
        #expect(RadialItem(action: .missionControl, label: "   ").effectiveLabel == DesktopAction.missionControl.shortLabel)

        // Zu viele Einträge → auf 8 begrenzt
        let tooMany = DesktopControlSettings.completeRadialItems(Array(repeating: RadialItem(action: .newTab), count: 12))
        #expect(tooMany.count == 8)

        // Roundtrip + syncMacroReferences
        let macro = Macro(name: "Abend", steps: [.action(.quitApp)])
        var s = DesktopControlSettings()
        s.macros = [macro]
        s.radialItems[0] = RadialItem(action: .macro(id: macro.id, name: "Abend"), label: "")
        let roundtripped = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(s))
        #expect(roundtripped == s)

        s.macros[0].name = "Feierabend"
        s.syncMacroReferences()
        #expect(s.radialItems[0].action == .macro(id: macro.id, name: "Feierabend"))

        s.macros.removeAll()
        s.syncMacroReferences()
        #expect(s.radialItems[0].action == .none)
    }

    @Test("RadialMenuMath: Hysterese gegen Zittern an Totzone/Segmentgrenzen, swapSticks und NaN-Schutz")
    func radialMenuHysteresisAndSwapSticks() {
        // swapSticks wählt linken statt rechten Stick
        let left = (x: 0.0, y: 1.0)
        let right = (x: 1.0, y: 0.0)
        let normalStick = RadialMenuMath.selectionStick(left: left, right: right, swapSticks: false)
        let swappedStick = RadialMenuMath.selectionStick(left: left, right: right, swapSticks: true)
        #expect(RadialMenuMath.segmentIndex(x: normalStick.x, y: normalStick.y) == 2)   // rechts
        #expect(RadialMenuMath.segmentIndex(x: swappedStick.x, y: swappedStick.y) == 0) // oben

        // Totzonen-Hysterese: Eintritt erst ab 0.50, Halten bis 0.40, Austritt unter 0.40
        #expect(RadialMenuMath.nextSegmentIndex(x: 0, y: 0.49, currentIndex: nil) == nil)
        #expect(RadialMenuMath.nextSegmentIndex(x: 0, y: 0.50, currentIndex: nil) == 0)
        #expect(RadialMenuMath.nextSegmentIndex(x: 0, y: 0.45, currentIndex: 0) == 0)
        #expect(RadialMenuMath.nextSegmentIndex(x: 0, y: 0.40, currentIndex: 0) == 0)
        #expect(RadialMenuMath.nextSegmentIndex(x: 0, y: 0.39, currentIndex: 0) == nil)
        #expect(RadialMenuMath.nextSegmentIndex(x: 0, y: 0.45, currentIndex: nil) == nil)

        // Winkel-Hysterese an 22,5°-Grenze (0 ↔ 1): leichtes Überschreiten auf 24° bleibt bei 0, erst >= 28,5° wechselt auf 1
        func vec(degrees: Double, mag: Double = 0.9) -> (x: Double, y: Double) {
            let rad = degrees * .pi / 180.0
            return (sin(rad) * mag, cos(rad) * mag)
        }
        let border24 = vec(degrees: 24.0)
        #expect(RadialMenuMath.nextSegmentIndex(x: border24.x, y: border24.y, currentIndex: 0) == 0)
        let past29 = vec(degrees: 29.0)
        #expect(RadialMenuMath.nextSegmentIndex(x: past29.x, y: past29.y, currentIndex: 0) == 1)
        // Zittern zurück auf 22° bleibt stabil bei 1
        let back22 = vec(degrees: 22.0)
        #expect(RadialMenuMath.nextSegmentIndex(x: back22.x, y: back22.y, currentIndex: 1) == 1)
        let back15 = vec(degrees: 15.0)
        #expect(RadialMenuMath.nextSegmentIndex(x: back15.x, y: back15.y, currentIndex: 1) == 0)

        // Wrap-Around über 0° / 360° (Segment 0 ↔ 7 an 337,5°-Grenze)
        let border335 = vec(degrees: 335.0)
        #expect(RadialMenuMath.nextSegmentIndex(x: border335.x, y: border335.y, currentIndex: 0) == 0)
        let past330 = vec(degrees: 330.0)
        #expect(RadialMenuMath.nextSegmentIndex(x: past330.x, y: past330.y, currentIndex: 0) == 7)
        let border340 = vec(degrees: 340.0)
        #expect(RadialMenuMath.nextSegmentIndex(x: border340.x, y: border340.y, currentIndex: 7) == 7)
        let past345 = vec(degrees: 345.0)
        #expect(RadialMenuMath.nextSegmentIndex(x: past345.x, y: past345.y, currentIndex: 7) == 0)

        // Nicht-finite Werte und Minimal-Negativwert nahe 0° crashen nicht und bleiben in [0, 360)
        #expect(RadialMenuMath.angleDegrees(x: -1e-17, y: 1.0) < 360.0)
        #expect(RadialMenuMath.segmentIndex(x: .nan, y: 1.0) == nil)
        #expect(RadialMenuMath.nextSegmentIndex(x: .infinity, y: 0.0, currentIndex: 0) == nil)
        #expect(RadialMenuMath.segmentIndex(angleDegrees: .nan) == 0)
    }

    @Test("R3 Standardbelegung: Tap (Mittelklick) startet nicht beim Drücken, Hold (Radial-Menü) bleibt erlaubt")
    func r3DefaultTapVsHoldPolicy() {
        let r3 = DesktopControlSettings().binding(for: .r3)
        #expect(r3.tap == .radialMenu)
        #expect(r3.hold == .middleClick)
        #expect(!VoicePushToTalkPolicy.shouldStartImmediatelyOnPress(binding: r3))
        #expect(VoicePushToTalkPolicy.shouldTriggerHold(binding: r3, hasActiveMomentary: false))
    }

    @Test("KeyboardWordTracker: Wortpuffer, Backspace, Reset, Filterung und Ersetzen")
    func keyboardWordTrackerLifecycle() {
        var tracker = KeyboardWordTracker()
        #expect(tracker.currentWord.isEmpty)
        let emptyBackspaceChanged = tracker.backspace()
        #expect(!emptyBackspaceChanged)
        #expect(tracker.acceptSuggestion("Hallo") == nil)

        // Buchstaben inkl. Umlaute & ß aufbauen
        for ch in ["Ü", "b", "e", "r"] {
            tracker.append(ch)
        }
        #expect(tracker.currentWord == "Über")

        // Backspace kürzt um ein Zeichen
        let backspaceChanged = tracker.backspace()
        #expect(backspaceChanged)
        #expect(tracker.currentWord == "Übe")

        // Filter: maximal 3, dedupliziert, getrimmt, exakt identisches Wort entfällt
        let filtered = tracker.filteredSuggestions(from: ["", "Übe", " Über ", "Überhaupt", "Über", "Überall", "Übersetzer"])
        #expect(filtered == ["Über", "Überhaupt", "Überall"])

        // Großschreibungs-Korrektur bleibt erhalten ("haus" != "Haus")
        var lowerTracker = KeyboardWordTracker(currentWord: "haus")
        #expect(lowerTracker.filteredSuggestions(from: ["Haus", "haus", "Häuser"]) == ["Haus", "Häuser"])
        lowerTracker.reset()
        #expect(lowerTracker.currentWord.isEmpty)
        #expect(lowerTracker.filteredSuggestions(from: ["Haus"]).isEmpty)

        // Vorschlag übernehmen: Backspace × Länge + ganzes Wort + Leerzeichen, danach Reset
        let replacement = tracker.acceptSuggestion("Überhaupt")
        #expect(replacement == KeyboardWordTracker.Replacement(backspaceCount: 3, textToInsert: "Überhaupt "))
        #expect(tracker.currentWord.isEmpty)
        #expect(tracker.acceptSuggestion("Überhaupt") == nil)

        // Worttrenner (Leerzeichen, Satzzeichen, Ziffern, Symbol-Snippets) setzen zurück
        for separator in [" ", ".", ",", "-", "1", ".com", "https://", "😀"] {
            tracker.append("a")
            tracker.append("b")
            #expect(tracker.currentWord == "ab")
            tracker.append(separator)
            #expect(tracker.currentWord.isEmpty, "Trenner \(separator) muss Puffer leeren")
        }

        // Längenbegrenzung verhindert riesige Backspace-Salven
        for _ in 0..<KeyboardWordTracker.maxWordLength {
            tracker.append("a")
        }
        #expect(tracker.currentWord.count == KeyboardWordTracker.maxWordLength)
        tracker.append("a")
        #expect(tracker.currentWord.isEmpty)
    }

    @Test("OverlayNavigationRepeater: 0,30 s erste Wiederholung, dann 0,12 s, ab 1 s Halten 0,07 s")
    func overlayNavigationRepeaterAcceleration() {
        // Reine Intervall-Funktion
        #expect(abs(OverlayNavigationRepeater.nextDelay(stepCount: 1, heldDuration: 0.0) - 0.30) < 1e-9)
        #expect(abs(OverlayNavigationRepeater.nextDelay(stepCount: 2, heldDuration: 0.30) - 0.12) < 1e-9)
        #expect(abs(OverlayNavigationRepeater.nextDelay(stepCount: 5, heldDuration: 0.99) - 0.12) < 1e-9)
        #expect(abs(OverlayNavigationRepeater.nextDelay(stepCount: 8, heldDuration: 1.00) - 0.07) < 1e-9)
        #expect(abs(OverlayNavigationRepeater.nextDelay(stepCount: 20, heldDuration: 2.5) - 0.07) < 1e-9)

        // Zeitverlauf beim Halten nach rechts
        var repeater = OverlayNavigationRepeater()
        let right = OverlayNavigationDirection(dx: 1, dy: 0)
        let down = OverlayNavigationDirection(dx: 0, dy: 1)

        // Sofortiger Startschritt bei t = 10.0
        #expect(repeater.step(heldDirection: right, now: 10.00) == right)
        // Vor 0.30 s kein Repeat
        #expect(repeater.step(heldDirection: right, now: 10.29) == .zero)
        // Erste Wiederholung exakt nach 0.30 s
        #expect(repeater.step(heldDirection: right, now: 10.30) == right)
        // Danach 0.12 s Takt
        #expect(repeater.step(heldDirection: right, now: 10.41) == .zero)
        #expect(repeater.step(heldDirection: right, now: 10.42) == right)
        #expect(repeater.step(heldDirection: right, now: 10.54) == right)
        #expect(repeater.step(heldDirection: right, now: 10.66) == right)
        #expect(repeater.step(heldDirection: right, now: 10.78) == right)
        #expect(repeater.step(heldDirection: right, now: 10.90) == right)
        // Bei t = 11.02 ist heldDuration = 1.02 s (>= 1.0 s) → nächstes Intervall 0.07 s
        #expect(repeater.step(heldDirection: right, now: 11.02) == right)
        #expect(repeater.step(heldDirection: right, now: 11.08) == .zero)
        #expect(repeater.step(heldDirection: right, now: 11.09) == right)
        #expect(repeater.step(heldDirection: right, now: 11.16) == right)

        // Richtungswechsel ohne Loslassen feuert sofort und beginnt wieder bei 0.30 s
        #expect(repeater.step(heldDirection: down, now: 11.18) == down)
        #expect(repeater.step(heldDirection: down, now: 11.40) == .zero)
        #expect(repeater.step(heldDirection: down, now: 11.48) == down)

        // Loslassen setzt zurück; frischer D-Pad-Druck feuert sofort
        #expect(repeater.step(heldDirection: .zero, now: 11.50) == .zero)
        #expect(repeater.step(freshDirection: right, heldDirection: right, now: 12.00) == right)
        #expect(repeater.step(heldDirection: right, now: 12.29) == .zero)
        #expect(repeater.step(heldDirection: right, now: 12.30) == right)
    }

    @Test("Bildschirmtastatur-Navigation: horizontales Wrappen am Rand in derselben Zeile")
    func keyboardNavigationHorizontalWrap() {
        let rows = OnScreenKeyboardLayout.rows(symbols: false)
        let lastLetterCol = rows[1].count - 1 // Zeile "q..ü" (11 Tasten, Index 10)

        // Rechts raus → links rein in derselben Zeile
        let wrappedRight = OnScreenKeyboardLayout.move(
            from: .init(row: 1, col: lastLetterCol),
            dx: 1,
            dy: 0,
            symbols: false
        )
        #expect(wrappedRight == .init(row: 1, col: 0))

        // Links raus → rechts rein in derselben Zeile
        let wrappedLeft = OnScreenKeyboardLayout.move(
            from: .init(row: 1, col: 0),
            dx: -1,
            dy: 0,
            symbols: false
        )
        #expect(wrappedLeft == .init(row: 1, col: lastLetterCol))

        // Auch in der kürzeren Bodenzeile (8 Tasten) und im Symbol-Layout
        let bottomRow = rows.count - 1
        let lastBottomCol = rows[bottomRow].count - 1
        #expect(
            OnScreenKeyboardLayout.move(from: .init(row: bottomRow, col: lastBottomCol), dx: 1, dy: 0, symbols: false)
                == .init(row: bottomRow, col: 0)
        )
        #expect(
            OnScreenKeyboardLayout.move(from: .init(row: bottomRow, col: 0), dx: -1, dy: 0, symbols: true)
                == .init(row: bottomRow, col: lastBottomCol)
        )

        // Vertikales Wrappen von oberster Zeile nach oben → Bodenzeile
        let wrappedUp = OnScreenKeyboardLayout.move(from: .init(row: 0, col: 0), dx: 0, dy: -1, symbols: false)
        #expect(wrappedUp == .init(row: bottomRow, col: 0))
    }

    @Test("ButtonConsumedTracker: Release-getriggerter Moduswechsel (PS Home) verschluckt nie den nächsten Druck")
    func buttonConsumedTrackerLifecycle() {
        var tracker = ButtonConsumedTracker()

        // Szenario 1: PS-Kurz-Tap im Spiel → Loslassen löst goHomeFromGame + releaseEverything aus.
        // currentPressed ist auf dem Release-Tick bereits leer; PS darf NICHT in consumed landen.
        tracker.consumeCurrentlyHeld([])
        #expect(!tracker.contains(.ps))
        let skippedNextPress = tracker.beginTick(currentPressed: [.ps], previousPressed: [])
        #expect(skippedNextPress.isEmpty)
        #expect(!tracker.contains(.ps))

        // Szenario 2: PS-Hold (noch gedrückt) → Moduswechsel konsumiert gehaltenes PS bis zum Loslassen.
        tracker.consumeCurrentlyHeld([.ps])
        #expect(tracker.contains(.ps))
        // Während PS weiter gehalten wird, bleibt es konsumiert
        #expect(tracker.beginTick(currentPressed: [.ps], previousPressed: [.ps]).isEmpty)
        #expect(tracker.contains(.ps))
        // Beim Loslassen wird der Release übersprungen und PS sofort wieder freigegeben
        let skippedRelease = tracker.beginTick(currentPressed: [], previousPressed: [.ps])
        #expect(skippedRelease == [.ps])
        #expect(!tracker.contains(.ps))

        // Szenario 3: Verwaiste Einträge (z. B. nach Disconnect/Race) werden beim nächsten Tick bereinigt,
        // damit der folgende Druck niemals geschluckt wird.
        tracker.markConsumed(.cross)
        let staleSkipped = tracker.beginTick(currentPressed: [], previousPressed: [])
        #expect(staleSkipped.isEmpty)
        #expect(!tracker.contains(.cross))

        // Szenario 4: Overlay über D-Pad geöffnet → gehaltenes D-Pad bleibt konsumiert,
        // sodass `pressed.subtracting(consumed.buttons)` keine ungewollte Navigation auslöst.
        tracker.consumeCurrentlyHeld([.dpadDown])
        let activeDpad = Set<ControllerButton>([.dpadDown]).subtracting(tracker.buttons)
        #expect(activeDpad.isEmpty)
        tracker.clearAll()
        #expect(tracker.buttons.isEmpty)
    }

    @Test("Settings-Migration v1 → aktuell in einem Schritt: altes JSON lädt komplett mit allen neuen Defaults")
    func fullSettingsMigrationV1ToCurrent() throws {
        // Realistisches altes v1-JSON von vor allen Migrationen (kein settingsVersion, triggerScrollSpeed,
        // gamePSTap, macros, voiceCommandsEnabled, voiceFastMode, appProfiles, radialItems, mute-Binding).
        let legacyV1JSON = """
        {
          "enabled": true,
          "cursorSpeed": 1800,
          "curveExponent": 2.2,
          "deadzone": 0.14,
          "rimAcceleration": 0.5,
          "scrollSpeed": 800,
          "scrollCurve": 2.0,
          "unlockEnabled": false,
          "unlockSequence": ["dpadUp", "dpadUp", "dpadDown", "dpadDown", "cross"],
          "voiceLanguage": "de",
          "voiceModelPath": "",
          "voicePressEnter": true,
          "voiceInputDeviceUID": "AKG-USB-MIC-UID",
          "invertScrollY": true,
          "invertScrollX": false,
          "touchpadSensitivity": 1.25,
          "precisionFactor": 0.25,
          "turboFactor": 2.5,
          "holdThreshold": 0.45,
          "swapSticks": false,
          "hapticFeedback": true,
          "showHUD": true,
          "autoGameModeForGameApps": true,
          "autoGameModeForWine": true,
          "gameModeBundleIDs": ["com.example.mygame"],
          "desktopOnlyBundleIDs": ["com.google.Chrome"],
          "bindings": [
            {"button":"cross","tap":{"leftClick":{}},"hold":{"none":{}},"layer":{"enter":{}}},
            {"button":"circle","tap":{"browserBack":{}},"hold":{"none":{}},"layer":{"closeTab":{}}},
            {"button":"square","tap":{"rightClick":{}},"hold":{"none":{}},"layer":{"newTab":{}}},
            {"button":"triangle","tap":{"onScreenKeyboard":{}},"hold":{"none":{}},"layer":{"reload":{}}},
            {"button":"l1","tap":{"tabPrevious":{}},"hold":{"none":{}},"layer":{"none":{}}},
            {"button":"r1","tap":{"tabNext":{}},"hold":{"none":{}},"layer":{"browserForward":{}}},
            {"button":"l2","tap":{"precisionCursor":{}},"hold":{"none":{}},"layer":{"zoomOut":{}}},
            {"button":"r2","tap":{"turboCursor":{}},"hold":{"none":{}},"layer":{"zoomIn":{}}},
            {"button":"dpadLeft","tap":{"appSwitcherPrevious":{}},"hold":{"none":{}},"layer":{"spaceLeft":{}}},
            {"button":"dpadRight","tap":{"appSwitcherNext":{}},"hold":{"none":{}},"layer":{"spaceRight":{}}},
            {"button":"dpadUp","tap":{"missionControl":{}},"hold":{"none":{}},"layer":{"fullscreen":{}}},
            {"button":"dpadDown","tap":{"appExpose":{}},"hold":{"none":{}},"layer":{"minimize":{}}},
            {"button":"l3","tap":{"voiceInput":{}},"hold":{"none":{}},"layer":{"media":{"_0":"mute"}}},
            {"button":"r3","tap":{"middleClick":{}},"hold":{"none":{}},"layer":{"media":{"_0":"playPause"}}},
            {"button":"options","tap":{"spotlight":{}},"hold":{"fullscreen":{}},"layer":{"notificationCenter":{}}},
            {"button":"create","tap":{"escape":{}},"hold":{"screenshotTool":{}},"layer":{"cheatSheet":{}}},
            {"button":"ps","tap":{"showDesktop":{}},"hold":{"toggleGameMode":{}},"layer":{"quickMenu":{}}},
            {"button":"touchpadClick","tap":{"leftClick":{}},"hold":{"none":{}},"layer":{"rightClick":{}}}
          ]
        }
        """

        let migrated = try JSONDecoder().decode(DesktopControlSettings.self, from: Data(legacyV1JSON.utf8))

        // Landet in einem Schritt auf aktueller Version
        #expect(migrated.settingsVersion == DesktopControlSettings.currentVersion)

        // Migration v2 (L2/R2 analoges Scrollen) + v5 (R3.hold Radial-Menü) + fehlende Mute-Taste ergänzt
        #expect(migrated.bindings.count == ControllerButton.allCases.count)
        #expect(migrated.binding(for: .l2).tap == .analogScrollUp)
        #expect(migrated.binding(for: .r2).tap == .analogScrollDown)
        #expect(migrated.binding(for: .r3).tap == .radialMenu)
        #expect(migrated.binding(for: .r3).hold == .middleClick)
        #expect(migrated.binding(for: .r1).layer == .tabKey)
        #expect(migrated.binding(for: .mute).tap == .voiceInput)

        // Alle neuen Defaults sauber gesetzt
        #expect(migrated.triggerScrollSpeed == 600)
        #expect(migrated.gamePSTap == .gameHome)
        #expect(migrated.macros.isEmpty)
        #expect(migrated.voiceCommandsEnabled == true)
        #expect(migrated.voiceFastMode == true)
        #expect(migrated.appProfiles.isEmpty)
        #expect(migrated.radialItems == RadialItem.defaults)
        #expect(migrated.radialItems.count == RadialItem.slotCount)

        // Eigene Nutzereinstellungen vollständig erhalten
        #expect(migrated.cursorSpeed == 1800)
        #expect(migrated.voicePressEnter == true)
        #expect(migrated.voiceInputDeviceUID == "AKG-USB-MIC-UID")
        #expect(migrated.invertScrollY == true)
        #expect(migrated.gameModeBundleIDs == ["com.example.mygame"])
        #expect(migrated.desktopOnlyBundleIDs == ["com.google.Chrome"])
        #expect(migrated.binding(for: .ps).tap == .showDesktop)
        #expect(migrated.binding(for: .l3).tap == .voiceInput)

        // v2-Datei mit zu schnellem Trigger-Scrollen (2400) landet über v3→v4→v5 in einem Schritt auf 600
        let legacyV2JSON = """
        {
          "settingsVersion": 2,
          "triggerScrollSpeed": 2400,
          "bindings": [
            {"button":"l2","tap":{"copy":{}},"hold":{"none":{}},"layer":{"zoomOut":{}}},
            {"button":"r3","tap":{"middleClick":{}},"hold":{"none":{}},"layer":{"none":{}}}
          ]
        }
        """
        let migratedV2 = try JSONDecoder().decode(DesktopControlSettings.self, from: Data(legacyV2JSON.utf8))
        #expect(migratedV2.settingsVersion == DesktopControlSettings.currentVersion)
        #expect(migratedV2.triggerScrollSpeed == 600)
        #expect(migratedV2.binding(for: .l2).tap == .copy) // eigene Belegung bleibt
        #expect(migratedV2.binding(for: .r3).tap == .radialMenu)
    }

    @Test("ActionTrigger-Ermittlung liest aktuelle Belegungen für Overlays statt harter Codes")
    func actionTriggerDiscovery() {
        var settings = DesktopControlSettings()

        // Standardbelegungen der 4 Overlays
        #expect(settings.triggers(for: .radialMenu) == [.init(button: .r3, kind: .tap)])
        #expect(settings.triggers(for: .quickMenu) == [.init(button: .ps, kind: .layer)])
        #expect(settings.triggers(for: .onScreenKeyboard) == [.init(button: .triangle, kind: .tap)])
        #expect(settings.triggers(for: .gameHub).isEmpty)
        #expect(settings.isInRadialMenu(.gameHub))
        #expect(settings.triggers(for: .none).isEmpty)

        // Umbelegung: Spiele-Hub auf Options (L1-Ebene) & Radial-Menü zusätzlich auf L1-Tap
        var options = settings.binding(for: .options)
        options.layer = .gameHub
        settings.setBinding(options)
        #expect(settings.triggers(for: .gameHub) == [.init(button: .options, kind: .layer)])

        // L1 ignoriert Hold/Layer-Slots (weil L1 selbst Ebenen-Taste ist), Tap zählt weiterhin
        var l1 = settings.binding(for: desktopLayerButton)
        l1.tap = .quickMenu
        l1.hold = .gameHub
        l1.layer = .gameHub
        settings.setBinding(l1)
        #expect(settings.triggers(for: .quickMenu) == [
            .init(button: .l1, kind: .tap),
            .init(button: .ps, kind: .layer)
        ])
        #expect(settings.triggers(for: .gameHub) == [.init(button: .options, kind: .layer)])
    }

    @Test("ControllerButton.accessibilityName liefert sprechende Labels ohne Sonderzeichen-Glyphen")
    func controllerButtonAccessibilityNames() {
        L10n.withLanguage(.de) {
            #expect(ControllerButton.cross.accessibilityName == "Kreuz")
            #expect(ControllerButton.circle.accessibilityName == "Kreis")
            #expect(ControllerButton.square.accessibilityName == "Quadrat")
            #expect(ControllerButton.triangle.accessibilityName == "Dreieck")
            #expect(ControllerButton.ps.accessibilityName == "PS-Taste")
        }

        let forbiddenSymbols: [Character] = ["✕", "○", "□", "△", "↑", "↓", "←", "→"]
        for lang in ResolvedLanguage.allCases {
            L10n.withLanguage(lang) {
                for button in ControllerButton.allCases {
                    let label = button.accessibilityName
                    #expect(!label.isEmpty)
                    for sym in forbiddenSymbols {
                        #expect(!label.contains(sym), "\(lang.rawValue) \(button.rawValue) contains raw symbol \(sym)")
                    }
                }
            }
        }
    }
}

@Test func triggerChordEnterDefaultsOnAndSurvivesOldJSON() throws {
    #expect(DesktopControlSettings().triggerChordEnter == true)
    // Settings saved before the option existed load with the chord enabled
    let old = try JSONEncoder().encode(DesktopControlSettings())
    var dict = try #require(try JSONSerialization.jsonObject(with: old) as? [String: Any])
    dict.removeValue(forKey: "triggerChordEnter")
    let data = try JSONSerialization.data(withJSONObject: dict)
    let decoded = try JSONDecoder().decode(DesktopControlSettings.self, from: data)
    #expect(decoded.triggerChordEnter == true)
    // Turning it off round-trips
    var off = DesktopControlSettings(); off.triggerChordEnter = false
    let back = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(off))
    #expect(back.triggerChordEnter == false)
    // Cheat sheet mentions the chord with default L2/R2 scrolling
    L10n.withLanguage(.de) {
        let sheet = CheatSheetPresentation.build(settings: DesktopControlSettings(), frontmostBundleID: nil)
        #expect(String(describing: sheet).contains("L2 + R2 zusammen: Enter"))
    }
}


@Test func migrationV6SwapsR3AndSetsTabChordOnlyForUntouchedDefaults() throws {
    var v5 = DesktopControlSettings()
    v5.settingsVersion = 5
    v5.setBinding(ButtonBinding(.r3, tap: .middleClick, hold: .radialMenu, layer: .media(.playPause)))
    v5.setBinding(ButtonBinding(.r1, tap: .tabNext, layer: .browserForward))
    let m = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(v5))
    #expect(m.binding(for: .r3).tap == .radialMenu)
    #expect(m.binding(for: .r3).hold == .middleClick)
    #expect(m.binding(for: .r1).layer == .tabKey)
    // Eigene Belegungen bleiben unberührt
    var custom = DesktopControlSettings()
    custom.settingsVersion = 5
    custom.setBinding(ButtonBinding(.r3, tap: .copy, hold: .radialMenu, layer: .none))
    custom.setBinding(ButtonBinding(.r1, tap: .tabNext, layer: .reload))
    let k = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(custom))
    #expect(k.binding(for: .r3).tap == .copy)
    #expect(k.binding(for: .r1).layer == .reload)
}
