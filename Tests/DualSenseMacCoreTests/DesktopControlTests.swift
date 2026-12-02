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
}
