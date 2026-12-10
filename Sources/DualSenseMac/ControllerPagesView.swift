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
            Picker(L10n.t(en: "Profile", de: "Profil", fr: "Profil"), selection: Binding(
                get: { controller.store.activeProfileID },
                set: { controller.selectProfile($0) }
            )) {
                ForEach(controller.store.profiles) { profile in
                    Label(profile.localizedName, systemImage: profile.symbolName).tag(profile.id)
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
                    Label(
                        L10n.t(
                            en: "Passthrough active – custom triggers are paused.",
                            de: "Passthrough aktiv – Custom-Trigger sind pausiert.",
                            fr: "Passthrough actif – les gâchettes personnalisées sont en pause."
                        ),
                        systemImage: "pause.circle.fill"
                    )
                        .foregroundStyle(.orange)
                    Spacer()
                    Button(L10n.t(en: "Resume", de: "Fortsetzen", fr: "Reprendre")) { controller.toggleGlobalPassthrough() }
                        .controlSize(.small)
                }
                .padding(12)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if controller.udpOverrideActive {
                HStack {
                    Label(
                        L10n.t(
                            en: "Actively controlled by Wine/UDP mod (Port \(controller.store.udpPort))",
                            de: "Aktiv gesteuert durch Wine/UDP-Mod (Port \(controller.store.udpPort))",
                            fr: "Contrôlé activement par un mod Wine/UDP (Port \(controller.store.udpPort))"
                        ),
                        systemImage: "antenna.radiowaves.left.and.right"
                    )
                        .foregroundStyle(.cyan)
                    Spacer()
                    Button(L10n.t(en: "Back to Profile", de: "Zurück zu Profil", fr: "Retour au profil")) {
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

            SettingsGroup(header: L10n.t(en: "Quick Actions", de: "Schnellaktionen", fr: "Actions rapides")) {
                HStack(spacing: 8) {
                    Button(L10n.t(en: "Copy L2 → R2", de: "L2 → R2 kopieren", fr: "Copier L2 → R2")) {
                        var p = controller.activeProfile
                        p.rightTrigger = p.leftTrigger
                        controller.activeProfile = p
                    }
                    Button(L10n.t(en: "Copy R2 → L2", de: "R2 → L2 kopieren", fr: "Copier R2 → L2")) {
                        var p = controller.activeProfile
                        p.leftTrigger = p.rightTrigger
                        controller.activeProfile = p
                    }
                    Button(L10n.t(en: "Both Off", de: "Beide aus", fr: "Désactiver les deux")) {
                        var p = controller.activeProfile
                        p.leftTrigger = .off
                        p.rightTrigger = .off
                        controller.activeProfile = p
                    }
                    Spacer()
                    Button {
                        controller.testRumble()
                    } label: {
                        Label(L10n.t(en: "Test Rumble", de: "Rumble-Test", fr: "Tester les vibrations"), systemImage: "waveform")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(14)
            }

            SettingsGroup(header: L10n.t(en: "Lightbar & Player LEDs", de: "Lightbar & Player-LEDs", fr: "Barre lumineuse et LED joueur")) {
                SettingsRow(
                    title: L10n.t(en: "Lightbar Color", de: "Lightbar-Farbe", fr: "Couleur de la barre lumineuse"),
                    subtitle: L10n.t(
                        en: "Controls the LED strip around the touchpad (DualSense & DualShock 4).",
                        de: "Steuert die LED-Leiste am Touchpad (DualSense & DualShock 4).",
                        fr: "Contrôle la bande LED autour du pavé tactile (DualSense et DualShock 4)."
                    )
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
                    title: L10n.t(en: "Player LEDs", de: "Player-LEDs", fr: "LED joueur"),
                    subtitle: L10n.t(
                        en: "Small status LEDs below the touchpad (DualSense).",
                        de: "Kleine Status-LEDs unterhalb des Touchpads (DualSense).",
                        fr: "Petites LED d'état sous le pavé tactile (DualSense)."
                    )
                ) {
                    Picker(L10n.t(en: "LEDs", de: "LEDs", fr: "LED"), selection: Binding(
                        get: { controller.activeProfile.playerLEDMask },
                        set: {
                            var p = controller.activeProfile
                            p.playerLEDMask = $0
                            controller.activeProfile = p
                        }
                    )) {
                        Text(L10n.t(en: "Off", de: "Aus", fr: "Désactivées")).tag(UInt8(0x00))
                        Text(L10n.t(en: "1 LED", de: "1 LED", fr: "1 LED")).tag(UInt8(0x04))
                        Text(L10n.t(en: "2 LEDs", de: "2 LEDs", fr: "2 LED")).tag(UInt8(0x0A))
                        Text(L10n.t(en: "3 LEDs", de: "3 LEDs", fr: "3 LED")).tag(UInt8(0x15))
                        Text(L10n.t(en: "4 LEDs", de: "4 LEDs", fr: "4 LED")).tag(UInt8(0x1B))
                        Text(L10n.t(en: "All 5", de: "Alle 5", fr: "Toutes (5)")).tag(UInt8(0x1F))
                    }
                    .labelsHidden()
                    .frame(width: 130)
                }
            }
        }
    }

    private var leftTriggerEditor: some View {
        TriggerEditorView(
            title: L10n.t(en: "Left Trigger", de: "Linker Trigger", fr: "Gâchette gauche"),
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
            title: L10n.t(en: "Right Trigger", de: "Rechter Trigger", fr: "Gâchette droite"),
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
                Picker(L10n.t(en: "Controller Profile", de: "Controller-Profil", fr: "Profil de manette"), selection: Binding(
                    get: { controller.store.activeProfileID },
                    set: { controller.selectProfile($0) }
                )) {
                    ForEach(controller.store.profiles) { profile in
                        Label(profile.localizedName, systemImage: profile.symbolName).tag(profile.id)
                    }
                }

                Toggle(L10n.t(en: "Audio-to-Haptics (USB Channels 3 & 4)", de: "Audio-to-Haptics (USB Kanal 3 & 4)", fr: "Audio vers haptique (canaux USB 3 et 4)"), isOn: Binding(
                    get: { controller.activeProfile.audioHaptics.enabled },
                    set: {
                        var p = controller.activeProfile
                        p.audioHaptics.enabled = $0
                        controller.activeProfile = p
                    }
                ))

                LabeledContent(L10n.t(en: "USB Audio Device", de: "USB-Audiogerät", fr: "Périphérique audio USB")) {
                    let found = controller.audioStatus.dualSenseAudioDeviceFound
                    let deviceText = found
                        ? L10n.t(
                            en: "\(controller.audioStatus.dualSenseDeviceName) (\(controller.audioStatus.outputChannelCount) channels)",
                            de: "\(controller.audioStatus.dualSenseDeviceName) (\(controller.audioStatus.outputChannelCount) Kanäle)",
                            fr: "\(controller.audioStatus.dualSenseDeviceName) (\(controller.audioStatus.outputChannelCount) canaux)"
                        )
                        : L10n.t(
                            en: "No 4-channel DualSense USB audio device (USB-C cable required)",
                            de: "Kein 4-Kanal DualSense USB-Audiogerät (USB-C Kabel nötig)",
                            fr: "Aucun périphérique audio USB DualSense 4 canaux (câble USB-C requis)"
                        )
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
                    LabeledContent(L10n.t(en: "Audio Tap", de: "Audio-Tap", fr: "Capture audio")) {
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
                    hapticMeterRow(label: L10n.t(en: "Left (Ch 3)", de: "Links (Kanal 3)", fr: "Gauche (Canal 3)"), level: controller.audioStatus.leftLevel, color: .cyan)
                    hapticMeterRow(label: L10n.t(en: "Right (Ch 4)", de: "Rechts (Kanal 4)", fr: "Droite (Canal 4)"), level: controller.audioStatus.rightLevel, color: PS.blue)
                }
                .padding(.vertical, 2)

                HStack {
                    Spacer()
                    Button {
                        controller.testAudioHapticsPulse()
                    } label: {
                        Label(L10n.t(en: "Test Haptics (Pulse)", de: "Haptik-Test (Impuls)", fr: "Tester l'haptique (impulsion)"), systemImage: "waveform")
                    }
                }
            } header: {
                Text(L10n.t(en: "Audio-to-Haptics", de: "Audio-to-Haptics", fr: "Audio vers haptique"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "Converts game audio into real DualSense haptic feedback in real time – no BlackHole required. On first activation, macOS asks once for System Audio Recording permission. Your regular headphones and speakers remain completely unaffected.",
                    de: "Wandelt Spielsound live in echtes DualSense Haptic Feedback um – komplett ohne BlackHole. Beim ersten Aktivieren fragt macOS einmalig nach der Berechtigung „Systemaudioaufnahme“. Deine normalen Kopfhörer/Boxen bleiben komplett unverändert.",
                    fr: "Convertit le son du jeu en temps réel en véritable retour haptique DualSense, sans BlackHole. Lors de la première activation, macOS demande une seule fois l'autorisation « Enregistrement de l'audio système ». Vos écouteurs et haut-parleurs restent totalement inchangés."
                ))
            }

            Section {
                Picker(L10n.t(en: "Audio Source", de: "Audio-Quelle", fr: "Source audio"), selection: Binding(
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
                    title: L10n.t(en: "Overall Gain", de: "Gesamtstärke (Gain)", fr: "Gain global"),
                    value: audioBinding(\.gain),
                    range: 0.2...3.0,
                    format: { String(format: "%.0f%%", $0 * 100) }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Low-Pass Filter (pass bass/impacts only)", de: "Tiefpass-Filter (nur Bass/Impacts durchlassen)", fr: "Filtre passe-bas (basses et impacts uniquement)"),
                    value: audioBinding(\.lowPassHz),
                    range: 70...400,
                    format: { "\(Int($0)) Hz" }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Bass Boost (~68 Hz resonance)", de: "Bass-Boost (~68 Hz Resonanz)", fr: "Amplification des basses (résonance ~68 Hz)"),
                    value: audioBinding(\.bassBoostDB),
                    range: 0...16,
                    format: { String(format: "+%.1f dB", $0) }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Noise Gate (background suppression)", de: "Noise-Gate (Rauschunterdrückung)", fr: "Noise Gate (réduction du bruit)"),
                    value: audioBinding(\.noiseGate),
                    range: 0.0...0.12,
                    format: { String(format: "%.3f", $0) }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Stereo Separation (L/R directionality)", de: "Stereo-Trennung (L/R Richtungsgefühl)", fr: "Séparation stéréo (directionnalité G/D)"),
                    value: audioBinding(\.stereoSeparation),
                    range: 0.0...1.0,
                    format: { "\(Int($0 * 100))%" }
                )
            } header: {
                Text(L10n.t(en: "Sound Filters & Intensity (DSP)", de: "Klang-Filter & Intensität (DSP)", fr: "Filtres sonores et intensité (DSP)"))
            }

            Section {
                Toggle(L10n.t(en: "Haptic Feedback Enabled", de: "Haptisches Feedback aktiv", fr: "Retour haptique activé"), isOn: Binding(
                    get: { engine.settings.hapticFeedback },
                    set: { v in engine.update { $0.hapticFeedback = v } }
                ))

                SettingsSliderRow(
                    title: L10n.t(en: "Intensity", de: "Intensität", fr: "Intensité"),
                    value: Binding(
                        get: { engine.settings.hapticIntensity },
                        set: { v in engine.update { $0.hapticIntensity = HapticPattern.clampIntensity(v) } }
                    ),
                    range: HapticPattern.intensityRange,
                    format: { "\(Int(($0 * 100).rounded()))%" }
                )

                Toggle(L10n.t(en: "Confirm & Tab (Return, L2+R2, L1+R1)", de: "Bestätigen & Tab (Enter, L2+R2, L1+R1)", fr: "Validation et onglets (Entrée, L2+R2, L1+R1)"), isOn: Binding(
                    get: { engine.settings.hapticOnConfirm },
                    set: { v in engine.update { $0.hapticOnConfirm = v } }
                ))
                .disabled(!engine.settings.hapticFeedback)

                Toggle(L10n.t(en: "Voice Input (Start, Stop & Error)", de: "Spracheingabe (Start, Stopp & Fehler)", fr: "Dictée vocale (démarrage, arrêt et erreur)"), isOn: Binding(
                    get: { engine.settings.hapticOnVoice },
                    set: { v in engine.update { $0.hapticOnVoice = v } }
                ))
                .disabled(!engine.settings.hapticFeedback)

                Toggle(L10n.t(en: "Screen Edge (Cursor Contact)", de: "Bildschirmrand (Cursor-Kontakt)", fr: "Bord de l'écran (contact du curseur)"), isOn: Binding(
                    get: { engine.settings.hapticOnEdges },
                    set: { v in engine.update { $0.hapticOnEdges = v } }
                ))
                .disabled(!engine.settings.hapticFeedback)

                Toggle(L10n.t(en: "Low Battery (below 15%)", de: "Niedriger Akkustand (unter 15 %)", fr: "Batterie faible (sous 15 %)"), isOn: Binding(
                    get: { engine.settings.hapticOnBattery },
                    set: { v in engine.update { $0.hapticOnBattery = v } }
                ))
                .disabled(!engine.settings.hapticFeedback)

                Toggle(L10n.t(en: "Announce Mode Changes (Vibration & HUD)", de: "Moduswechsel mit Vibration & Einblendung", fr: "Annoncer les changements de mode (vibration et bandeau)"), isOn: Binding(
                    get: { engine.settings.announceModeChanges },
                    set: { v in engine.update { $0.announceModeChanges = v } }
                ))

                HStack {
                    Text(L10n.t(en: "Patterns to Preview", de: "Muster zum Ausprobieren", fr: "Motifs à essayer"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !controller.anyControllerConnected {
                        Text(L10n.t(en: "Connect a controller to test", de: "Controller verbinden zum Testen", fr: "Connectez une manette pour tester"))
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
                            Label(L10n.t(en: "Play", de: "Abspielen", fr: "Lire"), systemImage: "play.fill")
                        }
                        .controlSize(.small)
                        .disabled(!controller.anyControllerConnected)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text(L10n.t(en: "Rumble Feedback", de: "Rumble-Feedback", fr: "Retour par vibration"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "Controls haptic vibration patterns for Mac control. In Game Mode or while Passthrough is active, no UI haptics are sent to the controller, and USB Audio-to-Haptics (Channels 3 & 4) is released again after each pattern.",
                    de: "Steuert haptische Vibrationsmuster für die Mac-Steuerung. Im Spielmodus und bei aktivem Passthrough wird keine UI-Haptik an den Controller gesendet, und USB-Audio-Haptik (Kanal 3 & 4) wird nach jedem Muster wieder freigegeben.",
                    fr: "Contrôle les motifs de vibration haptique pour le contrôle du Mac. En mode jeu ou lorsque le Passthrough est actif, aucun retour haptique d'interface n'est envoyé à la manette, et l'audio haptique USB (canaux 3 et 4) est libéré après chaque motif."
                ))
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
                LabeledContent(L10n.t(en: "Current Mode", de: "Aktueller Modus", fr: "Mode actuel")) {
                    HStack(spacing: 10) {
                        StatusPill(
                            text: localizedModeTitle(engine.mode),
                            systemImage: engine.mode.symbol,
                            tint: engine.mode == .game ? .green : (engine.mode == .desktop ? PS.blue : .secondary)
                        )
                        Button(engine.mode == .game
                               ? L10n.t(en: "Switch to Desktop Mode", de: "Zum Desktopmodus", fr: "Passer en mode bureau")
                               : L10n.t(en: "Switch to Game Mode", de: "Zum Spielmodus", fr: "Passer en mode jeu")) {
                            engine.toggleGameMode()
                        }
                        .disabled(engine.mode == .off)
                    }
                }

                Toggle(L10n.t(en: "Native Passthrough (Pause Triggers & Audio-to-Haptics)", de: "Nativer Passthrough (Trigger & Audio-Haptik pausieren)", fr: "Passthrough natif (mettre en pause gâchettes et audio haptique)"), isOn: Binding(
                    get: { controller.globalPassthroughPaused },
                    set: { _ in controller.toggleGlobalPassthrough() }
                ))

                Picker(L10n.t(en: "PS Short Press in Game", de: "PS kurz im Spiel", fr: "Appui court PS en jeu"), selection: desktopBind(\.gamePSTap)) {
                    Text(L10n.t(en: "Home: Desktop ⇄ Back to Game", de: "Home: Schreibtisch ⇄ zurück ins Spiel", fr: "Accueil : Bureau ⇄ Retour au jeu")).tag(DesktopAction.gameHome)
                    Text(L10n.t(en: "Screenshot Tool", de: "Bildschirmfoto-Werkzeug", fr: "Outil de capture d'écran")).tag(DesktopAction.screenshotTool)
                    Text(L10n.t(en: "Mute / Unmute", de: "Ton aus/an", fr: "Couper / rétablir le son")).tag(DesktopAction.media(.mute))
                    Text(L10n.t(en: "Play / Pause", de: "Play / Pause", fr: "Lecture / Pause")).tag(DesktopAction.media(.playPause))
                    Text(L10n.t(en: "Apple Dictation", de: "Apple-Diktat", fr: "Dictée Apple")).tag(DesktopAction.dictation)
                    Text(L10n.t(en: "Next Trigger Profile", de: "Nächstes Trigger-Profil", fr: "Profil de gâchettes suivant")).tag(DesktopAction.nextProfile)
                    Text(L10n.t(en: "Nothing (Pass PS to Game)", de: "Nichts (PS bleibt beim Spiel)", fr: "Aucune action (laisser PS au jeu)")).tag(DesktopAction.none)
                }
            } header: {
                Text(L10n.t(en: "Game Mode & Passthrough", de: "Spielmodus & Passthrough", fr: "Mode jeu et Passthrough"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "In Game Mode, the controller belongs entirely to the game. Hold the PS button or press Create + Options at any time to switch back. Passthrough temporarily pauses custom triggers for games with native DualSense support.",
                    de: "Im Spielmodus gehört der Controller komplett dem Spiel. PS-Taste lang drücken oder Create + Options wechselt jederzeit zurück. Passthrough pausiert Custom-Trigger temporär für Spiele mit nativem DualSense-Support.",
                    fr: "En mode jeu, la manette appartient entièrement au jeu. Maintenez le bouton PS ou appuyez sur Create + Options à tout moment pour revenir. Le Passthrough met temporairement en pause les gâchettes personnalisées pour les jeux compatibles nativement avec la DualSense."
                ))
            }

            Section {
                Toggle(L10n.t(en: "Automatically detect games (Games category, Steam)", de: "Spiele automatisch erkennen (App-Kategorie „Spiele“, Steam)", fr: "Détecter automatiquement les jeux (catégorie Jeux, Steam)"), isOn: desktopBind(\.autoGameModeForGameApps))
                Toggle(L10n.t(en: "Auto-detect Wine / Whisky / CrossOver games", de: "Wine / Whisky / CrossOver-Spiele automatisch", fr: "Détecter automatiquement les jeux Wine / Whisky / CrossOver"), isOn: desktopBind(\.autoGameModeForWine))

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t(en: "Active App", de: "Aktive App", fr: "App active"))
                        Text(engine.frontmostName.isEmpty ? "–" : engine.frontmostName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L10n.t(en: "Mark as Game", de: "Als Spiel merken", fr: "Marquer comme jeu")) { engine.addCurrentAppToGameList() }
                        .disabled(engine.frontmostBundleID.isEmpty)
                    Button(L10n.t(en: "Always Desktop", de: "Immer Desktop", fr: "Toujours bureau")) {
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
                Text(L10n.t(en: "Automatic Detection", de: "Automatische Erkennung", fr: "Détection automatique"))
            }

            Section {
                bundleRows(keyPath: \.gameModeBundleIDs, emptyText: L10n.t(en: "No manually added games.", de: "Keine manuell hinterlegten Spiele.", fr: "Aucun jeu ajouté manuellement."))
            } header: {
                Text(L10n.t(en: "Always Game Mode", de: "Immer Spielmodus", fr: "Toujours en mode jeu"))
            }

            Section {
                bundleRows(keyPath: \.desktopOnlyBundleIDs, emptyText: L10n.t(en: "No manually added desktop apps.", de: "Keine manuell hinterlegten Desktop-Apps.", fr: "Aucune app de bureau ajoutée manuellement."))
            } header: {
                Text(L10n.t(en: "Always Desktop Mode (e.g., Browser for Cloud Gaming)", de: "Immer Desktopmodus (z. B. Browser für Cloud-Gaming)", fr: "Toujours en mode bureau (ex. navigateur pour le cloud gaming)"))
            }

            Section {
                Picker(L10n.t(en: "Active Controller Profile", de: "Aktives Controller-Profil", fr: "Profil de manette actif"), selection: Binding(
                    get: { controller.store.activeProfileID },
                    set: { controller.selectProfile($0) }
                )) {
                    ForEach(controller.store.profiles) { profile in
                        Label(profile.localizedName, systemImage: profile.symbolName).tag(profile.id)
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
                                Text(profile.localizedName)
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
                        Label(L10n.t(en: "New Profile", de: "Neues Profil", fr: "Nouveau profil"), systemImage: "plus")
                    }
                    Button {
                        controller.duplicateActiveProfile()
                    } label: {
                        Label(L10n.t(en: "Duplicate", de: "Duplizieren", fr: "Dupliquer"), systemImage: "doc.on.doc")
                    }
                    Spacer()
                    if controller.store.profiles.count > 1 {
                        Button(role: .destructive) {
                            controller.deleteProfile(controller.activeProfile.id)
                        } label: {
                            Label(L10n.t(en: "Delete Active Profile", de: "Aktives Profil löschen", fr: "Supprimer le profil actif"), systemImage: "trash")
                        }
                    }
                }

                TextField(L10n.t(en: "Profile Name", de: "Profilname", fr: "Nom du profil"), text: Binding(
                    get: { controller.activeProfile.name },
                    set: {
                        var p = controller.activeProfile
                        p.name = $0
                        controller.activeProfile = p
                    }
                ))

                Toggle(L10n.t(en: "Auto-Switch on Game/App Change", de: "Auto-Switch bei Spiel-/App-Wechsel aktiv", fr: "Changement automatique selon le jeu ou l'app"), isOn: Binding(
                    get: { controller.store.autoSwitchEnabled },
                    set: { controller.setAutoSwitch(enabled: $0) }
                ))

                Toggle(L10n.t(en: "Reset Triggers on App Quit", de: "Trigger beim Beenden der App zurücksetzen", fr: "Réinitialiser les gâchettes à la fermeture de l'app"), isOn: Binding(
                    get: { controller.store.resetTriggersOnQuit },
                    set: { controller.setResetOnQuit($0) }
                ))

                Picker(L10n.t(en: "Fallback Profile (Desktop)", de: "Fallback-Profil (Desktop)", fr: "Profil par défaut (Bureau)"), selection: Binding(
                    get: { controller.store.defaultFallbackProfileID },
                    set: { controller.setDefaultFallbackProfile($0) }
                )) {
                    ForEach(controller.store.profiles) { p in
                        Text(p.localizedName).tag(p.id)
                    }
                }

                HStack(spacing: 10) {
                    IconTile(systemName: NavigationRoute.keyMapping.symbolName, color: PS.routeColor(for: .keyMapping), size: 22, cornerRadius: 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t(en: "App Profiles (Buttons)", de: "App-Profile (Tasten)", fr: "Profils d'app (boutons)"))
                            .font(.callout.weight(.medium))
                        Text(L10n.t(
                            en: "Create custom button mappings per Mac app (e.g., Spotify, VLC) under Button Mapping.",
                            de: "Eigene Tastenbelegungen pro Mac-App (z. B. Spotify, VLC) legst du unter Tastenbelegung an.",
                            fr: "Créez des mappages de boutons dédiés par app Mac (ex. Spotify, VLC) dans Attribution des touches."
                        ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button(L10n.t(en: "Open", de: "Öffnen", fr: "Ouvrir")) {
                        navigateToRoute(.keyMapping)
                    }
                    .controlSize(.small)
                }
            } header: {
                Text(L10n.t(en: "Controller Profiles (Triggers, Light, Haptics)", de: "Controller-Profile (Trigger, Licht, Haptik)", fr: "Profils de manette (gâchettes, lumière, haptique)"))
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t(en: "Detected Target", de: "Erkanntes Ziel", fr: "Cible détectée"))
                        Text(controller.wineSnapshot.primaryDisplayTarget)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        controller.addRuleForCurrentGameToActiveProfile()
                    } label: {
                        Label(L10n.t(en: "Use Active Game", de: "Aktives Spiel übernehmen", fr: "Utiliser le jeu actif"), systemImage: "wand.and.stars")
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

                    TextField(L10n.t(en: "e.g. Cyberpunk2077.exe or eldenring.exe", de: "z. B. Cyberpunk2077.exe oder eldenring.exe", fr: "ex. Cyberpunk2077.exe ou eldenring.exe"), text: $newRulePattern)
                        .textFieldStyle(.roundedBorder)

                    Button(L10n.t(en: "Add", de: "Hinzufügen", fr: "Ajouter")) {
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
                    Text(L10n.t(
                        en: "No rules yet – this profile is selected manually.",
                        de: "Noch keine Regeln – dieses Profil wird manuell gewählt.",
                        fr: "Aucune règle pour le moment – ce profil est sélectionné manuellement."
                    ))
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
                Text(L10n.t(
                    en: "Auto-Switch Rules for “\(controller.activeProfile.localizedName)”",
                    de: "Auto-Switch-Regeln für „\(controller.activeProfile.localizedName)“",
                    fr: "Règles de bascule auto pour « \(controller.activeProfile.localizedName) »"
                ))
            }
        }
        .formStyle(.grouped)
    }

    private func localizedModeTitle(_ mode: DesktopControlEngine.Mode) -> String {
        switch mode {
        case .desktop:
            return L10n.t(en: "Desktop Mode", de: "Desktopmodus", fr: "Mode bureau")
        case .game:
            return L10n.t(en: "Game Mode", de: "Spielmodus", fr: "Mode jeu")
        case .off:
            return L10n.t(en: "Off", de: "Aus", fr: "Désactivé")
        }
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
                Picker(L10n.t(en: "Controller Profile", de: "Controller-Profil", fr: "Profil de manette"), selection: Binding(
                    get: { controller.store.activeProfileID },
                    set: { controller.selectProfile($0) }
                )) {
                    ForEach(controller.store.profiles) { profile in
                        Label(profile.localizedName, systemImage: profile.symbolName).tag(profile.id)
                    }
                }

                Picker(L10n.t(en: "Trigger Behavior in This Profile", de: "Trigger-Verhalten in diesem Profil", fr: "Comportement des gâchettes dans ce profil"), selection: Binding(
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
                    Text(L10n.t(
                        en: "Non-Exclusive HID: DualSenseMac never blocks your input in Wine, Whisky, or Steam.",
                        de: "Non-Exclusive HID: DualSenseMac blockiert niemals deine Eingaben in Wine, Whisky oder Steam.",
                        fr: "HID non exclusif : DualSenseMac ne bloque jamais vos entrées dans Wine, Whisky ou Steam."
                    ))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } header: {
                Text(L10n.t(en: "Wine / Whisky HID Compatibility", de: "Wine / Whisky HID-Kompatibilität", fr: "Compatibilité HID Wine / Whisky"))
            } footer: {
                FormFooterText(controller.activeProfile.wineBehavior.description)
            }

            Section {
                HStack {
                    Text(controller.wineSnapshot.activeWineProcesses.isEmpty
                         ? L10n.t(
                             en: "No Windows game is currently running under Wine/Whisky.",
                             de: "Aktuell läuft kein Windows-Spiel unter Wine/Whisky.",
                             fr: "Aucun jeu Windows n'est actuellement exécuté sous Wine/Whisky."
                         )
                         : L10n.t(
                             en: "\(controller.wineSnapshot.activeWineProcesses.count) active Wine processes",
                             de: "\(controller.wineSnapshot.activeWineProcesses.count) aktive Wine-Prozesse",
                             fr: "\(controller.wineSnapshot.activeWineProcesses.count) processus Wine actifs"
                         ))
                        .foregroundStyle(controller.wineSnapshot.activeWineProcesses.isEmpty ? .secondary : .primary)
                    Spacer()
                    Button(L10n.t(en: "Rescan", de: "Neu scannen", fr: "Analyser à nouveau")) { controller.refreshHardware() }
                }

                ForEach(controller.wineSnapshot.activeWineProcesses) { proc in
                    HStack {
                        Image(systemName: "terminal.fill").foregroundStyle(.cyan)
                        Text(proc.exeName).font(.callout.monospaced().bold())
                        Text("PID \(proc.pid)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.t(en: "+ Add Rule", de: "+ Als Regel", fr: "+ Comme règle")) {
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
                Text(L10n.t(en: "Running Wine / Windows .exe Games", de: "Laufende Wine / Windows .exe Spiele", fr: "Jeux Wine / Windows .exe en cours"))
            }

            Section {
                Toggle(L10n.t(en: "UDP Server Enabled", de: "UDP-Server aktiv", fr: "Serveur UDP activé"), isOn: Binding(
                    get: { controller.store.udpServerEnabled },
                    set: { controller.setUDPServer(enabled: $0) }
                ))

                HStack {
                    Text(L10n.t(en: "Port", de: "Port", fr: "Port"))
                    Spacer()
                    TextField("6969", text: $udpPortText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 84)
                    Button(L10n.t(en: "Apply", de: "Übernehmen", fr: "Appliquer")) {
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
                         ? L10n.t(
                             en: "Listening on 127.0.0.1:\(controller.udpStatus.port) • Received packets: \(controller.udpStatus.packetCount)",
                             de: "Lauscht auf 127.0.0.1:\(controller.udpStatus.port) • Empfangene Pakete: \(controller.udpStatus.packetCount)",
                             fr: "À l'écoute sur 127.0.0.1:\(controller.udpStatus.port) • Paquets reçus : \(controller.udpStatus.packetCount)"
                         )
                         : L10n.t(en: "Stopped", de: "Gestoppt", fr: "Arrêté"))
                        .font(.callout)
                    Spacer()
                    Button(L10n.t(en: "Send Test Packet", de: "Test-Paket senden", fr: "Envoyer un paquet test")) {
                        controller.sendUDPTestPacket()
                    }
                    if controller.udpOverrideActive {
                        Button(L10n.t(en: "Clear Override", de: "Override löschen", fr: "Effacer le remplacement")) {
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
                Text(L10n.t(en: "DSX / DualSenseY UDP Bridge (for NexusMods in Wine)", de: "DSX / DualSenseY UDP-Bridge (für NexusMods in Wine)", fr: "Pont UDP DSX / DualSenseY (pour NexusMods dans Wine)"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "Windows mods in Wine send telemetry to 127.0.0.1:\(controller.store.udpPort) – DualSenseMac executes them directly on your Mac.",
                    de: "Windows-Mods in Wine senden Telemetrie an 127.0.0.1:\(controller.store.udpPort) – DualSenseMac führt sie direkt am Mac aus.",
                    fr: "Les mods Windows dans Wine envoient leur télémétrie vers 127.0.0.1:\(controller.store.udpPort) – DualSenseMac les exécute directement sur votre Mac."
                ))
            }

            Section {
                if controller.wineSnapshot.whiskyBottles.isEmpty {
                    Text(L10n.t(
                        en: "No Whisky/CrossOver bottles found.",
                        de: "Keine Whisky/CrossOver Bottles gefunden.",
                        fr: "Aucune bouteille Whisky/CrossOver trouvée."
                    ))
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
                                    Text(L10n.t(en: "DSX Port File OK", de: "DSX Port-Datei OK", fr: "Fichier de port DSX OK"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                Button(L10n.t(en: "Create DSX Port File", de: "DSX Port-Datei anlegen", fr: "Créer le fichier de port DSX")) {
                                    controller.installDSXPortFile(in: bottle)
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                }
            } header: {
                Text(L10n.t(en: "Detected Whisky / CrossOver Bottles", de: "Erkannte Whisky / CrossOver Bottles", fr: "Bouteilles Whisky / CrossOver détectées"))
            }
        }
        .formStyle(.grouped)
        .onAppear {
            udpPortText = String(controller.store.udpPort)
        }
    }
}
