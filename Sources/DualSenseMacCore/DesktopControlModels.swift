import Foundation

// MARK: - Controller Buttons

/// All physical buttons that can be mapped for Mac desktop control (PlayStation naming).
public enum ControllerButton: String, Codable, CaseIterable, Identifiable, Sendable {
    case cross, circle, square, triangle
    case l1, r1, l2, r2
    case dpadUp, dpadDown, dpadLeft, dpadRight
    case l3, r3
    case options, create, ps, touchpadClick, mute

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cross: return L10n.t(en: "✕ Cross", de: "✕ Kreuz", fr: "✕ Croix")
        case .circle: return L10n.t(en: "○ Circle", de: "○ Kreis", fr: "○ Cercle")
        case .square: return L10n.t(en: "□ Square", de: "□ Quadrat", fr: "□ Carré")
        case .triangle: return L10n.t(en: "△ Triangle", de: "△ Dreieck", fr: "△ Triangle")
        case .l1: return "L1"
        case .r1: return "R1"
        case .l2: return "L2"
        case .r2: return "R2"
        case .dpadUp: return L10n.t(en: "D-Pad ↑", de: "Steuerkreuz ↑", fr: "Croix dir. ↑")
        case .dpadDown: return L10n.t(en: "D-Pad ↓", de: "Steuerkreuz ↓", fr: "Croix dir. ↓")
        case .dpadLeft: return L10n.t(en: "D-Pad ←", de: "Steuerkreuz ←", fr: "Croix dir. ←")
        case .dpadRight: return L10n.t(en: "D-Pad →", de: "Steuerkreuz →", fr: "Croix dir. →")
        case .l3: return L10n.t(en: "L3 (Left Stick Click)", de: "L3 (Stick links drücken)", fr: "L3 (Clic stick gauche)")
        case .r3: return L10n.t(en: "R3 (Right Stick Click)", de: "R3 (Stick rechts drücken)", fr: "R3 (Clic stick droit)")
        case .options: return "Options ≡"
        case .create: return "Create / Share"
        case .ps: return L10n.t(en: "PS Button", de: "PS-Taste", fr: "Touche PS")
        case .touchpadClick: return L10n.t(en: "Touchpad Click", de: "Touchpad-Klick", fr: "Clic pavé tactile")
        case .mute: return L10n.t(en: "Mic Button (DualSense)", de: "Mikrofon-Taste (DualSense)", fr: "Touche micro (DualSense)")
        }
    }

    public var shortName: String {
        switch self {
        case .cross: return "✕"
        case .circle: return "○"
        case .square: return "□"
        case .triangle: return "△"
        case .l1: return "L1"
        case .r1: return "R1"
        case .l2: return "L2"
        case .r2: return "R2"
        case .dpadUp: return "↑"
        case .dpadDown: return "↓"
        case .dpadLeft: return "←"
        case .dpadRight: return "→"
        case .l3: return "L3"
        case .r3: return "R3"
        case .options: return "Options"
        case .create: return "Create"
        case .ps: return "PS"
        case .touchpadClick: return "Touchpad"
        case .mute: return "🎙 Mute"
        }
    }

    public var isDpad: Bool {
        switch self {
        case .dpadUp, .dpadDown, .dpadLeft, .dpadRight: return true
        default: return false
        }
    }

    /// Spoken label for VoiceOver and accessibility descriptions (avoids raw Unicode symbols).
    public var accessibilityName: String {
        switch self {
        case .cross: return L10n.t(en: "Cross", de: "Kreuz", fr: "Croix")
        case .circle: return L10n.t(en: "Circle", de: "Kreis", fr: "Cercle")
        case .square: return L10n.t(en: "Square", de: "Quadrat", fr: "Carré")
        case .triangle: return L10n.t(en: "Triangle", de: "Dreieck", fr: "Triangle")
        case .l1: return "L1"
        case .r1: return "R1"
        case .l2: return "L2"
        case .r2: return "R2"
        case .dpadUp: return L10n.t(en: "D-Pad Up", de: "Steuerkreuz hoch", fr: "Croix directionnelle haut")
        case .dpadDown: return L10n.t(en: "D-Pad Down", de: "Steuerkreuz runter", fr: "Croix directionnelle bas")
        case .dpadLeft: return L10n.t(en: "D-Pad Left", de: "Steuerkreuz links", fr: "Croix directionnelle gauche")
        case .dpadRight: return L10n.t(en: "D-Pad Right", de: "Steuerkreuz rechts", fr: "Croix directionnelle droite")
        case .l3: return L10n.t(en: "L3, left stick", de: "L3, linker Stick", fr: "L3, stick gauche")
        case .r3: return L10n.t(en: "R3, right stick", de: "R3, rechter Stick", fr: "R3, stick droit")
        case .options: return "Options"
        case .create: return "Create"
        case .ps: return L10n.t(en: "PS Button", de: "PS-Taste", fr: "Touche PS")
        case .touchpadClick: return L10n.t(en: "Touchpad Click", de: "Touchpad-Klick", fr: "Clic pavé tactile")
        case .mute: return L10n.t(en: "Mic Button", de: "Mikrofon-Taste", fr: "Touche micro")
        }
    }
}

// MARK: - Key Combos

public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt16
    public var command: Bool
    public var option: Bool
    public var control: Bool
    public var shift: Bool

    public init(_ keyCode: UInt16, command: Bool = false, option: Bool = false, control: Bool = false, shift: Bool = false) {
        self.keyCode = keyCode
        self.command = command
        self.option = option
        self.control = control
        self.shift = shift
    }

    public var displayString: String {
        var s = ""
        if control { s += "⌃" }
        if option { s += "⌥" }
        if shift { s += "⇧" }
        if command { s += "⌘" }
        s += KeyCodes.name(for: keyCode)
        return s
    }
}

/// Positional macOS virtual key codes (kVK_*). Names follow a German QWERTZ keyboard where they differ.
public enum KeyCodes {
    public static let returnKey: UInt16 = 36
    public static let tab: UInt16 = 48
    public static let space: UInt16 = 49
    public static let delete: UInt16 = 51
    public static let escape: UInt16 = 53
    public static let command: UInt16 = 55
    public static let shift: UInt16 = 56
    public static let option: UInt16 = 58
    public static let control: UInt16 = 59
    public static let function: UInt16 = 63
    public static let forwardDelete: UInt16 = 117
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126
    public static let home: UInt16 = 115
    public static let end: UInt16 = 119
    public static let pageUp: UInt16 = 116
    public static let pageDown: UInt16 = 121

    /// Ordered list for pickers: (code, name)
    public static var all: [(UInt16, String)] {
        [
            (0, "A"), (11, "B"), (8, "C"), (2, "D"), (14, "E"), (3, "F"), (5, "G"), (4, "H"), (34, "I"),
            (38, "J"), (40, "K"), (37, "L"), (46, "M"), (45, "N"), (31, "O"), (35, "P"), (12, "Q"), (15, "R"),
            (1, "S"), (17, "T"), (32, "U"), (9, "V"), (13, "W"), (7, "X"), (16, "Z"), (6, "Y"),
            (29, "0"), (18, "1"), (19, "2"), (20, "3"), (21, "4"), (23, "5"), (22, "6"), (26, "7"), (28, "8"), (25, "9"),
            (33, "Ü"), (30, "+"), (41, "Ö"), (39, "Ä"), (43, ","), (47, "."), (44, "-"), (27, "ß"), (24, "´"),
            (returnKey, L10n.t(en: "↩ Return", de: "↩ Return", fr: "↩ Entrée")),
            (tab, "⇥ Tab"),
            (space, L10n.t(en: "␣ Space", de: "␣ Leertaste", fr: "␣ Espace")),
            (delete, L10n.t(en: "⌫ Delete", de: "⌫ Löschen", fr: "⌫ Suppr.")),
            (forwardDelete, L10n.t(en: "⌦ Fwd Delete", de: "⌦ Entf", fr: "⌦ Suppr. avant")),
            (escape, "⎋ Esc"),
            (leftArrow, L10n.t(en: "← Arrow", de: "← Pfeil", fr: "← Flèche")),
            (rightArrow, L10n.t(en: "→ Arrow", de: "→ Pfeil", fr: "→ Flèche")),
            (upArrow, L10n.t(en: "↑ Arrow", de: "↑ Pfeil", fr: "↑ Flèche")),
            (downArrow, L10n.t(en: "↓ Arrow", de: "↓ Pfeil", fr: "↓ Flèche")),
            (home, L10n.t(en: "Home", de: "Pos1", fr: "Début")),
            (end, L10n.t(en: "End", de: "Ende", fr: "Fin")),
            (pageUp, L10n.t(en: "Page ↑", de: "Bild ↑", fr: "Page ↑")),
            (pageDown, L10n.t(en: "Page ↓", de: "Bild ↓", fr: "Page ↓")),
            (122, "F1"), (120, "F2"), (99, "F3"), (118, "F4"), (96, "F5"), (97, "F6"),
            (98, "F7"), (100, "F8"), (101, "F9"), (109, "F10"), (103, "F11"), (111, "F12")
        ]
    }

    public static func name(for code: UInt16) -> String {
        all.first(where: { $0.0 == code })?.1 ?? "Key \(code)"
    }
}

// MARK: - Media keys

public enum MediaKey: String, Codable, CaseIterable, Sendable {
    case volumeUp, volumeDown, mute, playPause, next, previous, brightnessUp, brightnessDown

    /// NX_KEYTYPE_* constants from IOKit/hidsystem/ev_keymap.h
    public var nxKeyType: Int32 {
        switch self {
        case .volumeUp: return 0
        case .volumeDown: return 1
        case .brightnessUp: return 2
        case .brightnessDown: return 3
        case .mute: return 7
        case .playPause: return 16
        case .next: return 17
        case .previous: return 18
        }
    }
}

// MARK: - Actions

public enum DesktopAction: Codable, Equatable, Hashable, Sendable, Identifiable {
    case none
    // Mouse
    case leftClick
    case rightClick
    case middleClick
    case doubleClick
    // Analog modifiers (L2 / R2)
    case precisionCursor
    case turboCursor
    /// Analog scrolling with trigger pressure (light = slow reading, full = fly through the page).
    case analogScrollUp
    case analogScrollDown
    // Keys
    case keyCombo(KeyCombo)
    case media(MediaKey)
    // System
    case appSwitcherNext
    case appSwitcherPrevious
    case missionControl
    case appExpose
    case showDesktop
    case spaceLeft
    case spaceRight
    case spotlight
    case notificationCenter
    case dictation
    /// Push-to-talk speech input via local Whisper (hold = talk, tap = start/stop).
    case voiceInput
    case screenshotTool
    case lockScreen
    case fullscreen
    case minimize
    case closeWindow
    case quitApp
    // Browser
    case browserBack
    case browserForward
    case tabNext
    case tabPrevious
    case newTab
    case closeTab
    case reopenTab
    case reload
    case addressBar
    case zoomIn
    case zoomOut
    // Keys shortcuts
    case enter
    case escape
    case backspace
    case tabKey
    case arrowUp, arrowDown, arrowLeft, arrowRight
    case pageUp, pageDown
    case copy, paste, cut, undo, selectAll
    // DualSenseMac features
    case onScreenKeyboard
    case quickMenu
    case radialMenu
    case gameHub
    case toggleGameMode
    /// Console-style Home: from a game to the desktop (with mouse control) and back on the next press.
    case gameHome
    case toggleDesktopControl
    case cheatSheet
    case nextProfile
    case openApp(path: String)
    case openURL(String)
    /// Runs a user macro (name kept for display; synced on rename via `syncMacroReferences`).
    case macro(id: UUID, name: String)

    public var id: String { stableKey }

    /// Stable identity for pickers.
    public var stableKey: String {
        switch self {
        case .keyCombo(let c): return "keyCombo:\(c.keyCode):\(c.command):\(c.option):\(c.control):\(c.shift)"
        case .media(let m): return "media:\(m.rawValue)"
        case .openApp(let p): return "openApp:\(p)"
        case .openURL(let u): return "openURL:\(u)"
        case .macro(let id, _): return "macro:\(id.uuidString)"
        default: return String(describing: self)
        }
    }

    public var displayName: String {
        switch self {
        case .none: return L10n.t(en: "– (none)", de: "– (keine)", fr: "– (aucune)")
        case .leftClick: return L10n.t(en: "Left Click (hold = drag)", de: "Linksklick (halten = ziehen)", fr: "Clic gauche (maintenir = glisser)")
        case .rightClick: return L10n.t(en: "Right Click", de: "Rechtsklick", fr: "Clic droit")
        case .middleClick: return L10n.t(en: "Middle Click (open link in new tab)", de: "Mittelklick (Link in neuem Tab)", fr: "Clic central (lien dans un onglet)")
        case .doubleClick: return L10n.t(en: "Double Click", de: "Doppelklick", fr: "Double clic")
        case .precisionCursor: return L10n.t(en: "Precision Cursor (analog)", de: "Präzisions-Cursor (analog)", fr: "Curseur de précision (analogique)")
        case .turboCursor: return L10n.t(en: "Turbo Cursor (analog)", de: "Turbo-Cursor (analog)", fr: "Curseur turbo (analogique)")
        case .analogScrollUp: return L10n.t(en: "Scroll ↑ (analog, pressure = speed)", de: "Scrollen ↑ (analog, Druck = Tempo)", fr: "Défilement ↑ (analogique, pression = vitesse)")
        case .analogScrollDown: return L10n.t(en: "Scroll ↓ (analog, pressure = speed)", de: "Scrollen ↓ (analog, Druck = Tempo)", fr: "Défilement ↓ (analogique, pression = vitesse)")
        case .keyCombo(let c): return L10n.t(en: "Keys: \(c.displayString)", de: "Tasten: \(c.displayString)", fr: "Touches : \(c.displayString)")
        case .media(let m):
            switch m {
            case .volumeUp: return L10n.t(en: "Volume Up", de: "Lauter", fr: "Monter le volume")
            case .volumeDown: return L10n.t(en: "Volume Down", de: "Leiser", fr: "Baisser le volume")
            case .mute: return L10n.t(en: "Mute / Unmute", de: "Ton aus/an", fr: "Couper / activer le son")
            case .playPause: return L10n.t(en: "Play / Pause", de: "Play / Pause", fr: "Lecture / Pause")
            case .next: return L10n.t(en: "Next Track", de: "Nächster Titel", fr: "Piste suivante")
            case .previous: return L10n.t(en: "Previous Track", de: "Vorheriger Titel", fr: "Piste précédente")
            case .brightnessUp: return L10n.t(en: "Brightness Up", de: "Heller", fr: "Luminosité +")
            case .brightnessDown: return L10n.t(en: "Brightness Down", de: "Dunkler", fr: "Luminosité −")
            }
        case .appSwitcherNext: return L10n.t(en: "App Switcher → (⌘⇥)", de: "App-Umschalter → (⌘⇥)", fr: "Sélecteur d'apps → (⌘⇥)")
        case .appSwitcherPrevious: return L10n.t(en: "App Switcher ← (⌘⇧⇥)", de: "App-Umschalter ← (⌘⇧⇥)", fr: "Sélecteur d'apps ← (⌘⇧⇥)")
        case .missionControl: return "Mission Control"
        case .appExpose: return L10n.t(en: "App Exposé (app windows)", de: "App-Exposé (Fenster der App)", fr: "Exposé d'app (fenêtres de l'app)")
        case .showDesktop: return L10n.t(en: "Show Desktop", de: "Schreibtisch zeigen", fr: "Afficher le bureau")
        case .spaceLeft: return L10n.t(en: "Space Left (⌃←)", de: "Space nach links (⌃←)", fr: "Bureau à gauche (⌃←)")
        case .spaceRight: return L10n.t(en: "Space Right (⌃→)", de: "Space nach rechts (⌃→)", fr: "Bureau à droite (⌃→)")
        case .spotlight: return "Spotlight (⌘␣)"
        case .notificationCenter: return L10n.t(en: "Notification Center", de: "Mitteilungszentrale", fr: "Centre de notifications")
        case .dictation: return L10n.t(en: "Apple Dictation (fn fn)", de: "Apple-Diktat (fn fn)", fr: "Dictée Apple (fn fn)")
        case .voiceInput: return L10n.t(en: "Voice Input (Whisper, local)", de: "Spracheingabe (Whisper, lokal)", fr: "Dictée vocale (Whisper, local)")
        case .screenshotTool: return L10n.t(en: "Screenshot Tool (⌘⇧5)", de: "Bildschirmfoto-Werkzeug (⌘⇧5)", fr: "Capture d'écran (⌘⇧5)")
        case .lockScreen: return L10n.t(en: "Lock Screen", de: "Bildschirm sperren", fr: "Verrouiller l'écran")
        case .fullscreen: return L10n.t(en: "Toggle Full Screen (⌃⌘F)", de: "Vollbild an/aus (⌃⌘F)", fr: "Plein écran (⌃⌘F)")
        case .minimize: return L10n.t(en: "Minimize Window (⌘M)", de: "Fenster minimieren (⌘M)", fr: "Réduire la fenêtre (⌘M)")
        case .closeWindow: return L10n.t(en: "Close Window (⌘W)", de: "Fenster schließen (⌘W)", fr: "Fermer la fenêtre (⌘W)")
        case .quitApp: return L10n.t(en: "Quit App (⌘Q)", de: "App beenden (⌘Q)", fr: "Quitter l'app (⌘Q)")
        case .browserBack: return L10n.t(en: "Back (⌘←)", de: "Zurück (⌘←)", fr: "Précédent (⌘←)")
        case .browserForward: return L10n.t(en: "Forward (⌘→)", de: "Vorwärts (⌘→)", fr: "Suivant (⌘→)")
        case .tabNext: return L10n.t(en: "Next Tab (⌃⇥)", de: "Nächster Tab (⌃⇥)", fr: "Onglet suivant (⌃⇥)")
        case .tabPrevious: return L10n.t(en: "Previous Tab (⌃⇧⇥)", de: "Vorheriger Tab (⌃⇧⇥)", fr: "Onglet précédent (⌃⇧⇥)")
        case .newTab: return L10n.t(en: "New Tab (⌘T)", de: "Neuer Tab (⌘T)", fr: "Nouvel onglet (⌘T)")
        case .closeTab: return L10n.t(en: "Close Tab (⌘W)", de: "Tab schließen (⌘W)", fr: "Fermer l'onglet (⌘W)")
        case .reopenTab: return L10n.t(en: "Reopen Closed Tab (⌘⇧T)", de: "Tab wiederherstellen (⌘⇧T)", fr: "Rouvrir l'onglet (⌘⇧T)")
        case .reload: return L10n.t(en: "Reload (⌘R)", de: "Neu laden (⌘R)", fr: "Recharger (⌘R)")
        case .addressBar: return L10n.t(en: "Address Bar (⌘L)", de: "Adressleiste (⌘L)", fr: "Barre d'adresse (⌘L)")
        case .zoomIn: return L10n.t(en: "Zoom In (⌘+)", de: "Zoom + (⌘+)", fr: "Zoom + (⌘+)")
        case .zoomOut: return L10n.t(en: "Zoom Out (⌘−)", de: "Zoom − (⌘−)", fr: "Zoom − (⌘−)")
        case .enter: return L10n.t(en: "Return ↩", de: "Return ↩", fr: "Entrée ↩")
        case .escape: return L10n.t(en: "Escape ⎋", de: "Escape ⎋", fr: "Échap ⎋")
        case .backspace: return L10n.t(en: "Delete ⌫", de: "Löschen ⌫", fr: "Supprimer ⌫")
        case .tabKey: return "Tab ⇥"
        case .arrowUp: return L10n.t(en: "Arrow ↑", de: "Pfeil ↑", fr: "Flèche ↑")
        case .arrowDown: return L10n.t(en: "Arrow ↓", de: "Pfeil ↓", fr: "Flèche ↓")
        case .arrowLeft: return L10n.t(en: "Arrow ←", de: "Pfeil ←", fr: "Flèche ←")
        case .arrowRight: return L10n.t(en: "Arrow →", de: "Pfeil →", fr: "Flèche →")
        case .pageUp: return L10n.t(en: "Page ↑", de: "Bild ↑", fr: "Page ↑")
        case .pageDown: return L10n.t(en: "Page ↓", de: "Bild ↓", fr: "Page ↓")
        case .copy: return L10n.t(en: "Copy (⌘C)", de: "Kopieren (⌘C)", fr: "Copier (⌘C)")
        case .paste: return L10n.t(en: "Paste (⌘V)", de: "Einfügen (⌘V)", fr: "Coller (⌘V)")
        case .cut: return L10n.t(en: "Cut (⌘X)", de: "Ausschneiden (⌘X)", fr: "Couper (⌘X)")
        case .undo: return L10n.t(en: "Undo (⌘Z)", de: "Widerrufen (⌘Z)", fr: "Annuler (⌘Z)")
        case .selectAll: return L10n.t(en: "Select All (⌘A)", de: "Alles auswählen (⌘A)", fr: "Tout sélectionner (⌘A)")
        case .onScreenKeyboard: return L10n.t(en: "On-Screen Keyboard", de: "Bildschirmtastatur", fr: "Clavier virtuel")
        case .quickMenu: return L10n.t(en: "Quick Menu", de: "Schnellmenü", fr: "Menu rapide")
        case .radialMenu: return L10n.t(en: "Radial Menu (stick selects)", de: "Radial-Menü (Stick wählt)", fr: "Menu radial (sélection au stick)")
        case .gameHub: return L10n.t(en: "Game Hub", de: "Spiele-Hub", fr: "Hub de jeux")
        case .toggleGameMode: return L10n.t(en: "Game Mode ⇄ Desktop Mode", de: "Spielmodus ⇄ Desktopmodus", fr: "Mode jeu ⇄ Mode bureau")
        case .gameHome: return L10n.t(en: "Home: Game ⇄ Desktop", de: "Home: Spiel ⇄ Schreibtisch", fr: "Accueil : Jeu ⇄ Bureau")
        case .toggleDesktopControl: return L10n.t(en: "Mac Control On/Off", de: "Mac-Steuerung an/aus", fr: "Contrôle Mac activé/désactivé")
        case .cheatSheet: return L10n.t(en: "Show Button Map", de: "Belegung einblenden", fr: "Afficher le raccourci")
        case .nextProfile: return L10n.t(en: "Next Trigger Profile", de: "Nächstes Trigger-Profil", fr: "Profil de gâchettes suivant")
        case .openApp(let path):
            let app = (path as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
            return L10n.t(en: "Open App: \(app)", de: "App öffnen: \(app)", fr: "Ouvrir l'app : \(app)")
        case .openURL(let url):
            return L10n.t(en: "Open URL: \(url)", de: "URL öffnen: \(url)", fr: "Ouvrir l'URL : \(url)")
        case .macro(_, let name):
            return L10n.t(en: "Macro: \(name)", de: "Makro: \(name)", fr: "Macro : \(name)")
        }
    }

    /// Short label for HUD and cheat sheet.
    public var shortLabel: String {
        switch self {
        case .none: return "–"
        case .leftClick: return L10n.t(en: "Click", de: "Klick", fr: "Clic")
        case .rightClick: return L10n.t(en: "Right Click", de: "Rechtsklick", fr: "Clic droit")
        case .middleClick: return L10n.t(en: "Middle Click", de: "Mittelklick", fr: "Clic central")
        case .precisionCursor: return L10n.t(en: "Precision (analog)", de: "Präzision (analog)", fr: "Précision (analog.)")
        case .turboCursor: return L10n.t(en: "Turbo (analog)", de: "Turbo (analog)", fr: "Turbo (analog.)")
        case .analogScrollUp: return L10n.t(en: "Scroll ↑ (analog)", de: "Scrollen ↑ (analog)", fr: "Défilement ↑ (analog.)")
        case .analogScrollDown: return L10n.t(en: "Scroll ↓ (analog)", de: "Scrollen ↓ (analog)", fr: "Défilement ↓ (analog.)")
        case .appSwitcherNext: return "App →"
        case .appSwitcherPrevious: return "App ←"
        case .onScreenKeyboard: return L10n.t(en: "Keyboard", de: "Tastatur", fr: "Clavier")
        case .voiceInput: return L10n.t(en: "Voice Input", de: "Spracheingabe", fr: "Dictée vocale")
        case .dictation: return L10n.t(en: "Apple Dictation", de: "Apple-Diktat", fr: "Dictée Apple")
        case .quickMenu: return L10n.t(en: "Quick Menu", de: "Schnellmenü", fr: "Menu rapide")
        case .radialMenu: return L10n.t(en: "Radial Menu", de: "Radial-Menü", fr: "Menu radial")
        case .toggleGameMode: return L10n.t(en: "Game Mode", de: "Spielmodus", fr: "Mode jeu")
        case .gameHome: return L10n.t(en: "Home (Game ⇄ Mac)", de: "Home (Spiel ⇄ Mac)", fr: "Accueil (Jeu ⇄ Mac)")
        case .keyCombo(let combo): return combo.displayString
        case .openApp(let path):
            let app = (path as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
            return app.isEmpty
                ? L10n.t(en: "Open App", de: "App öffnen", fr: "Ouvrir l'app")
                : "App: \(app)"
        case .openURL(let url):
            let host = URL(string: url)?.host ?? url
            return host.isEmpty
                ? L10n.t(en: "Open URL", de: "URL öffnen", fr: "Ouvrir l'URL")
                : "URL: \(host)"
        case .macro(_, let name):
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty
                ? L10n.t(en: "Macro", de: "Makro", fr: "Macro")
                : L10n.t(en: "Macro: \(trimmed)", de: "Makro: \(trimmed)", fr: "Macro : \(trimmed)")
        default:
            let name = displayName
            if let idx = name.firstIndex(of: "(") {
                return String(name[..<idx]).trimmingCharacters(in: .whitespaces)
            }
            return name
        }
    }

    /// Whether this action should mirror press/release (mouse buttons) instead of firing once.
    public var isMomentary: Bool {
        switch self {
        case .leftClick, .rightClick, .middleClick, .precisionCursor, .turboCursor, .voiceInput,
             .analogScrollUp, .analogScrollDown: return true
        default: return false
        }
    }

    /// Whether this action can be placed into a radial menu segment.
    /// Momentary/analog actions (clicks, voice input, precision/turbo, analog scroll) and the radial menu itself are excluded.
    public var isAllowedInRadial: Bool {
        if isMomentary { return false }
        switch self {
        case .radialMenu:
            return false
        default:
            return true
        }
    }

    /// SF Symbol name representing this action in overlays and previews.
    public var symbolName: String {
        switch self {
        case .none: return "minus.circle"
        case .leftClick, .rightClick, .middleClick, .doubleClick: return "cursorarrow.click"
        case .precisionCursor: return "scope"
        case .turboCursor: return "hare.fill"
        case .analogScrollUp: return "arrow.up.circle"
        case .analogScrollDown: return "arrow.down.circle"
        case .keyCombo: return "command"
        case .media(let m):
            switch m {
            case .volumeUp: return "speaker.wave.3.fill"
            case .volumeDown: return "speaker.wave.1.fill"
            case .mute: return "speaker.slash.fill"
            case .playPause: return "playpause.fill"
            case .next: return "forward.end.fill"
            case .previous: return "backward.end.fill"
            case .brightnessUp: return "sun.max.fill"
            case .brightnessDown: return "sun.min.fill"
            }
        case .appSwitcherNext: return "arrow.right.square"
        case .appSwitcherPrevious: return "arrow.left.square"
        case .missionControl: return "rectangle.3.group"
        case .appExpose: return "macwindow.on.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .spaceLeft: return "arrow.left.to.line"
        case .spaceRight: return "arrow.right.to.line"
        case .spotlight: return "magnifyingglass"
        case .notificationCenter: return "bell.badge"
        case .dictation: return "mic"
        case .voiceInput: return "mic.fill"
        case .screenshotTool: return "camera.viewfinder"
        case .lockScreen: return "lock.fill"
        case .fullscreen: return "arrow.up.left.and.arrow.down.right"
        case .minimize: return "minus.square"
        case .closeWindow: return "xmark.square"
        case .quitApp: return "power"
        case .browserBack: return "chevron.left"
        case .browserForward: return "chevron.right"
        case .tabNext: return "chevron.right.2"
        case .tabPrevious: return "chevron.left.2"
        case .newTab: return "plus.square"
        case .closeTab: return "xmark.circle"
        case .reopenTab: return "arrow.uturn.backward.square"
        case .reload: return "arrow.clockwise"
        case .addressBar: return "globe"
        case .zoomIn: return "plus.magnifyingglass"
        case .zoomOut: return "minus.magnifyingglass"
        case .enter: return "return"
        case .escape: return "escape"
        case .backspace: return "delete.left"
        case .tabKey: return "arrow.right.to.line.compact"
        case .arrowUp: return "arrow.up"
        case .arrowDown: return "arrow.down"
        case .arrowLeft: return "arrow.left"
        case .arrowRight: return "arrow.right"
        case .pageUp: return "arrow.up.doc"
        case .pageDown: return "arrow.down.doc"
        case .copy: return "doc.on.doc"
        case .paste: return "doc.on.clipboard"
        case .cut: return "scissors"
        case .undo: return "arrow.uturn.backward"
        case .selectAll: return "selection.pin.in.out"
        case .onScreenKeyboard: return "keyboard"
        case .quickMenu: return "square.grid.2x2"
        case .radialMenu: return "circle.hexagongrid"
        case .gameHub: return "gamecontroller.fill"
        case .toggleGameMode: return "gamecontroller"
        case .gameHome: return "house.fill"
        case .toggleDesktopControl: return "cursorarrow.motionlines"
        case .cheatSheet: return "list.bullet.rectangle"
        case .nextProfile: return "slider.horizontal.3"
        case .openApp: return "app.badge"
        case .openURL: return "safari"
        case .macro: return "wand.and.stars"
        }
    }

    /// Actions that auto-repeat while the button is held (like a held keyboard key).
    public var autoRepeats: Bool {
        switch self {
        case .arrowUp, .arrowDown, .arrowLeft, .arrowRight, .backspace, .pageUp, .pageDown,
             .media(.volumeUp), .media(.volumeDown), .media(.brightnessUp), .media(.brightnessDown),
             .zoomIn, .zoomOut:
            return true
        default:
            return false
        }
    }

    /// Preset list for pickers (custom key combos / apps are added separately in the UI).
    public static let presets: [DesktopAction] = [
        .none,
        .leftClick, .rightClick, .middleClick, .doubleClick, .precisionCursor, .turboCursor,
        .analogScrollUp, .analogScrollDown,
        .appSwitcherNext, .appSwitcherPrevious, .missionControl, .appExpose, .showDesktop,
        .spaceLeft, .spaceRight, .spotlight, .notificationCenter, .voiceInput, .dictation, .screenshotTool,
        .lockScreen, .fullscreen, .minimize, .closeWindow, .quitApp,
        .browserBack, .browserForward, .tabNext, .tabPrevious, .newTab, .closeTab, .reopenTab,
        .reload, .addressBar, .zoomIn, .zoomOut,
        .enter, .escape, .backspace, .tabKey, .arrowUp, .arrowDown, .arrowLeft, .arrowRight,
        .pageUp, .pageDown, .copy, .paste, .cut, .undo, .selectAll,
        .media(.volumeUp), .media(.volumeDown), .media(.mute), .media(.playPause),
        .media(.next), .media(.previous), .media(.brightnessUp), .media(.brightnessDown),
        .onScreenKeyboard, .quickMenu, .radialMenu, .gameHub, .toggleGameMode, .gameHome, .toggleDesktopControl,
        .cheatSheet, .nextProfile
    ]
}

// MARK: - Bindings

public struct ButtonBinding: Codable, Equatable, Identifiable, Sendable {
    public var button: ControllerButton
    /// Fires on a normal press (or immediately for momentary actions).
    public var tap: DesktopAction
    /// Fires when held longer than the hold threshold (optional).
    public var hold: DesktopAction
    /// Fires while L1 (the "Shift layer") is held.
    public var layer: DesktopAction

    public var id: String { button.rawValue }

    public init(_ button: ControllerButton, tap: DesktopAction, hold: DesktopAction = .none, layer: DesktopAction = .none) {
        self.button = button
        self.tap = tap
        self.hold = hold
        self.layer = layer
    }

    public static let defaults: [ButtonBinding] = [
        ButtonBinding(.cross, tap: .leftClick, layer: .enter),
        ButtonBinding(.circle, tap: .browserBack, layer: .closeTab),
        ButtonBinding(.square, tap: .rightClick, layer: .newTab),
        ButtonBinding(.triangle, tap: .onScreenKeyboard, layer: .reload),
        ButtonBinding(.l1, tap: .tabPrevious, layer: .none),
        ButtonBinding(.r1, tap: .tabNext, layer: .tabKey),
        ButtonBinding(.l2, tap: .analogScrollUp, layer: .zoomOut),
        ButtonBinding(.r2, tap: .analogScrollDown, layer: .zoomIn),
        ButtonBinding(.dpadLeft, tap: .appSwitcherPrevious, layer: .spaceLeft),
        ButtonBinding(.dpadRight, tap: .appSwitcherNext, layer: .spaceRight),
        ButtonBinding(.dpadUp, tap: .missionControl, layer: .fullscreen),
        ButtonBinding(.dpadDown, tap: .appExpose, layer: .minimize),
        ButtonBinding(.l3, tap: .voiceInput, layer: .media(.mute)),
        ButtonBinding(.r3, tap: .radialMenu, hold: .middleClick, layer: .media(.playPause)),
        ButtonBinding(.options, tap: .spotlight, hold: .fullscreen, layer: .notificationCenter),
        ButtonBinding(.create, tap: .escape, hold: .screenshotTool, layer: .cheatSheet),
        ButtonBinding(.ps, tap: .showDesktop, hold: .toggleGameMode, layer: .quickMenu),
        ButtonBinding(.touchpadClick, tap: .leftClick, layer: .rightClick),
        ButtonBinding(.mute, tap: .voiceInput, layer: .media(.playPause))
    ]
}

/// The button that acts as the "Shift layer" modifier. Tapped alone it fires its own tap action.
public let desktopLayerButton: ControllerButton = .l1

public extension ControllerButton {
    /// Processing order that handles `desktopLayerButton` before all other buttons so a simultaneous
    /// press of e.g. `L1 + ✕` in the same tick never resets `layerUsed` after `✕` already set it.
    static let orderedForInput: [ControllerButton] =
        [desktopLayerButton] + ControllerButton.allCases.filter { $0 != desktopLayerButton }
}

/// Tracks press/modifier state of `desktopLayerButton` (L1) so simultaneous chords never fire L1's tap action.
public struct LayerButtonState: Equatable, Sendable {
    public static let tapMaxDuration: TimeInterval = 0.6
    public private(set) var pressStart: TimeInterval?
    public private(set) var usedAsModifier = false

    public init() {}

    public mutating func onPress(at now: TimeInterval) {
        pressStart = now
        usedAsModifier = false
    }

    public mutating func markUsedAsModifier() {
        usedAsModifier = true
    }

    /// Returns `true` when releasing the layer button should fire its standalone tap action.
    public mutating func onRelease(at now: TimeInterval) -> Bool {
        defer {
            pressStart = nil
            usedAsModifier = false
        }
        guard !usedAsModifier, let start = pressStart else { return false }
        return now - start < Self.tapMaxDuration
    }

    public mutating func reset() {
        pressStart = nil
        usedAsModifier = false
    }
}

/// Tracks controller buttons whose current physical hold has already been handled or cancelled
/// (e.g. chords, layer presses, mode switches, overlay transitions) so their release doesn't fire a tap,
/// while guaranteeing already-released buttons can never linger and swallow the next press.
public struct ButtonConsumedTracker: Equatable, Sendable {
    public private(set) var buttons: Set<ControllerButton> = []

    public init() {}

    public func contains(_ button: ControllerButton) -> Bool {
        buttons.contains(button)
    }

    public mutating func markConsumed(_ button: ControllerButton) {
        buttons.insert(button)
    }

    public mutating func markConsumed(_ set: Set<ControllerButton>) {
        buttons.formUnion(set)
    }

    public mutating func remove(_ button: ControllerButton) {
        buttons.remove(button)
    }

    /// Marks only currently physically held buttons as consumed (never already-released ones).
    public mutating func consumeCurrentlyHeld(_ currentlyPressed: Set<ControllerButton>) {
        buttons.formUnion(currentlyPressed)
    }

    public mutating func clearAll() {
        buttons.removeAll()
    }

    /// Reconciles consumed state at the start of a tick:
    /// - Returns the subset of `justReleased` buttons whose release must be skipped.
    /// - Clears those buttons and drops any stale buttons that are no longer physically pressed.
    public mutating func beginTick(
        currentPressed: Set<ControllerButton>,
        previousPressed: Set<ControllerButton>
    ) -> Set<ControllerButton> {
        let justReleased = previousPressed.subtracting(currentPressed)
        let skipped = justReleased.intersection(buttons)
        buttons.subtract(skipped)
        buttons.formIntersection(currentPressed)
        return skipped
    }
}

// MARK: - Per-app button binding profiles

/// App-specific overrides for button bindings. Only stores buttons that differ from the global bindings.
public struct AppBindingProfile: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var bundleID: String
    public var appName: String
    /// Only buttons that override the global binding.
    public var overrides: [ButtonBinding]

    public init(id: UUID = UUID(), bundleID: String, appName: String, overrides: [ButtonBinding] = []) {
        self.id = id
        self.bundleID = bundleID
        self.appName = appName
        self.overrides = overrides
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        bundleID = try c.decodeIfPresent(String.self, forKey: .bundleID) ?? ""
        appName = try c.decodeIfPresent(String.self, forKey: .appName) ?? ""
        overrides = try c.decodeIfPresent([ButtonBinding].self, forKey: .overrides) ?? []
    }

    public func override(for button: ControllerButton) -> ButtonBinding? {
        overrides.first(where: { $0.button == button })
    }

    public mutating func setOverride(_ binding: ButtonBinding) {
        if let idx = overrides.firstIndex(where: { $0.button == binding.button }) {
            overrides[idx] = binding
        } else {
            overrides.append(binding)
        }
    }

    public mutating func removeOverride(for button: ControllerButton) {
        overrides.removeAll { $0.button == button }
    }

    /// Ready-made app profile templates (only offered in the UI when the app is actually installed).
    public static var templates: [AppBindingProfile] {
        [
            AppBindingProfile(
                bundleID: "com.spotify.client",
                appName: "Spotify",
                overrides: [
                    ButtonBinding(.dpadLeft, tap: .media(.previous)),
                    ButtonBinding(.dpadRight, tap: .media(.next)),
                    ButtonBinding(.dpadUp, tap: .media(.volumeUp)),
                    ButtonBinding(.dpadDown, tap: .media(.volumeDown))
                ]
            ),
            AppBindingProfile(
                bundleID: "org.videolan.vlc",
                appName: "VLC",
                overrides: [
                    ButtonBinding(.dpadLeft, tap: .arrowLeft),
                    ButtonBinding(.dpadRight, tap: .arrowRight),
                    ButtonBinding(.cross, tap: .keyCombo(KeyCombo(KeyCodes.space)))
                ]
            ),
            AppBindingProfile(
                bundleID: "com.colliderli.iina",
                appName: "IINA",
                overrides: [
                    ButtonBinding(.dpadLeft, tap: .arrowLeft),
                    ButtonBinding(.dpadRight, tap: .arrowRight),
                    ButtonBinding(.cross, tap: .keyCombo(KeyCombo(KeyCodes.space)))
                ]
            )
        ]
    }
}

// MARK: - Quick launch

public struct QuickLaunchItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var path: String

    public init(id: UUID = UUID(), name: String, path: String) {
        self.id = id
        self.name = name
        self.path = path
    }

    public static let defaults: [QuickLaunchItem] = [
        QuickLaunchItem(name: "Safari", path: "/Applications/Safari.app"),
        QuickLaunchItem(name: "Finder", path: "/System/Library/CoreServices/Finder.app"),
        QuickLaunchItem(name: "Musik", path: "/System/Applications/Music.app"),
        QuickLaunchItem(name: "Steam", path: "/Applications/Steam.app"),
        QuickLaunchItem(name: "Systemeinstellungen", path: "/System/Applications/System Settings.app")
    ]
}

// MARK: - Radial menu

/// One segment of the 8-way radial menu.
public struct RadialItem: Codable, Equatable, Hashable, Sendable {
    public var action: DesktopAction
    /// Optional custom label; empty falls back to `action.shortLabel`.
    public var label: String

    public init(action: DesktopAction, label: String = "") {
        self.action = action
        self.label = label
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = (try? c.decodeIfPresent(DesktopAction.self, forKey: .action)) ?? .none
        self.action = decoded.isAllowedInRadial ? decoded : .none
        self.label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
    }

    public var effectiveLabel: String {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? action.shortLabel : trimmed
    }

    public static let slotCount = 8

    /// Default 8-slot clockwise layout starting at top (0°), using only built-in actions without app paths.
    public static let defaults: [RadialItem] = [
        RadialItem(action: .missionControl),
        RadialItem(action: .spotlight),
        RadialItem(action: .newTab),
        RadialItem(action: .screenshotTool),
        RadialItem(action: .media(.playPause)),
        RadialItem(action: .onScreenKeyboard),
        RadialItem(action: .gameHub),
        RadialItem(action: .showDesktop)
    ]
}

/// Pure stick-to-segment geometry for the radial menu (0° = top, clockwise).
public enum RadialMenuMath {
    public static let defaultDeadzone: Double = 0.5
    public static let defaultExitDeadzone: Double = 0.40
    public static let defaultAngularHysteresisDegrees: Double = 6.0

    public static var directionLabels: [String] {
        [
            L10n.t(en: "↑ Top", de: "↑ Oben", fr: "↑ Haut"),
            L10n.t(en: "↗ Top Right", de: "↗ Oben rechts", fr: "↗ Haut droite"),
            L10n.t(en: "→ Right", de: "→ Rechts", fr: "→ Droite"),
            L10n.t(en: "↘ Bottom Right", de: "↘ Unten rechts", fr: "↘ Bas droite"),
            L10n.t(en: "↓ Bottom", de: "↓ Unten", fr: "↓ Bas"),
            L10n.t(en: "↙ Bottom Left", de: "↙ Unten links", fr: "↙ Bas gauche"),
            L10n.t(en: "← Left", de: "← Links", fr: "← Gauche"),
            L10n.t(en: "↖ Top Left", de: "↖ Oben links", fr: "↖ Haut gauche")
        ]
    }

    /// Selects the stick vector used by the radial menu, honoring `swapSticks`.
    public static func selectionStick(
        left: (x: Double, y: Double),
        right: (x: Double, y: Double),
        swapSticks: Bool
    ) -> (x: Double, y: Double) {
        swapSticks ? left : right
    }

    /// Converts a stick vector (x right-positive, y up-positive) into a clockwise angle in `[0, 360)` where `0°` is up.
    public static func angleDegrees(x: Double, y: Double) -> Double {
        guard x.isFinite, y.isFinite else { return 0 }
        var degrees = atan2(x, y) * 180.0 / .pi
        if degrees < 0 { degrees += 360.0 }
        if degrees >= 360.0 { degrees = 0 }
        return degrees
    }

    /// Maps a clockwise angle in degrees (`0°` = top) to a segment index in `0..<count`.
    public static func segmentIndex(angleDegrees: Double, count: Int = RadialItem.slotCount) -> Int {
        guard count > 0, angleDegrees.isFinite else { return 0 }
        let sector = 360.0 / Double(count)
        var normalized = angleDegrees.truncatingRemainder(dividingBy: 360.0)
        if normalized < 0 { normalized += 360.0 }
        let shifted = (normalized + sector / 2.0).truncatingRemainder(dividingBy: 360.0)
        return Int(shifted / sector) % count
    }

    /// Maps raw stick deflection `(x, y)` to a segment index, or `nil` inside the center deadzone.
    public static func segmentIndex(
        x: Double,
        y: Double,
        deadzone: Double = defaultDeadzone,
        count: Int = RadialItem.slotCount
    ) -> Int? {
        guard count > 0, x.isFinite, y.isFinite else { return nil }
        let magnitude = (x * x + y * y).squareRoot()
        guard magnitude >= deadzone else { return nil }
        return segmentIndex(angleDegrees: angleDegrees(x: x, y: y), count: count)
    }

    /// Hysteresis-stabilized segment selection for high-frequency stick polling (prevents boundary chatter and haptic spam).
    public static func nextSegmentIndex(
        x: Double,
        y: Double,
        currentIndex: Int?,
        enterDeadzone: Double = defaultDeadzone,
        exitDeadzone: Double = defaultExitDeadzone,
        angularHysteresisDegrees: Double = defaultAngularHysteresisDegrees,
        count: Int = RadialItem.slotCount
    ) -> Int? {
        guard count > 0, x.isFinite, y.isFinite else { return nil }
        let magnitude = (x * x + y * y).squareRoot()
        let effectiveEnter = max(0, enterDeadzone)
        let effectiveExit = min(effectiveEnter, max(0, exitDeadzone))

        if let current = currentIndex, (0..<count).contains(current) {
            guard magnitude >= effectiveExit else { return nil }
            let angle = angleDegrees(x: x, y: y)
            let candidate = segmentIndex(angleDegrees: angle, count: count)
            if candidate == current { return current }

            let sector = 360.0 / Double(count)
            let currentCenter = Double(current) * sector
            var diff = abs(angle - currentCenter)
            if diff > 180.0 { diff = 360.0 - diff }
            let hysteresis = min(max(0, angularHysteresisDegrees), sector / 2.0)
            if diff < (sector / 2.0) + hysteresis {
                return current
            }
            return candidate
        } else {
            guard magnitude >= effectiveEnter else { return nil }
            return segmentIndex(angleDegrees: angleDegrees(x: x, y: y), count: count)
        }
    }
}

// MARK: - Settings

public struct DesktopControlSettings: Codable, Equatable, Sendable {
    public var enabled: Bool
    /// Cursor speed at full stick deflection in points per second.
    public var cursorSpeed: Double
    /// Response curve exponent (1 = linear, 2+ = more precise near center).
    public var curveExponent: Double
    /// Radial dead zone (0 ... 0.4).
    public var deadzone: Double
    /// Extra acceleration while the stick is held at the rim (0 = off, 1 = up to 2x).
    public var rimAcceleration: Double
    /// Scroll speed in pixels per second at full deflection.
    public var scrollSpeed: Double
    /// Scroll response curve (higher = gentler near center).
    public var scrollCurve: Double
    /// Pixels per second at full trigger pull for analog trigger scrolling.
    public var triggerScrollSpeed: Double
    /// Bumped when defaults change in a way that should migrate old files once.
    public var settingsVersion: Int
    /// Unlock the Mac from the lock screen with a secret controller sequence (password lives in the Keychain).
    public var unlockEnabled: Bool
    public var unlockSequence: [ControllerButton]
    /// What a short PS press does while a game is in front (hold PS always toggles the mode).
    public var gamePSTap: DesktopAction
    /// Whisper language code ("de", "en", "auto").
    public var voiceLanguage: String
    /// Explicit ggml model path (empty = auto-detect best installed model).
    public var voiceModelPath: String
    /// Press Return after inserting the transcript (handy for chats & search fields).
    public var voicePressEnter: Bool
    /// Context prompt that nudges Whisper towards punctuation & vocabulary.
    public var voicePrompt: String
    /// CoreAudio UID of the microphone for speech input (empty = system default input).
    public var voiceInputDeviceUID: String
    public var invertScrollY: Bool
    public var invertScrollX: Bool
    /// Touchpad cursor sensitivity multiplier.
    public var touchpadSensitivity: Double
    /// Cursor multiplier when L2 is fully pressed (precision).
    public var precisionFactor: Double
    /// Cursor multiplier when R2 is fully pressed (turbo).
    public var turboFactor: Double
    /// Seconds before a press counts as "hold".
    public var holdThreshold: Double
    /// Swap sticks: right stick = cursor, left = scroll.
    public var swapSticks: Bool
    public var hapticFeedback: Bool
    /// Global haptic rumble intensity multiplier (0.3...1.5, default 1.0).
    public var hapticIntensity: Double
    /// Haptic feedback for Enter / Tab confirmation actions (`.confirm`, `.tab`).
    public var hapticOnConfirm: Bool
    /// Haptic feedback for speech input start, stop, and errors.
    public var hapticOnVoice: Bool
    /// Subtle `.edge` tick when the cursor reaches a display boundary.
    public var hapticOnEdges: Bool
    /// One-shot `.lowBattery` pulse when battery is available and below 15 %.
    public var hapticOnBattery: Bool
    public var showHUD: Bool
    /// Automatically switch to game mode for apps in the "Games" category.
    public var autoGameModeForGameApps: Bool
    /// Automatically switch to game mode when a Wine / Whisky / CrossOver game is frontmost.
    public var autoGameModeForWine: Bool
    /// Always game mode for these bundle IDs.
    public var gameModeBundleIDs: [String]
    /// Never game mode for these bundle IDs (e.g. a browser for cloud gaming you still want to steer).
    public var desktopOnlyBundleIDs: [String]
    public var bindings: [ButtonBinding]
    public var quickLaunch: [QuickLaunchItem]
    /// Shows a short haptic "double tick" + HUD when the mode changes.
    public var announceModeChanges: Bool
    /// User macros (key sequences, text, apps, pauses …).
    public var macros: [Macro]
    /// Short spoken commands („neuer Tab“, „öffne Spotify“, „Makro X“) are executed instead of typed.
    public var voiceCommandsEnabled: Bool
    /// Keeps a local whisper-server (127.0.0.1) in RAM for faster transcription (~1 GB RAM, auto-stops after 10 min idle).
    public var voiceFastMode: Bool
    /// L2 + R2 pressed together = Return (only while both triggers are bound to analog scrolling).
    public var triggerChordEnter: Bool
    /// App-specific button binding overrides matched by frontmost bundle ID.
    public var appProfiles: [AppBindingProfile]
    /// Exactly 8 clockwise items for the hold-and-flick radial menu (index 0 = top).
    public var radialItems: [RadialItem]

    public init(
        enabled: Bool = true,
        cursorSpeed: Double = 1500,
        curveExponent: Double = 2.0,
        deadzone: Double = 0.12,
        rimAcceleration: Double = 0.6,
        scrollSpeed: Double = 700,
        scrollCurve: Double = 2.4,
        triggerScrollSpeed: Double = 600,
        settingsVersion: Int = DesktopControlSettings.currentVersion,
        unlockEnabled: Bool = false,
        unlockSequence: [ControllerButton] = [.dpadUp, .dpadUp, .dpadDown, .dpadDown, .cross],
        gamePSTap: DesktopAction = .gameHome,
        voiceLanguage: String = "de",
        voiceModelPath: String = "",
        voicePressEnter: Bool = false,
        voicePrompt: String = "Hallo, das ist ein ganz normaler deutscher Text mit korrekter Groß- und Kleinschreibung und Satzzeichen.",
        voiceInputDeviceUID: String = "",
        invertScrollY: Bool = false,
        invertScrollX: Bool = false,
        touchpadSensitivity: Double = 1.0,
        precisionFactor: Double = 0.25,
        turboFactor: Double = 2.5,
        holdThreshold: Double = 0.45,
        swapSticks: Bool = false,
        hapticFeedback: Bool = true,
        hapticIntensity: Double = HapticPattern.defaultIntensity,
        hapticOnConfirm: Bool = true,
        hapticOnVoice: Bool = true,
        hapticOnEdges: Bool = true,
        hapticOnBattery: Bool = true,
        showHUD: Bool = true,
        autoGameModeForGameApps: Bool = true,
        autoGameModeForWine: Bool = true,
        gameModeBundleIDs: [String] = [],
        desktopOnlyBundleIDs: [String] = [],
        bindings: [ButtonBinding] = ButtonBinding.defaults,
        quickLaunch: [QuickLaunchItem] = QuickLaunchItem.defaults,
        announceModeChanges: Bool = true,
        macros: [Macro] = [],
        voiceCommandsEnabled: Bool = true,
        voiceFastMode: Bool = true,
        triggerChordEnter: Bool = true,
        appProfiles: [AppBindingProfile] = [],
        radialItems: [RadialItem] = RadialItem.defaults
    ) {
        self.enabled = enabled
        self.cursorSpeed = cursorSpeed
        self.curveExponent = curveExponent
        self.deadzone = deadzone
        self.rimAcceleration = rimAcceleration
        self.scrollSpeed = scrollSpeed
        self.scrollCurve = scrollCurve
        self.triggerScrollSpeed = triggerScrollSpeed
        self.settingsVersion = settingsVersion
        self.unlockEnabled = unlockEnabled
        self.unlockSequence = unlockSequence
        self.gamePSTap = gamePSTap
        self.voiceLanguage = voiceLanguage
        self.voiceModelPath = voiceModelPath
        self.voicePressEnter = voicePressEnter
        self.voicePrompt = voicePrompt
        self.voiceInputDeviceUID = voiceInputDeviceUID
        self.invertScrollY = invertScrollY
        self.invertScrollX = invertScrollX
        self.touchpadSensitivity = touchpadSensitivity
        self.precisionFactor = precisionFactor
        self.turboFactor = turboFactor
        self.holdThreshold = holdThreshold
        self.swapSticks = swapSticks
        self.hapticFeedback = hapticFeedback
        self.hapticIntensity = HapticPattern.clampIntensity(hapticIntensity)
        self.hapticOnConfirm = hapticOnConfirm
        self.hapticOnVoice = hapticOnVoice
        self.hapticOnEdges = hapticOnEdges
        self.hapticOnBattery = hapticOnBattery
        self.showHUD = showHUD
        self.autoGameModeForGameApps = autoGameModeForGameApps
        self.autoGameModeForWine = autoGameModeForWine
        self.gameModeBundleIDs = gameModeBundleIDs
        self.desktopOnlyBundleIDs = desktopOnlyBundleIDs
        self.bindings = DesktopControlSettings.completeBindings(bindings)
        self.quickLaunch = quickLaunch
        self.announceModeChanges = announceModeChanges
        self.macros = macros
        self.voiceCommandsEnabled = voiceCommandsEnabled
        self.voiceFastMode = voiceFastMode
        self.triggerChordEnter = triggerChordEnter
        self.appProfiles = appProfiles
        self.radialItems = DesktopControlSettings.completeRadialItems(radialItems)
    }

    /// Tolerant decoding: missing keys fall back to defaults so future versions never wipe settings.
    public init(from decoder: Decoder) throws {
        let d = DesktopControlSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        cursorSpeed = try c.decodeIfPresent(Double.self, forKey: .cursorSpeed) ?? d.cursorSpeed
        curveExponent = try c.decodeIfPresent(Double.self, forKey: .curveExponent) ?? d.curveExponent
        deadzone = try c.decodeIfPresent(Double.self, forKey: .deadzone) ?? d.deadzone
        rimAcceleration = try c.decodeIfPresent(Double.self, forKey: .rimAcceleration) ?? d.rimAcceleration
        scrollSpeed = try c.decodeIfPresent(Double.self, forKey: .scrollSpeed) ?? d.scrollSpeed
        scrollCurve = try c.decodeIfPresent(Double.self, forKey: .scrollCurve) ?? d.scrollCurve
        triggerScrollSpeed = try c.decodeIfPresent(Double.self, forKey: .triggerScrollSpeed) ?? d.triggerScrollSpeed
        settingsVersion = try c.decodeIfPresent(Int.self, forKey: .settingsVersion) ?? 1
        unlockEnabled = try c.decodeIfPresent(Bool.self, forKey: .unlockEnabled) ?? d.unlockEnabled
        unlockSequence = try c.decodeIfPresent([ControllerButton].self, forKey: .unlockSequence) ?? d.unlockSequence
        gamePSTap = (try? c.decodeIfPresent(DesktopAction.self, forKey: .gamePSTap)) ?? d.gamePSTap
        voiceLanguage = try c.decodeIfPresent(String.self, forKey: .voiceLanguage) ?? d.voiceLanguage
        voiceModelPath = try c.decodeIfPresent(String.self, forKey: .voiceModelPath) ?? d.voiceModelPath
        voicePressEnter = try c.decodeIfPresent(Bool.self, forKey: .voicePressEnter) ?? d.voicePressEnter
        voicePrompt = try c.decodeIfPresent(String.self, forKey: .voicePrompt) ?? d.voicePrompt
        voiceInputDeviceUID = try c.decodeIfPresent(String.self, forKey: .voiceInputDeviceUID) ?? d.voiceInputDeviceUID
        invertScrollY = try c.decodeIfPresent(Bool.self, forKey: .invertScrollY) ?? d.invertScrollY
        invertScrollX = try c.decodeIfPresent(Bool.self, forKey: .invertScrollX) ?? d.invertScrollX
        touchpadSensitivity = try c.decodeIfPresent(Double.self, forKey: .touchpadSensitivity) ?? d.touchpadSensitivity
        precisionFactor = try c.decodeIfPresent(Double.self, forKey: .precisionFactor) ?? d.precisionFactor
        turboFactor = try c.decodeIfPresent(Double.self, forKey: .turboFactor) ?? d.turboFactor
        holdThreshold = try c.decodeIfPresent(Double.self, forKey: .holdThreshold) ?? d.holdThreshold
        swapSticks = try c.decodeIfPresent(Bool.self, forKey: .swapSticks) ?? d.swapSticks
        hapticFeedback = try c.decodeIfPresent(Bool.self, forKey: .hapticFeedback) ?? d.hapticFeedback
        let rawHapticIntensity = (try? c.decodeIfPresent(Double.self, forKey: .hapticIntensity)) ?? d.hapticIntensity
        hapticIntensity = HapticPattern.clampIntensity(rawHapticIntensity)
        hapticOnConfirm = try c.decodeIfPresent(Bool.self, forKey: .hapticOnConfirm) ?? d.hapticOnConfirm
        hapticOnVoice = try c.decodeIfPresent(Bool.self, forKey: .hapticOnVoice) ?? d.hapticOnVoice
        hapticOnEdges = try c.decodeIfPresent(Bool.self, forKey: .hapticOnEdges) ?? d.hapticOnEdges
        hapticOnBattery = try c.decodeIfPresent(Bool.self, forKey: .hapticOnBattery) ?? d.hapticOnBattery
        showHUD = try c.decodeIfPresent(Bool.self, forKey: .showHUD) ?? d.showHUD
        autoGameModeForGameApps = try c.decodeIfPresent(Bool.self, forKey: .autoGameModeForGameApps) ?? d.autoGameModeForGameApps
        autoGameModeForWine = try c.decodeIfPresent(Bool.self, forKey: .autoGameModeForWine) ?? d.autoGameModeForWine
        gameModeBundleIDs = try c.decodeIfPresent([String].self, forKey: .gameModeBundleIDs) ?? d.gameModeBundleIDs
        desktopOnlyBundleIDs = try c.decodeIfPresent([String].self, forKey: .desktopOnlyBundleIDs) ?? d.desktopOnlyBundleIDs
        let decodedBindings = try c.decodeIfPresent([ButtonBinding].self, forKey: .bindings) ?? d.bindings
        bindings = DesktopControlSettings.completeBindings(decodedBindings)
        quickLaunch = try c.decodeIfPresent([QuickLaunchItem].self, forKey: .quickLaunch) ?? d.quickLaunch
        announceModeChanges = try c.decodeIfPresent(Bool.self, forKey: .announceModeChanges) ?? d.announceModeChanges
        macros = try c.decodeIfPresent([Macro].self, forKey: .macros) ?? d.macros
        voiceCommandsEnabled = try c.decodeIfPresent(Bool.self, forKey: .voiceCommandsEnabled) ?? d.voiceCommandsEnabled
        voiceFastMode = try c.decodeIfPresent(Bool.self, forKey: .voiceFastMode) ?? d.voiceFastMode
        triggerChordEnter = try c.decodeIfPresent(Bool.self, forKey: .triggerChordEnter) ?? d.triggerChordEnter
        appProfiles = try c.decodeIfPresent([AppBindingProfile].self, forKey: .appProfiles) ?? d.appProfiles
        let decodedRadial = (try? c.decodeIfPresent([RadialItem].self, forKey: .radialItems)) ?? d.radialItems
        radialItems = DesktopControlSettings.completeRadialItems(decodedRadial)
        migrate()
    }

    public static let currentVersion = 6

    /// One-time upgrades of old settings files.
    private mutating func migrate() {
        if settingsVersion < 2 {
            // v2: L2/R2 default changed from precision/turbo cursor to analog scrolling –
            // only switch if the user still had the untouched old defaults.
            if binding(for: .l2).tap == .precisionCursor, binding(for: .r2).tap == .turboCursor {
                var l2 = binding(for: .l2); l2.tap = .analogScrollUp; setBinding(l2)
                var r2 = binding(for: .r2); r2.tap = .analogScrollDown; setBinding(r2)
            }
        }
        if settingsVersion < 3 {
            // v3: trigger scrolling was far too fast at 2400 px/s
            if triggerScrollSpeed > 1200 { triggerScrollSpeed = 900 }
        }
        if settingsVersion < 4 {
            // v4: smooth trackpad scrolling – calmer default
            if triggerScrollSpeed > 700 { triggerScrollSpeed = 600 }
        }
        if settingsVersion < 5 {
            // v5: R3 hold defaults to radial menu – only apply if R3.hold was still unassigned (.none).
            var r3 = binding(for: .r3)
            if r3.hold == .none {
                r3.hold = .radialMenu
                setBinding(r3)
            }
        }
        if settingsVersion < 6 {
            // v6: R3 tap opens the radial menu (stays open until you pick), hold = middle click;
            // L1 + R1 = Tab (pairs with L2 + R2 = Enter). Only untouched defaults are changed.
            var r3 = binding(for: .r3)
            if r3.tap == .middleClick && r3.hold == .radialMenu {
                r3.tap = .radialMenu
                r3.hold = .middleClick
                setBinding(r3)
            }
            var r1 = binding(for: .r1)
            if r1.layer == .browserForward {
                r1.layer = .tabKey
                setBinding(r1)
            }
        }
        settingsVersion = Self.currentVersion
    }

    /// Ensures there are always exactly 8 radial items (fills missing slots from defaults, sanitizes disallowed actions).
    public static func completeRadialItems(_ items: [RadialItem]) -> [RadialItem] {
        (0..<RadialItem.slotCount).map { index in
            if index < items.count {
                var item = items[index]
                if !item.action.isAllowedInRadial {
                    item.action = .none
                }
                return item
            }
            return RadialItem.defaults[index]
        }
    }

    /// Ensures every button has exactly one binding (adds defaults for missing ones).
    public static func completeBindings(_ bindings: [ButtonBinding]) -> [ButtonBinding] {
        ControllerButton.allCases.map { button in
            bindings.first(where: { $0.button == button })
                ?? ButtonBinding.defaults.first(where: { $0.button == button })
                ?? ButtonBinding(button, tap: .none)
        }
    }

    public func binding(for button: ControllerButton) -> ButtonBinding {
        bindings.first(where: { $0.button == button }) ?? ButtonBinding(button, tap: .none)
    }

    public mutating func setBinding(_ binding: ButtonBinding) {
        if let idx = bindings.firstIndex(where: { $0.button == binding.button }) {
            bindings[idx] = binding
        } else {
            bindings.append(binding)
        }
    }

    /// Returns the per-app profile matching `bundleID`, if any.
    public func appProfile(for bundleID: String?) -> AppBindingProfile? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        return appProfiles.first(where: { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame })
    }

    /// Effective binding for a button given the frontmost app's bundle ID (override if present, else global).
    public func effectiveBinding(for button: ControllerButton, frontmostBundleID: String?) -> ButtonBinding {
        if let profile = appProfile(for: frontmostBundleID),
           let override = profile.override(for: button) {
            return override
        }
        return binding(for: button)
    }

    /// Effective bindings for all controller buttons in canonical order for the given frontmost app.
    public func effectiveBindings(for frontmostBundleID: String?) -> [ButtonBinding] {
        ControllerButton.allCases.map { effectiveBinding(for: $0, frontmostBundleID: frontmostBundleID) }
    }

    /// Describes how a specific `DesktopAction` is currently triggered on the controller.
    public struct ActionTrigger: Equatable, Hashable, Sendable {
        public enum Kind: String, Equatable, Hashable, Sendable {
            case tap
            case hold
            case layer
        }

        public let button: ControllerButton
        public let kind: Kind

        public init(button: ControllerButton, kind: Kind) {
            self.button = button
            self.kind = kind
        }
    }

    /// Returns all global button triggers (tap, hold, or L1 layer) currently mapped to `action`,
    /// preserving canonical button order and ignoring hold/layer slots on `desktopLayerButton`.
    public func triggers(for action: DesktopAction) -> [ActionTrigger] {
        guard action != .none else { return [] }
        var result: [ActionTrigger] = []
        for binding in DesktopControlSettings.completeBindings(bindings) {
            if binding.tap == action {
                result.append(ActionTrigger(button: binding.button, kind: .tap))
            }
            if binding.button != desktopLayerButton {
                if binding.hold == action {
                    result.append(ActionTrigger(button: binding.button, kind: .hold))
                }
                if binding.layer == action {
                    result.append(ActionTrigger(button: binding.button, kind: .layer))
                }
            }
        }
        return result
    }

    /// True if `action` is placed in at least one slot of the radial menu.
    public func isInRadialMenu(_ action: DesktopAction) -> Bool {
        guard action != .none else { return false }
        return DesktopControlSettings.completeRadialItems(radialItems).contains { $0.action == action }
    }

    /// Returns the subset of buttons whose effective binding differs between two foreground apps.
    public func buttonsWithChangedBindings(from oldBundleID: String?, to newBundleID: String?) -> Set<ControllerButton> {
        let oldProfile = appProfile(for: oldBundleID)
        let newProfile = appProfile(for: newBundleID)
        if oldProfile == nil && newProfile == nil {
            return []
        }
        var changed: Set<ControllerButton> = []
        for button in ControllerButton.allCases {
            if effectiveBinding(for: button, frontmostBundleID: oldBundleID)
                != effectiveBinding(for: button, frontmostBundleID: newBundleID) {
                changed.insert(button)
            }
        }
        return changed
    }

    /// Returns the subset of buttons whose effective binding changed after editing settings for the current app.
    public static func buttonsWithChangedBindings(
        from oldSettings: DesktopControlSettings,
        to newSettings: DesktopControlSettings,
        frontmostBundleID: String?
    ) -> Set<ControllerButton> {
        var changed: Set<ControllerButton> = []
        for button in ControllerButton.allCases {
            if oldSettings.effectiveBinding(for: button, frontmostBundleID: frontmostBundleID)
                != newSettings.effectiveBinding(for: button, frontmostBundleID: frontmostBundleID) {
                changed.insert(button)
            }
        }
        return changed
    }

    /// Evaluates master and per-category haptic toggles for a given pattern.
    public func shouldPlayHaptic(_ pattern: HapticPattern, isVoiceContext: Bool = false) -> Bool {
        guard hapticFeedback else { return false }
        if isVoiceContext && !hapticOnVoice { return false }
        switch pattern {
        case .confirm, .tab:
            return hapticOnConfirm
        case .voiceStart, .voiceStop:
            return hapticOnVoice
        case .edge:
            return hapticOnEdges
        case .lowBattery:
            return hapticOnBattery
        case .modeSwitch:
            return announceModeChanges
        case .tick, .click, .macroDone, .error:
            return true
        }
    }
}

// MARK: - Cheat sheet presentation

/// Pure view-model builder for the controller cheat-sheet overlay so macro names, analog L2/R2 scrolling,
/// speech input, L1 layer role, and the active per-app profile render clearly and are unit-tested.
public struct CheatSheetPresentation: Equatable, Sendable {
    public struct Row: Equatable, Identifiable, Sendable {
        public let button: ControllerButton
        public let buttonLabel: String
        public let tapLabel: String
        public let holdLabel: String
        public let layerLabel: String
        public let isAppProfileOverride: Bool

        public var id: String { button.rawValue }
    }

    public let title: String
    public let profileBadge: String
    public let hasActiveAppProfile: Bool
    public let rows: [Row]
    public let sticksSummary: String
    public let touchpadSummary: String
    public let triggerAndVoiceSummary: String?
    public let comboSummary: String

    public static func build(
        settings: DesktopControlSettings,
        frontmostBundleID: String?,
        frontmostAppName: String = ""
    ) -> CheatSheetPresentation {
        let activeProfile = settings.appProfile(for: frontmostBundleID)
        let profileDisplayName: String? = activeProfile.map { profile in
            let trimmed = profile.appName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
            let fallback = frontmostAppName.trimmingCharacters(in: .whitespacesAndNewlines)
            return fallback.isEmpty ? profile.bundleID : fallback
        }
        let overriddenButtons = Set(activeProfile?.overrides.map(\.button) ?? [])
        let effective = settings.effectiveBindings(for: frontmostBundleID)

        let rows = effective.map { binding in
            let isLayerButton = binding.button == desktopLayerButton
            let holdText = isLayerButton
                ? L10n.t(en: "2nd Layer (L1 + Button)", de: "2. Ebene (L1 + Taste)", fr: "2e couche (L1 + touche)")
                : (binding.hold == .none ? "–" : binding.hold.shortLabel)
            let layerText = isLayerButton
                ? "–"
                : (binding.layer == .none ? "–" : binding.layer.shortLabel)
            return Row(
                button: binding.button,
                buttonLabel: binding.button.shortName,
                tapLabel: binding.tap == .none ? "–" : binding.tap.shortLabel,
                holdLabel: holdText,
                layerLabel: layerText,
                isAppProfileOverride: overriddenButtons.contains(binding.button)
            )
        }

        let sticksSummary = settings.swapSticks
            ? L10n.t(en: "Right: Mouse · Left: Scroll", de: "Rechts: Maus · Links: Scrollen", fr: "Droite : Souris · Gauche : Défiler")
            : L10n.t(en: "Left: Mouse · Right: Scroll", de: "Links: Maus · Rechts: Scrollen", fr: "Gauche : Souris · Droite : Défiler")
        let touchpadSummary = L10n.t(
            en: "1 Finger: Mouse · 2 Fingers: Scroll · 2-Finger Click: Right Click",
            de: "1 Finger: Maus · 2 Finger: Scrollen · 2-Finger-Klick: Rechtsklick",
            fr: "1 doigt : Souris · 2 doigts : Défiler · Clic 2 doigts : Clic droit"
        )
        let volumeStick = settings.swapSticks
            ? L10n.t(en: "left stick", de: "linker Stick", fr: "stick gauche")
            : L10n.t(en: "right stick", de: "rechter Stick", fr: "stick droit")
        let comboSummary = L10n.t(
            en: "Create + Options: Game ⇄ Desktop · L1 + \(volumeStick): Volume",
            de: "Create + Options: Spielmodus ⇄ Desktop · L1 + \(volumeStick): Lautstärke",
            fr: "Create + Options : Jeu ⇄ Bureau · L1 + \(volumeStick) : Volume"
        )

        var hints: [String] = []
        let analogScrollButtons = effective
            .filter { $0.tap == .analogScrollUp || $0.tap == .analogScrollDown }
            .map(\.button.shortName)
        if !analogScrollButtons.isEmpty {
            let joined = analogScrollButtons.joined(separator: "/")
            hints.append(L10n.t(
                en: "\(joined): Pressure = Scroll Speed",
                de: "\(joined): Druck = Scroll-Tempo",
                fr: "\(joined) : Pression = Vitesse de défilement"
            ))
            if settings.triggerChordEnter && analogScrollButtons.count == 2 {
                hints.append(L10n.t(
                    en: "L2 + R2 together: Enter",
                    de: "L2 + R2 zusammen: Enter",
                    fr: "L2 + R2 ensemble : Entrée"
                ))
            }
        }
        let voiceButtons = effective
            .filter { $0.tap == .voiceInput || $0.hold == .voiceInput || $0.layer == .voiceInput }
            .map(\.button.shortName)
        if !voiceButtons.isEmpty {
            let joined = voiceButtons.joined(separator: " / ")
            hints.append(L10n.t(
                en: "Voice Input (\(joined)): hold = Push-to-Talk, tap = Start/Stop",
                de: "Spracheingabe (\(joined)): halten = Push-to-Talk, tippen = Start/Stopp",
                fr: "Dictée vocale (\(joined)) : maintenir = Push-to-Talk, toucher = Démarrer/Arrêter"
            ))
        }
        let radialButtons = effective
            .filter { $0.tap == .radialMenu || $0.hold == .radialMenu || $0.layer == .radialMenu }
            .map(\.button.shortName)
        if !radialButtons.isEmpty {
            let joined = radialButtons.joined(separator: " / ")
            hints.append(L10n.t(
                en: "Radial Menu (\(joined)): \(volumeStick) selects, ✕ / R3 runs (○ cancel)",
                de: "Radial-Menü (\(joined)): \(volumeStick) zeigt, ✕ / R3 führt aus (○ Abbruch)",
                fr: "Menu radial (\(joined)) : \(volumeStick) sélectionne, ✕ / R3 exécute (○ annuler)"
            ))
        }

        return CheatSheetPresentation(
            title: L10n.t(en: "Controller Button Map", de: "Controller-Belegung", fr: "Attribution des touches"),
            profileBadge: profileDisplayName.map {
                L10n.t(en: "App Profile: \($0)", de: "App-Profil: \($0)", fr: "Profil d'app : \($0)")
            } ?? L10n.t(en: "Profile: Global", de: "Profil: Global", fr: "Profil : Global"),
            hasActiveAppProfile: profileDisplayName != nil,
            rows: rows,
            sticksSummary: sticksSummary,
            touchpadSummary: touchpadSummary,
            triggerAndVoiceSummary: hints.isEmpty ? nil : hints.joined(separator: " · "),
            comboSummary: comboSummary
        )
    }
}

// MARK: - Adaptive Engine Timer Policy (Energy Saving)

/// Pure timer-scheduling & idle-activity rules for `DesktopControlEngine`.
public enum EngineTimerPolicy {
    public enum RunMode: Equatable, Sendable {
        case desktop, game, off
    }

    public struct Schedule: Equatable, Sendable {
        public let intervalMS: Int
        public let leewayMS: Int

        public init(intervalMS: Int, leewayMS: Int) {
            self.intervalMS = intervalMS
            self.leewayMS = leewayMS
        }
    }

    /// Seconds of complete controller stillness before stepping down from active polling to low-power idle.
    public static let idleDelaySeconds: TimeInterval = 1.0

    public static func schedule(
        controllerConnected: Bool,
        mode: RunMode,
        isIdle: Bool,
        screenLocked: Bool
    ) -> Schedule {
        guard controllerConnected else {
            return Schedule(intervalMS: 2000, leewayMS: 400)
        }
        if screenLocked {
            return isIdle ? Schedule(intervalMS: 100, leewayMS: 10) : Schedule(intervalMS: 25, leewayMS: 5)
        }
        switch mode {
        case .desktop:
            return isIdle ? Schedule(intervalMS: 50, leewayMS: 5) : Schedule(intervalMS: 8, leewayMS: 1)
        case .game:
            return isIdle ? Schedule(intervalMS: 100, leewayMS: 10) : Schedule(intervalMS: 50, leewayMS: 10)
        case .off:
            return isIdle ? Schedule(intervalMS: 500, leewayMS: 100) : Schedule(intervalMS: 50, leewayMS: 10)
        }
    }

    /// True if controller input exceeds resting noise/deadzone and requires active polling.
    public static func hasActiveInput(
        pressedCount: Int,
        leftStick: (x: Double, y: Double),
        rightStick: (x: Double, y: Double),
        l2: Double,
        r2: Double,
        hasTouch: Bool,
        deadzone: Double
    ) -> Bool {
        if pressedCount > 0 || hasTouch || l2 > 0.05 || r2 > 0.05 {
            return true
        }
        let stickThreshold = max(0.05, deadzone * 0.75)
        let sq = stickThreshold * stickThreshold
        if (leftStick.x * leftStick.x + leftStick.y * leftStick.y) > sq {
            return true
        }
        if (rightStick.x * rightStick.x + rightStick.y * rightStick.y) > sq {
            return true
        }
        return false
    }
}

public enum DesktopSettingsPersistence {
    public static func defaultURL() -> URL {
        ProfilePersistence.defaultStorageURL()
            .deletingLastPathComponent()
            .appendingPathComponent("desktop-control.json")
    }

    public static func load(from url: URL = defaultURL()) -> DesktopControlSettings {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(DesktopControlSettings.self, from: data) else {
            return DesktopControlSettings()
        }
        return decoded
    }

    public static func save(_ settings: DesktopControlSettings, to url: URL = defaultURL()) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: url, options: .atomic)
    }
}

// MARK: - Unlock sequence matching

public enum UnlockSequenceMatcher {
    /// True when the most recent presses end with `sequence` (and the sequence is long enough to be safe).
    public static func matches(recent: [ControllerButton], sequence: [ControllerButton]) -> Bool {
        guard sequence.count >= 4, recent.count >= sequence.count else { return false }
        return Array(recent.suffix(sequence.count)) == sequence
    }
}

// MARK: - Stick math

public enum StickMath {
    /// Trigger pull (0…1) → scroll pixels per second. Small dead zone, curved so light pressure is fine-grained.
    public static func triggerScrollSpeed(value: Double, maxSpeed: Double) -> Double {
        let dead = 0.06
        guard value > dead else { return 0 }
        let t = min(1, (value - dead) / (1 - dead))
        // Steeper curve: the first half of the pull stays slow and precise for reading
        return pow(t, 2.4) * maxSpeed
    }

    /// Radial dead zone with rescaling so movement starts smoothly at the edge of the dead zone.
    public static func applyDeadzone(x: Double, y: Double, deadzone: Double) -> (x: Double, y: Double) {
        let magnitude = (x * x + y * y).squareRoot()
        guard magnitude > deadzone, magnitude > 0 else { return (0, 0) }
        let clamped = min(magnitude, 1.0)
        let scaled = (clamped - deadzone) / max(1.0 - deadzone, 0.0001)
        return (x / magnitude * scaled, y / magnitude * scaled)
    }

    /// Applies the response curve to a dead-zoned vector, preserving direction.
    public static func applyCurve(x: Double, y: Double, exponent: Double) -> (x: Double, y: Double) {
        let magnitude = (x * x + y * y).squareRoot()
        guard magnitude > 0 else { return (0, 0) }
        let curved = pow(min(magnitude, 1.0), max(exponent, 0.1))
        return (x / magnitude * curved, y / magnitude * curved)
    }

    /// Full pipeline: raw stick → velocity in points/second.
    /// `rimTime` is how long (s) the stick has been at > 95 % deflection, used for rim acceleration.
    public static func cursorVelocity(
        x: Double, y: Double,
        settings: DesktopControlSettings,
        speedMultiplier: Double = 1.0,
        rimTime: Double = 0
    ) -> (dx: Double, dy: Double) {
        let dz = applyDeadzone(x: x, y: y, deadzone: settings.deadzone)
        let curved = applyCurve(x: dz.x, y: dz.y, exponent: settings.curveExponent)
        let rimBoost = 1.0 + settings.rimAcceleration * min(rimTime / 0.8, 1.0)
        let speed = settings.cursorSpeed * speedMultiplier * rimBoost
        // Stick Y is up-positive, screen Y is down-positive
        return (curved.x * speed, -curved.y * speed)
    }

    /// Combines analog L2 (precision) and R2 (turbo) values into a single speed multiplier.
    public static func speedMultiplier(precision: Double, turbo: Double, settings: DesktopControlSettings) -> Double {
        let p = max(0, min(precision, 1))
        let t = max(0, min(turbo, 1))
        let precisionMul = 1.0 + (settings.precisionFactor - 1.0) * p
        let turboMul = 1.0 + (settings.turboFactor - 1.0) * t
        return precisionMul * turboMul
    }
}

// MARK: - On-screen keyboard layout

public enum OnScreenKeyboardLayout {
    public enum Key: Equatable, Sendable {
        case character(String)
        case backspace, space, enter, shift, symbols, left, right, tab, dictation, close
    }

    public static let letterRows: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "ß"],
        ["q", "w", "e", "r", "t", "z", "u", "i", "o", "p", "ü"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l", "ö", "ä"],
        ["y", "x", "c", "v", "b", "n", "m", ",", ".", "-", "@"]
    ]

    public static let symbolRows: [[String]] = [
        ["!", "\"", "§", "$", "%", "&", "/", "(", ")", "=", "?"],
        ["+", "*", "#", "'", "<", ">", "|", "{", "}", "[", "]"],
        ["€", "^", "°", "~", "\\", ":", ";", "_", "`", "´", "…"],
        [".com", ".de", "https://", "www.", "😀", "👍", "❤️", "😂", "🎮", "🙏", "✅"]
    ]

    public static let bottomRow: [Key] = [.shift, .symbols, .dictation, .space, .left, .right, .backspace, .enter]

    public static func rows(symbols: Bool) -> [[Key]] {
        let base = (symbols ? symbolRows : letterRows).map { row in row.map { Key.character($0) } }
        return base + [bottomRow]
    }

    public struct Position: Equatable, Sendable {
        public var row: Int
        public var col: Int

        public init(row: Int, col: Int) {
            self.row = row
            self.col = col
        }
    }

    /// Moves the selection on the on-screen keyboard.
    /// Horizontal movement wraps around within the same row (right edge → left edge and vice versa).
    /// Vertical movement wraps across rows while preserving the proportional horizontal position.
    public static func move(from position: Position, dx: Int, dy: Int, symbols: Bool) -> Position {
        move(from: position, dx: dx, dy: dy, in: rows(symbols: symbols))
    }

    public static func move(from position: Position, dx: Int, dy: Int, in rows: [[Key]]) -> Position {
        guard !rows.isEmpty else { return Position(row: 0, col: 0) }
        var row = max(0, min(position.row, rows.count - 1))
        let initialCount = rows[row].count
        var col = initialCount > 0 ? max(0, min(position.col, initialCount - 1)) : 0

        if dy != 0 {
            let oldCount = rows[row].count
            let newRow = ((row + dy) % rows.count + rows.count) % rows.count
            let newCount = rows[newRow].count
            let ratio = oldCount > 1 ? Double(col) / Double(oldCount - 1) : 0
            row = newRow
            col = newCount > 0 ? Int((ratio * Double(newCount - 1)).rounded()) : 0
        }
        if dx != 0 {
            let count = rows[row].count
            if count > 0 {
                col = ((col + dx) % count + count) % count
            }
        }
        return Position(row: row, col: col)
    }
}

/// Tracks the currently typed word on the on-screen keyboard so suggestions can be queried
/// and accepted via exact backspaces + full-word insertion.
public struct KeyboardWordTracker: Equatable, Sendable {
    public struct Replacement: Equatable, Sendable {
        public let backspaceCount: Int
        public let textToInsert: String

        public init(backspaceCount: Int, textToInsert: String) {
            self.backspaceCount = backspaceCount
            self.textToInsert = textToInsert
        }
    }

    public static let maxWordLength = 64
    public static let maxSuggestions = 3

    public private(set) var currentWord: String = ""

    public init(currentWord: String = "") {
        self.currentWord = currentWord
    }

    /// Records text typed via the on-screen keyboard.
    /// Letters extend the tracked word; spaces, punctuation, digits, or symbol snippets reset it.
    public mutating func append(_ text: String) {
        guard !text.isEmpty, text.allSatisfy(\.isLetter) else {
            reset()
            return
        }
        if currentWord.count + text.count > Self.maxWordLength {
            reset()
            return
        }
        currentWord.append(contentsOf: text)
    }

    /// Removes the last character from the tracked word. Returns `true` if the word changed.
    @discardableResult
    public mutating func backspace() -> Bool {
        guard !currentWord.isEmpty else { return false }
        currentWord.removeLast()
        return true
    }

    /// Clears the tracked word (e.g. on space, return, arrow navigation, focus change, or overlay close).
    public mutating func reset() {
        currentWord = ""
    }

    /// Filters and limits raw spell-checker completions to up to `maxCount` distinct entries.
    public func filteredSuggestions(from raw: [String], maxCount: Int = Self.maxSuggestions) -> [String] {
        guard !currentWord.isEmpty, maxCount > 0 else { return [] }
        var result: [String] = []
        var seen: Set<String> = []
        for candidate in raw {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != currentWord, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
            if result.count == maxCount { break }
        }
        return result
    }

    /// Computes how many backspaces to send and what full word + trailing space to insert, then resets the buffer.
    public mutating func acceptSuggestion(_ suggestion: String) -> Replacement? {
        let trimmed = suggestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !currentWord.isEmpty, !trimmed.isEmpty else { return nil }
        let replacement = Replacement(
            backspaceCount: currentWord.count,
            textToInsert: trimmed + " "
        )
        reset()
        return replacement
    }
}

/// Cardinal/diagonal navigation step in an overlay (keyboard, quick menu, game hub).
public struct OverlayNavigationDirection: Equatable, Sendable {
    public var dx: Int
    public var dy: Int

    public static let zero = OverlayNavigationDirection(dx: 0, dy: 0)
    public var isZero: Bool { dx == 0 && dy == 0 }

    public init(dx: Int, dy: Int) {
        self.dx = dx
        self.dy = dy
    }
}

/// Accelerating repeat scheduler for stick and D-pad navigation in overlays:
/// first repeat after 0.30 s, then every 0.12 s, and after 1.0 s held every 0.07 s.
public struct OverlayNavigationRepeater: Equatable, Sendable {
    public static let initialDelay: TimeInterval = 0.30
    public static let repeatInterval: TimeInterval = 0.12
    public static let fastInterval: TimeInterval = 0.07
    public static let fastThreshold: TimeInterval = 1.0

    public private(set) var direction: OverlayNavigationDirection = .zero
    public private(set) var holdStart: TimeInterval?
    public private(set) var nextRepeatAt: TimeInterval = 0
    public private(set) var stepCount: Int = 0

    public init() {}

    /// Pure repeat delay function for overlay stick/D-pad navigation.
    public static func nextDelay(stepCount: Int, heldDuration: TimeInterval) -> TimeInterval {
        if stepCount <= 1 {
            return initialDelay
        }
        return heldDuration >= fastThreshold ? fastInterval : repeatInterval
    }

    public mutating func reset() {
        direction = .zero
        holdStart = nil
        nextRepeatAt = 0
        stepCount = 0
    }

    /// Evaluates navigation input at timestamp `now` and returns the step to perform on this tick.
    public mutating func step(
        freshDirection: OverlayNavigationDirection = .zero,
        heldDirection: OverlayNavigationDirection,
        now: TimeInterval
    ) -> OverlayNavigationDirection {
        if !freshDirection.isZero {
            direction = freshDirection
            holdStart = now
            stepCount = 1
            nextRepeatAt = now + Self.nextDelay(stepCount: stepCount, heldDuration: 0)
            return freshDirection
        }

        guard !heldDirection.isZero else {
            reset()
            return .zero
        }

        if heldDirection != direction || holdStart == nil {
            direction = heldDirection
            holdStart = now
            stepCount = 1
            nextRepeatAt = now + Self.nextDelay(stepCount: stepCount, heldDuration: 0)
            return heldDirection
        }

        guard now >= nextRepeatAt, let start = holdStart else {
            return .zero
        }
        stepCount += 1
        let heldDuration = max(0, now - start)
        nextRepeatAt = now + Self.nextDelay(stepCount: stepCount, heldDuration: heldDuration)
        return heldDirection
    }
}
