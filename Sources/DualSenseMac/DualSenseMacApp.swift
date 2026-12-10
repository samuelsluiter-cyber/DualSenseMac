import SwiftUI
import AppKit
import AVFoundation
import DualSenseMacCore

@main
struct DualSenseMacApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) var appDelegate
    @State private var controller = AppController()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("DualSenseMac", id: "main") {
            DashboardView(controller: controller)
                .onAppear {
                    appDelegate.controller = controller
                }
        }
        .defaultSize(width: 960, height: 680)
        // Menu-bar app: don't pop the window on login/launch – open it from the menu bar icon.
        .defaultLaunchBehavior(.suppressed)

        MenuBarExtra {
            MenuBarPanelView(controller: controller) {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "main")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: controller.desktop.mode == .desktop && controller.anyControllerConnected
                      ? "cursorarrow.motionlines"
                      : (controller.anyControllerConnected ? "gamecontroller.fill" : "gamecontroller"))
                if controller.hidConnected && controller.menuBarBatteryPercent > 0 {
                    Text("\(controller.menuBarBatteryPercent)%")
                } else if let pct = controller.desktop.controllerInfo?.batteryPercent, pct > 0 {
                    Text("\(pct)%")
                }
            }
            .onAppear {
                appDelegate.controller = controller
                controller.openDashboardAction = {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Compact Menu Bar Window Panel

/// Compact PlayStation × macOS menu bar popover.
/// Deliberately reads only lightweight controller properties (never 30 Hz `hidStatus`, audio meters, or `livePressed`)
/// so it performs zero expensive background updates.
private struct MenuBarPanelView: View {
    let controller: AppController
    let onOpenSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var showMore = false

    private var engine: DesktopControlEngine { controller.desktop }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 1. Controller Header Card (matches SidebarControllerCard)
            ControllerStatusSummaryView(controller: controller, avatarSize: 36)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07), lineWidth: 0.5)
                )

            // 2. Mode Segmented Picker (Desktop / Spiel / Aus)
            Picker(L10n.t(en: "Mode", de: "Modus", fr: "Mode"), selection: Binding(
                get: { engine.mode },
                set: { engine.setMode($0) }
            )) {
                ForEach(DesktopControlEngine.Mode.allCases) { mode in
                    Text(mode.shortTitle).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel(L10n.t(en: "Control Mode", de: "Steuerungsmodus", fr: "Mode de contrôle"))

            // 3. Mac-Steuerung Toggle
            HStack {
                Text(L10n.t(en: "Mac Control", de: "Mac-Steuerung", fr: "Contrôle Mac"))
                    .font(.callout.weight(.medium))
                Spacer()
                Toggle("", isOn: Binding(
                    get: { engine.settings.enabled },
                    set: { newValue in engine.update { $0.enabled = newValue } }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }
            .padding(.horizontal, 2)

            // 4. 3 Quick Action Buttons
            HStack(spacing: 8) {
                MenuBarQuickActionButton(
                    title: L10n.t(en: "Bindings", de: "Belegung", fr: "Touches"),
                    systemImage: "list.bullet.rectangle",
                    isActive: false
                ) {
                    dismiss()
                    engine.perform(.cheatSheet)
                }

                MenuBarQuickActionButton(
                    title: engine.voiceState == .recording
                        ? L10n.t(en: "Stop", de: "Stopp", fr: "Arrêter")
                        : L10n.t(en: "Voice", de: "Sprache", fr: "Voix"),
                    systemImage: engine.voiceState == .recording ? "stop.circle.fill" : "mic.fill",
                    isActive: engine.voiceState == .recording
                ) {
                    dismiss()
                    engine.perform(.voiceInput)
                }

                MenuBarQuickActionButton(
                    title: L10n.t(en: "Settings", de: "Einstellungen", fr: "Réglages"),
                    systemImage: "gearshape.fill",
                    isActive: false
                ) {
                    dismiss()
                    onOpenSettings()
                }
            }

            Divider()

            // 5. Collapsible "Mehr" section retaining all previous menu bar items
            DisclosureGroup(isExpanded: $showMore) {
                if showMore {
                    moreContent
                        .padding(.top, 8)
                }
            } label: {
                HStack(spacing: 6) {
                    Text(L10n.t(en: "More", de: "Mehr", fr: "Plus"))
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text(controller.activeProfile.localizedName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }

            Divider()

            // 6. Footer: Beenden
            HStack {
                if controller.globalPassthroughPaused {
                    StatusPill(text: "Passthrough", systemImage: "pause.circle.fill", tint: .orange)
                }
                Spacer()
                Button(role: .destructive) {
                    controller.shutdownCleanly()
                    NSApp.terminate(nil)
                } label: {
                    Label(L10n.t(en: "Quit", de: "Beenden", fr: "Quitter"), systemImage: "power")
                        .font(.callout)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 304)
        .tint(PS.blue)
        .onDisappear {
            showMore = false
        }
    }

    @ViewBuilder
    private var moreContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(L10n.t(en: "Active:", de: "Aktiv:", fr: "Actif :"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(controller.wineSnapshot.primaryDisplayTarget)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t(en: "Controller Profiles", de: "Controller-Profile", fr: "Profils de manette"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach(controller.store.profiles) { profile in
                    let isSelected = profile.id == controller.store.activeProfileID
                    Button {
                        controller.selectProfile(profile.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isSelected ? "checkmark" : profile.symbolName)
                                .font(.caption.weight(.semibold))
                                .frame(width: 14)
                                .foregroundStyle(isSelected ? .white : PS.adaptiveBlue(for: colorScheme))
                            Text(profile.localizedName)
                                .font(.callout)
                                .foregroundStyle(isSelected ? .white : .primary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? PS.blue : Color.primary.opacity(0.04))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }

            Divider()

            Toggle(isOn: Binding(
                get: { controller.activeProfile.audioHaptics.enabled },
                set: { _ in controller.toggleAudioHaptics() }
            )) {
                Text(L10n.t(
                    en: "Audio-to-Haptics (USB Ch. 3 & 4)",
                    de: "Audio-to-Haptics (USB Kanal 3 & 4)",
                    fr: "Audio-vers-haptique (USB can. 3 & 4)"
                ))
                    .font(.caption)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(isOn: Binding(
                get: { controller.globalPassthroughPaused },
                set: { _ in controller.toggleGlobalPassthrough() }
            )) {
                Text(L10n.t(
                    en: "Passthrough (Pause Triggers)",
                    de: "Passthrough (Trigger pausieren)",
                    fr: "Passthrough (Pause gâchettes)"
                ))
                    .font(.caption)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Button {
                controller.testAudioHapticsPulse()
            } label: {
                Label(
                    L10n.t(en: "Haptics Test (Pulse)", de: "Haptik-Test (Impuls)", fr: "Test haptique (impulsion)"),
                    systemImage: "waveform"
                )
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.small)

            Divider()

            Picker(
                L10n.t(en: "Language", de: "Sprache", fr: "Langue"),
                selection: Binding(
                    get: { AppLocalization.shared.selection },
                    set: { AppLocalization.shared.selection = $0 }
                )
            ) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.displayName).tag(lang)
                }
            }
            .pickerStyle(.menu)
            .controlSize(.small)
            .font(.caption)
        }
    }
}

private struct MenuBarQuickActionButton: View {
    let title: String
    let systemImage: String
    let isActive: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isActive ? .white : PS.adaptiveBlue(for: colorScheme))
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(isActive ? .white : .primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isActive ? PS.blue : Color.primary.opacity(isHovered ? 0.16 : 0.08),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var backgroundColor: Color {
        if isActive { return PS.blue }
        if isHovered { return Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.08) }
        return Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04)
    }
}

@MainActor
final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    weak var controller: AppController?

    func applicationWillTerminate(_ notification: Notification) {
        controller?.shutdownCleanly()
    }

    /// `--voice-selftest <out.txt>`: records 3 s with the configured microphone, transcribes, writes the
    /// result (or error) to the file and quits. Used to verify speech input without touching the controller.
    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        if args.contains("--radial-preview") {
            // Shows an overlay for 6 s without a controller (visual check), then quits.
            // Supported values: radial (default), cheat, kbd, quick, toast
            let settings = DesktopSettingsPersistence.load()
            let manager = OverlayManager()
            manager.model.radialItems = DesktopControlSettings.completeRadialItems(settings.radialItems)
            manager.model.radialSelectedIndex = 2
            manager.model.radialHoldMode = true
            let which = args.firstIndex(of: "--radial-preview").flatMap { args.count > $0 + 1 ? args[$0 + 1] : nil } ?? "radial"
            switch which {
            case "toast":
                manager.toast(
                    L10n.t(en: "Game Mode Enabled", de: "Spielmodus aktiviert", fr: "Mode jeu activé"),
                    symbol: "gamecontroller.fill",
                    duration: 6.0
                )
                DiagLog.write("radial-preview: toast")
            case "quick":
                manager.model.quickTiles = [
                    QuickMenuTile(id: "hub", title: L10n.t(en: "Game Hub", de: "Spiele-Hub", fr: "Hub de jeux"), symbol: "square.grid.3x3.fill", kind: .action(.gameHub)),
                    QuickMenuTile(id: "kbd", title: L10n.t(en: "Keyboard", de: "Tastatur", fr: "Clavier"), symbol: "keyboard", kind: .action(.onScreenKeyboard)),
                    QuickMenuTile(id: "mc", title: "Mission Control", symbol: "rectangle.3.group", kind: .action(.missionControl)),
                    QuickMenuTile(id: "game", title: L10n.t(en: "Game Mode", de: "Spielmodus", fr: "Mode jeu"), symbol: "gamecontroller.fill", kind: .action(.toggleGameMode)),
                    QuickMenuTile(id: "dict", title: L10n.t(en: "Voice Input", de: "Spracheingabe", fr: "Dictée vocale"), symbol: "mic.fill", kind: .action(.voiceInput)),
                    QuickMenuTile(id: "play", title: L10n.t(en: "Play / Pause", de: "Play / Pause", fr: "Lecture / Pause"), symbol: "playpause.fill", kind: .action(.media(.playPause))),
                    QuickMenuTile(id: "mute", title: L10n.t(en: "Mute / Unmute", de: "Ton aus/an", fr: "Couper le son"), symbol: "speaker.slash.fill", kind: .action(.media(.mute))),
                    QuickMenuTile(id: "shot", title: L10n.t(en: "Screenshot", de: "Bildschirmfoto", fr: "Capture d'écran"), symbol: "camera.viewfinder", kind: .action(.screenshotTool)),
                    QuickMenuTile(id: "map", title: L10n.t(en: "Bindings", de: "Belegung", fr: "Touches"), symbol: "list.bullet.rectangle", kind: .action(.cheatSheet)),
                    QuickMenuTile(id: "dash", title: "DualSenseMac", symbol: "slider.horizontal.3", kind: .openDashboard)
                ]
                manager.model.gridIndex = 1
                let ok = manager.show(.quickMenu)
                DiagLog.write("radial-preview: quick show=\(ok)")
            case "cheat":
                manager.model.cheatSheet = CheatSheetPresentation.build(settings: settings, frontmostBundleID: nil)
                let ok = manager.show(.cheatSheet)
                DiagLog.write("radial-preview: cheat show=\(ok)")
            case "kbd":
                manager.model.kbCurrentWord = L10n.t(en: "Hel", de: "Hall", fr: "Bonj")
                manager.model.kbSuggestions = [
                    L10n.t(en: "Hello", de: "Hallo", fr: "Bonjour"),
                    L10n.t(en: "Help", de: "Halle", fr: "Bonsoir"),
                    L10n.t(en: "Held", de: "Halten", fr: "Bonne")
                ]
                let ok = manager.show(.keyboard)
                DiagLog.write("radial-preview: kbd show=\(ok)")
            default:
                let ok = manager.show(.radialMenu)
                DiagLog.write("radial-preview: radial show=\(ok)")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { _ = manager; NSApp.terminate(nil) }
            return
        }
        if let idx = args.firstIndex(of: "--transcribe-selftest"), args.count > idx + 2 {
            let wav = URL(fileURLWithPath: args[idx + 1]), out = URL(fileURLWithPath: args[idx + 2])
            Task { @MainActor in
                let settings = DesktopSettingsPersistence.load()
                let voice = VoiceInputService()
                let data = (try? Data(contentsOf: wav)) ?? Data()
                let report = await voice.selfTestTranscribe(wavData: data, language: settings.voiceLanguage, prompt: settings.voicePrompt)
                voice.shutdown()
                try? report.write(to: out, atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
            return
        }
        guard let idx = args.firstIndex(of: "--voice-selftest"), args.count > idx + 1 else { return }
        let out = URL(fileURLWithPath: args[idx + 1])
        Task { @MainActor in
            let settings = DesktopSettingsPersistence.load()
            let voice = VoiceInputService()
            defer { voice.shutdown() }
            var report = "device=\(settings.voiceInputDeviceUID.isEmpty ? "default" : settings.voiceInputDeviceUID)\n"
            report += "micStatus=\(AVCaptureDevice.authorizationStatus(for: .audio).rawValue)\n"
            try? report.write(to: out, atomically: true, encoding: .utf8)
            do {
                try await voice.start(deviceUID: settings.voiceInputDeviceUID)
                report += "recording\n"
                try? report.write(to: out, atomically: true, encoding: .utf8)
                try? await Task.sleep(for: .seconds(3))
                let text = try await voice.stopAndTranscribe(
                    language: settings.voiceLanguage,
                    modelPath: settings.voiceModelPath,
                    prompt: settings.voicePrompt,
                    fastMode: settings.voiceFastMode
                )
                report += "ok text=\(text)\n"
            } catch {
                report += "error=\(error.localizedDescription)\n"
            }
            try? report.write(to: out, atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
    }

    /// Opening the app again (Finder, Spotlight, `open`) shows the dashboard.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { controller?.openDashboardAction?() }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in the menu bar when the dashboard window is closed!
        false
    }
}
