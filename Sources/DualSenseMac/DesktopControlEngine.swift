import Foundation
import AppKit
import CoreGraphics
import DualSenseMacCore

/// Turns controller input into full Mac control (cursor, clicks, scrolling, shortcuts, overlays)
/// and automatically steps aside while a game is in front.
@MainActor
@Observable
final class DesktopControlEngine {
    enum Mode: String, CaseIterable, Identifiable {
        case desktop = "Desktopmodus"
        case game = "Spielmodus"
        case off = "Aus"

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .desktop: return L10n.t(en: "Desktop Mode", de: "Desktopmodus", fr: "Mode Bureau")
            case .game: return L10n.t(en: "Game Mode", de: "Spielmodus", fr: "Mode Jeu")
            case .off: return L10n.t(en: "Off", de: "Aus", fr: "Désactivé")
            }
        }

        var shortTitle: String {
            switch self {
            case .desktop: return L10n.t(en: "Desktop", de: "Desktop", fr: "Bureau")
            case .game: return L10n.t(en: "Game", de: "Spiel", fr: "Jeu")
            case .off: return L10n.t(en: "Off", de: "Aus", fr: "Désactivé")
            }
        }

        var explanation: String {
            switch self {
            case .desktop:
                return L10n.t(
                    en: "The controller operates the mouse, scrolling, shortcuts, and overlays on your Mac.",
                    de: "Der Controller steuert Maus, Scrollen, Shortcuts und Overlays auf deinem Mac.",
                    fr: "La manette contrôle la souris, le défilement, les raccourcis et les superpositions sur votre Mac."
                )
            case .game:
                return L10n.t(
                    en: "The controller belongs entirely to the game. Hold PS or press Create + Options to switch back.",
                    de: "Der Controller gehört komplett dem Spiel. PS lang oder Create + Options wechselt zurück.",
                    fr: "La manette est entièrement dédiée au jeu. Maintenez PS ou appuyez sur Create + Options pour revenir."
                )
            case .off:
                return L10n.t(
                    en: "Mac control is paused – trigger effects, lighting, and audio haptics remain active.",
                    de: "Mac-Steuerung ist pausiert – nur Trigger-Effekte, Licht und Audio-Haptik bleiben aktiv.",
                    fr: "Le contrôle du Mac est en pause – les effets de gâchette, l'éclairage et le retour haptique audio restent actifs."
                )
            }
        }

        var symbol: String {
            switch self {
            case .desktop: return "cursorarrow.motionlines"
            case .game: return "gamecontroller.fill"
            case .off: return "pause.circle"
            }
        }
    }

    private enum ModeReason: Equatable {
        case none
        case disabled
        case manual
        case desktopOnlyApp(String)
        case gameListApp(String)
        case wineFrontmost
        case detectedGame(String)
        case frontmostApp(String)

        var localizedText: String {
            switch self {
            case .none:
                return ""
            case .disabled:
                return L10n.t(
                    en: "Mac control disabled",
                    de: "Mac-Steuerung deaktiviert",
                    fr: "Contrôle du Mac désactivé"
                )
            case .manual:
                return L10n.t(
                    en: "switched manually",
                    de: "manuell umgeschaltet",
                    fr: "changé manuellement"
                )
            case .desktopOnlyApp(let app):
                return L10n.t(
                    en: "\(app) is marked as a desktop app",
                    de: "\(app) ist als Desktop-App markiert",
                    fr: "\(app) est marquée comme app de bureau"
                )
            case .gameListApp(let app):
                return L10n.t(
                    en: "\(app) is on your game list",
                    de: "\(app) steht auf deiner Spieleliste",
                    fr: "\(app) est dans votre liste de jeux"
                )
            case .wineFrontmost:
                return L10n.t(
                    en: "Wine/Whisky game in foreground",
                    de: "Wine/Whisky-Spiel im Vordergrund",
                    fr: "Jeu Wine/Whisky au premier plan"
                )
            case .detectedGame(let app):
                return L10n.t(
                    en: "\(app) is a game",
                    de: "\(app) ist ein Spiel",
                    fr: "\(app) est un jeu"
                )
            case .frontmostApp(let app):
                return app.isEmpty ? "" : L10n.t(
                    en: "\(app) in foreground",
                    de: "\(app) im Vordergrund",
                    fr: "\(app) au premier plan"
                )
            }
        }
    }

    // Public observable state
    private(set) var settings: DesktopControlSettings
    private(set) var mode: Mode = .desktop
    private var modeReasonKind: ModeReason = .none
    var modeReason: String { modeReasonKind.localizedText }
    private(set) var accessibilityGranted = InputSynthesizer.isTrusted
    private(set) var controllerInfo: GamepadInputService.ConnectedInfo?
    private(set) var lastActionName: String = ""
    private(set) var frontmostName: String = ""
    private(set) var frontmostBundleID: String = ""
    private(set) var frontmostURL: URL?

    var activeAppProfile: AppBindingProfile? {
        settings.appProfile(for: frontmostBundleID)
    }

    // Collaborators
    let input = GamepadInputService()
    let synth = InputSynthesizer()
    let overlays = OverlayManager()
    let macroRecorder = MacroRecorder()
    /// Macro currently being recorded (nil = not recording) and its live step count for the UI.
    private(set) var recordingMacroID: UUID?
    private(set) var recordedStepCount = 0
    private(set) var runningMacroName: String?
    private var macroTask: Task<Void, Never>?
    private var macroRunToken: UUID?
    let library = GameLibraryScanner()
    let unlock = UnlockService()
    let voice = VoiceInputService()
    private(set) var voiceState: VoiceInputService.State = .idle
    private(set) var lastTranscript: String = ""
    private(set) var voiceError: String?
    private var voiceTrigger = VoiceTriggerMachine()
    private var voiceStarting = false
    private var voicePendingStop = false
    private var voiceSessionID: UInt64 = 0
    /// Buttons read straight from the DualSense HID report (PS, mute) – merged into every snapshot.
    @ObservationIgnored private(set) var hidButtons: Set<ControllerButton> = []
    /// Live view of pressed buttons for the settings tab (only updated on change).
    private(set) var livePressed: Set<ControllerButton> = []
    private(set) var screenLocked = false

    /// Haptic pattern hook – AppController routes this to HapticPlayer (DualSense HID or CoreHaptics).
    var onHaptic: ((_ pattern: HapticPattern) -> Void)?
    var onOpenDashboard: (() -> Void)?
    var onNextProfile: (() -> Void)?
    var onModeChange: ((Mode) -> Void)?
    var onConnectionChanged: (() -> Void)?

    // Runtime
    private var timer: DispatchSourceTimer?
    private var lastTick: TimeInterval = ProcessInfo.processInfo.systemUptime
    private var lastActiveInputTime: TimeInterval = ProcessInfo.processInfo.systemUptime
    private var isEngineIdle = false
    private var cachedEffectiveBindings: [ControllerButton: ButtonBinding] = [:]
    private var lastScrollTarget: (x: Double, y: Double) = (0, 0)
    private var previous = GamepadSnapshot()
    private var currentPressed: Set<ControllerButton> = []
    private var skipRelease: Set<ControllerButton> = []
    private var pressStart: [ControllerButton: TimeInterval] = [:]
    private var holdFired: Set<ControllerButton> = []
    private var consumed = ButtonConsumedTracker()
    /// L2 + R2 chord fired (Return) – trigger scrolling stays muted until both triggers are released.
    private var triggerChordActive = false
    private var activeMomentary: [ControllerButton: DesktopAction] = [:]
    private var repeatAction: [ControllerButton: DesktopAction] = [:]
    private var nextRepeat: [ControllerButton: TimeInterval] = [:]
    private var layerState = LayerButtonState()
    private var switcherDeadline: TimeInterval = 0
    private var rimSince: TimeInterval?
    private var lastTouch: (x: Double, y: Double)?
    private var touchWasTwoFinger = false
    private var touchClickWasTwoFinger = false
    private var overlayNavRepeater = OverlayNavigationRepeater()
    private var keyboardWordTracker = KeyboardWordTracker()
    private var radialTriggerButton: ControllerButton?
    private var radialHapticAt: TimeInterval = 0
    private var edgeHapticTracker = CursorEdgeHapticTracker()
    private var volumeRepeatAt: TimeInterval = 0
    /// Smooth trackpad-style scrolling on its own 120 Hz thread (stick + triggers).
    private let scroller = SmoothScroller()
    private var manualOverride: Mode?
    private var wineFrontmost = false
    private var saveWorkItem: DispatchWorkItem?
    private var hasPendingSave = false
    private var workspaceObserver: NSObjectProtocol?
    private var lastStatusPoll: TimeInterval = 0

    init() {
        settings = DesktopSettingsPersistence.load()
        rebuildEffectiveBindingsCache()
        input.onIdleWake = { [weak self] in
            self?.wakeFromIdle()
        }
        input.onConnectionChange = { [weak self] info in
            guard let self else { return }
            let wasConnected = self.controllerInfo != nil
            if self.controllerInfo != info {
                self.controllerInfo = info
            }
            if info == nil {
                self.releaseEverything(controllerDisconnected: true)
                if wasConnected {
                    self.overlays.hide()
                }
            } else if !wasConnected {
                self.isEngineIdle = false
                self.lastActiveInputTime = ProcessInfo.processInfo.systemUptime
                self.input.setIdleWake(armed: false, deadzone: self.settings.deadzone)
                let controllerLabel = info?.kind.rawValue ?? L10n.t(en: "Controller", de: "Controller", fr: "Manette")
                self.toast(
                    L10n.t(
                        en: "\(controllerLabel) connected · \(self.mode.displayName)",
                        de: "\(controllerLabel) verbunden · \(self.mode.displayName)",
                        fr: "\(controllerLabel) connectée · \(self.mode.displayName)"
                    ),
                    symbol: "gamecontroller.fill"
                )
            }
            self.retuneTimer()
            self.onConnectionChanged?()
        }
        unlock.onStateChange = { [weak self] locked in
            guard let self else { return }
            if self.screenLocked != locked {
                self.screenLocked = locked
            }
            if locked {
                self.cancelRunningMacro()
                if self.recordingMacroID != nil { self.stopMacroRecording() }
            }
            self.releaseEverything()
            self.overlays.hide()
            self.retuneTimer()
        }
        screenLocked = unlock.isScreenLocked
        // Controller already connected before launch: GamepadInputService picked it before our callback existed.
        controllerInfo = input.info
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let name = app?.localizedName ?? ""
            let bundleID = app?.bundleIdentifier ?? ""
            let url = app?.bundleURL
            Task { @MainActor in
                self?.frontmostChanged(name: name, bundleID: bundleID, bundleURL: url)
            }
        }
        if let app = NSWorkspace.shared.frontmostApplication {
            frontmostChanged(name: app.localizedName ?? "", bundleID: app.bundleIdentifier ?? "", bundleURL: app.bundleURL, announce: false)
        }
        start()
    }

    // MARK: - Lifecycle

    func updateHIDButtons(_ buttons: Set<ControllerButton>) {
        guard buttons != hidButtons else { return }
        hidButtons = buttons
        wakeFromIdle(forceTick: true)
    }

    func start() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        let sched = desiredSchedule
        currentTimerSchedule = sched
        t.schedule(deadline: .now(), repeating: .milliseconds(sched.intervalMS), leeway: .milliseconds(sched.leewayMS))
        t.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.resume()
        timer = t
    }

    /// Adaptive timer cadence: 120 Hz only while actively controlling the desktop, stepping down to 2 Hz in idle.
    private var currentTimerSchedule = EngineTimerPolicy.Schedule(intervalMS: 8, leewayMS: 1)
    private var desiredSchedule: EngineTimerPolicy.Schedule {
        let runMode: EngineTimerPolicy.RunMode = switch mode {
        case .desktop: .desktop
        case .game: .game
        case .off: .off
        }
        return EngineTimerPolicy.schedule(
            controllerConnected: controllerInfo != nil || !hidButtons.isEmpty,
            mode: runMode,
            isIdle: isEngineIdle,
            screenLocked: screenLocked
        )
    }

    private func retuneTimer() {
        let sched = desiredSchedule
        guard let timer, sched != currentTimerSchedule else { return }
        currentTimerSchedule = sched
        timer.schedule(deadline: .now(), repeating: .milliseconds(sched.intervalMS), leeway: .milliseconds(sched.leewayMS))
    }

    private func wakeFromIdle(forceTick: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        lastActiveInputTime = now
        let wasIdle = isEngineIdle
        isEngineIdle = false
        input.setIdleWake(armed: false, deadzone: settings.deadzone)
        retuneTimer()
        if (wasIdle || forceTick) && timer != nil {
            tick()
        }
    }

    private func rebuildEffectiveBindingsCache() {
        var map: [ControllerButton: ButtonBinding] = [:]
        map.reserveCapacity(ControllerButton.allCases.count)
        for button in ControllerButton.allCases {
            map[button] = settings.effectiveBinding(for: button, frontmostBundleID: frontmostBundleID)
        }
        cachedEffectiveBindings = map
    }

    private func effectiveBinding(for button: ControllerButton) -> ButtonBinding {
        cachedEffectiveBindings[button] ?? settings.effectiveBinding(for: button, frontmostBundleID: frontmostBundleID)
    }

    func stop() {
        timer?.cancel()
        timer = nil
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
            self.workspaceObserver = nil
        }
        unlock.stop()
        cancelRunningMacro()
        if recordingMacroID != nil { stopMacroRecording() }
        flushPendingSave()
        releaseEverything()
        voice.shutdown()
        overlays.hide()
    }

    // MARK: - Settings API

    func update(_ mutate: (inout DesktopControlSettings) -> Void) {
        let old = settings
        var s = old
        mutate(&s)
        guard s != old else { return }
        let enabledChanged = s.enabled != old.enabled
        let modeSettingsChanged = enabledChanged
            || s.autoGameModeForGameApps != old.autoGameModeForGameApps
            || s.autoGameModeForWine != old.autoGameModeForWine
            || s.gameModeBundleIDs != old.gameModeBundleIDs
            || s.desktopOnlyBundleIDs != old.desktopOnlyBundleIDs
        let voiceServerShouldStop = (old.voiceFastMode && !s.voiceFastMode) || (old.voiceModelPath != s.voiceModelPath)
        let profilesChanged = s.appProfiles != old.appProfiles
        let bindingsChanged = profilesChanged || s.bindings != old.bindings
        let changedButtons = bindingsChanged
            ? DesktopControlSettings.buttonsWithChangedBindings(from: old, to: s, frontmostBundleID: frontmostBundleID)
            : []
        settings = s
        if bindingsChanged {
            rebuildEffectiveBindingsCache()
        }
        if isEngineIdle && s.deadzone != old.deadzone {
            input.setIdleWake(armed: true, deadzone: s.deadzone)
        }
        scheduleSave()
        if voiceServerShouldStop {
            voice.stopServer()
        }
        if enabledChanged && !s.enabled {
            cancelRunningMacro()
            releaseEverything()
            overlays.hide()
        }
        if !changedButtons.isEmpty {
            releaseForChangedBindings(changedButtons)
        }
        let cheatSheetChanged = bindingsChanged || s.macros != old.macros || s.swapSticks != old.swapSticks
        if cheatSheetChanged && overlays.model.screen == .cheatSheet {
            refreshCheatSheetModel()
        }
        if (s.radialItems != old.radialItems || s.macros != old.macros) && overlays.model.screen == .radialMenu {
            overlays.model.radialItems = DesktopControlSettings.completeRadialItems(s.radialItems)
        }
        if modeSettingsChanged {
            recomputeMode()
        }
    }

    func resetBindings() {
        update { $0.bindings = ButtonBinding.defaults }
    }

    func requestAccessibility() {
        InputSynthesizer.requestAccessibility()
    }

    func addCurrentAppToGameList() {
        guard !frontmostBundleID.isEmpty, frontmostBundleID != Bundle.main.bundleIdentifier else { return }
        update {
            $0.desktopOnlyBundleIDs.removeAll { $0 == self.frontmostBundleID }
            if !$0.gameModeBundleIDs.contains(frontmostBundleID) { $0.gameModeBundleIDs.append(frontmostBundleID) }
        }
        recomputeMode()
    }

    func setWineFrontmost(_ value: Bool) {
        guard value != wineFrontmost else { return }
        wineFrontmost = value
        recomputeMode()
    }

    func toggleGameMode() {
        let target: Mode = mode == .game ? .desktop : .game
        manualOverride = target
        recomputeMode()
    }

    func setMode(_ target: Mode) {
        switch target {
        case .off:
            manualOverride = nil
            update { $0.enabled = false }
        case .desktop:
            manualOverride = .desktop
            if !settings.enabled {
                update { $0.enabled = true }
            } else {
                recomputeMode()
            }
        case .game:
            manualOverride = .game
            if !settings.enabled {
                update { $0.enabled = true }
            } else {
                recomputeMode()
            }
        }
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        hasPendingSave = true
        let snapshot = settings
        let item = DispatchWorkItem { [weak self] in
            try? DesktopSettingsPersistence.save(snapshot)
            self?.hasPendingSave = false
            self?.saveWorkItem = nil
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: item)
    }

    func flushPendingSave() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        guard hasPendingSave else { return }
        hasPendingSave = false
        try? DesktopSettingsPersistence.save(settings)
    }

    // MARK: - Mode detection

    private var pendingGameLaunch: (path: String, until: TimeInterval)?

    private func frontmostChanged(name: String, bundleID: String, bundleURL: URL?, announce: Bool = true) {
        // Ignore ourselves so opening the dashboard doesn't flip modes
        if bundleID == Bundle.main.bundleIdentifier { return }
        let oldBundleID = frontmostBundleID
        let didChangeApp = bundleID != oldBundleID
        if frontmostName != name { frontmostName = name }
        if frontmostBundleID != bundleID { frontmostBundleID = bundleID }
        if frontmostURL != bundleURL { frontmostURL = bundleURL }
        if didChangeApp {
            if overlays.model.screen == .keyboard {
                resetKeyboardWord()
            }
            rebuildEffectiveBindingsCache()
            if overlays.model.screen == .cheatSheet {
                refreshCheatSheetModel()
            }
            if announce {
                let changedButtons = settings.buttonsWithChangedBindings(from: oldBundleID, to: bundleID)
                if !changedButtons.isEmpty {
                    releaseForChangedBindings(changedButtons)
                }
            }
        }
        if let pending = pendingGameLaunch, ProcessInfo.processInfo.systemUptime < pending.until,
           let path = bundleURL?.standardizedFileURL.path, path == pending.path {
            manualOverride = .game // launched from the Spiele-Hub → stay in game mode even for launchers
        } else {
            manualOverride = nil
        }
        recomputeMode()
        if announce && didChangeApp && mode == .desktop && controllerInfo != nil && voiceState == .idle,
           let profile = activeAppProfile {
            let label = profile.appName.isEmpty ? name : profile.appName
            toast(
                L10n.t(en: "Profile: \(label)", de: "Profil: \(label)", fr: "Profil : \(label)"),
                symbol: "app.badge"
            )
        }
    }

    private func recomputeMode() {
        let newMode: Mode
        let reason: ModeReason
        if !settings.enabled {
            newMode = .off
            reason = .disabled
        } else if let manual = manualOverride {
            newMode = manual
            reason = .manual
        } else if settings.desktopOnlyBundleIDs.contains(frontmostBundleID) {
            newMode = .desktop
            reason = .desktopOnlyApp(frontmostName)
        } else if settings.gameModeBundleIDs.contains(frontmostBundleID) {
            newMode = .game
            reason = .gameListApp(frontmostName)
        } else if settings.autoGameModeForWine && wineFrontmost {
            newMode = .game
            reason = .wineFrontmost
        } else if settings.autoGameModeForGameApps && library.isGame(bundleURL: frontmostURL, bundleID: frontmostBundleID) {
            newMode = .game
            reason = .detectedGame(frontmostName)
        } else {
            newMode = .desktop
            reason = frontmostName.isEmpty ? .none : .frontmostApp(frontmostName)
        }
        if modeReasonKind != reason {
            modeReasonKind = reason
        }
        guard newMode != mode else { return }
        mode = newMode
        if newMode != .desktop {
            cancelRunningMacro()
            homeFromGame = false
            homeGameApp = nil
        }
        retuneTimer()
        releaseEverything()
        if newMode != .desktop { overlays.hide() }
        onModeChange?(newMode)
        if settings.announceModeChanges && controllerInfo != nil {
            toast(newMode.displayName, symbol: newMode.symbol)
            haptic(.modeSwitch)
        }
    }

    // MARK: - Main loop

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(now - lastTick, 0.05)
        lastTick = now

        if now - lastStatusPoll >= (controllerInfo == nil ? 2.0 : 0.8) {
            lastStatusPoll = now
            let trusted = InputSynthesizer.isTrusted
            if trusted != accessibilityGranted {
                accessibilityGranted = trusted
                if !trusted {
                    cancelRunningMacro()
                    if recordingMacroID != nil { stopMacroRecording() }
                    releaseEverything()
                    overlays.hide()
                }
            }
            unlock.syncWithSession()
            if let freshInfo = input.info, freshInfo != controllerInfo {
                controllerInfo = freshInfo
                onConnectionChanged?()
            }
        }

        guard var snap = input.snapshot() else {
            if !previous.pressed.isEmpty || !currentPressed.isEmpty || !consumed.buttons.isEmpty {
                releaseEverything(controllerDisconnected: true)
            } else if synth.isHoldingCommand && now >= switcherDeadline {
                synth.releaseHeldCommand()
            }
            if overlays.model.screen == .radialMenu {
                overlays.hide()
                radialTriggerButton = nil
            }
            previous = GamepadSnapshot()
            if !isEngineIdle {
                isEngineIdle = true
                retuneTimer()
            }
            return
        }
        snap.pressed.formUnion(hidButtons)
        if snap.pressed != livePressed { livePressed = snap.pressed }
        defer { previous = snap }

        let hasLiveInput = EngineTimerPolicy.hasActiveInput(
            pressedCount: snap.pressed.count,
            leftStick: snap.leftStick,
            rightStick: snap.rightStick,
            l2: snap.l2,
            r2: snap.r2,
            hasTouch: snap.touch1 != nil || snap.touch2 != nil,
            deadzone: settings.deadzone
        )
        let hasPendingRuntimeState = synth.isHoldingCommand
            || !activeMomentary.isEmpty
            || !repeatAction.isEmpty
            || !pressStart.isEmpty
            || !previous.pressed.isEmpty
            || overlays.model.screen != .none
            || voiceState != .idle
        if hasLiveInput || hasPendingRuntimeState {
            lastActiveInputTime = now
            if isEngineIdle {
                isEngineIdle = false
                input.setIdleWake(armed: false, deadzone: settings.deadzone)
                retuneTimer()
            }
        } else if !isEngineIdle && now - lastActiveInputTime >= EngineTimerPolicy.idleDelaySeconds {
            isEngineIdle = true
            input.setIdleWake(armed: true, deadzone: settings.deadzone)
            retuneTimer()
        }

        let justPressed = snap.pressed.subtracting(previous.pressed)
        let justReleased = previous.pressed.subtracting(snap.pressed)

        currentPressed = snap.pressed

        // Clear "consumed" flags once a button is released – its release must not fire anything –
        // and drop any stale non-pressed entries so a subsequent press is never swallowed.
        skipRelease = consumed.beginTick(currentPressed: snap.pressed, previousPressed: previous.pressed)
        for b in skipRelease {
            if let momentary = activeMomentary.removeValue(forKey: b) { end(momentary, button: b) }
            pressStart[b] = nil
            holdFired.remove(b)
            repeatAction[b] = nil
            nextRepeat[b] = nil
        }

        // Lock screen: controller only wakes the display and listens for the secret unlock sequence.
        if unlock.isScreenLocked {
            if accessibilityGranted {
                _ = unlock.handle(pressed: justPressed, settings: settings, synth: synth) { [weak self] failed in
                    self?.haptic(failed ? .error : .click)
                }
            }
            return
        }

        // Global chord: Create + Options toggles game/desktop mode – works in every mode.
        if snap.pressed.contains(.create) && snap.pressed.contains(.options)
            && (justPressed.contains(.create) || justPressed.contains(.options)) {
            consumed.markConsumed([.create, .options])
            if mode == .off {
                update { $0.enabled = true }
            } else {
                toggleGameMode()
            }
            return
        }

        switch mode {
        case .off:
            return
        case .game:
            handleGameMode(snap: snap, justPressed: justPressed, justReleased: justReleased, now: now)
            return
        case .desktop:
            break
        }

        if !justPressed.isEmpty {
            DiagLog.write("Tasten: \(justPressed.map(\.rawValue).sorted().joined(separator: ",")) · Modus \(mode.rawValue) · Bedienungshilfen \(accessibilityGranted ? "ja" : "NEIN") · Overlay \(overlays.model.screen)")
        }
        guard accessibilityGranted else {
            if synth.isHoldingCommand { synth.releaseHeldCommand() }
            return
        }

        if overlays.model.screen != .none {
            handleOverlay(snap: snap, justPressed: justPressed, justReleased: justReleased, now: now, dt: dt)
            return
        }

        handleTriggerChord(snap: snap)
        handleButtons(snap: snap, justPressed: justPressed, justReleased: justReleased, now: now)
        guard mode == .desktop, overlays.model.screen == .none else { return }
        handleSticks(snap: snap, now: now, dt: dt)
        handleTouchpad(snap: snap, now: now)
        handleAppSwitcherTimeout(snap: snap, now: now)
    }

    /// In game mode the controller belongs to the game – only "hold PS" brings you back.
    private func handleGameMode(snap: GamepadSnapshot, justPressed: Set<ControllerButton>, justReleased: Set<ControllerButton>, now: TimeInterval) {
        if justPressed.contains(.ps) { pressStart[.ps] = now; holdFired.remove(.ps) }
        if snap.pressed.contains(.ps), let start = pressStart[.ps], !holdFired.contains(.ps),
           now - start >= max(settings.holdThreshold, 0.8) {
            holdFired.insert(.ps)
            consumed.markConsumed(.ps)
            toggleGameMode()
            return
        }
        if justReleased.contains(.ps) {
            defer { pressStart[.ps] = nil; holdFired.remove(.ps) }
            // Short press (not consumed by hold / chord) → configurable in-game PS action
            guard !skipRelease.contains(.ps), !holdFired.contains(.ps), pressStart[.ps] != nil else { return }
            switch settings.gamePSTap {
            case .none:
                break
            case .gameHome:
                goHomeFromGame()
            default:
                guard accessibilityGranted else { return }
                perform(settings.gamePSTap)
            }
        }
    }

    /// Set while the user left a game via PS – the next PS press brings them straight back.
    private var homeFromGame = false
    private var homeGameApp: NSRunningApplication?

    private func goHomeFromGame() {
        guard accessibilityGranted else {
            toggleGameMode()
            return
        }
        homeFromGame = true
        homeGameApp = NSWorkspace.shared.frontmostApplication
        manualOverride = .desktop
        recomputeMode()
        synth.dock("com.apple.showdesktop.awake")
        toast(
            L10n.t(
                en: "Desktop · PS = back to game",
                de: "Schreibtisch · PS = zurück ins Spiel",
                fr: "Bureau · PS = retour au jeu"
            ),
            symbol: "house.fill"
        )
    }

    private func returnToGame() {
        homeFromGame = false
        let game = homeGameApp
        homeGameApp = nil
        guard let game, !game.isTerminated else {
            // Game is gone – just bring the windows back and stay on the desktop
            synth.dock("com.apple.showdesktop.awake")
            manualOverride = nil
            recomputeMode()
            return
        }
        // Activating the game ends "Schreibtisch zeigen" and restores all windows (verified on macOS 27)
        if let path = game.bundleURL?.standardizedFileURL.path {
            pendingGameLaunch = (path, ProcessInfo.processInfo.systemUptime + 5)
        }
        game.activate(options: [.activateAllWindows])
        manualOverride = .game
        recomputeMode()
    }

    /// PS tap in desktop mode returns to the game when we came from there.
    private func handledPSReturn(_ button: ControllerButton) -> Bool {
        guard button == .ps, homeFromGame else { return false }
        returnToGame()
        return true
    }

    // MARK: Buttons

    private func handleButtons(snap: GamepadSnapshot, justPressed: Set<ControllerButton>, justReleased: Set<ControllerButton>, now: TimeInterval) {
        let layerHeld = snap.pressed.contains(desktopLayerButton)

        // App switcher: ✕ confirms, ○ cancels
        if synth.isHoldingCommand {
            let confirm = justPressed.contains(.cross)
            let cancel = justPressed.contains(.circle)
            if confirm || cancel {
                consumed.markConsumed(confirm ? .cross : .circle)
                if cancel { synth.press(KeyCodes.escape) }
                synth.releaseHeldCommand()
                if confirm { haptic(.click) }
                // Stop any switcher auto-repeat and swallow the still-held switcher buttons
                for (button, action) in repeatAction where isSwitcher(action) {
                    repeatAction[button] = nil
                    nextRepeat[button] = nil
                    consumed.markConsumed(button)
                }
            }
        }

        for button in ControllerButton.orderedForInput {
            guard mode == .desktop, overlays.model.screen == .none else { break }
            if consumed.contains(button) {
                // Layer actions are consumed but may still auto-repeat while held (e.g. L1+R2 zoom)
                if snap.pressed.contains(button), let action = repeatAction[button], let at = nextRepeat[button], now >= at {
                    perform(action)
                    nextRepeat[button] = now + (isSwitcher(action) ? 0.22 : 0.06)
                }
                continue
            }
            guard !skipRelease.contains(button) else { continue }
            let binding = effectiveBinding(for: button)

            if justPressed.contains(button) {
                pressStart[button] = now
                holdFired.remove(button)

                if button == desktopLayerButton {
                    layerState.onPress(at: now)
                    continue
                }

                // Two-finger touchpad click = right click
                if button == .touchpadClick && snap.touch2 != nil && !layerHeld {
                    touchClickWasTwoFinger = true
                    begin(.rightClick, button: button)
                    activeMomentary[button] = .rightClick
                    continue
                }

                if layerHeld && binding.layer != .none {
                    layerState.markUsedAsModifier()
                    consumed.markConsumed(button) // layer press never also fires tap/hold
                    pressStart[button] = now
                    fire(binding.layer, button: button, now: now, isMomentaryStart: true)
                    continue
                }
                if layerHeld && button.isDpad == false && button != .l2 && button != .r2 {
                    layerState.markUsedAsModifier()
                }

                if VoicePushToTalkPolicy.shouldStartImmediatelyOnPress(binding: binding) {
                    if handledPSReturn(button) { continue }
                    fire(binding.tap, button: button, now: now, isMomentaryStart: true)
                }
                continue
            }

            if snap.pressed.contains(button) {
                // Hold detection
                if VoicePushToTalkPolicy.shouldTriggerHold(binding: binding, hasActiveMomentary: activeMomentary[button] != nil),
                   button != desktopLayerButton, !holdFired.contains(button),
                   let start = pressStart[button], now - start >= settings.holdThreshold {
                    holdFired.insert(button)
                    // isMomentaryStart: true so a held mouse-button action is released again on button-up
                    fire(binding.hold, button: button, now: now, isMomentaryStart: true)
                    if !actionHasDedicatedHaptic(binding.hold) {
                        haptic(.click)
                    }
                }
                // Auto-repeat
                if let action = repeatAction[button], let at = nextRepeat[button], now >= at {
                    perform(action)
                    nextRepeat[button] = now + (isSwitcher(action) ? 0.22 : 0.06)
                }
                continue
            }

            if justReleased.contains(button) {
                defer {
                    pressStart[button] = nil
                    holdFired.remove(button)
                    repeatAction[button] = nil
                    nextRepeat[button] = nil
                }

                if let momentary = activeMomentary.removeValue(forKey: button) {
                    end(momentary, button: button)
                    if button == .touchpadClick { touchClickWasTwoFinger = false }
                    continue
                }

                if button == desktopLayerButton {
                    if layerState.onRelease(at: now) {
                        fire(binding.tap, button: button, now: now, isMomentaryStart: false)
                        if binding.tap.isMomentary && binding.tap != .voiceInput { end(binding.tap, button: button) }
                    }
                    continue
                }

                if binding.hold != .none && binding.tap != .voiceInput && !holdFired.contains(button) && pressStart[button] != nil {
                    if handledPSReturn(button) { continue }
                    fire(binding.tap, button: button, now: now, isMomentaryStart: false)
                    if binding.tap.isMomentary && binding.tap != .voiceInput { end(binding.tap, button: button) }
                }
            }
        }
    }

    private func isSwitcher(_ action: DesktopAction) -> Bool {
        action == .appSwitcherNext || action == .appSwitcherPrevious
    }

    /// Fires an action. Momentary actions (mouse buttons) go down here and up on release.
    private func fire(_ action: DesktopAction, button: ControllerButton, now: TimeInterval, isMomentaryStart: Bool) {
        guard action != .none else { return }
        if action == .radialMenu {
            openRadialMenu(triggerButton: isMomentaryStart ? button : nil)
            return
        }
        if action.isMomentary {
            if action == .precisionCursor || action == .turboCursor
                || action == .analogScrollUp || action == .analogScrollDown { return } // analog, handled in sticks
            begin(action, button: button)
            if isMomentaryStart { activeMomentary[button] = action }
            return
        }
        perform(action)
        if isMomentaryStart && (action.autoRepeats || isSwitcher(action)) {
            repeatAction[button] = action
            nextRepeat[button] = now + (isSwitcher(action) ? 0.45 : 0.38)
        }
    }

    private func begin(_ action: DesktopAction, button: ControllerButton) {
        switch action {
        case .voiceInput: voiceBegin(for: button)
        case .leftClick:
            if !activeMomentary.values.contains(.leftClick) { synth.mouseButton(.left, down: true); haptic(.click) }
        case .rightClick:
            if !activeMomentary.values.contains(.rightClick) { synth.mouseButton(.right, down: true); haptic(.click) }
        case .middleClick:
            if !activeMomentary.values.contains(.middleClick) { synth.mouseButton(.center, down: true); haptic(.click) }
        default: break
        }
    }

    private func end(_ action: DesktopAction, button: ControllerButton) {
        switch action {
        case .voiceInput: voiceEnd(for: button)
        case .leftClick:
            if !activeMomentary.values.contains(.leftClick) { synth.mouseButton(.left, down: false) }
        case .rightClick:
            if !activeMomentary.values.contains(.rightClick) { synth.mouseButton(.right, down: false) }
        case .middleClick:
            if !activeMomentary.values.contains(.middleClick) { synth.mouseButton(.center, down: false) }
        default: break
        }
    }

    // MARK: Action execution

    func perform(_ action: DesktopAction) {
        let label = action.shortLabel
        if lastActionName != label {
            lastActionName = label
        }
        switch action {
        case .none, .precisionCursor, .turboCursor, .analogScrollUp, .analogScrollDown:
            return
        case .leftClick: synth.click(.left)
        case .rightClick: synth.click(.right)
        case .middleClick: synth.click(.center)
        case .doubleClick: synth.doubleClick(); haptic(.click)
        case .keyCombo(let combo): synth.press(combo)
        case .media(let key):
            synth.media(key)
        case .appSwitcherNext, .appSwitcherPrevious:
            synth.holdCommand()
            synth.press(KeyCodes.tab, shift: action == .appSwitcherPrevious)
            switcherDeadline = ProcessInfo.processInfo.systemUptime + 1.1
        case .missionControl:
            if !synth.dock("com.apple.expose.awake") {
                openSystemApp("/System/Applications/Mission Control.app", fallback: KeyCombo(KeyCodes.upArrow, control: true))
            }
        case .appExpose:
            if !synth.dock("com.apple.expose.front.awake") { synth.press(KeyCodes.downArrow, control: true) }
        case .showDesktop:
            // Toggles: press again to bring the windows back
            if !synth.dock("com.apple.showdesktop.awake") { synth.press(103, function: true) }
        case .spaceLeft: synth.press(KeyCodes.leftArrow, control: true)
        case .spaceRight: synth.press(KeyCodes.rightArrow, control: true)
        case .spotlight: synth.press(KeyCodes.space, command: true)
        case .notificationCenter: synth.press(45, function: true)
        case .dictation:
            synth.pressFunctionTwice()
            toast(
                L10n.t(en: "Apple Dictation", de: "Apple-Diktat", fr: "Dictée Apple"),
                symbol: "mic.fill"
            )
        case .voiceInput:
            if voice.state == .recording { finishVoice(typeResult: true) } else { voiceBegin() }
        case .screenshotTool: synth.press(23, command: true, shift: true)
        case .lockScreen: synth.press(12, command: true, control: true)
        case .fullscreen: synth.press(3, command: true, control: true)
        case .minimize: synth.press(46, command: true)
        case .closeWindow: synth.press(13, command: true)
        case .quitApp: synth.press(12, command: true)
        // ⌘← / ⌘→ work in Safari, Chrome, Firefox & Arc on every keyboard layout (⌘[ would be ⌘Ü on QWERTZ)
        case .browserBack: synth.press(KeyCodes.leftArrow, command: true)
        case .browserForward: synth.press(KeyCodes.rightArrow, command: true)
        case .tabNext: synth.press(KeyCodes.tab, control: true)
        case .tabPrevious: synth.press(KeyCodes.tab, control: true, shift: true)
        case .newTab: synth.press(17, command: true)
        case .closeTab: synth.press(13, command: true)
        case .reopenTab: synth.press(17, command: true, shift: true)
        case .reload: synth.press(15, command: true)
        case .addressBar: synth.press(37, command: true)
        case .zoomIn: synth.press(30, command: true)
        case .zoomOut: synth.press(44, command: true)
        case .enter: synth.press(KeyCodes.returnKey); haptic(.confirm)
        case .escape: synth.press(KeyCodes.escape)
        case .backspace: synth.press(KeyCodes.delete)
        case .tabKey: synth.press(KeyCodes.tab); haptic(.tab)
        case .arrowUp: synth.press(KeyCodes.upArrow)
        case .arrowDown: synth.press(KeyCodes.downArrow)
        case .arrowLeft: synth.press(KeyCodes.leftArrow)
        case .arrowRight: synth.press(KeyCodes.rightArrow)
        case .pageUp: synth.press(KeyCodes.pageUp)
        case .pageDown: synth.press(KeyCodes.pageDown)
        case .copy: synth.press(8, command: true)
        case .paste: synth.press(9, command: true)
        case .cut: synth.press(7, command: true)
        case .undo: synth.press(16, command: true)
        case .selectAll: synth.press(0, command: true)
        case .onScreenKeyboard: openOverlay(.keyboard)
        case .quickMenu: openOverlay(.quickMenu)
        case .radialMenu: openRadialMenu(triggerButton: nil)
        case .gameHub: openOverlay(.gameHub)
        case .cheatSheet: openOverlay(.cheatSheet)
        case .toggleGameMode: toggleGameMode()
        case .gameHome:
            if homeFromGame { returnToGame() } else if mode == .game { goHomeFromGame() } else { perform(.showDesktop) }
        case .toggleDesktopControl: update { $0.enabled.toggle() }
        case .nextProfile: onNextProfile?()
        case .openApp(let path): launch(path: path)
        case .openURL(let string):
            if let url = URL(string: string) { NSWorkspace.shared.open(url) }
        case .macro(let id, _): runMacro(id: id)
        }
    }

    // MARK: Macros

    func cancelRunningMacro(showToast: Bool = false) {
        guard let task = macroTask else { return }
        task.cancel()
        macroTask = nil
        macroRunToken = nil
        runningMacroName = nil
        if showToast {
            toast(
                L10n.t(en: "Macro cancelled", de: "Makro abgebrochen", fr: "Macro annulée"),
                symbol: "stop.circle"
            )
        }
    }

    /// Runs a macro; pressing its trigger again while it runs cancels it.
    func runMacro(id: UUID, startDelay: Double = 0) {
        if macroTask != nil {
            cancelRunningMacro(showToast: true)
            return
        }
        guard let macro = settings.macros.first(where: { $0.id == id }) else { return }
        guard accessibilityGranted else {
            overlays.toast(
                L10n.t(
                    en: "Macros require Accessibility permission",
                    de: "Makros brauchen die Bedienungshilfen-Freigabe",
                    fr: "Les macros nécessitent l'autorisation Accessibilité"
                ),
                symbol: "lock.fill",
                duration: 2.5
            )
            return
        }
        guard !macro.steps.isEmpty else {
            toast(
                L10n.t(
                    en: "Macro “\(macro.name)” is empty",
                    de: "Makro „\(macro.name)“ ist leer",
                    fr: "La macro « \(macro.name) » est vide"
                ),
                symbol: "wand.and.stars"
            )
            return
        }
        let token = UUID()
        macroRunToken = token
        runningMacroName = macro.name
        toast(
            L10n.t(en: "Macro: \(macro.name)", de: "Makro: \(macro.name)", fr: "Macro : \(macro.name)"),
            symbol: "wand.and.stars"
        )
        DiagLog.write("Makro startet: \(macro.name) (\(macro.steps.count) Schritte)")
        macroTask = Task { @MainActor [weak self] in
            defer {
                if let self, self.macroRunToken == token {
                    self.macroTask = nil
                    self.macroRunToken = nil
                    self.runningMacroName = nil
                }
            }
            if startDelay > 0 { try? await Task.sleep(for: .seconds(startDelay)) }
            guard let self, !Task.isCancelled, !self.unlock.isScreenLocked, self.mode == .desktop, self.accessibilityGranted else { return }
            await self.runSteps(macro.steps, depth: 0)
            if !Task.isCancelled && !self.unlock.isScreenLocked && self.mode == .desktop && self.accessibilityGranted && self.macroRunToken == token {
                self.haptic(.macroDone)
            }
        }
    }

    private func runSteps(_ steps: [MacroStep], depth: Int) async {
        for step in steps {
            if Task.isCancelled || unlock.isScreenLocked || mode != .desktop || !accessibilityGranted { return }
            switch step {
            case .delay(let ms):
                try? await Task.sleep(for: .milliseconds(max(0, min(ms, 60_000))))
            case .text(let text):
                synth.type(text: text, maxUnitsPerEvent: 1)
                try? await Task.sleep(for: .milliseconds(40))
            case .action(.macro(let innerID, _)):
                // Nested macros (max. 3 levels, no infinite loops)
                guard depth < 3, let inner = settings.macros.first(where: { $0.id == innerID }) else { continue }
                await runSteps(inner.steps, depth: depth + 1)
            case .action(let action):
                if action.isMomentary, let button = Self.mouseButton(for: action) {
                    synth.click(button)
                } else {
                    perform(action)
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private static func mouseButton(for action: DesktopAction) -> CGMouseButton? {
        switch action {
        case .leftClick: return .left
        case .rightClick: return .right
        case .middleClick: return .center
        default: return nil
        }
    }

    /// Starts recording keystrokes/app switches into the given macro (replaces its steps on stop).
    func startMacroRecording(into id: UUID) {
        guard accessibilityGranted else {
            overlays.toast(
                L10n.t(
                    en: "Recording requires Accessibility permission",
                    de: "Aufnahme braucht die Bedienungshilfen-Freigabe",
                    fr: "L'enregistrement nécessite l'autorisation Accessibilité"
                ),
                symbol: "lock.fill",
                duration: 2.5
            )
            return
        }
        if recordingMacroID != nil { stopMacroRecording() }
        recordingMacroID = id
        recordedStepCount = 0
        macroRecorder.onChange = { [weak self] in
            guard let self else { return }
            self.recordedStepCount = self.macroRecorder.steps.count
        }
        macroRecorder.start()
        overlays.toast(
            L10n.t(
                en: "Macro recording active – switch to the target app and go",
                de: "Makro-Aufnahme läuft – wechsle zur Ziel-App und leg los",
                fr: "Enregistrement de macro en cours – passez à l'app cible et commencez"
            ),
            symbol: "record.circle",
            duration: 3
        )
    }

    func stopMacroRecording(discard: Bool = false) {
        guard let id = recordingMacroID else { return }
        let steps = macroRecorder.stop()
        recordingMacroID = nil
        recordedStepCount = 0
        if !discard && !steps.isEmpty {
            update { s in
                if let i = s.macros.firstIndex(where: { $0.id == id }) { s.macros[i].steps = steps }
            }
        }
        if !discard {
            let countLabel = steps.count == 1
                ? L10n.t(en: "1 step", de: "1 Schritt", fr: "1 étape")
                : L10n.t(en: "\(steps.count) steps", de: "\(steps.count) Schritte", fr: "\(steps.count) étapes")
            overlays.toast(
                L10n.t(
                    en: "Recording stopped: \(countLabel)",
                    de: "Aufnahme gestoppt: \(countLabel)",
                    fr: "Enregistrement arrêté : \(countLabel)"
                ),
                symbol: "stop.circle",
                duration: 2
            )
        }
    }

    func deleteMacro(id: UUID) {
        if recordingMacroID == id {
            stopMacroRecording(discard: true)
        }
        update { s in
            s.macros.removeAll { $0.id == id }
            s.syncMacroReferences()
        }
    }

    // MARK: Voice commands

    /// Executes a recognized voice command. Returns a short label for the HUD, or nil if it couldn't be done
    /// (the caller then types the text instead).
    private func executeVoiceCommand(_ command: VoiceCommand) -> String? {
        switch command {
        case .action(let action):
            perform(action)
            return action.shortLabel
        case .runMacro(let id):
            let name = settings.macros.first(where: { $0.id == id })?.name
                ?? L10n.t(en: "Macro", de: "Makro", fr: "Macro")
            runMacro(id: id)
            return L10n.t(en: "Macro: \(name)", de: "Makro: \(name)", fr: "Macro : \(name)")
        case .open(let name):
            if let url = AppFinder.find(name) {
                launch(path: url.path)
                let appName = url.deletingPathExtension().lastPathComponent
                return L10n.t(en: "Open \(appName)", de: "Öffne \(appName)", fr: "Ouvrir \(appName)")
            }
            if let site = VoiceCommandParser.websiteURL(for: name) {
                NSWorkspace.shared.open(site)
                let host = site.host ?? name
                return L10n.t(en: "Open \(host)", de: "Öffne \(host)", fr: "Ouvrir \(host)")
            }
            return nil
        case .webSearch(let query):
            guard let url = VoiceCommandParser.searchURL(for: query) else { return nil }
            NSWorkspace.shared.open(url)
            return L10n.t(en: "Search: \(query)", de: "Suche: \(query)", fr: "Recherche : \(query)")
        }
    }

    private func openSystemApp(_ path: String, fallback: KeyCombo) {
        if FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
        } else {
            synth.press(fallback)
        }
    }

    private func launch(path: String) {
        let url = URL(fileURLWithPath: path)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config)
        let appName = url.deletingPathExtension().lastPathComponent
        toast(
            L10n.t(en: "Opening \(appName)", de: "Öffne \(appName)", fr: "Ouverture de \(appName)"),
            symbol: "arrow.up.forward.app"
        )
    }

    // MARK: Sticks

    private func handleSticks(snap: GamepadSnapshot, now: TimeInterval, dt: Double) {
        let cursorStick = settings.swapSticks ? snap.rightStick : snap.leftStick
        let scrollStick = settings.swapSticks ? snap.leftStick : snap.rightStick
        let layerHeld = snap.pressed.contains(desktopLayerButton)

        // Analog precision / turbo from triggers (not while the L1 layer uses them)
        var precision = 0.0, turbo = 0.0
        if !layerHeld {
            for (button, value) in [(ControllerButton.l2, snap.l2), (.r2, snap.r2)] {
                switch effectiveBinding(for: button).tap {
                case .precisionCursor: precision = max(precision, value)
                case .turboCursor: turbo = max(turbo, value)
                default: break
                }
            }
        }

        let magnitude = (cursorStick.x * cursorStick.x + cursorStick.y * cursorStick.y).squareRoot()
        if magnitude > 0.95 {
            if rimSince == nil { rimSince = now }
        } else {
            rimSince = nil
        }
        let multiplier = StickMath.speedMultiplier(precision: precision, turbo: turbo, settings: settings)
        let velocity = StickMath.cursorVelocity(
            x: cursorStick.x, y: cursorStick.y,
            settings: settings,
            speedMultiplier: multiplier,
            rimTime: rimSince.map { now - $0 } ?? 0
        )
        let moveOutcome = synth.moveCursor(dx: velocity.dx * dt, dy: velocity.dy * dt)
        handleCursorEdgeHaptic(moveOutcome, now: now)

        // Scroll stick (or volume while L1 is held)
        let dz = StickMath.applyDeadzone(x: scrollStick.x, y: scrollStick.y, deadzone: max(settings.deadzone, 0.18))
        if layerHeld {
            if lastScrollTarget.x != 0 || lastScrollTarget.y != 0 {
                scroller.stop()
                lastScrollTarget = (0, 0)
            }
            if abs(dz.y) > 0.5 && now >= volumeRepeatAt {
                synth.media(dz.y > 0 ? .volumeUp : .volumeDown)
                volumeRepeatAt = now + 0.16
                layerState.markUsedAsModifier()
            }
            return
        }
        let curved = StickMath.applyCurve(x: dz.x, y: dz.y, exponent: settings.scrollCurve)
        // Target velocity in px/s – the SmoothScroller turns it into evenly paced trackpad events
        var vy = curved.y * settings.scrollSpeed
        var vx = -curved.x * settings.scrollSpeed
        for (button, value) in [(ControllerButton.l2, snap.l2), (.r2, snap.r2)] where !triggerChordActive {
            let speed = StickMath.triggerScrollSpeed(value: value, maxSpeed: settings.triggerScrollSpeed)
            switch effectiveBinding(for: button).tap {
            case .analogScrollUp: vy += speed
            case .analogScrollDown: vy -= speed
            default: break
            }
        }
        if settings.invertScrollY { vy = -vy }
        if settings.invertScrollX { vx = -vx }
        if vx != 0 || vy != 0 || lastScrollTarget.x != 0 || lastScrollTarget.y != 0 {
            scroller.setTarget(x: vx, y: vy)
            lastScrollTarget = (vx, vy)
        }
    }

    /// L2 + R2 together = Return. Only when both triggers scroll analog (so remapped triggers keep working),
    /// not while L1 (layer: zoom) is held. Fires once per chord; scrolling stays off until both are released.
    private func handleTriggerChord(snap: GamepadSnapshot) {
        let l2Down = snap.pressed.contains(.l2), r2Down = snap.pressed.contains(.r2)
        if triggerChordActive {
            if !l2Down && !r2Down { triggerChordActive = false }
            return
        }
        guard settings.triggerChordEnter, l2Down, r2Down,
              !snap.pressed.contains(desktopLayerButton) else { return }
        let analog: Set<DesktopAction> = [.analogScrollUp, .analogScrollDown]
        guard analog.contains(effectiveBinding(for: .l2).tap), analog.contains(effectiveBinding(for: .r2).tap) else { return }
        triggerChordActive = true
        consumed.markConsumed([.l2, .r2])
        scroller.stop()
        lastScrollTarget = (0, 0)
        synth.press(KeyCodes.returnKey)
        haptic(.confirm)
    }

    // MARK: Touchpad

    private func handleTouchpad(snap: GamepadSnapshot, now: TimeInterval) {
        guard let t1 = snap.touch1 else {
            lastTouch = nil
            touchWasTwoFinger = false
            return
        }
        let twoFinger = snap.touch2 != nil
        defer {
            lastTouch = t1
            touchWasTwoFinger = twoFinger
        }
        // Finger count changed → re-anchor to avoid jumps
        guard let last = lastTouch, twoFinger == touchWasTwoFinger else { return }
        let dx = t1.x - last.x
        let dy = t1.y - last.y
        guard abs(dx) < 0.5, abs(dy) < 0.5 else { return } // ignore glitches

        if twoFinger {
            var sy = -dy * 1600 * settings.touchpadSensitivity
            var sx = dx * 1600 * settings.touchpadSensitivity
            if settings.invertScrollY { sy = -sy }
            if settings.invertScrollX { sx = -sx }
            synth.scroll(dx: sx, dy: sy)
        } else {
            let speed = (dx * dx + dy * dy).squareRoot()
            let accel = 1.0 + min(speed * 30, 2.0)
            let scale = 620.0 * settings.touchpadSensitivity * accel
            let moveOutcome = synth.moveCursor(dx: dx * scale, dy: -dy * scale)
            handleCursorEdgeHaptic(moveOutcome, now: now)
        }
    }

    // MARK: App switcher

    private func handleAppSwitcherTimeout(snap: GamepadSnapshot, now: TimeInterval) {
        guard synth.isHoldingCommand else { return }
        let switcherButtonHeld = snap.pressed.contains { button in
            let b = effectiveBinding(for: button)
            return isSwitcher(b.tap) || isSwitcher(b.hold) || isSwitcher(b.layer)
        }
        if !switcherButtonHeld && now >= switcherDeadline {
            synth.releaseHeldCommand()
        }
    }

    // MARK: Overlays

    private func openOverlay(_ screen: OverlayModel.Screen) {
        releaseEverything()
        overlayNavRepeater.reset()
        let model = overlays.model
        switch screen {
        case .keyboard:
            model.kbRow = 1; model.kbCol = 0; model.kbSymbols = false; model.kbShift = false
            resetKeyboardWord()
        case .quickMenu:
            model.quickTiles = buildQuickTiles()
            model.gridIndex = 0
        case .gameHub:
            model.gridIndex = 0
            model.gamesLoading = model.games.isEmpty
            Task { [weak self] in
                guard let self else { return }
                let games = await self.library.scan()
                self.overlays.model.games = games
                self.overlays.model.gamesLoading = false
                if self.overlays.model.screen == .gameHub {
                    if !games.isEmpty {
                        self.overlays.model.gridIndex = min(self.overlays.model.gridIndex, games.count - 1)
                    } else {
                        self.overlays.model.gridIndex = 0
                    }
                    self.overlays.relayout()
                }
            }
        case .cheatSheet:
            refreshCheatSheetModel()
        case .radialMenu:
            model.radialItems = DesktopControlSettings.completeRadialItems(settings.radialItems)
            model.radialSelectedIndex = nil
        case .none:
            break
        }
        guard overlays.show(screen) else { return }
        haptic(.click)
    }

    private func openRadialMenu(triggerButton: ControllerButton?) {
        guard mode == .desktop, !unlock.isScreenLocked, accessibilityGranted,
              controllerInfo != nil || !hidButtons.isEmpty else {
            DiagLog.write("Radial-Menü blockiert · Modus \(mode.rawValue) · gesperrt \(unlock.isScreenLocked) · Bedienungshilfen \(accessibilityGranted) · Controller \(controllerInfo != nil)")
            return
        }
        releaseEverything()
        overlayNavRepeater.reset()
        radialHapticAt = 0
        let model = overlays.model
        model.radialItems = DesktopControlSettings.completeRadialItems(settings.radialItems)
        model.radialSelectedIndex = nil
        model.radialHoldMode = triggerButton != nil
        let shown = overlays.show(.radialMenu)
        DiagLog.write("Radial-Menü öffnen (Auslöser \(triggerButton?.rawValue ?? "Tipp")) · sichtbar: \(shown)")
        guard shown else {
            radialTriggerButton = nil
            return
        }
        radialTriggerButton = triggerButton
        haptic(.click)
    }

    private func refreshCheatSheetModel() {
        overlays.model.cheatSheet = CheatSheetPresentation.build(
            settings: settings,
            frontmostBundleID: frontmostBundleID,
            frontmostAppName: frontmostName
        )
    }

    private func closeOverlay() {
        overlays.hide()
        radialTriggerButton = nil
        radialHapticAt = 0
        edgeHapticTracker.reset()
        overlayNavRepeater.reset()
        resetKeyboardWord()
        repeatAction.removeAll()
        nextRepeat.removeAll()
        consumed.consumeCurrentlyHeld(currentPressed) // swallow the closing press
    }

    private func buildQuickTiles() -> [QuickMenuTile] {
        var tiles: [QuickMenuTile] = [
            QuickMenuTile(id: "hub", title: L10n.t(en: "Game Hub", de: "Spiele-Hub", fr: "Hub de jeux"), symbol: "square.grid.3x3.fill", kind: .action(.gameHub)),
            QuickMenuTile(id: "kbd", title: L10n.t(en: "Keyboard", de: "Tastatur", fr: "Clavier"), symbol: "keyboard", kind: .action(.onScreenKeyboard)),
            QuickMenuTile(id: "mc", title: "Mission Control", symbol: "rectangle.3.group", kind: .action(.missionControl)),
            QuickMenuTile(id: "game", title: mode == .game ? Mode.desktop.displayName : Mode.game.displayName, symbol: "gamecontroller.fill", kind: .action(.toggleGameMode)),
            QuickMenuTile(id: "dict", title: L10n.t(en: "Voice Input", de: "Spracheingabe", fr: "Dictée vocale"), symbol: "mic.fill", kind: .action(.voiceInput)),
            QuickMenuTile(id: "play", title: L10n.t(en: "Play / Pause", de: "Play / Pause", fr: "Lecture / Pause"), symbol: "playpause.fill", kind: .action(.media(.playPause))),
            QuickMenuTile(id: "mute", title: L10n.t(en: "Mute / Unmute", de: "Ton aus/an", fr: "Son muet/actif"), symbol: "speaker.slash.fill", kind: .action(.media(.mute))),
            QuickMenuTile(id: "shot", title: L10n.t(en: "Screenshot", de: "Bildschirmfoto", fr: "Capture d'écran"), symbol: "camera.viewfinder", kind: .action(.screenshotTool)),
            QuickMenuTile(id: "map", title: L10n.t(en: "Button Map", de: "Belegung", fr: "Attribution"), symbol: "list.bullet.rectangle", kind: .action(.cheatSheet)),
            QuickMenuTile(id: "dash", title: "DualSenseMac", symbol: "slider.horizontal.3", kind: .openDashboard)
        ]
        for item in settings.quickLaunch where FileManager.default.fileExists(atPath: item.path) {
            tiles.append(QuickMenuTile(id: item.id.uuidString, title: item.name, symbol: "app", kind: .app(path: item.path)))
        }
        tiles.append(QuickMenuTile(id: "lock", title: L10n.t(en: "Lock Screen", de: "Sperren", fr: "Verrouiller"), symbol: "lock.fill", kind: .action(.lockScreen)))
        return tiles
    }

    private func handleOverlay(snap: GamepadSnapshot, justPressed: Set<ControllerButton>, justReleased: Set<ControllerButton>, now: TimeInterval, dt: Double) {
        let model = overlays.model
        let fresh = justPressed.subtracting(consumed.buttons)

        if model.screen == .radialMenu {
            handleRadialMenu(snap: snap, fresh: fresh, now: now)
            return
        }

        // Navigation: D-pad presses + stick flicks with accelerating repeat
        var freshDir = OverlayNavigationDirection.zero
        if fresh.contains(.dpadLeft) { freshDir.dx = -1 }
        if fresh.contains(.dpadRight) { freshDir.dx = 1 }
        if fresh.contains(.dpadUp) { freshDir.dy = -1 }
        if fresh.contains(.dpadDown) { freshDir.dy = 1 }

        let dpadHeld = snap.pressed.subtracting(consumed.buttons).intersection([.dpadLeft, .dpadRight, .dpadUp, .dpadDown])
        let navStick = settings.swapSticks ? snap.rightStick : snap.leftStick
        let stick = StickMath.applyDeadzone(x: navStick.x, y: navStick.y, deadzone: 0.5)
        var heldDir = OverlayNavigationDirection.zero
        if !dpadHeld.isEmpty {
            if dpadHeld.contains(.dpadLeft) { heldDir.dx = -1 } else if dpadHeld.contains(.dpadRight) { heldDir.dx = 1 }
            if dpadHeld.contains(.dpadUp) { heldDir.dy = -1 } else if dpadHeld.contains(.dpadDown) { heldDir.dy = 1 }
        } else if abs(stick.x) > abs(stick.y) {
            heldDir.dx = stick.x > 0 ? 1 : (stick.x < 0 ? -1 : 0)
        } else if stick.y != 0 {
            heldDir.dy = stick.y > 0 ? -1 : 1
        }
        let nav = overlayNavRepeater.step(freshDirection: freshDir, heldDirection: heldDir, now: now)

        switch model.screen {
        case .keyboard:
            if !nav.isZero { model.moveKeyboard(dx: nav.dx, dy: nav.dy); haptic(.tick) }
            if fresh.contains(.cross) { pressKeyboardKey(model.selectedKey) }
            if fresh.contains(.square) {
                synth.press(KeyCodes.delete)
                if keyboardWordTracker.backspace() { refreshKeyboardSuggestions() }
                haptic(.tick)
                repeatAction[.square] = .backspace
                nextRepeat[.square] = now + 0.4
            }
            if fresh.contains(.triangle) {
                synth.press(KeyCodes.space)
                resetKeyboardWord()
                haptic(.tick)
            }
            if fresh.contains(.r2) || fresh.contains(.options) {
                synth.press(KeyCodes.returnKey)
                resetKeyboardWord()
                haptic(.confirm)
            }
            if fresh.contains(.l1) { pressKeyboardKey(.shift) }
            if fresh.contains(.r1) {
                model.kbSymbols.toggle()
                model.kbCol = min(model.kbCol, model.keyboardRows[model.kbRow].count - 1)
                haptic(.tick)
            }
            if fresh.contains(.l2) {
                if let suggestion = model.kbSuggestions.first,
                   let replacement = keyboardWordTracker.acceptSuggestion(suggestion) {
                    for _ in 0..<replacement.backspaceCount {
                        synth.press(KeyCodes.delete)
                    }
                    synth.type(text: replacement.textToInsert, maxUnitsPerEvent: 1)
                    if model.kbShift && !model.kbCapsLock { model.kbShift = false }
                    overlays.model.kbCurrentWord = ""
                    overlays.model.kbSuggestions = []
                    haptic(.click)
                } else {
                    synth.press(KeyCodes.leftArrow)
                    resetKeyboardWord()
                    haptic(.tick)
                }
            }
            if fresh.contains(.l3) || fresh.contains(.mute) {
                let voiceButton: ControllerButton = fresh.contains(.mute) ? .mute : .l3
                closeOverlay()
                // Preserve physical push-to-talk / toggle handoff so releasing L3/Mute stops recording.
                consumed.remove(voiceButton)
                voiceBegin(for: voiceButton)
                activeMomentary[voiceButton] = .voiceInput
                return
            }
            if fresh.contains(.circle) || fresh.contains(.ps) { closeOverlay(); return }
            // Backspace auto-repeat
            if snap.pressed.contains(.square), let at = nextRepeat[.square], now >= at {
                synth.press(KeyCodes.delete)
                if keyboardWordTracker.backspace() { refreshKeyboardSuggestions() }
                nextRepeat[.square] = now + 0.06
            }
            if justReleased.contains(.square) { nextRepeat[.square] = nil; repeatAction[.square] = nil }
            // Keep mouse + scrolling available via touchpad and right stick
            handleTouchpad(snap: snap, now: now)
            let scrollStick = settings.swapSticks ? snap.leftStick : snap.rightStick
            let dz = StickMath.applyDeadzone(x: scrollStick.x, y: scrollStick.y, deadzone: 0.15)
            let sx = -dz.x * settings.scrollSpeed * dt * (settings.invertScrollX ? -1 : 1)
            let sy = dz.y * settings.scrollSpeed * dt * (settings.invertScrollY ? -1 : 1)
            synth.scroll(dx: sx, dy: sy)

        case .quickMenu, .gameHub:
            if !nav.isZero { model.moveGrid(dx: nav.dx, dy: nav.dy); haptic(.tick) }
            if fresh.contains(.cross) {
                let index = model.gridIndex
                let isHub = model.screen == .gameHub
                closeOverlay()
                if isHub {
                    if model.games.indices.contains(index) {
                        let game = model.games[index]
                        pendingGameLaunch = (URL(fileURLWithPath: game.path).standardizedFileURL.path, ProcessInfo.processInfo.systemUptime + 20)
                        launch(path: game.path)
                        manualOverride = .game
                        recomputeMode()
                    }
                } else if model.quickTiles.indices.contains(index) {
                    switch model.quickTiles[index].kind {
                    case .action(let action): perform(action)
                    case .app(let path): launch(path: path)
                    case .openDashboard: onOpenDashboard?()
                    }
                }
                return
            }
            if fresh.contains(.circle) || fresh.contains(.ps) || fresh.contains(.triangle) {
                closeOverlay()
            }

        case .cheatSheet:
            if !fresh.isEmpty { closeOverlay() }

        case .radialMenu:
            break

        case .none:
            break
        }
    }

    private func handleRadialMenu(snap: GamepadSnapshot, fresh: Set<ControllerButton>, now: TimeInterval) {
        let model = overlays.model

        // Escape path: ○ cancels without executing any segment.
        if fresh.contains(.circle) {
            closeOverlay()
            return
        }

        if let trigger = radialTriggerButton {
            if !snap.pressed.contains(trigger) {
                if model.radialSelectedIndex != nil {
                    confirmRadialSelection()
                } else {
                    // Released without pointing anywhere → menu stays open until you pick (✕ / R3) or cancel (○)
                    radialTriggerButton = nil
                    model.radialHoldMode = false
                }
                return
            }
        } else {
            if fresh.contains(.cross) || fresh.contains(.r3) {
                confirmRadialSelection()
                return
            }
            if fresh.contains(.ps) {
                closeOverlay()
                return
            }
        }

        let radialStick = RadialMenuMath.selectionStick(
            left: snap.leftStick,
            right: snap.rightStick,
            swapSticks: settings.swapSticks
        )
        let newIndex = RadialMenuMath.nextSegmentIndex(
            x: radialStick.x,
            y: radialStick.y,
            currentIndex: model.radialSelectedIndex
        )
        if newIndex != model.radialSelectedIndex {
            model.radialSelectedIndex = newIndex
            if newIndex != nil && now >= radialHapticAt {
                radialHapticAt = now + 0.055
                haptic(.tick)
            }
        }
    }

    private func confirmRadialSelection() {
        let selected = overlays.model.radialSelectedIndex
        closeOverlay()
        guard let idx = selected else { return }
        let items = DesktopControlSettings.completeRadialItems(settings.radialItems)
        guard items.indices.contains(idx) else { return }
        let action = items[idx].action
        guard action != .none && action.isAllowedInRadial else { return }
        perform(action)
        if overlays.model.screen == .none && mode == .desktop && !actionHasDedicatedHaptic(action) {
            haptic(.click)
        }
    }

    private func resetKeyboardWord() {
        keyboardWordTracker.reset()
        overlays.model.kbCurrentWord = ""
        overlays.model.kbSuggestions = []
    }

    private func refreshKeyboardSuggestions() {
        let word = keyboardWordTracker.currentWord
        overlays.model.kbCurrentWord = word
        guard !word.isEmpty else {
            overlays.model.kbSuggestions = []
            return
        }
        // NSSpellChecker.shared must only be accessed on the main thread (engine is @MainActor).
        let range = NSRange(location: 0, length: (word as NSString).length)
        let spellLanguage: String = switch L10n.current {
        case .en: "en"
        case .de: "de"
        case .fr: "fr"
        }
        let raw = NSSpellChecker.shared.completions(
            forPartialWordRange: range,
            in: word,
            language: spellLanguage,
            inSpellDocumentWithTag: 0
        ) ?? []
        overlays.model.kbSuggestions = keyboardWordTracker.filteredSuggestions(from: raw)
    }

    private func pressKeyboardKey(_ key: OnScreenKeyboardLayout.Key?) {
        guard let key else { return }
        let model = overlays.model
        switch key {
        case .character(let c):
            haptic(.tick)
            let upper = (model.kbShift || model.kbCapsLock) && !model.kbSymbols
            let typed = upper ? c.uppercased() : c
            synth.type(text: typed)
            model.kbLastTyped = c
            if model.kbShift && !model.kbCapsLock { model.kbShift = false }
            keyboardWordTracker.append(typed)
            refreshKeyboardSuggestions()
        case .backspace:
            haptic(.tick)
            synth.press(KeyCodes.delete)
            if keyboardWordTracker.backspace() { refreshKeyboardSuggestions() }
        case .space:
            haptic(.tick)
            synth.press(KeyCodes.space)
            resetKeyboardWord()
        case .enter:
            haptic(.confirm)
            synth.press(KeyCodes.returnKey)
            resetKeyboardWord()
        case .shift:
            haptic(.tick)
            if model.kbCapsLock {
                model.kbCapsLock = false; model.kbShift = false
            } else if model.kbShift {
                model.kbCapsLock = true
            } else {
                model.kbShift = true
            }
        case .symbols:
            haptic(.tick)
            model.kbSymbols.toggle()
            model.kbCol = min(model.kbCol, model.keyboardRows[model.kbRow].count - 1)
        case .left:
            haptic(.tick)
            synth.press(KeyCodes.leftArrow)
            resetKeyboardWord()
        case .right:
            haptic(.tick)
            synth.press(KeyCodes.rightArrow)
            resetKeyboardWord()
        case .tab:
            haptic(.tab)
            synth.press(KeyCodes.tab)
            resetKeyboardWord()
        case .dictation: closeOverlay(); perform(.voiceInput)
        case .close: haptic(.tick); closeOverlay()
        }
    }

    // MARK: Voice input (local Whisper)

    /// Press: start recording immediately – or, if a recording is already running, stop & transcribe it.
    private func voiceBegin(for button: ControllerButton? = nil) {
        let now = ProcessInfo.processInfo.systemUptime
        let label = button?.rawValue ?? "ui"
        DiagLog.write("voiceBegin (\(label)) · state \(voice.state) · Mikro-UID \(settings.voiceInputDeviceUID.isEmpty ? "Standard" : settings.voiceInputDeviceUID)")
        switch voiceTrigger.handlePress(
            button: button,
            isRecording: voice.state == .recording,
            isBusy: voice.state == .transcribing || voiceStarting,
            now: now
        ) {
        case .stopRecording:
            finishVoice(typeResult: true)
        case .ignore:
            return
        case .startRecording:
            voiceError = nil
            voicePendingStop = false
            if VoiceInputService.micAuthorized {
                do {
                    try voice.startRecording(deviceUID: settings.voiceInputDeviceUID)
                    DiagLog.write("Aufnahme läuft")
                    voiceState = .recording
                    haptic(.voiceStart, isVoiceContext: true)
                    overlays.toast(
                        L10n.t(
                            en: "Listening …  (release or press again = done)",
                            de: "Ich höre zu …  (loslassen oder nochmal drücken = fertig)",
                            fr: "J'écoute …  (relâcher ou appuyer à nouveau = terminé)"
                        ),
                        symbol: "mic.fill",
                        duration: 120
                    )
                } catch {
                    voiceTrigger.reset()
                    DiagLog.write("Aufnahme-Start FEHLER: \(error.localizedDescription)")
                    voiceError = error.localizedDescription
                    haptic(.error, isVoiceContext: true)
                    overlays.toast(error.localizedDescription, symbol: "mic.slash.fill", duration: 3.5)
                }
            } else {
                voiceStarting = true
                voiceSessionID &+= 1
                let session = voiceSessionID
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    defer { self.voiceStarting = false }
                    do {
                        try await self.voice.start(deviceUID: self.settings.voiceInputDeviceUID)
                        guard self.voiceSessionID == session, self.mode == .desktop, !self.unlock.isScreenLocked else {
                            self.voice.cancel()
                            self.voiceState = .idle
                            self.voicePendingStop = false
                            self.voiceTrigger.reset()
                            return
                        }
                        DiagLog.write("Aufnahme läuft")
                        self.voiceState = .recording
                        self.haptic(.voiceStart, isVoiceContext: true)
                        self.overlays.toast(
                            L10n.t(
                                en: "Listening …  (release or press again = done)",
                                de: "Ich höre zu …  (loslassen oder nochmal drücken = fertig)",
                                fr: "J'écoute …  (relâcher ou appuyer à nouveau = terminé)"
                            ),
                            symbol: "mic.fill",
                            duration: 120
                        )
                        if self.voicePendingStop {
                            self.voicePendingStop = false
                            self.finishVoice(typeResult: true)
                        }
                    } catch {
                        self.voicePendingStop = false
                        self.voiceTrigger.reset()
                        DiagLog.write("Aufnahme-Start FEHLER: \(error.localizedDescription)")
                        self.voiceError = error.localizedDescription
                        self.haptic(.error, isVoiceContext: true)
                        self.overlays.toast(error.localizedDescription, symbol: "mic.slash.fill", duration: 3.5)
                    }
                }
            }
        }
    }

    /// Release: held ≥ 0.4 s → push-to-talk ends now; a short tap keeps recording until the next press.
    private func voiceEnd(for button: ControllerButton) {
        let now = ProcessInfo.processInfo.systemUptime
        switch voiceTrigger.handleRelease(button: button, now: now) {
        case .ignore:
            return
        case .keepRecordingToggle(let held):
            DiagLog.write("voiceEnd (\(button.rawValue)) · gehalten \(String(format: "%.2f", held)) s · state \(voice.state) → Toggle (läuft weiter)")
        case .stopRecording(let held):
            DiagLog.write("voiceEnd (\(button.rawValue)) · gehalten \(String(format: "%.2f", held)) s · state \(voice.state) → stoppe")
            if voice.state == .recording {
                finishVoice(typeResult: true)
            } else if voiceStarting {
                voicePendingStop = true
            }
        }
    }

    private func finishVoice(typeResult: Bool) {
        guard voice.state == .recording else { return }
        voiceTrigger.reset()
        voicePendingStop = false
        haptic(.voiceStop, isVoiceContext: true)
        overlays.toast(
            L10n.t(en: "Transcribing …", de: "Transkribiere …", fr: "Transcription …"),
            symbol: "waveform",
            duration: 60
        )
        voiceState = .transcribing
        let s = settings
        Task { @MainActor in
            defer { self.voiceState = .idle }
            do {
                let text = try await self.voice.stopAndTranscribe(
                    language: s.voiceLanguage,
                    modelPath: s.voiceModelPath,
                    prompt: s.voicePrompt,
                    fastMode: s.voiceFastMode
                )
                DiagLog.write("Transkript (Spitzenpegel \(String(format: "%.4f", self.voice.peakLevel))): „\(text)“ · tippe: \(typeResult && self.accessibilityGranted)")
                guard !text.isEmpty else {
                    self.haptic(.error, isVoiceContext: true)
                    self.overlays.toast(
                        L10n.t(en: "Nothing understood", de: "Nichts verstanden", fr: "Rien compris"),
                        symbol: "questionmark.bubble",
                        duration: 1.6
                    )
                    return
                }
                self.lastTranscript = text
                let canDeliver = typeResult && self.accessibilityGranted && !self.unlock.isScreenLocked && self.mode == .desktop
                if canDeliver && s.voiceCommandsEnabled,
                   let command = VoiceCommandParser.parse(text, macros: s.macros),
                   let label = self.executeVoiceCommand(command) {
                    DiagLog.write("Sprachbefehl: \(command) → \(label)")
                    self.overlays.toast("⌘ \(label)", symbol: "command.circle.fill", duration: 1.8)
                    return
                }
                if canDeliver {
                    let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"
                    DiagLog.write("Füge ein in: \(front)")
                    if self.overlays.model.screen == .keyboard {
                        self.resetKeyboardWord()
                    }
                    self.synth.paste(text: s.voicePressEnter ? text : text + " ", pressReturn: s.voicePressEnter)
                } else if typeResult {
                    self.overlays.dismissToast()
                    return
                }
                let preview = text.count > 60 ? String(text.prefix(60)) + "…" : text
                self.overlays.toast(
                    L10n.t(en: "“\(preview)”", de: "„\(preview)“", fr: "« \(preview) »"),
                    symbol: "checkmark.bubble.fill",
                    duration: 2.2
                )
            } catch {
                DiagLog.write("Transkription FEHLER: \(error.localizedDescription)")
                self.voiceError = error.localizedDescription
                self.haptic(.error, isVoiceContext: true)
                self.overlays.toast(error.localizedDescription, symbol: "exclamationmark.triangle.fill", duration: 3.5)
            }
        }
    }

    /// Records a short sample for the settings tab (transcript is shown, not typed).
    func testVoice(seconds: Double = 4) {
        DiagLog.write("Test-Button · state \(voice.state)")
        guard voice.state == .idle, !voiceStarting else { return }
        voiceStarting = true
        voiceSessionID &+= 1
        let session = voiceSessionID
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.voice.start(deviceUID: self.settings.voiceInputDeviceUID)
                self.voiceStarting = false
                guard self.voiceSessionID == session else {
                    self.voice.cancel()
                    self.voiceState = .idle
                    return
                }
                DiagLog.write("Test: Aufnahme läuft")
                self.voiceState = .recording
                self.haptic(.voiceStart, isVoiceContext: true)
                self.overlays.toast(
                    L10n.t(
                        en: "Test: speak now (\(Int(seconds)) s) …",
                        de: "Test: sprich jetzt (\(Int(seconds)) s) …",
                        fr: "Test : parlez maintenant (\(Int(seconds)) s) …"
                    ),
                    symbol: "mic.fill",
                    duration: seconds
                )
                try? await Task.sleep(for: .seconds(seconds))
                if self.voiceSessionID == session && self.voice.state == .recording {
                    self.finishVoice(typeResult: false)
                }
            } catch {
                self.voiceStarting = false
                DiagLog.write("Test: Start FEHLER: \(error.localizedDescription)")
                self.voiceError = error.localizedDescription
                self.haptic(.error, isVoiceContext: true)
                self.overlays.toast(error.localizedDescription, symbol: "mic.slash.fill", duration: 3.5)
            }
        }
    }

    private func cancelVoiceRecording() {
        voiceSessionID &+= 1
        voiceTrigger.reset()
        voicePendingStop = false
        if voice.state == .recording || voiceState == .recording {
            voice.cancel()
            voiceState = .idle
            overlays.dismissToast()
        }
    }

    // MARK: Helpers

    /// Neutralizes held repeats, pending holds, and changed trigger scrolling only for buttons whose
    /// effective binding actually changed across an app/profile switch. Already-active momentary actions
    /// (e.g. dragging an inactive window with `leftClick`, or active Push-to-Talk) stay tracked in
    /// `activeMomentary` so releasing the button cleanly ends the original action without firing the new binding.
    private func releaseForChangedBindings(_ changedButtons: Set<ControllerButton>) {
        guard !changedButtons.isEmpty else { return }
        if changedButtons.contains(.l2) || changedButtons.contains(.r2) {
            scroller.stop()
            lastScrollTarget = (0, 0)
        }
        for button in changedButtons {
            if repeatAction.removeValue(forKey: button) != nil {
                nextRepeat[button] = nil
                consumed.markConsumed(button)
            }
            if activeMomentary[button] == nil {
                if pressStart.removeValue(forKey: button) != nil {
                    consumed.markConsumed(button)
                }
                holdFired.remove(button)
            }
        }
        if changedButtons.contains(desktopLayerButton) {
            layerState.reset()
        }
    }

    private func releaseEverything(controllerDisconnected: Bool = false) {
        scroller.stop()
        lastScrollTarget = (0, 0)
        synth.releaseAllButtons()
        activeMomentary.removeAll()
        repeatAction.removeAll()
        nextRepeat.removeAll()
        if controllerDisconnected {
            currentPressed.removeAll()
            consumed.clearAll()
        } else {
            // Only currently held buttons must be released before they can fire again (never already-released ones).
            consumed.consumeCurrentlyHeld(currentPressed)
        }
        pressStart.removeAll()
        holdFired.removeAll()
        layerState.reset()
        radialTriggerButton = nil
        radialHapticAt = 0
        edgeHapticTracker.reset()
        overlayNavRepeater.reset()
        resetKeyboardWord()
        cancelVoiceRecording()
    }

    private func toast(_ text: String, symbol: String) {
        guard settings.showHUD else { return }
        overlays.toast(text, symbol: symbol)
    }

    private func handleCursorEdgeHaptic(_ outcome: InputSynthesizer.CursorMoveOutcome, now: TimeInterval) {
        guard outcome.moved else { return }
        if edgeHapticTracker.recordMove(dx: outcome.dx, dy: outcome.dy, clampedEdges: outcome.clampedEdges, now: now) {
            haptic(.edge)
        }
    }

    private func actionHasDedicatedHaptic(_ action: DesktopAction) -> Bool {
        switch action {
        case .enter, .tabKey, .voiceInput, .toggleGameMode, .radialMenu,
             .onScreenKeyboard, .quickMenu, .gameHub, .cheatSheet, .doubleClick:
            return true
        default:
            return false
        }
    }

    private func haptic(_ pattern: HapticPattern, isVoiceContext: Bool = false) {
        if mode == .game && pattern != .modeSwitch { return }
        guard settings.shouldPlayHaptic(pattern, isVoiceContext: isVoiceContext) else { return }
        onHaptic?(pattern)
    }
}

private extension InputSynthesizer {
    /// fn-modified key press (e.g. fn+N = Mitteilungszentrale on recent macOS).
    func press(_ code: UInt16, function: Bool) {
        key(code, down: true, flags: function ? .maskSecondaryFn : [])
        key(code, down: false, flags: function ? .maskSecondaryFn : [])
    }
}


/// Small rolling diagnostics log: ~/Library/Logs/DualSenseMac/diagnose.log (max 2 × 200 KB, non-blocking).
enum DiagLog {
    private static let queue = DispatchQueue(label: "de.dualsensemac.diaglog", qos: .utility)
    private static let maxBytes = 200_000

    static let url: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DualSenseMac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("diagnose.log")
    }()

    private static var backupURL: URL {
        url.deletingLastPathComponent().appendingPathComponent("diagnose.log.1")
    }

    static func write(_ line: String) {
        let stamp = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withTime, .withColonSeparatorInTime])
        let entry = "\(stamp) \(line)\n"
        queue.async {
            writeSync(entry)
        }
    }

    private static func writeSync(_ entry: String) {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        if let attrs = try? fm.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int, size > maxBytes {
            try? fm.removeItem(at: backupURL)
            try? fm.moveItem(at: url, to: backupURL)
        }
        let data = Data(entry.utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
}
