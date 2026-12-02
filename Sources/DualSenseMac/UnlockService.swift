import Foundation
import AppKit
import Security
import IOKit.pwr_mgt
import CoreGraphics
import DualSenseMacCore

/// Stores the login password in the macOS Keychain (never on disk in plain text).
enum UnlockKeychain {
    private static let service = "de.samuelsluiter.DualSenseMac.unlock"
    private static let account = "mac-login"

    static var hasPassword: Bool { load() != nil }

    static func save(_ password: String) -> Bool {
        delete()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(password.utf8)
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func delete() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        return SecItemDelete(query as CFDictionary) == errSecSuccess
    }
}

/// Watches the lock screen and unlocks the Mac when the secret controller sequence is entered.
@MainActor
final class UnlockService {
    private(set) var isScreenLocked = false
    private var recent: [(button: ControllerButton, time: TimeInterval)] = []
    private var unlocking = false
    private var lastWake: TimeInterval = 0
    var onStateChange: ((Bool) -> Void)?

    init() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.setLocked(true) }
        }
        center.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.setLocked(false) }
        }
        isScreenLocked = Self.sessionReportsLocked()
    }

    private func setLocked(_ locked: Bool) {
        isScreenLocked = locked
        recent.removeAll()
        if !locked { unlocking = false }
        onStateChange?(locked)
    }

    /// Ground truth from the window server – used as a safety check right before typing.
    static func sessionReportsLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (dict["CGSSessionScreenIsLocked"] as? Bool) == true
            || (dict["CGSSessionScreenIsLocked"] as? Int) == 1
    }

    /// Wakes the display (like touching the keyboard).
    static func wakeDisplay() {
        var assertionID: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("DualSenseMac Controller" as CFString, kIOPMUserActiveLocal, &assertionID)
    }

    /// Feed button presses while locked. Returns true when an unlock was started.
    func handle(pressed: Set<ControllerButton>, settings: DesktopControlSettings, synth: InputSynthesizer, haptic: @escaping (Bool) -> Void) -> Bool {
        guard isScreenLocked, !pressed.isEmpty else { return false }
        let now = ProcessInfo.processInfo.systemUptime

        // Any button wakes the screen so you can see the lock screen.
        if now - lastWake > 2 {
            lastWake = now
            Self.wakeDisplay()
        }

        guard settings.unlockEnabled, !unlocking else { return false }

        // Presses older than 3 s or with a gap > 2 s start a fresh attempt.
        if let last = recent.last, now - last.time > 2 { recent.removeAll() }
        for button in ControllerButton.allCases where pressed.contains(button) {
            recent.append((button, now))
        }
        if recent.count > 16 { recent.removeFirst(recent.count - 16) }

        guard UnlockSequenceMatcher.matches(recent: recent.map(\.button), sequence: settings.unlockSequence) else {
            return false
        }
        recent.removeAll()
        guard let password = UnlockKeychain.load(), !password.isEmpty else {
            haptic(true)
            return false
        }
        unlocking = true
        haptic(false)
        Task { @MainActor [weak self] in
            Self.wakeDisplay()
            try? await Task.sleep(for: .milliseconds(900))
            // Safety: only ever type the password into the real lock screen.
            guard Self.sessionReportsLocked() else {
                self?.unlocking = false
                return
            }
            for character in password {
                synth.type(text: String(character))
                try? await Task.sleep(for: .milliseconds(18))
            }
            synth.press(KeyCodes.returnKey)
            try? await Task.sleep(for: .seconds(3))
            self?.unlocking = false
            if Self.sessionReportsLocked() { haptic(true) } // still locked → signal failure
        }
        return true
    }
}
