import SwiftUI
import DualSenseMacCore

struct DashboardView: View {
    @Bindable var controller: AppController
    @State private var selectedTab: Tab = .macControl
    @State private var newRuleType: AppMatchType = .wineExe
    @State private var newRulePattern: String = ""
    @State private var udpPortText: String = "6969"

    enum Tab: String, CaseIterable, Identifiable {
        case macControl = "Mac-Steuerung"
        case triggers = "Trigger & LEDs"
        case audioHaptics = "Audio-Haptik"
        case profiles = "Profile & Auto-Switch"
        case wineAndMods = "Wine & Mods"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .macControl: return "cursorarrow.rays"
            case .triggers: return "gamecontroller.fill"
            case .audioHaptics: return "waveform.path.ecg"
            case .profiles: return "square.stack.3d.up.fill"
            case .wineAndMods: return "wineglass.fill"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            TabView(selection: $selectedTab) {
                DesktopControlView(engine: controller.desktop)
                    .tabItem { Label(Tab.macControl.rawValue, systemImage: Tab.macControl.icon) }
                    .tag(Tab.macControl)

                triggersTab
                    .tabItem { Label(Tab.triggers.rawValue, systemImage: Tab.triggers.icon) }
                    .tag(Tab.triggers)

                audioHapticsTab
                    .tabItem { Label(Tab.audioHaptics.rawValue, systemImage: Tab.audioHaptics.icon) }
                    .tag(Tab.audioHaptics)

                profilesTab
                    .tabItem { Label(Tab.profiles.rawValue, systemImage: Tab.profiles.icon) }
                    .tag(Tab.profiles)

                wineAndModsTab
                    .tabItem { Label(Tab.wineAndMods.rawValue, systemImage: Tab.wineAndMods.icon) }
                    .tag(Tab.wineAndMods)
            }
            .padding(16)
        }
        .frame(minWidth: 980, minHeight: 680)
        .onAppear {
            udpPortText = String(controller.store.udpPort)
        }
        .overlay(alignment: .bottom) {
            if let banner = controller.statusBannerMessage {
                Text(banner)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThickMaterial, in: Capsule())
                    .shadow(radius: 6)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - Header Status Bar

    private var headerBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Circle()
                    .fill(controller.anyControllerConnected ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(controller.hidStatus.connected
                         ? "\(controller.hidStatus.model.rawValue) (\(controller.hidStatus.transport.rawValue)) · \(controller.desktop.mode.rawValue)"
                         : (controller.desktop.controllerInfo.map { "\($0.kind.rawValue)\($0.batteryPercent.map { " · \($0)%" } ?? "") · \(controller.desktop.mode.rawValue)" }
                            ?? "Warte auf DualSense / DualShock 4 (USB / Bluetooth)…"))
                        .font(.headline)
                    HStack(spacing: 8) {
                        if controller.hidStatus.connected {
                            Text("Akku: \(controller.hidStatus.telemetry.batteryPercent)%\(controller.hidStatus.telemetry.isCharging ? " ⚡" : "")")
                        }
                        if controller.audioStatus.dualSenseAudioDeviceFound {
                            Text("• USB 4-Ch Audio bereit")
                                .foregroundStyle(.green)
                        } else if controller.hidStatus.connected {
                            Text("• Kein 4-Ch USB-Audio (Bluetooth?)")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Quick profile selector
            Picker("Profil", selection: Binding(
                get: { controller.store.activeProfileID },
                set: { controller.selectProfile($0) }
            )) {
                ForEach(controller.store.profiles) { profile in
                    Label(profile.name, systemImage: profile.symbolName).tag(profile.id)
                }
            }
            .frame(width: 220)

            Toggle(isOn: Binding(
                get: { controller.globalPassthroughPaused },
                set: { _ in controller.toggleGlobalPassthrough() }
            )) {
                Label("Passthrough", systemImage: "pause.circle")
            }
            .toggleStyle(.button)
            .help("Pausiert Custom-Trigger temporär für Spiele mit nativem DualSense-Support.")

            Button {
                controller.refreshHardware()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("Hardware & Wine-Prozesse neu scannen")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - Tab 1: Triggers & LEDs

    private var triggersTab: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let err = controller.hidStatus.lastWriteError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                }

                if controller.udpOverrideActive {
                    HStack {
                        Label("Aktiv gesteuert durch Wine/UDP-Mod (Port \(controller.store.udpPort))", systemImage: "antenna.radiowaves.left.and.right")
                            .foregroundStyle(.cyan)
                        Spacer()
                        Button("Zurück zu Profil") {
                            controller.clearUDPOverride()
                        }
                    }
                    .padding(10)
                    .background(Color.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                }

                // L2 & R2 side-by-side
                HStack(alignment: .top, spacing: 14) {
                    TriggerEditorView(
                        title: "L2 — Linker Trigger",
                        accentColor: .blue,
                        liveValue: controller.hidStatus.telemetry.leftTriggerValue,
                        config: Binding(
                            get: { controller.activeProfile.leftTrigger },
                            set: {
                                var p = controller.activeProfile
                                p.leftTrigger = $0
                                controller.activeProfile = p
                            }
                        )
                    )

                    TriggerEditorView(
                        title: "R2 — Rechter Trigger",
                        accentColor: .orange,
                        liveValue: controller.hidStatus.telemetry.rightTriggerValue,
                        config: Binding(
                            get: { controller.activeProfile.rightTrigger },
                            set: {
                                var p = controller.activeProfile
                                p.rightTrigger = $0
                                controller.activeProfile = p
                            }
                        )
                    )
                }

                // Quick actions + Lightbar / LEDs
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Schnellaktionen")
                            .font(.headline)
                        HStack {
                            Button("L2 → R2 kopieren") {
                                var p = controller.activeProfile
                                p.rightTrigger = p.leftTrigger
                                controller.activeProfile = p
                            }
                            Button("R2 → L2 kopieren") {
                                var p = controller.activeProfile
                                p.leftTrigger = p.rightTrigger
                                controller.activeProfile = p
                            }
                            Button("Beide aus") {
                                var p = controller.activeProfile
                                p.leftTrigger = .off
                                p.rightTrigger = .off
                                controller.activeProfile = p
                            }
                            Button("Rumble-Test") {
                                controller.testRumble()
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Lightbar & Player-LEDs")
                            .font(.headline)
                        HStack(spacing: 12) {
                            ColorPicker("Lightbar", selection: Binding(
                                get: {
                                    let c = controller.activeProfile.lightbar
                                    return Color(red: Double(c.red) / 255, green: Double(c.green) / 255, blue: Double(c.blue) / 255)
                                },
                                set: { newColor in
                                    if let ns = NSColor(newColor).usingColorSpace(.sRGB) {
                                        var p = controller.activeProfile
                                        p.lightbar = RGBColor(
                                            red: UInt8(clamping: Int((ns.redComponent * 255).rounded())),
                                            green: UInt8(clamping: Int((ns.greenComponent * 255).rounded())),
                                            blue: UInt8(clamping: Int((ns.blueComponent * 255).rounded()))
                                        )
                                        controller.activeProfile = p
                                    }
                                }
                            ))

                            Picker("LEDs", selection: Binding(
                                get: { controller.activeProfile.playerLEDMask },
                                set: {
                                    var p = controller.activeProfile
                                    p.playerLEDMask = $0
                                    controller.activeProfile = p
                                }
                            )) {
                                Text("Aus").tag(UInt8(0x00))
                                Text("1 LED").tag(UInt8(0x04))
                                Text("2 LEDs").tag(UInt8(0x0A))
                                Text("3 LEDs").tag(UInt8(0x15))
                                Text("4 LEDs").tag(UInt8(0x1B))
                                Text("Alle 5").tag(UInt8(0x1F))
                            }
                            .frame(width: 120)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    // MARK: - Tab 2: Audio-to-Haptics (USB Channels 3 & 4)

    private var audioHapticsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Audio-to-Haptics (USB Kanal 3 & 4)")
                            .font(.title3.bold())
                        Text("Wandelt Spielsound live in echtes DualSense Haptic Feedback um – komplett ohne BlackHole.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        controller.testAudioHapticsPulse()
                    } label: {
                        Label("Haptik-Test (Impuls)", systemImage: "waveform")
                    }
                    .buttonStyle(.bordered)

                    Toggle("Aktiv", isOn: Binding(
                        get: { controller.activeProfile.audioHaptics.enabled },
                        set: {
                            var p = controller.activeProfile
                            p.audioHaptics.enabled = $0
                            controller.activeProfile = p
                        }
                    ))
                    .toggleStyle(.switch)
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                // Device & Tap Status + Live Meters
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(
                            controller.audioStatus.dualSenseAudioDeviceFound
                                ? "\(controller.audioStatus.dualSenseDeviceName) (\(controller.audioStatus.outputChannelCount) Kanäle)"
                                : "Kein 4-Kanal DualSense USB-Audiogerät gefunden (USB-C Kabel nötig!)",
                            systemImage: controller.audioStatus.dualSenseAudioDeviceFound ? "checkmark.circle.fill" : "cable.connector"
                        )
                        .foregroundStyle(controller.audioStatus.dualSenseAudioDeviceFound ? .green : .orange)
                        Spacer()
                        Text(controller.audioStatus.captureDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let err = controller.audioStatus.lastError {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    VStack(spacing: 6) {
                        hapticMeterRow(label: "Links (Kanal 3)", level: controller.audioStatus.leftLevel, color: .cyan)
                        hapticMeterRow(label: "Rechts (Kanal 4)", level: controller.audioStatus.rightLevel, color: .blue)
                    }
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                // DSP Controls
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Audio-Quelle", selection: Binding(
                        get: { controller.activeProfile.audioHaptics.scope },
                        set: {
                            var p = controller.activeProfile
                            p.audioHaptics.scope = $0
                            controller.activeProfile = p
                        }
                    )) {
                        ForEach(AudioCaptureScope.allCases) { scope in
                            Text(scope.displayName).tag(scope)
                        }
                    }

                    doubleSlider(
                        "Gesamtstärke (Gain)",
                        value: audioBinding(\.gain),
                        range: 0.2...3.0,
                        format: { String(format: "%.0f%%", $0 * 100) }
                    )
                    doubleSlider(
                        "Tiefpass-Filter (nur Bass/Impacts durchlassen)",
                        value: audioBinding(\.lowPassHz),
                        range: 70...400,
                        format: { "\(Int($0)) Hz" }
                    )
                    doubleSlider(
                        "Bass-Boost (~68 Hz Resonanz)",
                        value: audioBinding(\.bassBoostDB),
                        range: 0...16,
                        format: { String(format: "+%.1f dB", $0) }
                    )
                    doubleSlider(
                        "Noise-Gate (Rauschunterdrückung)",
                        value: audioBinding(\.noiseGate),
                        range: 0.0...0.12,
                        format: { String(format: "%.3f", $0) }
                    )
                    doubleSlider(
                        "Stereo-Trennung (L/R Richtungsgefühl)",
                        value: audioBinding(\.stereoSeparation),
                        range: 0.0...1.0,
                        format: { "\(Int($0 * 100))%" }
                    )
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                Text("Hinweis: Beim ersten Aktivieren fragt macOS einmalig nach der Berechtigung „Systemaudioaufnahme“. Deine normalen Kopfhörer/Boxen bleiben komplett unverändert!")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func audioBinding(_ keyPath: WritableKeyPath<AudioHapticsConfig, Double>) -> Binding<Double> {
        Binding(
            get: { controller.activeProfile.audioHaptics[keyPath: keyPath] },
            set: { newVal in
                var p = controller.activeProfile
                p.audioHaptics[keyPath: keyPath] = newVal
                controller.activeProfile = p
            }
        )
    }

    private func hapticMeterRow(label: String, level: Float, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .frame(width: 110, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.08))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color)
                        .frame(width: geo.size.width * CGFloat(min(max(level, 0), 1)))
                        .animation(.linear(duration: 0.06), value: level)
                }
            }
            .frame(height: 10)
        }
    }

    private func doubleSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text(format(value.wrappedValue)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
        }
    }

    // MARK: - Tab 3: Profiles & Auto-Switch

    private var profilesTab: some View {
        HStack(alignment: .top, spacing: 14) {
            // Left: Profile List
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Profile").font(.headline)
                    Spacer()
                    Button { controller.createNewProfile() } label: { Image(systemName: "plus") }
                    Button { controller.duplicateActiveProfile() } label: { Image(systemName: "doc.on.doc") }
                }

                List(controller.store.profiles, selection: Binding(
                    get: { controller.store.activeProfileID as UUID? },
                    set: { if let id = $0 { controller.selectProfile(id) } }
                )) { profile in
                    HStack {
                        Image(systemName: profile.symbolName)
                        Text(profile.name)
                        Spacer()
                        if !profile.matchRules.isEmpty {
                            Text("\(profile.matchRules.count)")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.2), in: Capsule())
                        }
                    }
                    .tag(profile.id)
                }
                .listStyle(.bordered)

                if controller.store.profiles.count > 1 {
                    Button(role: .destructive) {
                        controller.deleteProfile(controller.activeProfile.id)
                    } label: {
                        Label("Aktives Profil löschen", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(width: 240)

            // Right: Active Profile Settings + Auto-Switch Rules
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Profil-Details").font(.headline)
                        TextField("Profilname", text: Binding(
                            get: { controller.activeProfile.name },
                            set: {
                                var p = controller.activeProfile
                                p.name = $0
                                controller.activeProfile = p
                            }
                        ))
                        .textFieldStyle(.roundedBorder)

                        Toggle("Auto-Switch bei Spiel-/App-Wechsel aktiv", isOn: Binding(
                            get: { controller.store.autoSwitchEnabled },
                            set: { controller.setAutoSwitch(enabled: $0) }
                        ))

                        Toggle("Trigger beim Beenden der App zurücksetzen", isOn: Binding(
                            get: { controller.store.resetTriggersOnQuit },
                            set: { controller.setResetOnQuit($0) }
                        ))

                        Picker("Fallback-Profil (Desktop)", selection: Binding(
                            get: { controller.store.defaultFallbackProfileID },
                            set: { controller.setDefaultFallbackProfile($0) }
                        )) {
                            ForEach(controller.store.profiles) { p in
                                Text(p.name).tag(p.id)
                            }
                        }
                    }
                    .padding(14)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                    // App / Wine Match Rules
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Auto-Switch-Regeln für „\(controller.activeProfile.name)“")
                                .font(.headline)
                            Spacer()
                            Button {
                                controller.addRuleForCurrentGameToActiveProfile()
                            } label: {
                                Label("Aktives Spiel übernehmen", systemImage: "wand.and.stars")
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        Text("Erkannt: \(controller.wineSnapshot.primaryDisplayTarget)")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        HStack {
                            Picker("", selection: $newRuleType) {
                                ForEach(AppMatchType.allCases) { type in
                                    Text(type.displayName).tag(type)
                                }
                            }
                            .frame(width: 150)

                            TextField("z. B. Cyberpunk2077.exe oder eldenring.exe", text: $newRulePattern)
                                .textFieldStyle(.roundedBorder)

                            Button("Hinzufügen") {
                                let trimmed = newRulePattern.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return }
                                var p = controller.activeProfile
                                p.matchRules.append(AppMatchRule(type: newRuleType, pattern: trimmed))
                                controller.activeProfile = p
                                newRulePattern = ""
                            }
                        }

                        if controller.activeProfile.matchRules.isEmpty {
                            Text("Noch keine Regeln – dieses Profil wird manuell gewählt.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(controller.activeProfile.matchRules) { rule in
                                HStack {
                                    Text(rule.type.displayName)
                                        .font(.caption)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                                    Text(rule.pattern).font(.callout.monospaced())
                                    Spacer()
                                    Button(role: .destructive) {
                                        var p = controller.activeProfile
                                        p.matchRules.removeAll { $0.id == rule.id }
                                        controller.activeProfile = p
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    // MARK: - Tab 4: Wine & Mods (UDP Bridge)

    private var wineAndModsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Wine HID Behavior
                VStack(alignment: .leading, spacing: 8) {
                    Text("Wine / Whisky HID-Kompatibilität")
                        .font(.headline)
                    Picker("Trigger-Verhalten in diesem Profil", selection: Binding(
                        get: { controller.activeProfile.wineBehavior },
                        set: {
                            var p = controller.activeProfile
                            p.wineBehavior = $0
                            controller.activeProfile = p
                        }
                    )) {
                        ForEach(WineBehavior.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    Text(controller.activeProfile.wineBehavior.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Label("Non-Exclusive HID: DualSenseMac blockiert niemals deine Eingaben in Wine, Whisky oder Steam.", systemImage: "checkmark.shield.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                // Live Wine Process Detector
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Laufende Wine / Windows .exe Spiele")
                            .font(.headline)
                        Spacer()
                        Button("Neu scannen") { controller.refreshHardware() }
                    }
                    if controller.wineSnapshot.activeWineProcesses.isEmpty {
                        Text("Aktuell läuft kein Windows-Spiel unter Wine/Whisky.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(controller.wineSnapshot.activeWineProcesses) { proc in
                            HStack {
                                Image(systemName: "terminal.fill").foregroundStyle(.cyan)
                                Text(proc.exeName).font(.callout.monospaced().bold())
                                Text("PID \(proc.pid)").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button("+ Als Regel") {
                                    var p = controller.activeProfile
                                    if !p.matchRules.contains(where: { $0.type == .wineExe && $0.pattern.lowercased() == proc.exeName.lowercased() }) {
                                        p.matchRules.append(AppMatchRule(type: .wineExe, pattern: proc.exeName))
                                        controller.activeProfile = p
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                // DSX / DualSenseY UDP Mod Bridge
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("DSX / DualSenseY UDP-Bridge (für NexusMods in Wine)")
                                .font(.headline)
                            Text("Windows-Mods in Wine senden Telemetrie an 127.0.0.1:\(controller.store.udpPort) – DualSenseMac führt sie direkt am Mac aus!")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("UDP-Server", isOn: Binding(
                            get: { controller.store.udpServerEnabled },
                            set: { controller.setUDPServer(enabled: $0) }
                        ))
                        .toggleStyle(.switch)
                    }

                    HStack {
                        Text("Port:").font(.caption)
                        TextField("6969", text: $udpPortText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 80)
                        Button("Port übernehmen") {
                            if let p = UInt16(udpPortText), p > 1024 {
                                controller.setUDPServer(enabled: controller.store.udpServerEnabled, port: p)
                            }
                        }
                        Spacer()
                        Button("UDP Test-Paket senden") {
                            controller.sendUDPTestPacket()
                        }
                        if controller.udpOverrideActive {
                            Button("Override löschen") {
                                controller.clearUDPOverride()
                            }
                        }
                    }

                    HStack(spacing: 12) {
                        Circle()
                            .fill(controller.udpStatus.isListening ? Color.green : Color.secondary)
                            .frame(width: 8, height: 8)
                        Text(controller.udpStatus.isListening
                             ? "Lauscht auf 127.0.0.1:\(controller.udpStatus.port) • Empfangene Pakete: \(controller.udpStatus.packetCount)"
                             : "Gestoppt")
                            .font(.caption)
                        if let err = controller.udpStatus.lastError {
                            Text(err).font(.caption).foregroundStyle(.red)
                        }
                    }

                    if !controller.udpStatus.recentLogs.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(controller.udpStatus.recentLogs.prefix(5)) { entry in
                                Text("• \(entry.summary)")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                // Whisky Bottles Scanner
                VStack(alignment: .leading, spacing: 8) {
                    Text("Erkannte Whisky / CrossOver Bottles")
                        .font(.headline)
                    if controller.wineSnapshot.whiskyBottles.isEmpty {
                        Text("Keine Whisky/CrossOver Bottles gefunden.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(controller.wineSnapshot.whiskyBottles) { bottle in
                            HStack {
                                Image(systemName: "wineglass").foregroundStyle(.purple)
                                VStack(alignment: .leading) {
                                    Text(bottle.name).font(.callout.bold())
                                    Text(bottle.path.path).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if bottle.hasDSXPortFile {
                                    Label("DSX Port-Datei OK", systemImage: "checkmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.green)
                                } else {
                                    Button("DSX Port-Datei anlegen") {
                                        controller.installDSXPortFile(in: bottle)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}
