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
        case .voice: return .orange
        case .macros: return .purple
        case .triggersLight: return .cyan
        case .hapticsAudio: return .pink
        case .gameMode: return .green
        case .wineMods: return .teal
        case .general: return .gray
        }
    }
}

// MARK: - Sidebar Icon Tile (macOS System Settings Style)

struct IconTile: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 20
    var cornerRadius: CGFloat = 5

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(color.gradient)
            Image(systemName: systemName)
                .font(.system(size: size * 0.56, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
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
        case .cross: return "Kreuz"
        case .circle: return "Kreis"
        case .square: return "Quadrat"
        case .triangle: return "Dreieck"
        case .dpadUp: return "Steuerkreuz ↑"
        case .dpadDown: return "Steuerkreuz ↓"
        case .dpadLeft: return "Steuerkreuz ←"
        case .dpadRight: return "Steuerkreuz →"
        case .l3: return "Stick links"
        case .r3: return "Stick rechts"
        case .options: return "Options"
        case .create: return "Create / Share"
        case .ps: return "PS-Taste"
        case .touchpadClick: return "Touchpad-Klick"
        case .mute: return "Mikrofon-Taste"
        case .l1, .r1, .l2, .r2: return nil
        }
    }
}

// MARK: - Settings Page Container

struct SettingsPage<HeaderAccessory: View, Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var maxWidth: CGFloat = 720
    @ViewBuilder var headerAccessory: () -> HeaderAccessory
    @ViewBuilder var content: () -> Content

    init(
        title: String,
        subtitle: String? = nil,
        maxWidth: CGFloat = 720,
        @ViewBuilder headerAccessory: @escaping () -> HeaderAccessory,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.maxWidth = maxWidth
        self.headerAccessory = headerAccessory
        self.content = content
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.title2.weight(.semibold))
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    headerAccessory()
                }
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
        title: String,
        subtitle: String? = nil,
        maxWidth: CGFloat = 720,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(title: title, subtitle: subtitle, maxWidth: maxWidth, headerAccessory: { EmptyView() }, content: content)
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
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
        .accessibilityLabel(percent.map { "Akku \($0) Prozent\(isCharging ? ", lädt" : "")" } ?? "Akku unbekannt")
    }
}

// MARK: - Compact Status Pill

struct StatusPill: View {
    let text: String
    var systemImage: String? = nil
    var tint: Color = PS.blue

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
        .foregroundStyle(tint)
        .background(tint.opacity(0.16), in: Capsule())
    }
}
