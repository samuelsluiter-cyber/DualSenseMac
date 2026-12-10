import Foundation
@preconcurrency import IOKit
@preconcurrency import IOKit.hid
import DualSenseMacCore

private struct SendableHIDDevice: @unchecked Sendable {
    let raw: IOHIDDevice
}

private struct SendableHIDManager: @unchecked Sendable {
    let raw: IOHIDManager
}

/// Non-exclusive IOKit HID manager for Sony DualSense & DualSense Edge controllers.
/// CRITICAL FOR WINE: Opens HID devices with `kIOHIDOptionsTypeNone` (NEVER `kIOHIDOptionsTypeSeizeDevice`)
/// so Wine / Whisky / SDL2 / macOS games continue reading all buttons, sticks, and triggers seamlessly.
public final class DualSenseHIDManager: @unchecked Sendable {

    public struct DeviceStatus: Equatable, Sendable {
        public var connected: Bool = false
        public var model: ControllerModel = .dualSense
        public var transport: ConnectionTransport = .unknown
        public var productName: String = L10n.t(
            en: "No DualSense connected",
            de: "Kein DualSense verbunden",
            fr: "Aucune DualSense connectée"
        )
        public var telemetry: DualSenseTelemetry = DualSenseTelemetry()
        public var lastWriteError: String? = nil
        public var reportsSentCount: UInt64 = 0
    }

    private let ioQueue = DispatchQueue(label: "de.dualsensemac.hid", qos: .userInteractive)
    private var hidManager: IOHIDManager?
    private var activeDevice: IOHIDDevice?
    private var activeTransport: ConnectionTransport = .unknown
    private var activeModel: ControllerModel = .dualSense
    private var activeProductName: String = "DualSense"
    private var btSequence: UInt8 = 0
    /// Stable heap-allocated buffer for IOKit's async input report callback (never a transient Swift Array pointer).
    private let inputBufferCapacity = 128
    private let inputBuffer: UnsafeMutablePointer<UInt8>

    private var currentState = DualSenseOutputState()
    private var currentWineBehavior: WineBehavior = .keepAlive5Hz
    private var keepAliveTimer: DispatchSourceTimer?
    private var rumbleGeneration: UInt64 = 0
    private var pendingRumbleWorkItems: [DispatchWorkItem] = []
    private var reportsSent: UInt64 = 0
    private var lastError: String?
    private var lastTelemetry = DualSenseTelemetry()
    private var telemetryFilter = DualSenseTelemetryFilter(minAnalogInterval: 0.033)

    public var onStatusChange: (@Sendable (DeviceStatus) -> Void)?

    public init() {
        inputBuffer = .allocate(capacity: inputBufferCapacity)
        inputBuffer.initialize(repeating: 0, count: inputBufferCapacity)
    }

    deinit {
        stop(resetTriggers: false)
        inputBuffer.deinitialize(count: inputBufferCapacity)
        inputBuffer.deallocate()
    }

    public func start() {
        ioQueue.async { [weak self] in
            self?.setupHIDManager()
        }
    }

    public func stop(resetTriggers: Bool) {
        ioQueue.sync {
            keepAliveTimer?.cancel()
            keepAliveTimer = nil
            cancelPendingRumbleLocked()

            if let device = activeDevice {
                if resetTriggers {
                    let resetState = DualSenseOutputState(
                        updateTriggers: true,
                        leftTrigger: .off,
                        rightTrigger: .off,
                        updateLightbar: false,
                        updatePlayerLEDs: false,
                        legacyRumble: nil,
                        releaseRumbleForAudioHaptics: true
                    )
                    sendReportLocked(state: resetState, to: device, transport: activeTransport)
                }
                detachDeviceLocked(device)
                activeDevice = nil
            }
            telemetryFilter.reset()

            if let manager = hidManager {
                IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
                IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
                hidManager = nil
            }
        }
    }

    public func apply(state: DualSenseOutputState, wineBehavior: WineBehavior) {
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.currentState = state
            self.currentWineBehavior = wineBehavior
            self.configureKeepAliveLocked()

            guard wineBehavior != .nativePassthrough else {
                // In native passthrough we only touch LEDs if requested, never triggers or rumble!
                if let device = self.activeDevice, state.updateLightbar || state.updatePlayerLEDs {
                    var ledOnly = state
                    ledOnly.updateTriggers = false
                    ledOnly.legacyRumble = nil
                    ledOnly.releaseRumbleForAudioHaptics = false
                    self.sendReportLocked(state: ledOnly, to: device, transport: self.activeTransport)
                }
                return
            }

            if let device = self.activeDevice {
                self.sendReportLocked(state: state, to: device, transport: self.activeTransport)
            }
        }
    }

    /// Plays a multi-step legacy rumble sequence non-blockingly on `ioQueue`.
    /// Starting a new pattern cancels any currently running pattern; the final packet always
    /// releases legacy rumble so USB audio haptics (channels 3 & 4) remain unblocked.
    public func playRumblePattern(_ steps: [HapticStep]) {
        let timeline = HapticTimelineBuilder.buildHIDTimeline(for: steps)
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.cancelPendingRumbleLocked()
            guard let device = self.activeDevice, !timeline.isEmpty else { return }
            let generation = self.rumbleGeneration

            for (index, event) in timeline.enumerated() {
                let isFinal = index == timeline.count - 1
                if event.offsetMS == 0 {
                    self.sendRumbleEventLocked(event.action, to: device)
                } else {
                    let item = DispatchWorkItem { [weak self] in
                        guard let self, self.rumbleGeneration == generation, let dev = self.activeDevice else { return }
                        self.sendRumbleEventLocked(event.action, to: dev)
                        if isFinal {
                            self.pendingRumbleWorkItems.removeAll()
                        }
                    }
                    self.pendingRumbleWorkItems.append(item)
                    self.ioQueue.asyncAfter(deadline: .now() + .milliseconds(event.offsetMS), execute: item)
                }
            }
        }
    }

    /// Cancels any active rumble pattern and releases legacy rumble so USB audio haptics stay unblocked.
    public func stopRumblePattern() {
        ioQueue.async { [weak self] in
            guard let self else { return }
            let hadPending = !self.pendingRumbleWorkItems.isEmpty
            self.cancelPendingRumbleLocked()
            if hadPending, let device = self.activeDevice {
                self.sendRumbleEventLocked(.releaseForAudioHaptics, to: device)
            }
        }
    }

    /// Briefly pulses legacy rumble (for hardware test button), then cleanly releases for audio haptics.
    public func pulseRumbleTest(left: UInt8 = 180, right: UInt8 = 180, duration: TimeInterval = 0.35) {
        let durationMS = max(1, Int((duration * 1000).rounded()))
        playRumblePattern([HapticStep(left: left, right: right, durationMS: durationMS, pauseMS: 0)])
    }

    /// Sends a graceful rumble release packet so USB audio haptics (channels 3 & 4) are never blocked.
    public func prepareForAudioHaptics() {
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.cancelPendingRumbleLocked()
            guard let device = self.activeDevice else { return }
            var state = self.currentState
            state.legacyRumble = nil
            state.releaseRumbleForAudioHaptics = true
            self.sendReportLocked(state: state, to: device, transport: self.activeTransport)
        }
    }

    private func cancelPendingRumbleLocked() {
        rumbleGeneration &+= 1
        for item in pendingRumbleWorkItems {
            item.cancel()
        }
        pendingRumbleWorkItems.removeAll()
    }

    private func sendRumbleEventLocked(_ action: HapticRumbleEvent.Action, to device: IOHIDDevice) {
        var state = currentState
        state.updateTriggers = false
        state.updateLightbar = false
        state.updatePlayerLEDs = false
        state.updateMicLED = false
        switch action {
        case .rumble(let left, let right):
            state.legacyRumble = (left: left, right: right)
            state.releaseRumbleForAudioHaptics = false
        case .releaseForAudioHaptics:
            state.legacyRumble = nil
            state.releaseRumbleForAudioHaptics = true
        }
        sendReportLocked(state: state, to: device, transport: activeTransport)
    }

    // MARK: - Private IOKit Setup

    private func setupHIDManager() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

        let matches: [[String: Any]] = [
            [
                kIOHIDVendorIDKey as String: DualSenseHardware.vendorID,
                kIOHIDProductIDKey as String: DualSenseHardware.dualSenseProductID
            ],
            [
                kIOHIDVendorIDKey as String: DualSenseHardware.vendorID,
                kIOHIDProductIDKey as String: DualSenseHardware.dualSenseEdgeProductID
            ]
        ]
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)

        let context = Unmanaged.passUnretained(self).toOpaque()

        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            guard let ctx else { return }
            let mgr = Unmanaged<DualSenseHIDManager>.fromOpaque(ctx).takeUnretainedValue()
            mgr.handleDeviceConnected(device)
        }, context)

        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            guard let ctx else { return }
            let mgr = Unmanaged<DualSenseHIDManager>.fromOpaque(ctx).takeUnretainedValue()
            mgr.handleDeviceRemoved(device)
        }, context)

        // Schedule on main run loop for hot-plug callbacks; actual report writes happen on ioQueue
        self.hidManager = manager
        let wrapped = SendableHIDManager(raw: manager)
        DispatchQueue.main.async { [weak self] in
            IOHIDManagerScheduleWithRunLoop(wrapped.raw, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            let openResult = IOHIDManagerOpen(wrapped.raw, IOOptionBits(kIOHIDOptionsTypeNone))
            if openResult != kIOReturnSuccess, let strongSelf = self {
                strongSelf.ioQueue.async {
                    strongSelf.lastError = L10n.t(
                        en: "IOHIDManagerOpen error: 0x\(String(openResult, radix: 16))",
                        de: "IOHIDManagerOpen Fehler: 0x\(String(openResult, radix: 16))",
                        fr: "Erreur IOHIDManagerOpen : 0x\(String(openResult, radix: 16))"
                    )
                    strongSelf.emitStatusLocked()
                }
            }
        }
    }

    private func handleDeviceConnected(_ device: IOHIDDevice) {
        let wrappedDevice = SendableHIDDevice(raw: device)
        ioQueue.async { [weak self] in
            guard let self else { return }
            let device = wrappedDevice.raw

            let productID = (IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int) ?? DualSenseHardware.dualSenseProductID
            let transportStr = (IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String) ?? ""
            let productName = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String) ?? "DualSense Wireless Controller"

            let transport: ConnectionTransport
            if transportStr.localizedCaseInsensitiveContains("USB") {
                transport = .usb
            } else if transportStr.localizedCaseInsensitiveContains("Bluetooth") {
                transport = .bluetooth
            } else {
                transport = .unknown
            }

            // Prefer USB if both USB and BT happen to appear
            if self.activeDevice != nil && self.activeTransport == .usb && transport != .usb {
                return
            }

            // Open non-exclusive so Wine / Steam / macOS games keep full button/stick input!
            let openStatus = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
            if openStatus != kIOReturnSuccess {
                self.lastError = L10n.t(
                    en: "Failed to open controller (code 0x\(String(openStatus, radix: 16))). Check Input Monitoring permissions.",
                    de: "Controller öffnen fehlgeschlagen (Code 0x\(String(openStatus, radix: 16))). Input-Monitoring prüfen.",
                    fr: "Impossible d'ouvrir la manette (code 0x\(String(openStatus, radix: 16))). Vérifiez l'autorisation Surveillance de l'entrée."
                )
                self.emitStatusLocked()
                return
            }

            // Detach any previously active device (e.g. Bluetooth → USB upgrade) so it can't overwrite inputBuffer.
            if let oldDevice = self.activeDevice, !CFEqual(oldDevice, device) {
                self.detachDeviceLocked(oldDevice)
            }

            self.activeDevice = device
            self.activeTransport = transport
            self.activeModel = ControllerModel.from(productID: productID)
            self.activeProductName = productName
            self.lastError = nil
            self.lastTelemetry = DualSenseTelemetry()
            self.telemetryFilter.reset()

            // Register passive input report listener using our stable heap buffer
            let context = Unmanaged.passUnretained(self).toOpaque()
            IOHIDDeviceRegisterInputReportCallback(
                device,
                self.inputBuffer,
                self.inputBufferCapacity,
                { ctx, _, _, _, _, reportPtr, reportLength in
                    guard let ctx, reportLength > 0 else { return }
                    let mgr = Unmanaged<DualSenseHIDManager>.fromOpaque(ctx).takeUnretainedValue()
                    let slice = Array(UnsafeBufferPointer(start: reportPtr, count: reportLength))
                    mgr.handleInputReport(slice)
                },
                context
            )

            self.configureKeepAliveLocked()
            if self.currentWineBehavior != .nativePassthrough {
                self.sendReportLocked(state: self.currentState, to: device, transport: transport)
            }
            self.emitStatusLocked()
        }
    }

    private func detachDeviceLocked(_ device: IOHIDDevice) {
        IOHIDDeviceRegisterInputReportCallback(device, inputBuffer, inputBufferCapacity, nil, nil)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private func handleDeviceRemoved(_ device: IOHIDDevice) {
        let wrappedDevice = SendableHIDDevice(raw: device)
        ioQueue.async { [weak self] in
            guard let self else { return }
            let device = wrappedDevice.raw
            if let active = self.activeDevice, CFEqual(active, device) {
                self.keepAliveTimer?.cancel()
                self.keepAliveTimer = nil
                self.cancelPendingRumbleLocked()
                self.detachDeviceLocked(active)
                self.activeDevice = nil
                self.activeTransport = .unknown
                self.lastTelemetry = DualSenseTelemetry()
                self.telemetryFilter.reset()
                self.emitStatusLocked()
            }
        }
    }

    private func handleInputReport(_ bytes: [UInt8]) {
        let now = CFAbsoluteTimeGetCurrent()
        ioQueue.async { [weak self] in
            guard let self else { return }
            guard let parsed = DualSenseTelemetry.parse(report: bytes, transport: self.activeTransport) else { return }
            // Digital button transitions (PS, mute) always emit immediately; analog/battery updates are throttled to ~30 Hz.
            if self.telemetryFilter.shouldEmit(parsed, now: now) {
                self.lastTelemetry = parsed
                self.emitStatusLocked()
            }
        }
    }

    private func configureKeepAliveLocked() {
        keepAliveTimer?.cancel()
        keepAliveTimer = nil

        guard activeDevice != nil,
              let interval = currentWineBehavior.refreshIntervalSeconds else {
            return
        }

        let timer = DispatchSource.makeTimerSource(queue: ioQueue)
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [weak self] in
            guard let self, let device = self.activeDevice else { return }
            // Keep-Alive only refreshes triggers (not LEDs every tick to save USB bandwidth)
            var tickState = self.currentState
            tickState.updateLightbar = false
            tickState.updatePlayerLEDs = false
            tickState.updateMicLED = false
            tickState.legacyRumble = nil
            tickState.releaseRumbleForAudioHaptics = false
            self.sendReportLocked(state: tickState, to: device, transport: self.activeTransport)
        }
        timer.resume()
        keepAliveTimer = timer
    }

    private func sendReportLocked(state: DualSenseOutputState, to device: IOHIDDevice, transport: ConnectionTransport) {
        let reportBytes: [UInt8]
        let reportID: CFIndex

        if transport == .bluetooth {
            btSequence = (btSequence + 1) & 0x0F
            reportBytes = DualSenseReportBuilder.buildBluetoothReport(state: state, sequence: btSequence)
            reportID = CFIndex(DualSenseHardware.btOutputReportID)
        } else {
            reportBytes = DualSenseReportBuilder.buildUSBReport(state: state)
            reportID = CFIndex(DualSenseHardware.usbOutputReportID)
        }

        let result = reportBytes.withUnsafeBytes { rawPtr -> IOReturn in
            guard let base = rawPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                return kIOReturnBadArgument
            }
            return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, reportID, base, reportBytes.count)
        }

        if result == kIOReturnSuccess {
            reportsSent &+= 1
            if lastError != nil {
                lastError = nil
                emitStatusLocked()
            }
        } else {
            lastError = L10n.t(
                en: "HID write failed (0x\(String(result, radix: 16)))",
                de: "HID-Write fehlgeschlagen (0x\(String(result, radix: 16)))",
                fr: "Échec d'écriture HID (0x\(String(result, radix: 16)))"
            )
            emitStatusLocked()
        }
    }

    private func emitStatusLocked() {
        let status = DeviceStatus(
            connected: activeDevice != nil,
            model: activeModel,
            transport: activeTransport,
            productName: activeDevice != nil
                ? activeProductName
                : L10n.t(
                    en: "No DualSense connected",
                    de: "Kein DualSense verbunden",
                    fr: "Aucune DualSense connectée"
                ),
            telemetry: lastTelemetry,
            lastWriteError: lastError,
            reportsSentCount: reportsSent
        )
        onStatusChange?(status)
    }
}
