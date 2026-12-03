import Foundation
import DualSenseMacCore

/// Coordinates haptic pattern playback across DualSense HID rumble (with clean USB audio-haptics release)
/// and CoreHaptics for DualShock 4 / non-HID controllers.
@MainActor
final class HapticPlayer {
    private let hidManager: DualSenseHIDManager
    private let gamepadInput: GamepadInputService
    private let isHIDConnected: () -> Bool

    init(
        hidManager: DualSenseHIDManager,
        gamepadInput: GamepadInputService,
        isHIDConnected: @escaping () -> Bool
    ) {
        self.hidManager = hidManager
        self.gamepadInput = gamepadInput
        self.isHIDConnected = isHIDConnected
    }

    /// Plays `pattern` scaled by `intensity` (clamped to `0.3...1.5`), interrupting any running pattern.
    func play(_ pattern: HapticPattern, intensity: Double = HapticPattern.defaultIntensity) {
        let steps = pattern.scaledSteps(intensity: intensity)
        guard !steps.isEmpty else { return }
        if isHIDConnected() {
            gamepadInput.stopHaptics()
            hidManager.playRumblePattern(steps)
        } else {
            hidManager.stopRumblePattern()
            gamepadInput.playHapticSteps(steps)
        }
    }

    /// Immediately stops any in-flight haptic pattern and releases HID rumble for USB audio haptics.
    func stop() {
        hidManager.stopRumblePattern()
        gamepadInput.stopHaptics()
    }
}
