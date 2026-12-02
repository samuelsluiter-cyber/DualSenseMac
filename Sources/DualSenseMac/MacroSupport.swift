import Foundation
import AppKit
import DualSenseMacCore

/// Finds installed apps by spoken name („spotify“, „visual studio code“, „rechner“).
@MainActor
enum AppFinder {
    private static var cache: [(key: String, url: URL)] = []
    private static var cacheTime: Date = .distantPast

    static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
            .filter { $0.isLetter || $0.isNumber }
    }

    private static func apps() -> [(key: String, url: URL)] {
        if Date().timeIntervalSince(cacheTime) < 300, !cache.isEmpty { return cache }
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                    "\(home)/Applications", "\(home)/Applications/Chrome Apps.localized"]
        var result: [(String, URL)] = []
        for dir in dirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let url = URL(fileURLWithPath: dir).appendingPathComponent(item)
                let file = url.deletingPathExtension().lastPathComponent
                result.append((normalize(file), url))
                // Localized display name too („Rechner“ for Calculator.app)
                let display = fm.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
                if normalize(display) != normalize(file) { result.append((normalize(display), url)) }
            }
        }
        cache = result
        cacheTime = Date()
        return result
    }

    static func find(_ spoken: String) -> URL? {
        let q = normalize(spoken)
        guard q.count >= 2 else { return nil }
        let all = apps()
        if let hit = all.first(where: { $0.key == q }) { return hit.url }
        if let hit = all.filter({ $0.key.hasPrefix(q) }).min(by: { $0.key.count < $1.key.count }) { return hit.url }
        if q.count >= 4, let hit = all.filter({ $0.key.contains(q) }).min(by: { $0.key.count < $1.key.count }) { return hit.url }
        return nil
    }
}

/// Records keyboard input (incl. the controller's own synthesized shortcuts) and app switches into macro steps.
@MainActor
final class MacroRecorder {
    private(set) var isRecording = false
    private(set) var steps: [MacroStep] = []
    private var monitor: Any?
    private var appObserver: NSObjectProtocol?
    private var lastEventTime: TimeInterval = 0
    var onChange: (() -> Void)?

    /// Keys that are recorded as key presses even without modifiers.
    private static let specialKeys: Set<UInt16> = [36, 76, 48, 51, 117, 53, 123, 124, 125, 126, 115, 119, 116, 121,
                                                   122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    func start() {
        guard !isRecording else { return }
        steps = []
        isRecording = true
        lastEventTime = 0
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown], handler: Self.makeHandler(for: self))
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let path = app?.bundleURL?.path
            let isSelf = app?.bundleIdentifier == Bundle.main.bundleIdentifier
            Task { @MainActor in
                guard let self, self.isRecording, !isSelf, let path else { return }
                self.addDelayIfNeeded()
                self.steps.append(.action(.openApp(path: path)))
                self.steps.append(.delay(milliseconds: 700))
                self.lastEventTime = ProcessInfo.processInfo.systemUptime
                self.onChange?()
            }
        }
    }

    @discardableResult
    func stop() -> [MacroStep] {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver) }
        monitor = nil
        appObserver = nil
        isRecording = false
        // Trailing pauses are useless
        while case .delay = steps.last { steps.removeLast() }
        return steps
    }

    /// Built outside the main actor so the monitor block carries no actor isolation; values are hopped over.
    nonisolated private static func makeHandler(for recorder: MacroRecorder) -> (NSEvent) -> Void {
        { [weak recorder] event in
            let code = event.keyCode
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue
            let chars = event.characters ?? ""
            let isRepeat = event.isARepeat
            Task { @MainActor in
                recorder?.handle(keyCode: code, flagsRaw: flags, characters: chars, isRepeat: isRepeat)
            }
        }
    }

    private func addDelayIfNeeded() {
        let now = ProcessInfo.processInfo.systemUptime
        if lastEventTime > 0 {
            let gap = now - lastEventTime
            if gap > 0.8 {
                let ms = Int((min(gap, 5) * 10).rounded()) * 100
                steps.append(.delay(milliseconds: ms))
            }
        }
    }

    private func handle(keyCode: UInt16, flagsRaw: UInt, characters: String, isRepeat: Bool) {
        guard isRecording else { return }
        let flags = NSEvent.ModifierFlags(rawValue: flagsRaw)
        let cmd = flags.contains(.command), ctrl = flags.contains(.control)
        // ⌘⇥ is the app switcher – the resulting app activation is recorded instead
        if cmd && keyCode == 48 { return }
        addDelayIfNeeded()
        lastEventTime = ProcessInfo.processInfo.systemUptime

        let printable = !characters.isEmpty && characters.unicodeScalars.allSatisfy {
            !CharacterSet.controlCharacters.contains($0) && $0.value < 0xF700
        }
        if !cmd && !ctrl && !Self.specialKeys.contains(keyCode) && printable {
            if case .text(let existing) = steps.last {
                steps[steps.count - 1] = .text(existing + characters)
            } else {
                steps.append(.text(characters))
            }
        } else if !isRepeat || Self.specialKeys.contains(keyCode) {
            let combo = KeyCombo(keyCode, command: cmd, option: flags.contains(.option), control: ctrl, shift: flags.contains(.shift))
            steps.append(.action(.keyCombo(combo)))
        }
        onChange?()
    }
}
