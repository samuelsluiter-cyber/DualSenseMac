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
            case .macControl: return "Mac-Steuerung"
            case .controller: return "Controller"
            case .gaming: return "Spielen"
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
        case .overview: return "Übersicht"
        case .mouseScroll: return "Maus & Scrollen"
        case .keyMapping: return "Tastenbelegung"
        case .quickAccess: return "Schnellzugriff"
        case .voice: return "Sprache"
        case .macros: return "Makros"
        case .triggersLight: return "Trigger & Licht"
        case .hapticsAudio: return "Haptik & Audio"
        case .gameMode: return "Spielmodus"
        case .wineMods: return "Wine & Mods"
        case .general: return "Allgemein"
        }
    }

    public var subtitle: String {
        switch self {
        case .overview: return "Controller-Status, Modus und Schnellzugriff"
        case .mouseScroll: return "Cursor-Geschwindigkeit, Totzone, Scrollen und Touchpad"
        case .keyMapping: return "Globale Belegung, L1-Ebene und App-Profile"
        case .quickAccess: return "Radial-Menü, Schnellmenü-Apps, Spiele-Hub und Overlays"
        case .voice: return "Lokale Spracheingabe mit Whisper – komplett auf deinem Mac"
        case .macros: return "Tastenabfolgen, Text, Apps und eigene Sprachbefehle"
        case .triggersLight: return "Adaptive Trigger für L2 & R2, Lightbar und Player-LEDs"
        case .hapticsAudio: return "Audio-to-Haptics über USB und haptisches Feedback"
        case .gameMode: return "Automatische Spielerkennung, Controller-Profile und Passthrough"
        case .wineMods: return "Wine/Whisky HID-Verhalten, UDP-Bridge und Bottle-Setup"
        case .general: return "Autostart, HUD, Entsperren und Diagnose"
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
