import Foundation
import Observation
import Synchronization

// MARK: - Language Models

/// Concrete UI languages supported by DualSenseMac.
public enum ResolvedLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case en
    case de
    case fr

    public var id: String { rawValue }

    /// Language name in its own language (always recognizable regardless of active UI language).
    public var nativeName: String {
        switch self {
        case .en: return "English"
        case .de: return "Deutsch"
        case .fr: return "Français"
        }
    }

    /// Resolves a list of BCP-47 preferred language identifiers (such as `Locale.preferredLanguages`)
    /// to the best matching supported language, falling back to English.
    public static func from(preferredLanguages: [String]) -> ResolvedLanguage {
        for raw in preferredLanguages {
            let prefix = raw
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .split(whereSeparator: { $0 == "-" || $0 == "_" })
                .first
                .map(String.init) ?? ""
            switch prefix {
            case "de": return .de
            case "fr": return .fr
            case "en": return .en
            default: continue
            }
        }
        return .en
    }
}

/// User-selectable app language setting (auto-detect system language or pin a specific language).
public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case en
    case de
    case fr

    public var id: String { rawValue }

    public var resolved: ResolvedLanguage {
        switch self {
        case .system:
            return ResolvedLanguage.from(preferredLanguages: Locale.preferredLanguages)
        case .en:
            return .en
        case .de:
            return .de
        case .fr:
            return .fr
        }
    }

    public var displayName: String {
        switch self {
        case .system:
            let detected = resolved.nativeName
            return L10n.t(
                en: "System (\(detected))",
                de: "System (\(detected))",
                fr: "Système (\(detected))"
            )
        case .en:
            return ResolvedLanguage.en.nativeName
        case .de:
            return ResolvedLanguage.de.nativeName
        case .fr:
            return ResolvedLanguage.fr.nativeName
        }
    }
}

// MARK: - Observable Store

/// Thread-safe, SwiftUI-observable language store persisted in `UserDefaults`.
public final class AppLocalization: Observable, @unchecked Sendable {
    public static let shared = AppLocalization()
    public static let defaultsKey = "appLanguage"

    private let registrar = ObservationRegistrar()
    private let state: Mutex<AppLanguage>

    public init(initial: AppLanguage? = nil) {
        let initialValue = initial ?? Self.loadStoredSelection()
        self.state = Mutex(initialValue)
    }

    private static func loadStoredSelection() -> AppLanguage {
        guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
              let parsed = AppLanguage(rawValue: raw) else {
            return .system
        }
        return parsed
    }

    public var selection: AppLanguage {
        get {
            registrar.access(self, keyPath: \.selection)
            return state.withLock { $0 }
        }
        set {
            registrar.withMutation(of: self, keyPath: \.selection) {
                state.withLock { $0 = newValue }
                UserDefaults.standard.set(newValue.rawValue, forKey: Self.defaultsKey)
            }
        }
    }

    public var resolved: ResolvedLanguage {
        selection.resolved
    }
}

// MARK: - Lookup Helper

/// Lightweight compile-time-checked inline localization helper with live SwiftUI observation
/// and `@TaskLocal` isolation for parallel unit tests.
public enum L10n {
    @TaskLocal public static var overrideLanguage: ResolvedLanguage?

    public static var current: ResolvedLanguage {
        if let override = overrideLanguage {
            return override
        }
        return AppLocalization.shared.resolved
    }

    /// Returns the localized string for the currently active language.
    /// Uses `@autoclosure` so only the active language's string interpolation is evaluated.
    @inlinable
    public static func t(
        en: @autoclosure () -> String,
        de: @autoclosure () -> String,
        fr: @autoclosure () -> String
    ) -> String {
        switch current {
        case .en: return en()
        case .de: return de()
        case .fr: return fr()
        }
    }

    /// Runs `operation` with a task-local language override (ideal for parallel unit tests).
    public static func withLanguage<T>(_ language: ResolvedLanguage, operation: () throws -> T) rethrows -> T {
        try $overrideLanguage.withValue(language, operation: operation)
    }
}
