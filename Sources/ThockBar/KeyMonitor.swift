import CoreGraphics
import Foundation
import OSLog
import ThockCore

let log = Logger(subsystem: "com.shadowqsy.thockbar", category: "app")

/// Listens (read-only) for key down/up events system-wide via a CGEvent tap.
/// Only the *kind* of key (normal vs stabilized) is passed on; nothing is stored or logged.
final class KeyMonitor {
    /// Called on the main thread with the key kind and `true` for press, `false` for release.
    var onKey: ((KeyKind, Bool) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// Modifier keycodes currently held (needed because modifiers only send flagsChanged).
    private var heldModifiers = Set<Int64>()

    /// Space, Return, Delete, L/R Shift, keypad Enter.
    private static let stabilizedKeys: Set<Int64> = [49, 36, 51, 56, 60, 76]
    /// Shift, Control, Option, Command (left/right), Fn.
    private static let modifierKeys: Set<Int64> = [56, 60, 59, 62, 58, 61, 55, 54, 63]
    private static let capsLock: Int64 = 57

    static var hasPermission: Bool { CGPreflightListenEventAccess() }

    static func requestPermission() {
        CGRequestListenEventAccess()
    }

    var isRunning: Bool { tap != nil }

    /// Starts listening. Returns false if Input Monitoring permission hasn't been granted.
    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        // Without Input Monitoring, tapCreate still succeeds but silently delivers no key
        // events, so check the permission itself rather than trusting a non-nil tap.
        guard CGPreflightListenEventAccess() else { return false }
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: keyTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            log.notice("event tap: create failed (preflight=\(CGPreflightListenEventAccess(), privacy: .public))")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        log.notice("event tap: started")
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        heldModifiers.removeAll()
    }

    fileprivate func handle(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            log.notice("event tap: disabled by system, re-enabling")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }

        case .keyDown:
            // Holding a key auto-repeats keyDown; only the first press makes a sound.
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            emit(event.getIntegerValueField(.keyboardEventKeycode), down: true)

        case .keyUp:
            emit(event.getIntegerValueField(.keyboardEventKeycode), down: false)

        case .flagsChanged:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if code == Self.capsLock {
                emit(code, down: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in self?.emit(code, down: false) }
            } else if Self.modifierKeys.contains(code) {
                if heldModifiers.remove(code) != nil {
                    emit(code, down: false)
                } else {
                    heldModifiers.insert(code)
                    emit(code, down: true)
                }
            }

        default:
            break
        }
    }

    private var eventCount = 0

    private func emit(_ keycode: Int64, down: Bool) {
        eventCount += 1
        if eventCount <= 3 { log.notice("key event received (#\(self.eventCount, privacy: .public))") }
        onKey?(Self.stabilizedKeys.contains(keycode) ? .stabilized : .normal, down)
    }
}

private func keyTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let refcon {
        Unmanaged<KeyMonitor>.fromOpaque(refcon).takeUnretainedValue().handle(type, event)
    }
    return Unmanaged.passUnretained(event)
}
