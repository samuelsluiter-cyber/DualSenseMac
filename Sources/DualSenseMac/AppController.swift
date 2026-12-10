import Foundation
import SwiftUI
import AppKit
import DualSenseMacCore

@MainActor
@Observable
public final class AppController {
    // Persistent store
    public var store: ProfileStoreData

    // Live statuses
    public var hidStatus = DualSenseHIDManager.DeviceStatus()
    /// Lightweight properties for the menu bar and sidebar/overview cards so trigger movement (30 Hz) never forces redraws.
    public private(set) var hidConnected: Bool = false
    public private(set) var hidModel: ControllerModel = .dualSense
    public private(set) var hidTransport: ConnectionTransport = .unknown
    public private(set) var hidIsCharging: Bool = false
    public private(set) var menuBarBatteryPercent: Int = 0
    public var audioStatus = AudioHapticsEngine.Status()
    public var wineSnapshot = WineGameDetector.DetectionSnapshot()
    public var udpStatus = UDPModBridge.Status()

    // Runtime state
    public var globalPassthroughPaused: Bool = false
    public var udpOverrideActive: Bool = false
    public var lastAutoSwitchedTarget: String? = nil
    public var statusBannerMessage: String? = nil

    private let hidManager = DualSenseHIDManager()
    private let audioEngine = AudioHapticsEngine()
    private let wineDetector = WineGameDetector()
    private let udpBridge = UDPModBridge()

    /// Full Mac control via DualSense / DualShock 4 (cursor, shortcuts, overlays, game mode).
    let desktop = DesktopControlEngine()
    @ObservationIgnored private lazy var hapticPlayer = HapticPlayer(
        hidManager: hidManager,
        gamepadInput: desktop.input,
        isHIDConnected: { [weak self] in self?.hidStatus.connected ?? false }
    )
    @ObservationIgnored private var lowBatteryTracker = LowBatteryHapticTracker()
    /// Set by the SwiftUI app so overlays can bring the dashboard window back.
    var openDashboardAction: (() -> Void)?

    private var udpOverrideState: DualSenseOutputState?
    private var lastMatchedGameKey: String = ""
    private var saveWorkItem: DispatchWorkItem?
    private var hidStreamContinuation: AsyncStream<DualSenseHIDManager.DeviceStatus>.Continuation?
    private var hidConsumerTask: Task<Void, Never>?
    private var hasShutDown = false

    public init() {
        self.store = ProfilePersistence.load()
        VoiceInputService.cleanupOrphansOnLaunch()
        setupCallbacks()
        startEngines()
        setupDesktopControl()
    }

    /// True when any controller (HID DualSense or GameController DualShock 4 / other) is available.
    public var anyControllerConnected: Bool {
        hidConnected || desktop.controllerInfo != nil
    }

    public func selectNextProfile() {
        guard !store.profiles.isEmpty else { return }
        let next = (activeProfileIndex + 1) % store.profiles.count
        selectProfile(store.profiles[next].id)
        showBanner(L10n.t(
            en: "Profile: \(activeProfile.localizedName)",
            de: "Profil: \(activeProfile.localizedName)",
            fr: "Profil : \(activeProfile.localizedName)"
        ))
    }

    private func setupDesktopControl() {
        desktop.onHaptic = { [weak self] pattern in
            guard let self else { return }
            guard !self.globalPassthroughPaused else { return }
            if self.desktop.mode == .game && pattern != .modeSwitch { return }
            self.hapticPlayer.play(pattern, intensity: self.desktop.settings.hapticIntensity)
        }
        desktop.onModeChange = { [weak self] newMode in
            guard let self else { return }
            if newMode == .game {
                self.hapticPlayer.stop()
            } else {
                self.checkLowBatteryHaptic()
            }
        }
        desktop.onNextProfile = { [weak self] in
            self?.selectNextProfile()
        }
        desktop.onOpenDashboard = { [weak self] in
            NSApp.activate(ignoringOtherApps: true)
            self?.openDashboardAction?()
        }
        desktop.onConnectionChanged = { [weak self] in
            guard let self else { return }
            self.syncWineDetectorMonitoring()
            self.checkLowBatteryHaptic()
        }
        desktop.input.setLightColor(activeProfile.lightbar)
        syncWineDetectorMonitoring()
        checkLowBatteryHaptic()
    }

    public var activeProfileIndex: Int {
        store.profiles.firstIndex(where: { $0.id == store.activeProfileID }) ?? 0
    }

    public var activeProfile: ControllerProfile {
        get {
            guard !store.profiles.isEmpty else { return ControllerProfile.defaultBuiltInProfiles[0] }
            return store.profiles[activeProfileIndex]
        }
        set {
            guard !store.profiles.isEmpty else { return }
            store.profiles[activeProfileIndex] = newValue
            udpOverrideActive = false
            udpOverrideState = nil
            scheduleSave()
            pushCurrentStateToHardware()
            syncWineDetectorMonitoring()
        }
    }

    public func selectProfile(_ id: UUID) {
        guard store.profiles.contains(where: { $0.id == id }) else { return }
        store.activeProfileID = id
        udpOverrideActive = false
        udpOverrideState = nil
        scheduleSave()
        pushCurrentStateToHardware()
    }

    public func createNewProfile(name: String = L10n.t(en: "New Profile", de: "Neues Profil", fr: "Nouveau profil")) {
        let profile = ControllerProfile(
            name: name,
            symbolName: "slider.horizontal.3",
            isBuiltIn: false,
            leftTrigger: activeProfile.leftTrigger,
            rightTrigger: activeProfile.rightTrigger,
            lightbar: activeProfile.lightbar,
            audioHaptics: activeProfile.audioHaptics,
            wineBehavior: activeProfile.wineBehavior
        )
        store.profiles.append(profile)
        selectProfile(profile.id)
    }

    public func duplicateActiveProfile() {
        var copy = activeProfile
        copy.id = UUID()
        let copySuffix = L10n.t(en: "Copy", de: "Kopie", fr: "Copie")
        copy.name = "\(copy.name) (\(copySuffix))"
        copy.isBuiltIn = false
        store.profiles.append(copy)
        selectProfile(copy.id)
    }

    public func deleteProfile(_ id: UUID) {
        guard store.profiles.count > 1 else { return }
        store.profiles.removeAll { $0.id == id }
        if store.activeProfileID == id {
            store.activeProfileID = store.profiles[0].id
        }
        if store.defaultFallbackProfileID == id {
            store.defaultFallbackProfileID = store.profiles[0].id
        }
        scheduleSave()
        pushCurrentStateToHardware()
    }

    public func addRuleForCurrentGameToActiveProfile() {
        var profile = activeProfile
        if wineSnapshot.isFrontmostWine, let exe = wineSnapshot.activeWineProcesses.first?.exeName {
            let rule = AppMatchRule(type: .wineExe, pattern: exe)
            if !profile.matchRules.contains(where: { $0.type == .wineExe && $0.pattern.lowercased() == exe.lowercased() }) {
                profile.matchRules.append(rule)
                activeProfile = profile
                showBanner(L10n.t(
                    en: "Wine rule added: \(exe)",
                    de: "Wine-Regel hinzugefügt: \(exe)",
                    fr: "Règle Wine ajoutée : \(exe)"
                ))
            }
        } else if !wineSnapshot.frontmostBundleID.isEmpty {
            let bid = wineSnapshot.frontmostBundleID
            if bid != Bundle.main.bundleIdentifier {
                let rule = AppMatchRule(type: .bundleID, pattern: bid)
                if !profile.matchRules.contains(where: { $0.type == .bundleID && $0.pattern == bid }) {
                    profile.matchRules.append(rule)
                    activeProfile = profile
                    showBanner(L10n.t(
                        en: "Mac app rule added: \(wineSnapshot.frontmostAppName)",
                        de: "Mac-App-Regel hinzugefügt: \(wineSnapshot.frontmostAppName)",
                        fr: "Règle d'app Mac ajoutée : \(wineSnapshot.frontmostAppName)"
                    ))
                }
            }
        } else if !wineSnapshot.frontmostAppName.isEmpty {
            let name = wineSnapshot.frontmostAppName
            let rule = AppMatchRule(type: .macAppName, pattern: name)
            profile.matchRules.append(rule)
            activeProfile = profile
            showBanner(L10n.t(
                en: "App rule added: \(name)",
                de: "App-Regel hinzugefügt: \(name)",
                fr: "Règle d'app ajoutée : \(name)"
            ))
        }
    }

    public func toggleAudioHaptics() {
        var profile = activeProfile
        profile.audioHaptics.enabled.toggle()
        activeProfile = profile
    }

    public func toggleGlobalPassthrough() {
        globalPassthroughPaused.toggle()
        if globalPassthroughPaused {
            hapticPlayer.stop()
        }
        pushCurrentStateToHardware()
    }

    public func testRumble() {
        hidManager.pulseRumbleTest(left: 190, right: 190, duration: 0.35)
    }

    public func previewHaptic(_ pattern: HapticPattern) {
        hapticPlayer.play(pattern, intensity: desktop.settings.hapticIntensity)
    }

    public func testAudioHapticsPulse() {
        hidManager.prepareForAudioHaptics()
        audioEngine.triggerHapticTestPulse()
    }

    public func refreshHardware() {
        audioEngine.refreshAudioDevices()
        wineDetector.forceRefresh()
        pushCurrentStateToHardware()
    }

    public func setUDPServer(enabled: Bool, port: UInt16? = nil) {
        store.udpServerEnabled = enabled
        if let port {
            store.udpPort = port
        }
        scheduleSave()
        if store.udpServerEnabled {
            udpBridge.start(port: store.udpPort)
        } else {
            udpBridge.stop()
        }
    }

    public func sendUDPTestPacket() {
        udpBridge.sendSelfTestPacket()
    }

    public func clearUDPOverride() {
        udpOverrideActive = false
        udpOverrideState = nil
        pushCurrentStateToHardware()
    }

    public func installDSXPortFile(in bottle: WineGameDetector.WhiskyBottleInfo) {
        do {
            let url = try wineDetector.installDSXPortFile(in: bottle, port: store.udpPort)
            showBanner(L10n.t(
                en: "Port file created: \(url.lastPathComponent) in “\(bottle.name)”",
                de: "Port-Datei erstellt: \(url.lastPathComponent) in „\(bottle.name)“",
                fr: "Fichier de port créé : \(url.lastPathComponent) dans « \(bottle.name) »"
            ))
        } catch {
            showBanner(L10n.t(
                en: "Error: \(error.localizedDescription)",
                de: "Fehler: \(error.localizedDescription)",
                fr: "Erreur : \(error.localizedDescription)"
            ))
        }
    }

    public func setAutoSwitch(enabled: Bool) {
        store.autoSwitchEnabled = enabled
        scheduleSave()
    }

    public func setDefaultFallbackProfile(_ id: UUID) {
        store.defaultFallbackProfileID = id
        scheduleSave()
    }

    public func setResetOnQuit(_ enabled: Bool) {
        store.resetTriggersOnQuit = enabled
        scheduleSave()
    }

    public func shutdownCleanly() {
        guard !hasShutDown else { return }
        hasShutDown = true
        saveWorkItem?.cancel()
        saveWorkItem = nil
        hidStreamContinuation?.finish()
        hidStreamContinuation = nil
        hidConsumerTask?.cancel()
        hidConsumerTask = nil
        desktop.stop()
        hapticPlayer.stop()
        audioEngine.stop()
        udpBridge.stop()
        wineDetector.stop()
        hidManager.stop(resetTriggers: store.resetTriggersOnQuit)
        try? ProfilePersistence.save(store)
    }

    // MARK: - Internal Wiring

    private func setupCallbacks() {
        // Strictly FIFO delivery from HID ioQueue to MainActor so a quick PS/mute release can never be
        // overtaken by an earlier press Task and stick the button down.
        let (hidStream, hidContinuation) = AsyncStream.makeStream(of: DualSenseHIDManager.DeviceStatus.self)
        hidStreamContinuation = hidContinuation
        hidConsumerTask = Task { @MainActor [weak self] in
            for await status in hidStream {
                guard let self else { break }
                self.applyHIDStatus(status)
            }
        }
        hidManager.onStatusChange = { status in
            hidContinuation.yield(status)
        }

        audioEngine.onStatusChange = { [weak self] status in
            Task { @MainActor in
                guard let self, self.audioStatus != status else { return }
                self.audioStatus = status
            }
        }

        wineDetector.onSnapshotChange = { [weak self] snapshot in
            Task { @MainActor in
                guard let self else { return }
                if self.wineSnapshot != snapshot {
                    self.wineSnapshot = snapshot
                }
                self.desktop.setWineFrontmost(snapshot.isFrontmostWine)
                self.handleGameDetectionUpdate(snapshot)
            }
        }

        udpBridge.onStatusChange = { [weak self] status in
            Task { @MainActor in
                guard let self, self.udpStatus != status else { return }
                self.udpStatus = status
            }
        }

        udpBridge.onActionsReceived = { [weak self] actions in
            Task { @MainActor in
                self?.applyUDPActions(actions)
            }
        }
    }

    private func applyHIDStatus(_ status: DualSenseHIDManager.DeviceStatus) {
        let connectionChanged = hidConnected != status.connected
        let justConnected = !hidConnected && status.connected
        if hidStatus != status {
            hidStatus = status
        }
        if connectionChanged {
            hidConnected = status.connected
        }
        if hidModel != status.model {
            hidModel = status.model
        }
        if hidTransport != status.transport {
            hidTransport = status.transport
        }
        let charging = status.connected && status.telemetry.isCharging
        if hidIsCharging != charging {
            hidIsCharging = charging
        }
        let battery = status.connected ? status.telemetry.batteryPercent : 0
        if menuBarBatteryPercent != battery {
            menuBarBatteryPercent = battery
        }
        // Raw HID buttons the system overlay can't intercept (PS, mute)
        var hidButtons: Set<ControllerButton> = []
        if status.connected && status.telemetry.psPressed { hidButtons.insert(.ps) }
        if status.connected && status.telemetry.mutePressed { hidButtons.insert(.mute) }
        desktop.updateHIDButtons(hidButtons)
        if connectionChanged {
            syncWineDetectorMonitoring()
        }
        if justConnected {
            audioEngine.refreshAudioDevices()
            pushCurrentStateToHardware()
        }
        checkLowBatteryHaptic()
    }

    private func checkLowBatteryHaptic() {
        guard anyControllerConnected else {
            lowBatteryTracker.reset()
            return
        }
        let batteryPercent: Int?
        let isCharging: Bool
        if hidConnected && menuBarBatteryPercent > 0 {
            batteryPercent = menuBarBatteryPercent
            isCharging = hidIsCharging
        } else if let info = desktop.controllerInfo, let pct = info.batteryPercent, pct > 0 {
            batteryPercent = pct
            isCharging = info.isCharging
        } else {
            batteryPercent = nil
            isCharging = false
        }
        let allowAlert = desktop.mode != .game && !globalPassthroughPaused
        if lowBatteryTracker.update(batteryPercent: batteryPercent, isCharging: isCharging, allowAlert: allowAlert) {
            if desktop.settings.shouldPlayHaptic(.lowBattery) {
                hapticPlayer.play(.lowBattery, intensity: desktop.settings.hapticIntensity)
            }
        }
    }

    private func syncWineDetectorMonitoring() {
        let needsWindowTitle = store.autoSwitchEnabled && store.profiles.contains { profile in
            profile.matchRules.contains { $0.type == .windowTitle }
        }
        wineDetector.setMonitoringMode(
            controllerConnected: anyControllerConnected,
            needsWindowTitle: needsWindowTitle
        )
    }

    private func startEngines() {
        hidManager.start()
        audioEngine.refreshAudioDevices()
        wineDetector.start()
        if store.udpServerEnabled {
            udpBridge.start(port: store.udpPort)
        }
        pushCurrentStateToHardware()
    }

    private func handleGameDetectionUpdate(_ snapshot: WineGameDetector.DetectionSnapshot) {
        // Don't react when user simply clicks into DualSenseMac itself!
        if snapshot.frontmostBundleID == Bundle.main.bundleIdentifier || snapshot.frontmostAppName == "DualSenseMac" {
            return
        }

        let targetKey = "\(snapshot.frontmostBundleID)|\(snapshot.frontmostAppName)|\(snapshot.wineExecutableNames.joined(separator: ","))"
        let targetChanged = targetKey != lastMatchedGameKey
        lastMatchedGameKey = targetKey

        if store.autoSwitchEnabled && targetChanged {
            if let matched = store.profiles.first(where: { profile in
                profile.matchRules.contains { rule in
                    rule.matches(
                        appName: snapshot.frontmostAppName,
                        bundleID: snapshot.frontmostBundleID,
                        windowTitle: snapshot.frontmostWindowTitle,
                        wineExecutables: snapshot.wineExecutableNames
                    )
                }
            }) {
                if matched.id != store.activeProfileID {
                    store.activeProfileID = matched.id
                    lastAutoSwitchedTarget = snapshot.primaryDisplayTarget
                    udpOverrideActive = false
                    udpOverrideState = nil
                    pushCurrentStateToHardware()
                    return
                }
            } else {
                // Only fall back when we previously auto-switched into a game profile
                if lastAutoSwitchedTarget != nil && store.activeProfileID != store.defaultFallbackProfileID {
                    store.activeProfileID = store.defaultFallbackProfileID
                    lastAutoSwitchedTarget = nil
                    udpOverrideActive = false
                    udpOverrideState = nil
                    pushCurrentStateToHardware()
                    return
                }
            }
        }

        // Keep audio process tap PIDs synced with running Wine / active game
        if activeProfile.audioHaptics.enabled && activeProfile.audioHaptics.scope != .entireSystem {
            let pids = activeProfile.audioHaptics.scope == .wineOnly
                ? snapshot.wineOnlyPIDs
                : snapshot.audioTargetPIDs
            audioEngine.updateConfig(activeProfile.audioHaptics, targetPIDs: pids)
        }
    }

    private func applyUDPActions(_ actions: [DSXUDPAction]) {
        guard activeProfile.allowUDPOverride && !globalPassthroughPaused else { return }

        var state = udpOverrideState ?? buildOutputState(from: activeProfile)
        var shouldReset = false

        for action in actions {
            switch action {
            case .setLeftTrigger(let cfg):
                state.leftTrigger = cfg
                state.updateTriggers = true
            case .setRightTrigger(let cfg):
                state.rightTrigger = cfg
                state.updateTriggers = true
            case .setLightbar(let rgb):
                state.lightbar = rgb
                state.updateLightbar = true
            case .setPlayerLEDs(let mask):
                state.playerLEDMask = mask
                state.updatePlayerLEDs = true
            case .setMicLED(let mode):
                state.micLEDMode = mode
                state.updateMicLED = true
            case .resetToUserSettings:
                shouldReset = true
            }
        }

        if shouldReset {
            udpOverrideActive = false
            udpOverrideState = nil
            pushCurrentStateToHardware()
        } else {
            udpOverrideActive = true
            udpOverrideState = state
            hidManager.apply(state: state, wineBehavior: activeProfile.wineBehavior)
        }
    }

    public func pushCurrentStateToHardware() {
        let profile = activeProfile
        let effectiveWineBehavior: WineBehavior = globalPassthroughPaused ? .nativePassthrough : profile.wineBehavior

        let state = udpOverrideActive ? (udpOverrideState ?? buildOutputState(from: profile)) : buildOutputState(from: profile)
        hidManager.apply(state: state, wineBehavior: effectiveWineBehavior)
        if !hidStatus.connected {
            // DualShock 4 & co: lightbar via GameController
            desktop.input.setLightColor(state.lightbar)
        }

        var effectiveAudio = profile.audioHaptics
        if globalPassthroughPaused {
            effectiveAudio.enabled = false
        }
        let targetPIDs: [pid_t]
        switch effectiveAudio.scope {
        case .entireSystem:
            targetPIDs = []
        case .wineOnly:
            targetPIDs = wineSnapshot.wineOnlyPIDs
        case .activeGameOrWine:
            targetPIDs = wineSnapshot.audioTargetPIDs
        }
        audioEngine.updateConfig(effectiveAudio, targetPIDs: targetPIDs)
    }

    private func buildOutputState(from profile: ControllerProfile) -> DualSenseOutputState {
        DualSenseOutputState(
            updateTriggers: true,
            leftTrigger: profile.leftTrigger,
            rightTrigger: profile.rightTrigger,
            updateLightbar: true,
            lightbar: profile.lightbar,
            ledBrightness: profile.ledBrightness,
            updatePlayerLEDs: true,
            playerLEDMask: profile.playerLEDMask,
            updateMicLED: false,
            micLEDMode: 0,
            legacyRumble: nil,
            releaseRumbleForAudioHaptics: profile.audioHaptics.enabled
        )
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            try? ProfilePersistence.save(self.store)
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    private func showBanner(_ message: String) {
        statusBannerMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
            if self?.statusBannerMessage == message {
                self?.statusBannerMessage = nil
            }
        }
    }
}
