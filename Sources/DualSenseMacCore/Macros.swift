import Foundation

// MARK: - Macros

/// One step of a macro.
public enum MacroStep: Codable, Equatable, Hashable, Sendable {
    /// Any DualSenseMac action – key combos, apps, URLs, clicks, media keys, other macros …
    case action(DesktopAction)
    /// Types literal text.
    case text(String)
    /// Waits before the next step.
    case delay(milliseconds: Int)

    public var displayName: String {
        switch self {
        case .action(let a): return a.displayName
        case .text(let t): return "Text: „\(t)“"
        case .delay(let ms): return String(format: "Pause %.1f s", Double(ms) / 1000)
        }
    }

    public var symbol: String {
        switch self {
        case .action(.keyCombo): return "command"
        case .action(.openApp): return "app.badge"
        case .action(.openURL): return "globe"
        case .action(.macro): return "wand.and.stars"
        case .action: return "bolt.fill"
        case .text: return "character.cursor.ibeam"
        case .delay: return "timer"
        }
    }
}

/// A named sequence of steps, triggerable by a button, the quick menu or a voice phrase.
public struct Macro: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var steps: [MacroStep]
    /// Optional exact voice phrase (e.g. „Feierabend“). „Makro <Name>“ always works too.
    public var voicePhrase: String

    public init(id: UUID = UUID(), name: String, steps: [MacroStep] = [], voicePhrase: String = "") {
        self.id = id
        self.name = name
        self.steps = steps
        self.voicePhrase = voicePhrase
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Makro"
        steps = try c.decodeIfPresent([MacroStep].self, forKey: .steps) ?? []
        voicePhrase = try c.decodeIfPresent(String.self, forKey: .voicePhrase) ?? ""
    }

    /// Ready-made examples for the „Vorlage“ menu.
    public static var templates: [Macro] {
        [
            Macro(name: "YouTube", steps: [.action(.openURL("https://www.youtube.com"))], voicePhrase: "youtube"),
            Macro(name: "Neuer Tab + Suche", steps: [
                .action(.newTab), .delay(milliseconds: 250), .text("wetter heute"), .action(.enter)
            ]),
            Macro(name: "Fenster aufräumen", steps: [
                .action(.keyCombo(KeyCombo(4, command: true, option: true))) // ⌥⌘H – andere ausblenden
            ], voicePhrase: "aufräumen"),
            Macro(name: "Screenshot ins Clipboard", steps: [
                .action(.keyCombo(KeyCombo(21, command: true, control: true, shift: true))) // ⌃⇧⌘4
            ])
        ]
    }
}

public extension DesktopControlSettings {
    /// Keeps `.macro(id:name:)` references in bindings in sync with renamed macros and
    /// clears references to deleted ones.
    mutating func syncMacroReferences() {
        let names = Dictionary(uniqueKeysWithValues: macros.map { ($0.id, $0.name) })
        func fix(_ action: DesktopAction) -> DesktopAction {
            guard case .macro(let id, _) = action else { return action }
            guard let name = names[id] else { return .none }
            return .macro(id: id, name: name)
        }
        bindings = bindings.map { b in
            var b = b
            b.tap = fix(b.tap); b.hold = fix(b.hold); b.layer = fix(b.layer)
            return b
        }
        for i in appProfiles.indices {
            appProfiles[i].overrides = appProfiles[i].overrides.map { b in
                var b = b
                b.tap = fix(b.tap); b.hold = fix(b.hold); b.layer = fix(b.layer)
                return b
            }
        }
        gamePSTap = fix(gamePSTap)
        radialItems = radialItems.map { item in
            var item = item
            item.action = fix(item.action)
            return item
        }
        for i in macros.indices {
            macros[i].steps = macros[i].steps.compactMap { step in
                if case .action(let a) = step {
                    let fixed = fix(a)
                    return fixed == .none ? nil : .action(fixed)
                }
                return step
            }
        }
    }
}

// MARK: - Voice commands

/// What a short spoken utterance should do instead of being typed.
public enum VoiceCommand: Equatable, Sendable {
    case action(DesktopAction)
    case runMacro(UUID)
    /// „Öffne Spotify“ – resolved to an installed app (or website) by the app layer.
    case open(String)
    case webSearch(String)
}

public enum VoiceCommandParser {
    /// Lowercased, punctuation stripped (preserving internal dots in domains/versions like `spiegel.de` or `6.0`),
    /// whitespace collapsed, polite filler removed.
    public static func normalize(_ text: String) -> String {
        let lower = text.lowercased()
        let drop = CharacterSet.punctuationCharacters.union(.symbols).subtracting(CharacterSet(charactersIn: "+-"))
        let scalars = Array(lower.unicodeScalars)
        var cleaned: [UnicodeScalar] = []
        cleaned.reserveCapacity(scalars.count)
        for i in scalars.indices {
            let sc = scalars[i]
            if sc == "." {
                let prevIsAlnum = i > 0 && CharacterSet.alphanumerics.contains(scalars[i - 1])
                let nextIsAlnum = i + 1 < scalars.count && CharacterSet.alphanumerics.contains(scalars[i + 1])
                cleaned.append((prevIsAlnum && nextIsAlnum) ? sc : " ")
            } else {
                cleaned.append(drop.contains(sc) ? " " : sc)
            }
        }
        let s = String(String.UnicodeScalarView(cleaned))
        var words = s.split(whereSeparator: \.isWhitespace).map(String.init)
        while let first = words.first, ["bitte", "hey", "ok", "okay", "computer", "mac", "äh", "ähm"].contains(first) { words.removeFirst() }
        while let last = words.last, ["bitte", "danke"].contains(last) { words.removeLast() }
        return words.joined(separator: " ")
    }

    /// Exact phrases → actions (only used when the whole utterance matches).
    public static let builtIns: [String: DesktopAction] = {
        var m: [String: DesktopAction] = [:]
        func add(_ action: DesktopAction, _ phrases: String...) { for p in phrases { m[p] = action } }
        add(.newTab, "neuer tab", "neuen tab", "neues tab", "tab öffnen", "neuen tab öffnen")
        add(.closeTab, "tab schließen", "tab zu", "schließe tab", "schließ den tab", "tab zumachen")
        add(.reopenTab, "tab wiederherstellen", "tab zurück")
        add(.closeWindow, "fenster schließen", "schließe fenster", "fenster zu")
        add(.browserBack, "zurück", "geh zurück", "gehe zurück", "seite zurück")
        add(.browserForward, "vorwärts", "seite vor")
        add(.reload, "neu laden", "aktualisieren", "seite neu laden")
        add(.tabNext, "nächster tab")
        add(.tabPrevious, "vorheriger tab", "letzter tab")
        add(.addressBar, "adressleiste")
        add(.copy, "kopieren", "kopiere das")
        add(.paste, "einfügen", "füge ein")
        add(.cut, "ausschneiden")
        add(.undo, "rückgängig", "rückgängig machen")
        add(.keyCombo(KeyCombo(16, command: true, shift: true)), "wiederholen", "wiederherstellen")
        add(.selectAll, "alles markieren", "alles auswählen")
        add(.keyCombo(KeyCombo(1, command: true)), "speichern", "speicher das")
        add(.keyCombo(KeyCombo(3, command: true)), "suchen", "finden")
        add(.keyCombo(KeyCombo(45, command: true)), "neues fenster")
        add(.enter, "enter", "absenden", "senden", "abschicken", "bestätigen")
        add(.escape, "escape", "abbrechen")
        add(.media(.volumeUp), "lauter")
        add(.media(.volumeDown), "leiser")
        add(.media(.mute), "stumm", "ton aus", "ton an", "stummschalten")
        add(.media(.playPause), "pause", "play", "abspielen", "weiter abspielen", "stopp", "stop")
        add(.media(.next), "nächster titel", "nächstes lied", "nächster song", "skip")
        add(.media(.previous), "vorheriger titel", "letztes lied", "vorheriges lied")
        add(.fullscreen, "vollbild", "vollbildmodus")
        add(.minimize, "minimieren", "fenster minimieren")
        add(.showDesktop, "schreibtisch", "desktop", "zeig den schreibtisch")
        add(.missionControl, "mission control", "alle fenster")
        add(.screenshotTool, "bildschirmfoto", "screenshot")
        add(.lockScreen, "bildschirm sperren", "mac sperren", "sperren")
        add(.spotlight, "spotlight")
        add(.quitApp, "app beenden", "programm beenden")
        add(.onScreenKeyboard, "tastatur", "bildschirmtastatur")
        add(.gameHub, "spiele", "meine spiele", "spiele hub")
        add(.zoomIn, "zoom rein", "größer", "vergrößern")
        add(.zoomOut, "zoom raus", "kleiner", "verkleinern")
        add(.media(.brightnessUp), "heller")
        add(.media(.brightnessDown), "dunkler")
        return m
    }()

    /// Well-known websites for „Öffne YouTube“ when no app with that name is installed.
    public static let websites: [String: String] = [
        "youtube": "https://www.youtube.com", "google": "https://www.google.com",
        "netflix": "https://www.netflix.com", "twitch": "https://www.twitch.tv",
        "reddit": "https://www.reddit.com", "github": "https://github.com",
        "gmail": "https://mail.google.com", "chatgpt": "https://chatgpt.com",
        "claude": "https://claude.ai", "amazon": "https://www.amazon.de",
        "wikipedia": "https://de.wikipedia.org", "instagram": "https://www.instagram.com",
        "x": "https://x.com", "twitter": "https://x.com", "disney plus": "https://www.disneyplus.com",
        "prime video": "https://www.primevideo.com", "spotify": "https://open.spotify.com",
        "whatsapp": "https://web.whatsapp.com", "maps": "https://maps.google.com",
        "google maps": "https://maps.google.com"
    ]

    private static let openPrefixes = ["öffne die app ", "öffne ", "öffnen ", "öffnet ", "starte ", "start ", "open ", "gehe zu ", "geh zu ", "geh auf ", "zeig mir "]
    private static let searchPrefixes = ["suche nach ", "such nach ", "suche im internet nach ", "google nach ", "google ", "googel ", "googlen ", "suche "]
    private static let macroPrefixes = ["starte makro ", "starte das makro ", "makro starten ", "führe makro ", "makro ", "macro "]

    /// Returns a command if the *whole* utterance is one; otherwise nil (→ dictate it as text).
    public static func parse(_ text: String, macros: [Macro]) -> VoiceCommand? {
        let n = normalize(text)
        guard !n.isEmpty else { return nil }
        let wordCount = n.split(separator: " ").count
        guard wordCount <= 8 else { return nil }

        // 1. Custom voice phrases + „Makro <Name>“
        for macro in macros {
            let phrase = normalize(macro.voicePhrase)
            if !phrase.isEmpty && n == phrase { return .runMacro(macro.id) }
        }
        for prefix in macroPrefixes where n.hasPrefix(prefix) {
            let rest = String(n.dropFirst(prefix.count))
            if let m = macros.first(where: { normalize($0.name) == rest })
                ?? macros.first(where: { !rest.isEmpty && normalize($0.name).contains(rest) }) {
                return .runMacro(m.id)
            }
        }

        // 2. Fixed commands
        if wordCount <= 4, let action = builtIns[n] { return .action(action) }

        // 3. Web search
        for prefix in searchPrefixes where n.hasPrefix(prefix) {
            let rest = String(n.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return .webSearch(rest) }
        }

        // 4. Open app / website (max 4 words for the name)
        for prefix in openPrefixes where n.hasPrefix(prefix) {
            var rest = String(n.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            for article in ["mal ", "die ", "den ", "das ", "app ", "programm "] where rest.hasPrefix(article) { rest.removeFirst(article.count) }
            for suffix in [" app", " auf", " öffnen"] where rest.hasSuffix(suffix) { rest.removeLast(suffix.count) }
            if !rest.isEmpty && rest.split(separator: " ").count <= 4 { return .open(rest) }
        }
        return nil
    }

    /// URL for a spoken site name („youtube“, „spiegel.de“, „heise punkt de“), if it looks like one.
    public static func websiteURL(for name: String) -> URL? {
        let n = normalize(name)
        if let known = websites[n] { return URL(string: known) }
        let domain = n.replacingOccurrences(of: " punkt ", with: ".").replacingOccurrences(of: " ", with: "")
        guard domain.contains("."), !domain.hasPrefix("."), !domain.hasSuffix("."), !domain.contains("..") else {
            return nil
        }
        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2,
              labels.allSatisfy({ !$0.isEmpty }),
              let tld = labels.last, tld.count >= 2, tld.allSatisfy(\.isLetter) else {
            return nil
        }
        guard let url = URL(string: "https://\(domain)"), let host = url.host, host.contains(".") else {
            return nil
        }
        return url
    }

    public static func searchURL(for query: String) -> URL? {
        var c = URLComponents(string: "https://www.google.com/search")
        c?.queryItems = [URLQueryItem(name: "q", value: query)]
        return c?.url
    }
}
