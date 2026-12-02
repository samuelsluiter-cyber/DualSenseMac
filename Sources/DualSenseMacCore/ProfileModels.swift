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
        case .keepAlive5Hz: return "Wine Keep-Alive (5 Hz – Empfohlen)"
        case .keepAlive15Hz: return "Wine Keep-Alive Stark (15 Hz)"
        case .onChangeOnly: return "Nur bei Änderung (Minimal)"
        case .nativePassthrough: return "Nativer Passthrough (Trigger pausiert)"
        }
    }

    public var description: String {
        switch self {
        case .keepAlive5Hz:
            return "Hält Custom-Trigger stabil, auch wenn Wine/SDL2 zwischendurch Rumble sendet."
        case .keepAlive15Hz:
            return "Aggressiveres Refresh für Spiele, die Trigger-Werte ständig zurücksetzen."
        case .onChangeOnly:
            return "Sendet HID-Befehle nur beim Profilwechsel oder Slider-Änderung."
        case .nativePassthrough:
            return "Sendet keine Trigger-Reports – für Spiele mit eigenem DualSense-Support (z. B. MacGameFix)."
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
        case .activeGameOrWine: return "Aktives Spiel / Wine (Kein Discord)"
        case .wineOnly: return "Nur Wine / Whisky Prozesse"
        case .entireSystem: return "Gesamtes Mac-Audio"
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
        case .wineExe: return "Wine .exe Name"
        case .macAppName: return "Mac App-Name"
        case .bundleID: return "Bundle-ID"
        case .windowTitle: return "Fenstertitel"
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
