import Foundation
import GameController
import CoreHaptics
import DualSenseMacCore

/// Snapshot of the full controller state, sampled every frame.
struct GamepadSnapshot: Equatable {
    var pressed: Set<ControllerButton> = []
    var leftStick: (x: Double, y: Double) = (0, 0)
    var rightStick: (x: Double, y: Double) = (0, 0)
    var l2: Double = 0
    var r2: Double = 0
    /// Touchpad fingers in -1 ... 1 (nil = not touching)
    var touch1: (x: Double, y: Double)? = nil
    var touch2: (x: Double, y: Double)? = nil

    static func == (lhs: GamepadSnapshot, rhs: GamepadSnapshot) -> Bool {
        lhs.pressed == rhs.pressed && lhs.l2 == rhs.l2 && lhs.r2 == rhs.r2
            && lhs.leftStick == rhs.leftStick && lhs.rightStick == rhs.rightStick
    }
}

/// Reads DualShock 4 / DualSense (and any MFi / Xbox pad) through Apple's GameController framework –
/// also while DualSenseMac runs in the background.
@MainActor
final class GamepadInputService {
    enum Kind: String {
        case dualSense = "DualSense"
        case dualShock = "DualShock 4"
        case xbox = "Xbox"
        case other = "Controller"

        var displayName: String {
            switch self {
            case .dualSense: return "DualSense"
            case .dualShock: return "DualShock 4"
            case .xbox: return "Xbox"
            case .other: return L10n.t(en: "Controller", de: "Controller", fr: "Manette")
            }
        }
    }

    struct ConnectedInfo: Equatable {
        var name: String = ""
        var kind: Kind = .other
        var batteryPercent: Int? = nil
        var isCharging: Bool = false
    }

    private(set) var controller: GCController?
    private var hapticEngine: CHHapticEngine?
    private var hapticEngineRunning = false
    private var activeHapticPlayer: CHHapticPatternPlayer?
    private let idleWakeGate = IdleWakeGate()
    var onConnectionChange: ((ConnectedInfo?) -> Void)?
    /// Fired once when the engine is in idle-sleep and real controller activity occurs.
    var onIdleWake: (() -> Void)?

    init() {
        GCController.shouldMonitorBackgroundEvents = true
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pickController() }
        }
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pickController() }
        }
        GCController.startWirelessControllerDiscovery {}
        pickController()
    }

    func setIdleWake(armed: Bool, deadzone: Double) {
        idleWakeGate.configure(armed: armed, deadzone: deadzone)
    }

    var info: ConnectedInfo? {
        guard let controller else { return nil }
        var info = ConnectedInfo()
        info.name = controller.vendorName ?? L10n.t(en: "Controller", de: "Controller", fr: "Manette")
        info.kind = Self.kind(of: controller)
        if let battery = controller.battery {
            info.batteryPercent = Int((battery.batteryLevel * 100).rounded())
            info.isCharging = battery.batteryState == .charging
        }
        return info
    }

    private static func kind(of controller: GCController) -> Kind {
        switch controller.extendedGamepad {
        case is GCDualSenseGamepad: return .dualSense
        case is GCDualShockGamepad: return .dualShock
        case is GCXboxGamepad: return .xbox
        default: return .other
        }
    }

    private func pickController() {
        // Prefer PlayStation pads, then any extended gamepad.
        let all = GCController.controllers().filter { $0.extendedGamepad != nil }
        let preferred = all.first { Self.kind(of: $0) == .dualSense }
            ?? all.first { Self.kind(of: $0) == .dualShock }
            ?? all.first
        if preferred !== controller {
            controller?.extendedGamepad?.valueChangedHandler = nil
            controller = preferred
            try? activeHapticPlayer?.stop(atTime: CHHapticTimeImmediate)
            activeHapticPlayer = nil
            hapticEngine?.stop()
            hapticEngine = nil
            hapticEngineRunning = false
            if let pad = preferred?.extendedGamepad {
                // Keep the PS button for us instead of opening the system game overlay where macOS allows it.
                pad.buttonHome?.preferredSystemGestureState = .disabled
                pad.buttonOptions?.preferredSystemGestureState = .disabled
                pad.buttonMenu.preferredSystemGestureState = .disabled
                pad.valueChangedHandler = Self.makeWakeHandler(gate: idleWakeGate, service: self)
            }
        }
        onConnectionChange?(info)
    }

    /// Built outside `@MainActor` so `valueChangedHandler` never inherits MainActor isolation on non-main queues.
    nonisolated private static func makeWakeHandler(
        gate: IdleWakeGate,
        service: GamepadInputService
    ) -> GCExtendedGamepadValueChangedHandler {
        { [weak service] gamepad, element in
            guard let deadzone = gate.armedDeadzoneIfEnabled() else { return }
            let active: Bool
            if let button = element as? GCControllerButtonInput {
                active = button.isPressed || button.value > 0.05
            } else if let dpad = element as? GCControllerDirectionPad {
                let x = Double(dpad.xAxis.value)
                let y = Double(dpad.yAxis.value)
                let isTouchpad: Bool
                if let ds = gamepad as? GCDualSenseGamepad {
                    isTouchpad = (dpad === ds.touchpadPrimary || dpad === ds.touchpadSecondary)
                } else if let ds4 = gamepad as? GCDualShockGamepad {
                    isTouchpad = (dpad === ds4.touchpadPrimary || dpad === ds4.touchpadSecondary)
                } else {
                    isTouchpad = false
                }
                if isTouchpad {
                    active = x != 0 || y != 0
                } else {
                    let threshold = max(0.05, deadzone * 0.75)
                    active = (x * x + y * y) > (threshold * threshold)
                }
            } else {
                active = true
            }
            guard active, gate.consumeIfArmed() else { return }
            Task { @MainActor in
                service?.onIdleWake?()
            }
        }
    }

    // MARK: Sampling

    func snapshot() -> GamepadSnapshot? {
        guard let pad = controller?.extendedGamepad else { return nil }
        var s = GamepadSnapshot()
        func mark(_ button: ControllerButton, _ element: GCControllerButtonInput?) {
            if element?.isPressed == true { s.pressed.insert(button) }
        }
        mark(.cross, pad.buttonA)
        mark(.circle, pad.buttonB)
        mark(.square, pad.buttonX)
        mark(.triangle, pad.buttonY)
        mark(.l1, pad.leftShoulder)
        mark(.r1, pad.rightShoulder)
        mark(.dpadUp, pad.dpad.up)
        mark(.dpadDown, pad.dpad.down)
        mark(.dpadLeft, pad.dpad.left)
        mark(.dpadRight, pad.dpad.right)
        mark(.l3, pad.leftThumbstickButton)
        mark(.r3, pad.rightThumbstickButton)
        mark(.options, pad.buttonMenu)
        mark(.create, pad.buttonOptions)
        mark(.ps, pad.buttonHome)

        s.l2 = Double(pad.leftTrigger.value)
        s.r2 = Double(pad.rightTrigger.value)
        if s.l2 > 0.35 { s.pressed.insert(.l2) }
        if s.r2 > 0.35 { s.pressed.insert(.r2) }

        s.leftStick = (Double(pad.leftThumbstick.xAxis.value), Double(pad.leftThumbstick.yAxis.value))
        s.rightStick = (Double(pad.rightThumbstick.xAxis.value), Double(pad.rightThumbstick.yAxis.value))

        var primary: GCControllerDirectionPad?
        var secondary: GCControllerDirectionPad?
        if let ds = pad as? GCDualSenseGamepad {
            primary = ds.touchpadPrimary
            secondary = ds.touchpadSecondary
            mark(.touchpadClick, ds.touchpadButton)
        } else if let ds4 = pad as? GCDualShockGamepad {
            primary = ds4.touchpadPrimary
            secondary = ds4.touchpadSecondary
            mark(.touchpadClick, ds4.touchpadButton)
        }
        if let p = primary, p.xAxis.value != 0 || p.yAxis.value != 0 {
            s.touch1 = (Double(p.xAxis.value), Double(p.yAxis.value))
        }
        if let p = secondary, p.xAxis.value != 0 || p.yAxis.value != 0 {
            s.touch2 = (Double(p.xAxis.value), Double(p.yAxis.value))
        }
        return s
    }

    // MARK: Light & haptics via GameController (used for DualShock 4 / non-HID pads)

    func setLightColor(_ color: DualSenseMacCore.RGBColor) {
        guard let light = controller?.light else { return }
        light.color = GCColor(red: Float(color.red) / 255, green: Float(color.green) / 255, blue: Float(color.blue) / 255)
    }

    func playHapticTick(intensity: Float = 0.6, duration: TimeInterval = 0.035) {
        let clamped = UInt8(min(255, max(0, Int((intensity * 255).rounded()))))
        let ms = max(1, Int((duration * 1000).rounded()))
        playHapticSteps([HapticStep(left: clamped / 2, right: clamped, durationMS: ms, pauseMS: 0)])
    }

    /// Plays a multi-step haptic pattern via CoreHaptics (for DualShock 4 / non-HID controllers).
    /// Immediately cancels any previously playing pattern.
    func playHapticSteps(_ steps: [HapticStep]) {
        stopHaptics()
        guard !steps.isEmpty, let engine = ensureHapticEngine() else { return }

        var events: [CHHapticEvent] = []
        events.reserveCapacity(steps.count)
        var offset: TimeInterval = 0

        for step in steps {
            let duration = TimeInterval(max(0, step.durationMS)) / 1000.0
            let pause = TimeInterval(max(0, step.pauseMS)) / 1000.0
            if duration > 0 && (step.left > 0 || step.right > 0) {
                let leftNorm = Float(step.left) / 255.0
                let rightNorm = Float(step.right) / 255.0
                let intensity = min(1.0, max(leftNorm, rightNorm))
                let sum = leftNorm + rightNorm
                let sharpness: Float = sum > 0 ? min(1.0, max(0.1, rightNorm / sum)) : 0.5
                events.append(
                    CHHapticEvent(
                        eventType: .hapticContinuous,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
                        ],
                        relativeTime: offset,
                        duration: duration
                    )
                )
            }
            offset += duration + pause
        }

        guard !events.isEmpty else { return }
        if let pattern = try? CHHapticPattern(events: events, parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            activeHapticPlayer = player
            try? player.start(atTime: CHHapticTimeImmediate)
        }
    }

    func stopHaptics() {
        try? activeHapticPlayer?.stop(atTime: CHHapticTimeImmediate)
        activeHapticPlayer = nil
    }

    private func ensureHapticEngine() -> CHHapticEngine? {
        guard let controller, let haptics = controller.haptics else { return nil }
        if hapticEngine == nil {
            let engine = haptics.createEngine(withLocality: .default)
            engine?.stoppedHandler = Self.makeHapticStoppedHandler(service: self)
            engine?.resetHandler = Self.makeHapticResetHandler(service: self)
            hapticEngine = engine
            hapticEngineRunning = false
        }
        guard let engine = hapticEngine else { return nil }
        if !hapticEngineRunning {
            do {
                try engine.start()
                hapticEngineRunning = true
            } catch {
                hapticEngineRunning = false
                return nil
            }
        }
        return engine
    }

    private func markHapticEngineStopped() {
        hapticEngineRunning = false
        activeHapticPlayer = nil
    }

    nonisolated private static func makeHapticStoppedHandler(
        service: GamepadInputService
    ) -> CHHapticEngine.StoppedHandler {
        { [weak service] _ in
            Task { @MainActor in
                service?.markHapticEngineStopped()
            }
        }
    }

    nonisolated private static func makeHapticResetHandler(
        service: GamepadInputService
    ) -> CHHapticEngine.ResetHandler {
        { [weak service] in
            Task { @MainActor in
                service?.markHapticEngineStopped()
            }
        }
    }
}

/// Thread-safe one-shot gate used by `GCExtendedGamepad.valueChangedHandler` to wake the engine from idle sleep.
private final class IdleWakeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var armed = false
    private var deadzone: Double = 0.12

    func configure(armed: Bool, deadzone: Double) {
        lock.lock()
        self.armed = armed
        self.deadzone = deadzone
        lock.unlock()
    }

    func armedDeadzoneIfEnabled() -> Double? {
        lock.lock()
        defer { lock.unlock() }
        return armed ? deadzone : nil
    }

    func consumeIfArmed() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard armed else { return false }
        armed = false
        return true
    }
}
