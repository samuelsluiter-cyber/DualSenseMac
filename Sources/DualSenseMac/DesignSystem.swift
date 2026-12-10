import SwiftUI
import DualSenseMacCore

// MARK: - PlayStation × macOS Design Tokens

enum PS {
    /// PlayStation Signature Blue (#0070D1)
    static let blue = Color(red: 0x00 / 255.0, green: 0x70 / 255.0, blue: 0xD1 / 255.0)
    /// PlayStation Deep Blue (#00439C)
    static let deepBlue = Color(red: 0x00 / 255.0, green: 0x43 / 255.0, blue: 0x9C / 255.0)

    // Face button colors
    /// △ Grün-Türkis (#2AD3A9)
    static let triangle = Color(red: 0x2A / 255.0, green: 0xD3 / 255.0, blue: 0xA9 / 255.0)
    /// ○ Rot (#FF6B6B)
    static let circle = Color(red: 0xFF / 255.0, green: 0x6B / 255.0, blue: 0x6B / 255.0)
    /// ✕ Blau (#7CB4FF)
    static let cross = Color(red: 0x7C / 255.0, green: 0xB4 / 255.0, blue: 0xFF / 255.0)
    /// □ Rosa (#F28FD6)
    static let square = Color(red: 0xF2 / 255.0, green: 0x8F / 255.0, blue: 0xD6 / 255.0)

    static let heroGradient = LinearGradient(
        colors: [
            deepBlue,
            blue,
            Color(red: 0x08 / 255.0, green: 0x56 / 255.0, blue: 0xB8 / 255.0)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func faceColor(for button: ControllerButton) -> Color? {
        switch button {
        case .triangle: return triangle
        case .circle: return circle
        case .cross: return cross
        case .square: return square
        default: return nil
        }
    }

    static func routeColor(for route: NavigationRoute) -> Color {
        switch route {
        case .overview: return blue
        case .mouseScroll: return Color(red: 0.05, green: 0.52, blue: 0.98)
        case .keyMapping: return .indigo
        case .quickAccess: return .indigo
        case .voice: return .orange
        case .macros: return .purple
        case .triggersLight: return .cyan
        case .hapticsAudio: return .pink
        case .gameMode: return .green
        case .wineMods: return .teal
        case .general: return .gray
        }
    }

    /// High-contrast PlayStation blue for text/icons on dark vs. light surfaces.
    static func adaptiveBlue(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? cross : blue
    }
    static func batterySymbol(percent: Int?, isCharging: Bool) -> String {
        if isCharging {
            return "battery.100percent.bolt"
        }
        guard let percent else { return "battery.0percent" }
        switch percent {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    static func batteryTint(percent: Int?, isCharging: Bool) -> Color {
        if isCharging { return .green }
        guard let percent else { return .secondary }
        if percent <= 20 { return .red }
        if percent <= 40 { return .orange }
        return .green
    }
}

// MARK: - Sidebar & Page Icon Tile (macOS System Settings Style)

struct IconTile: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 20
    var cornerRadius: CGFloat = 5
    var accessibilityLabel: String? = nil

    private var symbolScale: CGFloat {
        size >= 40 ? 0.48 : 0.56
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(color.gradient)
            Image(systemName: systemName)
                .font(.system(size: size * symbolScale, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: size >= 40 ? color.opacity(0.26) : .clear, radius: size >= 40 ? 6 : 0, y: size >= 40 ? 2 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel ?? "")
        .accessibilityHidden(accessibilityLabel == nil)
    }
}

// MARK: - Controller Button Glyph Capsule

struct ButtonGlyph: View {
    let button: ControllerButton
    var showLabel: Bool = false
    var size: Size = .regular

    enum Size {
        case compact
        case regular

        var font: Font {
            switch self {
            case .compact: return .caption2.weight(.bold)
            case .regular: return .caption.weight(.bold)
            }
        }

        var hPad: CGFloat {
            switch self {
            case .compact: return 6
            case .regular: return 8
            }
        }

        var vPad: CGFloat {
            switch self {
            case .compact: return 2
            case .regular: return 3
            }
        }

        var minWidth: CGFloat {
            switch self {
            case .compact: return 22
            case .regular: return 28
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 6) {
            pill
            if showLabel, let secondary = secondaryName {
                Text(secondary)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(button.accessibilityName)
    }

    private var pill: some View {
        let face = PS.faceColor(for: button)
        let isPS = button == .ps

        let foreground: Color = {
            if let face { return face }
            if isPS { return .white }
            return .primary
        }()

        let background: Color = {
            if face != nil {
                return colorScheme == .dark
                    ? Color(white: 0.14)
                    : Color(red: 0.13, green: 0.15, blue: 0.20)
            }
            if isPS {
                return PS.blue
            }
            return colorScheme == .dark
                ? Color.white.opacity(0.11)
                : Color.black.opacity(0.07)
        }()

        let border: Color = {
            if let face { return face.opacity(colorScheme == .dark ? 0.50 : 0.40) }
            if isPS { return PS.blue.opacity(0.8) }
            return Color.primary.opacity(0.14)
        }()

        return Text(glyphText)
            .font(size.font)
            .monospacedDigit()
            .foregroundStyle(foreground)
            .frame(minWidth: size.minWidth)
            .padding(.horizontal, size.hPad)
            .padding(.vertical, size.vPad)
            .background(background, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(border, lineWidth: 0.75)
            )
    }

    private var glyphText: String {
        switch button {
        case .mute: return "Mute"
        default: return button.shortName
        }
    }

    private var secondaryName: String? {
        switch button {
        case .cross: return L10n.t(en: "Cross", de: "Kreuz", fr: "Croix")
        case .circle: return L10n.t(en: "Circle", de: "Kreis", fr: "Cercle")
        case .square: return L10n.t(en: "Square", de: "Quadrat", fr: "Carré")
        case .triangle: return L10n.t(en: "Triangle", de: "Dreieck", fr: "Triangle")
        case .dpadUp: return L10n.t(en: "D-Pad ↑", de: "Steuerkreuz ↑", fr: "Croix dir. ↑")
        case .dpadDown: return L10n.t(en: "D-Pad ↓", de: "Steuerkreuz ↓", fr: "Croix dir. ↓")
        case .dpadLeft: return L10n.t(en: "D-Pad ←", de: "Steuerkreuz ←", fr: "Croix dir. ←")
        case .dpadRight: return L10n.t(en: "D-Pad →", de: "Steuerkreuz →", fr: "Croix dir. →")
        case .l3: return L10n.t(en: "Left Stick", de: "Stick links", fr: "Stick gauche")
        case .r3: return L10n.t(en: "Right Stick", de: "Stick rechts", fr: "Stick droit")
        case .options: return "Options"
        case .create: return "Create / Share"
        case .ps: return L10n.t(en: "PS Button", de: "PS-Taste", fr: "Touche PS")
        case .touchpadClick: return L10n.t(en: "Touchpad Click", de: "Touchpad-Klick", fr: "Clic pavé tactile")
        case .mute: return L10n.t(en: "Mic Button", de: "Mikrofon-Taste", fr: "Touche micro")
        case .l1, .r1, .l2, .r2: return nil
        }
    }
}

// MARK: - Unified Page Header (macOS System Settings Style)

struct PageHeaderView<Accessory: View>: View {
    let route: NavigationRoute
    var iconSize: CGFloat = 56
    @ViewBuilder var accessory: () -> Accessory

    init(
        route: NavigationRoute,
        iconSize: CGFloat = 56,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.route = route
        self.iconSize = iconSize
        self.accessory = accessory
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            IconTile(
                systemName: route.symbolName,
                color: PS.routeColor(for: route),
                size: iconSize,
                cornerRadius: 14
            )
            VStack(alignment: .leading, spacing: 3) {
                Text(route.title)
                    .font(.title2.bold())
                    .foregroundStyle(.primary)
                Text(route.subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            accessory()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension PageHeaderView where Accessory == EmptyView {
    init(route: NavigationRoute, iconSize: CGFloat = 56) {
        self.init(route: route, iconSize: iconSize, accessory: { EmptyView() })
    }
}

/// Borderless top header section for `Form(.grouped)` pages matching macOS System Settings.
struct FormPageHeader: View {
    let route: NavigationRoute

    var body: some View {
        Section {
            EmptyView()
        } header: {
            PageHeaderView(route: route)
                .textCase(nil)
                .padding(.top, 2)
                .padding(.bottom, 6)
        }
    }
}

/// Left-aligned muted footnote for `Form(.grouped)` section footers.
struct FormFooterText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
    }
}

/// Compact wrapping flow layout for command chips and tags.
struct FlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            totalWidth = max(totalWidth, currentX + size.width)
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }

        let resolvedWidth = maxWidth.isFinite ? maxWidth : totalWidth
        return CGSize(width: resolvedWidth, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX + 0.5 {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }
    }
}

// MARK: - Settings Page Container

struct SettingsPage<HeaderAccessory: View, Content: View>: View {
    let route: NavigationRoute
    var maxWidth: CGFloat = 720
    @ViewBuilder var headerAccessory: () -> HeaderAccessory
    @ViewBuilder var content: () -> Content

    init(
        route: NavigationRoute,
        maxWidth: CGFloat = 720,
        @ViewBuilder headerAccessory: @escaping () -> HeaderAccessory,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.route = route
        self.maxWidth = maxWidth
        self.headerAccessory = headerAccessory
        self.content = content
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeaderView(route: route, accessory: headerAccessory)
                    .padding(.bottom, 2)

                content()
            }
            .frame(maxWidth: maxWidth, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

extension SettingsPage where HeaderAccessory == EmptyView {
    init(
        route: NavigationRoute,
        maxWidth: CGFloat = 720,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(route: route, maxWidth: maxWidth, headerAccessory: { EmptyView() }, content: content)
    }
}

// MARK: - Settings Group Card

struct SettingsGroup<HeaderAccessory: View, Content: View>: View {
    var header: String? = nil
    var footer: String? = nil
    var contentPadding: CGFloat = 0
    @ViewBuilder var headerAccessory: () -> HeaderAccessory
    @ViewBuilder var content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    init(
        header: String? = nil,
        footer: String? = nil,
        contentPadding: CGFloat = 0,
        @ViewBuilder headerAccessory: @escaping () -> HeaderAccessory,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.header = header
        self.footer = footer
        self.contentPadding = contentPadding
        self.headerAccessory = headerAccessory
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if header != nil || HeaderAccessory.self != EmptyView.self {
                HStack(alignment: .firstTextBaseline) {
                    if let header {
                        Text(header)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    headerAccessory()
                }
                .padding(.horizontal, 4)
            }

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(contentPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(colorScheme == .dark
                          ? Color.white.opacity(0.05)
                          : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08), lineWidth: 0.75)
            )

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
            }
        }
    }
}

extension SettingsGroup where HeaderAccessory == EmptyView {
    init(
        header: String? = nil,
        footer: String? = nil,
        contentPadding: CGFloat = 0,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(header: header, footer: footer, contentPadding: contentPadding, headerAccessory: { EmptyView() }, content: content)
    }
}

// MARK: - Settings Row & Divider

struct SettingsRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

struct SettingsGroupDivider: View {
    var body: some View {
        Divider()
            .padding(.leading, 14)
    }
}

// MARK: - Slider Row (works in both Form and SettingsGroup)

struct SettingsSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.body)
                Spacer()
                Text(format(value))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range)
                .labelsHidden()
                .tint(PS.blue)
        }
    }
}

// MARK: - Battery Ring View (Overview Hero)

struct BatteryRingView: View {
    let percent: Int?
    let isCharging: Bool
    var size: CGFloat = 58

    private var clampedFraction: Double {
        guard let percent else { return 0 }
        return min(max(Double(percent) / 100.0, 0), 1)
    }

    private var ringColor: Color {
        guard let percent else { return .white.opacity(0.35) }
        if isCharging { return PS.triangle }
        if percent <= 20 { return PS.circle }
        if percent <= 40 { return .yellow }
        return PS.triangle
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.20), lineWidth: 5)
            Circle()
                .trim(from: 0, to: clampedFraction)
                .stroke(ringColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.25), value: clampedFraction)

            VStack(spacing: 1) {
                if let percent, percent > 0 {
                    if isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(PS.triangle)
                    }
                    Text("\(percent)%")
                        .font(.system(size: isCharging ? 11 : 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "battery.0percent")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(
            percent.map { pct in
                isCharging
                    ? L10n.t(en: "Battery \(pct) percent, charging", de: "Akku \(pct) Prozent, lädt", fr: "Batterie \(pct) pour cent, en charge")
                    : L10n.t(en: "Battery \(pct) percent", de: "Akku \(pct) Prozent", fr: "Batterie \(pct) pour cent")
            } ?? L10n.t(en: "Battery unknown", de: "Akku unbekannt", fr: "Batterie inconnue")
        )
    }
}

// MARK: - Compact Status Pill

struct StatusPill: View {
    let text: String
    var systemImage: String? = nil
    var tint: Color = PS.blue

    @Environment(\.colorScheme) private var colorScheme

    private var resolvedForeground: Color {
        if colorScheme == .dark && tint == PS.blue {
            return PS.cross
        }
        return tint
    }

    private var resolvedBackgroundOpacity: Double {
        (colorScheme == .dark && tint == PS.blue) ? 0.24 : 0.16
    }

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(resolvedForeground)
        .background(tint.opacity(resolvedBackgroundOpacity), in: Capsule())
    }
}

// MARK: - Environment Navigation Action

struct NavigateToRouteAction: Sendable {
    private let handler: @MainActor (NavigationRoute) -> Void

    init(_ handler: @escaping @MainActor (NavigationRoute) -> Void) {
        self.handler = handler
    }

    @MainActor
    func callAsFunction(_ route: NavigationRoute) {
        handler(route)
    }
}

private struct NavigateToRouteKey: EnvironmentKey {
    static let defaultValue = NavigateToRouteAction { _ in }
}

extension EnvironmentValues {
    var navigateToRoute: NavigateToRouteAction {
        get { self[NavigateToRouteKey.self] }
        set { self[NavigateToRouteKey.self] = newValue }
    }
}

// MARK: - Shared Controller Header Summary (Sidebar & MenuBarExtra)

/// Compact controller identity + connection + battery header that reads ONLY lightweight
/// `AppController` properties (never 30 Hz `hidStatus` telemetry).
struct ControllerStatusSummaryView: View {
    let controller: AppController
    var avatarSize: CGFloat = 38

    @Environment(\.colorScheme) private var colorScheme

    var connected: Bool {
        controller.anyControllerConnected
    }

    var controllerName: String {
        if controller.hidConnected {
            return controller.hidModel.displayName
        }
        if let info = controller.desktop.controllerInfo {
            return info.kind == .other
                ? L10n.t(en: "Controller", de: "Controller", fr: "Manette")
                : info.kind.rawValue
        }
        return L10n.t(en: "No Controller", de: "Kein Controller", fr: "Aucune manette")
    }

    private var transportLabel: String {
        if controller.hidConnected {
            switch controller.hidTransport {
            case .usb: return "USB"
            case .bluetooth: return "Bluetooth"
            case .unknown: return L10n.t(en: "Connected", de: "Verbunden", fr: "Connectée")
            }
        }
        return L10n.t(en: "Connected", de: "Verbunden", fr: "Connectée")
    }

    private var batteryPercent: Int? {
        if controller.hidConnected && controller.menuBarBatteryPercent > 0 {
            return controller.menuBarBatteryPercent
        }
        if let pct = controller.desktop.controllerInfo?.batteryPercent, pct > 0 {
            return pct
        }
        return nil
    }

    private var isCharging: Bool {
        controller.hidConnected
            ? controller.hidIsCharging
            : (controller.desktop.controllerInfo?.isCharging ?? false)
    }

    var accessibilitySummary: String {
        if !connected {
            return L10n.t(
                en: "No controller connected",
                de: "Kein Controller verbunden",
                fr: "Aucune manette connectée"
            )
        }
        var parts = [controllerName, transportLabel]
        if let pct = batteryPercent {
            parts.append(
                isCharging
                    ? L10n.t(en: "Battery \(pct) percent, charging", de: "Akku \(pct) Prozent, lädt", fr: "Batterie \(pct) pour cent, en charge")
                    : L10n.t(en: "Battery \(pct) percent", de: "Akku \(pct) Prozent", fr: "Batterie \(pct) pour cent")
            )
        }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle()
                        .fill(connected ? AnyShapeStyle(PS.heroGradient) : AnyShapeStyle(Color.secondary.opacity(0.22)))
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: avatarSize * 0.42, weight: .semibold))
                        .foregroundStyle(connected ? .white : .secondary)
                }
                .frame(width: avatarSize, height: avatarSize)

                Circle()
                    .fill(connected ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                    .overlay(
                        Circle()
                            .strokeBorder(colorScheme == .dark ? Color(white: 0.14) : Color(nsColor: .windowBackgroundColor), lineWidth: 1.5)
                    )
                    .offset(x: 1, y: 1)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(controllerName)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if connected {
                    HStack(spacing: 4) {
                        Text(transportLabel)
                        if let pct = batteryPercent {
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Image(systemName: PS.batterySymbol(percent: pct, isCharging: isCharging))
                                .font(.caption2)
                                .foregroundStyle(PS.batteryTint(percent: pct, isCharging: isCharging))
                            Text("\(pct)%")
                                .monospacedDigit()
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                } else {
                    Text(L10n.t(en: "Not Connected", de: "Nicht verbunden", fr: "Non connectée"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
    }
}
