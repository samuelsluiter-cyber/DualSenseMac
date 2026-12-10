import Foundation

// MARK: - Wine & Audio Haptics Config

public enum WineBehavior: String, Codable, CaseIterable, Identifiable, Sendable {
    case keepAlive5Hz = "keepAlive5Hz"
    case keepAlive15Hz = "keepAlive15Hz"
    case onChangeOnly = "onChangeOnly"
    case nativePassthrough = "nativePassthrough"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .keepAlive5Hz:
            return L10n.t(
                en: "Wine Keep-Alive (5 Hz – recommended)",
                de: "Wine Keep-Alive (5 Hz – empfohlen)",
                fr: "Wine Keep-Alive (5 Hz – recommandé)"
            )
        case .keepAlive15Hz:
            return L10n.t(
                en: "Wine Keep-Alive Strong (15 Hz)",
                de: "Wine Keep-Alive Stark (15 Hz)",
                fr: "Wine Keep-Alive Fort (15 Hz)"
            )
        case .onChangeOnly:
            return L10n.t(
                en: "On Change Only (Minimal)",
                de: "Nur bei Änderung (Minimal)",
                fr: "Uniquement sur changement (Minimal)"
            )
        case .nativePassthrough:
            return L10n.t(
                en: "Native Passthrough (Triggers paused)",
                de: "Nativer Passthrough (Trigger pausiert)",
                fr: "Passthrough natif (Gâchettes en pause)"
            )
        }
    }

    public var description: String {
        switch self {
        case .keepAlive5Hz:
            return L10n.t(
                en: "Keeps custom triggers stable even when Wine/SDL2 sends rumble in between.",
                de: "Hält Custom-Trigger stabil, auch wenn Wine/SDL2 zwischendurch Rumble sendet.",
                fr: "Maintient les gâchettes personnalisées stables même lorsque Wine/SDL2 envoie des vibrations."
            )
        case .keepAlive15Hz:
            return L10n.t(
                en: "More aggressive refresh for games that continuously reset trigger values.",
                de: "Aggressiveres Refresh für Spiele, die Trigger-Werte ständig zurücksetzen.",
                fr: "Rafraîchissement plus agressif pour les jeux qui réinitialisent sans cesse les gâchettes."
            )
        case .onChangeOnly:
            return L10n.t(
                en: "Only sends HID commands when switching profiles or adjusting sliders.",
                de: "Sendet HID-Befehle nur bei Profilwechsel oder Slider-Änderung.",
                fr: "Envoie les commandes HID uniquement lors d'un changement de profil ou de curseur."
            )
        case .nativePassthrough:
            return L10n.t(
                en: "Sends no trigger reports — for games with native DualSense support (e.g. MacGameFix).",
                de: "Sendet keine Trigger-Reports – für Spiele mit eigenem DualSense-Support (z. B. MacGameFix).",
                fr: "N'envoie aucun rapport de gâchette — pour les jeux avec support DualSense natif (ex. MacGameFix)."
            )
        }
    }

    public var refreshIntervalSeconds: TimeInterval? {
        switch self {
        case .keepAlive5Hz: return 0.2
        case .keepAlive15Hz: return 1.0 / 15.0
        case .onChangeOnly, .nativePassthrough: return nil
        }
    }
}

public enum AudioCaptureScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case activeGameOrWine = "activeGameOrWine"
    case wineOnly = "wineOnly"
    case entireSystem = "entireSystem"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .activeGameOrWine:
            return L10n.t(
                en: "Active Game / Wine (no Discord)",
                de: "Aktives Spiel / Wine (kein Discord)",
                fr: "Jeu actif / Wine (sans Discord)"
            )
        case .wineOnly:
            return L10n.t(
                en: "Wine / Whisky Processes Only",
                de: "Nur Wine / Whisky Prozesse",
                fr: "Processus Wine / Whisky uniquement"
            )
        case .entireSystem:
            return L10n.t(
                en: "Entire Mac Audio",
                de: "Gesamtes Mac-Audio",
                fr: "Tout l'audio du Mac"
            )
        }
    }
}

public struct AudioHapticsConfig: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var scope: AudioCaptureScope
    /// Overall haptic intensity multiplier (0.0 ... 3.0)
    public var gain: Double
    /// Low-pass cutoff frequency in Hz (60 ... 450)
    public var lowPassHz: Double
    /// High-pass cutoff frequency in Hz (15 ... 80)
    public var highPassHz: Double
    /// Extra low-end punch in dB (0 ... 18)
    public var bassBoostDB: Double
    /// Noise gate threshold (0.0 ... 0.2)
    public var noiseGate: Double
    /// Stereo separation (0.0 = mono, 1.0 = full L/R stereo haptics)
    public var stereoSeparation: Double

    public init(
        enabled: Bool = false,
        scope: AudioCaptureScope = .activeGameOrWine,
        gain: Double = 1.35,
        lowPassHz: Double = 180.0,
        highPassHz: Double = 24.0,
        bassBoostDB: Double = 6.0,
        noiseGate: Double = 0.015,
        stereoSeparation: Double = 0.85
    ) {
        self.enabled = enabled
        self.scope = scope
        self.gain = gain
        self.lowPassHz = lowPassHz
        self.highPassHz = highPassHz
        self.bassBoostDB = bassBoostDB
        self.noiseGate = noiseGate
        self.stereoSeparation = stereoSeparation
    }
}

// MARK: - App & Wine Game Matching

public enum AppMatchType: String, Codable, CaseIterable, Identifiable, Sendable {
    case wineExe = "wineExe"
    case macAppName = "macAppName"
    case bundleID = "bundleID"
    case windowTitle = "windowTitle"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wineExe: return L10n.t(en: "Wine .exe Name", de: "Wine .exe Name", fr: "Nom .exe Wine")
        case .macAppName: return L10n.t(en: "Mac App Name", de: "Mac App-Name", fr: "Nom d'app Mac")
        case .bundleID: return L10n.t(en: "Bundle ID", de: "Bundle-ID", fr: "Identifiant de paquet")
        case .windowTitle: return L10n.t(en: "Window Title", de: "Fenstertitel", fr: "Titre de fenêtre")
        }
    }
}

public struct AppMatchRule: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var type: AppMatchType
    public var pattern: String

    public init(id: UUID = UUID(), type: AppMatchType, pattern: String) {
        self.id = id
        self.type = type
        self.pattern = pattern
    }

    public func matches(
        appName: String,
        bundleID: String,
        windowTitle: String,
        wineExecutables: [String]
    ) -> Bool {
        let needle = pattern.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return false }

        switch type {
        case .wineExe:
            return wineExecutables.contains { exe in
                exe.lowercased().contains(needle)
            }
        case .macAppName:
            return appName.lowercased().contains(needle)
        case .bundleID:
            return bundleID.lowercased().contains(needle)
        case .windowTitle:
            return windowTitle.lowercased().contains(needle)
        }
    }
}

// MARK: - Controller Profile

public struct ControllerProfile: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var symbolName: String
    public var isBuiltIn: Bool
    public var leftTrigger: TriggerConfig
    public var rightTrigger: TriggerConfig
    public var lightbar: RGBColor
    public var ledBrightness: UInt8
    public var playerLEDMask: UInt8
    public var audioHaptics: AudioHapticsConfig
    public var wineBehavior: WineBehavior
    public var allowUDPOverride: Bool
    public var matchRules: [AppMatchRule]

    /// Returns a localized display name for unmodified built-in profiles, or the user's custom `name`.
    public var localizedName: String {
        guard isBuiltIn else { return name }
        switch (id.uuidString.uppercased(), name) {
        case ("11111111-1111-1111-1111-111111111101", "Standard (Aus)"):
            return L10n.t(en: "Default (Off)", de: "Standard (Aus)", fr: "Défaut (Désactivé)")
        case ("11111111-1111-1111-1111-111111111102", "Shooter (Pistole & ADS)"):
            return L10n.t(en: "Shooter (Pistol & ADS)", de: "Shooter (Pistole & ADS)", fr: "FPS (Pistolet & Visée)")
        case ("11111111-1111-1111-1111-111111111103", "Vollautomatik / MG"):
            return L10n.t(en: "Full-Auto / MG", de: "Vollautomatik / MG", fr: "Automatique / Mitrailleuse")
        case ("11111111-1111-1111-1111-111111111104", "Rennspiel (Gas & Bremse)"):
            return L10n.t(en: "Racing (Throttle & Brake)", de: "Rennspiel (Gas & Bremse)", fr: "Course (Accélérateur & Frein)")
        case ("11111111-1111-1111-1111-111111111105", "Bogen & RPG"):
            return L10n.t(en: "Bow & RPG", de: "Bogen & RPG", fr: "Arc & RPG")
        case ("11111111-1111-1111-1111-111111111106", "Wine Native Passthrough"):
            return L10n.t(en: "Wine Native Passthrough", de: "Wine Native Passthrough", fr: "Passthrough natif Wine")
        default:
            return name
        }
    }

    public init(
        id: UUID = UUID(),
        name: String,
        symbolName: String = "gamecontroller.fill",
        isBuiltIn: Bool = false,
        leftTrigger: TriggerConfig = .off,
        rightTrigger: TriggerConfig = .off,
        lightbar: RGBColor = .playstationBlue,
        ledBrightness: UInt8 = 0,
        playerLEDMask: UInt8 = 0x04,
        audioHaptics: AudioHapticsConfig = AudioHapticsConfig(),
        wineBehavior: WineBehavior = .keepAlive5Hz,
        allowUDPOverride: Bool = true,
        matchRules: [AppMatchRule] = []
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.isBuiltIn = isBuiltIn
        self.leftTrigger = leftTrigger
        self.rightTrigger = rightTrigger
        self.lightbar = lightbar
        self.ledBrightness = ledBrightness
        self.playerLEDMask = playerLEDMask
        self.audioHaptics = audioHaptics
        self.wineBehavior = wineBehavior
        self.allowUDPOverride = allowUDPOverride
        self.matchRules = matchRules
    }

    public static let defaultBuiltInProfiles: [ControllerProfile] = [
        ControllerProfile(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111101")!,
            name: "Standard (Aus)",
            symbolName: "gamecontroller",
            isBuiltIn: true,
            leftTrigger: .off,
            rightTrigger: .off,
            lightbar: .playstationBlue,
            playerLEDMask: 0x04,
            audioHaptics: AudioHapticsConfig(enabled: false),
            wineBehavior: .onChangeOnly
        ),
        ControllerProfile(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111102")!,
            name: "Shooter (Pistole & ADS)",
            symbolName: "scope",
            isBuiltIn: true,
            leftTrigger: TriggerConfig(mode: .feedback, startPosition: 2, strength: 4),
            rightTrigger: TriggerConfig(mode: .weapon, startPosition: 2, endPosition: 6, strength: 7),
            lightbar: .red,
            playerLEDMask: 0x0A,
            audioHaptics: AudioHapticsConfig(enabled: true, scope: .activeGameOrWine, gain: 1.4, lowPassHz: 190, bassBoostDB: 7),
            wineBehavior: .keepAlive5Hz
        ),
        ControllerProfile(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111103")!,
            name: "Vollautomatik / MG",
            symbolName: "bolt.horizontal.fill",
            isBuiltIn: true,
            leftTrigger: TriggerConfig(mode: .feedback, startPosition: 1, strength: 5),
            rightTrigger: TriggerConfig(mode: .vibration, startPosition: 2, strength: 6, frequency: 24),
            lightbar: .orange,
            playerLEDMask: 0x15,
            audioHaptics: AudioHapticsConfig(enabled: true, scope: .activeGameOrWine, gain: 1.5, lowPassHz: 210, bassBoostDB: 8),
            wineBehavior: .keepAlive5Hz
        ),
        ControllerProfile(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111104")!,
            name: "Rennspiel (Gas & Bremse)",
            symbolName: "car.fill",
            isBuiltIn: true,
            leftTrigger: TriggerConfig(mode: .slopeFeedback, startPosition: 1, endPosition: 8, strength: 2, secondaryStrength: 8),
            rightTrigger: TriggerConfig(mode: .slopeFeedback, startPosition: 0, endPosition: 9, strength: 1, secondaryStrength: 6),
            lightbar: .green,
            playerLEDMask: 0x1B,
            audioHaptics: AudioHapticsConfig(enabled: true, scope: .activeGameOrWine, gain: 1.3, lowPassHz: 150, bassBoostDB: 9),
            wineBehavior: .keepAlive5Hz
        ),
        ControllerProfile(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111105")!,
            name: "Bogen & RPG",
            symbolName: "sparkles",
            isBuiltIn: true,
            leftTrigger: TriggerConfig(mode: .feedback, startPosition: 2, strength: 3),
            rightTrigger: TriggerConfig(mode: .bow, startPosition: 2, endPosition: 7, strength: 6, secondaryStrength: 7),
            lightbar: .purple,
            playerLEDMask: 0x1F,
            audioHaptics: AudioHapticsConfig(enabled: true, scope: .activeGameOrWine, gain: 1.25, lowPassHz: 180, bassBoostDB: 5),
            wineBehavior: .keepAlive5Hz
        ),
        ControllerProfile(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111106")!,
            name: "Wine Native Passthrough",
            symbolName: "wineglass.fill",
            isBuiltIn: true,
            leftTrigger: .off,
            rightTrigger: .off,
            lightbar: .cyan,
            playerLEDMask: 0x04,
            audioHaptics: AudioHapticsConfig(enabled: false),
            wineBehavior: .nativePassthrough
        )
    ]
}

// MARK: - Persistence Store

public struct ProfileStoreData: Codable, Sendable {
    public var profiles: [ControllerProfile]
    public var activeProfileID: UUID
    public var defaultFallbackProfileID: UUID
    public var autoSwitchEnabled: Bool
    public var udpServerEnabled: Bool
    public var udpPort: UInt16
    public var resetTriggersOnQuit: Bool

    public init(
        profiles: [ControllerProfile] = ControllerProfile.defaultBuiltInProfiles,
        activeProfileID: UUID = ControllerProfile.defaultBuiltInProfiles[0].id,
        defaultFallbackProfileID: UUID = ControllerProfile.defaultBuiltInProfiles[0].id,
        autoSwitchEnabled: Bool = true,
        udpServerEnabled: Bool = true,
        udpPort: UInt16 = 6969,
        resetTriggersOnQuit: Bool = true
    ) {
        self.profiles = profiles
        self.activeProfileID = activeProfileID
        self.defaultFallbackProfileID = defaultFallbackProfileID
        self.autoSwitchEnabled = autoSwitchEnabled
        self.udpServerEnabled = udpServerEnabled
        self.udpPort = udpPort
        self.resetTriggersOnQuit = resetTriggersOnQuit
    }
}

public enum ProfilePersistence {
    public static func defaultStorageURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("DualSenseMac", isDirectory: true)
        return dir.appendingPathComponent("profiles.json")
    }

    public static func load(from url: URL = defaultStorageURL()) -> ProfileStoreData {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(ProfileStoreData.self, from: data),
              !decoded.profiles.isEmpty else {
            return ProfileStoreData()
        }
        return decoded
    }

    public static func save(_ store: ProfileStoreData, to url: URL = defaultStorageURL()) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(store)
        try data.write(to: url, options: .atomic)
    }
}
