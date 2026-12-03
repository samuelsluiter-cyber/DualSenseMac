import SwiftUI
import DualSenseMacCore

struct DashboardView: View {
    @Bindable var controller: AppController
    @AppStorage("selectedSidebarRoute") private var storedRouteRawValue: String = NavigationRoute.overview.rawValue
    @State private var focusRadialRequest: Int = 0

    private var selectedRoute: NavigationRoute {
        NavigationRoute.resolve(storedRouteRawValue)
    }

    private var sidebarSelection: Binding<NavigationRoute?> {
        Binding(
            get: { selectedRoute },
            set: { newValue in
                if let newValue {
                    storedRouteRawValue = newValue.rawValue
                }
            }
        )
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 225, ideal: 230, max: 245)
        } detail: {
            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(selectedRoute.title)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        if controller.globalPassthroughPaused {
                            Button {
                                controller.toggleGlobalPassthrough()
                            } label: {
                                Label("Passthrough aktiv", systemImage: "pause.circle.fill")
                            }
                            .tint(.orange)
                            .help("Passthrough beenden und Custom-Trigger fortsetzen")
                        }

                        Button {
                            controller.refreshHardware()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .help("Hardware & Wine-Prozesse neu scannen")
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(PS.blue)
        .frame(minWidth: 900, minHeight: 620)
        .overlay(alignment: .bottom) {
            if let banner = controller.statusBannerMessage {
                Text(banner)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThickMaterial, in: Capsule())
                    .shadow(radius: 6)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            // Normalize invalid persisted values back to .overview
            if NavigationRoute(rawValue: storedRouteRawValue) == nil {
                storedRouteRawValue = NavigationRoute.overview.rawValue
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            SidebarControllerCard(controller: controller, isSelected: selectedRoute == .overview) {
                storedRouteRawValue = NavigationRoute.overview.rawValue
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 6)

            List(selection: sidebarSelection) {
                ForEach(NavigationRoute.Group.allCases) { group in
                    if let header = group.title {
                        Section(header) {
                            ForEach(group.routes) { route in
                                sidebarRow(for: route)
                            }
                        }
                    } else {
                        Section {
                            ForEach(group.routes) { route in
                                sidebarRow(for: route)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }

    private func sidebarRow(for route: NavigationRoute) -> some View {
        HStack(spacing: 9) {
            IconTile(
                systemName: route.symbolName,
                color: PS.routeColor(for: route),
                size: 20,
                cornerRadius: 5
            )
            Text(route.title)
                .font(.body)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
        .tag(route)
    }

    // MARK: - Detail Pages

    @ViewBuilder
    private var detailView: some View {
        switch selectedRoute {
        case .overview:
            OverviewPageView(controller: controller) { route, focusRadial in
                storedRouteRawValue = route.rawValue
                if focusRadial {
                    focusRadialRequest += 1
                }
            }
        case .mouseScroll:
            MouseScrollPageView(engine: controller.desktop)
        case .keyMapping:
            KeyMappingPageView(engine: controller.desktop, focusRadialRequest: $focusRadialRequest)
        case .voice:
            VoicePageView(engine: controller.desktop)
        case .macros:
            MacrosPageView(engine: controller.desktop)
        case .triggersLight:
            TriggersLightPageView(controller: controller)
        case .hapticsAudio:
            HapticsAudioPageView(controller: controller)
        case .gameMode:
            GameModePageView(controller: controller)
        case .wineMods:
            WineModsPageView(controller: controller)
        case .general:
            GeneralPageView(controller: controller)
        }
    }
}

// MARK: - Sidebar Controller Card (Apple-ID-Card Style)

private struct SidebarControllerCard: View {
    let controller: AppController
    let isSelected: Bool
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    private var connected: Bool {
        controller.anyControllerConnected
    }

    private var controllerName: String {
        if controller.hidConnected {
            return controller.hidModel.rawValue
        }
        if let info = controller.desktop.controllerInfo {
            return info.kind.rawValue
        }
        return "Kein Controller"
    }

    private var transportLabel: String {
        if controller.hidConnected {
            switch controller.hidTransport {
            case .usb: return "USB"
            case .bluetooth: return "Bluetooth"
            case .unknown: return "Verbunden"
            }
        }
        return "Verbunden"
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

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    ZStack {
                        Circle()
                            .fill(connected ? AnyShapeStyle(PS.heroGradient) : AnyShapeStyle(Color.secondary.opacity(0.22)))
                        Image(systemName: "gamecontroller.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(connected ? .white : .secondary)
                    }
                    .frame(width: 38, height: 38)

                    Circle()
                        .fill(connected ? Color.green : Color.orange)
                        .frame(width: 10, height: 10)
                        .overlay(
                            Circle()
                                .strokeBorder(colorScheme == .dark ? Color(white: 0.14) : Color(nsColor: .windowBackgroundColor), lineWidth: 1.5)
                        )
                        .offset(x: 1, y: 1)
                }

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
                        Text("Nicht verbunden")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? PS.blue.opacity(0.45) : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06),
                        lineWidth: isSelected ? 1 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var backgroundColor: Color {
        if isSelected {
            return PS.blue.opacity(colorScheme == .dark ? 0.20 : 0.12)
        }
        if isHovered {
            return Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05)
        }
        return Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.03)
    }
}
