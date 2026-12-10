import Foundation

// MARK: - Hardware Identifiers

public enum DualSenseHardware {
    public static let vendorID: Int = 0x054C
    public static let dualSenseProductID: Int = 0x0CE6
    public static let dualSenseEdgeProductID: Int = 0x0DF2
    public static let supportedProductIDs: Set<Int> = [dualSenseProductID, dualSenseEdgeProductID]

    public static let usbOutputReportID: UInt8 = 0x02
    public static let usbOutputReportLength: Int = 48

    public static let btOutputReportID: UInt8 = 0x31
    public static let btOutputReportLength: Int = 78
}

public enum ConnectionTransport: String, Codable, Sendable, Equatable {
    case usb = "USB"
    case bluetooth = "Bluetooth"
    case unknown = "Unbekannt"

    public var displayName: String {
        switch self {
        case .usb: return "USB"
        case .bluetooth: return "Bluetooth"
        case .unknown: return L10n.t(en: "Unknown", de: "Unbekannt", fr: "Inconnu")
        }
    }
}

public enum ControllerModel: String, Codable, Sendable, Equatable {
    case dualSense = "DualSense"
    case dualSenseEdge = "DualSense Edge"
    case unknown = "DualSense (Unbekannt)"

    public var displayName: String {
        switch self {
        case .dualSense: return "DualSense"
        case .dualSenseEdge: return "DualSense Edge"
        case .unknown: return L10n.t(en: "DualSense (Unknown)", de: "DualSense (Unbekannt)", fr: "DualSense (Inconnu)")
        }
    }

    public static func from(productID: Int) -> ControllerModel {
        switch productID {
        case DualSenseHardware.dualSenseEdgeProductID:
            return .dualSenseEdge
        case DualSenseHardware.dualSenseProductID:
            return .dualSense
        default:
            return .unknown
        }
    }
}

// MARK: - Trigger Effect Modes & Encoding

public enum TriggerEffectMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "off"
    case feedback = "feedback"
    case slopeFeedback = "slopeFeedback"
    case weapon = "weapon"
    case vibration = "vibration"
    case bow = "bow"
    case machine = "machine"
    case galloping = "galloping"
    case rigid = "rigid"
    case customZones = "customZones"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return L10n.t(en: "Off (Normal)", de: "Aus (Normal)", fr: "Désactivé (Normal)")
        case .feedback: return L10n.t(en: "Resistance (Feedback)", de: "Widerstand (Feedback)", fr: "Résistance (Retour)")
        case .slopeFeedback: return L10n.t(en: "Progressive (Throttle / Brake)", de: "Progressiv (Gas / Bremse)", fr: "Progressif (Accélérateur / Frein)")
        case .weapon: return L10n.t(en: "Weapon Breakpoint", de: "Waffen-Druckpunkt", fr: "Point de rupture (Arme)")
        case .vibration: return L10n.t(en: "Automatic / Vibration", de: "Automatik / Vibration", fr: "Automatique / Vibration")
        case .bow: return L10n.t(en: "Bow (Tension + Snap)", de: "Bogen (Spannung + Snap)", fr: "Arc (Tension + relâchement)")
        case .machine: return L10n.t(en: "Machine Gun", de: "Maschinengewehr", fr: "Mitrailleuse")
        case .galloping: return L10n.t(en: "Galloping / Pulsing", de: "Galopp / Pulsierend", fr: "Galop / Pulsation")
        case .rigid: return L10n.t(en: "Hard Stop (Rigid)", de: "Harter Anschlag (Rigid)", fr: "Butée ferme (Rigide)")
        case .customZones: return L10n.t(en: "10-Zone Curve (Custom)", de: "10-Zonen-Kurve (Custom)", fr: "Courbe 10 zones (Personnalisé)")
        }
    }

    public var shortDescription: String {
        switch self {
        case .off:
            return L10n.t(
                en: "No resistance, standard trigger.",
                de: "Kein Widerstand, normaler Trigger.",
                fr: "Aucune résistance, gâchette normale."
            )
        case .feedback:
            return L10n.t(
                en: "Consistent resistance from the start position.",
                de: "Gleichmäßiger Widerstand ab Startposition.",
                fr: "Résistance constante à partir de la position de départ."
            )
        case .slopeFeedback:
            return L10n.t(
                en: "Increasing resistance — ideal for throttle and brake pedals.",
                de: "Steigender Widerstand – ideal für Gaspedal & Bremse.",
                fr: "Résistance croissante — idéal pour l'accélérateur et le frein."
            )
        case .weapon:
            return L10n.t(
                en: "Tactile wall with a crisp trigger break.",
                de: "Spürbare Wand mit knackigem Druckpunkt (Abzug).",
                fr: "Mur tactile avec un point de rupture net (détente)."
            )
        case .vibration:
            return L10n.t(
                en: "Rapid vibration from the start position (SMG / drill).",
                de: "Schnelles Rattern ab Startposition (SMG / Bohrer).",
                fr: "Vibration rapide dès la position de départ (PM / perceuse)."
            )
        case .bow:
            return L10n.t(
                en: "Building tension with a strong pullback feel.",
                de: "Zunehmende Spannung mit starkem Rückzug-Gefühl.",
                fr: "Tension croissante avec un fort effet de rappel."
            )
        case .machine:
            return L10n.t(
                en: "Heavy mechanical stutter alternating between two forces.",
                de: "Schweres mechanisches Stottern zwischen zwei Stärken.",
                fr: "Saccade mécanique lourde entre deux intensités."
            )
        case .galloping:
            return L10n.t(
                en: "Rhythmic double pulse across the trigger travel.",
                de: "Rhythmischer Doppelpuls über den Triggerweg.",
                fr: "Double impulsion rythmique le long de la course."
            )
        case .rigid:
            return L10n.t(
                en: "Heavy, continuous counter-pressure from the start point.",
                de: "Massiver, durchgehender Gegendruck ab Startpunkt.",
                fr: "Contre-pression massive et continue dès le point de départ."
            )
        case .customZones:
            return L10n.t(
                en: "Freely adjustable strength (0–8) for each of the 10 zones.",
                de: "Frei einstellbare Stärke (0–8) für jede der 10 Zonen.",
                fr: "Force réglable librement (0–8) pour chacune des 10 zones."
            )
        }
    }
}

public struct TriggerConfig: Codable, Equatable, Sendable {
    public var mode: TriggerEffectMode
    /// 0...9 (10 physical zones along trigger travel)
    public var startPosition: Int
    /// 1...9 (must be > startPosition for ranged modes)
    public var endPosition: Int
    /// 1...8 primary strength / force
    public var strength: Int
    /// 1...8 secondary strength (endStrength for slope, snapForce for bow, amplitudeB for machine)
    public var secondaryStrength: Int
    /// 1...255 Hz (typical 5...45 Hz)
    public var frequency: Int
    /// 0...255 (period for machine mode, secondFoot timing for galloping)
    public var period: Int
    /// 10-zone custom strengths (0...8 each)
    public var customZones: [Int]

    public init(
        mode: TriggerEffectMode = .off,
        startPosition: Int = 2,
        endPosition: Int = 6,
        strength: Int = 6,
        secondaryStrength: Int = 4,
        frequency: Int = 20,
        period: Int = 2,
        customZones: [Int] = [0, 0, 2, 3, 4, 5, 6, 7, 8, 8]
    ) {
        self.mode = mode
        self.startPosition = startPosition
        self.endPosition = endPosition
        self.strength = strength
        self.secondaryStrength = secondaryStrength
        self.frequency = frequency
        self.period = period
        self.customZones = customZones.count == 10 ? customZones : Array(repeating: 0, count: 10)
    }

    public static let off = TriggerConfig(mode: .off)

    /// Encodes this trigger configuration into the exact 11-byte DualSense firmware effect block.
    public func encodeBytes() -> [UInt8] {
        var block = [UInt8](repeating: 0, count: 11)

        switch mode {
        case .off:
            block[0] = 0x05

        case .feedback:
            let pos = clamp(startPosition, 0, 9)
            let force = clamp(strength, 0, 8)
            guard force > 0 else {
                block[0] = 0x05
                return block
            }
            var activeZones: UInt16 = 0
            var forceZones: UInt32 = 0
            let encodedForce = UInt32((force - 1) & 0x07)
            for zone in pos..<10 {
                activeZones |= UInt16(1 << zone)
                forceZones |= (encodedForce << (3 * zone))
            }
            block[0] = 0x21
            block[1] = UInt8(activeZones & 0xFF)
            block[2] = UInt8((activeZones >> 8) & 0xFF)
            block[3] = UInt8(forceZones & 0xFF)
            block[4] = UInt8((forceZones >> 8) & 0xFF)
            block[5] = UInt8((forceZones >> 16) & 0xFF)
            block[6] = UInt8((forceZones >> 24) & 0xFF)

        case .slopeFeedback:
            let start = clamp(startPosition, 0, 8)
            let end = clamp(endPosition, start + 1, 9)
            let startStr = clamp(strength, 1, 8)
            let endStr = clamp(secondaryStrength, 1, 8)
            var activeZones: UInt16 = 0
            var forceZones: UInt32 = 0
            let span = Double(end - start)
            for zone in start...end {
                let t = Double(zone - start) / span
                let interp = Int((Double(startStr) + t * Double(endStr - startStr)).rounded())
                let clamped = clamp(interp, 1, 8)
                activeZones |= UInt16(1 << zone)
                forceZones |= (UInt32((clamped - 1) & 0x07) << (3 * zone))
            }
            block[0] = 0x21
            block[1] = UInt8(activeZones & 0xFF)
            block[2] = UInt8((activeZones >> 8) & 0xFF)
            block[3] = UInt8(forceZones & 0xFF)
            block[4] = UInt8((forceZones >> 8) & 0xFF)
            block[5] = UInt8((forceZones >> 16) & 0xFF)
            block[6] = UInt8((forceZones >> 24) & 0xFF)

        case .weapon:
            let start = clamp(startPosition, 2, 7)
            let end = clamp(endPosition, start + 1, 8)
            let force = clamp(strength, 1, 8)
            let zones: UInt16 = (1 << start) | (1 << end)
            block[0] = 0x25
            block[1] = UInt8(zones & 0xFF)
            block[2] = UInt8((zones >> 8) & 0xFF)
            block[3] = UInt8((force - 1) & 0x07)

        case .vibration:
            let pos = clamp(startPosition, 0, 9)
            let amp = clamp(strength, 0, 8)
            let freq = clamp(frequency, 0, 255)
            guard amp > 0, freq > 0 else {
                block[0] = 0x05
                return block
            }
            var activeZones: UInt16 = 0
            var ampZones: UInt32 = 0
            let encodedAmp = UInt32((amp - 1) & 0x07)
            for zone in pos..<10 {
                activeZones |= UInt16(1 << zone)
                ampZones |= (encodedAmp << (3 * zone))
            }
            block[0] = 0x26
            block[1] = UInt8(activeZones & 0xFF)
            block[2] = UInt8((activeZones >> 8) & 0xFF)
            block[3] = UInt8(ampZones & 0xFF)
            block[4] = UInt8((ampZones >> 8) & 0xFF)
            block[5] = UInt8((ampZones >> 16) & 0xFF)
            block[6] = UInt8((ampZones >> 24) & 0xFF)
            block[7] = 0x00
            block[8] = 0x00
            block[9] = UInt8(freq)

        case .bow:
            let start = clamp(startPosition, 0, 7)
            let end = clamp(endPosition, start + 1, 8)
            let force = clamp(strength, 1, 8)
            let snap = clamp(secondaryStrength, 1, 8)
            let zones: UInt16 = (1 << start) | (1 << end)
            let forcePair = UInt8(((force - 1) & 0x07) | (((snap - 1) & 0x07) << 3))
            block[0] = 0x22
            block[1] = UInt8(zones & 0xFF)
            block[2] = UInt8((zones >> 8) & 0xFF)
            block[3] = forcePair

        case .machine:
            let start = clamp(startPosition, 0, 8)
            let end = clamp(endPosition, start + 1, 9)
            let ampA = clamp(strength - 1, 0, 7)
            let ampB = clamp(secondaryStrength - 1, 0, 7)
            let freq = clamp(frequency, 1, 255)
            let per = clamp(period, 0, 255)
            let zones: UInt16 = (1 << start) | (1 << end)
            let pair = UInt8((ampA & 0x07) | ((ampB & 0x07) << 3))
            block[0] = 0x27
            block[1] = UInt8(zones & 0xFF)
            block[2] = UInt8((zones >> 8) & 0xFF)
            block[3] = pair
            block[4] = UInt8(freq)
            block[5] = UInt8(per)

        case .galloping:
            let start = clamp(startPosition, 0, 8)
            let end = clamp(endPosition, start + 1, 9)
            let firstFoot = clamp(strength - 1, 0, 6)
            let secondFoot = clamp(max(secondaryStrength - 1, firstFoot + 1), firstFoot + 1, 7)
            let freq = clamp(frequency, 1, 255)
            let zones: UInt16 = (1 << start) | (1 << end)
            let ratio = UInt8((secondFoot & 0x07) | ((firstFoot & 0x07) << 3))
            block[0] = 0x23
            block[1] = UInt8(zones & 0xFF)
            block[2] = UInt8((zones >> 8) & 0xFF)
            block[3] = ratio
            block[4] = UInt8(freq)

        case .rigid:
            let startByte = UInt8(clamp(startPosition * 28, 0, 255))
            let forceByte = UInt8(clamp(strength * 31 + 7, 0, 255))
            block[0] = 0x01
            block[1] = startByte
            block[2] = forceByte

        case .customZones:
            var activeZones: UInt16 = 0
            var forceZones: UInt32 = 0
            for zone in 0..<10 {
                let val = zone < customZones.count ? clamp(customZones[zone], 0, 8) : 0
                if val > 0 {
                    activeZones |= UInt16(1 << zone)
                    forceZones |= (UInt32((val - 1) & 0x07) << (3 * zone))
                }
            }
            if activeZones == 0 {
                block[0] = 0x05
            } else {
                block[0] = 0x21
                block[1] = UInt8(activeZones & 0xFF)
                block[2] = UInt8((activeZones >> 8) & 0xFF)
                block[3] = UInt8(forceZones & 0xFF)
                block[4] = UInt8((forceZones >> 8) & 0xFF)
                block[5] = UInt8((forceZones >> 16) & 0xFF)
                block[6] = UInt8((forceZones >> 24) & 0xFF)
            }
        }

        return block
    }

    /// Returns a 10-element normalized resistance preview (0.0...1.0) for UI curve visualization.
    public func previewCurve() -> [Double] {
        switch mode {
        case .off:
            return Array(repeating: 0.0, count: 10)
        case .feedback, .rigid:
            let pos = clamp(startPosition, 0, 9)
            let s = Double(clamp(strength, 0, 8)) / 8.0
            return (0..<10).map { $0 >= pos ? s : 0.0 }
        case .slopeFeedback:
            let start = clamp(startPosition, 0, 8)
            let end = clamp(endPosition, start + 1, 9)
            let s1 = Double(clamp(strength, 1, 8)) / 8.0
            let s2 = Double(clamp(secondaryStrength, 1, 8)) / 8.0
            return (0..<10).map { z in
                guard z >= start && z <= end else { return 0.0 }
                let t = Double(z - start) / Double(end - start)
                return s1 + t * (s2 - s1)
            }
        case .weapon:
            let start = clamp(startPosition, 2, 7)
            let end = clamp(endPosition, start + 1, 8)
            let s = Double(clamp(strength, 1, 8)) / 8.0
            return (0..<10).map { z in
                if z >= start && z < end { return s }
                if z == end { return s * 0.25 }
                return 0.0
            }
        case .vibration:
            let pos = clamp(startPosition, 0, 9)
            let s = Double(clamp(strength, 1, 8)) / 8.0
            return (0..<10).map { z in
                guard z >= pos else { return 0.0 }
                return z.isMultiple(of: 2) ? s : s * 0.45
            }
        case .bow:
            let start = clamp(startPosition, 0, 7)
            let end = clamp(endPosition, start + 1, 8)
            let s = Double(clamp(strength, 1, 8)) / 8.0
            let snap = Double(clamp(secondaryStrength, 1, 8)) / 8.0
            return (0..<10).map { z in
                if z >= start && z < end { return s }
                if z == end { return snap }
                return 0.0
            }
        case .machine, .galloping:
            let start = clamp(startPosition, 0, 8)
            let end = clamp(endPosition, start + 1, 9)
            let a = Double(clamp(strength, 1, 8)) / 8.0
            let b = Double(clamp(secondaryStrength, 1, 8)) / 8.0
            return (0..<10).map { z in
                guard z >= start && z <= end else { return 0.0 }
                return z.isMultiple(of: 2) ? a : b
            }
        case .customZones:
            return (0..<10).map { z in
                let v = z < customZones.count ? clamp(customZones[z], 0, 8) : 0
                return Double(v) / 8.0
            }
        }
    }

    /// Valid slider range for `startPosition` in the current `mode`.
    public var validStartPositionRange: ClosedRange<Int> {
        switch mode {
        case .off, .customZones: return 0...9
        case .feedback, .rigid, .vibration: return 0...9
        case .slopeFeedback, .machine, .galloping: return 0...8
        case .weapon: return 2...7
        case .bow: return 0...7
        }
    }

    /// Valid slider range for `endPosition` in the current `mode` (always guaranteed `lowerBound <= upperBound`).
    public var validEndPositionRange: ClosedRange<Int> {
        let clampedStart = clamp(startPosition, validStartPositionRange.lowerBound, validStartPositionRange.upperBound)
        switch mode {
        case .weapon:
            let lower = min(max(clampedStart + 1, 3), 8)
            return lower...8
        case .bow:
            let lower = min(max(clampedStart + 1, 1), 8)
            return lower...8
        default:
            let lower = min(max(clampedStart + 1, 1), 9)
            return lower...9
        }
    }

    /// Valid slider range for `strength` in the current `mode`.
    public var validStrengthRange: ClosedRange<Int> {
        switch mode {
        case .galloping: return 1...7
        default: return 1...8
        }
    }

    /// Valid slider range for `secondaryStrength` in the current `mode` (always guaranteed `lowerBound <= upperBound`).
    public var validSecondaryStrengthRange: ClosedRange<Int> {
        switch mode {
        case .galloping:
            let clampedStrength = clamp(strength, validStrengthRange.lowerBound, validStrengthRange.upperBound)
            let lower = min(max(clampedStrength + 1, 2), 8)
            return lower...8
        default:
            return 1...8
        }
    }

    /// Clamps all mode-dependent parameters into valid ranges so switching modes can never produce invalid slider bounds.
    public mutating func clampParametersForMode() {
        let startRange = validStartPositionRange
        startPosition = clamp(startPosition, startRange.lowerBound, startRange.upperBound)

        let endRange = validEndPositionRange
        endPosition = clamp(endPosition, endRange.lowerBound, endRange.upperBound)

        let strRange = validStrengthRange
        strength = clamp(strength, strRange.lowerBound, strRange.upperBound)

        let secRange = validSecondaryStrengthRange
        secondaryStrength = clamp(secondaryStrength, secRange.lowerBound, secRange.upperBound)

        if customZones.count != 10 {
            var fixed = Array(customZones.prefix(10))
            if fixed.count < 10 {
                fixed.append(contentsOf: repeatElement(0, count: 10 - fixed.count))
            }
            customZones = fixed
        }
    }
}

// MARK: - Output Report Payload

public struct RGBColor: Codable, Equatable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let playstationBlue = RGBColor(red: 0, green: 112, blue: 255)
    public static let red = RGBColor(red: 255, green: 40, blue: 40)
    public static let orange = RGBColor(red: 255, green: 140, blue: 0)
    public static let green = RGBColor(red: 30, green: 220, blue: 90)
    public static let purple = RGBColor(red: 170, green: 60, blue: 255)
    public static let cyan = RGBColor(red: 0, green: 220, blue: 240)
    public static let off = RGBColor(red: 0, green: 0, blue: 0)
}

public struct DualSenseOutputState: Equatable, Sendable {
    public var updateTriggers: Bool
    public var leftTrigger: TriggerConfig
    public var rightTrigger: TriggerConfig
    public var updateLightbar: Bool
    public var lightbar: RGBColor
    public var ledBrightness: UInt8 // 0 = high, 1 = medium, 2 = low
    public var updatePlayerLEDs: Bool
    public var playerLEDMask: UInt8 // 5-bit mask (0x00...0x1F)
    public var updateMicLED: Bool
    public var micLEDMode: UInt8 // 0 = off, 1 = on, 2 = pulse
    /// Legacy DS4-compatible rumble. When `nil`, rumble flags are omitted so USB audio haptics (ch 3&4) stay active!
    public var legacyRumble: (left: UInt8, right: UInt8)?
    /// Sends graceful rumble termination (validFlag0 bit 0 only) so audio haptics can take over cleanly.
    public var releaseRumbleForAudioHaptics: Bool

    public init(
        updateTriggers: Bool = true,
        leftTrigger: TriggerConfig = .off,
        rightTrigger: TriggerConfig = .off,
        updateLightbar: Bool = true,
        lightbar: RGBColor = .playstationBlue,
        ledBrightness: UInt8 = 0,
        updatePlayerLEDs: Bool = true,
        playerLEDMask: UInt8 = 0x04,
        updateMicLED: Bool = false,
        micLEDMode: UInt8 = 0,
        legacyRumble: (left: UInt8, right: UInt8)? = nil,
        releaseRumbleForAudioHaptics: Bool = false
    ) {
        self.updateTriggers = updateTriggers
        self.leftTrigger = leftTrigger
        self.rightTrigger = rightTrigger
        self.updateLightbar = updateLightbar
        self.lightbar = lightbar
        self.ledBrightness = ledBrightness
        self.updatePlayerLEDs = updatePlayerLEDs
        self.playerLEDMask = playerLEDMask
        self.updateMicLED = updateMicLED
        self.micLEDMode = micLEDMode
        self.legacyRumble = legacyRumble
        self.releaseRumbleForAudioHaptics = releaseRumbleForAudioHaptics
    }

    public static func == (lhs: DualSenseOutputState, rhs: DualSenseOutputState) -> Bool {
        lhs.updateTriggers == rhs.updateTriggers &&
        lhs.leftTrigger == rhs.leftTrigger &&
        lhs.rightTrigger == rhs.rightTrigger &&
        lhs.updateLightbar == rhs.updateLightbar &&
        lhs.lightbar == rhs.lightbar &&
        lhs.ledBrightness == rhs.ledBrightness &&
        lhs.updatePlayerLEDs == rhs.updatePlayerLEDs &&
        lhs.playerLEDMask == rhs.playerLEDMask &&
        lhs.updateMicLED == rhs.updateMicLED &&
        lhs.micLEDMode == rhs.micLEDMode &&
        lhs.legacyRumble?.left == rhs.legacyRumble?.left &&
        lhs.legacyRumble?.right == rhs.legacyRumble?.right &&
        lhs.releaseRumbleForAudioHaptics == rhs.releaseRumbleForAudioHaptics
    }
}

public enum DualSenseReportBuilder {

    /// Builds the 47-byte `dualsense_output_report_common` payload (shared by USB 0x02 and BT 0x31).
    public static func buildCommonPayload(state: DualSenseOutputState) -> [UInt8] {
        var common = [UInt8](repeating: 0, count: 47)

        var validFlag0: UInt8 = 0
        var validFlag1: UInt8 = 0
        var validFlag2: UInt8 = 0

        if let rumble = state.legacyRumble {
            validFlag0 |= 0x01 | 0x02
            common[2] = rumble.right
            common[3] = rumble.left
        } else if state.releaseRumbleForAudioHaptics {
            // Bit 0 without Bit 1 gracefully stops legacy rumble so USB ch 3/4 audio haptics work cleanly
            validFlag0 |= 0x01
            common[2] = 0
            common[3] = 0
        }

        if state.updateTriggers {
            validFlag0 |= 0x04 | 0x08 // Right + Left trigger effect enable
            let rightBlock = state.rightTrigger.encodeBytes()
            let leftBlock = state.leftTrigger.encodeBytes()
            for i in 0..<11 {
                common[10 + i] = rightBlock[i] // USB offset 11..21
                common[21 + i] = leftBlock[i]  // USB offset 22..32
            }
        }

        if state.updateMicLED {
            validFlag1 |= 0x01
            common[8] = state.micLEDMode
        }

        if state.updateLightbar {
            validFlag1 |= 0x04
            validFlag2 |= 0x02 // lightbar setup enable
            common[41] = 0x02  // lightbar_setup: immediate control (disable boot pulse)
            common[42] = min(state.ledBrightness, 2)
            common[44] = state.lightbar.red   // USB offset 45
            common[45] = state.lightbar.green // USB offset 46
            common[46] = state.lightbar.blue  // USB offset 47
        }

        if state.updatePlayerLEDs {
            validFlag1 |= 0x10
            common[43] = (state.playerLEDMask & 0x1F) | 0x20 // immediate update bit
        }

        common[0] = validFlag0
        common[1] = validFlag1
        common[38] = validFlag2

        return common
    }

    /// Builds the exact 48-byte USB HID Output Report (Report ID 0x02).
    public static func buildUSBReport(state: DualSenseOutputState) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: DualSenseHardware.usbOutputReportLength)
        report[0] = DualSenseHardware.usbOutputReportID
        let common = buildCommonPayload(state: state)
        for i in 0..<common.count {
            report[1 + i] = common[i]
        }
        return report
    }

    /// Builds the exact 78-byte Bluetooth HID Output Report (Report ID 0x31) with IEEE CRC-32.
    public static func buildBluetoothReport(state: DualSenseOutputState, sequence: UInt8 = 0) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: DualSenseHardware.btOutputReportLength)
        report[0] = DualSenseHardware.btOutputReportID
        report[1] = ((sequence & 0x0F) << 4) | 0x02 // BT tag: common output report present
        let common = buildCommonPayload(state: state)
        for i in 0..<common.count {
            report[2 + i] = common[i]
        }
        // Sony BT HID CRC-32 seed prefix 0xA2 + report[0..<74]
        var crcInput = [UInt8]()
        crcInput.reserveCapacity(75)
        crcInput.append(0xA2)
        crcInput.append(contentsOf: report[0..<74])
        let crc = crc32IEEE(crcInput)
        report[74] = UInt8(crc & 0xFF)
        report[75] = UInt8((crc >> 8) & 0xFF)
        report[76] = UInt8((crc >> 16) & 0xFF)
        report[77] = UInt8((crc >> 24) & 0xFF)
        return report
    }

    public static func crc32IEEE(_ bytes: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in bytes {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                if (crc & 1) != 0 {
                    crc = (crc >> 1) ^ 0xEDB88320
                } else {
                    crc >>= 1
                }
            }
        }
        return ~crc
    }
}

// MARK: - Input Telemetry Parser

public struct DualSenseTelemetry: Equatable, Sendable {
    public var leftTriggerValue: UInt8 = 0   // 0...255
    public var rightTriggerValue: UInt8 = 0  // 0...255
    public var batteryPercent: Int = 0       // 0...100
    public var isCharging: Bool = false
    public var isFull: Bool = false
    /// PS button straight from the HID report (macOS' game overlay can't swallow it here).
    public var psPressed: Bool = false
    /// Microphone / mute button.
    public var mutePressed: Bool = false

    public init(
        leftTriggerValue: UInt8 = 0,
        rightTriggerValue: UInt8 = 0,
        batteryPercent: Int = 0,
        isCharging: Bool = false,
        isFull: Bool = false,
        psPressed: Bool = false,
        mutePressed: Bool = false
    ) {
        self.leftTriggerValue = leftTriggerValue
        self.rightTriggerValue = rightTriggerValue
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.isFull = isFull
        self.psPressed = psPressed
        self.mutePressed = mutePressed
    }

    /// Parses USB Input Report (0x01, >= 54 bytes) or Extended Bluetooth Input Report (0x31, >= 55 bytes).
    public static func parse(report: [UInt8], transport: ConnectionTransport) -> DualSenseTelemetry? {
        guard !report.isEmpty else { return nil }
        let reportID = report[0]

        let offset: Int
        if reportID == 0x01 && report.count >= 54 {
            offset = 0 // USB report: L2 at [5], R2 at [6], battery at [53]
        } else if reportID == 0x31 && report.count >= 55 {
            offset = 1 // BT extended report has 1 extra header byte before common input data
        } else if reportID == 0x01 && transport == .bluetooth && report.count >= 10 {
            // Simple BT input report 0x01 (no battery info, triggers at [8], [9])
            return DualSenseTelemetry(
                leftTriggerValue: report[8],
                rightTriggerValue: report[9],
                batteryPercent: 0,
                isCharging: false,
                isFull: false
            )
        } else {
            return nil
        }

        let l2 = report[5 + offset]
        let r2 = report[6 + offset]
        let batteryByte = report[53 + offset]
        let rawLevel = Int(batteryByte & 0x0F)
        let status = (batteryByte >> 4) & 0x0F
        let charging = (status == 0x01)
        let full = (status == 0x02)
        let percent = full ? 100 : min(rawLevel * 10 + 5, 100)

        return DualSenseTelemetry(
            leftTriggerValue: l2,
            rightTriggerValue: r2,
            batteryPercent: percent,
            isCharging: charging,
            isFull: full,
            // Common input layout: [8] d-pad/face, [9] shoulders/sticks, [10] bit0 PS, bit1 touchpad, bit2 mute
            psPressed: (report[10 + offset] & 0x01) != 0,
            mutePressed: (report[10 + offset] & 0x04) != 0
        )
    }
}

/// Decides when incoming HID telemetry should be emitted:
/// - Digital button transitions (`psPressed`, `mutePressed`) ALWAYS pass through immediately so fast taps are never lost.
/// - Analog-only / battery updates are throttled (default ~30 Hz) to keep UI/CPU load tiny.
public struct DualSenseTelemetryFilter: Sendable {
    public let minAnalogInterval: TimeInterval
    public private(set) var lastEmitted: DualSenseTelemetry?
    private var lastAnalogEmitTime: TimeInterval = -.infinity

    public init(minAnalogInterval: TimeInterval = 0.033) {
        self.minAnalogInterval = minAnalogInterval
    }

    public mutating func shouldEmit(_ telemetry: DualSenseTelemetry, now: TimeInterval) -> Bool {
        guard let prev = lastEmitted else {
            lastEmitted = telemetry
            lastAnalogEmitTime = now
            return true
        }
        guard telemetry != prev else { return false }

        let buttonChanged = telemetry.psPressed != prev.psPressed || telemetry.mutePressed != prev.mutePressed
        if buttonChanged {
            lastEmitted = telemetry
            return true
        }

        guard now - lastAnalogEmitTime >= minAnalogInterval else { return false }
        lastEmitted = telemetry
        lastAnalogEmitTime = now
        return true
    }

    public mutating func reset() {
        lastEmitted = nil
        lastAnalogEmitTime = -.infinity
    }
}

@inline(__always)
private func clamp(_ value: Int, _ minVal: Int, _ maxVal: Int) -> Int {
    min(max(value, minVal), maxVal)
}
