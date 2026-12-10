import Foundation

/// Sidebar navigation destinations for the macOS System-Settings-style window.
public enum NavigationRoute: String, CaseIterable, Identifiable, Codable, Sendable {
    // Gruppe 1
    case overview
    // Gruppe 2: Mac-Steuerung
    case mouseScroll
    case keyMapping
    case quickAccess
    case voice
    case macros
    // Gruppe 3: Controller
    case triggersLight
    case hapticsAudio
    // Gruppe 4: Spielen
    case gameMode
    case wineMods
    // Gruppe 5: Allgemein
    case general

    public var id: String { rawValue }

    /// Resolves a persisted `@AppStorage` raw value, falling back to `.overview` for invalid or unknown values.
    public static func resolve(_ storedRawValue: String) -> NavigationRoute {
        NavigationRoute(rawValue: storedRawValue) ?? .overview
    }

    public enum Group: String, CaseIterable, Identifiable, Sendable {
        case primary
        case macControl
        case controller
        case gaming
        case system

        public var id: String { rawValue }

        public var title: String? {
            switch self {
            case .primary: return nil
            case .macControl: return L10n.t(en: "Mac Control", de: "Mac-Steuerung", fr: "Contrôle Mac")
            case .controller: return L10n.t(en: "Controller", de: "Controller", fr: "Manette")
            case .gaming: return L10n.t(en: "Gaming", de: "Spielen", fr: "Jeu")
            case .system: return nil
            }
        }

        public var routes: [NavigationRoute] {
            switch self {
            case .primary: return [.overview]
            case .macControl: return [.mouseScroll, .keyMapping, .quickAccess, .voice, .macros]
            case .controller: return [.triggersLight, .hapticsAudio]
            case .gaming: return [.gameMode, .wineMods]
            case .system: return [.general]
            }
        }
    }

    public var group: Group {
        switch self {
        case .overview: return .primary
        case .mouseScroll, .keyMapping, .quickAccess, .voice, .macros: return .macControl
        case .triggersLight, .hapticsAudio: return .controller
        case .gameMode, .wineMods: return .gaming
        case .general: return .system
        }
    }

    public var title: String {
        switch self {
        case .overview: return L10n.t(en: "Overview", de: "Übersicht", fr: "Aperçu")
        case .mouseScroll: return L10n.t(en: "Mouse & Scrolling", de: "Maus & Scrollen", fr: "Souris & défilement")
        case .keyMapping: return L10n.t(en: "Button Mapping", de: "Tastenbelegung", fr: "Attribution des touches")
        case .quickAccess: return L10n.t(en: "Quick Access", de: "Schnellzugriff", fr: "Accès rapide")
        case .voice: return L10n.t(en: "Voice", de: "Sprache", fr: "Voix")
        case .macros: return L10n.t(en: "Macros", de: "Makros", fr: "Macros")
        case .triggersLight: return L10n.t(en: "Triggers & Light", de: "Trigger & Licht", fr: "Gâchettes & lumière")
        case .hapticsAudio: return L10n.t(en: "Haptics & Audio", de: "Haptik & Audio", fr: "Haptique & audio")
        case .gameMode: return L10n.t(en: "Game Mode", de: "Spielmodus", fr: "Mode jeu")
        case .wineMods: return L10n.t(en: "Wine & Mods", de: "Wine & Mods", fr: "Wine & mods")
        case .general: return L10n.t(en: "General", de: "Allgemein", fr: "Général")
        }
    }

    public var subtitle: String {
        switch self {
        case .overview:
            return L10n.t(
                en: "Controller status, mode, and quick access",
                de: "Controller-Status, Modus und Schnellzugriff",
                fr: "État de la manette, mode et accès rapide"
            )
        case .mouseScroll:
            return L10n.t(
                en: "Cursor speed, deadzone, scrolling, and touchpad",
                de: "Cursor-Geschwindigkeit, Totzone, Scrollen und Touchpad",
                fr: "Vitesse du curseur, zone morte, défilement et pavé tactile"
            )
        case .keyMapping:
            return L10n.t(
                en: "Global bindings, L1 layer, and per-app profiles",
                de: "Globale Belegung, L1-Ebene und App-Profile",
                fr: "Raccourcis globaux, couche L1 et profils par app"
            )
        case .quickAccess:
            return L10n.t(
                en: "Radial menu, quick launch apps, game hub, and overlays",
                de: "Radial-Menü, Schnellmenü-Apps, Spiele-Hub und Overlays",
                fr: "Menu radial, lancement rapide, hub de jeux et superpositions"
            )
        case .voice:
            return L10n.t(
                en: "Local voice input with Whisper — 100% on your Mac",
                de: "Lokale Spracheingabe mit Whisper – komplett auf deinem Mac",
                fr: "Dictée vocale locale avec Whisper — 100 % sur votre Mac"
            )
        case .macros:
            return L10n.t(
                en: "Key sequences, text, apps, and custom voice commands",
                de: "Tastenabfolgen, Text, Apps und eigene Sprachbefehle",
                fr: "Séquences de touches, texte, apps et commandes vocales"
            )
        case .triggersLight:
            return L10n.t(
                en: "Adaptive triggers for L2 & R2, lightbar, and player LEDs",
                de: "Adaptive Trigger für L2 & R2, Lightbar und Player-LEDs",
                fr: "Gâchettes adaptatives L2 & R2, barre lumineuse et LED joueur"
            )
        case .hapticsAudio:
            return L10n.t(
                en: "Audio-to-Haptics over USB and haptic feedback",
                de: "Audio-to-Haptics über USB und haptisches Feedback",
                fr: "Audio-vers-haptique par USB et retour haptique"
            )
        case .gameMode:
            return L10n.t(
                en: "Automatic game detection, controller profiles, and passthrough",
                de: "Automatische Spielerkennung, Controller-Profile und Passthrough",
                fr: "Détection automatique des jeux, profils manette et passthrough"
            )
        case .wineMods:
            return L10n.t(
                en: "Wine/Whisky HID behavior, UDP bridge, and bottle setup",
                de: "Wine/Whisky HID-Verhalten, UDP-Bridge und Bottle-Setup",
                fr: "Comportement HID Wine/Whisky, pont UDP et bouteilles"
            )
        case .general:
            return L10n.t(
                en: "Language, launch at login, HUD, unlock, and diagnostics",
                de: "Sprache, Autostart, HUD, Entsperren und Diagnose",
                fr: "Langue, démarrage, HUD, déverrouillage et diagnostic"
            )
        }
    }

    public var symbolName: String {
        switch self {
        case .overview: return "house.fill"
        case .mouseScroll: return "cursorarrow.rays"
        case .keyMapping: return "square.grid.2x2.fill"
        case .quickAccess: return "circle.grid.cross.fill"
        case .voice: return "mic.fill"
        case .macros: return "wand.and.stars"
        case .triggersLight: return "bolt.fill"
        case .hapticsAudio: return "waveform.path.ecg"
        case .gameMode: return "gamecontroller.fill"
        case .wineMods: return "wineglass.fill"
        case .general: return "gearshape.fill"
        }
    }
}
