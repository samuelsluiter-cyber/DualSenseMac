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
        #expect(VoiceCommandParser.websiteURL(for: "mein hund") == nil)
        #expect(VoiceCommandParser.searchURL(for: "a&b")?.absoluteString.contains("a%26b") == true)
    }

    @Test("Makros per eigenem Sprachbefehl oder „Makro <Name>“")
    func macroVoice() {
        let macros = [feierabend, youtube]
        #expect(VoiceCommandParser.parse("Feierabend!", macros: macros) == .runMacro(feierabend.id))
        #expect(VoiceCommandParser.parse("Makro YouTube Musik", macros: macros) == .runMacro(youtube.id))
        #expect(VoiceCommandParser.parse("Starte Makro youtube", macros: macros) == .runMacro(youtube.id))
    }

    @Test("Umbenennen/Löschen hält Belegungen konsistent")
    func syncReferences() {
        var s = DesktopControlSettings()
        s.macros = [feierabend, youtube]
        s.setBinding(ButtonBinding(.triangle, tap: .macro(id: feierabend.id, name: "alt"), layer: .macro(id: youtube.id, name: "YouTube Musik")))
        s.macros[0].name = "Schluss"
        s.syncMacroReferences()
        #expect(s.binding(for: .triangle).tap == .macro(id: feierabend.id, name: "Schluss"))
        s.macros.removeAll { $0.id == youtube.id }
        s.syncMacroReferences()
        #expect(s.binding(for: .triangle).layer == DesktopAction.none)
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
