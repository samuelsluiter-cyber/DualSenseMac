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
}
