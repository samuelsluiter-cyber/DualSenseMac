import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ServiceManagement
import DualSenseMacCore

struct DesktopControlView: View {
    let engine: DesktopControlEngine
    @State private var editingCombo: EditingCombo?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    struct EditingCombo: Identifiable {
        enum Slot { case tap, hold, layer }
        let button: ControllerButton
        let slot: Slot
        var combo: KeyCombo
        var id: String { "\(button.rawValue)-\(slot)" }
    }

    private func bind<T>(_ keyPath: WritableKeyPath<DesktopControlSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.settings[keyPath: keyPath] },
            set: { newValue in engine.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                statusCard
                if !engine.accessibilityGranted { permissionCard }
                HStack(alignment: .top, spacing: 14) {
                    cursorCard
                    modeCard
                }
                voiceCard
                mappingCard
                unlockCard
                quickLaunchCard
            }
            .padding(.vertical, 4)
        }
        .sheet(item: $editingCombo) { item in
            KeyComboEditor(combo: item.combo) { result in
                if let result { apply(.keyCombo(result), to: item.button, slot: item.slot) }
                editingCombo = nil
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
                slider("Präzision (L2 voll)", value: bind(\.precisionFactor), range: 0.08...0.8, format: { "\(Int($0 * 100)) %" })
                slider("Turbo (R2 voll)", value: bind(\.turboFactor), range: 1.2...5, format: { String(format: "%.1f×", $0) })
                Divider()
                slider("Scroll-Tempo", value: bind(\.scrollSpeed), range: 60...2500, format: { "\(Int($0)) px/s" })
                slider("Scroll-Feinfühligkeit (Kurve)", value: bind(\.scrollCurve), range: 1...4, format: { String(format: "%.1f×", $0) })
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
                    Text("Diktat").tag(DesktopAction.dictation)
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
                Text("Sticks: links = Maus (L2 analog = Präzision, R2 analog = Turbo), rechts = Scrollen · L1 + rechter Stick = Lautstärke · Touchpad: 1 Finger Maus, 2 Finger Scrollen, Klick mit 2 Fingern = Rechtsklick · Steuerkreuz ←/→ hält ⌘ für den App-Umschalter, ✕ bestätigt.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(6)
        }
    }

    private func actionPicker(_ button: ControllerButton, slot: EditingCombo.Slot, current: DesktopAction) -> some View {
        Menu {
            ForEach(menuSections, id: \.0) { section in
                Section(section.0) {
                    ForEach(section.1) { action in
                        Button(action.displayName) { apply(action, to: button, slot: slot) }
                    }
                }
            }
            Divider()
            Button("Eigene Tastenkombination…") {
                var start = KeyCombo(0, command: true)
                if case .keyCombo(let c) = current { start = c }
                editingCombo = EditingCombo(button: button, slot: slot, combo: start)
            }
            Button("App öffnen…") { pickApp(for: button, slot: slot) }
        } label: {
            Text(current == .none ? "–" : current.displayName).lineLimit(1)
        }
        .frame(width: 210)
    }

    private var menuSections: [(String, [DesktopAction])] {
        let p = DesktopAction.presets
        func pick(_ filter: (DesktopAction) -> Bool) -> [DesktopAction] { p.filter(filter) }
        return [
            ("Maus", [.none, .leftClick, .rightClick, .middleClick, .doubleClick, .precisionCursor, .turboCursor]),
            ("System", [.appSwitcherNext, .appSwitcherPrevious, .missionControl, .appExpose, .showDesktop, .spaceLeft, .spaceRight, .spotlight, .notificationCenter, .dictation, .screenshotTool, .lockScreen, .fullscreen, .minimize, .closeWindow, .quitApp]),
            ("Browser", [.browserBack, .browserForward, .tabNext, .tabPrevious, .newTab, .closeTab, .reopenTab, .reload, .addressBar, .zoomIn, .zoomOut]),
            ("Tasten", [.enter, .escape, .backspace, .tabKey, .arrowUp, .arrowDown, .arrowLeft, .arrowRight, .pageUp, .pageDown, .copy, .paste, .cut, .undo, .selectAll]),
            ("Medien", pick { if case .media = $0 { return true } else { return false } }),
            ("DualSenseMac", [.onScreenKeyboard, .quickMenu, .gameHub, .toggleGameMode, .gameHome, .toggleDesktopControl, .cheatSheet, .nextProfile])
        ]
    }

    private func apply(_ action: DesktopAction, to button: ControllerButton, slot: EditingCombo.Slot) {
        engine.update { settings in
            var b = settings.binding(for: button)
            switch slot {
            case .tap: b.tap = action
            case .hold: b.hold = action
            case .layer: b.layer = action
            }
            settings.setBinding(b)
        }
    }

    private func pickApp(for button: ControllerButton, slot: EditingCombo.Slot) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            apply(.openApp(path: url.path), to: button, slot: slot)
        }
    }

    // MARK: Voice input

    private var voiceCard: some View {
        let cli = VoiceInputService.cliPath
        let model = engine.settings.voiceModelPath.isEmpty ? VoiceInputService.findModel() : engine.settings.voiceModelPath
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
                        statusLabel(model != nil, ok: model.map { ($0 as NSString).lastPathComponent } ?? "", missing: "keins gefunden")
                    }
                    GridRow {
                        Text("Mikrofon").font(.callout)
                        statusLabel(VoiceInputService.micAuthorized, ok: "erlaubt", missing: "wird beim ersten Sprechen angefragt")
                    }
                }
                Picker("Mikrofon", selection: bind(\.voiceInputDeviceUID)) {
                    Text("Systemstandard").tag("")
                    ForEach(AudioInputDevices.all(), id: \.uid) { device in
                        Text(device.name).tag(device.uid)
                    }
                    if !engine.settings.voiceInputDeviceUID.isEmpty,
                       !AudioInputDevices.all().contains(where: { $0.uid == engine.settings.voiceInputDeviceUID }) {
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
                        .disabled(cli == nil || model == nil || engine.voiceState != .idle)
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
                        Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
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
