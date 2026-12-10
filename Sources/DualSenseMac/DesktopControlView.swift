import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ServiceManagement
import DualSenseMacCore

// MARK: - Shared Action Menu Sections

@MainActor
enum DesktopActionMenuHelper {
    static func menuSections(macros: [Macro]) -> [(String, [DesktopAction])] {
        let p = DesktopAction.presets
        func pick(_ filter: (DesktopAction) -> Bool) -> [DesktopAction] { p.filter(filter) }
        return [
            (L10n.t(en: "Mouse", de: "Maus", fr: "Souris"), [.none, .leftClick, .rightClick, .middleClick, .doubleClick, .analogScrollUp, .analogScrollDown, .precisionCursor, .turboCursor]),
            (L10n.t(en: "System", de: "System", fr: "Système"), [.appSwitcherNext, .appSwitcherPrevious, .missionControl, .appExpose, .showDesktop, .spaceLeft, .spaceRight, .spotlight, .notificationCenter, .voiceInput, .dictation, .screenshotTool, .lockScreen, .fullscreen, .minimize, .closeWindow, .quitApp]),
            (L10n.t(en: "Browser", de: "Browser", fr: "Navigateur"), [.browserBack, .browserForward, .tabNext, .tabPrevious, .newTab, .closeTab, .reopenTab, .reload, .addressBar, .zoomIn, .zoomOut]),
            (L10n.t(en: "Keys", de: "Tasten", fr: "Touches"), [.enter, .escape, .backspace, .tabKey, .arrowUp, .arrowDown, .arrowLeft, .arrowRight, .pageUp, .pageDown, .copy, .paste, .cut, .undo, .selectAll]),
            (L10n.t(en: "Media", de: "Medien", fr: "Médias"), pick { if case .media = $0 { return true } else { return false } }),
            ("DualSenseMac", [.onScreenKeyboard, .quickMenu, .radialMenu, .gameHub, .toggleGameMode, .gameHome, .toggleDesktopControl, .cheatSheet, .nextProfile]),
            (L10n.t(en: "Macros", de: "Makros", fr: "Macros"), macros.map { DesktopAction.macro(id: $0.id, name: $0.name) })
        ].filter { !$0.1.isEmpty }
    }

    static func radialMenuSections(macros: [Macro]) -> [(String, [DesktopAction])] {
        menuSections(macros: macros).compactMap { title, actions in
            let allowed = actions.filter(\.isAllowedInRadial)
            return allowed.isEmpty ? nil : (title, allowed)
        }
    }
}

// MARK: - Page: Maus & Scrollen

struct MouseScrollPageView: View {
    let engine: DesktopControlEngine

    private func bind<T>(_ keyPath: WritableKeyPath<DesktopControlSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.settings[keyPath: keyPath] },
            set: { newValue in engine.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    var body: some View {
        Form {
            FormPageHeader(route: .mouseScroll)

            Section {
                SettingsSliderRow(
                    title: L10n.t(en: "Cursor Speed", de: "Cursor-Tempo", fr: "Vitesse du curseur"),
                    value: bind(\.cursorSpeed),
                    range: 400...4000,
                    format: { "\(Int($0)) pt/s" }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Precision Curve", de: "Feinfühligkeit (Kurve)", fr: "Courbe de sensibilité"),
                    value: bind(\.curveExponent),
                    range: 1...3.5,
                    format: { String(format: "%.1f×", $0) }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Deadzone", de: "Totzone", fr: "Zone morte"),
                    value: bind(\.deadzone),
                    range: 0.03...0.35,
                    format: { "\(Int($0 * 100)) %" }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Edge Acceleration", de: "Rand-Beschleunigung", fr: "Accélération en bordure"),
                    value: bind(\.rimAcceleration),
                    range: 0...1.5,
                    format: { "+\(Int($0 * 100)) %" }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Precision Cursor (Full)", de: "Präzisions-Cursor (voll)", fr: "Curseur de précision (max)"),
                    value: bind(\.precisionFactor),
                    range: 0.08...0.8,
                    format: { "\(Int($0 * 100)) %" }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Turbo Cursor (Full)", de: "Turbo-Cursor (voll)", fr: "Curseur turbo (max)"),
                    value: bind(\.turboFactor),
                    range: 1.2...5,
                    format: { String(format: "%.1f×", $0) }
                )
            } header: {
                Text(L10n.t(en: "Mouse & Cursor", de: "Maus & Cursor", fr: "Souris et curseur"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "Left stick moves the cursor when \"Swap Sticks\" is off. Edge acceleration kicks in smoothly at full deflection.",
                    de: "Linker Stick steuert den Cursor, wenn „Sticks tauschen“ aus ist. Rand-Beschleunigung greift sanft bei vollem Anschlag.",
                    fr: "Le stick gauche déplace le curseur lorsque « Inverser les sticks » est désactivé. L'accélération en bordure s'active en douceur à pleine inclinaison."
                ))
            }

            Section {
                SettingsSliderRow(
                    title: L10n.t(en: "Scroll Speed", de: "Scroll-Tempo", fr: "Vitesse de défilement"),
                    value: bind(\.scrollSpeed),
                    range: 60...2500,
                    format: { "\(Int($0)) px/s" }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Scroll Curve", de: "Scroll-Feinfühligkeit (Kurve)", fr: "Courbe de défilement"),
                    value: bind(\.scrollCurve),
                    range: 1...4,
                    format: { String(format: "%.1f×", $0) }
                )
                SettingsSliderRow(
                    title: L10n.t(en: "Trigger Scrolling (L2/R2 Fully Pressed)", de: "Trigger-Scrollen (L2/R2 voll gedrückt)", fr: "Défilement par gâchettes (L2/R2 à fond)"),
                    value: bind(\.triggerScrollSpeed),
                    range: 100...2000,
                    format: { "\(Int($0)) px/s" }
                )
                Toggle(isOn: bind(\.triggerChordEnter)) {
                    HStack(spacing: 6) {
                        ButtonGlyph(button: .l2)
                        Text("+")
                        ButtonGlyph(button: .r2)
                        Text(L10n.t(en: "together = Return", de: "gleichzeitig = Enter", fr: "ensemble = Entrée"))
                    }
                }
                SettingsSliderRow(
                    title: L10n.t(en: "Touchpad Sensitivity", de: "Touchpad-Empfindlichkeit", fr: "Sensibilité du pavé tactile"),
                    value: bind(\.touchpadSensitivity),
                    range: 0.3...3,
                    format: { String(format: "%.1f×", $0) }
                )
                Toggle(L10n.t(en: "Invert Vertical Scrolling ↕", de: "Scrollen ↕ umkehren", fr: "Inverser le défilement ↕"), isOn: bind(\.invertScrollY))
                Toggle(L10n.t(en: "Invert Horizontal Scrolling ↔", de: "Scrollen ↔ umkehren", fr: "Inverser le défilement ↔"), isOn: bind(\.invertScrollX))
            } header: {
                Text(L10n.t(en: "Scrolling & Touchpad", de: "Scrollen & Touchpad", fr: "Défilement et pavé tactile"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "Touchpad: 1 finger moves the cursor, 2 fingers scroll, and a 2-finger click triggers a right-click.",
                    de: "Touchpad: 1 Finger bewegt den Cursor, 2 Finger scrollen, Klick mit 2 Fingern löst einen Rechtsklick aus.",
                    fr: "Pavé tactile : 1 doigt déplace le curseur, 2 doigts font défiler, un clic à 2 doigts effectue un clic droit."
                ))
            }

            Section {
                Toggle(L10n.t(en: "Swap Sticks (Right = Mouse, Left = Scroll)", de: "Sticks tauschen (rechts = Maus, links = Scrollen)", fr: "Inverser les sticks (droit = souris, gauche = défilement)"), isOn: bind(\.swapSticks))
                SettingsSliderRow(
                    title: L10n.t(en: "Hold Threshold", de: "Halten-Schwelle", fr: "Seuil d'appui long"),
                    value: bind(\.holdThreshold),
                    range: 0.25...1.0,
                    format: { String(format: "%.2f s", $0) }
                )
            } header: {
                Text(L10n.t(en: "Controls", de: "Bedienung", fr: "Commandes"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "Pressing a button longer than this triggers its Hold action (e.g., Radial Menu or Game Mode).",
                    de: "Ab dieser Dauer gilt ein langer Tastendruck als „Halten“-Aktion (z. B. Radial-Menü oder Spielmodus).",
                    fr: "Au-delà de cette durée, un appui déclenche l'action « Maintenir » (ex. : menu radial ou mode jeu)."
                ))
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Page: Tastenbelegung (Belegung + App-Profile)

struct KeyMappingPageView: View {
    let engine: DesktopControlEngine
    @Environment(\.navigateToRoute) private var navigateToRoute
    @Environment(\.colorScheme) private var colorScheme

    @State private var editingCombo: EditingCombo?
    @State private var expandedAppProfile: UUID?
    @State private var installedTemplates: [AppBindingProfile] = []
    @State private var appURLCache: [String: URL] = [:]

    struct EditingCombo: Identifiable {
        enum Slot { case tap, hold, layer }
        /// nil = global binding, non-nil = override inside the given AppBindingProfile.
        let profileID: UUID?
        let button: ControllerButton
        let slot: Slot
        var combo: KeyCombo
        var id: String { "\(profileID?.uuidString ?? "global")-\(button.rawValue)-\(slot)" }
    }

    private var menuSections: [(String, [DesktopAction])] {
        DesktopActionMenuHelper.menuSections(macros: engine.settings.macros)
    }

    private var profileBundleIDs: [String] {
        engine.settings.appProfiles.map(\.bundleID)
    }

    var body: some View {
        SettingsPage(
            route: .keyMapping,
            maxWidth: 760
        ) {
            Button {
                engine.perform(.cheatSheet)
            } label: {
                Label(L10n.t(en: "Bindings Overlay", de: "Belegung-Overlay", fr: "Aperçu des commandes"), systemImage: "list.bullet.rectangle")
            }
            .controlSize(.small)
        } content: {
            mappingSection
            appProfilesSection
        }
        .task {
            refreshInstalledTemplates()
        }
        .task(id: profileBundleIDs) {
            refreshAppURLCache()
        }
        .sheet(item: $editingCombo) { item in
            KeyComboEditor(combo: item.combo) { result in
                if let result { apply(.keyCombo(result), to: item.button, slot: item.slot, profileID: item.profileID) }
                editingCombo = nil
            }
        }
    }

    private func refreshInstalledTemplates() {
        installedTemplates = AppBindingProfile.templates.filter {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleID) != nil
        }
    }

    private func refreshAppURLCache() {
        var urls: [String: URL] = [:]
        for bundleID in profileBundleIDs where !bundleID.isEmpty {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                urls[bundleID] = url
            }
        }
        appURLCache = urls
    }

    // MARK: Global Mapping Table

    private var mappingSection: some View {
        SettingsGroup(
            header: L10n.t(en: "Global Button Mapping · Hold L1 = Second Layer", de: "Globale Tastenbelegung · L1 gedrückt halten = zweite Ebene", fr: "Attribution globale · Maintenir L1 = seconde couche"),
            footer: L10n.t(
                en: "Sticks: left = mouse, right = scroll · L2/R2 = analog scroll (pressure = speed) · L1 + right stick = volume · Touchpad: 1 finger mouse, 2 fingers scroll, 2-finger click = right-click · D-Pad ←/→ holds ⌘ for App Switcher, ✕ confirms.",
                de: "Sticks: links = Maus, rechts = Scrollen · L2/R2 = analog scrollen (Druck = Tempo) · L1 + rechter Stick = Lautstärke · Touchpad: 1 Finger Maus, 2 Finger Scrollen, Klick mit 2 Fingern = Rechtsklick · Steuerkreuz ←/→ hält ⌘ für den App-Umschalter, ✕ bestätigt.",
                fr: "Sticks : gauche = souris, droit = défilement · L2/R2 = défilement analogique (pression = vitesse) · L1 + stick droit = volume · Pavé tactile : 1 doigt souris, 2 doigts défilement, clic à 2 doigts = clic droit · Croix ←/→ maintient ⌘ pour le sélecteur d'apps, ✕ confirme."
            ),
            contentPadding: 14
        ) {
            Button(L10n.t(en: "Restore Defaults", de: "Standard wiederherstellen", fr: "Rétablir par défaut")) { engine.resetBindings() }
                .controlSize(.small)
        } content: {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 7) {
                GridRow {
                    Text(L10n.t(en: "Button", de: "Taste", fr: "Bouton"))
                    Text(L10n.t(en: "Press", de: "Drücken", fr: "Appui"))
                    Text(L10n.t(en: "Hold", de: "Halten", fr: "Maintien"))
                    Text(L10n.t(en: "L1 + Button", de: "L1 + Taste", fr: "L1 + bouton"))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

                Divider()
                    .gridCellUnsizedAxes(.horizontal)

                ForEach(engine.settings.bindings) { binding in
                    GridRow {
                        ButtonGlyph(button: binding.button, showLabel: true, size: .compact)
                            .frame(minWidth: 122, maxWidth: 152, alignment: .leading)
                        actionPicker(binding.button, slot: .tap, current: binding.tap)
                        if binding.button == desktopLayerButton {
                            Text(L10n.t(en: "Layer Button", de: "Ebenen-Taste", fr: "Touche de couche"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("–")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            actionPicker(binding.button, slot: .hold, current: binding.hold)
                            actionPicker(binding.button, slot: .layer, current: binding.layer)
                        }
                    }
                }
            }
        }
    }

    private func actionPicker(
        _ button: ControllerButton,
        slot: EditingCombo.Slot,
        current: DesktopAction,
        profileID: UUID? = nil,
        dimmed: Bool = false
    ) -> some View {
        Menu {
            ForEach(menuSections, id: \.0) { section in
                Section(section.0) {
                    ForEach(section.1) { action in
                        Button(action.displayName) { apply(action, to: button, slot: slot, profileID: profileID) }
                    }
                }
            }
            Divider()
            Button(L10n.t(en: "Custom Key Shortcut…", de: "Eigene Tastenkombination…", fr: "Raccourci clavier personnalisé…")) {
                var start = KeyCombo(0, command: true)
                if case .keyCombo(let c) = current { start = c }
                editingCombo = EditingCombo(profileID: profileID, button: button, slot: slot, combo: start)
            }
            Button(L10n.t(en: "Open App…", de: "App öffnen…", fr: "Ouvrir une app…")) { pickApp(for: button, slot: slot, profileID: profileID) }
        } label: {
            Text(current == .none ? "–" : current.displayName)
                .lineLimit(1)
                .foregroundStyle(dimmed ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }

    private func apply(_ action: DesktopAction, to button: ControllerButton, slot: EditingCombo.Slot, profileID: UUID? = nil) {
        engine.update { settings in
            if let profileID {
                guard let idx = settings.appProfiles.firstIndex(where: { $0.id == profileID }) else { return }
                var b = settings.appProfiles[idx].override(for: button) ?? settings.binding(for: button)
                switch slot {
                case .tap: b.tap = action
                case .hold: b.hold = action
                case .layer: b.layer = action
                }
                settings.appProfiles[idx].setOverride(b)
            } else {
                var b = settings.binding(for: button)
                switch slot {
                case .tap: b.tap = action
                case .hold: b.hold = action
                case .layer: b.layer = action
                }
                settings.setBinding(b)
            }
        }
    }

    private func pickApp(for button: ControllerButton, slot: EditingCombo.Slot, profileID: UUID? = nil) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            apply(.openApp(path: url.path), to: button, slot: slot, profileID: profileID)
        }
    }

    // MARK: Per-App Profiles

    private var appProfilesSection: some View {
        SettingsGroup(
            header: L10n.t(en: "App Profiles (Buttons)", de: "App-Profile (Tasten)", fr: "Profils d'apps (boutons)"),
            footer: L10n.t(
                en: "Custom button mappings for individual apps. Any unchanged buttons continue using your global mapping.",
                de: "Eigene Tastenbelegungen für einzelne Apps. Alle nicht angepassten Tasten nutzen weiterhin deine globale Belegung.",
                fr: "Attributions personnalisées par app. Les boutons non modifiés conservent votre attribution globale."
            ),
            contentPadding: 14
        ) {
            HStack(spacing: 6) {
                Menu(L10n.t(en: "Template", de: "Vorlage", fr: "Modèle")) {
                    if installedTemplates.isEmpty {
                        Text(L10n.t(en: "No matching apps installed (Spotify, VLC, IINA)", de: "Keine passenden Apps installiert (Spotify, VLC, IINA)", fr: "Aucune app compatible installée (Spotify, VLC, IINA)"))
                    } else {
                        ForEach(installedTemplates, id: \.bundleID) { template in
                            let exists = engine.settings.appProfile(for: template.bundleID) != nil
                            Button(exists
                                   ? L10n.t(en: "\(template.appName) (already added)", de: "\(template.appName) (bereits vorhanden)", fr: "\(template.appName) (déjà ajouté)")
                                   : template.appName) {
                                addProfileTemplate(template)
                            }
                            .disabled(exists)
                        }
                    }
                }
                .fixedSize()
                .controlSize(.small)

                Button {
                    addProfileForCurrentApp()
                } label: {
                    Label(L10n.t(en: "Current App", de: "Aktuelle App", fr: "App active"), systemImage: "macwindow.badge.plus")
                }
                .controlSize(.small)
                .disabled(engine.frontmostBundleID.isEmpty)
                .help(engine.frontmostName.isEmpty
                      ? L10n.t(en: "Switch to an app first to create a profile for it", de: "Wechsle kurz zu einer App, um ein Profil für sie anzulegen", fr: "Basculez brièvement vers une app pour lui créer un profil")
                      : L10n.t(en: "Create profile for \(engine.frontmostName)", de: "Profil für \(engine.frontmostName) anlegen", fr: "Créer un profil pour \(engine.frontmostName)"))

                Button {
                    pickAppForProfile()
                } label: {
                    Label(L10n.t(en: "Add…", de: "Hinzufügen…", fr: "Ajouter…"), systemImage: "plus")
                }
                .controlSize(.small)
            }
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if engine.settings.appProfiles.isEmpty {
                    Text(L10n.t(en: "No app profiles created yet.", de: "Noch keine App-Profile angelegt.", fr: "Aucun profil d'app créé pour le moment."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(engine.settings.appProfiles.enumerated()), id: \.element.id) { idx, profile in
                    if idx > 0 { Divider() }
                    appProfileRow(profile)
                }

                Divider()

                HStack(spacing: 10) {
                    IconTile(systemName: NavigationRoute.gameMode.symbolName, color: PS.routeColor(for: .gameMode), size: 22, cornerRadius: 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t(en: "Controller Profiles (Triggers, Light, Haptics)", de: "Controller-Profile (Trigger, Licht, Haptik)", fr: "Profils manette (gâchettes, lumière, haptique)"))
                            .font(.callout.weight(.medium))
                        Text(L10n.t(
                            en: "Manage per-game adaptive triggers, lightbar, and audio haptics under Game Mode.",
                            de: "Adaptive Trigger, Lightbar und Audio-Haptik pro Spiel verwaltest du unter Spielmodus.",
                            fr: "Gérez les gâchettes adaptatives, la barre lumineuse et l'haptique audio par jeu dans Mode jeu."
                        ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button(L10n.t(en: "Open", de: "Öffnen", fr: "Ouvrir")) {
                        navigateToRoute(.gameMode)
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder
    private func appProfileRow(_ profile: AppBindingProfile) -> some View {
        let isOpen = expandedAppProfile == profile.id
        let isActive = engine.activeAppProfile?.id == profile.id
        let appURL = appURLCache[profile.bundleID]
        let overrideText: String = {
            switch profile.overrides.count {
            case 0: return L10n.t(en: "same as global", de: "wie global", fr: "comme global")
            case 1: return L10n.t(en: "1 button customized", de: "1 Taste angepasst", fr: "1 bouton personnalisé")
            default: return L10n.t(en: "\(profile.overrides.count) buttons customized", de: "\(profile.overrides.count) Tasten angepasst", fr: "\(profile.overrides.count) boutons personnalisés")
            }
        }()

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    expandedAppProfile = isOpen ? nil : profile.id
                } label: {
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right").frame(width: 14)
                }
                .buttonStyle(.borderless)
                if let appURL {
                    Image(nsImage: IconCache.icon(for: appURL.path))
                        .resizable().frame(width: 20, height: 20)
                } else {
                    Image(systemName: "app.dashed")
                        .frame(width: 20, height: 20)
                        .foregroundStyle(.secondary)
                }
                Text(profile.appName.isEmpty ? profile.bundleID : profile.appName)
                    .font(.body.weight(.medium))
                Text(profile.bundleID)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text("· \(overrideText)")
                    .font(.caption)
                    .foregroundStyle(profile.overrides.isEmpty ? Color.secondary : PS.adaptiveBlue(for: colorScheme))
                if appURL == nil {
                    StatusPill(text: L10n.t(en: "Not Installed", de: "nicht installiert", fr: "Non installée"), tint: .orange)
                }
                if isActive {
                    StatusPill(text: L10n.t(en: "Active", de: "Aktiv", fr: "Actif"), tint: .green)
                }
                Spacer()
                Button(role: .destructive) {
                    if expandedAppProfile == profile.id { expandedAppProfile = nil }
                    engine.update { $0.appProfiles.removeAll { $0.id == profile.id } }
                } label: {
                    Label(L10n.t(en: "Delete", de: "Löschen", fr: "Supprimer"), systemImage: "trash")
                }
                .controlSize(.small)
            }
            if isOpen {
                appProfileEditor(profile).padding(.leading, 22)
            }
        }
    }

    @ViewBuilder
    private func appProfileEditor(_ profile: AppBindingProfile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.t(en: "Pick an action for any button to override it for this app.", de: "Wähle bei einer Taste eine Aktion, um sie für diese App zu überschreiben.", fr: "Choisissez une action pour un bouton afin de la remplacer dans cette app."))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.t(en: "Reset All", de: "Alle zurücksetzen", fr: "Tout réinitialiser")) {
                    editAppProfile(profile.id) { $0.overrides.removeAll() }
                }
                .controlSize(.small)
                .disabled(profile.overrides.isEmpty)
            }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                GridRow {
                    Text(L10n.t(en: "Button", de: "Taste", fr: "Bouton"))
                    Text(L10n.t(en: "Status", de: "Status", fr: "État"))
                    Text(L10n.t(en: "Press", de: "Drücken", fr: "Appui"))
                    Text(L10n.t(en: "Hold", de: "Halten", fr: "Maintien"))
                    Text(L10n.t(en: "L1 + Button", de: "L1 + Taste", fr: "L1 + bouton"))
                }
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)

                ForEach(engine.settings.bindings) { globalBinding in
                    let button = globalBinding.button
                    let custom = profile.override(for: button)
                    let isOverridden = custom != nil
                    let effective = custom ?? globalBinding
                    GridRow {
                        ButtonGlyph(button: button, showLabel: false, size: .compact)
                            .help(button.displayName)
                            .frame(minWidth: 52, alignment: .leading)
                        HStack(spacing: 4) {
                            if isOverridden {
                                StatusPill(text: L10n.t(en: "Custom", de: "Eigene", fr: "Perso"), tint: PS.blue)
                                Button {
                                    editAppProfile(profile.id) { $0.removeOverride(for: button) }
                                } label: {
                                    Image(systemName: "arrow.uturn.backward.circle.fill")
                                }
                                .buttonStyle(.borderless)
                                .help(L10n.t(en: "Reset to global binding", de: "Auf globale Belegung zurücksetzen", fr: "Rétablir l'attribution globale"))
                            } else {
                                Text(L10n.t(en: "global", de: "global", fr: "global"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 78, alignment: .leading)
                        actionPicker(button, slot: .tap, current: effective.tap, profileID: profile.id, dimmed: !isOverridden)
                        if button == desktopLayerButton {
                            Text(L10n.t(en: "Layer Button", de: "Ebenen-Taste", fr: "Touche de couche")).font(.caption).foregroundStyle(.secondary)
                            Text("–").foregroundStyle(.secondary)
                        } else {
                            actionPicker(button, slot: .hold, current: effective.hold, profileID: profile.id, dimmed: !isOverridden)
                            actionPicker(button, slot: .layer, current: effective.layer, profileID: profile.id, dimmed: !isOverridden)
                        }
                    }
                }
            }
        }
    }

    private func editAppProfile(_ id: UUID, _ change: (inout AppBindingProfile) -> Void) {
        engine.update { s in
            guard let i = s.appProfiles.firstIndex(where: { $0.id == id }) else { return }
            change(&s.appProfiles[i])
        }
    }

    private func addOrOpenAppProfile(bundleID: String, appName: String, overrides: [ButtonBinding] = []) {
        guard !bundleID.isEmpty, bundleID != Bundle.main.bundleIdentifier else { return }
        if let existing = engine.settings.appProfile(for: bundleID) {
            expandedAppProfile = existing.id
            return
        }
        let cleanName = appName.isEmpty ? bundleID : appName
        let profile = AppBindingProfile(bundleID: bundleID, appName: cleanName, overrides: overrides)
        engine.update { $0.appProfiles.append(profile) }
        expandedAppProfile = profile.id
    }

    private func addProfileForCurrentApp() {
        let bundleID = engine.frontmostBundleID
        guard !bundleID.isEmpty else { return }
        let name = engine.frontmostName.isEmpty
            ? (engine.frontmostURL?.deletingPathExtension().lastPathComponent ?? bundleID)
            : engine.frontmostName
        addOrOpenAppProfile(bundleID: bundleID, appName: name)
    }

    private func pickAppForProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            guard let bundle = Bundle(url: url),
                  let bundleID = bundle.bundleIdentifier, !bundleID.isEmpty else { return }
            let appName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            addOrOpenAppProfile(bundleID: bundleID, appName: appName)
        }
    }

    private func addProfileTemplate(_ template: AppBindingProfile) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: template.bundleID) else { return }
        let appName = (Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? template.appName
        addOrOpenAppProfile(bundleID: template.bundleID, appName: appName, overrides: template.overrides)
    }
}

// MARK: - Page: Schnellzugriff (Overlays, Radial-Menü, Schnellmenü-Apps, Spiele-Hub)

struct QuickAccessPageView: View {
    let engine: DesktopControlEngine
    @Environment(\.navigateToRoute) private var navigateToRoute

    @State private var editingRadialCombo: RadialComboEdit?
    @State private var hoveredRadialSlot: Int?
    @State private var quickLaunchInstalled: [String: Bool] = [:]

    struct RadialComboEdit: Identifiable {
        let slotIndex: Int
        var combo: KeyCombo
        var id: Int { slotIndex }
    }

    private var radialMenuSections: [(String, [DesktopAction])] {
        DesktopActionMenuHelper.radialMenuSections(macros: engine.settings.macros)
    }

    private var quickLaunchPaths: [String] {
        engine.settings.quickLaunch.map(\.path)
    }

    var body: some View {
        SettingsPage(route: .quickAccess, maxWidth: 760) {
            Button {
                navigateToRoute(.keyMapping)
            } label: {
                Label(L10n.t(en: "Edit Bindings", de: "Belegung anpassen", fr: "Modifier les boutons"), systemImage: "square.grid.2x2")
            }
            .controlSize(.small)
        } content: {
            launcherShortcutsSection
            radialMenuSection
            quickLaunchAppsSection
            gameHubSection
        }
        .task(id: quickLaunchPaths) {
            var map: [String: Bool] = [:]
            for path in quickLaunchPaths {
                map[path] = FileManager.default.fileExists(atPath: path)
            }
            quickLaunchInstalled = map
        }
        .onDisappear {
            hoveredRadialSlot = nil
        }
        .sheet(item: $editingRadialCombo) { item in
            KeyComboEditor(combo: item.combo) { result in
                if let result { applyRadialAction(.keyCombo(result), to: item.slotIndex) }
                editingRadialCombo = nil
            }
        }
    }

    // MARK: Launcher Overview with Dynamic ButtonGlyphs

    private var launcherShortcutsSection: some View {
        let radialStick = engine.settings.swapSticks
            ? L10n.t(en: "left stick", de: "linker Stick", fr: "stick gauche")
            : L10n.t(en: "right stick", de: "rechter Stick", fr: "stick droit")
        return SettingsGroup(
            header: L10n.t(en: "How to Open Overlays", de: "So öffnest du deine Overlays", fr: "Ouvrir vos menus superposés"),
            footer: L10n.t(
                en: "These buttons always match your current global mapping and update automatically when you change them under Button Mapping.",
                de: "Die Tasten entsprechen immer deiner aktuellen globalen Belegung und aktualisieren sich automatisch, wenn du sie unter Tastenbelegung änderst.",
                fr: "Ces boutons correspondent toujours à votre attribution globale et se mettent à jour automatiquement lorsque vous la modifiez."
            )
        ) {
            launcherShortcutRow(
                title: L10n.t(en: "Radial Menu", de: "Radial-Menü", fr: "Menu radial"),
                subtitle: L10n.t(en: "Pick from 8 quick actions using the \(radialStick)", de: "8 Schnellaktionen per \(radialStick) wählen", fr: "Choisissez 8 actions rapides avec le \(radialStick)"),
                symbol: "circle.grid.cross.fill",
                color: .indigo,
                action: .radialMenu,
                extraHint: "+ \(radialStick)"
            )
            SettingsGroupDivider()
            launcherShortcutRow(
                title: L10n.t(en: "Quick Menu", de: "Schnellmenü", fr: "Menu rapide"),
                subtitle: L10n.t(en: "Favorite apps, overlays & system actions", de: "Lieblings-Apps, Overlays & Systemaktionen", fr: "Apps favorites, menus et actions système"),
                symbol: "square.grid.2x2.fill",
                color: PS.blue,
                action: .quickMenu
            )
            SettingsGroupDivider()
            launcherShortcutRow(
                title: L10n.t(en: "Game Hub", de: "Spiele-Hub", fr: "Hub de jeux"),
                subtitle: L10n.t(en: "Launch installed games & launchers directly", de: "Installierte Spiele & Launcher direkt starten", fr: "Lancez directement vos jeux et lanceurs installés"),
                symbol: "gamecontroller.fill",
                color: .green,
                action: .gameHub
            )
            SettingsGroupDivider()
            launcherShortcutRow(
                title: L10n.t(en: "On-Screen Keyboard", de: "Bildschirmtastatur", fr: "Clavier virtuel"),
                subtitle: L10n.t(en: "Type with stick/D-Pad and word suggestions", de: "Tippen mit Stick/Steuerkreuz und Wortvorschlägen", fr: "Saisissez au stick/croix avec suggestions de mots"),
                symbol: "keyboard",
                color: .purple,
                action: .onScreenKeyboard
            )
        }
    }

    @ViewBuilder
    private func launcherShortcutRow(
        title: String,
        subtitle: String,
        symbol: String,
        color: Color,
        action: DesktopAction,
        extraHint: String? = nil
    ) -> some View {
        let triggers = engine.settings.triggers(for: action)
        HStack(spacing: 12) {
            IconTile(systemName: symbol, color: color, size: 28, cornerRadius: 7)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            triggerBadgeView(for: action, triggers: triggers, extraHint: extraHint)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func triggerBadgeView(
        for action: DesktopAction,
        triggers: [DesktopControlSettings.ActionTrigger],
        extraHint: String?
    ) -> some View {
        if triggers.isEmpty {
            if action == .gameHub {
                let inRadial = engine.settings.isInRadialMenu(.gameHub)
                Text(inRadial
                     ? L10n.t(en: "In Quick Menu & Radial Menu", de: "Im Schnellmenü & Radial-Menü", fr: "Dans le menu rapide et le menu radial")
                     : L10n.t(en: "In Quick Menu", de: "Im Schnellmenü", fr: "Dans le menu rapide"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button(L10n.t(en: "Assign Button", de: "Taste zuweisen", fr: "Attribuer un bouton")) {
                    navigateToRoute(.keyMapping)
                }
                .controlSize(.small)
            }
        } else {
            HStack(spacing: 6) {
                ForEach(Array(triggers.enumerated()), id: \.offset) { idx, trigger in
                    if idx > 0 {
                        Text(L10n.t(en: "or", de: "oder", fr: "ou"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    triggerGlyph(trigger)
                }
                if let extraHint {
                    Text(extraHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func triggerGlyph(_ trigger: DesktopControlSettings.ActionTrigger) -> some View {
        switch trigger.kind {
        case .tap:
            HStack(spacing: 4) {
                ButtonGlyph(button: trigger.button, size: .compact)
                Text(L10n.t(en: "press", de: "drücken", fr: "appuyer"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .hold:
            HStack(spacing: 4) {
                ButtonGlyph(button: trigger.button, size: .compact)
                Text(L10n.t(en: "hold", de: "halten", fr: "maintenir"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .layer:
            HStack(spacing: 4) {
                ButtonGlyph(button: desktopLayerButton, size: .compact)
                Text("+")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                ButtonGlyph(button: trigger.button, size: .compact)
            }
        }
    }

    // MARK: Radial Menu Editor

    private var radialMenuSection: some View {
        let items = DesktopControlSettings.completeRadialItems(engine.settings.radialItems)
        let triggers = engine.settings.triggers(for: .radialMenu)
        let radialStickLabel = engine.settings.swapSticks
            ? L10n.t(en: "left stick", de: "linker Stick", fr: "stick gauche")
            : L10n.t(en: "right stick", de: "rechter Stick", fr: "stick droit")
        let triggerNames = triggers.map { trigger -> String in
            switch trigger.kind {
            case .tap: return trigger.button.shortName
            case .hold: return L10n.t(en: "\(trigger.button.shortName) (hold)", de: "\(trigger.button.shortName) (halten)", fr: "\(trigger.button.shortName) (maintenir)")
            case .layer: return "\(desktopLayerButton.shortName) + \(trigger.button.shortName)"
            }
        }
        let triggerHint = triggerNames.isEmpty
            ? L10n.t(
                en: "Assign \"Radial Menu (Stick Select)\" to a button under Button Mapping.",
                de: "Lege „Radial-Menü (Stick wählt)“ unter Tastenbelegung auf eine Taste.",
                fr: "Attribuez « Menu radial (sélection au stick) » à un bouton dans Attribution des boutons."
            )
            : L10n.t(
                en: "\(triggerNames.joined(separator: " / ")) opens · \(radialStickLabel) aims · ✕ or R3 runs · ○ closes. While held: aim + release runs immediately.",
                de: "\(triggerNames.joined(separator: " / ")) öffnet · \(radialStickLabel) zeigt · ✕ oder R3 führt aus · ○ schließt. Gehalten: Stick + Loslassen führt sofort aus.",
                fr: "\(triggerNames.joined(separator: " / ")) ouvre · \(radialStickLabel) vise · ✕ ou R3 exécute · ○ ferme. En maintenant : visez puis relâchez pour exécuter."
            )

        return SettingsGroup(
            header: L10n.t(en: "Radial Menu", de: "Radial-Menü", fr: "Menu radial"),
            footer: triggerHint,
            contentPadding: 14
        ) {
            Button(L10n.t(en: "Restore Defaults", de: "Standard wiederherstellen", fr: "Rétablir par défaut")) {
                engine.update { $0.radialItems = RadialItem.defaults }
            }
            .controlSize(.small)
        } content: {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 16) {
                    radialSlotGrid(items: items)
                    radialPreview(items: items)
                }
                VStack(alignment: .center, spacing: 14) {
                    radialSlotGrid(items: items)
                    radialPreview(items: items)
                }
            }
        }
    }

    private func radialSlotGrid(items: [RadialItem]) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                Text(L10n.t(en: "Direction", de: "Richtung", fr: "Direction"))
                Text(L10n.t(en: "Action", de: "Aktion", fr: "Action"))
                Text(L10n.t(en: "Custom Label", de: "Eigenes Label", fr: "Libellé perso"))
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)

            ForEach(0..<RadialItem.slotCount, id: \.self) { index in
                let item = items[index]
                GridRow {
                    Text(RadialMenuMath.directionLabels[index])
                        .font(.callout)
                        .frame(width: 102, alignment: .leading)
                    radialActionPicker(slot: index, current: item.action)
                    TextField(
                        item.action == .none ? "–" : item.action.shortLabel,
                        text: Binding(
                            get: { item.label },
                            set: { newValue in
                                engine.update { settings in
                                    var updated = DesktopControlSettings.completeRadialItems(settings.radialItems)
                                    updated[index].label = newValue
                                    settings.radialItems = updated
                                }
                            }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 100, maxWidth: 130)
                }
                .onHover { hovering in
                    if hovering {
                        hoveredRadialSlot = index
                    } else if hoveredRadialSlot == index {
                        hoveredRadialSlot = nil
                    }
                }
            }
        }
    }

    private func radialPreview(items: [RadialItem]) -> some View {
        VStack(spacing: 6) {
            RadialWheelView(
                items: items,
                selectedIndex: hoveredRadialSlot,
                diameter: 192,
                isPreview: true
            )
            Text(L10n.t(en: "Preview (0° = top)", de: "Vorschau (0° = oben)", fr: "Aperçu (0° = haut)"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func radialActionPicker(slot index: Int, current: DesktopAction) -> some View {
        Menu {
            ForEach(radialMenuSections, id: \.0) { section in
                Section(section.0) {
                    ForEach(section.1) { action in
                        Button(action.displayName) { applyRadialAction(action, to: index) }
                    }
                }
            }
            Divider()
            Button(L10n.t(en: "Custom Key Shortcut…", de: "Eigene Tastenkombination…", fr: "Raccourci clavier personnalisé…")) {
                var start = KeyCombo(0, command: true)
                if case .keyCombo(let c) = current { start = c }
                editingRadialCombo = RadialComboEdit(slotIndex: index, combo: start)
            }
            Button(L10n.t(en: "Open App…", de: "App öffnen…", fr: "Ouvrir une app…")) { pickAppForRadialSlot(index) }
        } label: {
            Text(current == .none ? "–" : current.displayName)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }

    private func applyRadialAction(_ action: DesktopAction, to index: Int) {
        guard action.isAllowedInRadial else { return }
        engine.update { settings in
            var updated = DesktopControlSettings.completeRadialItems(settings.radialItems)
            guard updated.indices.contains(index) else { return }
            updated[index].action = action
            settings.radialItems = updated
        }
    }

    private func pickAppForRadialSlot(_ index: Int) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            applyRadialAction(.openApp(path: url.path), to: index)
        }
    }

    // MARK: Quick Menu Apps

    private var quickLaunchAppsSection: some View {
        SettingsGroup(
            header: L10n.t(en: "Quick Menu Apps", de: "Schnellmenü-Apps", fr: "Apps du menu rapide"),
            footer: L10n.t(
                en: "These apps appear as tiles right inside the Quick Menu alongside your system actions.",
                de: "Diese Apps erscheinen als Kacheln direkt im Schnellmenü neben deinen Systemaktionen.",
                fr: "Ces apps apparaissent sous forme de vignettes dans le menu rapide, à côté de vos actions système."
            ),
            contentPadding: 14
        ) {
            Button {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.application]
                panel.allowsMultipleSelection = true
                panel.directoryURL = URL(fileURLWithPath: "/Applications")
                if panel.runModal() == .OK {
                    engine.update { s in
                        for url in panel.urls {
                            s.quickLaunch.append(QuickLaunchItem(name: url.deletingPathExtension().lastPathComponent, path: url.path))
                        }
                    }
                }
            } label: {
                Label(L10n.t(en: "Add App…", de: "App hinzufügen…", fr: "Ajouter une app…"), systemImage: "plus")
            }
            .controlSize(.small)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if engine.settings.quickLaunch.isEmpty {
                    Text(L10n.t(en: "No Quick Menu apps added yet.", de: "Noch keine Schnellmenü-Apps hinterlegt.", fr: "Aucune app ajoutée au menu rapide."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(Array(engine.settings.quickLaunch.enumerated()), id: \.element.id) { idx, item in
                    if idx > 0 { Divider() }
                    HStack(spacing: 10) {
                        Image(nsImage: IconCache.icon(for: item.path))
                            .resizable().frame(width: 20, height: 20)
                        Text(item.name)
                            .font(.body)
                        if quickLaunchInstalled[item.path] == false {
                            StatusPill(text: L10n.t(en: "Not Installed", de: "nicht installiert", fr: "Non installée"), tint: .orange)
                        }
                        Spacer()
                        Button {
                            engine.update { $0.quickLaunch.removeAll { $0.id == item.id } }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(L10n.t(en: "Remove \(item.name)", de: "\(item.name) entfernen", fr: "Supprimer \(item.name)"))
                    }
                }
            }
        }
    }

    // MARK: Game Hub Info

    private var gameHubSection: some View {
        SettingsGroup(
            header: L10n.t(en: "Game Hub", de: "Spiele-Hub", fr: "Hub de jeux"),
            footer: L10n.t(
                en: "Launching a game from Game Hub automatically switches DualSenseMac into Game Mode.",
                de: "Beim Starten eines Spiels aus dem Spiele-Hub wechselt DualSenseMac automatisch in den Spielmodus.",
                fr: "Lancer un jeu depuis le Hub de jeux active automatiquement le mode jeu dans DualSenseMac."
            )
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.t(
                    en: "Game Hub automatically discovers your games when opened — no manual setup required:",
                    de: "Der Spiele-Hub sammelt deine Spiele automatisch beim Öffnen – ohne manuelle Pflege:",
                    fr: "Le Hub de jeux détecte automatiquement vos jeux à l'ouverture, sans configuration manuelle :"
                ))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 5) {
                    gameSourceBullet(L10n.t(
                        en: "macOS games in /Applications & ~/Applications (Games category)",
                        de: "macOS-Spiele aus /Applications & ~/Applications (App-Kategorie „Spiele“)",
                        fr: "Jeux macOS dans /Applications et ~/Applications (catégorie « Jeux »)"
                    ))
                    gameSourceBullet(L10n.t(
                        en: "Steam library under Library/Application Support/Steam/steamapps/common",
                        de: "Steam-Bibliothek unter Library/Application Support/Steam/steamapps/common",
                        fr: "Bibliothèque Steam dans Library/Application Support/Steam/steamapps/common"
                    ))
                    gameSourceBullet(L10n.t(
                        en: "Launchers & emulators (Steam, Heroic, Epic, Whisky, CrossOver, Battle.net, GOG, OpenEmu, RetroArch, Dolphin, PCSX2, PPSSPP)",
                        de: "Launcher & Emulatoren (Steam, Heroic, Epic, Whisky, CrossOver, Battle.net, GOG, OpenEmu, RetroArch, Dolphin, PCSX2, PPSSPP)",
                        fr: "Lanceurs et émulateurs (Steam, Heroic, Epic, Whisky, CrossOver, Battle.net, GOG, OpenEmu, RetroArch, Dolphin, PCSX2, PPSSPP)"
                    ))
                }

                Divider()

                HStack(spacing: 10) {
                    IconTile(systemName: NavigationRoute.gameMode.symbolName, color: PS.routeColor(for: .gameMode), size: 22, cornerRadius: 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t(en: "Automatic Game Detection & Exceptions", de: "Automatische Spielerkennung & Ausnahmen", fr: "Détection automatique des jeux et exceptions"))
                            .font(.callout.weight(.medium))
                        Text(L10n.t(
                            en: "Choose which apps always run in Game Mode or Desktop Mode under Game Mode.",
                            de: "Lege unter Spielmodus fest, welche Apps immer im Spiel- oder Desktopmodus laufen.",
                            fr: "Définissez dans Mode jeu quelles apps utilisent toujours le mode jeu ou le mode bureau."
                        ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button(L10n.t(en: "Test Game Hub", de: "Spiele-Hub testen", fr: "Tester le Hub de jeux")) {
                        engine.perform(.gameHub)
                    }
                    .controlSize(.small)
                    Button(L10n.t(en: "Open Game Mode", de: "Spielmodus öffnen", fr: "Ouvrir Mode jeu")) {
                        navigateToRoute(.gameMode)
                    }
                    .controlSize(.small)
                }
            }
            .padding(14)
        }
    }

    private func gameSourceBullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Page: Sprache (Whisper, lokal)

struct VoicePageView: View {
    let engine: DesktopControlEngine
    @State private var downloading = false
    @State private var cliPath: String?
    @State private var serverPath: String?
    @State private var resolvedModelPath: String?
    @State private var inputDevices: [AudioInputDevices.Device] = []
    @State private var micAuthorized = false

    private func bind<T>(_ keyPath: WritableKeyPath<DesktopControlSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.settings[keyPath: keyPath] },
            set: { newValue in engine.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    private var fixedVoiceCommands: [String] {
        [
            L10n.t(en: "new tab", de: "neuer Tab", fr: "nouvel onglet"),
            L10n.t(en: "close tab", de: "Tab schließen", fr: "fermer l'onglet"),
            L10n.t(en: "back", de: "zurück", fr: "retour"),
            L10n.t(en: "copy", de: "kopieren", fr: "copier"),
            L10n.t(en: "paste", de: "einfügen", fr: "coller"),
            L10n.t(en: "save", de: "speichern", fr: "enregistrer"),
            L10n.t(en: "undo", de: "rückgängig", fr: "annuler"),
            L10n.t(en: "volume up", de: "lauter", fr: "plus fort"),
            L10n.t(en: "pause", de: "Pause", fr: "pause"),
            L10n.t(en: "next track", de: "nächster Titel", fr: "piste suivante"),
            L10n.t(en: "fullscreen", de: "Vollbild", fr: "plein écran"),
            L10n.t(en: "screenshot", de: "Screenshot", fr: "capture d'écran")
        ]
    }

    private func refreshEnvironment() {
        cliPath = VoiceInputService.cliPath
        serverPath = VoiceInputService.serverPath
        resolvedModelPath = VoiceInputService.resolvedModelPath(configuredPath: engine.settings.voiceModelPath)
        inputDevices = AudioInputDevices.all()
        micAuthorized = VoiceInputService.micAuthorized
    }

    var body: some View {
        let cli = cliPath
        let server = serverPath
        let model = resolvedModelPath
        let missingConfiguredModel = !engine.settings.voiceModelPath.isEmpty && model == nil

        Form {
            FormPageHeader(route: .voice)

            Section {
                LabeledContent(L10n.t(en: "Status", de: "Status", fr: "État")) {
                    switch engine.voiceState {
                    case .recording:
                        StatusPill(text: L10n.t(en: "Recording", de: "Nimmt auf", fr: "Enregistrement"), systemImage: "record.circle", tint: .red)
                    case .transcribing:
                        StatusPill(text: L10n.t(en: "Transcribing", de: "Transkribiert", fr: "Transcription"), systemImage: "waveform", tint: .orange)
                    case .idle:
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text(L10n.t(en: "Ready", de: "Bereit", fr: "Prêt"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                LabeledContent("whisper-cli") {
                    statusValue(
                        cli != nil,
                        ok: cli ?? "",
                        missing: L10n.t(en: "missing — Terminal: brew install whisper-cpp", de: "fehlt – Terminal: brew install whisper-cpp", fr: "introuvable — Terminal : brew install whisper-cpp"),
                        fullPath: cli
                    )
                }
                LabeledContent(L10n.t(en: "Model", de: "Modell", fr: "Modèle")) {
                    statusValue(
                        model != nil,
                        ok: model.map { ($0 as NSString).lastPathComponent } ?? "",
                        missing: missingConfiguredModel
                            ? L10n.t(en: "selected file is missing or empty", de: "gewählte Datei fehlt oder ist leer", fr: "fichier sélectionné introuvable ou vide")
                            : L10n.t(en: "none found", de: "keines gefunden", fr: "aucun trouvé"),
                        fullPath: model
                    )
                }
                LabeledContent(L10n.t(en: "Microphone Access", de: "Mikrofon-Zugriff", fr: "Accès au microphone")) {
                    statusValue(
                        micAuthorized,
                        ok: L10n.t(en: "allowed", de: "erlaubt", fr: "autorisé"),
                        missing: L10n.t(en: "requested on first use", de: "wird beim ersten Sprechen angefragt", fr: "demandé à la première utilisation")
                    )
                }
            } header: {
                Text(L10n.t(en: "Whisper Status", de: "Whisper-Status", fr: "État de Whisper"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "Mute button or L3: hold and speak, release → text is typed at your cursor. Tap briefly to toggle recording on/off. Everything stays local on your Mac — no Apple dictation, no cloud.",
                    de: "Mikrofon-Taste oder L3: halten und sprechen, loslassen → der Text wird dort eingetippt, wo dein Cursor steht. Kurz tippen = Aufnahme läuft, bis du nochmal drückst. Alles bleibt lokal auf deinem Mac – kein Apple-Diktat, keine Cloud.",
                    fr: "Bouton micro ou L3 : maintenez pour parler, relâchez → le texte s'insère au curseur. Appui bref : l'enregistrement continue jusqu'au prochain appui. Tout reste local sur votre Mac — sans dictée Apple ni cloud."
                ))
            }

            Section {
                Picker(L10n.t(en: "Microphone", de: "Mikrofon", fr: "Microphone"), selection: bind(\.voiceInputDeviceUID)) {
                    Text(L10n.t(en: "System Default", de: "Systemstandard", fr: "Par défaut du système")).tag("")
                    ForEach(inputDevices, id: \.uid) { device in
                        Text(device.name).tag(device.uid)
                    }
                    if !engine.settings.voiceInputDeviceUID.isEmpty,
                       !inputDevices.contains(where: { $0.uid == engine.settings.voiceInputDeviceUID }) {
                        Text(L10n.t(en: "Selected microphone (disconnected → System Default)", de: "Gewähltes Mikrofon (nicht verbunden → Systemstandard)", fr: "Microphone sélectionné (déconnecté → par défaut)")).tag(engine.settings.voiceInputDeviceUID)
                    }
                }

                Picker(L10n.t(en: "Language", de: "Sprache", fr: "Langue"), selection: bind(\.voiceLanguage)) {
                    Text(L10n.t(en: "German", de: "Deutsch", fr: "Allemand")).tag("de")
                    Text(L10n.t(en: "English", de: "Englisch", fr: "Anglais")).tag("en")
                    Text(L10n.t(en: "French", de: "Französisch", fr: "Français")).tag("fr")
                    Text(L10n.t(en: "Automatic", de: "Automatisch", fr: "Automatique")).tag("auto")
                }

                Toggle(L10n.t(en: "Press Return afterwards (chats, search)", de: "Danach Return drücken (Chats, Suche)", fr: "Appuyer sur Entrée ensuite (chats, recherche)"), isOn: bind(\.voicePressEnter))
            } header: {
                Text(L10n.t(en: "Recording & Language", de: "Aufnahme & Sprache", fr: "Enregistrement et langue"))
            }

            Section {
                Toggle(L10n.t(en: "Run voice commands instead of typing", de: "Sprachbefehle ausführen statt tippen", fr: "Exécuter les commandes vocales au lieu de saisir"), isOn: bind(\.voiceCommandsEnabled))

                if engine.settings.voiceCommandsEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.t(
                            en: "Built-in commands (only trigger when the entire phrase is a command):",
                            de: "Feste Befehle (greifen nur, wenn der ganze Satz ein Befehl ist):",
                            fr: "Commandes intégrées (actives uniquement si toute la phrase est une commande) :"
                        ))
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        FlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                            ForEach(fixedVoiceCommands, id: \.self) { command in
                                Text(command)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.07), in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                                    )
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            voicePatternRow(
                                L10n.t(en: "open …", de: "öffne …", fr: "ouvre …"),
                                detail: L10n.t(en: "Spotify, YouTube, or \"example dot com\"", de: "Spotify, YouTube oder „spiegel punkt de“", fr: "Spotify, YouTube ou « exemple point fr »")
                            )
                            voicePatternRow(
                                L10n.t(en: "search for …", de: "suche nach …", fr: "recherche …"),
                                detail: L10n.t(en: "Web search in your default browser", de: "Websuche im Standardbrowser", fr: "Recherche web dans le navigateur par défaut")
                            )
                            voicePatternRow(
                                L10n.t(en: "macro <Name>", de: "Makro <Name>", fr: "macro <Nom>"),
                                detail: L10n.t(en: "or a macro's custom voice command", de: "oder eigener Sprachbefehl eines Makros", fr: "ou commande vocale personnalisée d'une macro")
                            )
                        }
                        .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
                }

                Toggle(L10n.t(en: "Fast Mode (keep model in memory, ~1 GB RAM)", de: "Schnellmodus (Modell im Speicher halten, ~1 GB RAM)", fr: "Mode rapide (garder le modèle en mémoire, ~1 Go RAM)"), isOn: bind(\.voiceFastMode))
            } header: {
                Text(L10n.t(en: "Behavior & Performance", de: "Verhalten & Leistung", fr: "Comportement et performances"))
            } footer: {
                if engine.settings.voiceFastMode {
                    FormFooterText(
                        server != nil
                            ? L10n.t(
                                en: "Fast Mode: starts a local whisper-server (127.0.0.1 only) on demand and stops it automatically after 10 min of inactivity. Falls back to whisper-cli on error.",
                                de: "Schnellmodus: startet bei Bedarf einen lokalen whisper-server (nur 127.0.0.1) und beendet ihn nach 10 Min. Pause automatisch. Bei Fehlern greift automatisch whisper-cli.",
                                fr: "Mode rapide : lance un whisper-server local (127.0.0.1 uniquement) à la demande et l'arrête automatiquement après 10 min d'inactivité. Repli automatique sur whisper-cli en cas d'erreur."
                            )
                            : L10n.t(
                                en: "Fast Mode: whisper-server not found — automatically using whisper-cli.",
                                de: "Schnellmodus: whisper-server nicht gefunden – nutzt automatisch whisper-cli.",
                                fr: "Mode rapide : whisper-server introuvable — utilisation automatique de whisper-cli."
                            )
                    )
                }
            }

            Section {
                HStack(spacing: 8) {
                    Button(L10n.t(en: "Choose Model…", de: "Modell wählen…", fr: "Choisir un modèle…")) {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.data]
                        panel.message = L10n.t(en: "Select a ggml Whisper model (.bin)", de: "ggml-Whisper-Modell (.bin) auswählen", fr: "Sélectionnez un modèle Whisper ggml (.bin)")
                        if panel.runModal() == .OK, let url = panel.url {
                            engine.update { $0.voiceModelPath = url.path }
                        }
                    }
                    if !engine.settings.voiceModelPath.isEmpty {
                        Button(L10n.t(en: "Auto-Detect", de: "Automatisch erkennen", fr: "Détecter automatiquement")) { engine.update { $0.voiceModelPath = "" } }
                    }
                    if model == nil {
                        Button(L10n.t(en: "Download Best Model (~550 MB)", de: "Bestes Modell laden (~550 MB)", fr: "Télécharger le meilleur modèle (~550 Mo)")) { downloadModel() }
                            .disabled(downloading)
                        if downloading { ProgressView().controlSize(.small) }
                    }
                    Spacer()
                    Button(L10n.t(en: "Test: Speak for 4 s", de: "Test: 4 s sprechen", fr: "Test : parler 4 s")) { engine.testVoice() }
                        .buttonStyle(.borderedProminent)
                        .disabled((cli == nil && server == nil) || model == nil || engine.voiceState != .idle)
                }

                if !engine.lastTranscript.isEmpty {
                    LabeledContent(L10n.t(en: "Last Transcript", de: "Zuletzt erkannt", fr: "Dernière transcription")) {
                        Text(L10n.t(en: "\"\(engine.lastTranscript)\"", de: "„\(engine.lastTranscript)“", fr: "« \(engine.lastTranscript) »"))
                            .textSelection(.enabled)
                            .multilineTextAlignment(.trailing)
                    }
                }
                if let err = engine.voiceError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text(L10n.t(en: "Model & Test", de: "Modell & Test", fr: "Modèle et test"))
            }
        }
        .formStyle(.grouped)
        .task(id: engine.settings.voiceModelPath) {
            refreshEnvironment()
        }
        .onChange(of: engine.voiceState) { _, newState in
            if newState == .idle {
                micAuthorized = VoiceInputService.micAuthorized
            }
        }
    }

    private func downloadModel() {
        downloading = true
        let target = VoiceInputService.downloadedModelPath
        Task {
            defer {
                downloading = false
                refreshEnvironment()
            }
            do {
                let (tmp, _) = try await URLSession.shared.download(from: VoiceInputService.defaultModelDownloadURL)
                try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.moveItem(at: tmp, to: target)
                engine.update { $0.voiceModelPath = "" }
            } catch {}
        }
    }

    private func statusValue(_ good: Bool, ok: String, missing: String, fullPath: String? = nil) -> some View {
        HStack(spacing: 5) {
            Image(systemName: good ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(good ? Color.green : Color.orange)
            Text(good ? ok : missing)
                .font(.callout)
                .foregroundStyle(good ? Color.secondary : Color.orange)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .help(fullPath ?? (good ? ok : missing))
    }

    private func voicePatternRow(_ phrase: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(L10n.t(en: "\"\(phrase)\"", de: "„\(phrase)“", fr: "« \(phrase) »"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary.opacity(0.85))
            Text("→ \(detail)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Page: Makros

struct MacrosPageView: View {
    let engine: DesktopControlEngine
    @State private var expandedMacro: UUID?
    @State private var editingStepCombo: StepComboEdit?

    struct StepComboEdit: Identifiable {
        let macroID: UUID
        /// nil = append a new step
        let index: Int?
        var combo: KeyCombo
        var id: String { "\(macroID)-\(index ?? -1)" }
    }

    private var menuSections: [(String, [DesktopAction])] {
        DesktopActionMenuHelper.menuSections(macros: engine.settings.macros)
    }

    var body: some View {
        SettingsPage(route: .macros) {
            HStack(spacing: 8) {
                if let running = engine.runningMacroName {
                    StatusPill(text: L10n.t(en: "running: \(running)", de: "läuft: \(running)", fr: "en cours : \(running)"), systemImage: "play.circle.fill", tint: .green)
                }
                Menu(L10n.t(en: "Template", de: "Vorlage", fr: "Modèle")) {
                    ForEach(Macro.templates, id: \.name) { template in
                        Button(template.name) {
                            var m = template
                            m.id = UUID()
                            engine.update { $0.macros.append(m) }
                            expandedMacro = m.id
                        }
                    }
                }
                .fixedSize()
                Button {
                    let m = Macro(name: L10n.t(en: "Macro \(engine.settings.macros.count + 1)", de: "Makro \(engine.settings.macros.count + 1)", fr: "Macro \(engine.settings.macros.count + 1)"))
                    engine.update { $0.macros.append(m) }
                    expandedMacro = m.id
                } label: {
                    Label(L10n.t(en: "New Macro", de: "Neues Makro", fr: "Nouvelle macro"), systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
        } content: {
            SettingsGroup(
                header: L10n.t(en: "Your Macros", de: "Deine Makros", fr: "Vos macros"),
                footer: L10n.t(
                    en: "Sequences of key shortcuts, text, delays, apps, websites, and actions. Assignable to any button (Button Mapping → Macros), voice-triggerable (\"Macro <Name>\"), and press again to cancel. Recording captures your keyboard and app switches — including controller shortcuts.",
                    de: "Abfolgen aus Tastenkombis, Text, Pausen, Apps, Webseiten und Aktionen. Auf jede Taste legbar (Tastenbelegung → Makros), per Sprache startbar („Makro <Name>“) und erneut drücken = abbrechen. Aufnahme schneidet deine Tastatur und App-Wechsel mit – auch Controller-Shortcuts.",
                    fr: "Séquences de raccourcis clavier, texte, pauses, apps, sites web et actions. Attribuables à n'importe quel bouton (Attribution des boutons → Macros), déclenchables à la voix (« Macro <Nom> »), et appuyez de nouveau pour annuler. L'enregistrement capture votre clavier et les changements d'app, y compris les raccourcis manette."
                ),
                contentPadding: 14
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    if engine.settings.macros.isEmpty {
                        Text(L10n.t(
                            en: "No macros yet. Create a new macro at the top right or start from a template.",
                            de: "Noch keine Makros. Lege oben rechts ein neues Makro an oder starte mit einer Vorlage.",
                            fr: "Aucune macro pour le moment. Créez-en une en haut à droite ou partez d'un modèle."
                        ))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(engine.settings.macros.enumerated()), id: \.element.id) { idx, macro in
                        if idx > 0 { Divider() }
                        macroRow(macro)
                    }
                }
            }
        }
        .sheet(item: $editingStepCombo) { item in
            KeyComboEditor(combo: item.combo) { result in
                if let result {
                    editMacro(item.macroID) { m in
                        if let i = item.index, m.steps.indices.contains(i) {
                            m.steps[i] = .action(.keyCombo(result))
                        } else {
                            m.steps.append(.action(.keyCombo(result)))
                        }
                    }
                }
                editingStepCombo = nil
            }
        }
    }

    private func editMacro(_ id: UUID, _ change: (inout Macro) -> Void) {
        engine.update { s in
            guard let i = s.macros.firstIndex(where: { $0.id == id }) else { return }
            change(&s.macros[i])
            s.syncMacroReferences()
        }
    }

    @ViewBuilder
    private func macroRow(_ macro: Macro) -> some View {
        let isOpen = expandedMacro == macro.id
        let isRecording = engine.recordingMacroID == macro.id
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    expandedMacro = isOpen ? nil : macro.id
                } label: {
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right").frame(width: 14)
                }
                .buttonStyle(.borderless)
                Image(systemName: "wand.and.stars").foregroundStyle(.purple)
                Text(macro.name).font(.body.weight(.medium))
                Text(macro.steps.count == 1
                     ? L10n.t(en: "1 step", de: "1 Schritt", fr: "1 étape")
                     : L10n.t(en: "\(macro.steps.count) steps", de: "\(macro.steps.count) Schritte", fr: "\(macro.steps.count) étapes"))
                    .font(.caption).foregroundStyle(.secondary)
                if !macro.voicePhrase.isEmpty {
                    Label(L10n.t(en: "\"\(macro.voicePhrase)\"", de: "„\(macro.voicePhrase)“", fr: "« \(macro.voicePhrase) »"), systemImage: "mic").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if isRecording {
                    Button {
                        engine.stopMacroRecording()
                    } label: { Label(L10n.t(en: "Stop (\(engine.recordedStepCount))", de: "Stopp (\(engine.recordedStepCount))", fr: "Arrêter (\(engine.recordedStepCount))"), systemImage: "stop.circle.fill") }
                    .tint(.red)
                } else {
                    Button {
                        engine.startMacroRecording(into: macro.id)
                    } label: { Label(L10n.t(en: "Record", de: "Aufnehmen", fr: "Enregistrer"), systemImage: "record.circle") }
                    .disabled(engine.recordingMacroID != nil)
                }
                Button {
                    engine.runMacro(id: macro.id, startDelay: 3)
                } label: { Label(L10n.t(en: "Test (3 s)", de: "Test (3 s)", fr: "Tester (3 s)"), systemImage: "play.fill") }
                .help(L10n.t(en: "Starts in 3 seconds — switch to the target app in the meantime", de: "Startet nach 3 Sekunden – wechsle so lange zur Ziel-App", fr: "Démarre dans 3 secondes — basculez vers l'app cible entre-temps"))
            }
            if isOpen {
                macroEditor(macro).padding(.leading, 22)
            }
        }
    }

    @ViewBuilder
    private func macroEditor(_ macro: Macro) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(L10n.t(en: "Name", de: "Name", fr: "Nom"), text: Binding(
                    get: { macro.name },
                    set: { v in editMacro(macro.id) { $0.name = v } }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 210)
                TextField(L10n.t(en: "Voice command (optional, e.g. \"Wrap up\")", de: "Sprachbefehl (optional, z. B. „Feierabend“)", fr: "Commande vocale (facultatif, ex. « Fin de journée »)"), text: Binding(
                    get: { macro.voicePhrase },
                    set: { v in editMacro(macro.id) { $0.voicePhrase = v } }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
                Spacer()
                Button(role: .destructive) {
                    if expandedMacro == macro.id { expandedMacro = nil }
                    engine.deleteMacro(id: macro.id)
                } label: { Label(L10n.t(en: "Delete", de: "Löschen", fr: "Supprimer"), systemImage: "trash") }
            }
            ForEach(Array(macro.steps.enumerated()), id: \.offset) { index, step in
                stepRow(macro: macro, index: index, step: step)
            }
            Menu {
                Button(L10n.t(en: "Key Shortcut…", de: "Tastenkombination…", fr: "Raccourci clavier…")) {
                    editingStepCombo = StepComboEdit(macroID: macro.id, index: nil, combo: KeyCombo(0, command: true))
                }
                Button(L10n.t(en: "Type Text", de: "Text tippen", fr: "Saisir du texte")) { editMacro(macro.id) { $0.steps.append(.text("")) } }
                Button(L10n.t(en: "Delay", de: "Pause", fr: "Pause")) { editMacro(macro.id) { $0.steps.append(.delay(milliseconds: 500)) } }
                Button(L10n.t(en: "Open App…", de: "App öffnen…", fr: "Ouvrir une app…")) {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.application]
                    panel.directoryURL = URL(fileURLWithPath: "/Applications")
                    if panel.runModal() == .OK, let url = panel.url {
                        editMacro(macro.id) { $0.steps.append(.action(.openApp(path: url.path))); $0.steps.append(.delay(milliseconds: 800)) }
                    }
                }
                Button(L10n.t(en: "Open Website", de: "Webseite öffnen", fr: "Ouvrir un site web")) { editMacro(macro.id) { $0.steps.append(.action(.openURL("https://"))) } }
                Divider()
                ForEach(menuSections, id: \.0) { section in
                    Menu(section.0) {
                        ForEach(section.1.filter { $0 != .none && $0 != .macro(id: macro.id, name: macro.name) }) { action in
                            Button(action.displayName) { editMacro(macro.id) { $0.steps.append(.action(action)) } }
                        }
                    }
                }
            } label: {
                Label(L10n.t(en: "Add Step", de: "Schritt hinzufügen", fr: "Ajouter une étape"), systemImage: "plus.circle")
            }
            .fixedSize()
        }
    }

    @ViewBuilder
    private func stepRow(macro: Macro, index: Int, step: MacroStep) -> some View {
        HStack(spacing: 8) {
            Text("\(index + 1).").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 22, alignment: .trailing)
            Image(systemName: step.symbol).frame(width: 18).foregroundStyle(.secondary)
            switch step {
            case .text(let text):
                TextField(L10n.t(en: "Text", de: "Text", fr: "Texte"), text: Binding(
                    get: { text },
                    set: { v in editMacro(macro.id) { if $0.steps.indices.contains(index) { $0.steps[index] = .text(v) } } }
                ))
                .textFieldStyle(.roundedBorder)
            case .delay(let ms):
                Stepper(value: Binding(
                    get: { ms },
                    set: { v in editMacro(macro.id) { if $0.steps.indices.contains(index) { $0.steps[index] = .delay(milliseconds: v) } } }
                ), in: 100...10_000, step: 100) {
                    let seconds = String(format: "%.1f", Double(ms) / 1000)
                    Text(L10n.t(en: "Delay \(seconds) s", de: "Pause \(seconds) s", fr: "Pause \(seconds) s")).monospacedDigit()
                }
                .fixedSize()
            case .action(.openURL(let url)):
                TextField("https://…", text: Binding(
                    get: { url },
                    set: { v in editMacro(macro.id) { if $0.steps.indices.contains(index) { $0.steps[index] = .action(.openURL(v)) } } }
                ))
                .textFieldStyle(.roundedBorder)
            case .action(.keyCombo(let combo)):
                Button(L10n.t(en: "Keys: \(combo.displayString)", de: "Tasten: \(combo.displayString)", fr: "Touches : \(combo.displayString)")) {
                    editingStepCombo = StepComboEdit(macroID: macro.id, index: index, combo: combo)
                }
            default:
                Text(step.displayName)
            }
            Spacer(minLength: 4)
            Button { moveStep(macro.id, index, by: -1) } label: { Image(systemName: "arrow.up") }
                .buttonStyle(.borderless).disabled(index == 0)
            Button { moveStep(macro.id, index, by: 1) } label: { Image(systemName: "arrow.down") }
                .buttonStyle(.borderless).disabled(index == macro.steps.count - 1)
            Button {
                editMacro(macro.id) { if $0.steps.indices.contains(index) { $0.steps.remove(at: index) } }
            } label: { Image(systemName: "minus.circle.fill") }
                .buttonStyle(.borderless)
        }
    }

    private func moveStep(_ id: UUID, _ index: Int, by offset: Int) {
        editMacro(id) { m in
            let target = index + offset
            guard m.steps.indices.contains(index), m.steps.indices.contains(target) else { return }
            m.steps.swapAt(index, target)
        }
    }
}

// MARK: - Page: Allgemein (Autostart, HUD, Entsperren, Diagnose & Über)

struct GeneralPageView: View {
    let controller: AppController
    private var engine: DesktopControlEngine { controller.desktop }

    @State private var launchAtLogin = false
    @State private var passwordInput = ""
    @State private var passwordStored = false

    private static let sequenceButtons: [ControllerButton] = [
        .cross, .circle, .square, .triangle, .dpadUp, .dpadDown, .dpadLeft, .dpadRight, .l1, .r1, .l2, .r2
    ]

    private func bind<T>(_ keyPath: WritableKeyPath<DesktopControlSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.settings[keyPath: keyPath] },
            set: { newValue in engine.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    var body: some View {
        Form {
            FormPageHeader(route: .general)

            Section {
                Picker(L10n.t(en: "Language", de: "Sprache", fr: "Langue"), selection: Binding(
                    get: { AppLocalization.shared.selection },
                    set: { AppLocalization.shared.selection = $0 }
                )) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                Toggle(L10n.t(en: "Launch at Login", de: "Beim Login automatisch starten", fr: "Lancer à l'ouverture de session"), isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {}
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                ))
                Toggle(L10n.t(en: "Show On-Screen Overlays (HUD)", de: "Einblendungen (HUD) anzeigen", fr: "Afficher les notifications à l'écran (HUD)"), isOn: bind(\.showHUD))
            } header: {
                Text(L10n.t(en: "Language, Startup & Display", de: "Sprache, Start & Darstellung", fr: "Langue, démarrage et affichage"))
            }

            Section {
                Toggle(L10n.t(en: "Unlock Mac with Controller", de: "Mac per Controller entsperren", fr: "Déverrouiller le Mac avec la manette"), isOn: bind(\.unlockEnabled))
                    .disabled(!passwordStored || engine.settings.unlockSequence.count < 4)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(L10n.t(en: "Mac Login Password", de: "Mac-Anmeldepasswort", fr: "Mot de passe de session Mac"))
                            .font(.body)
                        Spacer()
                        if passwordStored {
                            StatusPill(text: L10n.t(en: "Saved", de: "Gespeichert", fr: "Enregistré"), systemImage: "checkmark.seal.fill", tint: .green)
                        }
                    }

                    SecureField("", text: $passwordInput, prompt: Text(L10n.t(en: "Enter Mac login password", de: "Mac-Anmeldepasswort eingeben", fr: "Saisir le mot de passe de session Mac")))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: .infinity)

                    HStack(spacing: 8) {
                        Spacer()
                        if passwordStored {
                            Button(L10n.t(en: "Remove", de: "Entfernen", fr: "Supprimer"), role: .destructive) {
                                UnlockKeychain.delete()
                                passwordStored = false
                                engine.update { $0.unlockEnabled = false }
                            }
                        }
                        Button(L10n.t(en: "Save to Keychain", de: "Im Schlüsselbund speichern", fr: "Enregistrer dans le trousseau")) {
                            if UnlockKeychain.save(passwordInput) {
                                passwordInput = ""
                                passwordStored = true
                            }
                        }
                        .disabled(passwordInput.isEmpty)
                    }
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Text(L10n.t(en: "Button Sequence", de: "Tastenfolge", fr: "Séquence de boutons"))
                            .font(.body)
                        if engine.settings.unlockSequence.isEmpty {
                            Text(L10n.t(en: "empty", de: "noch leer", fr: "vide"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 4) {
                                    ForEach(Array(engine.settings.unlockSequence.enumerated()), id: \.offset) { _, button in
                                        ButtonGlyph(button: button, size: .compact)
                                    }
                                }
                            }
                        }
                        if engine.settings.unlockSequence.count < 4 {
                            Text(L10n.t(en: "at least 4 buttons", de: "mind. 4 Tasten", fr: "au moins 4 boutons"))
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Spacer(minLength: 8)
                        Button(L10n.t(en: "Clear", de: "Leeren", fr: "Effacer")) {
                            engine.update { $0.unlockSequence = []; $0.unlockEnabled = false }
                        }
                        .controlSize(.small)
                        .disabled(engine.settings.unlockSequence.isEmpty)
                    }

                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(minimum: 48), spacing: 8), count: 6),
                        spacing: 8
                    ) {
                        ForEach(Self.sequenceButtons) { button in
                            Button {
                                engine.update { if $0.unlockSequence.count < 10 { $0.unlockSequence.append(button) } }
                            } label: {
                                ButtonGlyph(button: button, size: .compact)
                                    .frame(maxWidth: .infinity, minHeight: 30)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color.primary.opacity(0.05))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                                    )
                            }
                            .buttonStyle(.plain)
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityLabel(L10n.t(en: "Add \(button.accessibilityName) to sequence", de: "\(button.accessibilityName) zur Folge hinzufügen", fr: "Ajouter \(button.accessibilityName) à la séquence"))
                            .help(L10n.t(en: "Add \(button.displayName) to sequence", de: "\(button.displayName) zur Folge hinzufügen", fr: "Ajouter \(button.displayName) à la séquence"))
                        }
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text(L10n.t(en: "Unlock", de: "Entsperren", fr: "Déverrouillage"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "On the lock screen, any button wakes the display. Entering your secret button sequence (max 2 s between presses) types your password. The password is stored only in macOS Keychain and is only typed when macOS reports the screen as locked. Note: Anyone with the controller and sequence can unlock your Mac.",
                    de: "Am Sperrbildschirm weckt jede Taste den Bildschirm. Gibst du deine geheime Tastenfolge ein (max. 2 s Pause zwischen den Tasten), tippt DualSenseMac dein Passwort ein. Das Passwort liegt nur im macOS-Schlüsselbund und wird ausschließlich getippt, wenn macOS den Bildschirm wirklich als gesperrt meldet. Achtung: Wer Controller und Folge kennt, kann deinen Mac entsperren.",
                    fr: "Sur l'écran verrouillé, n'importe quel bouton réveille l'écran. Si vous saisissez votre séquence secrète (max. 2 s entre chaque bouton), DualSenseMac tape votre mot de passe. Il est conservé uniquement dans le trousseau macOS et saisi seulement lorsque macOS confirme que l'écran est verrouillé. Attention : quiconque possède la manette et la séquence peut déverrouiller votre Mac."
                ))
            }

            Section {
                LabeledContent(L10n.t(en: "Accessibility", de: "Bedienungshilfen", fr: "Accessibilité")) {
                    if engine.accessibilityGranted {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text(L10n.t(en: "Allowed", de: "Erlaubt", fr: "Autorisé"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Label(L10n.t(en: "Missing", de: "Fehlt", fr: "Manquant"), systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Button(L10n.t(en: "Request Access", de: "Freigabe anfragen", fr: "Demander l'accès")) { engine.requestAccessibility() }
                                .controlSize(.small)
                            Button(L10n.t(en: "Open Settings", de: "Einstellungen öffnen", fr: "Ouvrir les réglages")) { InputSynthesizer.openAccessibilitySettings() }
                                .controlSize(.small)
                        }
                    }
                }

                LabeledContent(L10n.t(en: "HID Connection", de: "HID-Verbindung", fr: "Connexion HID")) {
                    if controller.hidConnected {
                        Text("\(controller.hidModel.displayName) (\(controller.hidTransport.displayName))")
                            .foregroundStyle(.secondary)
                    } else if let info = engine.controllerInfo {
                        Text("\(info.kind.rawValue) (GameController)")
                            .foregroundStyle(.secondary)
                    } else {
                        Text(L10n.t(en: "No controller connected", de: "Kein Controller verbunden", fr: "Aucune manette connectée"))
                            .foregroundStyle(.secondary)
                    }
                }

                LabeledContent(L10n.t(en: "USB 4-Channel Audio", de: "USB 4-Kanal-Audio", fr: "Audio USB 4 canaux")) {
                    let found = controller.audioStatus.dualSenseAudioDeviceFound
                    let labelText = found
                        ? controller.audioStatus.dualSenseDeviceName
                        : L10n.t(en: "Not Detected", de: "Nicht erkannt", fr: "Non détecté")
                    HStack(spacing: 5) {
                        if found {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                        Text(labelText)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .help(labelText)
                }

                HStack {
                    Button {
                        controller.refreshHardware()
                    } label: {
                        Label(L10n.t(en: "Rescan Hardware & Wine Processes", de: "Hardware & Wine-Prozesse neu scannen", fr: "Rechercher le matériel et les processus Wine"), systemImage: "arrow.clockwise")
                    }
                    Spacer()
                }

                LabeledContent(L10n.t(en: "DualSense for Mac", de: "DualSense für Mac", fr: "DualSense pour Mac")) {
                    Text(appVersionLabel)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(L10n.t(en: "Diagnostics & About", de: "Diagnose & Über", fr: "Diagnostic et À propos"))
            } footer: {
                FormFooterText(L10n.t(
                    en: "Non-Exclusive HID: DualSenseMac cleanly shares the controller with macOS, Steam, Wine, and Whisky, and runs 100% locally.",
                    de: "Non-Exclusive HID: DualSenseMac teilt den Controller sauber mit macOS, Steam, Wine und Whisky und arbeitet 100 % lokal.",
                    fr: "HID non exclusif : DualSenseMac partage proprement la manette avec macOS, Steam, Wine et Whisky, et fonctionne à 100 % en local."
                ))
            }
        }
        .formStyle(.grouped)
        .task {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            passwordStored = UnlockKeychain.hasPassword
        }
    }

    private var appVersionLabel: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        if let short, let build, !short.isEmpty {
            return L10n.t(en: "Version \(short) (\(build))", de: "Version \(short) (\(build))", fr: "Version \(short) (\(build))")
        }
        if let short, !short.isEmpty {
            return L10n.t(en: "Version \(short)", de: "Version \(short)", fr: "Version \(short)")
        }
        return "macOS"
    }
}

// MARK: - Reusable Accessibility Banner

struct AccessibilityWarningBanner: View {
    let engine: DesktopControlEngine

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                .font(.title2)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.t(en: "Accessibility Access Missing", de: "Bedienungshilfen-Zugriff fehlt", fr: "Accès Accessibilité manquant"))
                    .font(.headline)
                Text(L10n.t(
                    en: "To let your controller control the mouse and keyboard, DualSenseMac needs permission in System Settings → Privacy & Security → Accessibility.",
                    de: "Damit der Controller Maus und Tastatur steuern darf, braucht DualSenseMac die Freigabe unter Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen.",
                    fr: "Pour que la manette contrôle la souris et le clavier, autorisez DualSenseMac dans Réglages Système → Confidentialité et sécurité → Accessibilité."
                ))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Button(L10n.t(en: "Request Access", de: "Freigabe anfragen", fr: "Demander l'accès")) { engine.requestAccessibility() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button(L10n.t(en: "Open Settings", de: "Einstellungen öffnen", fr: "Ouvrir les réglages")) { InputSynthesizer.openAccessibilitySettings() }
                    .controlSize(.small)
            }
        }
        .padding(14)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.32), lineWidth: 0.75)
        )
    }
}

// MARK: - Isolated Live Buttons View

/// Isolates `@Observable` tracking of `engine.livePressed` so controller button presses only redraw this row
/// instead of re-evaluating the surrounding page.
struct LivePressedButtonsView: View {
    let engine: DesktopControlEngine

    var body: some View {
        HStack(spacing: 6) {
            Text(L10n.t(en: "Live Buttons:", de: "Live-Tasten:", fr: "Boutons actifs :"))
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            if engine.livePressed.isEmpty {
                Text(L10n.t(en: "press a button…", de: "drück eine Taste …", fr: "appuyez sur un bouton…"))
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(ControllerButton.allCases.filter { engine.livePressed.contains($0) }) { button in
                    ButtonGlyph(button: button, size: .compact)
                }
            }
        }
    }
}

// MARK: - Key Combo Editor Sheet

struct KeyComboEditor: View {
    @State var combo: KeyCombo
    let onDone: (KeyCombo?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t(en: "Custom Key Shortcut", de: "Eigene Tastenkombination", fr: "Raccourci clavier personnalisé")).font(.headline)
            HStack {
                Toggle("⌃ Ctrl", isOn: $combo.control)
                Toggle("⌥ Option", isOn: $combo.option)
                Toggle(L10n.t(en: "⇧ Shift", de: "⇧ Shift", fr: "⇧ Maj"), isOn: $combo.shift)
                Toggle("⌘ Cmd", isOn: $combo.command)
            }
            .toggleStyle(.button)
            Picker(L10n.t(en: "Key", de: "Taste", fr: "Touche"), selection: $combo.keyCode) {
                ForEach(KeyCodes.all, id: \.0) { entry in
                    Text(entry.1).tag(entry.0)
                }
            }
            Text(L10n.t(en: "Preview: \(combo.displayString)", de: "Vorschau: \(combo.displayString)", fr: "Aperçu : \(combo.displayString)"))
                .font(.title3.monospaced())
            HStack {
                Spacer()
                Button(L10n.t(en: "Cancel", de: "Abbrechen", fr: "Annuler")) { onDone(nil) }
                Button(L10n.t(en: "Apply", de: "Übernehmen", fr: "Appliquer")) { onDone(combo) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
