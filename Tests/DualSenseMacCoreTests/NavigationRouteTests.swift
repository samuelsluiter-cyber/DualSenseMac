import Testing
@testable import DualSenseMacCore

@Suite("Sidebar-Navigation & AppStorage-Auflösung")
struct NavigationRouteTests {

    @Test("Gültige gespeicherte Werte lösen auf die jeweilige Route auf")
    func resolvesAllValidRoutes() {
        for route in NavigationRoute.allCases {
            #expect(NavigationRoute.resolve(route.rawValue) == route)
        }
    }

    @Test("Ungültige oder leere AppStorage-Werte fallen auf Übersicht zurück")
    func invalidRawValueFallsBackToOverview() {
        #expect(NavigationRoute.resolve("") == .overview)
        #expect(NavigationRoute.resolve("macControl") == .overview)
        #expect(NavigationRoute.resolve("nonexistent_page") == .overview)
    }

    @Test("Alle Gruppen decken jede Route genau einmal ab und Titel/Symbole sind gefüllt")
    func groupsCoverAllRoutesUniquely() {
        let groupedRoutes = NavigationRoute.Group.allCases.flatMap(\.routes)
        #expect(groupedRoutes.count == NavigationRoute.allCases.count)
        #expect(Set(groupedRoutes) == Set(NavigationRoute.allCases))

        for group in NavigationRoute.Group.allCases {
            for route in group.routes {
                #expect(route.group == group)
                #expect(!route.title.isEmpty)
                #expect(!route.subtitle.isEmpty)
                #expect(!route.symbolName.isEmpty)
            }
        }
    }

    @Test("Schnellzugriff-Route sitzt in Mac-Steuerung direkt nach Tastenbelegung und alte RawValues bleiben gültig")
    func quickAccessPlacementAndLegacyRawValues() {
        #expect(NavigationRoute.quickAccess.group == .macControl)
        L10n.withLanguage(.de) {
            #expect(NavigationRoute.quickAccess.title == "Schnellzugriff")
        }
        #expect(NavigationRoute.quickAccess.symbolName == "circle.grid.cross.fill")

        let macRoutes = NavigationRoute.Group.macControl.routes
        let keyMappingIndex = macRoutes.firstIndex(of: .keyMapping)
        let quickAccessIndex = macRoutes.firstIndex(of: .quickAccess)
        #expect(keyMappingIndex != nil)
        #expect(quickAccessIndex == keyMappingIndex.map { $0 + 1 })

        // Bereits gespeicherte Route-Werte aus früheren Versionen bleiben alle auflösbar
        let persistedLegacyValues: [(String, NavigationRoute)] = [
            ("overview", .overview),
            ("mouseScroll", .mouseScroll),
            ("keyMapping", .keyMapping),
            ("voice", .voice),
            ("macros", .macros),
            ("triggersLight", .triggersLight),
            ("hapticsAudio", .hapticsAudio),
            ("gameMode", .gameMode),
            ("wineMods", .wineMods),
            ("general", .general)
        ]
        for (raw, expected) in persistedLegacyValues {
            #expect(NavigationRoute.resolve(raw) == expected)
        }
    }
}
