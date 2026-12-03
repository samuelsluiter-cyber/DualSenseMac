import Foundation
import CoreGraphics

/// Trackpad-style smooth scrolling on its own 120 Hz high-priority thread.
///
/// The engine only sets a target velocity (px/s); this driver eases towards it and posts continuous
/// pixel scroll events with proper scroll phases (began → changed → ended) and sub-pixel deltas.
/// Being independent of the main thread means UI hiccups can no longer drop or bunch up scroll steps,
/// which is what made Safari feel jerky.
final class SmoothScroller: @unchecked Sendable {
    private let queue = DispatchQueue(label: "DualSenseMac.smoothScroll", qos: .userInteractive)
    private let lock = NSLock()
    private let source = CGEventSource(stateID: .hidSystemState)

    // Shared (lock)
    private var target: (x: Double, y: Double) = (0, 0)
    private var targetTime: TimeInterval = 0
    private var stopGeneration: UInt64 = 0
    private var timerActive = false

    // Queue-only state
    private var timer: DispatchSourceTimer?
    private var velocity: (x: Double, y: Double) = (0, 0)
    private var remainder: (x: Double, y: Double) = (0, 0)
    private var lastTime: TimeInterval = 0
    private var inGesture = false
    private var idleTicks = 0
    private var lastObservedStopGeneration: UInt64 = 0

    deinit {
        timer?.cancel()
        timer = nil
    }

    /// Target scroll velocity in points per second (+y = content moves down / scroll up, like the wheel).
    /// Setting `(0, 0)` coasts smoothly to a stop; call `stop()` to halt immediately (mode switch, overlay, lock).
    func setTarget(x: Double, y: Double) {
        lock.lock()
        if x == 0 && y == 0 && target.x == 0 && target.y == 0 && !timerActive {
            lock.unlock()
            return
        }
        target = (x, y)
        targetTime = ProcessInfo.processInfo.systemUptime
        let shouldStart = (x != 0 || y != 0) && !timerActive
        lock.unlock()
        if shouldStart {
            queue.async { [weak self] in self?.ensureRunning() }
        }
    }

    /// Halts scrolling immediately (no 450 ms coasting into games, overlays, or lock screen) and closes any active scroll gesture.
    func stop() {
        lock.lock()
        let wasActive = timerActive || target.x != 0 || target.y != 0
        target = (0, 0)
        targetTime = 0
        timerActive = false
        if !wasActive {
            lock.unlock()
            return
        }
        stopGeneration &+= 1
        let gen = stopGeneration
        lock.unlock()
        queue.async { [weak self] in
            self?.haltImmediatelyOnQueue(generation: gen)
        }
    }

    private func haltImmediatelyOnQueue(generation: UInt64) {
        lastObservedStopGeneration = generation
        velocity = (0, 0)
        remainder = (0, 0)
        idleTicks = 0
        if inGesture {
            post(dx: 0, dy: 0, phase: .ended)
            inGesture = false
        }
        timer?.cancel()
        timer = nil
        lock.lock()
        if stopGeneration == generation && target.x == 0 && target.y == 0 {
            timerActive = false
        }
        lock.unlock()
    }

    private func ensureRunning() {
        guard timer == nil else { return }
        lastTime = ProcessInfo.processInfo.systemUptime
        idleTicks = 0
        lock.lock()
        timerActive = true
        lock.unlock()
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        t.schedule(deadline: .now(), repeating: .nanoseconds(8_333_333), leeway: .microseconds(500))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(max(now - lastTime, 0.001), 0.034)
        lastTime = now

        lock.lock()
        let currentStopGen = stopGeneration
        // Watchdog: no fresh target for 100 ms (mode switch, controller gone) → roll out to a stop
        let goal = now - targetTime > 0.1 ? (x: 0.0, y: 0.0) : target
        lock.unlock()

        if currentStopGen != lastObservedStopGeneration {
            haltImmediatelyOnQueue(generation: currentStopGen)
            return
        }

        // Light easing: smooths the stepwise trigger/stick readings without feeling laggy
        let speedingUp = abs(goal.y) > abs(velocity.y) || abs(goal.x) > abs(velocity.x)
        let tau = speedingUp ? 0.05 : 0.08
        let k = 1 - exp(-dt / tau)
        velocity.x += (goal.x - velocity.x) * k
        velocity.y += (goal.y - velocity.y) * k
        if goal.x == 0 && abs(velocity.x) < 3 { velocity.x = 0 }
        if goal.y == 0 && abs(velocity.y) < 3 { velocity.y = 0 }

        if velocity.x == 0 && velocity.y == 0 {
            if inGesture {
                post(dx: 0, dy: 0, phase: .ended)
                inGesture = false
                remainder = (0, 0)
            }
            idleTicks += 1
            if idleTicks > 60 { // ~0.5 s idle → sleep the timer
                lock.lock()
                let stillZero = target.x == 0 && target.y == 0
                if stillZero {
                    timerActive = false
                }
                lock.unlock()
                if stillZero {
                    timer?.cancel()
                    timer = nil
                }
            }
            return
        }
        idleTicks = 0
        let dx = velocity.x * dt
        let dy = velocity.y * dt
        post(dx: dx, dy: dy, phase: inGesture ? .changed : .began)
        inGesture = true
    }

    private func post(dx: Double, dy: Double, phase: CGScrollPhase) {
        guard dx.isFinite, dy.isFinite else { return }
        remainder.x += dx
        remainder.y += dy
        let ix = remainder.x.rounded(.towardZero)
        let iy = remainder.y.rounded(.towardZero)
        remainder.x -= ix
        remainder.y -= iy
        let clampedX = Int32(clamping: Int(max(-100_000, min(100_000, ix))))
        let clampedY = Int32(clamping: Int(max(-100_000, min(100_000, iy))))
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
                                  wheel1: clampedY, wheel2: clampedX, wheel3: 0) else { return }
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(clampedY))
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(clampedX))
        // Exact sub-pixel motion (16.16 fixed point) – what precise-scrolling apps read
        event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Int64((dy * 65536).rounded()))
        event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis2, value: Int64((dx * 65536).rounded()))
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: 0)
        event.post(tap: .cghidEventTap)
    }
}
