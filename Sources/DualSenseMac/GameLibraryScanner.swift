import Foundation
import AppKit
import DualSenseMacCore

/// Finds installed games (macOS "Games" category apps, Steam games, launchers) for the Spiele-Hub
/// and answers "is this app a game?" for the automatic game mode.
@MainActor
final class GameLibraryScanner {
    struct GameEntry: Identifiable, Equatable {
        var id: String { path }
        let name: String
        let path: String
        let source: String
    }

    private var categoryCache: [String: Bool] = [:]

    static let launcherBundleIDs: Set<String> = [
        "com.valvesoftware.steam",
        "com.heroicgameslauncher.hgl",
        "com.epicgames.EpicGamesLauncher",
        "com.isaacmarovitz.Whisky",
        "com.codeweavers.CrossOver",
        "com.blizzard.bnetlauncher",
        "com.gog.galaxy",
        "com.apple.games"
    ]

    /// Bundle IDs of apps that are clearly games without declaring the category (and emulators).
    static let knownGameBundleIDs: Set<String> = [
        "org.openemu.OpenEmu",
        "com.libretro.RetroArch",
        "net.pcsx2.pcsx2",
        "org.ppsspp.ppsspp",
        "org.dolphin-emu.dolphin",
        "com.utmapp.UTM.games"
    ]

    func isGame(bundleURL: URL?, bundleID: String?) -> Bool {
        if let bundleID, Self.knownGameBundleIDs.contains(bundleID) { return true }
        guard let url = bundleURL else { return false }
        if let cached = categoryCache[url.path] { return cached }
        var result = false
        if let bundle = Bundle(url: url),
           let category = bundle.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String {
            result = category.hasPrefix("public.app-category.") && category.contains("games")
        }
        // Steam games live in steamapps/common – always games.
        if url.path.contains("/steamapps/common/") { result = true }
        categoryCache[url.path] = result
        return result
    }

    func scan() async -> [GameEntry] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let applicationsLabel = L10n.t(en: "Applications", de: "Programme", fr: "Applications")
        let launcherLabel = L10n.t(en: "Launcher", de: "Launcher", fr: "Lanceur")
        let roots: [(URL, String)] = [
            (URL(fileURLWithPath: "/Applications"), applicationsLabel),
            (home.appendingPathComponent("Applications"), applicationsLabel),
            (URL(fileURLWithPath: "/System/Applications"), "macOS")
        ]
        let steamCommon = home.appendingPathComponent("Library/Application Support/Steam/steamapps/common")

        // File system work off the main actor.
        let found: [(String, String, String, String?)] = await Task.detached(priority: .utility) {
            var out: [(String, String, String, String?)] = []
            let fm = FileManager.default
            func apps(in dir: URL, depth: Int) -> [URL] {
                guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
                var result: [URL] = []
                for item in items {
                    if item.pathExtension == "app" {
                        result.append(item)
                    } else if depth > 0 {
                        var isDir: ObjCBool = false
                        if fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue {
                            result += apps(in: item, depth: depth - 1)
                        }
                    }
                }
                return result
            }
            for (root, label) in roots {
                for app in apps(in: root, depth: 1) {
                    let bundle = Bundle(url: app)
                    let category = bundle?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String ?? ""
                    let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                        ?? app.deletingPathExtension().lastPathComponent
                    out.append((name, app.path, category.contains("games") ? label : "", bundle?.bundleIdentifier))
                }
            }
            for app in apps(in: steamCommon, depth: 2) {
                out.append((app.deletingPathExtension().lastPathComponent, app.path, "Steam", nil))
            }
            return out
        }.value

        var entries: [GameEntry] = []
        var seen = Set<String>()
        for (name, path, source, bundleID) in found {
            let isLauncher = bundleID.map { Self.launcherBundleIDs.contains($0) || Self.knownGameBundleIDs.contains($0) } ?? false
            guard !source.isEmpty || isLauncher else { continue }
            guard seen.insert(path).inserted else { continue }
            entries.append(GameEntry(name: name, path: path, source: isLauncher && source.isEmpty ? launcherLabel : source))
        }
        return entries.sorted { lhs, rhs in
            if (lhs.source == launcherLabel) != (rhs.source == launcherLabel) { return lhs.source == launcherLabel }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}
