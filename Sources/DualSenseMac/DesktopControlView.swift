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
            ("Maus", [.none, .leftClick, .rightClick, .middleClick, .doubleClick, .analogScrollUp, .analogScrollDown, .precisionCursor, .turboCursor]),
            ("System", [.appSwitcherNext, .appSwitcherPrevious, .missionControl, .appExpose, .showDesktop, .spaceLeft, .spaceRight, .spotlight, .notificationCenter, .voiceInput, .dictation, .screenshotTool, .lockScreen, .fullscreen, .minimize, .closeWindow, .quitApp]),
            ("Browser", [.browserBack, .browserForward, .tabNext, .tabPrevious, .newTab, .closeTab, .reopenTab, .reload, .addressBar, .zoomIn, .zoomOut]),
            ("Tasten", [.enter, .escape, .backspace, .tabKey, .arrowUp, .arrowDown, .arrowLeft, .arrowRight, .pageUp, .pageDown, .copy, .paste, .cut, .undo, .selectAll]),
            ("Medien", pick { if case .media = $0 { return true } else { return false } }),
            ("DualSenseMac", [.onScreenKeyboard, .quickMenu, .radialMenu, .gameHub, .toggleGameMode, .gameHome, .toggleDesktopControl, .cheatSheet, .nextProfile]),
            ("Makros", macros.map { DesktopAction.macro(id: $0.id, name: $0.name) })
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
                    title: "Cursor-Tempo",
                    value: bind(\.cursorSpeed),
                    range: 400...4000,
                    format: { "\(Int($0)) pt/s" }
                )
                SettingsSliderRow(
                    title: "Feinfühligkeit (Kurve)",
                    value: bind(\.curveExponent),
                    range: 1...3.5,
                    format: { String(format: "%.1f×", $0) }
                )
                SettingsSliderRow(
                    title: "Totzone",
                    value: bind(\.deadzone),
                    range: 0.03...0.35,
                    format: { "\(Int($0 * 100)) %" }
                )
                SettingsSliderRow(
                    title: "Rand-Beschleunigung",
                    value: bind(\.rimAcceleration),
                    range: 0...1.5,
                    format: { "+\(Int($0 * 100)) %" }
                )
                SettingsSliderRow(
                    title: "Präzisions-Cursor (voll)",
                    value: bind(\.precisionFactor),
                    range: 0.08...0.8,
                    format: { "\(Int($0 * 100)) %" }
                )
                SettingsSliderRow(
                    title: "Turbo-Cursor (voll)",
                    value: bind(\.turboFactor),
                    range: 1.2...5,
                    format: { String(format: "%.1f×", $0) }
                )
            } header: {
                Text("Maus & Cursor")
            } footer: {
                FormFooterText("Linker Stick steuert den Cursor, wenn „Sticks tauschen“ aus ist. Rand-Beschleunigung greift sanft bei vollem Anschlag.")
            }

            Section {
                SettingsSliderRow(
                    title: "Scroll-Tempo",
                    value: bind(\.scrollSpeed),
                    range: 60...2500,
                    format: { "\(Int($0)) px/s" }
                )
                SettingsSliderRow(
                    title: "Scroll-Feinfühligkeit (Kurve)",
                    value: bind(\.scrollCurve),
                    range: 1...4,
                    format: { String(format: "%.1f×", $0) }
                )
                SettingsSliderRow(
                    title: "Trigger-Scrollen (L2/R2 voll gedrückt)",
                    value: bind(\.triggerScrollSpeed),
                    range: 100...2000,
                    format: { "\(Int($0)) px/s" }
                )
                Toggle(isOn: bind(\.triggerChordEnter)) {
                    HStack(spacing: 6) {
                        ButtonGlyph(button: .l2)
                        Text("+")
                        ButtonGlyph(button: .r2)
                        Text("gleichzeitig = Enter")
                    }
                }
                SettingsSliderRow(
                    title: "Touchpad-Empfindlichkeit",
                    value: bind(\.touchpadSensitivity),
                    range: 0.3...3,
                    format: { String(format: "%.1f×", $0) }
                )
                Toggle("Scrollen ↕ umkehren", isOn: bind(\.invertScrollY))
                Toggle("Scrollen ↔ umkehren", isOn: bind(\.invertScrollX))
            } header: {
                Text("Scrollen & Touchpad")
            } footer: {
                FormFooterText("Touchpad: 1 Finger bewegt den Cursor, 2 Finger scrollen, Klick mit 2 Fingern löst einen Rechtsklick aus.")
            }

            Section {
                Toggle("Sticks tauschen (rechts = Maus, links = Scrollen)", isOn: bind(\.swapSticks))
                SettingsSliderRow(
                    title: "Halten-Schwelle",
                    value: bind(\.holdThreshold),
                    range: 0.25...1.0,
                    format: { String(format: "%.2f s", $0) }
                )
            } header: {
                Text("Bedienung")
            } footer: {
                FormFooterText("Ab dieser Dauer gilt ein langer Tastendruck als „Halten“-Aktion (z. B. Radial-Menü oder Spielmodus).")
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
                Label("Belegung-Overlay", systemImage: "list.bullet.rectangle")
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
            header: "Globale Tastenbelegung · L1 gedrückt halten = zweite Ebene",
            footer: "Sticks: links = Maus, rechts = Scrollen · L2/R2 = analog scrollen (Druck = Tempo) · L1 + rechter Stick = Lautstärke · Touchpad: 1 Finger Maus, 2 Finger Scrollen, Klick mit 2 Fingern = Rechtsklick · Steuerkreuz ←/→ hält ⌘ für den App-Umschalter, ✕ bestätigt.",
            contentPadding: 14
        ) {
            Button("Standard wiederherstellen") { engine.resetBindings() }
                .controlSize(.small)
        } content: {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 7) {
                GridRow {
                    Text("Taste")
                    Text("Drücken")
                    Text("Halten")
                    Text("L1 + Taste")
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
                            Text("Ebenen-Taste")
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
            Button("Eigene Tastenkombination…") {
                var start = KeyCombo(0, command: true)
                if case .keyCombo(let c) = current { start = c }
                editingCombo = EditingCombo(profileID: profileID, button: button, slot: slot, combo: start)
            }
            Button("App öffnen…") { pickApp(for: button, slot: slot, profileID: profileID) }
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
            header: "App-Profile (Tasten)",
            footer: "Eigene Tastenbelegungen für einzelne Apps. Alle nicht angepassten Tasten nutzen weiterhin deine globale Belegung.",
            contentPadding: 14
        ) {
            HStack(spacing: 6) {
                Menu("Vorlage") {
                    if installedTemplates.isEmpty {
                        Text("Keine passenden Apps installiert (Spotify, VLC, IINA)")
                    } else {
                        ForEach(installedTemplates, id: \.bundleID) { template in
                            let exists = engine.settings.appProfile(for: template.bundleID) != nil
                            Button(exists ? "\(template.appName) (bereits vorhanden)" : template.appName) {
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
                    Label("Aktuelle App", systemImage: "macwindow.badge.plus")
                }
                .controlSize(.small)
                .disabled(engine.frontmostBundleID.isEmpty)
                .help(engine.frontmostName.isEmpty
                      ? "Wechsle kurz zu einer App, um ein Profil für sie anzulegen"
                      : "Profil für \(engine.frontmostName) anlegen")

                Button {
                    pickAppForProfile()
                } label: {
                    Label("Hinzufügen…", systemImage: "plus")
                }
                .controlSize(.small)
            }
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if engine.settings.appProfiles.isEmpty {
                    Text("Noch keine App-Profile angelegt.")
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
                        Text("Controller-Profile (Trigger, Licht, Haptik)")
                            .font(.callout.weight(.medium))
                        Text("Adaptive Trigger, Lightbar und Audio-Haptik pro Spiel verwaltest du unter Spielmodus.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button("Öffnen") {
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
            case 0: return "wie global"
            case 1: return "1 Taste angepasst"
            default: return "\(profile.overrides.count) Tasten angepasst"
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
                    StatusPill(text: "nicht installiert", tint: .orange)
                }
                if isActive {
                    StatusPill(text: "Aktiv", tint: .green)
                }
                Spacer()
                Button(role: .destructive) {
                    if expandedAppProfile == profile.id { expandedAppProfile = nil }
                    engine.update { $0.appProfiles.removeAll { $0.id == profile.id } }
                } label: {
                    Label("Löschen", systemImage: "trash")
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
                Text("Wähle bei einer Taste eine Aktion, um sie für diese App zu überschreiben.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Alle zurücksetzen") {
                    editAppProfile(profile.id) { $0.overrides.removeAll() }
                }
                .controlSize(.small)
                .disabled(profile.overrides.isEmpty)
            }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                GridRow {
                    Text("Taste")
                    Text("Status")
                    Text("Drücken")
                    Text("Halten")
                    Text("L1 + Taste")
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
                                StatusPill(text: "Eigene", tint: PS.blue)
                                Button {
                                    editAppProfile(profile.id) { $0.removeOverride(for: button) }
                                } label: {
                                    Image(systemName: "arrow.uturn.backward.circle.fill")
                                }
                                .buttonStyle(.borderless)
                                .help("Auf globale Belegung zurücksetzen")
                            } else {
                                Text("global")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 78, alignment: .leading)
                        actionPicker(button, slot: .tap, current: effective.tap, profileID: profile.id, dimmed: !isOverridden)
                        if button == desktopLayerButton {
                            Text("Ebenen-Taste").font(.caption).foregroundStyle(.secondary)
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
                Label("Belegung anpassen", systemImage: "square.grid.2x2")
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
        let radialStick = engine.settings.swapSticks ? "linker Stick" : "rechter Stick"
        return SettingsGroup(
            header: "So öffnest du deine Overlays",
            footer: "Die Tasten entsprechen immer deiner aktuellen globalen Belegung und aktualisieren sich automatisch, wenn du sie unter Tastenbelegung änderst."
        ) {
            launcherShortcutRow(
                title: "Radial-Menü",
                subtitle: "8 Schnellaktionen per \(radialStick) wählen",
                symbol: "circle.grid.cross.fill",
                color: .indigo,
                action: .radialMenu,
                extraHint: "+ \(radialStick)"
            )
            SettingsGroupDivider()
            launcherShortcutRow(
                title: "Schnellmenü",
                subtitle: "Lieblings-Apps, Overlays & Systemaktionen",
                symbol: "square.grid.2x2.fill",
                color: PS.blue,
                action: .quickMenu
            )
            SettingsGroupDivider()
            launcherShortcutRow(
                title: "Spiele-Hub",
                subtitle: "Installierte Spiele & Launcher direkt starten",
                symbol: "gamecontroller.fill",
                color: .green,
                action: .gameHub
            )
            SettingsGroupDivider()
            launcherShortcutRow(
                title: "Bildschirmtastatur",
                subtitle: "Tippen mit Stick/Steuerkreuz und Wortvorschlägen",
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
                Text(inRadial ? "Im Schnellmenü & Radial-Menü" : "Im Schnellmenü")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button("Taste zuweisen") {
                    navigateToRoute(.keyMapping)
                }
                .controlSize(.small)
            }
        } else {
            HStack(spacing: 6) {
                ForEach(Array(triggers.enumerated()), id: \.offset) { idx, trigger in
                    if idx > 0 {
                        Text("oder")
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
                Text("drücken")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .hold:
            HStack(spacing: 4) {
                ButtonGlyph(button: trigger.button, size: .compact)
                Text("halten")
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
        let radialStickLabel = engine.settings.swapSticks ? "linker Stick" : "rechter Stick"
        let triggerNames = triggers.map { trigger -> String in
            switch trigger.kind {
            case .tap: return trigger.button.shortName
            case .hold: return "\(trigger.button.shortName) (halten)"
            case .layer: return "\(desktopLayerButton.shortName) + \(trigger.button.shortName)"
            }
        }
        let triggerHint = triggerNames.isEmpty
            ? "Lege „Radial-Menü (Stick wählt)“ unter Tastenbelegung auf eine Taste."
            : "\(triggerNames.joined(separator: " / ")) öffnet · \(radialStickLabel) zeigt · ✕ oder R3 führt aus · ○ schließt. Gehalten: Stick + Loslassen führt sofort aus."

        return SettingsGroup(
            header: "Radial-Menü",
            footer: triggerHint,
            contentPadding: 14
        ) {
            Button("Standard wiederherstellen") {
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
                Text("Richtung")
                Text("Aktion")
                Text("Eigenes Label")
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
            Text("Vorschau (0° = oben)")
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
            Button("Eigene Tastenkombination…") {
                var start = KeyCombo(0, command: true)
                if case .keyCombo(let c) = current { start = c }
                editingRadialCombo = RadialComboEdit(slotIndex: index, combo: start)
            }
            Button("App öffnen…") { pickAppForRadialSlot(index) }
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
            header: "Schnellmenü-Apps",
            footer: "Diese Apps erscheinen als Kacheln direkt im Schnellmenü neben deinen Systemaktionen.",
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
                Label("App hinzufügen…", systemImage: "plus")
            }
            .controlSize(.small)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if engine.settings.quickLaunch.isEmpty {
                    Text("Noch keine Schnellmenü-Apps hinterlegt.")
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
                            StatusPill(text: "nicht installiert", tint: .orange)
                        }
                        Spacer()
                        Button {
                            engine.update { $0.quickLaunch.removeAll { $0.id == item.id } }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("\(item.name) entfernen")
                    }
                }
            }
        }
    }

    // MARK: Game Hub Info

    private var gameHubSection: some View {
        SettingsGroup(
            header: "Spiele-Hub",
            footer: "Beim Starten eines Spiels aus dem Spiele-Hub wechselt DualSenseMac automatisch in den Spielmodus."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Der Spiele-Hub sammelt deine Spiele automatisch beim Öffnen – ohne manuelle Pflege:")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 5) {
                    gameSourceBullet("macOS-Spiele aus /Applications & ~/Applications (App-Kategorie „Spiele“)")
                    gameSourceBullet("Steam-Bibliothek unter Library/Application Support/Steam/steamapps/common")
                    gameSourceBullet("Launcher & Emulatoren (Steam, Heroic, Epic, Whisky, CrossOver, Battle.net, GOG, OpenEmu, RetroArch, Dolphin, PCSX2, PPSSPP)")
                }

                Divider()

                HStack(spacing: 10) {
                    IconTile(systemName: NavigationRoute.gameMode.symbolName, color: PS.routeColor(for: .gameMode), size: 22, cornerRadius: 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Automatische Spielerkennung & Ausnahmen")
                            .font(.callout.weight(.medium))
                        Text("Lege unter Spielmodus fest, welche Apps immer im Spiel- oder Desktopmodus laufen.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button("Spiele-Hub testen") {
                        engine.perform(.gameHub)
                    }
                    .controlSize(.small)
                    Button("Spielmodus öffnen") {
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

    private static let fixedVoiceCommands: [String] = [
        "neuer Tab", "Tab schließen", "zurück", "kopieren", "einfügen",
        "speichern", "rückgängig", "lauter", "Pause", "nächster Titel",
        "Vollbild", "Screenshot"
    ]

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
                LabeledContent("Status") {
                    switch engine.voiceState {
                    case .recording:
                        StatusPill(text: "Nimmt auf", systemImage: "record.circle", tint: .red)
                    case .transcribing:
                        StatusPill(text: "Transkribiert", systemImage: "waveform", tint: .orange)
                    case .idle:
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text("Bereit")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                LabeledContent("whisper-cli") {
                    statusValue(
                        cli != nil,
                        ok: cli ?? "",
                        missing: "fehlt – Terminal: brew install whisper-cpp",
                        fullPath: cli
                    )
                }
                LabeledContent("Modell") {
                    statusValue(
                        model != nil,
                        ok: model.map { ($0 as NSString).lastPathComponent } ?? "",
                        missing: missingConfiguredModel ? "gewählte Datei fehlt oder ist leer" : "keines gefunden",
                        fullPath: model
                    )
                }
                LabeledContent("Mikrofon-Zugriff") {
                    statusValue(
                        micAuthorized,
                        ok: "erlaubt",
                        missing: "wird beim ersten Sprechen angefragt"
                    )
                }
            } header: {
                Text("Whisper-Status")
            } footer: {
                FormFooterText("Mikrofon-Taste oder L3: halten und sprechen, loslassen → der Text wird dort eingetippt, wo dein Cursor steht. Kurz tippen = Aufnahme läuft, bis du nochmal drückst. Alles bleibt lokal auf deinem Mac – kein Apple-Diktat, keine Cloud.")
            }

            Section {
                Picker("Mikrofon", selection: bind(\.voiceInputDeviceUID)) {
                    Text("Systemstandard").tag("")
                    ForEach(inputDevices, id: \.uid) { device in
                        Text(device.name).tag(device.uid)
                    }
                    if !engine.settings.voiceInputDeviceUID.isEmpty,
                       !inputDevices.contains(where: { $0.uid == engine.settings.voiceInputDeviceUID }) {
                        Text("Gewähltes Mikrofon (nicht verbunden → Systemstandard)").tag(engine.settings.voiceInputDeviceUID)
                    }
                }

                Picker("Sprache", selection: bind(\.voiceLanguage)) {
                    Text("Deutsch").tag("de")
                    Text("Englisch").tag("en")
                    Text("Automatisch").tag("auto")
                }

                Toggle("Danach Return drücken (Chats, Suche)", isOn: bind(\.voicePressEnter))
            } header: {
                Text("Aufnahme & Sprache")
            }

            Section {
                Toggle("Sprachbefehle ausführen statt tippen", isOn: bind(\.voiceCommandsEnabled))

                if engine.settings.voiceCommandsEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Feste Befehle (greifen nur, wenn der ganze Satz ein Befehl ist):")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        FlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                            ForEach(Self.fixedVoiceCommands, id: \.self) { command in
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
                            voicePatternRow("öffne …", detail: "Spotify, YouTube oder „spiegel punkt de“")
                            voicePatternRow("suche nach …", detail: "Websuche im Standardbrowser")
                            voicePatternRow("Makro <Name>", detail: "oder eigener Sprachbefehl eines Makros")
                        }
                        .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
                }

                Toggle("Schnellmodus (Modell im Speicher halten, ~1 GB RAM)", isOn: bind(\.voiceFastMode))
            } header: {
                Text("Verhalten & Leistung")
            } footer: {
                if engine.settings.voiceFastMode {
                    FormFooterText(
                        server != nil
                            ? "Schnellmodus: startet bei Bedarf einen lokalen whisper-server (nur 127.0.0.1) und beendet ihn nach 10 Min. Pause automatisch. Bei Fehlern greift automatisch whisper-cli."
                            : "Schnellmodus: whisper-server nicht gefunden – nutzt automatisch whisper-cli."
                    )
                }
            }

            Section {
                HStack(spacing: 8) {
                    Button("Modell wählen…") {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.data]
                        panel.message = "ggml-Whisper-Modell (.bin) auswählen"
                        if panel.runModal() == .OK, let url = panel.url {
                            engine.update { $0.voiceModelPath = url.path }
                        }
                    }
                    if !engine.settings.voiceModelPath.isEmpty {
                        Button("Automatisch erkennen") { engine.update { $0.voiceModelPath = "" } }
                    }
                    if model == nil {
                        Button("Bestes Modell laden (~550 MB)") { downloadModel() }
                            .disabled(downloading)
                        if downloading { ProgressView().controlSize(.small) }
                    }
                    Spacer()
                    Button("Test: 4 s sprechen") { engine.testVoice() }
                        .buttonStyle(.borderedProminent)
                        .disabled((cli == nil && server == nil) || model == nil || engine.voiceState != .idle)
                }

                if !engine.lastTranscript.isEmpty {
                    LabeledContent("Zuletzt erkannt") {
                        Text("„\(engine.lastTranscript)“")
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
                Text("Modell & Test")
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
            Text("„\(phrase)“")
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
                    StatusPill(text: "läuft: \(running)", systemImage: "play.circle.fill", tint: .green)
                }
                Menu("Vorlage") {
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
                    let m = Macro(name: "Makro \(engine.settings.macros.count + 1)")
                    engine.update { $0.macros.append(m) }
                    expandedMacro = m.id
                } label: {
                    Label("Neues Makro", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
        } content: {
            SettingsGroup(
                header: "Deine Makros",
                footer: "Abfolgen aus Tastenkombis, Text, Pausen, Apps, Webseiten und Aktionen. Auf jede Taste legbar (Tastenbelegung → Makros), per Sprache startbar („Makro <Name>“) und erneut drücken = abbrechen. Aufnahme schneidet deine Tastatur und App-Wechsel mit – auch Controller-Shortcuts.",
                contentPadding: 14
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    if engine.settings.macros.isEmpty {
                        Text("Noch keine Makros. Lege oben rechts ein neues Makro an oder starte mit einer Vorlage.")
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
                Text(macro.steps.count == 1 ? "1 Schritt" : "\(macro.steps.count) Schritte").font(.caption).foregroundStyle(.secondary)
                if !macro.voicePhrase.isEmpty {
                    Label("„\(macro.voicePhrase)“", systemImage: "mic").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if isRecording {
                    Button {
                        engine.stopMacroRecording()
                    } label: { Label("Stopp (\(engine.recordedStepCount))", systemImage: "stop.circle.fill") }
                    .tint(.red)
                } else {
                    Button {
                        engine.startMacroRecording(into: macro.id)
                    } label: { Label("Aufnehmen", systemImage: "record.circle") }
                    .disabled(engine.recordingMacroID != nil)
                }
                Button {
                    engine.runMacro(id: macro.id, startDelay: 3)
                } label: { Label("Test (3 s)", systemImage: "play.fill") }
                .help("Startet nach 3 Sekunden – wechsle so lange zur Ziel-App")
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
                TextField("Name", text: Binding(
                    get: { macro.name },
                    set: { v in editMacro(macro.id) { $0.name = v } }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 210)
                TextField("Sprachbefehl (optional, z. B. „Feierabend“)", text: Binding(
                    get: { macro.voicePhrase },
                    set: { v in editMacro(macro.id) { $0.voicePhrase = v } }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
                Spacer()
                Button(role: .destructive) {
                    if expandedMacro == macro.id { expandedMacro = nil }
                    engine.deleteMacro(id: macro.id)
                } label: { Label("Löschen", systemImage: "trash") }
            }
            ForEach(Array(macro.steps.enumerated()), id: \.offset) { index, step in
                stepRow(macro: macro, index: index, step: step)
            }
            Menu {
                Button("Tastenkombination…") {
                    editingStepCombo = StepComboEdit(macroID: macro.id, index: nil, combo: KeyCombo(0, command: true))
                }
                Button("Text tippen") { editMacro(macro.id) { $0.steps.append(.text("")) } }
                Button("Pause") { editMacro(macro.id) { $0.steps.append(.delay(milliseconds: 500)) } }
                Button("App öffnen…") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.application]
                    panel.directoryURL = URL(fileURLWithPath: "/Applications")
                    if panel.runModal() == .OK, let url = panel.url {
                        editMacro(macro.id) { $0.steps.append(.action(.openApp(path: url.path))); $0.steps.append(.delay(milliseconds: 800)) }
                    }
                }
                Button("Webseite öffnen") { editMacro(macro.id) { $0.steps.append(.action(.openURL("https://"))) } }
                Divider()
                ForEach(menuSections, id: \.0) { section in
                    Menu(section.0) {
                        ForEach(section.1.filter { $0 != .none && $0 != .macro(id: macro.id, name: macro.name) }) { action in
                            Button(action.displayName) { editMacro(macro.id) { $0.steps.append(.action(action)) } }
                        }
                    }
                }
            } label: {
                Label("Schritt hinzufügen", systemImage: "plus.circle")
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
                TextField("Text", text: Binding(
                    get: { text },
                    set: { v in editMacro(macro.id) { if $0.steps.indices.contains(index) { $0.steps[index] = .text(v) } } }
                ))
                .textFieldStyle(.roundedBorder)
            case .delay(let ms):
                Stepper(value: Binding(
                    get: { ms },
                    set: { v in editMacro(macro.id) { if $0.steps.indices.contains(index) { $0.steps[index] = .delay(milliseconds: v) } } }
                ), in: 100...10_000, step: 100) {
                    Text(String(format: "Pause %.1f s", Double(ms) / 1000)).monospacedDigit()
                }
                .fixedSize()
            case .action(.openURL(let url)):
                TextField("https://…", text: Binding(
                    get: { url },
                    set: { v in editMacro(macro.id) { if $0.steps.indices.contains(index) { $0.steps[index] = .action(.openURL(v)) } } }
                ))
                .textFieldStyle(.roundedBorder)
            case .action(.keyCombo(let combo)):
                Button("Tasten: \(combo.displayString)") {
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
                Toggle("Beim Login automatisch starten", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {}
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                ))
                Toggle("Einblendungen (HUD) anzeigen", isOn: bind(\.showHUD))
            } header: {
                Text("Start & Darstellung")
            }

            Section {
                Toggle("Mac per Controller entsperren", isOn: bind(\.unlockEnabled))
                    .disabled(!passwordStored || engine.settings.unlockSequence.count < 4)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("Mac-Anmeldepasswort")
                            .font(.body)
                        Spacer()
                        if passwordStored {
                            StatusPill(text: "Gespeichert", systemImage: "checkmark.seal.fill", tint: .green)
                        }
                    }

                    SecureField("", text: $passwordInput, prompt: Text("Mac-Anmeldepasswort eingeben"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: .infinity)

                    HStack(spacing: 8) {
                        Spacer()
                        if passwordStored {
                            Button("Entfernen", role: .destructive) {
                                UnlockKeychain.delete()
                                passwordStored = false
                                engine.update { $0.unlockEnabled = false }
                            }
                        }
                        Button("Im Schlüsselbund speichern") {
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
                        Text("Tastenfolge")
                            .font(.body)
                        if engine.settings.unlockSequence.isEmpty {
                            Text("noch leer")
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
                            Text("mind. 4 Tasten")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Spacer(minLength: 8)
                        Button("Leeren") {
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
                            .accessibilityLabel("\(button.accessibilityName) zur Folge hinzufügen")
                            .help("\(button.displayName) zur Folge hinzufügen")
                        }
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text("Entsperren")
            } footer: {
                FormFooterText("Am Sperrbildschirm weckt jede Taste den Bildschirm. Gibst du deine geheime Tastenfolge ein (max. 2 s Pause zwischen den Tasten), tippt DualSenseMac dein Passwort ein. Das Passwort liegt nur im macOS-Schlüsselbund und wird ausschließlich getippt, wenn macOS den Bildschirm wirklich als gesperrt meldet. Achtung: Wer Controller und Folge kennt, kann deinen Mac entsperren.")
            }

            Section {
                LabeledContent("Bedienungshilfen") {
                    if engine.accessibilityGranted {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text("Erlaubt")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Label("Fehlt", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Button("Freigabe anfragen") { engine.requestAccessibility() }
                                .controlSize(.small)
                            Button("Einstellungen öffnen") { InputSynthesizer.openAccessibilitySettings() }
                                .controlSize(.small)
                        }
                    }
                }

                LabeledContent("HID-Verbindung") {
                    if controller.hidConnected {
                        Text("\(controller.hidModel.rawValue) (\(controller.hidTransport.rawValue))")
                            .foregroundStyle(.secondary)
                    } else if let info = engine.controllerInfo {
                        Text("\(info.kind.rawValue) (GameController)")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Kein Controller verbunden")
                            .foregroundStyle(.secondary)
                    }
                }

                LabeledContent("USB 4-Kanal-Audio") {
                    let found = controller.audioStatus.dualSenseAudioDeviceFound
                    let labelText = found ? controller.audioStatus.dualSenseDeviceName : "Nicht erkannt"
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
                        Label("Hardware & Wine-Prozesse neu scannen", systemImage: "arrow.clockwise")
                    }
                    Spacer()
                }

                LabeledContent("DualSense für Mac") {
                    Text(appVersionLabel)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Diagnose & Über")
            } footer: {
                FormFooterText("Non-Exclusive HID: DualSenseMac teilt den Controller sauber mit macOS, Steam, Wine und Whisky und arbeitet 100 % lokal.")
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
            return "Version \(short) (\(build))"
        }
        if let short, !short.isEmpty {
            return "Version \(short)"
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
                Text("Bedienungshilfen-Zugriff fehlt")
                    .font(.headline)
                Text("Damit der Controller Maus und Tastatur steuern darf, braucht DualSenseMac die Freigabe unter Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Button("Freigabe anfragen") { engine.requestAccessibility() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("Einstellungen öffnen") { InputSynthesizer.openAccessibilitySettings() }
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
            Text("Live-Tasten:")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            if engine.livePressed.isEmpty {
                Text("drück eine Taste …")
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
            Text("Eigene Tastenkombination").font(.headline)
            HStack {
                Toggle("⌃ Ctrl", isOn: $combo.control)
                Toggle("⌥ Option", isOn: $combo.option)
                Toggle("⇧ Shift", isOn: $combo.shift)
                Toggle("⌘ Cmd", isOn: $combo.command)
            }
            .toggleStyle(.button)
            Picker("Taste", selection: $combo.keyCode) {
                ForEach(KeyCodes.all, id: \.0) { entry in
                    Text(entry.1).tag(entry.0)
                }
            }
            Text("Vorschau: \(combo.displayString)")
                .font(.title3.monospaced())
            HStack {
                Spacer()
                Button("Abbrechen") { onDone(nil) }
                Button("Übernehmen") { onDone(combo) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
