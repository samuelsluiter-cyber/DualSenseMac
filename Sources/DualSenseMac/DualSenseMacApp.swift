import SwiftUI
import AppKit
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
                    NSApp.setActivationPolicy(.regular)
                }
        }
        .defaultSize(width: 880, height: 660)

        MenuBarExtra {
            menuBarContent
        } label: {
            HStack(spacing: 4) {
                Image(systemName: controller.desktop.mode == .desktop && controller.anyControllerConnected
                      ? "cursorarrow.motionlines"
                      : (controller.anyControllerConnected ? "gamecontroller.fill" : "gamecontroller"))
                if controller.hidStatus.connected && controller.hidStatus.telemetry.batteryPercent > 0 {
                    Text("\(controller.hidStatus.telemetry.batteryPercent)%")
                } else if let pct = controller.desktop.controllerInfo?.batteryPercent, pct > 0 {
                    Text("\(pct)%")
                }
            }
            .onAppear {
                controller.openDashboardAction = {
                    NSApp.setActivationPolicy(.regular)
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
                 : "Kein DualSense verbunden")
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

            Button(controller.activeProfile.audioHaptics.enabled ? "✓ Audio-to-Haptics (USB Ch 3&4)" : "Audio-to-Haptics aktivieren") {
                controller.toggleAudioHaptics()
            }

            Button(controller.globalPassthroughPaused ? "✓ Nativer Passthrough (Pausiert)" : "Passthrough (Trigger pausieren)") {
                controller.toggleGlobalPassthrough()
            }

            Button("Haptik-Test (Impuls)") {
                controller.testAudioHapticsPulse()
            }

            Divider()

            Button("DualSenseMac öffnen…") {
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

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in the menu bar when the dashboard window is closed!
        false
    }
}
