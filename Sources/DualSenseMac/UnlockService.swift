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
    private var unlockTask: Task<Void, Never>?
    private var lastWake: TimeInterval = 0
    private var wakeAssertionID: IOPMAssertionID = 0
    private var observers: [NSObjectProtocol] = []
    var onStateChange: ((Bool) -> Void)?

    init() {
        let center = DistributedNotificationCenter.default()
        observers.append(center.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setLocked(true) }
        })
        observers.append(center.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setLocked(false) }
        })
        isScreenLocked = Self.sessionReportsLocked()
    }

    func stop() {
        unlockTask?.cancel()
        unlockTask = nil
        unlocking = false
        let center = DistributedNotificationCenter.default()
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
    }

    /// Reconciles cached lock state with the WindowServer in case a distributed notification was missed after sleep/wake.
    func syncWithSession() {
        let actual = Self.sessionReportsLocked()
        if actual != isScreenLocked {
            setLocked(actual)
        }
    }

    private func setLocked(_ locked: Bool) {
        let changed = locked != isScreenLocked
        isScreenLocked = locked
        recent.removeAll()
        if !locked {
            unlockTask?.cancel()
            unlockTask = nil
            unlocking = false
        }
        if changed {
            onStateChange?(locked)
        }
    }

    /// Ground truth from the window server – used as a safety check right before typing.
    static func sessionReportsLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (dict["CGSSessionScreenIsLocked"] as? Bool) == true
            || (dict["CGSSessionScreenIsLocked"] as? Int) == 1
    }

    /// Wakes the display (like touching the keyboard), reusing the assertion ID per IOKit guidance.
    func wakeDisplay() {
        IOPMAssertionDeclareUserActivity("DualSenseMac Controller" as CFString, kIOPMUserActiveLocal, &wakeAssertionID)
    }

    /// Feed button presses while locked. Returns true when an unlock was started.
    func handle(pressed: Set<ControllerButton>, settings: DesktopControlSettings, synth: InputSynthesizer, haptic: @escaping (Bool) -> Void) -> Bool {
        guard isScreenLocked, !pressed.isEmpty else { return false }
        let now = ProcessInfo.processInfo.systemUptime

        // Any button wakes the screen so you can see the lock screen.
        if now - lastWake > 2 {
            lastWake = now
            wakeDisplay()
        }

        guard settings.unlockEnabled, !unlocking else { return false }

        // Presses with a gap > 2 s start a fresh attempt.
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
        unlockTask?.cancel()
        unlocking = true
        haptic(false)
        unlockTask = Task { @MainActor [weak self] in
            guard let self else { return }
            self.wakeDisplay()
            try? await Task.sleep(for: .milliseconds(900))
            // Safety: re-verify before starting AND before every character + Return so Touch ID / Watch unlock
            // mid-typing can never leak the password into an open app.
            guard !Task.isCancelled, self.isScreenLocked, Self.sessionReportsLocked() else {
                if !Task.isCancelled { self.unlocking = false }
                return
            }
            for character in password {
                guard !Task.isCancelled, self.isScreenLocked, Self.sessionReportsLocked() else {
                    if !Task.isCancelled { self.unlocking = false }
                    return
                }
                synth.type(text: String(character))
                try? await Task.sleep(for: .milliseconds(18))
            }
            guard !Task.isCancelled, self.isScreenLocked, Self.sessionReportsLocked() else {
                if !Task.isCancelled { self.unlocking = false }
                return
            }
            synth.press(KeyCodes.returnKey)
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self.unlocking = false
            self.unlockTask = nil
            if self.isScreenLocked && Self.sessionReportsLocked() { haptic(true) } // still locked → signal failure
        }
        return true
    }
}
