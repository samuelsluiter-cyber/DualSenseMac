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
    private var toastWorkItem: DispatchWorkItem?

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
            size = screen == .radialMenu ? NSSize(width: 444, height: 444) : NSSize(width: 800, height: 400)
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
        model.screen = .none
        model.radialSelectedIndex = nil
        model.kbCurrentWord = ""
        model.kbSuggestions = []
        mainPanel?.orderOut(nil)
    }

    func toast(_ text: String, symbol: String = "gamecontroller.fill", duration: TimeInterval = 1.4) {
        model.toastText = text
        model.toastSymbol = symbol
        model.toastID = UUID()
        if toastPanel == nil {
            toastPanel = makePanel(ToastView(model: model))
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
        panel.contentView?.layoutSubtreeIfNeeded()
        let size = panel.contentView?.fittingSize ?? NSSize(width: 300, height: 60)
        panel.setFrame(NSRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 40, width: size.width, height: size.height), display: true)
    }
}

// MARK: - Views

private let overlayAccent = Color(red: 0.0, green: 0.44, blue: 1.0)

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

struct ToastView: View {
    let model: OverlayModel
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: model.toastSymbol)
                .font(.title2)
            Text(model.toastText ?? "")
                .font(.title3.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(.black.opacity(0.78), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
        .padding(10)
    }
}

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
        .padding(12)
    }
}

private struct OverlayCard<Content: View>: View {
    let title: String
    let hint: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.title2.weight(.bold))
                Spacer()
                Text(hint).font(.callout).foregroundStyle(.secondary)
            }
            content
        }
        .foregroundStyle(.white)
        .padding(22)
        .background(Color.black.opacity(0.86), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
}

// MARK: Keyboard

struct KeyboardOverlayView: View {
    let model: OverlayModel

    private var modeHint: String {
        if model.kbSymbols { return "Symbole aktiv" }
        if model.kbCapsLock { return "Feststelltaste aktiv" }
        if model.kbShift { return "Großbuchstabe" }
        return "Stick / Steuerkreuz navigieren"
    }

    var body: some View {
        OverlayCard(
            title: "Tastatur",
            hint: modeHint
        ) {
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

                Divider()
                    .overlay(Color.white.opacity(0.12))
                    .padding(.top, 2)

                Text("✕ Taste · □ Löschen · △ Leertaste · L1 ⇧ · R1 Symbole · L2 Vorschlag/← · R2 Return · L3/🎤 Sprache · ◯ schließen")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(width: 900)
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
                    Text("„\(model.kbCurrentWord)“")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if !model.kbCurrentWord.isEmpty {
                Text("„\(model.kbCurrentWord)“ · keine Vorschläge")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            } else {
                Text("Wortvorschläge erscheinen beim Tippen (L2 übernimmt den ersten Vorschlag)")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.38))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08))
        )
    }

    @ViewBuilder
    private func suggestionPill(_ word: String, isPrimary: Bool) -> some View {
        HStack(spacing: 6) {
            if isPrimary {
                Text("L2")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(overlayAccent, in: Capsule())
            }
            Text(word)
                .font(.callout.weight(isPrimary ? .semibold : .medium))
                .foregroundStyle(isPrimary ? .white : .white.opacity(0.85))
                .lineLimit(1)
        }
        .padding(.horizontal, isPrimary ? 10 : 12)
        .padding(.vertical, 5)
        .background(
            isPrimary ? overlayAccent.opacity(0.24) : Color.white.opacity(0.08),
            in: Capsule()
        )
        .overlay(
            Capsule().strokeBorder(isPrimary ? overlayAccent.opacity(0.85) : Color.white.opacity(0.14))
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
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? overlayAccent : Color.white.opacity(0.1))
            if isSymbol {
                Image(systemName: text).font(.title3)
            } else {
                Text(text).font(.title3.weight(.medium))
            }
        }
        .frame(width: wide ? 230 : 66, height: 54)
        .scaleEffect(selected ? 1.08 : 1)
        .animation(.easeOut(duration: 0.08), value: selected)
    }
}

// MARK: Grid (quick menu & game hub)

private struct GridTile: View {
    let title: String
    let icon: NSImage?
    let symbol: String
    let selected: Bool

    var body: some View {
        VStack(spacing: 8) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable().interpolation(.high)
                } else {
                    Image(systemName: symbol).font(.system(size: 34)).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: 64, height: 64)
            Text(title)
                .font(.callout.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 36, alignment: .top)
        }
        .frame(width: 132, height: 132)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(selected ? overlayAccent.opacity(0.9) : Color.white.opacity(0.07))
        )
        .scaleEffect(selected ? 1.06 : 1)
        .animation(.easeOut(duration: 0.1), value: selected)
    }
}

struct QuickMenuView: View {
    let model: OverlayModel

    var body: some View {
        OverlayCard(title: "Schnellmenü", hint: "✕ öffnen · ○ / PS schließen") {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(132), spacing: 12), count: model.gridColumns), spacing: 12) {
                ForEach(Array(model.quickTiles.enumerated()), id: \.element.id) { idx, tile in
                    GridTile(
                        title: tile.title,
                        icon: { if case .app(let path) = tile.kind { return IconCache.icon(for: path) } else { return nil } }(),
                        symbol: tile.symbol,
                        selected: idx == model.gridIndex
                    )
                }
            }
        }
    }
}

struct GameHubView: View {
    let model: OverlayModel

    var body: some View {
        OverlayCard(title: "Spiele-Hub", hint: "✕ starten (Spielmodus an) · ○ schließen") {
            if model.gamesLoading {
                ProgressView().frame(width: 400, height: 140)
            } else if model.games.isEmpty {
                Text("Keine Spiele gefunden. Spiele mit der Kategorie „Spiele“, Steam-Spiele und Launcher erscheinen hier automatisch.")
                    .foregroundStyle(.secondary)
                    .frame(width: 600, height: 120)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(132), spacing: 12), count: model.gridColumns), spacing: 12) {
                            ForEach(Array(model.games.enumerated()), id: \.element.id) { idx, game in
                                GridTile(
                                    title: game.name,
                                    icon: IconCache.icon(for: game.path),
                                    symbol: "gamecontroller",
                                    selected: idx == model.gridIndex
                                )
                                .id(idx)
                            }
                        }
                        .padding(4)
                    }
                    .frame(height: min(CGFloat((model.games.count + model.gridColumns - 1) / model.gridColumns) * 144, 450))
                    .onChange(of: model.gridIndex) { _, newValue in
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
        }
    }
}

// MARK: Cheat sheet

struct CheatSheetView: View {
    let model: OverlayModel

    var body: some View {
        let sheet = model.cheatSheet
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(sheet.title).font(.title2.weight(.bold))
                Text(sheet.profileBadge)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        (sheet.hasActiveAppProfile ? Color.green.opacity(0.24) : Color.white.opacity(0.12)),
                        in: Capsule()
                    )
                    .foregroundStyle(sheet.hasActiveAppProfile ? Color.green : Color.secondary)
                Spacer()
                Text("Beliebige Taste schließt").font(.callout).foregroundStyle(.secondary)
            }
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                GridRow {
                    Text("Taste").foregroundStyle(.secondary)
                    Text("Drücken").foregroundStyle(.secondary)
                    Text("Halten").foregroundStyle(.secondary)
                    Text("L1 + Taste").foregroundStyle(.secondary)
                }
                .font(.caption.weight(.semibold))
                Divider().gridCellColumns(4)
                ForEach(sheet.rows) { row in
                    GridRow {
                        HStack(spacing: 5) {
                            if row.isAppProfileOverride {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 6, height: 6)
                            }
                            Text(row.buttonLabel)
                                .font(.body.weight(.bold))
                                .foregroundStyle(row.isAppProfileOverride ? Color.green : Color.white)
                        }
                        .frame(width: 92, alignment: .leading)
                        Text(row.tapLabel)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(row.holdLabel)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(row.layerLabel)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .font(.callout)
                }
                Divider().gridCellColumns(4)
                GridRow {
                    Text("Sticks").font(.body.weight(.bold))
                    Text(sheet.sticksSummary).gridCellColumns(3)
                }
                GridRow {
                    Text("Touchpad").font(.body.weight(.bold))
                    Text(sheet.touchpadSummary).gridCellColumns(3)
                }
                if let summary = sheet.triggerAndVoiceSummary {
                    GridRow {
                        Text("Tipps").font(.body.weight(.bold))
                        Text(summary).gridCellColumns(3)
                    }
                }
                GridRow {
                    Text("Combos").font(.body.weight(.bold))
                    Text(sheet.comboSummary).gridCellColumns(3)
                }
            }
            .frame(width: 780, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(22)
        .background(Color.black.opacity(0.86), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.12)))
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
        let innerRadius = diameter * (isPreview ? 0.16 : 0.165)
        let labelRadius = (innerRadius + outerRadius) / 2
        let sector = 360.0 / Double(RadialItem.slotCount)
        let gap = isPreview ? 1.5 : 1.7

        ZStack {
            Circle()
                .fill(isPreview ? Color.black.opacity(0.72) : Color.black.opacity(0.86))
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: isPreview ? 1 : 1.5))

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
                            isSelected ? Color.white.opacity(isEmpty ? 0.22 : 0.55) : Color.white.opacity(0.08),
                            lineWidth: isSelected ? (isPreview ? 1.2 : 1.8) : 0.75
                        )
                    )

                segmentLabel(item: item, selected: isSelected, empty: isEmpty)
                    .offset(x: dx, y: dy)
            }

            centerHub(innerRadius: innerRadius)
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeOut(duration: 0.08), value: selectedIndex)
    }

    private func segmentFill(selected: Bool, empty: Bool) -> Color {
        if selected {
            return empty ? Color.white.opacity(0.12) : overlayAccent.opacity(0.92)
        }
        return empty ? Color.white.opacity(0.03) : Color.white.opacity(0.09)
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
                    .font(.system(size: isPreview ? 8.5 : 12, weight: selected ? .bold : .medium))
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
        .scaleEffect(selected && !empty ? 1.08 : 1.0)
    }

    @ViewBuilder
    private func centerHub(innerRadius: CGFloat) -> some View {
        let hubDiameter = max(24, innerRadius * 2 - (isPreview ? 6 : 10))
        let activeItem: RadialItem? = {
            guard let idx = selectedIndex, slots.indices.contains(idx) else { return nil }
            let item = slots[idx]
            return item.action == .none ? nil : item
        }()

        ZStack {
            Circle()
                .fill(Color.black.opacity(0.92))
                .overlay(
                    Circle().strokeBorder(
                        activeItem != nil ? overlayAccent.opacity(0.85) : Color.white.opacity(0.18),
                        lineWidth: isPreview ? 1.2 : 1.8
                    )
                )
            if isPreview {
                if let activeItem {
                    Image(systemName: activeItem.action.symbolName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                } else {
                    Text("R3")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.7))
                }
            } else if let activeItem {
                VStack(spacing: 4) {
                    Text(activeItem.effectiveLabel)
                        .font(.callout.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text(isHoldMode ? "Loslassen" : "✕ Ausführen")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(overlayAccent)
                }
                .padding(.horizontal, 10)
            } else {
                VStack(spacing: 3) {
                    Text("Radial-Menü")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.9))
                    Text(isHoldMode ? "Stick wählen" : "Stick + ✕")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                    Text("○ Abbruch")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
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
