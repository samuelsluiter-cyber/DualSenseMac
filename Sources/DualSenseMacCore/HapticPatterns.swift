import Foundation

// MARK: - Haptic Step & Pattern

/// A single impulse in a haptic rumble sequence.
public struct HapticStep: Equatable, Hashable, Codable, Sendable {
    /// Low-frequency / heavy motor intensity (0...255).
    public var left: UInt8
    /// High-frequency / sharp motor intensity (0...255).
    public var right: UInt8
    /// Active rumble duration in milliseconds.
    public var durationMS: Int
    /// Silence pause after this impulse before the next step, in milliseconds.
    public var pauseMS: Int

    public init(left: UInt8, right: UInt8, durationMS: Int, pauseMS: Int = 0) {
        self.left = left
        self.right = right
        self.durationMS = max(0, durationMS)
        self.pauseMS = max(0, pauseMS)
    }

    /// Scales a motor intensity byte by a clamped global factor and clamps the result to `0...255`.
    public static func scaleIntensity(_ value: UInt8, by factor: Double) -> UInt8 {
        let clampedFactor = HapticPattern.clampIntensity(factor)
        let scaled = (Double(value) * clampedFactor).rounded()
        return UInt8(min(255, max(0, Int(scaled))))
    }

    /// Returns a copy of this step with left/right motor intensities scaled by `factor` (clamped to `0.3...1.5` and `0...255`).
    public func scaled(by factor: Double) -> HapticStep {
        HapticStep(
            left: Self.scaleIntensity(left, by: factor),
            right: Self.scaleIntensity(right, by: factor),
            durationMS: durationMS,
            pauseMS: pauseMS
        )
    }
}

/// Predefined haptic rumble patterns for Mac control feedback.
public enum HapticPattern: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case tick
    case click
    case confirm
    case tab
    case modeSwitch
    case error
    case voiceStart
    case voiceStop
    case macroDone
    case edge
    case lowBattery

    public var id: String { rawValue }

    /// Supported global intensity scaling range (30 % … 150 %).
    public static let intensityRange: ClosedRange<Double> = 0.3...1.5
    public static let defaultIntensity: Double = 1.0

    /// Clamps a user intensity factor safely to `0.3...1.5` (non-finite values fall back to `1.0`).
    public static func clampIntensity(_ value: Double) -> Double {
        guard value.isFinite else { return defaultIntensity }
        return min(max(value, intensityRange.lowerBound), intensityRange.upperBound)
    }

    public var displayName: String {
        switch self {
        case .tick: return L10n.t(en: "Tick", de: "Tick", fr: "Tic")
        case .click: return L10n.t(en: "Click", de: "Klick", fr: "Clic")
        case .confirm: return L10n.t(en: "Confirm (Enter)", de: "Bestätigen (Enter)", fr: "Confirmer (Entrée)")
        case .tab: return L10n.t(en: "Tab", de: "Tab", fr: "Tabulation")
        case .modeSwitch: return L10n.t(en: "Mode Switch", de: "Moduswechsel", fr: "Changement de mode")
        case .error: return L10n.t(en: "Error", de: "Fehler", fr: "Erreur")
        case .voiceStart: return L10n.t(en: "Voice Input Start", de: "Spracheingabe Start", fr: "Début dictée vocale")
        case .voiceStop: return L10n.t(en: "Voice Input Stop", de: "Spracheingabe Stopp", fr: "Fin dictée vocale")
        case .macroDone: return L10n.t(en: "Macro Finished", de: "Makro fertig", fr: "Macro terminée")
        case .edge: return L10n.t(en: "Screen Edge", de: "Bildschirmrand", fr: "Bord de l'écran")
        case .lowBattery: return L10n.t(en: "Low Battery", de: "Akku schwach", fr: "Batterie faible")
        }
    }

    public var subtitle: String {
        switch self {
        case .tick:
            return L10n.t(
                en: "Very light — navigation & radial segment changes",
                de: "Sehr leicht – Navigation & Radial-Segmentwechsel",
                fr: "Très léger — navigation et changement de segment radial"
            )
        case .click:
            return L10n.t(
                en: "Short — clicks, shortcuts & executing actions",
                de: "Kurz – Klicks, Shortcuts & Ausführen",
                fr: "Court — clics, raccourcis et exécution"
            )
        case .confirm:
            return L10n.t(
                en: "Two strong pulses — Enter & L2+R2",
                de: "Zwei kräftige Stöße – Enter & L2+R2",
                fr: "Deux fortes impulsions — Entrée et L2+R2"
            )
        case .tab:
            return L10n.t(
                en: "Strong right-weighted pulse — Tab & L1+R1",
                de: "Kräftig rechts-betont – Tab & L1+R1",
                fr: "Impulsion forte à droite — Tab et L1+R1"
            )
        case .modeSwitch:
            return L10n.t(
                en: "Rising in 3 steps — Desktop ⇄ Game",
                de: "Aufsteigend in 3 Stufen – Desktop ⇄ Spiel",
                fr: "Croissant en 3 paliers — Bureau ⇄ Jeu"
            )
        case .error:
            return L10n.t(
                en: "Two long deep pulses left — errors & not understood",
                de: "Zweimal lang-tief links – Fehler & nichts verstanden",
                fr: "Deux longues impulsions graves à gauche — erreurs et incompréhension"
            )
        case .voiceStart:
            return L10n.t(
                en: "Short rising pulse — recording starts",
                de: "Kurz ansteigend – Aufnahme startet",
                fr: "Courte montée — début de l'enregistrement"
            )
        case .voiceStop:
            return L10n.t(
                en: "Short falling pulse — recording stops",
                de: "Kurz abfallend – Aufnahme stoppt",
                fr: "Courte descente — fin de l'enregistrement"
            )
        case .macroDone:
            return L10n.t(
                en: "Double tick — macro completed",
                de: "Doppel-Tick – Makro abgeschlossen",
                fr: "Double tic — macro terminée"
            )
        case .edge:
            return L10n.t(
                en: "Very subtle — cursor hits screen edge",
                de: "Ganz leicht – Cursor erreicht Bildschirmrand",
                fr: "Très subtil — le curseur atteint le bord de l'écran"
            )
        case .lowBattery:
            return L10n.t(
                en: "Three slow pulses — battery below 15%",
                de: "Drei langsame Pulse – Akkustand unter 15 %",
                fr: "Trois impulsions lentes — batterie sous 15 %"
            )
        }
    }

    public var symbolName: String {
        switch self {
        case .tick: return "dot.radiowaves.right"
        case .click: return "cursorarrow.click"
        case .confirm: return "return"
        case .tab: return "arrow.right.to.line.compact"
        case .modeSwitch: return "gamecontroller.fill"
        case .error: return "exclamationmark.triangle.fill"
        case .voiceStart: return "mic.fill"
        case .voiceStop: return "mic.slash.fill"
        case .macroDone: return "wand.and.stars"
        case .edge: return "rectangle.inset.filled"
        case .lowBattery: return "battery.25percent"
        }
    }

    /// Unscaled sequence of impulses at intensity `1.0`.
    public var steps: [HapticStep] {
        switch self {
        case .tick:
            return [
                HapticStep(left: 0, right: 65, durationMS: 20, pauseMS: 0)
            ]
        case .click:
            return [
                HapticStep(left: 55, right: 130, durationMS: 32, pauseMS: 0)
            ]
        case .confirm:
            return [
                HapticStep(left: 220, right: 220, durationMS: 45, pauseMS: 50),
                HapticStep(left: 220, right: 220, durationMS: 45, pauseMS: 0)
            ]
        case .tab:
            return [
                HapticStep(left: 120, right: 230, durationMS: 55, pauseMS: 0)
            ]
        case .modeSwitch:
            return [
                HapticStep(left: 60, right: 90, durationMS: 40, pauseMS: 35),
                HapticStep(left: 120, right: 155, durationMS: 45, pauseMS: 35),
                HapticStep(left: 195, right: 220, durationMS: 65, pauseMS: 0)
            ]
        case .error:
            return [
                HapticStep(left: 210, right: 35, durationMS: 130, pauseMS: 80),
                HapticStep(left: 220, right: 35, durationMS: 150, pauseMS: 0)
            ]
        case .voiceStart:
            return [
                HapticStep(left: 55, right: 110, durationMS: 35, pauseMS: 30),
                HapticStep(left: 120, right: 190, durationMS: 50, pauseMS: 0)
            ]
        case .voiceStop:
            return [
                HapticStep(left: 120, right: 185, durationMS: 45, pauseMS: 30),
                HapticStep(left: 45, right: 95, durationMS: 35, pauseMS: 0)
            ]
        case .macroDone:
            return [
                HapticStep(left: 60, right: 150, durationMS: 30, pauseMS: 45),
                HapticStep(left: 80, right: 175, durationMS: 35, pauseMS: 0)
            ]
        case .edge:
            return [
                HapticStep(left: 0, right: 45, durationMS: 16, pauseMS: 0)
            ]
        case .lowBattery:
            return [
                HapticStep(left: 165, right: 65, durationMS: 120, pauseMS: 140),
                HapticStep(left: 165, right: 65, durationMS: 120, pauseMS: 140),
                HapticStep(left: 185, right: 75, durationMS: 140, pauseMS: 0)
            ]
        }
    }

    /// Returns the pattern's steps scaled by `intensity` (clamped to `0.3...1.5` and `0...255`).
    public func scaledSteps(intensity: Double) -> [HapticStep] {
        let factor = Self.clampIntensity(intensity)
        return steps.map { $0.scaled(by: factor) }
    }

    /// Total duration of all active impulses and inter-step pauses in milliseconds.
    public var totalDurationMS: Int {
        guard !steps.isEmpty else { return 0 }
        var total = 0
        for (index, step) in steps.enumerated() {
            total += step.durationMS
            if index < steps.count - 1 {
                total += step.pauseMS
            }
        }
        return total
    }
}

// MARK: - HID Rumble Timeline

/// A timed HID output action produced by `HapticTimelineBuilder`.
public struct HapticRumbleEvent: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case rumble(left: UInt8, right: UInt8)
        case releaseForAudioHaptics
    }

    public let offsetMS: Int
    public let action: Action

    public init(offsetMS: Int, action: Action) {
        self.offsetMS = offsetMS
        self.action = action
    }
}

/// Converts a `[HapticStep]` sequence into an ordered HID report schedule that always finishes
/// with `.releaseForAudioHaptics` so USB audio haptics (channels 3 & 4) are never left blocked.
public enum HapticTimelineBuilder {
    public static func buildHIDTimeline(for steps: [HapticStep]) -> [HapticRumbleEvent] {
        guard !steps.isEmpty else { return [] }
        var events: [HapticRumbleEvent] = []
        events.reserveCapacity(steps.count * 2 + 1)
        var offset = 0

        for (index, step) in steps.enumerated() {
            let dur = max(0, step.durationMS)
            let pause = max(0, step.pauseMS)
            let isLast = index == steps.count - 1

            if dur > 0 {
                events.append(HapticRumbleEvent(offsetMS: offset, action: .rumble(left: step.left, right: step.right)))
                offset += dur
            }
            if !isLast && pause > 0 {
                events.append(HapticRumbleEvent(offsetMS: offset, action: .rumble(left: 0, right: 0)))
                offset += pause
            }
        }

        events.append(HapticRumbleEvent(offsetMS: offset, action: .releaseForAudioHaptics))
        return events
    }
}

// MARK: - Screen Edge Contact Tracker

/// Bitmask of screen edges touched when clamping cursor movement to active displays.
public struct ScreenEdges: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let left   = ScreenEdges(rawValue: 1 << 0)
    public static let right  = ScreenEdges(rawValue: 1 << 1)
    public static let top    = ScreenEdges(rawValue: 1 << 2)
    public static let bottom = ScreenEdges(rawValue: 1 << 3)
}

/// Fires `.edge` haptic once per fresh display-edge contact with a cooldown (default 400 ms).
public struct CursorEdgeHapticTracker: Equatable, Sendable {
    public static let defaultCooldown: TimeInterval = 0.4

    public let cooldown: TimeInterval
    public private(set) var activeEdges: ScreenEdges = []
    public private(set) var lastTriggeredAt: TimeInterval = -.infinity

    public init(cooldown: TimeInterval = defaultCooldown) {
        self.cooldown = max(0, cooldown)
    }

    /// Updates contact state for a cursor move step. Returns `true` if an `.edge` tick should play.
    public mutating func recordMove(
        dx: Double,
        dy: Double,
        clampedEdges: ScreenEdges,
        now: TimeInterval
    ) -> Bool {
        if dx != 0 {
            if !clampedEdges.contains(.left) { activeEdges.remove(.left) }
            if !clampedEdges.contains(.right) { activeEdges.remove(.right) }
        }
        if dy != 0 {
            if !clampedEdges.contains(.top) { activeEdges.remove(.top) }
            if !clampedEdges.contains(.bottom) { activeEdges.remove(.bottom) }
        }

        let newlyContacted = clampedEdges.subtracting(activeEdges)
        activeEdges.formUnion(clampedEdges)

        guard !newlyContacted.isEmpty else { return false }
        guard now - lastTriggeredAt >= cooldown else { return false }
        lastTriggeredAt = now
        return true
    }

    public mutating func reset() {
        activeEdges = []
    }
}

// MARK: - Low Battery Alert Tracker

/// Triggers a one-shot `.lowBattery` alert when battery is available and `< 15 %` (while not charging).
public struct LowBatteryHapticTracker: Equatable, Sendable {
    public static let thresholdPercent = 15
    /// Hysteresis level to re-arm the alert after charging back up.
    public static let resetPercent = 20

    public private(set) var hasAlerted: Bool = false

    public init() {}

    /// Evaluates an updated battery reading.
    /// - Parameters:
    ///   - batteryPercent: Current battery percentage (`nil` or `<= 0` means unavailable).
    ///   - isCharging: Whether the controller is currently charging.
    ///   - allowAlert: Set to `false` when UI haptics are suppressed (e.g. game mode or passthrough).
    /// - Returns: `true` exactly once when `.lowBattery` should play.
    public mutating func update(
        batteryPercent: Int?,
        isCharging: Bool,
        allowAlert: Bool = true
    ) -> Bool {
        guard let percent = batteryPercent, percent > 0 else {
            return false
        }
        if percent >= Self.resetPercent {
            hasAlerted = false
            return false
        }
        if isCharging {
            return false
        }
        guard percent < Self.thresholdPercent else {
            return false
        }
        guard allowAlert, !hasAlerted else {
            return false
        }
        hasAlerted = true
        return true
    }

    /// Resets alert state (call when the controller disconnects so reconnecting low alerts once again).
    public mutating func reset() {
        hasAlerted = false
    }
}
