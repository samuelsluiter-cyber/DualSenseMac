import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ServiceManagement
import DualSenseMacCore

struct DesktopControlView: View {
    enum ControlSection: String, CaseIterable, Identifiable {
        case control
        case mapping
        case voice
        case macros
        case more

        var id: String { rawValue }
        var title: String {
            switch self {
            case .control: return "Steuerung"
            case .mapping: return "Belegung"
            case .voice: return "Sprache"
            case .macros: return "Makros"
            case .more: return "Mehr"
            }
        }
    }

    let engine: DesktopControlEngine
    @AppStorage("desktopControlSection") private var selectedSection: ControlSection = .control
    @State private var editingCombo: EditingCombo?
    @State private var editingRadialCombo: RadialComboEdit?
    @State private var editingStepCombo: StepComboEdit?
    @State private var expandedMacro: UUID?
    @State private var expandedAppProfile: UUID?
    @State private var hoveredRadialSlot: Int?

    struct RadialComboEdit: Identifiable {
        let slotIndex: Int
        var combo: KeyCombo
        var id: Int { slotIndex }
    }

    struct StepComboEdit: Identifiable {
        let macroID: UUID
        /// nil = append a new step
        let index: Int?
        var combo: KeyCombo
        var id: String { "\(macroID)-\(index ?? -1)" }
    }
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    struct EditingCombo: Identifiable {
        enum Slot { case tap, hold, layer }
        /// nil = global binding, non-nil = override inside the given AppBindingProfile.
        let profileID: UUID?
        let button: ControllerButton
        let slot: Slot
        var combo: KeyCombo
        var id: String { "\(profileID?.uuidString ?? "global")-\(button.rawValue)-\(slot)" }
    }

    private func bind<T>(_ keyPath: WritableKeyPath<DesktopControlSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.settings[keyPath: keyPath] },
            set: { newValue in engine.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            statusCard
            if !engine.accessibilityGranted { permissionCard }

            Picker("Bereich", selection: $selectedSection) {
                ForEach(ControlSection.allCases) { section in
                    Text(section.title).tag(section)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            ScrollView {
                VStack(spacing: 14) {
                    switch selectedSection {
                    case .control:
                        HStack(alignment: .top, spacing: 14) {
                            cursorCard
                            modeCard
                        }
                    case .mapping:
                        mappingCard
                        radialMenuCard
                        appProfilesCard
                    case .voice:
                        voiceCard
                    case .macros:
                        macroCard
                    case .more:
                        unlockCard
                        quickLaunchCard
                    }
                }
                .padding(.vertical, 4)
            }
            .id(selectedSection)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 4)
        .onChange(of: selectedSection) { _, _ in
            hoveredRadialSlot = nil
        }
        .sheet(item: $editingCombo) { item in
            KeyComboEditor(combo: item.combo) { result in
                if let result { apply(.keyCombo(result), to: item.button, slot: item.slot, profileID: item.profileID) }
                editingCombo = nil
            }
        }
        .sheet(item: $editingRadialCombo) { item in
            KeyComboEditor(combo: item.combo) { result in
                if let result { applyRadialAction(.keyCombo(result), to: item.slotIndex) }
                editingRadialCombo = nil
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

    // MARK: Status

    private var statusCard: some View {
        GroupBox {
            HStack(spacing: 16) {
                Image(systemName: engine.mode.symbol)
                    .font(.system(size: 30))
                    .foregroundStyle(engine.mode == .desktop ? Color.accentColor : (engine.mode == .game ? .green : .secondary))
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(engine.mode.rawValue).font(.title3.weight(.semibold))
                    Text(engine.modeReason.isEmpty ? "Bereit" : engine.modeReason)
                        .font(.callout).foregroundStyle(.secondary)
                    if let info = engine.controllerInfo {
                        Text("\(info.kind.rawValue) über GameController erkannt\(info.batteryPercent.map { " · Akku \($0)%" } ?? "")\(info.isCharging ? " ⚡" : "")")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Kein Controller erkannt – DualSense oder DualShock 4 per USB oder Bluetooth verbinden.")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    LivePressedButtonsView(engine: engine)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Toggle("Mac-Steuerung", isOn: bind(\.enabled))
                        .toggleStyle(.switch)
                    Button(engine.mode == .game ? "Zum Desktopmodus" : "Zum Spielmodus") {
                        engine.toggleGameMode()
                    }
                    .disabled(engine.mode == .off)
                }
            }
            .padding(6)
        }
    }

    private var permissionCard: some View {
        GroupBox {
            HStack(spacing: 12) {
                Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                    .font(.title).foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Bedienungshilfen-Zugriff fehlt").font(.headline)
                    Text("Damit der Controller Maus und Tastatur steuern darf, braucht DualSenseMac die Freigabe unter Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VStack {
                    Button("Freigabe anfragen") { engine.requestAccessibility() }
                        .buttonStyle(.borderedProminent)
                    Button("Einstellungen öffnen") { InputSynthesizer.openAccessibilitySettings() }
                }
            }
            .padding(6)
        }
    }

    // MARK: Cursor & scrolling

    private var cursorCard: some View {
        GroupBox("Maus, Scrollen & Touchpad") {
            VStack(alignment: .leading, spacing: 10) {
                slider("Cursor-Tempo", value: bind(\.cursorSpeed), range: 400...4000, format: { "\(Int($0)) pt/s" })
                slider("Feinfühligkeit (Kurve)", value: bind(\.curveExponent), range: 1...3.5, format: { String(format: "%.1f×", $0) })
                slider("Totzone", value: bind(\.deadzone), range: 0.03...0.35, format: { "\(Int($0 * 100)) %" })
                slider("Rand-Beschleunigung", value: bind(\.rimAcceleration), range: 0...1.5, format: { "+\(Int($0 * 100)) %" })
                slider("Präzisions-Cursor (voll)", value: bind(\.precisionFactor), range: 0.08...0.8, format: { "\(Int($0 * 100)) %" })
                slider("Turbo-Cursor (voll)", value: bind(\.turboFactor), range: 1.2...5, format: { String(format: "%.1f×", $0) })
                Divider()
                slider("Scroll-Tempo", value: bind(\.scrollSpeed), range: 60...2500, format: { "\(Int($0)) px/s" })
                slider("Scroll-Feinfühligkeit (Kurve)", value: bind(\.scrollCurve), range: 1...4, format: { String(format: "%.1f×", $0) })
                slider("Trigger-Scrollen (L2/R2 voll gedrückt)", value: bind(\.triggerScrollSpeed), range: 100...2000, format: { "\(Int($0)) px/s" })
                slider("Touchpad-Empfindlichkeit", value: bind(\.touchpadSensitivity), range: 0.3...3, format: { String(format: "%.1f×", $0) })
                HStack {
                    Toggle("Scrollen ↕ umkehren", isOn: bind(\.invertScrollY))
                    Toggle("Scrollen ↔ umkehren", isOn: bind(\.invertScrollX))
                }
                Toggle("Sticks tauschen (rechts = Maus, links = Scrollen)", isOn: bind(\.swapSticks))
                slider("Halten-Schwelle", value: bind(\.holdThreshold), range: 0.25...1.0, format: { String(format: "%.2f s", $0) })
            }
            .padding(6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Modes

    private var modeCard: some View {
        GroupBox("Spielmodus & Feedback") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Im Spielmodus gehört der Controller komplett dem Spiel. PS-Taste lang drücken oder Create + Options wechselt jederzeit zurück.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Picker("PS kurz im Spiel", selection: bind(\.gamePSTap)) {
                    Text("Home: Schreibtisch ⇄ zurück ins Spiel").tag(DesktopAction.gameHome)
                    Text("Bildschirmfoto-Werkzeug").tag(DesktopAction.screenshotTool)
                    Text("Ton aus/an").tag(DesktopAction.media(.mute))
                    Text("Play / Pause").tag(DesktopAction.media(.playPause))
                    Text("Apple-Diktat").tag(DesktopAction.dictation)
                    Text("Nächstes Trigger-Profil").tag(DesktopAction.nextProfile)
                    Text("Nichts (PS bleibt beim Spiel)").tag(DesktopAction.none)
                }
                Toggle("Spiele automatisch erkennen (App-Kategorie „Spiele“, Steam)", isOn: bind(\.autoGameModeForGameApps))
                Toggle("Wine / Whisky / CrossOver-Spiele automatisch", isOn: bind(\.autoGameModeForWine))
                Toggle("Moduswechsel mit Vibration & Einblendung", isOn: bind(\.announceModeChanges))
                Toggle("Haptisches Klick-Feedback", isOn: bind(\.hapticFeedback))
                Toggle("Einblendungen (HUD) anzeigen", isOn: bind(\.showHUD))
                Toggle("Beim Login automatisch starten", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {}
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                ))
                Divider()
                HStack {
                    Text("Aktiv: \(engine.frontmostName.isEmpty ? "–" : engine.frontmostName)")
                        .font(.callout).lineLimit(1)
                    Spacer()
                    Button("Als Spiel merken") { engine.addCurrentAppToGameList() }
                        .disabled(engine.frontmostBundleID.isEmpty)
                }
                bundleList(title: "Immer Spielmodus", keyPath: \.gameModeBundleIDs)
                bundleList(title: "Immer Desktopmodus (z. B. Browser für Cloud-Gaming)", keyPath: \.desktopOnlyBundleIDs, addCurrent: true)
            }
            .padding(6)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func bundleList(title: String, keyPath: WritableKeyPath<DesktopControlSettings, [String]>, addCurrent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.caption.weight(.semibold))
                Spacer()
                if addCurrent {
                    Button("+ aktuelle App") {
                        let id = engine.frontmostBundleID
                        guard !id.isEmpty else { return }
                        engine.update {
                            $0.gameModeBundleIDs.removeAll { $0 == id }
                            if !$0.desktopOnlyBundleIDs.contains(id) { $0.desktopOnlyBundleIDs.append(id) }
                        }
                    }
                    .controlSize(.small)
                }
            }
            let ids = engine.settings[keyPath: keyPath]
            if ids.isEmpty {
                Text("–").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(ids, id: \.self) { id in
                HStack {
                    Text(id).font(.caption.monospaced())
                    Spacer()
                    Button {
                        engine.update { $0[keyPath: keyPath].removeAll { $0 == id } }
                    } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                }
            }
        }
    }

    // MARK: Mapping

    private var mappingCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Tastenbelegung").font(.headline)
                    Text("· L1 gedrückt halten = zweite Ebene").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Standard wiederherstellen") { engine.resetBindings() }
                }
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                    GridRow {
                        Text("Taste")
                        Text("Drücken")
                        Text("Halten")
                        Text("L1 + Taste")
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(engine.settings.bindings) { binding in
                        GridRow {
                            Text(binding.button.displayName)
                                .frame(width: 170, alignment: .leading)
                            actionPicker(binding.button, slot: .tap, current: binding.tap)
                            if binding.button == desktopLayerButton {
                                Text("Ebenen-Taste").font(.caption).foregroundStyle(.secondary)
                                Text("–").foregroundStyle(.secondary)
                            } else {
                                actionPicker(binding.button, slot: .hold, current: binding.hold)
                                actionPicker(binding.button, slot: .layer, current: binding.layer)
                            }
                        }
                    }
                }
                Text("Sticks: links = Maus, rechts = Scrollen · L2/R2 = analog scrollen (Druck = Tempo) · L1 + rechter Stick = Lautstärke · Touchpad: 1 Finger Maus, 2 Finger Scrollen, Klick mit 2 Fingern = Rechtsklick · Steuerkreuz ←/→ hält ⌘ für den App-Umschalter, ✕ bestätigt.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(6)
        }
    }

    private func actionPicker(
        _ button: ControllerButton,
        slot: EditingCombo.Slot,
        current: DesktopAction,
        profileID: UUID? = nil,
        width: CGFloat = 210,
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
        }
        .frame(width: width)
    }

    private var menuSections: [(String, [DesktopAction])] {
        let p = DesktopAction.presets
        func pick(_ filter: (DesktopAction) -> Bool) -> [DesktopAction] { p.filter(filter) }
        return [
            ("Maus", [.none, .leftClick, .rightClick, .middleClick, .doubleClick, .analogScrollUp, .analogScrollDown, .precisionCursor, .turboCursor]),
            ("System", [.appSwitcherNext, .appSwitcherPrevious, .missionControl, .appExpose, .showDesktop, .spaceLeft, .spaceRight, .spotlight, .notificationCenter, .voiceInput, .dictation, .screenshotTool, .lockScreen, .fullscreen, .minimize, .closeWindow, .quitApp]),
            ("Browser", [.browserBack, .browserForward, .tabNext, .tabPrevious, .newTab, .closeTab, .reopenTab, .reload, .addressBar, .zoomIn, .zoomOut]),
            ("Tasten", [.enter, .escape, .backspace, .tabKey, .arrowUp, .arrowDown, .arrowLeft, .arrowRight, .pageUp, .pageDown, .copy, .paste, .cut, .undo, .selectAll]),
            ("Medien", pick { if case .media = $0 { return true } else { return false } }),
            ("DualSenseMac", [.onScreenKeyboard, .quickMenu, .radialMenu, .gameHub, .toggleGameMode, .gameHome, .toggleDesktopControl, .cheatSheet, .nextProfile]),
            ("Makros", engine.settings.macros.map { DesktopAction.macro(id: $0.id, name: $0.name) })
        ].filter { !$0.1.isEmpty }
    }

    private var radialMenuSections: [(String, [DesktopAction])] {
        menuSections.compactMap { title, actions in
            let allowed = actions.filter(\.isAllowedInRadial)
            return allowed.isEmpty ? nil : (title, allowed)
        }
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

    // MARK: Radial menu

    private var radialMenuCard: some View {
        let items = DesktopControlSettings.completeRadialItems(engine.settings.radialItems)
        let triggerButtons = engine.settings.bindings
            .filter { $0.tap == .radialMenu || $0.hold == .radialMenu || $0.layer == .radialMenu }
            .map(\.button.shortName)
        let radialStickLabel = engine.settings.swapSticks ? "linker Stick" : "rechter Stick"
        let triggerHint = triggerButtons.isEmpty
            ? "Lege „Radial-Menü (halten + Stick)“ oben auf eine Taste"
            : "\(triggerButtons.joined(separator: " / ")) gedrückt halten + \(radialStickLabel) · Loslassen führt aus · Mitte / ○ bricht ab"

        return GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Radial-Menü", systemImage: "circle.hexagongrid").font(.headline)
                    Spacer()
                    Button("Standard wiederherstellen") {
                        engine.update { $0.radialItems = RadialItem.defaults }
                    }
                }
                Text(triggerHint)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .center, spacing: 20) {
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                        GridRow {
                            Text("Richtung")
                            Text("Aktion")
                            Text("Eigenes Label (optional)")
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)

                        ForEach(0..<RadialItem.slotCount, id: \.self) { index in
                            let item = items[index]
                            GridRow {
                                Text(RadialMenuMath.directionLabels[index])
                                    .font(.callout)
                                    .frame(width: 112, alignment: .leading)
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
                                .frame(width: 150)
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

                    Spacer(minLength: 8)

                    VStack(spacing: 6) {
                        RadialWheelView(
                            items: items,
                            selectedIndex: hoveredRadialSlot,
                            diameter: 224,
                            isPreview: true
                        )
                        Text("Vorschau (0° = oben)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        }
        .frame(width: 215)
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

    // MARK: Per-app profiles

    private var appProfilesCard: some View {
        let installedTemplates = AppBindingProfile.templates.filter {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleID) != nil
        }
        return GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Profile pro App", systemImage: "app.badge").font(.headline)
                    Spacer()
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
                    Button {
                        addProfileForCurrentApp()
                    } label: {
                        Label("Aktuelle App", systemImage: "macwindow.badge.plus")
                    }
                    .disabled(engine.frontmostBundleID.isEmpty)
                    .help(engine.frontmostName.isEmpty
                          ? "Wechsle kurz zu einer App, um ein Profil für sie anzulegen"
                          : "Profil für \(engine.frontmostName) anlegen")
                    Button {
                        pickAppForProfile()
                    } label: {
                        Label("Profil hinzufügen…", systemImage: "plus")
                    }
                }
                Text("Eigene Tastenbelegungen für einzelne Apps. Alle nicht angepassten Tasten nutzen weiterhin deine globale Belegung.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if engine.settings.appProfiles.isEmpty {
                    Text("Noch keine App-Profile.").foregroundStyle(.secondary)
                }
                ForEach(engine.settings.appProfiles) { profile in
                    appProfileRow(profile)
                    Divider()
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func appProfileRow(_ profile: AppBindingProfile) -> some View {
        let isOpen = expandedAppProfile == profile.id
        let isActive = engine.activeAppProfile?.id == profile.id
        let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: profile.bundleID)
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
                Text("· \(overrideText)")
                    .font(.caption)
                    .foregroundStyle(profile.overrides.isEmpty ? Color.secondary : Color.accentColor)
                if appURL == nil {
                    Text("nicht installiert").font(.caption).foregroundStyle(.orange)
                }
                if isActive {
                    Text("Aktiv")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.green.opacity(0.22), in: Capsule())
                        .foregroundStyle(.green)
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
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow {
                    Text("Taste")
                    Text("Belegung")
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
                        Text(button.displayName)
                            .frame(width: 160, alignment: .leading)
                        HStack(spacing: 4) {
                            if isOverridden {
                                Text("Eigene")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.18), in: Capsule())
                                    .foregroundStyle(Color.accentColor)
                                Button {
                                    editAppProfile(profile.id) { $0.removeOverride(for: button) }
                                } label: {
                                    Image(systemName: "arrow.uturn.backward.circle.fill")
                                }
                                .buttonStyle(.borderless)
                                .help("Auf globale Belegung zurücksetzen")
                            } else {
                                Text("wie global")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 96, alignment: .leading)
                        actionPicker(button, slot: .tap, current: effective.tap, profileID: profile.id, width: 175, dimmed: !isOverridden)
                        if button == desktopLayerButton {
                            Text("Ebenen-Taste").font(.caption).foregroundStyle(.secondary)
                            Text("–").foregroundStyle(.secondary)
                        } else {
                            actionPicker(button, slot: .hold, current: effective.hold, profileID: profile.id, width: 175, dimmed: !isOverridden)
                            actionPicker(button, slot: .layer, current: effective.layer, profileID: profile.id, width: 175, dimmed: !isOverridden)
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

    // MARK: Macros

    private func editMacro(_ id: UUID, _ change: (inout Macro) -> Void) {
        engine.update { s in
            guard let i = s.macros.firstIndex(where: { $0.id == id }) else { return }
            change(&s.macros[i])
            s.syncMacroReferences()
        }
    }

    private var macroCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Makros", systemImage: "wand.and.stars").font(.headline)
                    Spacer()
                    if let running = engine.runningMacroName {
                        Label("läuft: \(running)", systemImage: "play.circle.fill").foregroundStyle(.green).font(.callout)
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
                    } label: { Label("Neues Makro", systemImage: "plus") }
                }
                Text("Abfolgen aus Tastenkombis, Text, Pausen, Apps, Webseiten und Aktionen. Auf jede Taste legbar (Belegung → Makros), per Sprache startbar („Makro <Name>“) und erneut drücken = abbrechen. Aufnahme schneidet deine Tastatur und App-Wechsel mit – auch Controller-Shortcuts.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if engine.settings.macros.isEmpty {
                    Text("Noch keine Makros.").foregroundStyle(.secondary)
                }
                ForEach(engine.settings.macros) { macro in
                    macroRow(macro)
                    Divider()
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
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
                .frame(maxWidth: 220)
                TextField("Sprachbefehl (optional, z. B. „Feierabend“)", text: Binding(
                    get: { macro.voicePhrase },
                    set: { v in editMacro(macro.id) { $0.voicePhrase = v } }
                ))
                .frame(maxWidth: 300)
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

    // MARK: Voice input

    private var voiceCard: some View {
        let cli = VoiceInputService.cliPath
        let server = VoiceInputService.serverPath
        let model = VoiceInputService.resolvedModelPath(configuredPath: engine.settings.voiceModelPath)
        let inputDevices = AudioInputDevices.all()
        let missingConfiguredModel = !engine.settings.voiceModelPath.isEmpty && model == nil
        return GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Spracheingabe (Whisper, lokal)", systemImage: "mic.fill").font(.headline)
                    Spacer()
                    switch engine.voiceState {
                    case .recording: Label("nimmt auf", systemImage: "record.circle").foregroundStyle(.red)
                    case .transcribing: Label("transkribiert", systemImage: "waveform").foregroundStyle(.orange)
                    case .idle: EmptyView()
                    }
                }
                Text("Mikrofon-Taste oder L3: halten und sprechen, loslassen → der Text wird dort eingetippt, wo dein Cursor steht. Kurz tippen = Aufnahme läuft, bis du nochmal drückst. Alles bleibt auf deinem Mac – kein Apple-Diktat, keine Cloud.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                    GridRow {
                        Text("whisper-cli").font(.callout)
                        statusLabel(cli != nil, ok: cli ?? "", missing: "fehlt – Terminal: brew install whisper-cpp")
                    }
                    GridRow {
                        Text("Modell").font(.callout)
                        statusLabel(
                            model != nil,
                            ok: model.map { ($0 as NSString).lastPathComponent } ?? "",
                            missing: missingConfiguredModel ? "gewählte Datei fehlt oder ist leer" : "keines gefunden"
                        )
                    }
                    GridRow {
                        Text("Mikrofon").font(.callout)
                        statusLabel(VoiceInputService.micAuthorized, ok: "erlaubt", missing: "wird beim ersten Sprechen angefragt")
                    }
                }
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
                .frame(maxWidth: 420)
                HStack {
                    Picker("Sprache", selection: bind(\.voiceLanguage)) {
                        Text("Deutsch").tag("de")
                        Text("Englisch").tag("en")
                        Text("Automatisch").tag("auto")
                    }
                    .frame(width: 200)
                    Toggle("Danach Return drücken (Chats, Suche)", isOn: bind(\.voicePressEnter))
                }
                Toggle("Sprachbefehle ausführen statt tippen", isOn: bind(\.voiceCommandsEnabled))
                if engine.settings.voiceCommandsEnabled {
                    Text("Nur wenn der ganze Satz ein Befehl ist: „neuer Tab“, „Tab schließen“, „zurück“, „kopieren“, „einfügen“, „speichern“, „rückgängig“, „lauter“, „Pause“, „nächster Titel“, „Vollbild“, „Screenshot“ · „öffne Spotify“ / „öffne YouTube“ / „öffne spiegel punkt de“ · „suche nach …“ · „Makro <Name>“ oder eigener Sprachbefehl eines Makros. Alles andere wird normal getippt.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Toggle("Schnellmodus (Modell im Speicher halten, ~1 GB RAM)", isOn: bind(\.voiceFastMode))
                if engine.settings.voiceFastMode {
                    Text(server != nil
                         ? "Startet bei Bedarf einen lokalen whisper-server (nur 127.0.0.1) und beendet ihn nach 10 Min. Pause automatisch. Bei Fehlern greift automatisch whisper-cli."
                         : "whisper-server nicht gefunden – nutzt automatisch whisper-cli.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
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
                        .disabled((cli == nil && server == nil) || model == nil || engine.voiceState != .idle)
                }
                if !engine.lastTranscript.isEmpty {
                    Text("Zuletzt: „\(engine.lastTranscript)“").font(.callout).textSelection(.enabled)
                }
                if let err = engine.voiceError {
                    Text(err).font(.caption).foregroundStyle(.orange)
                }
            }
            .padding(6)
        }
    }

    @State private var downloading = false

    private func downloadModel() {
        downloading = true
        let target = VoiceInputService.downloadedModelPath
        Task {
            defer { downloading = false }
            do {
                let (tmp, _) = try await URLSession.shared.download(from: VoiceInputService.defaultModelDownloadURL)
                try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.moveItem(at: tmp, to: target)
                engine.update { $0.voiceModelPath = "" }
            } catch {}
        }
    }

    private func statusLabel(_ good: Bool, ok: String, missing: String) -> some View {
        Label(good ? ok : missing, systemImage: good ? "checkmark.circle.fill" : "xmark.circle.fill")
            .font(.callout)
            .foregroundStyle(good ? Color.green : Color.orange)
            .lineLimit(1)
    }

    // MARK: Unlock

    @State private var passwordInput = ""
    @State private var passwordStored = UnlockKeychain.hasPassword

    private static let sequenceButtons: [ControllerButton] = [
        .cross, .circle, .square, .triangle, .dpadUp, .dpadDown, .dpadLeft, .dpadRight, .l1, .r1, .l2, .r2
    ]

    private var unlockCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Mac per Controller entsperren", systemImage: "lock.open.fill").font(.headline)
                    Spacer()
                    Toggle("Aktiv", isOn: bind(\.unlockEnabled))
                        .toggleStyle(.switch)
                        .disabled(!passwordStored || engine.settings.unlockSequence.count < 4)
                }
                Text("Am Sperrbildschirm weckt jede Taste den Bildschirm. Gibst du deine geheime Tastenfolge ein (max. 2 s Pause zwischen den Tasten), tippt DualSenseMac dein Passwort ein. Das Passwort liegt nur im macOS-Schlüsselbund und wird ausschließlich getippt, wenn macOS den Bildschirm wirklich als gesperrt meldet. Achtung: Wer Controller und Folge kennt, kann deinen Mac entsperren.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    SecureField("Mac-Anmeldepasswort", text: $passwordInput)
                        .frame(maxWidth: 260)
                    Button("Im Schlüsselbund speichern") {
                        if UnlockKeychain.save(passwordInput) {
                            passwordInput = ""
                            passwordStored = true
                        }
                    }
                    .disabled(passwordInput.isEmpty)
                    if passwordStored {
                        Label("gespeichert", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                        Button("Entfernen", role: .destructive) {
                            UnlockKeychain.delete()
                            passwordStored = false
                            engine.update { $0.unlockEnabled = false }
                        }
                    }
                }

                HStack(spacing: 6) {
                    Text("Folge:").font(.callout)
                    ForEach(Array(engine.settings.unlockSequence.enumerated()), id: \.offset) { _, button in
                        Text(button.shortName)
                            .font(.callout.weight(.bold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.2), in: RoundedRectangle(cornerRadius: 6))
                    }
                    if engine.settings.unlockSequence.count < 4 {
                        Text("mind. 4 Tasten").font(.caption).foregroundStyle(.orange)
                    }
                    Spacer()
                    Button("Leeren") { engine.update { $0.unlockSequence = []; $0.unlockEnabled = false } }
                }
                HStack(spacing: 4) {
                    Text("Hinzufügen:").font(.caption).foregroundStyle(.secondary)
                    ForEach(Self.sequenceButtons) { button in
                        Button(button.shortName) {
                            engine.update { if $0.unlockSequence.count < 10 { $0.unlockSequence.append(button) } }
                        }
                        .controlSize(.small)
                    }
                }
            }
            .padding(6)
        }
    }

    // MARK: Quick launch

    private var quickLaunchCard: some View {
        GroupBox("Schnellmenü-Apps (L1 + PS)") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(engine.settings.quickLaunch) { item in
                    HStack {
                        Image(nsImage: IconCache.icon(for: item.path))
                            .resizable().frame(width: 20, height: 20)
                        Text(item.name)
                        if !FileManager.default.fileExists(atPath: item.path) {
                            Text("nicht installiert").font(.caption).foregroundStyle(.orange)
                        }
                        Spacer()
                        Button {
                            engine.update { $0.quickLaunch.removeAll { $0.id == item.id } }
                        } label: { Image(systemName: "minus.circle.fill") }
                        .buttonStyle(.borderless)
                    }
                }
                Button("App hinzufügen…") {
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
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Helpers

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.callout)
                Spacer()
                Text(format(value.wrappedValue)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
        }
    }
}

// MARK: - Isolated Live Buttons View

/// Isolates `@Observable` tracking of `engine.livePressed` so controller button presses only redraw this row
/// instead of re-evaluating the whole `DesktopControlView` (file scans, CoreAudio device lists, app icons).
private struct LivePressedButtonsView: View {
    let engine: DesktopControlEngine

    var body: some View {
        HStack(spacing: 4) {
            Text("Live-Tasten:").font(.caption).foregroundStyle(.secondary)
            if engine.livePressed.isEmpty {
                Text("drück eine Taste …").font(.caption).foregroundStyle(.tertiary)
            }
            ForEach(ControllerButton.allCases.filter { engine.livePressed.contains($0) }) { button in
                Text(button.shortName)
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.green.opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
            }
        }
    }
}

// MARK: - Key combo editor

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
