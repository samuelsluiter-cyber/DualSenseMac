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
        case .text(let t): return L10n.t(en: "Text: “\(t)”", de: "Text: „\(t)“", fr: "Texte : « \(t) »")
        case .delay(let ms):
            let seconds = String(format: "%.1f", Double(ms) / 1000)
            return L10n.t(en: "Pause \(seconds) s", de: "Pause \(seconds) s", fr: "Pause \(seconds) s")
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

    /// Ready-made examples for the templates menu.
    public static var templates: [Macro] {
        [
            Macro(name: "YouTube", steps: [.action(.openURL("https://www.youtube.com"))], voicePhrase: "youtube"),
            Macro(
                name: L10n.t(en: "New Tab + Search", de: "Neuer Tab + Suche", fr: "Nouvel onglet + recherche"),
                steps: [
                    .action(.newTab),
                    .delay(milliseconds: 250),
                    .text(L10n.t(en: "weather today", de: "wetter heute", fr: "météo aujourd'hui")),
                    .action(.enter)
                ]
            ),
            Macro(
                name: L10n.t(en: "Tidy Windows", de: "Fenster aufräumen", fr: "Ranger les fenêtres"),
                steps: [
                    .action(.keyCombo(KeyCombo(4, command: true, option: true))) // ⌥⌘H – hide others
                ],
                voicePhrase: L10n.t(en: "tidy up", de: "aufräumen", fr: "ranger")
            ),
            Macro(
                name: L10n.t(en: "Screenshot to Clipboard", de: "Screenshot ins Clipboard", fr: "Capture dans le presse-papiers"),
                steps: [
                    .action(.keyCombo(KeyCombo(21, command: true, control: true, shift: true))) // ⌃⇧⌘4
                ]
            )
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
        while let first = words.first, ["bitte", "hey", "ok", "okay", "computer", "mac", "äh", "ähm", "please", "um", "uh", "euh", "salut", "dis"].contains(first) { words.removeFirst() }
        while let last = words.last, ["bitte", "danke", "please", "thanks", "merci"].contains(last) { words.removeLast() }
        return words.joined(separator: " ")
    }

    /// Exact phrases → actions (only used when the whole utterance matches). Supports German, English, and French.
    public static let builtIns: [String: DesktopAction] = {
        var m: [String: DesktopAction] = [:]
        func add(_ action: DesktopAction, _ phrases: String...) { for p in phrases { m[p] = action } }
        add(.newTab,
            "neuer tab", "neuen tab", "neues tab", "tab öffnen", "neuen tab öffnen",
            "new tab", "open tab", "open new tab",
            "nouvel onglet", "ouvrir onglet", "ouvrir un nouvel onglet")
        add(.closeTab,
            "tab schließen", "tab zu", "schließe tab", "schließ den tab", "tab zumachen",
            "close tab", "close this tab",
            "fermer onglet", "fermer l'onglet", "ferme l'onglet")
        add(.reopenTab,
            "tab wiederherstellen", "tab zurück",
            "reopen tab", "reopen closed tab",
            "rouvrir onglet", "rouvrir l'onglet")
        add(.closeWindow,
            "fenster schließen", "schließe fenster", "fenster zu",
            "close window", "close this window",
            "fermer fenêtre", "fermer la fenêtre")
        add(.browserBack,
            "zurück", "geh zurück", "gehe zurück", "seite zurück",
            "back", "go back", "page back",
            "retour", "page précédente")
        add(.browserForward,
            "vorwärts", "seite vor",
            "forward", "go forward", "page forward",
            "avancer", "page suivante")
        add(.reload,
            "neu laden", "aktualisieren", "seite neu laden",
            "reload", "refresh", "reload page", "refresh page",
            "recharger", "actualiser", "recharger la page")
        add(.tabNext,
            "nächster tab", "next tab", "onglet suivant")
        add(.tabPrevious,
            "vorheriger tab", "letzter tab", "previous tab", "onglet précédent")
        add(.addressBar,
            "adressleiste", "address bar", "barre d'adresse")
        add(.copy,
            "kopieren", "kopiere das", "copy", "copy that", "copier")
        add(.paste,
            "einfügen", "füge ein", "paste", "coller")
        add(.cut,
            "ausschneiden", "cut", "couper")
        add(.undo,
            "rückgängig", "rückgängig machen", "undo", "annuler")
        add(.keyCombo(KeyCombo(16, command: true, shift: true)),
            "wiederholen", "wiederherstellen", "redo", "rétablir")
        add(.selectAll,
            "alles markieren", "alles auswählen", "select all", "tout sélectionner")
        add(.keyCombo(KeyCombo(1, command: true)),
            "speichern", "speicher das", "save", "enregistrer", "sauvegarder")
        add(.keyCombo(KeyCombo(3, command: true)),
            "suchen", "finden", "find", "rechercher")
        add(.keyCombo(KeyCombo(45, command: true)),
            "neues fenster", "new window", "nouvelle fenêtre")
        add(.enter,
            "enter", "absenden", "senden", "abschicken", "bestätigen",
            "return", "submit", "send", "confirm",
            "entrée", "envoyer", "valider", "confirmer")
        add(.escape,
            "escape", "abbrechen", "cancel", "échap", "annuler action")
        add(.media(.volumeUp),
            "lauter", "volume up", "louder", "plus fort", "monter le son")
        add(.media(.volumeDown),
            "leiser", "volume down", "quieter", "moins fort", "baisser le son")
        add(.media(.mute),
            "stumm", "ton aus", "ton an", "stummschalten",
            "mute", "unmute", "toggle mute",
            "muet", "couper le son", "activer le son")
        add(.media(.playPause),
            "pause", "play", "abspielen", "weiter abspielen", "stopp", "stop",
            "resume", "play pause", "lecture", "reprendre")
        add(.media(.next),
            "nächster titel", "nächstes lied", "nächster song", "skip",
            "next track", "next song", "piste suivante", "chanson suivante")
        add(.media(.previous),
            "vorheriger titel", "letztes lied", "vorheriges lied",
            "previous track", "previous song", "piste précédente", "chanson précédente")
        add(.fullscreen,
            "vollbild", "vollbildmodus", "fullscreen", "full screen", "plein écran")
        add(.minimize,
            "minimieren", "fenster minimieren", "minimize", "minimize window", "réduire", "réduire la fenêtre")
        add(.showDesktop,
            "schreibtisch", "desktop", "zeig den schreibtisch",
            "show desktop", "afficher le bureau", "bureau")
        add(.missionControl,
            "mission control", "alle fenster", "all windows", "toutes les fenêtres")
        add(.screenshotTool,
            "bildschirmfoto", "screenshot", "take screenshot", "capture d'écran")
        add(.lockScreen,
            "bildschirm sperren", "mac sperren", "sperren",
            "lock screen", "lock mac", "verrouiller l'écran", "verrouiller le mac")
        add(.spotlight, "spotlight")
        add(.quitApp,
            "app beenden", "programm beenden", "quit app", "quit application", "quitter l'app", "quitter l'application")
        add(.onScreenKeyboard,
            "tastatur", "bildschirmtastatur", "keyboard", "on screen keyboard", "clavier", "clavier virtuel")
        add(.gameHub,
            "spiele", "meine spiele", "spiele hub", "games", "my games", "game hub", "jeux", "mes jeux", "hub de jeux")
        add(.zoomIn,
            "zoom rein", "größer", "vergrößern", "zoom in", "zoomer")
        add(.zoomOut,
            "zoom raus", "kleiner", "verkleinern", "zoom out", "dézoomer")
        add(.media(.brightnessUp),
            "heller", "brightness up", "brighter", "plus lumineux")
        add(.media(.brightnessDown),
            "dunkler", "brightness down", "dimmer", "moins lumineux")
        return m
    }()

    /// Well-known websites for „Öffne YouTube“ / "Open YouTube" / "Ouvre YouTube" when no app with that name is installed.
    public static let websites: [String: String] = [
        "youtube": "https://www.youtube.com", "google": "https://www.google.com",
        "netflix": "https://www.netflix.com", "twitch": "https://www.twitch.tv",
        "reddit": "https://www.reddit.com", "github": "https://github.com",
        "gmail": "https://mail.google.com", "chatgpt": "https://chatgpt.com",
        "claude": "https://claude.ai", "amazon": "https://www.amazon.com",
        "wikipedia": "https://www.wikipedia.org", "instagram": "https://www.instagram.com",
        "x": "https://x.com", "twitter": "https://x.com", "disney plus": "https://www.disneyplus.com",
        "prime video": "https://www.primevideo.com", "spotify": "https://open.spotify.com",
        "whatsapp": "https://web.whatsapp.com", "maps": "https://maps.google.com",
        "google maps": "https://maps.google.com"
    ]

    private static let openPrefixes = [
        "öffne die app ", "öffne ", "öffnen ", "öffnet ", "starte ", "start ", "gehe zu ", "geh zu ", "geh auf ", "zeig mir ",
        "open the app ", "open app ", "open ", "launch ", "go to ", "show me ",
        "ouvre l'app ", "ouvrir l'app ", "ouvre ", "ouvrir ", "lance ", "lancer ", "va sur ", "aller sur "
    ]
    private static let searchPrefixes = [
        "suche nach ", "such nach ", "suche im internet nach ", "google nach ", "google ", "googel ", "googlen ", "suche ",
        "search for ", "search the web for ", "search ", "look up ",
        "cherche ", "chercher ", "recherche ", "rechercher "
    ]
    private static let macroPrefixes = [
        "starte makro ", "starte das makro ", "makro starten ", "führe makro ", "makro ",
        "run macro ", "start macro ", "execute macro ", "macro ",
        "lance macro ", "lancer macro ", "exécute macro ", "exécuter macro "
    ]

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
            for article in ["mal ", "die ", "den ", "das ", "app ", "programm ", "the ", "le ", "la ", "les ", "l'"] where rest.hasPrefix(article) { rest.removeFirst(article.count) }
            for suffix in [" app", " auf", " öffnen"] where rest.hasSuffix(suffix) { rest.removeLast(suffix.count) }
            if !rest.isEmpty && rest.split(separator: " ").count <= 4 { return .open(rest) }
        }
        return nil
    }

    /// URL for a spoken site name („youtube“, „spiegel.de“, „heise punkt de“, "example dot com"), if it looks like one.
    public static func websiteURL(for name: String) -> URL? {
        let n = normalize(name)
        if let known = websites[n] { return URL(string: known) }
        let domain = n
            .replacingOccurrences(of: " punkt ", with: ".")
            .replacingOccurrences(of: " dot ", with: ".")
            .replacingOccurrences(of: " point ", with: ".")
            .replacingOccurrences(of: " ", with: "")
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
