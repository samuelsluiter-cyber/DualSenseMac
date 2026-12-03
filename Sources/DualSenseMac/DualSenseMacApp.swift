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
        Window("DualSense für Mac", id: "main") {
            DashboardView(controller: controller)
                .onAppear {
                    appDelegate.controller = controller
                }
        }
        .defaultSize(width: 960, height: 680)
        // Menu-bar app: don't pop the window on login/launch – open it from the menu bar icon.
        .defaultLaunchBehavior(.suppressed)

        MenuBarExtra {
            menuBarContent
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
    }

    @ViewBuilder
    private var menuBarContent: some View {
        Group {
            Text(controller.hidStatus.connected
                 ? "\(controller.hidStatus.model.rawValue) (\(controller.hidStatus.transport.rawValue)) – \(controller.hidStatus.telemetry.batteryPercent)%"
                 : (controller.desktop.controllerInfo.map { "\($0.kind.rawValue)\($0.batteryPercent.map { " – \($0)%" } ?? "")" }
                    ?? "Kein Controller verbunden"))
            Text("Aktiv: \(controller.wineSnapshot.primaryDisplayTarget)")
            Text("Modus: \(controller.desktop.mode.rawValue)")

            Divider()

            Button(controller.desktop.settings.enabled ? "✓ Mac-Steuerung per Controller" : "Mac-Steuerung per Controller aktivieren") {
                controller.desktop.update { $0.enabled.toggle() }
            }
            Button(controller.desktop.mode == .game ? "Zum Desktopmodus wechseln" : "Zum Spielmodus wechseln") {
                controller.desktop.toggleGameMode()
            }
            .disabled(controller.desktop.mode == .off)
            Button("Belegung einblenden") {
                controller.desktop.perform(.cheatSheet)
            }

            Divider()

            Text("Profile:")
            ForEach(controller.store.profiles) { profile in
                Button {
                    controller.selectProfile(profile.id)
                } label: {
                    if profile.id == controller.store.activeProfileID {
                        Text("✓ \(profile.name)")
                    } else {
                        Text("   \(profile.name)")
                    }
                }
            }

            Divider()

            Button(controller.activeProfile.audioHaptics.enabled ? "✓ Audio-to-Haptics (USB Kanal 3 & 4)" : "Audio-to-Haptics aktivieren") {
                controller.toggleAudioHaptics()
            }

            Button(controller.globalPassthroughPaused ? "✓ Nativer Passthrough (pausiert)" : "Passthrough (Trigger pausieren)") {
                controller.toggleGlobalPassthrough()
            }

            Button("Haptik-Test (Impuls)") {
                controller.testAudioHapticsPulse()
            }

            Divider()

            Button("DualSense für Mac öffnen…") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "main")
            }

            Button("Beenden") {
                controller.shutdownCleanly()
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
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
                manager.toast("Spielmodus aktiviert", symbol: "gamecontroller.fill", duration: 6.0)
                DiagLog.write("radial-preview: toast")
            case "quick":
                manager.model.quickTiles = [
                    QuickMenuTile(id: "hub", title: "Spiele-Hub", symbol: "square.grid.3x3.fill", kind: .action(.gameHub)),
                    QuickMenuTile(id: "kbd", title: "Tastatur", symbol: "keyboard", kind: .action(.onScreenKeyboard)),
                    QuickMenuTile(id: "mc", title: "Mission Control", symbol: "rectangle.3.group", kind: .action(.missionControl)),
                    QuickMenuTile(id: "game", title: "Spielmodus", symbol: "gamecontroller.fill", kind: .action(.toggleGameMode)),
                    QuickMenuTile(id: "dict", title: "Spracheingabe", symbol: "mic.fill", kind: .action(.voiceInput)),
                    QuickMenuTile(id: "play", title: "Play / Pause", symbol: "playpause.fill", kind: .action(.media(.playPause))),
                    QuickMenuTile(id: "mute", title: "Ton aus/an", symbol: "speaker.slash.fill", kind: .action(.media(.mute))),
                    QuickMenuTile(id: "shot", title: "Bildschirmfoto", symbol: "camera.viewfinder", kind: .action(.screenshotTool)),
                    QuickMenuTile(id: "map", title: "Belegung", symbol: "list.bullet.rectangle", kind: .action(.cheatSheet)),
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
                manager.model.kbCurrentWord = "Hall"
                manager.model.kbSuggestions = ["Hallo", "Halle", "Halten"]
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
