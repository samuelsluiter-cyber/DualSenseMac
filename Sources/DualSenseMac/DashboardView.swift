import SwiftUI
import DualSenseMacCore

struct DashboardView: View {
    @Bindable var controller: AppController
    @AppStorage("selectedSidebarRoute") private var storedRouteRawValue: String = NavigationRoute.overview.rawValue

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
                .navigationSplitViewColumnWidth(min: 205, ideal: 225, max: 245)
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
                                Label(
                                    L10n.t(en: "Passthrough Active", de: "Passthrough aktiv", fr: "Passthrough actif"),
                                    systemImage: "pause.circle.fill"
                                )
                            }
                            .tint(.orange)
                            .help(L10n.t(
                                en: "End passthrough and resume custom triggers",
                                de: "Passthrough beenden und Custom-Trigger fortsetzen",
                                fr: "Quitter le passthrough et reprendre les gâchettes personnalisées"
                            ))
                        }

                        Menu {
                            ForEach(AppLanguage.allCases) { lang in
                                Button {
                                    AppLocalization.shared.selection = lang
                                } label: {
                                    if AppLocalization.shared.selection == lang {
                                        Label(lang.displayName, systemImage: "checkmark")
                                    } else {
                                        Text(lang.displayName)
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "globe")
                        }
                        .help(L10n.t(en: "Change language", de: "Sprache ändern", fr: "Changer la langue"))
                        .accessibilityLabel(L10n.t(en: "Language", de: "Sprache", fr: "Langue"))

                        Button {
                            controller.refreshHardware()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .help(L10n.t(
                            en: "Rescan hardware & Wine processes",
                            de: "Hardware & Wine-Prozesse neu scannen",
                            fr: "Réanalyser le matériel et les processus Wine"
                        ))
                        .accessibilityLabel(L10n.t(
                            en: "Rescan hardware",
                            de: "Hardware neu scannen",
                            fr: "Réanalyser le matériel"
                        ))
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(PS.blue)
        .environment(\.navigateToRoute, NavigateToRouteAction { route in
            storedRouteRawValue = route.rawValue
        })
        .frame(minWidth: 740, minHeight: 520)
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
            OverviewPageView(controller: controller)
        case .mouseScroll:
            MouseScrollPageView(engine: controller.desktop)
        case .keyMapping:
            KeyMappingPageView(engine: controller.desktop)
        case .quickAccess:
            QuickAccessPageView(engine: controller.desktop)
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

    var body: some View {
        let summary = ControllerStatusSummaryView(controller: controller, avatarSize: 38)
        Button(action: onTap) {
            summary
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
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.t(
            en: "Overview, \(summary.accessibilitySummary)",
            de: "Übersicht, \(summary.accessibilitySummary)",
            fr: "Aperçu, \(summary.accessibilitySummary)"
        ))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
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
