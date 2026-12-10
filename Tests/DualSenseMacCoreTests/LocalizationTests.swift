import Foundation
import Testing
@testable import DualSenseMacCore

@Suite("Localization (EN / DE / FR)")
struct LocalizationTests {

    @Test("System language resolution picks EN, DE, FR and falls back to EN")
    func systemLanguageResolution() {
        #expect(ResolvedLanguage.from(preferredLanguages: ["de-DE", "en-US"]) == .de)
        #expect(ResolvedLanguage.from(preferredLanguages: ["fr-FR", "en-US"]) == .fr)
        #expect(ResolvedLanguage.from(preferredLanguages: ["fr_CA"]) == .fr)
        #expect(ResolvedLanguage.from(preferredLanguages: ["en-GB", "de-DE"]) == .en)
        #expect(ResolvedLanguage.from(preferredLanguages: ["ja-JP", "es-ES"]) == .en)
        #expect(ResolvedLanguage.from(preferredLanguages: ["es-ES", "fr-CH"]) == .fr)
        #expect(ResolvedLanguage.from(preferredLanguages: []) == .en)
    }

    @Test("Navigation routes, actions, buttons, haptics, triggers and profiles localize in EN, DE, and FR")
    func coreModelsLocalized() {
        L10n.withLanguage(.en) {
            #expect(NavigationRoute.overview.title == "Overview")
            #expect(NavigationRoute.general.title == "General")
            #expect(NavigationRoute.Group.macControl.title == "Mac Control")
            #expect(ControllerButton.cross.displayName == "✕ Cross")
            #expect(DesktopAction.voiceInput.shortLabel == "Voice Input")
            #expect(HapticPattern.lowBattery.displayName == "Low Battery")
            #expect(TriggerEffectMode.weapon.displayName == "Weapon Breakpoint")
            #expect(ControllerProfile.defaultBuiltInProfiles[0].localizedName == "Default (Off)")
            #expect(RadialMenuMath.directionLabels.first == "↑ Top")
        }

        L10n.withLanguage(.de) {
            #expect(NavigationRoute.overview.title == "Übersicht")
            #expect(NavigationRoute.general.title == "Allgemein")
            #expect(NavigationRoute.Group.macControl.title == "Mac-Steuerung")
            #expect(ControllerButton.cross.displayName == "✕ Kreuz")
            #expect(DesktopAction.voiceInput.shortLabel == "Spracheingabe")
            #expect(HapticPattern.lowBattery.displayName == "Akku schwach")
            #expect(TriggerEffectMode.weapon.displayName == "Waffen-Druckpunkt")
            #expect(ControllerProfile.defaultBuiltInProfiles[0].localizedName == "Standard (Aus)")
            #expect(RadialMenuMath.directionLabels.first == "↑ Oben")
        }

        L10n.withLanguage(.fr) {
            #expect(NavigationRoute.overview.title == "Aperçu")
            #expect(NavigationRoute.general.title == "Général")
            #expect(NavigationRoute.Group.macControl.title == "Contrôle Mac")
            #expect(ControllerButton.cross.displayName == "✕ Croix")
            #expect(DesktopAction.voiceInput.shortLabel == "Dictée vocale")
            #expect(HapticPattern.lowBattery.displayName == "Batterie faible")
            #expect(TriggerEffectMode.weapon.displayName == "Point de rupture (Arme)")
            #expect(ControllerProfile.defaultBuiltInProfiles[0].localizedName == "Défaut (Désactivé)")
            #expect(RadialMenuMath.directionLabels.first == "↑ Haut")
        }
    }

    @Test("All core models have non-empty strings in every supported language")
    func nonEmptyTranslationsInAllLanguages() {
        for lang in ResolvedLanguage.allCases {
            L10n.withLanguage(lang) {
                for route in NavigationRoute.allCases {
                    #expect(!route.title.isEmpty)
                    #expect(!route.subtitle.isEmpty)
                }
                for pattern in HapticPattern.allCases {
                    #expect(!pattern.displayName.isEmpty)
                    #expect(!pattern.subtitle.isEmpty)
                }
                for mode in TriggerEffectMode.allCases {
                    #expect(!mode.displayName.isEmpty)
                    #expect(!mode.shortDescription.isEmpty)
                }
                for action in DesktopAction.presets {
                    #expect(!action.displayName.isEmpty)
                    #expect(!action.shortLabel.isEmpty)
                }
                #expect(RadialMenuMath.directionLabels.count == RadialItem.slotCount)
                for label in RadialMenuMath.directionLabels {
                    #expect(!label.isEmpty)
                }
            }
        }
    }

    @Test("VoiceCommandParser understands English, German, and French commands")
    func multilingualVoiceCommands() {
        #expect(VoiceCommandParser.parse("new tab", macros: []) == .action(.newTab))
        #expect(VoiceCommandParser.parse("nouvel onglet", macros: []) == .action(.newTab))
        #expect(VoiceCommandParser.parse("neuer Tab", macros: []) == .action(.newTab))

        #expect(VoiceCommandParser.parse("open Spotify", macros: []) == .open("spotify"))
        #expect(VoiceCommandParser.parse("ouvre Spotify", macros: []) == .open("spotify"))
        #expect(VoiceCommandParser.parse("search for weather", macros: []) == .webSearch("weather"))
        #expect(VoiceCommandParser.parse("cherche météo", macros: []) == .webSearch("météo"))

        #expect(VoiceCommandParser.websiteURL(for: "example dot com")?.absoluteString == "https://example.com")
        #expect(VoiceCommandParser.websiteURL(for: "exemple point fr")?.absoluteString == "https://exemple.fr")
    }

    @Test("CheatSheetPresentation adapts to active language")
    func localizedCheatSheet() {
        let settings = DesktopControlSettings()
        L10n.withLanguage(.en) {
            let sheet = CheatSheetPresentation.build(settings: settings, frontmostBundleID: nil)
            #expect(sheet.title == "Controller Button Map")
            #expect(sheet.profileBadge == "Profile: Global")
            #expect(sheet.sticksSummary == "Left: Mouse · Right: Scroll")
        }
        L10n.withLanguage(.fr) {
            let sheet = CheatSheetPresentation.build(settings: settings, frontmostBundleID: nil)
            #expect(sheet.title == "Attribution des touches")
            #expect(sheet.profileBadge == "Profil : Global")
            #expect(sheet.sticksSummary == "Gauche : Souris · Droite : Défiler")
        }
    }
}
