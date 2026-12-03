import Foundation
import AppKit
import CoreGraphics
import ApplicationServices
import DualSenseMacCore

/// Posts synthetic mouse, scroll, keyboard and media-key events into the macOS event stream.
/// Requires the Accessibility permission (Bedienungshilfen).
@MainActor
final class InputSynthesizer {
    private let source = CGEventSource(stateID: .hidSystemState)
    private var leftDown = false
    private var rightDown = false
    private var middleDown = false
    private var lastClickTime: TimeInterval = 0
    private var lastClickLocation: CGPoint = .zero
    private var clickCount: Int64 = 1
    private var heldModifierFlags: CGEventFlags = []

    // MARK: Permissions

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let key = "AXTrustedCheckOptionPrompt"
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Cursor

    var cursorLocation: CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    /// Union of all displays in global (top-left origin) coordinates.
    private var desktopBounds: CGRect {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &displays, &count)
        return displays.reduce(CGRect.null) { $0.union(CGDisplayBounds($1)) }
    }

    /// Clamps to the display under the point (or the nearest one) so the cursor never gets lost in gaps.
    private func clampToDisplays(_ point: CGPoint) -> CGPoint {
        var count: UInt32 = 0
        var display: CGDirectDisplayID = 0
        CGGetDisplaysWithPoint(point, 1, &display, &count)
        if count > 0 { return point }
        let current = cursorLocation
        CGGetDisplaysWithPoint(current, 1, &display, &count)
        let bounds = count > 0 ? CGDisplayBounds(display) : desktopBounds
        guard !bounds.isNull, !bounds.isEmpty else { return point }
        return CGPoint(
            x: min(max(point.x, bounds.minX), bounds.maxX - 1),
            y: min(max(point.y, bounds.minY), bounds.maxY - 1)
        )
    }

    private var cursorRemainderX = 0.0
    private var cursorRemainderY = 0.0

    struct CursorMoveOutcome {
        var moved: Bool = false
        var dx: Double = 0
        var dy: Double = 0
        var clampedEdges: ScreenEdges = []
    }

    @discardableResult
    func moveCursor(dx rawDX: Double, dy rawDY: Double) -> CursorMoveOutcome {
        guard rawDX != 0 || rawDY != 0 else { return CursorMoveOutcome() }
        // Accumulate sub-point motion so slow / precision movement never stalls at 120 Hz.
        cursorRemainderX += rawDX
        cursorRemainderY += rawDY
        let dx = cursorRemainderX.rounded(.towardZero)
        let dy = cursorRemainderY.rounded(.towardZero)
        guard dx != 0 || dy != 0 else { return CursorMoveOutcome() }
        cursorRemainderX -= dx
        cursorRemainderY -= dy
        let current = cursorLocation
        let requested = CGPoint(x: current.x + dx, y: current.y + dy)
        let target = clampToDisplays(requested)
        var clampedEdges: ScreenEdges = []
        if requested.x < target.x - 0.001 { clampedEdges.insert(.left) }
        if requested.x > target.x + 0.001 { clampedEdges.insert(.right) }
        if requested.y < target.y - 0.001 { clampedEdges.insert(.top) }
        if requested.y > target.y + 0.001 { clampedEdges.insert(.bottom) }
        let type: CGEventType
        let button: CGMouseButton
        if leftDown {
            type = .leftMouseDragged; button = .left
        } else if rightDown {
            type = .rightMouseDragged; button = .right
        } else if middleDown {
            type = .otherMouseDragged; button = .center
        } else {
            type = .mouseMoved; button = .left
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: target, mouseButton: button) else {
            return CursorMoveOutcome(moved: false, dx: dx, dy: dy, clampedEdges: clampedEdges)
        }
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx.rounded()))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy.rounded()))
        event.flags = heldModifierFlags
        event.post(tap: .cghidEventTap)
        return CursorMoveOutcome(moved: true, dx: dx, dy: dy, clampedEdges: clampedEdges)
    }

    // MARK: Buttons

    func mouseButton(_ button: CGMouseButton, down: Bool) {
        let location = cursorLocation
        let type: CGEventType
        switch (button, down) {
        case (.left, true): type = .leftMouseDown
        case (.left, false): type = .leftMouseUp
        case (.right, true): type = .rightMouseDown
        case (.right, false): type = .rightMouseUp
        case (_, true): type = .otherMouseDown
        case (_, false): type = .otherMouseUp
        }

        if down && button == .left {
            let now = ProcessInfo.processInfo.systemUptime
            let distance = hypot(location.x - lastClickLocation.x, location.y - lastClickLocation.y)
            if now - lastClickTime < NSEvent.doubleClickInterval && distance < 6 {
                clickCount = min(clickCount + 1, 3)
            } else {
                clickCount = 1
            }
            lastClickTime = now
            lastClickLocation = location
        }

        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: button) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: button == .left ? clickCount : 1)
        event.flags = heldModifierFlags
        event.post(tap: .cghidEventTap)

        switch button {
        case .left: leftDown = down
        case .right: rightDown = down
        default: middleDown = down
        }
    }

    func click(_ button: CGMouseButton) {
        mouseButton(button, down: true)
        mouseButton(button, down: false)
    }

    func doubleClick() {
        let location = cursorLocation
        for count: Int64 in [1, 2] {
            for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: .left) else { continue }
                e.setIntegerValueField(.mouseEventClickState, value: count)
                e.post(tap: .cghidEventTap)
            }
        }
    }

    func releaseAllButtons() {
        if leftDown { mouseButton(.left, down: false) }
        if rightDown { mouseButton(.right, down: false) }
        if middleDown { mouseButton(.center, down: false) }
        if !heldModifierFlags.isEmpty { releaseHeldCommand() }
    }

    // MARK: Scrolling

    private var scrollRemainderX = 0.0
    private var scrollRemainderY = 0.0

    func scroll(dx: Double, dy: Double) {
        scrollRemainderX += dx
        scrollRemainderY += dy
        let ix = Int32(scrollRemainderX.rounded(.towardZero))
        let iy = Int32(scrollRemainderY.rounded(.towardZero))
        guard ix != 0 || iy != 0 else { return }
        scrollRemainderX -= Double(ix)
        scrollRemainderY -= Double(iy)
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: iy, wheel2: ix, wheel3: 0) else { return }
        // Mark as continuous (trackpad-like) pixel scrolling. Without this, apps treat each
        // pixel step like a mouse-wheel line (≈10× faster + system wheel acceleration).
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(iy))
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(ix))
        event.post(tap: .cghidEventTap)
    }

    // MARK: Keyboard

    func key(_ code: UInt16, down: Bool, flags: CGEventFlags = []) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        event.flags = flags.union(heldModifierFlags)
        event.post(tap: .cghidEventTap)
    }

    func press(_ combo: KeyCombo) {
        var flags: CGEventFlags = []
        if combo.command { flags.insert(.maskCommand) }
        if combo.option { flags.insert(.maskAlternate) }
        if combo.control { flags.insert(.maskControl) }
        if combo.shift { flags.insert(.maskShift) }
        key(combo.keyCode, down: true, flags: flags)
        key(combo.keyCode, down: false, flags: flags)
    }

    func press(_ code: UInt16, command: Bool = false, option: Bool = false, control: Bool = false, shift: Bool = false) {
        press(KeyCombo(code, command: command, option: option, control: control, shift: shift))
    }

    /// Inserts text via the clipboard + ⌘V (works in every app incl. Chrome/Electron, unlike synthetic
    /// unicode key events), then restores the previous clipboard contents.
    @MainActor
    func paste(text: String, pressReturn: Bool = false) {
        let pb = NSPasteboard.general
        let saved: [[NSPasteboard.PasteboardType: Data]] = (pb.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types { if let d = item.data(forType: type) { dict[type] = d } }
            return dict
        }
        pb.clearContents()
        pb.setString(text, forType: .string)
        let changeCount = pb.changeCount
        press(9, command: true) // kVK_ANSI_V – same physical key on QWERTZ
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            if pressReturn { self.press(KeyCodes.returnKey) }
            try? await Task.sleep(for: .milliseconds(500))
            // Only restore if nobody copied something new in the meantime
            guard pb.changeCount == changeCount else { return }
            pb.clearContents()
            let items = saved.map { dict -> NSPasteboardItem in
                let item = NSPasteboardItem()
                for (type, data) in dict { item.setData(data, forType: type) }
                return item
            }
            if !items.isEmpty { pb.writeObjects(items) }
        }
    }

    /// Types arbitrary text independent of the keyboard layout (Umlaute, Emoji …).
    func type(text: String, maxUnitsPerEvent: Int = 20) {
        // CGEvent carries at most 20 UTF-16 units per event → send in chunks of whole characters.
        // maxUnitsPerEvent 1 = one key event per character (accepted by every app, incl. Chrome/Electron).
        var chunk: [UniChar] = []
        func flush() {
            guard !chunk.isEmpty else { return }
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                chunk.withUnsafeBufferPointer { buf in
                    event.keyboardSetUnicodeString(stringLength: buf.count, unicodeString: buf.baseAddress)
                }
                event.post(tap: .cghidEventTap)
            }
            chunk.removeAll()
        }
        for character in text {
            let units = Array(String(character).utf16)
            if chunk.count + units.count > max(1, min(20, maxUnitsPerEvent)) && !chunk.isEmpty { flush() }
            chunk += units
        }
        flush()
    }

    // MARK: Held ⌘ for the app switcher

    private(set) var isHoldingCommand = false

    func holdCommand() {
        guard !isHoldingCommand else { return }
        isHoldingCommand = true
        heldModifierFlags.insert(.maskCommand)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: KeyCodes.command, keyDown: true) else { return }
        event.type = .flagsChanged
        event.flags = .maskCommand
        event.post(tap: .cghidEventTap)
    }

    func releaseHeldCommand() {
        guard isHoldingCommand else { return }
        isHoldingCommand = false
        heldModifierFlags.remove(.maskCommand)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: KeyCodes.command, keyDown: false) else { return }
        event.type = .flagsChanged
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    // MARK: Dock / Mission Control

    private typealias CoreDockSendNotificationFn = @convention(c) (CFString, Int32) -> Void
    private static let coreDockSend: CoreDockSendNotificationFn? = {
        guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_NOW),
              let sym = dlsym(handle, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(sym, to: CoreDockSendNotificationFn.self)
    }()

    /// Triggers Dock features directly (works regardless of keyboard shortcut settings).
    /// Returns false if the private entry point is unavailable so callers can fall back to a shortcut.
    @discardableResult
    func dock(_ notification: String) -> Bool {
        guard let send = Self.coreDockSend else { return false }
        send(notification as CFString, 0)
        return true
    }

    // MARK: Media keys

    func media(_ key: MediaKey) {
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
            let data1 = Int((key.nxKeyType << 16) | (down ? 0xA00 : 0xB00))
            guard let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) else { continue }
            event.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    /// Double-tap of the fn/🌐 key – the default macOS shortcut for dictation.
    func pressFunctionTwice() {
        for _ in 0..<2 {
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: KeyCodes.function, keyDown: down) else { continue }
                event.type = .flagsChanged
                event.flags = down ? .maskSecondaryFn : []
                event.post(tap: .cghidEventTap)
            }
            usleep(40_000)
        }
    }
}
