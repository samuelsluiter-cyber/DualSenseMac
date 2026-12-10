import Foundation
import AppKit
import CoreGraphics
import Darwin
import DualSenseMacCore

/// Detects the active macOS application, window title, running Wine / Whisky / CrossOver Windows `.exe` games,
/// their PIDs (for process-targeted Audio-to-Haptics!), and installed Whisky bottles.
public final class WineGameDetector: @unchecked Sendable {

    public struct WineProcessInfo: Identifiable, Equatable, Sendable {
        public var id: pid_t { pid }
        public let pid: pid_t
        public let exeName: String
        public let fullCommand: String
    }

    public struct WhiskyBottleInfo: Identifiable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let path: URL
        public let dsxPortFilePath: URL
        public let hasDSXPortFile: Bool
    }

    public struct DetectionSnapshot: Equatable, Sendable {
        public var frontmostAppName: String = ""
        public var frontmostBundleID: String = ""
        public var frontmostPID: pid_t = 0
        public var frontmostWindowTitle: String = ""
        public var isFrontmostWine: Bool = false
        public var activeWineProcesses: [WineProcessInfo] = []
        public var whiskyBottles: [WhiskyBottleInfo] = []

        public var primaryDisplayTarget: String {
            if isFrontmostWine, let primaryExe = activeWineProcesses.first?.exeName {
                return "\(primaryExe) (Wine)"
            }
            if !frontmostWindowTitle.isEmpty && isFrontmostWine {
                return "\(frontmostWindowTitle) (Wine)"
            }
            return frontmostAppName.isEmpty
                ? L10n.t(en: "Desktop", de: "Desktop", fr: "Bureau")
                : frontmostAppName
        }

        public var wineExecutableNames: [String] {
            activeWineProcesses.map(\.exeName)
        }

        public var audioTargetPIDs: [pid_t] {
            if !activeWineProcesses.isEmpty && isFrontmostWine {
                return activeWineProcesses.map(\.pid)
            }
            if frontmostPID > 0 {
                return [frontmostPID]
            }
            return []
        }

        public var wineOnlyPIDs: [pid_t] {
            activeWineProcesses.map(\.pid)
        }
    }

    private static let ignoredWineSystemExes: Set<String> = [
        "services.exe", "winedevice.exe", "plugplay.exe", "svchost.exe",
        "rpcss.exe", "explorer.exe", "conhost.exe", "tabtip.exe",
        "start.exe", "wineboot.exe", "winemenubuilder.exe", "rundll32.exe",
        "cmd.exe", "steamwebhelper.exe", "steamservice.exe", "gameoverlayui.exe",
        "crashhandler.exe", "crashhandler64.exe", "eosoverlayrenderer-win64-shipping.exe",
        "epicwebhelper.exe", "upc.exe", "battle.net.exe"
    ]

    private let scanQueue = DispatchQueue(label: "de.dualsensemac.winedetector", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var currentIntervalSeconds: Double = 0
    private var activeMonitoring = false
    private var needsWindowTitle = false
    private var workspaceObserver: NSObjectProtocol?
    private var lastSnapshot = DetectionSnapshot()
    private var cachedBottles: [WhiskyBottleInfo] = []
    private var hasScannedBottles = false
    private var lastBottleScan: TimeInterval = 0

    public var onSnapshotChange: (@Sendable (DetectionSnapshot) -> Void)?

    public init() {}

    deinit {
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        timer?.cancel()
    }

    public func start() {
        scanQueue.async { [weak self] in
            guard let self else { return }
            self.installWorkspaceObserverLocked()
            self.scheduleTimerLocked(intervalSeconds: self.desiredIntervalLocked(wineActive: false), immediate: true)
        }
    }

    public func stop() {
        scanQueue.sync {
            timer?.cancel()
            timer = nil
            currentIntervalSeconds = 0
            if let observer = workspaceObserver {
                NSWorkspace.shared.notificationCenter.removeObserver(observer)
                workspaceObserver = nil
            }
        }
    }

    /// Tunes background polling: fast when Wine is active, moderate when a controller is connected, slow when idle.
    public func setMonitoringMode(controllerConnected: Bool, needsWindowTitle: Bool) {
        scanQueue.async { [weak self] in
            guard let self else { return }
            self.activeMonitoring = controllerConnected
            self.needsWindowTitle = needsWindowTitle
            guard self.timer != nil else { return }
            let wineActive = self.lastSnapshot.isFrontmostWine || !self.lastSnapshot.activeWineProcesses.isEmpty
            self.scheduleTimerLocked(intervalSeconds: self.desiredIntervalLocked(wineActive: wineActive), immediate: false)
        }
    }

    public func forceRefresh() {
        scanQueue.async { [weak self] in
            self?.hasScannedBottles = false
            self?.lastBottleScan = 0
            self?.scanOnce(forceEmit: true, includeWindowTitle: true)
        }
    }

    private func installWorkspaceObserverLocked() {
        guard workspaceObserver == nil else { return }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.scanQueue.async { [weak self] in
                self?.scanOnce(includeWindowTitle: true)
            }
        }
    }

    private func desiredIntervalLocked(wineActive: Bool) -> Double {
        if wineActive { return 2.0 }
        return activeMonitoring ? 5.0 : 15.0
    }

    private func scheduleTimerLocked(intervalSeconds: Double, immediate: Bool) {
        if !immediate && timer != nil && abs(currentIntervalSeconds - intervalSeconds) < 0.01 {
            return
        }
        timer?.cancel()
        currentIntervalSeconds = intervalSeconds
        let t = DispatchSource.makeTimerSource(queue: scanQueue)
        let leeway = DispatchTimeInterval.milliseconds(Int((intervalSeconds * 200).rounded()))
        t.schedule(
            deadline: immediate ? .now() : .now() + intervalSeconds,
            repeating: intervalSeconds,
            leeway: leeway
        )
        t.setEventHandler { [weak self] in
            self?.scanOnce()
        }
        t.resume()
        timer = t
    }

    /// Writes `drive_c/Temp/DualSenseX/DualSenseX_PortNumber.txt` inside a Whisky bottle
    /// so NexusMods DSX plugins running in Wine automatically discover DualSenseMac's UDP port!
    @discardableResult
    public func installDSXPortFile(in bottle: WhiskyBottleInfo, port: UInt16) throws -> URL {
        let dir = bottle.dsxPortFilePath.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "\(port)".write(to: bottle.dsxPortFilePath, atomically: true, encoding: .utf8)
        forceRefresh()
        return bottle.dsxPortFilePath
    }

    private func scanOnce(forceEmit: Bool = false, includeWindowTitle: Bool = false) {
        let front = NSWorkspace.shared.frontmostApplication
        let appName = front?.localizedName ?? ""
        let bundleID = front?.bundleIdentifier ?? ""
        let pid = front?.processIdentifier ?? 0
        let execName = front?.executableURL?.lastPathComponent.lowercased() ?? ""

        let isWine = execName.contains("wine")
            || appName.lowercased().contains("wine")
            || appName.lowercased().contains("whisky")
            || appName.lowercased().contains("crossover")
            || bundleID.lowercased().contains("wine")
            || bundleID.lowercased().contains("whisky")
            || bundleID.lowercased().contains("crossover")
            || bundleID.lowercased().contains("kegworks")
            || bundleID.lowercased().contains("wineskin")

        let shouldReadWindowTitle = isWine || needsWindowTitle || (includeWindowTitle && pid != lastSnapshot.frontmostPID)
        let windowTitle: String
        if shouldReadWindowTitle {
            windowTitle = fetchFrontmostWindowTitle(for: pid)
        } else if pid == lastSnapshot.frontmostPID {
            windowTitle = lastSnapshot.frontmostWindowTitle
        } else {
            windowTitle = ""
        }

        let wineProcs = scanRunningWineExecutables()

        let now = CFAbsoluteTimeGetCurrent()
        if !hasScannedBottles || now - lastBottleScan > 60.0 {
            cachedBottles = scanWhiskyBottles()
            hasScannedBottles = true
            lastBottleScan = now
        }

        let isFrontmostWine = isWine || (!wineProcs.isEmpty && appName.lowercased().contains("windows"))
        let snapshot = DetectionSnapshot(
            frontmostAppName: appName,
            frontmostBundleID: bundleID,
            frontmostPID: pid,
            frontmostWindowTitle: windowTitle,
            isFrontmostWine: isFrontmostWine,
            activeWineProcesses: wineProcs,
            whiskyBottles: cachedBottles
        )

        let wineActive = isFrontmostWine || !wineProcs.isEmpty
        if timer != nil {
            scheduleTimerLocked(intervalSeconds: desiredIntervalLocked(wineActive: wineActive), immediate: false)
        }

        if forceEmit || snapshot != lastSnapshot {
            lastSnapshot = snapshot
            onSnapshotChange?(snapshot)
        }
    }

    private func fetchFrontmostWindowTitle(for pid: pid_t) -> String {
        guard pid > 0,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return ""
        }
        for info in list {
            if let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
               ownerPID == pid,
               let layer = info[kCGWindowLayer as String] as? Int,
               layer == 0,
               let title = info[kCGWindowName as String] as? String,
               !title.isEmpty {
                return title
            }
        }
        return ""
    }

    /// Scans running user processes in-process via `proc_listallpids` + `sysctl(KERN_PROCARGS2)` (zero `/bin/ps` forks).
    private func scanRunningWineExecutables() -> [WineProcessInfo] {
        let initialBytes = proc_listallpids(nil, 0)
        guard initialBytes > 0 else { return [] }
        let capacity = Int(initialBytes) / MemoryLayout<pid_t>.size + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let filledBytes = pids.withUnsafeMutableBytes { raw -> Int32 in
            guard let base = raw.baseAddress else { return 0 }
            return proc_listallpids(base, Int32(raw.count))
        }
        guard filledBytes > 0 else { return [] }
        let count = min(capacity, Int(filledBytes) / MemoryLayout<pid_t>.size)

        let selfPID = getpid()
        var results: [WineProcessInfo] = []
        for idx in 0..<count {
            let pid = pids[idx]
            guard pid > 1, pid != selfPID else { continue }
            guard let args = VoiceInputService.readCommandLineArguments(for: pid), !args.isEmpty else { continue }
            let cmd = args.joined(separator: " ")
            let lowerCmd = cmd.lowercased()
            guard lowerCmd.contains(".exe") else { continue }

            if let exeName = extractExeName(from: cmd) {
                let lowerExe = exeName.lowercased()
                guard !Self.ignoredWineSystemExes.contains(lowerExe) else { continue }
                results.append(WineProcessInfo(pid: pid, exeName: exeName, fullCommand: cmd))
            }
        }

        // Prioritize non-launcher game executables over steam.exe
        results.sort { lhs, rhs in
            let lSteam = lhs.exeName.lowercased() == "steam.exe"
            let rSteam = rhs.exeName.lowercased() == "steam.exe"
            if lSteam != rSteam { return !lSteam }
            return lhs.pid > rhs.pid
        }
        return results
    }

    private func extractExeName(from command: String) -> String? {
        // Match something ending in .exe (handles both C:\path\game.exe and /path/game.exe)
        let tokens = command.split(whereSeparator: { $0.isWhitespace })
        for token in tokens {
            let str = String(token).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if str.lowercased().hasSuffix(".exe") {
                let normalized = str.replacingOccurrences(of: "\\", with: "/")
                return URL(fileURLWithPath: normalized).lastPathComponent
            }
        }
        // Handle paths with spaces containing .exe
        if let range = command.range(of: ".exe", options: .caseInsensitive) {
            let prefix = String(command[..<range.upperBound])
            let normalized = prefix.replacingOccurrences(of: "\\", with: "/")
            let lastComp = URL(fileURLWithPath: normalized).lastPathComponent
            if lastComp.lowercased().hasSuffix(".exe") {
                return lastComp
            }
        }
        return nil
    }

    private func scanWhiskyBottles() -> [WhiskyBottleInfo] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let whiskyRoots = [
            home.appendingPathComponent("Library/Containers/com.isaacmarovitz.Whisky/Bottles"),
            home.appendingPathComponent("Library/Application Support/CrossOver/Bottles")
        ]

        var bottles: [WhiskyBottleInfo] = []
        for root in whiskyRoots {
            guard let children = try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for dir in children {
                let driveC = dir.appendingPathComponent("drive_c")
                guard FileManager.default.fileExists(atPath: driveC.path) else { continue }

                var displayName = dir.lastPathComponent
                let metadataPlist = dir.appendingPathComponent("Metadata.plist")
                if let plistData = try? Data(contentsOf: metadataPlist),
                   let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
                   let info = plist["info"] as? [String: Any],
                   let name = info["name"] as? String, !name.isEmpty {
                    displayName = name
                }

                let portFile = driveC.appendingPathComponent("Temp/DualSenseX/DualSenseX_PortNumber.txt")
                bottles.append(WhiskyBottleInfo(
                    id: dir.path,
                    name: displayName,
                    path: dir,
                    dsxPortFilePath: portFile,
                    hasDSXPortFile: FileManager.default.fileExists(atPath: portFile.path)
                ))
            }
        }
        return bottles
    }
}
