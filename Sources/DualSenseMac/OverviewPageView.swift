import SwiftUI
import DualSenseMacCore

/// Startseite („Übersicht“) mit PS5-inspiriertem Controller-Hero, Modus-Umschalter,
/// Live-Tastenanzeige, Bedienungshilfen-Warnung und 4 Schnellzugriff-Kacheln.
struct OverviewPageView: View {
    let controller: AppController
    @Environment(\.navigateToRoute) private var navigateToRoute

    private var engine: DesktopControlEngine { controller.desktop }

    var body: some View {
        SettingsPage(route: .overview) {
            heroCard

            if !engine.accessibilityGranted {
                AccessibilityWarningBanner(engine: engine)
            }

            if controller.globalPassthroughPaused {
                passthroughNoticeBanner
            }

            modeControlGroup

            SettingsGroup(header: L10n.t(en: "Input Test", de: "Eingabe-Test", fr: "Test d'entrée")) {
                HStack(spacing: 12) {
                    LivePressedButtonsView(engine: engine)
                    Spacer(minLength: 8)
                    Button {
                        engine.perform(.cheatSheet)
                    } label: {
                        Label(
                            L10n.t(en: "Bindings Overlay", de: "Belegung-Overlay", fr: "Superposition des touches"),
                            systemImage: "list.bullet.rectangle"
                        )
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }

            quickAccessSection
        }
    }

    // MARK: - Hero Card

    private var heroCard: some View {
        let connected = controller.anyControllerConnected
        let titleText: String = {
            if controller.hidConnected {
                return controller.hidModel.displayName
            }
            if let info = engine.controllerInfo {
                return info.kind == .other
                    ? L10n.t(en: "Controller", de: "Controller", fr: "Manette")
                    : info.kind.rawValue
            }
            return L10n.t(en: "No Controller Connected", de: "Kein Controller verbunden", fr: "Aucune manette connectée")
        }()

        let connectionDetail: String = {
            if controller.hidConnected {
                return controller.hidTransport.displayName
            }
            if engine.controllerInfo != nil {
                return "GameController"
            }
            return L10n.t(
                en: "Connect a DualSense or DualShock 4 via USB or Bluetooth",
                de: "DualSense oder DualShock 4 per USB oder Bluetooth verbinden",
                fr: "Connectez une DualSense ou DualShock 4 en USB ou Bluetooth"
            )
        }()

        let batteryPercent: Int? = {
            if controller.hidConnected && controller.menuBarBatteryPercent > 0 {
                return controller.menuBarBatteryPercent
            }
            if let pct = engine.controllerInfo?.batteryPercent, pct > 0 {
                return pct
            }
            return nil
        }()

        let isCharging: Bool = controller.hidConnected
            ? controller.hidIsCharging
            : (engine.controllerInfo?.isCharging ?? false)

        return ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(PS.heroGradient)
                .overlay(heroDecorativeBackdrop)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                )

            HStack(spacing: 20) {
                // Large Controller Silhouette
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(connected ? 0.16 : 0.08))
                        .frame(width: 82, height: 82)
                    Circle()
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                        .frame(width: 82, height: 82)
                    Image(systemName: connected ? "gamecontroller.fill" : "gamecontroller")
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(.white.opacity(connected ? 1.0 : 0.65))
                        .symbolRenderingMode(.hierarchical)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(connected ? PS.triangle : Color.orange)
                            .frame(width: 9, height: 9)
                            .shadow(color: (connected ? PS.triangle : Color.orange).opacity(0.7), radius: 4)
                        Text(connected
                             ? L10n.t(en: "Connected", de: "Verbunden", fr: "Connectée")
                             : L10n.t(en: "Waiting for connection", de: "Wartet auf Verbindung", fr: "En attente de connexion"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }

                    Text(titleText)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)

                    HStack(spacing: 8) {
                        Label(connectionDetail, systemImage: controller.hidTransport == .usb ? "cable.connector" : (connected ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.14), in: Capsule())

                        if controller.audioStatus.dualSenseAudioDeviceFound {
                            Label(
                                L10n.t(en: "USB Haptics Ready", de: "USB-Haptik bereit", fr: "Haptique USB prête"),
                                systemImage: "waveform"
                            )
                                .font(.caption.weight(.medium))
                                .foregroundStyle(PS.triangle)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.22), in: Capsule())
                        }
                    }

                    HStack(spacing: 8) {
                        Text(L10n.t(
                            en: "Profile: \(controller.activeProfile.localizedName)",
                            de: "Profil: \(controller.activeProfile.localizedName)",
                            fr: "Profil : \(controller.activeProfile.localizedName)"
                        ))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.8))
                        if !controller.wineSnapshot.primaryDisplayTarget.isEmpty {
                            Text("·")
                                .foregroundStyle(.white.opacity(0.45))
                            Text(controller.wineSnapshot.primaryDisplayTarget)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                    }
                    .padding(.top, 2)
                }

                Spacer(minLength: 12)

                VStack(alignment: .trailing, spacing: 10) {
                    BatteryRingView(percent: batteryPercent, isCharging: isCharging, size: 60)

                    Button {
                        controller.refreshHardware()
                    } label: {
                        Label(
                            L10n.t(en: "Rescan", de: "Neu scannen", fr: "Réanalyser"),
                            systemImage: "arrow.clockwise"
                        )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t(
                        en: "Rescan hardware & Wine processes",
                        de: "Hardware & Wine-Prozesse neu scannen",
                        fr: "Réanalyser le matériel et les processus Wine"
                    ))
                }
            }
            .padding(20)
        }
        .shadow(color: PS.deepBlue.opacity(0.25), radius: 12, y: 5)
    }

    private var heroDecorativeBackdrop: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 240, height: 240)
                .offset(x: 240, y: -60)
            Circle()
                .fill(PS.cross.opacity(0.08))
                .frame(width: 160, height: 160)
                .offset(x: -250, y: 70)
            // Subtle PS face-symbol watermark
            HStack(spacing: 14) {
                Text("△").foregroundStyle(PS.triangle.opacity(0.18))
                Text("○").foregroundStyle(PS.circle.opacity(0.18))
                Text("✕").foregroundStyle(PS.cross.opacity(0.18))
                Text("□").foregroundStyle(PS.square.opacity(0.18))
            }
            .font(.system(size: 16, weight: .bold))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, 10)
            .padding(.trailing, 96)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Mode Switcher & Main Toggle

    private var modeControlGroup: some View {
        SettingsGroup(header: L10n.t(en: "Control Mode", de: "Steuerungsmodus", fr: "Mode de contrôle")) {
            VStack(alignment: .leading, spacing: 12) {
                Picker(L10n.t(en: "Mode", de: "Modus", fr: "Mode"), selection: Binding(
                    get: { engine.mode },
                    set: { engine.setMode($0) }
                )) {
                    ForEach(DesktopControlEngine.Mode.allCases) { mode in
                        Label(mode.shortTitle, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                .labelsHidden()

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: engine.mode.symbol)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(modeTint)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(engine.mode.explanation)
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        if !engine.modeReason.isEmpty {
                            Text(L10n.t(
                                en: "Status: \(engine.modeReason)",
                                de: "Status: \(engine.modeReason)",
                                fr: "État : \(engine.modeReason)"
                            ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(14)

            SettingsGroupDivider()

            SettingsRow(
                title: L10n.t(
                    en: "Control Mac with Controller",
                    de: "Mac-Steuerung per Controller",
                    fr: "Contrôler le Mac à la manette"
                ),
                subtitle: L10n.t(
                    en: "Enables mouse, scrolling, shortcuts, overlays, and automatic Game Mode switching.",
                    de: "Aktiviert Maus, Scrollen, Shortcuts, Overlays und automatischen Spielmodus-Wechsel.",
                    fr: "Active la souris, le défilement, les raccourcis, les superpositions et le mode jeu automatique."
                )
            ) {
                Toggle("", isOn: Binding(
                    get: { engine.settings.enabled },
                    set: { newValue in engine.update { $0.enabled = newValue } }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
            }
        }
    }

    private var modeTint: Color {
        switch engine.mode {
        case .desktop: return PS.blue
        case .game: return .green
        case .off: return .secondary
        }
    }

    private var passthroughNoticeBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "pause.circle.fill")
                .font(.title3)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t(
                    en: "Native Passthrough is active",
                    de: "Nativer Passthrough ist aktiv",
                    fr: "Le passthrough natif est actif"
                ))
                    .font(.callout.weight(.semibold))
                Text(L10n.t(
                    en: "Adaptive triggers and audio haptics are paused so games can control the controller directly.",
                    de: "Adaptive Trigger und Audio-Haptik sind pausiert, damit Spiele den Controller direkt steuern können.",
                    fr: "Les gâchettes adaptatives et l'haptique audio sont en pause afin que les jeux contrôlent directement la manette."
                ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(L10n.t(en: "Resume", de: "Fortsetzen", fr: "Reprendre")) {
                controller.toggleGlobalPassthrough()
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.30), lineWidth: 0.75)
        )
    }

    // MARK: - 4 Quick-Access Tiles

    private var quickAccessSection: some View {
        let macroCount = engine.settings.macros.count
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t(en: "Quick Access", de: "Schnellzugriff", fr: "Accès rapide"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                QuickAccessTile(
                    title: L10n.t(en: "Button Mapping", de: "Tastenbelegung", fr: "Attribution des touches"),
                    subtitle: L10n.t(
                        en: "Customize buttons, L1 layer & app profiles",
                        de: "Tasten, L1-Ebene & App-Profile anpassen",
                        fr: "Personnaliser les touches, la couche L1 et les profils"
                    ),
                    systemImage: "square.grid.2x2.fill",
                    color: .indigo
                ) {
                    navigateToRoute(.keyMapping)
                }

                QuickAccessTile(
                    title: L10n.t(
                        en: "Quick Access & Radial Menu",
                        de: "Schnellzugriff & Radial-Menü",
                        fr: "Accès rapide & menu radial"
                    ),
                    subtitle: L10n.t(
                        en: "Radial menu, quick launch apps & game hub",
                        de: "Radial-Menü, Schnellmenü-Apps & Spiele-Hub",
                        fr: "Menu radial, lancement rapide et hub de jeux"
                    ),
                    systemImage: "circle.grid.cross.fill",
                    color: PS.blue
                ) {
                    navigateToRoute(.quickAccess)
                }

                QuickAccessTile(
                    title: L10n.t(en: "Test Voice Input", de: "Spracheingabe testen", fr: "Tester la dictée vocale"),
                    subtitle: L10n.t(
                        en: "Set up local Whisper & start dictating",
                        de: "Lokales Whisper einrichten & sprechen",
                        fr: "Configurer Whisper en local et dicter"
                    ),
                    systemImage: "mic.fill",
                    color: .orange
                ) {
                    navigateToRoute(.voice)
                }

                QuickAccessTile(
                    title: L10n.t(en: "Macros", de: "Makros", fr: "Macros"),
                    subtitle: macroCount == 0
                        ? L10n.t(
                            en: "Create key sequences & voice commands",
                            de: "Tastenabfolgen & Sprachbefehle anlegen",
                            fr: "Créer des séquences de touches et commandes vocales"
                        )
                        : (macroCount == 1
                            ? L10n.t(
                                en: "Manage & record 1 macro",
                                de: "1 Makro verwalten & aufnehmen",
                                fr: "Gérer et enregistrer 1 macro"
                            )
                            : L10n.t(
                                en: "Manage & record \(macroCount) macros",
                                de: "\(macroCount) Makros verwalten & aufnehmen",
                                fr: "Gérer et enregistrer \(macroCount) macros"
                            )),
                    systemImage: "wand.and.stars",
                    color: .purple
                ) {
                    navigateToRoute(.macros)
                }
            }
        }
    }
}

// MARK: - Quick Access Tile

private struct QuickAccessTile: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let color: Color
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconTile(systemName: systemImage, color: color, size: 32, cornerRadius: 8)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        isHovered
                        ? (colorScheme == .dark ? Color.white.opacity(0.09) : Color(nsColor: .controlBackgroundColor))
                        : (colorScheme == .dark ? Color.white.opacity(0.05) : Color(nsColor: .controlBackgroundColor).opacity(0.85))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isHovered ? PS.blue.opacity(0.45) : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08),
                        lineWidth: isHovered ? 1 : 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
