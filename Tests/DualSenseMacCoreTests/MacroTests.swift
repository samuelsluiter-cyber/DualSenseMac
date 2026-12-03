import Foundation
import Testing
@testable import DualSenseMacCore

@Suite("Makros & Sprachbefehle")
struct MacroTests {
    let feierabend = Macro(name: "Feierabend", steps: [.action(.quitApp)], voicePhrase: "Feierabend")
    let youtube = Macro(name: "YouTube Musik", steps: [.action(.openURL("https://music.youtube.com"))])

    @Test("Feste Befehle greifen nur, wenn der ganze Satz ein Befehl ist")
    func builtIns() {
        #expect(VoiceCommandParser.parse("Neuer Tab.", macros: []) == .action(.newTab))
        #expect(VoiceCommandParser.parse("Bitte kopieren!", macros: []) == .action(.copy))
        #expect(VoiceCommandParser.parse("Nächstes Lied", macros: []) == .action(.media(.next)))
        #expect(VoiceCommandParser.parse("Ich gehe morgen zurück nach Hause.", macros: []) == nil)
        #expect(VoiceCommandParser.parse("Kannst du das bitte kopieren und mir schicken", macros: []) == nil)
    }

    @Test("Öffnen, Webseiten und Suche")
    func openAndSearch() {
        #expect(VoiceCommandParser.parse("Öffne Spotify.", macros: []) == .open("spotify"))
        #expect(VoiceCommandParser.parse("Starte die App Visual Studio Code", macros: []) == .open("visual studio code"))
        #expect(VoiceCommandParser.parse("Suche nach Wetter in Berlin", macros: []) == .webSearch("wetter in berlin"))
        #expect(VoiceCommandParser.websiteURL(for: "YouTube")?.host == "www.youtube.com")
        #expect(VoiceCommandParser.websiteURL(for: "spiegel punkt de")?.absoluteString == "https://spiegel.de")
        #expect(VoiceCommandParser.websiteURL(for: "spiegel.de")?.absoluteString == "https://spiegel.de")
        #expect(VoiceCommandParser.parse("Öffne spiegel.de.", macros: []) == .open("spiegel.de"))
        #expect(VoiceCommandParser.parse("Öffne www.heise.de", macros: []) == .open("www.heise.de"))
        #expect(VoiceCommandParser.websiteURL(for: "www.heise.de")?.absoluteString == "https://www.heise.de")
        #expect(VoiceCommandParser.parse("Suche nach Swift 6.0", macros: []) == .webSearch("swift 6.0"))
        #expect(VoiceCommandParser.websiteURL(for: "mein hund") == nil)
        #expect(VoiceCommandParser.websiteURL(for: "foo..bar") == nil)
        #expect(VoiceCommandParser.websiteURL(for: "version 6.0") == nil)
        #expect(VoiceCommandParser.searchURL(for: "a&b")?.absoluteString.contains("a%26b") == true)
    }

    @Test("Makros per eigenem Sprachbefehl oder „Makro <Name>“")
    func macroVoice() {
        let macros = [feierabend, youtube]
        #expect(VoiceCommandParser.parse("Feierabend!", macros: macros) == .runMacro(feierabend.id))
        #expect(VoiceCommandParser.parse("Makro YouTube Musik", macros: macros) == .runMacro(youtube.id))
        #expect(VoiceCommandParser.parse("Starte Makro youtube", macros: macros) == .runMacro(youtube.id))
    }

    @Test("Umbenennen/Löschen hält Belegungen inkl. App-Profile konsistent")
    func syncReferences() {
        var s = DesktopControlSettings()
        s.macros = [feierabend, youtube]
        s.setBinding(ButtonBinding(.triangle, tap: .macro(id: feierabend.id, name: "alt"), layer: .macro(id: youtube.id, name: "YouTube Musik")))
        s.appProfiles = [
            AppBindingProfile(
                bundleID: "com.spotify.client",
                appName: "Spotify",
                overrides: [
                    ButtonBinding(
                        .square,
                        tap: .macro(id: feierabend.id, name: "alt"),
                        hold: .macro(id: youtube.id, name: "YouTube Musik"),
                        layer: .macro(id: feierabend.id, name: "alt")
                    ),
                    ButtonBinding(.dpadRight, tap: .media(.next))
                ]
            )
        ]

        s.macros[0].name = "Schluss"
        s.syncMacroReferences()
        #expect(s.binding(for: .triangle).tap == .macro(id: feierabend.id, name: "Schluss"))
        let afterRename = s.effectiveBinding(for: .square, frontmostBundleID: "com.spotify.client")
        #expect(afterRename.tap == .macro(id: feierabend.id, name: "Schluss"))
        #expect(afterRename.hold == .macro(id: youtube.id, name: "YouTube Musik"))
        #expect(afterRename.layer == .macro(id: feierabend.id, name: "Schluss"))

        s.macros.removeAll { $0.id == youtube.id }
        s.syncMacroReferences()
        #expect(s.binding(for: .triangle).layer == DesktopAction.none)
        let afterDelete = s.effectiveBinding(for: .square, frontmostBundleID: "com.spotify.client")
        #expect(afterDelete.tap == .macro(id: feierabend.id, name: "Schluss"))
        #expect(afterDelete.hold == DesktopAction.none)
        #expect(afterDelete.layer == .macro(id: feierabend.id, name: "Schluss"))
        // Unrelated override in the same profile stays intact
        #expect(s.effectiveBinding(for: .dpadRight, frontmostBundleID: "com.spotify.client").tap == .media(.next))
    }

    @Test("Makros überleben Speichern, alte Dateien bekommen Standardwerte")
    func persistence() throws {
        var s = DesktopControlSettings()
        s.macros = [Macro(name: "Test", steps: [.text("Hallo"), .delay(milliseconds: 300), .action(.keyCombo(KeyCombo(1, command: true)))], voicePhrase: "test")]
        s.setBinding(ButtonBinding(.r3, tap: .macro(id: s.macros[0].id, name: "Test")))
        let back = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONEncoder().encode(s))
        #expect(back == s)
        let old = try JSONDecoder().decode(DesktopControlSettings.self, from: Data("{}".utf8))
        #expect(old.macros.isEmpty && old.voiceCommandsEnabled)
    }
}

@Suite("Trigger-Scrollen")
struct TriggerScrollTests {
    @Test("Druck = Tempo: Totzone, weich am Anfang, voll = Maximum")
    func speed() {
        #expect(StickMath.triggerScrollSpeed(value: 0.03, maxSpeed: 2000) == 0)
        let light = StickMath.triggerScrollSpeed(value: 0.3, maxSpeed: 2000)
        #expect(light > 0 && light < 400)
        #expect(abs(StickMath.triggerScrollSpeed(value: 1, maxSpeed: 2000) - 2000) < 1e-9)
    }

    @Test("Alte Standardbelegung (Präzision/Turbo) wird einmalig auf Scrollen umgestellt, eigene bleibt")
    func migration() throws {
        var old = DesktopControlSettings()
        old.setBinding(ButtonBinding(.l2, tap: .precisionCursor, layer: .zoomOut))
        old.setBinding(ButtonBinding(.r2, tap: .turboCursor, layer: .zoomIn))
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json.removeValue(forKey: "settingsVersion")
        let migrated = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(migrated.binding(for: .l2).tap == .analogScrollUp)
        #expect(migrated.binding(for: .r2).tap == .analogScrollDown)

        var custom = old
        custom.setBinding(ButtonBinding(.r2, tap: .leftClick))
        var json2 = try JSONSerialization.jsonObject(with: JSONEncoder().encode(custom)) as! [String: Any]
        json2.removeValue(forKey: "settingsVersion")
        let kept = try JSONDecoder().decode(DesktopControlSettings.self, from: JSONSerialization.data(withJSONObject: json2))
        #expect(kept.binding(for: .r2).tap == .leftClick)
        #expect(kept.binding(for: .l2).tap == .precisionCursor)
    }
}

