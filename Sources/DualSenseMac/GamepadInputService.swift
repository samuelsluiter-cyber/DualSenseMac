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
    }

    struct ConnectedInfo: Equatable {
        var name: String = ""
        var kind: Kind = .other
        var batteryPercent: Int? = nil
        var isCharging: Bool = false
    }

    private(set) var controller: GCController?
    private var hapticEngine: CHHapticEngine?
    var onConnectionChange: ((ConnectedInfo?) -> Void)?

    init() {
        GCController.shouldMonitorBackgroundEvents = true
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pickController() }
        }
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pickController() }
        }
        GCController.startWirelessControllerDiscovery {}
        pickController()
    }

    var info: ConnectedInfo? {
        guard let controller else { return nil }
        var info = ConnectedInfo()
        info.name = controller.vendorName ?? "Controller"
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
            controller = preferred
            hapticEngine?.stop()
            hapticEngine = nil
            if let pad = preferred?.extendedGamepad {
                // Keep the PS button for us instead of opening the system game overlay where macOS allows it.
                pad.buttonHome?.preferredSystemGestureState = .disabled
                pad.buttonOptions?.preferredSystemGestureState = .disabled
                pad.buttonMenu.preferredSystemGestureState = .disabled
            }
        }
        onConnectionChange?(info)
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
        guard let controller, let haptics = controller.haptics else { return }
        if hapticEngine == nil {
            hapticEngine = haptics.createEngine(withLocality: .default)
            try? hapticEngine?.start()
        }
        guard let engine = hapticEngine else { return }
        let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.8)
            ],
            relativeTime: 0,
            duration: duration
        )
        if let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? player.start(atTime: CHHapticTimeImmediate)
        }
    }
}
