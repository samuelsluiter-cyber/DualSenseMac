import SwiftUI
import AppKit
import DualSenseMacCore

// MARK: - Page: Trigger & Licht

struct TriggersLightPageView: View {
    @Bindable var controller: AppController

    var body: some View {
        SettingsPage(
            route: .triggersLight,
            maxWidth: 760
        ) {
            Picker("Profil", selection: Binding(
                get: { controller.store.activeProfileID },
                set: { controller.selectProfile($0) }
            )) {
                ForEach(controller.store.profiles) { profile in
                    Label(profile.name, systemImage: profile.symbolName).tag(profile.id)
                }
            }
            .frame(width: 210)
        } content: {
            if let err = controller.hidStatus.lastWriteError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if controller.globalPassthroughPaused {
                HStack {
                    Label("Passthrough aktiv – Custom-Trigger sind pausiert.", systemImage: "pause.circle.fill")
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("Fortsetzen") { controller.toggleGlobalPassthrough() }
                        .controlSize(.small)
                }
                .padding(12)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if controller.udpOverrideActive {
                HStack {
                    Label("Aktiv gesteuert durch Wine/UDP-Mod (Port \(controller.store.udpPort))", systemImage: "antenna.radiowaves.left.and.right")
                        .foregroundStyle(.cyan)
                    Spacer()
                    Button("Zurück zu Profil") {
                        controller.clearUDPOverride()
                    }
                    .controlSize(.small)
                }
                .padding(12)
                .background(Color.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // L2 & R2 side-by-side when wide enough, stacked on narrow displays
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    leftTriggerEditor
                        .frame(minWidth: 300)
                    rightTriggerEditor
                        .frame(minWidth: 300)
                }
                VStack(spacing: 14) {
                    leftTriggerEditor
                    rightTriggerEditor
                }
            }

            SettingsGroup(header: "Schnellaktionen") {
                HStack(spacing: 8) {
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
                    Spacer()
                    Button {
                        controller.testRumble()
                    } label: {
                        Label("Rumble-Test", systemImage: "waveform")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(14)
            }

            SettingsGroup(header: "Lightbar & Player-LEDs") {
                SettingsRow(
                    title: "Lightbar-Farbe",
                    subtitle: "Steuert die LED-Leiste am Touchpad (DualSense & DualShock 4)."
                ) {
                    ColorPicker("", selection: Binding(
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
                    .labelsHidden()
                }

                SettingsGroupDivider()

                SettingsRow(
                    title: "Player-LEDs",
                    subtitle: "Kleine Status-LEDs unterhalb des Touchpads (DualSense)."
                ) {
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
                    .labelsHidden()
                    .frame(width: 130)
                }
            }
        }
    }

    private var leftTriggerEditor: some View {
        TriggerEditorView(
            title: "Linker Trigger",
            button: .l2,
            accentColor: PS.blue,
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
    }

    private var rightTriggerEditor: some View {
        TriggerEditorView(
            title: "Rechter Trigger",
            button: .r2,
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
}

// MARK: - Page: Haptik & Audio

struct HapticsAudioPageView: View {
    @Bindable var controller: AppController

    private var engine: DesktopControlEngine { controller.desktop }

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

    var body: some View {
        Form {
            FormPageHeader(route: .hapticsAudio)

            Section {
                Picker("Controller-Profil", selection: Binding(
                    get: { controller.store.activeProfileID },
                    set: { controller.selectProfile($0) }
                )) {
                    ForEach(controller.store.profiles) { profile in
                        Label(profile.name, systemImage: profile.symbolName).tag(profile.id)
                    }
                }

                Toggle("Audio-to-Haptics (USB Kanal 3 & 4)", isOn: Binding(
                    get: { controller.activeProfile.audioHaptics.enabled },
                    set: {
                        var p = controller.activeProfile
                        p.audioHaptics.enabled = $0
                        controller.activeProfile = p
                    }
                ))

                LabeledContent("USB-Audiogerät") {
                    let found = controller.audioStatus.dualSenseAudioDeviceFound
                    let deviceText = found
                        ? "\(controller.audioStatus.dualSenseDeviceName) (\(controller.audioStatus.outputChannelCount) Kanäle)"
                        : "Kein 4-Kanal DualSense USB-Audiogerät (USB-C Kabel nötig)"
                    HStack(spacing: 5) {
                        Image(systemName: found ? "checkmark.circle.fill" : "cable.connector")
                            .foregroundStyle(found ? .green : .orange)
                        Text(deviceText)
                            .font(.callout)
                            .foregroundStyle(found ? Color.secondary : Color.orange)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .help(deviceText)
                }

                if !controller.audioStatus.captureDescription.isEmpty {
                    LabeledContent("Audio-Tap") {
                        Text(controller.audioStatus.captureDescription)
                            .foregroundStyle(.secondary)
                    }
                }

                if let err = controller.audioStatus.lastError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.red)
                }

                VStack(spacing: 8) {
                    hapticMeterRow(label: "Links (Kanal 3)", level: controller.audioStatus.leftLevel, color: .cyan)
                    hapticMeterRow(label: "Rechts (Kanal 4)", level: controller.audioStatus.rightLevel, color: PS.blue)
                }
                .padding(.vertical, 2)

                HStack {
                    Spacer()
                    Button {
                        controller.testAudioHapticsPulse()
                    } label: {
                        Label("Haptik-Test (Impuls)", systemImage: "waveform")
                    }
                }
            } header: {
                Text("Audio-to-Haptics")
            } footer: {
                FormFooterText("Wandelt Spielsound live in echtes DualSense Haptic Feedback um – komplett ohne BlackHole. Beim ersten Aktivieren fragt macOS einmalig nach der Berechtigung „Systemaudioaufnahme“. Deine normalen Kopfhörer/Boxen bleiben komplett unverändert.")
            }

            Section {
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

                SettingsSliderRow(
                    title: "Gesamtstärke (Gain)",
                    value: audioBinding(\.gain),
                    range: 0.2...3.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
                SettingsSliderRow(
                    title: "Tiefpass-Filter (nur Bass/Impacts durchlassen)",
                    value: audioBinding(\.lowPassHz),
                    range: 70...400,
                    format: { "\(Int($0)) Hz" }
                )
                SettingsSliderRow(
                    title: "Bass-Boost (~68 Hz Resonanz)",
                    value: audioBinding(\.bassBoostDB),
                    range: 0...16,
                    format: { String(format: "+%.1f dB", $0) }
                )
                SettingsSliderRow(
                    title: "Noise-Gate (Rauschunterdrückung)",
                    value: audioBinding(\.noiseGate),
                    range: 0.0...0.12,
                    format: { String(format: "%.3f", $0) }
                )
                SettingsSliderRow(
                    title: "Stereo-Trennung (L/R Richtungsgefühl)",
                    value: audioBinding(\.stereoSeparation),
                    range: 0.0...1.0,
                    format: { "\(Int($0 * 100))%" }
                )
            } header: {
                Text("Klang-Filter & Intensität (DSP)")
            }

            Section {
                Toggle("Haptisches Feedback aktiv", isOn: Binding(
                    get: { engine.settings.hapticFeedback },
                    set: { v in engine.update { $0.hapticFeedback = v } }
                ))

                SettingsSliderRow(
                    title: "Intensität",
                    value: Binding(
                        get: { engine.settings.hapticIntensity },
                        set: { v in engine.update { $0.hapticIntensity = HapticPattern.clampIntensity(v) } }
                    ),
                    range: HapticPattern.intensityRange,
                    format: { "\(Int(($0 * 100).rounded()))%" }
                )

                Toggle("Bestätigen & Tab (Enter, L2+R2, L1+R1)", isOn: Binding(
                    get: { engine.settings.hapticOnConfirm },
                    set: { v in engine.update { $0.hapticOnConfirm = v } }
                ))
                .disabled(!engine.settings.hapticFeedback)

                Toggle("Spracheingabe (Start, Stopp & Fehler)", isOn: Binding(
                    get: { engine.settings.hapticOnVoice },
                    set: { v in engine.update { $0.hapticOnVoice = v } }
                ))
                .disabled(!engine.settings.hapticFeedback)

                Toggle("Bildschirmrand (Cursor-Kontakt)", isOn: Binding(
                    get: { engine.settings.hapticOnEdges },
                    set: { v in engine.update { $0.hapticOnEdges = v } }
                ))
                .disabled(!engine.settings.hapticFeedback)

                Toggle("Niedriger Akkustand (unter 15 %)", isOn: Binding(
                    get: { engine.settings.hapticOnBattery },
                    set: { v in engine.update { $0.hapticOnBattery = v } }
                ))
                .disabled(!engine.settings.hapticFeedback)

                Toggle("Moduswechsel mit Vibration & Einblendung", isOn: Binding(
                    get: { engine.settings.announceModeChanges },
                    set: { v in engine.update { $0.announceModeChanges = v } }
                ))

                HStack {
                    Text("Muster zum Ausprobieren")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !controller.anyControllerConnected {
                        Text("Controller verbinden zum Testen")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                ForEach(HapticPattern.allCases) { pattern in
                    HStack(spacing: 10) {
                        Image(systemName: pattern.symbolName)
                            .font(.callout)
                            .foregroundStyle(PS.blue)
                            .frame(width: 22, alignment: .center)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(pattern.displayName)
                                    .font(.callout.weight(.medium))
                                Text("\(pattern.totalDurationMS) ms")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            }
                            Text(pattern.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Button {
                            controller.previewHaptic(pattern)
                        } label: {
                            Label("Abspielen", systemImage: "play.fill")
                        }
                        .controlSize(.small)
                        .disabled(!controller.anyControllerConnected)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Rumble-Feedback")
            } footer: {
                FormFooterText("Steuert haptische Vibrationsmuster für die Mac-Steuerung. Im Spielmodus und bei aktivem Passthrough wird keine UI-Haptik an den Controller gesendet, und USB-Audio-Haptik (Kanal 3 & 4) wird nach jedem Muster wieder freigegeben.")
            }
        }
        .formStyle(.grouped)
    }

    private func hapticMeterRow(label: String, level: Float, color: Color) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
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
}

// MARK: - Page: Spielmodus (Spielmodus-Optionen + Auto-Erkennung + Controller-Profile & Auto-Switch + Passthrough)

struct GameModePageView: View {
    @Bindable var controller: AppController
    @Environment(\.navigateToRoute) private var navigateToRoute
    @Environment(\.colorScheme) private var colorScheme
    @State private var newRuleType: AppMatchType = .wineExe
    @State private var newRulePattern: String = ""

    private var engine: DesktopControlEngine { controller.desktop }

    private func desktopBind<T>(_ keyPath: WritableKeyPath<DesktopControlSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.settings[keyPath: keyPath] },
            set: { newValue in engine.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    var body: some View {
        Form {
            FormPageHeader(route: .gameMode)

            Section {
                LabeledContent("Aktueller Modus") {
                    HStack(spacing: 10) {
                        StatusPill(
                            text: engine.mode.rawValue,
                            systemImage: engine.mode.symbol,
                            tint: engine.mode == .game ? .green : (engine.mode == .desktop ? PS.blue : .secondary)
                        )
                        Button(engine.mode == .game ? "Zum Desktopmodus" : "Zum Spielmodus") {
                            engine.toggleGameMode()
                        }
                        .disabled(engine.mode == .off)
                    }
                }

                Toggle("Nativer Passthrough (Trigger & Audio-Haptik pausieren)", isOn: Binding(
                    get: { controller.globalPassthroughPaused },
                    set: { _ in controller.toggleGlobalPassthrough() }
                ))

                Picker("PS kurz im Spiel", selection: desktopBind(\.gamePSTap)) {
                    Text("Home: Schreibtisch ⇄ zurück ins Spiel").tag(DesktopAction.gameHome)
                    Text("Bildschirmfoto-Werkzeug").tag(DesktopAction.screenshotTool)
                    Text("Ton aus/an").tag(DesktopAction.media(.mute))
                    Text("Play / Pause").tag(DesktopAction.media(.playPause))
                    Text("Apple-Diktat").tag(DesktopAction.dictation)
                    Text("Nächstes Trigger-Profil").tag(DesktopAction.nextProfile)
                    Text("Nichts (PS bleibt beim Spiel)").tag(DesktopAction.none)
                }
            } header: {
                Text("Spielmodus & Passthrough")
            } footer: {
                FormFooterText("Im Spielmodus gehört der Controller komplett dem Spiel. PS-Taste lang drücken oder Create + Options wechselt jederzeit zurück. Passthrough pausiert Custom-Trigger temporär für Spiele mit nativem DualSense-Support.")
            }

            Section {
                Toggle("Spiele automatisch erkennen (App-Kategorie „Spiele“, Steam)", isOn: desktopBind(\.autoGameModeForGameApps))
                Toggle("Wine / Whisky / CrossOver-Spiele automatisch", isOn: desktopBind(\.autoGameModeForWine))

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Aktive App")
                        Text(engine.frontmostName.isEmpty ? "–" : engine.frontmostName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Als Spiel merken") { engine.addCurrentAppToGameList() }
                        .disabled(engine.frontmostBundleID.isEmpty)
                    Button("Immer Desktop") {
                        let id = engine.frontmostBundleID
                        guard !id.isEmpty else { return }
                        engine.update {
                            $0.gameModeBundleIDs.removeAll { $0 == id }
                            if !$0.desktopOnlyBundleIDs.contains(id) { $0.desktopOnlyBundleIDs.append(id) }
                        }
                    }
                    .disabled(engine.frontmostBundleID.isEmpty)
                }
            } header: {
                Text("Automatische Erkennung")
            }

            Section {
                bundleRows(keyPath: \.gameModeBundleIDs, emptyText: "Keine manuell hinterlegten Spiele.")
            } header: {
                Text("Immer Spielmodus")
            }

            Section {
                bundleRows(keyPath: \.desktopOnlyBundleIDs, emptyText: "Keine manuell hinterlegten Desktop-Apps.")
            } header: {
                Text("Immer Desktopmodus (z. B. Browser für Cloud-Gaming)")
            }

            Section {
                Picker("Aktives Controller-Profil", selection: Binding(
                    get: { controller.store.activeProfileID },
                    set: { controller.selectProfile($0) }
                )) {
                    ForEach(controller.store.profiles) { profile in
                        Label(profile.name, systemImage: profile.symbolName).tag(profile.id)
                    }
                }

                // Visual profile selector chips showing rule count
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 8)], spacing: 8) {
                    ForEach(controller.store.profiles) { profile in
                        let isSelected = profile.id == controller.store.activeProfileID
                        let accentText = PS.adaptiveBlue(for: colorScheme)
                        Button {
                            controller.selectProfile(profile.id)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: profile.symbolName)
                                    .foregroundStyle(isSelected ? .white : accentText)
                                Text(profile.name)
                                    .font(.callout.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                if !profile.matchRules.isEmpty {
                                    Text("\(profile.matchRules.count)")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(isSelected ? Color.white.opacity(0.25) : PS.blue.opacity(colorScheme == .dark ? 0.28 : 0.18), in: Capsule())
                                        .foregroundStyle(isSelected ? .white : accentText)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? PS.blue : Color.primary.opacity(0.05))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        controller.createNewProfile()
                    } label: {
                        Label("Neues Profil", systemImage: "plus")
                    }
                    Button {
                        controller.duplicateActiveProfile()
                    } label: {
                        Label("Duplizieren", systemImage: "doc.on.doc")
                    }
                    Spacer()
                    if controller.store.profiles.count > 1 {
                        Button(role: .destructive) {
                            controller.deleteProfile(controller.activeProfile.id)
                        } label: {
                            Label("Aktives Profil löschen", systemImage: "trash")
                        }
                    }
                }

                TextField("Profilname", text: Binding(
                    get: { controller.activeProfile.name },
                    set: {
                        var p = controller.activeProfile
                        p.name = $0
                        controller.activeProfile = p
                    }
                ))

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

                HStack(spacing: 10) {
                    IconTile(systemName: NavigationRoute.keyMapping.symbolName, color: PS.routeColor(for: .keyMapping), size: 22, cornerRadius: 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("App-Profile (Tasten)")
                            .font(.callout.weight(.medium))
                        Text("Eigene Tastenbelegungen pro Mac-App (z. B. Spotify, VLC) legst du unter Tastenbelegung an.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button("Öffnen") {
                        navigateToRoute(.keyMapping)
                    }
                    .controlSize(.small)
                }
            } header: {
                Text("Controller-Profile (Trigger, Licht, Haptik)")
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Erkanntes Ziel")
                        Text(controller.wineSnapshot.primaryDisplayTarget)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        controller.addRuleForCurrentGameToActiveProfile()
                    } label: {
                        Label("Aktives Spiel übernehmen", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(.borderedProminent)
                }

                HStack(spacing: 8) {
                    Picker("", selection: $newRuleType) {
                        ForEach(AppMatchType.allCases) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 145)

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
                    .disabled(newRulePattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if controller.activeProfile.matchRules.isEmpty {
                    Text("Noch keine Regeln – dieses Profil wird manuell gewählt.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(controller.activeProfile.matchRules) { rule in
                        HStack {
                            StatusPill(text: rule.type.displayName, tint: PS.blue)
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
            } header: {
                Text("Auto-Switch-Regeln für „\(controller.activeProfile.name)“")
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func bundleRows(keyPath: WritableKeyPath<DesktopControlSettings, [String]>, emptyText: String) -> some View {
        let ids = engine.settings[keyPath: keyPath]
        if ids.isEmpty {
            Text(emptyText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ForEach(ids, id: \.self) { id in
                HStack {
                    Text(id).font(.callout.monospaced())
                    Spacer()
                    Button {
                        engine.update { $0[keyPath: keyPath].removeAll { $0 == id } }
                    } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                }
            }
        }
    }
}

// MARK: - Page: Wine & Mods

struct WineModsPageView: View {
    @Bindable var controller: AppController
    @State private var udpPortText: String = "6969"

    var body: some View {
        Form {
            FormPageHeader(route: .wineMods)

            Section {
                Picker("Controller-Profil", selection: Binding(
                    get: { controller.store.activeProfileID },
                    set: { controller.selectProfile($0) }
                )) {
                    ForEach(controller.store.profiles) { profile in
                        Label(profile.name, systemImage: profile.symbolName).tag(profile.id)
                    }
                }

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

                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(.green)
                    Text("Non-Exclusive HID: DualSenseMac blockiert niemals deine Eingaben in Wine, Whisky oder Steam.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } header: {
                Text("Wine / Whisky HID-Kompatibilität")
            } footer: {
                FormFooterText(controller.activeProfile.wineBehavior.description)
            }

            Section {
                HStack {
                    Text(controller.wineSnapshot.activeWineProcesses.isEmpty
                         ? "Aktuell läuft kein Windows-Spiel unter Wine/Whisky."
                         : "\(controller.wineSnapshot.activeWineProcesses.count) aktive Wine-Prozesse")
                        .foregroundStyle(controller.wineSnapshot.activeWineProcesses.isEmpty ? .secondary : .primary)
                    Spacer()
                    Button("Neu scannen") { controller.refreshHardware() }
                }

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
                        .controlSize(.small)
                    }
                }
            } header: {
                Text("Laufende Wine / Windows .exe Spiele")
            }

            Section {
                Toggle("UDP-Server aktiv", isOn: Binding(
                    get: { controller.store.udpServerEnabled },
                    set: { controller.setUDPServer(enabled: $0) }
                ))

                HStack {
                    Text("Port")
                    Spacer()
                    TextField("6969", text: $udpPortText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 84)
                    Button("Übernehmen") {
                        if let p = UInt16(udpPortText), p > 1024 {
                            controller.setUDPServer(enabled: controller.store.udpServerEnabled, port: p)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Circle()
                        .fill(controller.udpStatus.isListening ? Color.green : Color.secondary)
                        .frame(width: 8, height: 8)
                    Text(controller.udpStatus.isListening
                         ? "Lauscht auf 127.0.0.1:\(controller.udpStatus.port) • Empfangene Pakete: \(controller.udpStatus.packetCount)"
                         : "Gestoppt")
                        .font(.callout)
                    Spacer()
                    Button("Test-Paket senden") {
                        controller.sendUDPTestPacket()
                    }
                    if controller.udpOverrideActive {
                        Button("Override löschen") {
                            controller.clearUDPOverride()
                        }
                    }
                }

                if let err = controller.udpStatus.lastError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.red)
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
            } header: {
                Text("DSX / DualSenseY UDP-Bridge (für NexusMods in Wine)")
            } footer: {
                FormFooterText("Windows-Mods in Wine senden Telemetrie an 127.0.0.1:\(controller.store.udpPort) – DualSenseMac führt sie direkt am Mac aus.")
            }

            Section {
                if controller.wineSnapshot.whiskyBottles.isEmpty {
                    Text("Keine Whisky/CrossOver Bottles gefunden.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(controller.wineSnapshot.whiskyBottles) { bottle in
                        HStack {
                            Image(systemName: "wineglass").foregroundStyle(.purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bottle.name).font(.callout.bold())
                                Text(bottle.path.path)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .help(bottle.path.path)
                            }
                            Spacer()
                            if bottle.hasDSXPortFile {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                    Text("DSX Port-Datei OK")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                Button("DSX Port-Datei anlegen") {
                                    controller.installDSXPortFile(in: bottle)
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                }
            } header: {
                Text("Erkannte Whisky / CrossOver Bottles")
            }
        }
        .formStyle(.grouped)
        .onAppear {
            udpPortText = String(controller.store.udpPort)
        }
    }
}
