import SwiftUI
import AppKit
import DualSenseMacCore

// MARK: - Model

struct QuickMenuTile: Identifiable, Equatable {
    enum Kind: Equatable {
        case action(DesktopAction)
        case app(path: String)
        case openDashboard
    }
    let id: String
    let title: String
    let symbol: String
    let kind: Kind
}

@MainActor
@Observable
final class OverlayModel {
    enum Screen: Equatable {
        case none, keyboard, quickMenu, gameHub, cheatSheet, radialMenu
    }

    var screen: Screen = .none

    // Keyboard
    var kbRow = 1
    var kbCol = 0
    var kbShift = false
    var kbCapsLock = false
    var kbSymbols = false
    var kbLastTyped = ""
    var kbCurrentWord = ""
    var kbSuggestions: [String] = []

    // Grids (quick menu / game hub)
    var gridIndex = 0
    var quickTiles: [QuickMenuTile] = []
    var quickMenuNow: Date = Date()
    var games: [GameLibraryScanner.GameEntry] = []
    var gamesLoading = false
    let gridColumns = 5

    // Cheat sheet
    var cheatSheet: CheatSheetPresentation = CheatSheetPresentation.build(
        settings: DesktopControlSettings(),
        frontmostBundleID: nil
    )

    // Radial menu
    var radialItems: [RadialItem] = RadialItem.defaults
    var radialSelectedIndex: Int? = nil
    var radialHoldMode: Bool = true

    // HUD toast
    var toastText: String?
    var toastSymbol: String = "gamecontroller.fill"
    var toastID = UUID()

    var keyboardRows: [[OnScreenKeyboardLayout.Key]] {
        OnScreenKeyboardLayout.rows(symbols: kbSymbols)
    }

    var selectedKey: OnScreenKeyboardLayout.Key? {
        let rows = keyboardRows
        guard rows.indices.contains(kbRow), rows[kbRow].indices.contains(kbCol) else { return nil }
        return rows[kbRow][kbCol]
    }

    func moveKeyboard(dx: Int, dy: Int) {
        let next = OnScreenKeyboardLayout.move(
            from: .init(row: kbRow, col: kbCol),
            dx: dx,
            dy: dy,
            symbols: kbSymbols
        )
        kbRow = next.row
        kbCol = next.col
    }

    var gridCount: Int {
        screen == .gameHub ? games.count : quickTiles.count
    }

    func moveGrid(dx: Int, dy: Int) {
        let count = gridCount
        guard count > 0 else { return }
        var idx = gridIndex + dx + dy * gridColumns
        if idx < 0 { idx = dy != 0 ? gridIndex : count - 1 }
        if idx >= count { idx = dy != 0 ? gridIndex : 0 }
        gridIndex = max(0, min(idx, count - 1))
    }
}

// MARK: - Panel management

@MainActor
final class OverlayManager {
    let model = OverlayModel()
    private var mainPanel: NSPanel?
    private var mainHost: NSHostingController<OverlayRootView>?
    private var toastPanel: NSPanel?
    private var toastHost: NSHostingController<ToastView>?
    private var toastWorkItem: DispatchWorkItem?
    private var quickMenuClockTask: Task<Void, Never>?

    private func makePanel<Content: View>(_ content: Content) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.preferredContentSize]
        panel.contentView = host
        return panel
    }

    /// Screen that currently contains the mouse cursor.
    private var activeScreen: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
    }

    @discardableResult
    func show(_ screen: OverlayModel.Screen) -> Bool {
        guard let visible = activeScreen?.visibleFrame else {
            hide()
            return false
        }
        model.screen = screen
        syncQuickMenuClock(active: screen == .quickMenu)
        if mainPanel == nil {
            let host = NSHostingController(rootView: OverlayRootView(model: model))
            mainHost = host
            mainPanel = makePanel(OverlayRootView(model: model))
            mainPanel?.contentViewController = host
        }
        guard let panel = mainPanel else {
            hide()
            return false
        }
        placeMain(panel, screen: screen, in: visible)
        panel.orderFrontRegardless()
        // SwiftUI applies @Observable changes on the next pass – re-measure once it has committed.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.model.screen == screen else { return }
            self.placeMain(panel, screen: screen, in: visible)
        }
        return true
    }

    private func placeMain(_ panel: NSPanel, screen: OverlayModel.Screen, in frame: NSRect) {
        // Measure the SwiftUI content explicitly – NSHostingView.fittingSize reports 0×0 on current macOS,
        // which left every overlay (keyboard, cheat sheet, radial menu) as an invisible zero-size window.
        var size = mainHost?.sizeThatFits(in: NSSize(width: min(frame.width, 1300), height: frame.height)) ?? .zero
        if size.width < 40 || size.height < 40 {
            panel.contentView?.layoutSubtreeIfNeeded()
            size = panel.contentView?.fittingSize ?? .zero
        }
        if size.width < 40 || size.height < 40 {
            size = screen == .radialMenu ? NSSize(width: 468, height: 468) : NSSize(width: 820, height: 420)
        }
        size.width = min(size.width, frame.width)
        size.height = min(size.height, frame.height)
        let origin: NSPoint
        if screen == .keyboard {
            origin = NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 24)
        } else {
            origin = NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    /// Re-fit the panel after content changes (e.g. game list loaded).
    func relayout() {
        guard model.screen != .none else { return }
        show(model.screen)
    }

    func hide() {
        syncQuickMenuClock(active: false)
        model.screen = .none
        model.radialSelectedIndex = nil
        model.kbCurrentWord = ""
        model.kbSuggestions = []
        mainPanel?.orderOut(nil)
    }

    private func syncQuickMenuClock(active: Bool) {
        if active {
            model.quickMenuNow = Date()
            guard quickMenuClockTask == nil else { return }
            quickMenuClockTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(15))
                    guard !Task.isCancelled, let self, self.model.screen == .quickMenu else { break }
                    self.model.quickMenuNow = Date()
                }
            }
        } else {
            quickMenuClockTask?.cancel()
            quickMenuClockTask = nil
        }
    }

    func toast(_ text: String, symbol: String = "gamecontroller.fill", duration: TimeInterval = 1.4) {
        model.toastText = text
        model.toastSymbol = symbol
        model.toastID = UUID()
        if toastPanel == nil {
            let host = NSHostingController(rootView: ToastView(model: model))
            toastHost = host
            toastPanel = makePanel(ToastView(model: model))
            toastPanel?.contentViewController = host
        }
        guard let panel = toastPanel, let frame = activeScreen?.visibleFrame else { return }
        let currentToastID = model.toastID
        placeToast(panel, in: frame)
        panel.orderFrontRegardless()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.model.toastID == currentToastID, self.model.toastText != nil else { return }
            self.placeToast(panel, in: frame)
        }

        toastWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.toastPanel?.orderOut(nil)
            self?.model.toastText = nil
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
    }

    func dismissToast() {
        toastWorkItem?.cancel()
        toastWorkItem = nil
        toastPanel?.orderOut(nil)
        model.toastText = nil
    }

    private func placeToast(_ panel: NSPanel, in frame: NSRect) {
        var size = toastHost?.sizeThatFits(in: NSSize(width: min(frame.width - 40, 720), height: 140)) ?? .zero
        if size.width < 40 || size.height < 30 {
            panel.contentView?.layoutSubtreeIfNeeded()
            size = panel.contentView?.fittingSize ?? .zero
        }
        if size.width < 40 || size.height < 30 {
            size = NSSize(width: 280, height: 76)
        }
        size.width = min(size.width, frame.width)
        size.height = min(size.height, frame.height)
        panel.setFrame(
            NSRect(
                x: frame.midX - size.width / 2,
                y: frame.minY + 32,
                width: size.width,
                height: size.height
            ),
            display: true
        )
    }
}

// MARK: - Shared PS5 Overlay Style

private enum PSOverlay {
    static let cornerRadius: CGFloat = 24
    static let borderColor = Color.white.opacity(0.08)
    static let surfaceTint = Color.black.opacity(0.75)
    static let focusScale: CGFloat = 1.04
    static let focusAnimation: Animation = .spring(response: 0.22, dampingFraction: 0.78)
    static let focusGlowColor = PS.blue.opacity(0.55)
}

private struct PSOverlaySurface<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(PSOverlay.surfaceTint)
        }
        .overlay(shape.strokeBorder(PSOverlay.borderColor, lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
    }
}

private struct ButtonHintItem: View {
    let buttons: [ControllerButton]
    let label: String

    init(_ button: ControllerButton, _ label: String) {
        self.buttons = [button]
        self.label = label
    }

    init(_ buttons: [ControllerButton], _ label: String) {
        self.buttons = buttons
        self.label = label
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(buttons.enumerated()), id: \.offset) { idx, btn in
                if idx > 0 {
                    Text("/")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.4))
                }
                ButtonGlyph(button: btn, size: .compact)
            }
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// App icons are expensive to fetch; grids re-render on every selection step.
@MainActor
enum IconCache {
    private static var cache: [String: NSImage] = [:]
    static func icon(for path: String) -> NSImage {
        if let cached = cache[path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        cache[path] = image
        return image
    }
}

// MARK: - Toast / HUD

struct ToastView: View {
    let model: OverlayModel

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: model.toastSymbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(PS.blue)
            Text(model.toastText ?? "")
                .font(.system(.callout, design: .rounded).weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(PSOverlaySurface(shape: Capsule()))
        .fixedSize()
        .environment(\.colorScheme, .dark)
        .padding(18)
    }
}

// MARK: - Overlay Root & Card

struct OverlayRootView: View {
    let model: OverlayModel

    var body: some View {
        Group {
            switch model.screen {
            case .keyboard: KeyboardOverlayView(model: model)
            case .quickMenu: QuickMenuView(model: model)
            case .gameHub: GameHubView(model: model)
            case .cheatSheet: CheatSheetView(model: model)
            case .radialMenu: RadialMenuOverlayView(model: model)
            case .none: EmptyView()
            }
        }
        .environment(\.colorScheme, .dark)
        .padding(24)
    }
}

private struct OverlayCard<HeaderTrailing: View, Footer: View, Content: View>: View {
    let title: String
    var symbol: String? = nil
    let width: CGFloat
    @ViewBuilder var headerTrailing: () -> HeaderTrailing
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    init(
        title: String,
        symbol: String? = nil,
        width: CGFloat,
        @ViewBuilder headerTrailing: @escaping () -> HeaderTrailing,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder footer: @escaping () -> Footer
    ) {
        self.title = title
        self.symbol = symbol
        self.width = width
        self.headerTrailing = headerTrailing
        self.content = content
        self.footer = footer
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(PS.blue)
                }
                Text(title)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 12)
                headerTrailing()
            }

            content()

            if Footer.self != EmptyView.self {
                Divider()
                    .overlay(Color.white.opacity(0.08))
                    .padding(.top, 2)
                footer()
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(width: width, alignment: .leading)
        .background(PSOverlaySurface(shape: RoundedRectangle(cornerRadius: PSOverlay.cornerRadius, style: .continuous)))
    }
}

// MARK: Keyboard

struct KeyboardOverlayView: View {
    let model: OverlayModel

    private var modeHint: String {
        if model.kbSymbols { return L10n.t(en: "Symbols active", de: "Symbole aktiv", fr: "Symboles actifs") }
        if model.kbCapsLock { return L10n.t(en: "Caps Lock active", de: "Feststelltaste aktiv", fr: "Verr. maj. actif") }
        if model.kbShift { return L10n.t(en: "Uppercase", de: "Großbuchstabe", fr: "Majuscule") }
        return L10n.t(
            en: "Navigate with stick / D-pad",
            de: "Stick / Steuerkreuz navigieren",
            fr: "Naviguer au stick / croix"
        )
    }

    var body: some View {
        OverlayCard(
            title: L10n.t(en: "Keyboard", de: "Tastatur", fr: "Clavier"),
            symbol: "keyboard",
            width: 900
        ) {
            Text(modeHint)
                .font(.callout.weight(.medium))
                .foregroundStyle(.white.opacity(0.72))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    (model.kbSymbols || model.kbShift || model.kbCapsLock)
                        ? PS.blue.opacity(0.28)
                        : Color.white.opacity(0.07),
                    in: Capsule()
                )
        } content: {
            VStack(spacing: 10) {
                suggestionBar

                VStack(spacing: 8) {
                    ForEach(Array(model.keyboardRows.enumerated()), id: \.offset) { rowIdx, row in
                        HStack(spacing: 8) {
                            ForEach(Array(row.enumerated()), id: \.offset) { colIdx, key in
                                keyView(key, selected: rowIdx == model.kbRow && colIdx == model.kbCol)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
        } footer: {
            HStack(spacing: 10) {
                ButtonHintItem(.cross, L10n.t(en: "Key", de: "Taste", fr: "Touche"))
                ButtonHintItem(.square, L10n.t(en: "Delete", de: "Löschen", fr: "Effacer"))
                ButtonHintItem(.triangle, L10n.t(en: "Space", de: "Leer", fr: "Espace"))
                ButtonHintItem(.l1, "⇧")
                ButtonHintItem(.r1, L10n.t(en: "Symbols", de: "Symbole", fr: "Symboles"))
                ButtonHintItem(.l2, L10n.t(en: "Suggestion", de: "Vorschlag", fr: "Suggestion"))
                ButtonHintItem(.r2, L10n.t(en: "Return", de: "Return", fr: "Entrée"))
                ButtonHintItem([.l3, .mute], L10n.t(en: "Voice", de: "Sprache", fr: "Voix"))
                ButtonHintItem(.circle, L10n.t(en: "Close", de: "Schließen", fr: "Fermer"))
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    @ViewBuilder
    private var suggestionBar: some View {
        HStack(spacing: 10) {
            if !model.kbSuggestions.isEmpty {
                ForEach(Array(model.kbSuggestions.prefix(KeyboardWordTracker.maxSuggestions).enumerated()), id: \.offset) { idx, word in
                    suggestionPill(word, isPrimary: idx == 0)
                }
                Spacer(minLength: 0)
                if !model.kbCurrentWord.isEmpty {
                    Text(L10n.t(
                        en: "“\(model.kbCurrentWord)”",
                        de: "„\(model.kbCurrentWord)“",
                        fr: "« \(model.kbCurrentWord) »"
                    ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if !model.kbCurrentWord.isEmpty {
                Text(L10n.t(
                    en: "“\(model.kbCurrentWord)” · no suggestions",
                    de: "„\(model.kbCurrentWord)“ · keine Vorschläge",
                    fr: "« \(model.kbCurrentWord) » · aucune suggestion"
                ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            } else {
                HStack(spacing: 6) {
                    Text(L10n.t(
                        en: "Word suggestions appear as you type ·",
                        de: "Wortvorschläge erscheinen beim Tippen ·",
                        fr: "Les suggestions apparaissent en tapant ·"
                    ))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.45))
                    ButtonGlyph(button: .l2, size: .compact)
                    Text(L10n.t(
                        en: "accepts the first suggestion",
                        de: "übernimmt den ersten Vorschlag",
                        fr: "valide la première suggestion"
                    ))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.45))
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func suggestionPill(_ word: String, isPrimary: Bool) -> some View {
        HStack(spacing: 6) {
            if isPrimary {
                ButtonGlyph(button: .l2, size: .compact)
            }
            Text(word)
                .font(.callout.weight(isPrimary ? .semibold : .medium))
                .foregroundStyle(isPrimary ? .white : .white.opacity(0.85))
                .lineLimit(1)
        }
        .padding(.horizontal, isPrimary ? 10 : 12)
        .padding(.vertical, 5)
        .background(
            isPrimary ? PS.blue.opacity(0.28) : Color.white.opacity(0.08),
            in: Capsule()
        )
        .overlay(
            Capsule().strokeBorder(isPrimary ? PS.blue.opacity(0.85) : Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private func label(for key: OnScreenKeyboardLayout.Key) -> (String, Bool) {
        switch key {
        case .character(let c):
            let upper = (model.kbShift || model.kbCapsLock) && !model.kbSymbols
            return (upper ? c.uppercased() : c, false)
        case .backspace: return ("delete.left", true)
        case .space: return ("space", true)
        case .enter: return ("return", true)
        case .shift: return (model.kbCapsLock ? "capslock.fill" : (model.kbShift ? "shift.fill" : "shift"), true)
        case .symbols: return (model.kbSymbols ? "ABC" : "#+=", false)
        case .left: return ("arrow.left", true)
        case .right: return ("arrow.right", true)
        case .tab: return ("arrow.right.to.line", true)
        case .dictation: return ("mic.fill", true)
        case .close: return ("xmark", true)
        }
    }

    @ViewBuilder
    private func keyView(_ key: OnScreenKeyboardLayout.Key, selected: Bool) -> some View {
        let (text, isSymbol) = label(for: key)
        let wide = key == .space
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? AnyShapeStyle(PS.blue.gradient) : AnyShapeStyle(Color.white.opacity(0.08)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(selected ? Color.white.opacity(0.35) : Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: selected ? PSOverlay.focusGlowColor : .clear, radius: selected ? 10 : 0)
            if isSymbol {
                Image(systemName: text)
                    .font(.system(size: 18, weight: selected ? .semibold : .medium))
            } else {
                Text(text)
                    .font(.system(size: 18, weight: selected ? .bold : .medium, design: .rounded))
            }
        }
        .foregroundStyle(.white)
        .frame(width: wide ? 230 : 66, height: 54)
        .scaleEffect(selected ? PSOverlay.focusScale : 1.0)
        .zIndex(selected ? 1 : 0)
        .animation(PSOverlay.focusAnimation, value: selected)
    }
}

// MARK: Grid (Quick Menu & Game Hub — PS5 Control Center Style)

private struct GridTile: View {
    let title: String
    let icon: NSImage?
    let symbol: String
    let selected: Bool

    var body: some View {
        VStack(spacing: 10) {
            Group {
                if let icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: 56, height: 56)

            Text(title)
                .font(.system(.callout, design: .rounded).weight(selected ? .semibold : .medium))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 36, alignment: .top)
                .padding(.horizontal, 6)
        }
        .frame(width: 132, height: 128)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(selected ? AnyShapeStyle(PS.blue.gradient) : AnyShapeStyle(Color.white.opacity(0.07)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Color.white.opacity(0.38) : Color.white.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: selected ? PSOverlay.focusGlowColor : .clear, radius: selected ? 14 : 0, y: selected ? 2 : 0)
        .scaleEffect(selected ? PSOverlay.focusScale : 1.0)
        .zIndex(selected ? 1 : 0)
        .animation(PSOverlay.focusAnimation, value: selected)
    }
}

struct QuickMenuView: View {
    let model: OverlayModel

    private var columnCount: Int {
        max(1, min(model.quickTiles.count, model.gridColumns))
    }

    private var cardWidth: CGFloat {
        let gridWidth = CGFloat(columnCount) * 132 + CGFloat(max(columnCount - 1, 0)) * 14
        return max(460, gridWidth + 52)
    }

    var body: some View {
        OverlayCard(
            title: L10n.t(en: "Quick Menu", de: "Schnellmenü", fr: "Menu rapide"),
            symbol: "square.grid.2x2.fill",
            width: cardWidth
        ) {
            Text(model.quickMenuNow, format: .dateTime.hour().minute())
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.9))
        } content: {
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(132), spacing: 14), count: columnCount),
                spacing: 14
            ) {
                ForEach(Array(model.quickTiles.enumerated()), id: \.element.id) { idx, tile in
                    GridTile(
                        title: tile.title,
                        icon: { if case .app(let path) = tile.kind { return IconCache.icon(for: path) } else { return nil } }(),
                        symbol: tile.symbol,
                        selected: idx == model.gridIndex
                    )
                }
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .center)
        } footer: {
            HStack(spacing: 18) {
                ButtonHintItem(.cross, L10n.t(en: "Open", de: "Öffnen", fr: "Ouvrir"))
                ButtonHintItem([.circle, .ps], L10n.t(en: "Close", de: "Schließen", fr: "Fermer"))
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

struct GameHubView: View {
    let model: OverlayModel

    private var gridContentWidth: CGFloat {
        CGFloat(model.gridColumns) * 132 + CGFloat(model.gridColumns - 1) * 14 + 12
    }

    private var cardWidth: CGFloat {
        gridContentWidth + 44
    }

    var body: some View {
        OverlayCard(
            title: L10n.t(en: "Game Hub", de: "Spiele-Hub", fr: "Hub de jeux"),
            symbol: "gamecontroller.fill",
            width: cardWidth
        ) {
            if !model.gamesLoading && !model.games.isEmpty {
                Text(model.games.count == 1
                    ? L10n.t(en: "1 game", de: "1 Spiel", fr: "1 jeu")
                    : L10n.t(en: "\(model.games.count) games", de: "\(model.games.count) Spiele", fr: "\(model.games.count) jeux"))
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08), in: Capsule())
            }
        } content: {
            if model.gamesLoading {
                ProgressView()
                    .frame(width: gridContentWidth, height: 140)
            } else if model.games.isEmpty {
                Text(L10n.t(
                    en: "No games found. Apps in the “Games” category, Steam games, and launchers appear here automatically.",
                    de: "Keine Spiele gefunden. Spiele mit der Kategorie „Spiele“, Steam-Spiele und Launcher erscheinen hier automatisch.",
                    fr: "Aucun jeu trouvé. Les apps de la catégorie « Jeux », les jeux Steam et les lanceurs apparaissent ici automatiquement."
                ))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: gridContentWidth, height: 120)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.fixed(132), spacing: 14), count: model.gridColumns),
                            spacing: 14
                        ) {
                            ForEach(Array(model.games.enumerated()), id: \.element.id) { idx, game in
                                GridTile(
                                    title: game.name,
                                    icon: IconCache.icon(for: game.path),
                                    symbol: "gamecontroller.fill",
                                    selected: idx == model.gridIndex
                                )
                                .id(idx)
                            }
                        }
                        .padding(6)
                    }
                    .frame(
                        width: gridContentWidth,
                        height: min(CGFloat((model.games.count + model.gridColumns - 1) / model.gridColumns) * 144 + 12, 460)
                    )
                    .onChange(of: model.gridIndex) { _, newValue in
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
        } footer: {
            HStack(spacing: 18) {
                ButtonHintItem(.cross, L10n.t(en: "Launch (Game Mode on)", de: "Starten (Spielmodus an)", fr: "Lancer (Mode Jeu activé)"))
                ButtonHintItem(.circle, L10n.t(en: "Close", de: "Schließen", fr: "Fermer"))
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

// MARK: Cheat sheet

struct CheatSheetView: View {
    let model: OverlayModel

    var body: some View {
        let sheet = model.cheatSheet
        let isLeftVolumeStick = sheet.comboSummary.contains("linker Stick")
            || sheet.comboSummary.contains("left stick")
            || sheet.comboSummary.contains("stick gauche")
        let volumeStick = isLeftVolumeStick
            ? L10n.t(en: "left stick", de: "linker Stick", fr: "stick gauche")
            : L10n.t(en: "right stick", de: "rechter Stick", fr: "stick droit")

        OverlayCard(
            title: sheet.title,
            symbol: "list.bullet.rectangle.fill",
            width: 844
        ) {
            HStack(spacing: 10) {
                Text(sheet.profileBadge)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        sheet.hasActiveAppProfile ? PS.blue.opacity(0.28) : Color.white.opacity(0.08),
                        in: Capsule()
                    )
                    .foregroundStyle(sheet.hasActiveAppProfile ? PS.cross : .white.opacity(0.75))

                Text(L10n.t(en: "Press any button to close", de: "Beliebige Taste schließt", fr: "Appuyez sur une touche pour fermer"))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }
        } content: {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow {
                    Text(L10n.t(en: "Button", de: "Taste", fr: "Touche")).foregroundStyle(.secondary)
                    Text(L10n.t(en: "Press", de: "Drücken", fr: "Appuyer")).foregroundStyle(.secondary)
                    Text(L10n.t(en: "Hold", de: "Halten", fr: "Maintenir")).foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        ButtonGlyph(button: .l1, size: .compact)
                        Text(L10n.t(en: "+ Button", de: "+ Taste", fr: "+ Touche")).foregroundStyle(.secondary)
                    }
                }
                .font(.caption.weight(.semibold))

                Divider()
                    .overlay(Color.white.opacity(0.10))
                    .gridCellColumns(4)

                ForEach(sheet.rows) { row in
                    GridRow {
                        HStack(spacing: 6) {
                            if row.isAppProfileOverride {
                                Circle()
                                    .fill(PS.triangle)
                                    .frame(width: 6, height: 6)
                            }
                            ButtonGlyph(button: row.button, size: .compact)
                        }
                        .frame(width: 102, alignment: .leading)

                        Text(row.tapLabel)
                            .foregroundStyle(row.isAppProfileOverride ? PS.triangle : .white)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Text(row.holdLabel)
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Text(row.layerLabel)
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .font(.callout)
                }

                Divider()
                    .overlay(Color.white.opacity(0.10))
                    .gridCellColumns(4)

                GridRow {
                    Text(L10n.t(en: "Sticks", de: "Sticks", fr: "Sticks")).font(.callout.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                    Text(sheet.sticksSummary).foregroundStyle(.white.opacity(0.75)).gridCellColumns(3)
                }
                GridRow {
                    Text(L10n.t(en: "Touchpad", de: "Touchpad", fr: "Pavé tactile")).font(.callout.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                    Text(sheet.touchpadSummary).foregroundStyle(.white.opacity(0.75)).gridCellColumns(3)
                }
                if let summary = sheet.triggerAndVoiceSummary {
                    GridRow {
                        Text(L10n.t(en: "Tips", de: "Tipps", fr: "Astuces")).font(.callout.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                        Text(summary)
                            .foregroundStyle(.white.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                            .gridCellColumns(3)
                    }
                }
                GridRow {
                    Text(L10n.t(en: "Combos", de: "Combos", fr: "Combinaisons")).font(.callout.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                    HStack(spacing: 6) {
                        ButtonGlyph(button: .create, size: .compact)
                        Text("+").foregroundStyle(.white.opacity(0.5))
                        ButtonGlyph(button: .options, size: .compact)
                        Text(L10n.t(en: "Game Mode ⇄ Desktop", de: "Spielmodus ⇄ Desktop", fr: "Mode Jeu ⇄ Bureau"))
                            .foregroundStyle(.white.opacity(0.78))
                        Text("·").foregroundStyle(.white.opacity(0.4))
                        ButtonGlyph(button: .l1, size: .compact)
                        Text(L10n.t(
                            en: "+ \(volumeStick): Volume",
                            de: "+ \(volumeStick): Lautstärke",
                            fr: "+ \(volumeStick) : Volume"
                        ))
                            .foregroundStyle(.white.opacity(0.78))
                    }
                    .font(.caption)
                    .gridCellColumns(3)
                }
            }
            .frame(width: 800, alignment: .leading)
        } footer: {
            EmptyView()
        }
    }
}

// MARK: Radial menu

struct RadialWedgeShape: Shape {
    let startAngle: Angle
    let endAngle: Angle
    let innerRadius: CGFloat
    let outerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addArc(center: center, radius: outerRadius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        path.addArc(center: center, radius: innerRadius, startAngle: endAngle, endAngle: startAngle, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// Reusable 8-segment radial wheel used for both the live HUD overlay and the compact Settings preview.
struct RadialWheelView: View {
    let items: [RadialItem]
    let selectedIndex: Int?
    let diameter: CGFloat
    var isPreview: Bool = false
    var isHoldMode: Bool = true

    private var slots: [RadialItem] {
        DesktopControlSettings.completeRadialItems(items)
    }

    var body: some View {
        let outerRadius = diameter / 2 - (isPreview ? 4 : 8)
        let innerRadius = diameter * (isPreview ? 0.175 : 0.185)
        let labelRadius = (innerRadius + outerRadius) / 2
        let sector = 360.0 / Double(RadialItem.slotCount)
        let gap = isPreview ? 1.5 : 1.7

        ZStack {
            if isPreview {
                Circle()
                    .fill(Color.black.opacity(0.78))
                    .overlay(Circle().strokeBorder(PSOverlay.borderColor, lineWidth: 1))
            } else {
                PSOverlaySurface(shape: Circle())
            }

            ForEach(0..<RadialItem.slotCount, id: \.self) { index in
                let item = slots[index]
                let isSelected = selectedIndex == index
                let isEmpty = item.action == .none
                let centerDeg = Double(index) * sector - 90.0
                let wedge = RadialWedgeShape(
                    startAngle: .degrees(centerDeg - sector / 2 + gap),
                    endAngle: .degrees(centerDeg + sector / 2 - gap),
                    innerRadius: innerRadius,
                    outerRadius: outerRadius
                )
                let rad = centerDeg * .pi / 180.0
                let dx = cos(rad) * labelRadius
                let dy = sin(rad) * labelRadius

                wedge
                    .fill(segmentFill(selected: isSelected, empty: isEmpty))
                    .overlay(
                        wedge.stroke(
                            isSelected ? Color.white.opacity(isEmpty ? 0.20 : 0.45) : Color.white.opacity(0.08),
                            lineWidth: isSelected ? (isPreview ? 1.2 : 1.6) : 0.75
                        )
                    )
                    .shadow(
                        color: (isSelected && !isEmpty) ? PSOverlay.focusGlowColor : .clear,
                        radius: (isSelected && !isEmpty) ? (isPreview ? 4 : 12) : 0
                    )

                segmentLabel(item: item, selected: isSelected, empty: isEmpty)
                    .offset(x: dx, y: dy)
            }

            centerHub(innerRadius: innerRadius)
        }
        .frame(width: diameter, height: diameter)
        .environment(\.colorScheme, .dark)
        .animation(PSOverlay.focusAnimation, value: selectedIndex)
    }

    private func segmentFill(selected: Bool, empty: Bool) -> Color {
        if selected {
            return empty ? Color.white.opacity(0.12) : PS.blue
        }
        return empty ? Color.white.opacity(0.03) : Color.white.opacity(0.08)
    }

    @ViewBuilder
    private func segmentLabel(item: RadialItem, selected: Bool, empty: Bool) -> some View {
        VStack(spacing: isPreview ? 2 : 4) {
            if case .openApp(let path) = item.action {
                Image(nsImage: IconCache.icon(for: path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: isPreview ? 15 : 26, height: isPreview ? 15 : 26)
            } else {
                Image(systemName: item.action.symbolName)
                    .font(.system(size: isPreview ? 12 : 21, weight: .semibold))
                    .foregroundStyle(empty ? .white.opacity(0.32) : .white)
            }
            if !empty {
                Text(item.effectiveLabel)
                    .font(.system(size: isPreview ? 8.5 : 12, weight: selected ? .bold : .medium, design: .rounded))
                    .foregroundStyle(selected ? .white : .white.opacity(0.9))
                    .lineLimit(isPreview ? 1 : 2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: isPreview ? 48 : 88)
            } else if !isPreview {
                Text("–")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
        .scaleEffect(selected && !empty ? PSOverlay.focusScale : 1.0)
    }

    @ViewBuilder
    private func centerHub(innerRadius: CGFloat) -> some View {
        let hubDiameter = max(28, innerRadius * 2 - (isPreview ? 4 : 8))
        let activeItem: RadialItem? = {
            guard let idx = selectedIndex, slots.indices.contains(idx) else { return nil }
            let item = slots[idx]
            return item.action == .none ? nil : item
        }()

        ZStack {
            Circle()
                .fill(Color.black.opacity(0.88))
                .overlay(
                    Circle().strokeBorder(
                        activeItem != nil ? PS.blue.opacity(0.85) : Color.white.opacity(0.14),
                        lineWidth: isPreview ? 1.2 : 1.6
                    )
                )
                .shadow(color: activeItem != nil ? PS.blue.opacity(0.35) : .clear, radius: activeItem != nil ? 10 : 0)

            if isPreview {
                if let activeItem {
                    Image(systemName: activeItem.action.symbolName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                } else {
                    ButtonGlyph(button: .r3, size: .compact)
                }
            } else if let activeItem {
                VStack(spacing: 5) {
                    Text(activeItem.effectiveLabel)
                        .font(.system(.callout, design: .rounded).weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    if isHoldMode {
                        Text(L10n.t(en: "Release", de: "Loslassen", fr: "Relâcher"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(PS.cross)
                    } else {
                        HStack(spacing: 4) {
                            ButtonGlyph(button: .cross, size: .compact)
                            Text("/")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.65))
                            ButtonGlyph(button: .r3, size: .compact)
                            Text(L10n.t(en: "Run", de: "Ausführen", fr: "Exécuter"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(PS.cross)
                        }
                    }
                }
                .padding(.horizontal, 10)
            } else {
                VStack(spacing: 5) {
                    Text(L10n.t(en: "Radial Menu", de: "Radial-Menü", fr: "Menu radial"))
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .foregroundStyle(.white.opacity(0.92))
                    if isHoldMode {
                        Text(L10n.t(en: "Tilt stick", de: "Stick wählen", fr: "Incliner le stick"))
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.65))
                    } else {
                        HStack(spacing: 3) {
                            Text(L10n.t(en: "Stick +", de: "Stick +", fr: "Stick +"))
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.65))
                            ButtonGlyph(button: .cross, size: .compact)
                        }
                    }
                    HStack(spacing: 4) {
                        ButtonGlyph(button: .circle, size: .compact)
                        Text(L10n.t(en: "Cancel", de: "Abbruch", fr: "Annuler"))
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
            }
        }
        .frame(width: hubDiameter, height: hubDiameter)
    }
}

struct RadialMenuOverlayView: View {
    let model: OverlayModel

    var body: some View {
        RadialWheelView(
            items: model.radialItems,
            selectedIndex: model.radialSelectedIndex,
            diameter: 420,
            isPreview: false,
            isHoldMode: model.radialHoldMode
        )
    }
}
