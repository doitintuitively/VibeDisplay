import ApplicationServices
@preconcurrency import CoreGraphics
import Darwin
import Foundation

/// Optional event tap that swaps Control <-> Command ONLY for keyboard events
/// injected by Sunshine, leaving physical macOS keyboards completely untouched.
/// Never requests Accessibility permission unless explicitly enabled by the user.
@MainActor
final class SunshineInputRemapper {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private let state = RemapperState()

    var isTapActive: Bool {
        eventTap != nil
    }

    static func isAccessibilityGranted(prompt: Bool = false) -> Bool {
        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    @discardableResult
    func setEnabled(_ enabled: Bool, promptIfNeeded: Bool = false) -> Bool {
        if !enabled {
            stop()
            return true
        }

        if eventTap != nil {
            return true
        }

        guard Self.isAccessibilityGranted(prompt: promptIfNeeded) else {
            AppLog.write("SunshineInputRemapper waiting for Accessibility permission")
            return false
        }

        return startTap()
    }

    func refreshIfNeeded(enabled: Bool) {
        if enabled && eventTap == nil && Self.isAccessibilityGranted(prompt: false) {
            _ = startTap()
        } else if !enabled && eventTap != nil {
            stop()
        }
    }

    func stop() {
        state.setTap(nil)
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
            AppLog.write("Stopped Sunshine Ctrl<->Cmd input remapper")
        }
        state.clearCache()
    }

    private func startTap() -> Bool {
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)

        let userInfo = Unmanaged.passUnretained(state).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: sunshineRemapCallback,
            userInfo: userInfo
        ) else {
            AppLog.write("Failed to create CGEventTap for Sunshine input remapping")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        state.setTap(tap)
        AppLog.write("Started Sunshine Ctrl<->Cmd input remapper")
        return true
    }
}

private final class RemapperState: @unchecked Sendable {
    private let lock = NSLock()
    private var pidCache: [pid_t: Bool] = [:]
    private var tap: CFMachPort?

    func setTap(_ newTap: CFMachPort?) {
        lock.lock()
        tap = newTap
        lock.unlock()
    }

    func reenableTapIfNeeded() {
        lock.lock()
        let currentTap = tap
        lock.unlock()
        if let currentTap {
            CGEvent.tapEnable(tap: currentTap, enable: true)
        }
    }

    func clearCache() {
        lock.lock()
        pidCache.removeAll()
        lock.unlock()
    }

    func isSunshinePID(_ pid: pid_t) -> Bool {
        guard pid > 0 else { return false }

        lock.lock()
        if let cached = pidCache[pid] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let isMatch = Self.resolveIsSunshine(pid)

        lock.lock()
        if pidCache.count > 128 {
            pidCache.removeAll()
        }
        pidCache[pid] = isMatch
        lock.unlock()
        return isMatch
    }

    private static func resolveIsSunshine(_ pid: pid_t) -> Bool {
        var buffer = [CChar](repeating: 0, count: 4096)
        let len = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard len > 0 else { return false }
        let path = String(cString: buffer)
        let name = URL(fileURLWithPath: path).lastPathComponent.lowercased()
        return name == "sunshine"
    }
}

private func sunshineRemapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let state = Unmanaged<RemapperState>.fromOpaque(userInfo).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        state.reenableTapIfNeeded()
        return Unmanaged.passUnretained(event)
    }

    guard type == .keyDown || type == .keyUp || type == .flagsChanged else {
        return Unmanaged.passUnretained(event)
    }

    let sourcePID = pid_t(event.getIntegerValueField(.eventSourceUnixProcessID))
    guard state.isSunshinePID(sourcePID) else {
        return Unmanaged.passUnretained(event)
    }

    // Swap modifier keycodes: Left Ctrl (59) <-> Left Cmd (55), Right Ctrl (62) <-> Right Cmd (54).
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    switch keyCode {
    case 59: event.setIntegerValueField(.keyboardEventKeycode, value: 55)
    case 55: event.setIntegerValueField(.keyboardEventKeycode, value: 59)
    case 62: event.setIntegerValueField(.keyboardEventKeycode, value: 54)
    case 54: event.setIntegerValueField(.keyboardEventKeycode, value: 62)
    default: break
    }

    // Swap Control <-> Command flags (both standard masks and left/right device bits).
    let rawFlags = event.flags.rawValue
    let ctrlMask: UInt64 = CGEventFlags.maskControl.rawValue // 0x40000
    let cmdMask: UInt64 = CGEventFlags.maskCommand.rawValue  // 0x100000
    let lCtrlDev: UInt64 = 0x0000_0001
    let rCtrlDev: UInt64 = 0x0000_2000
    let lCmdDev: UInt64 = 0x0000_0008
    let rCmdDev: UInt64 = 0x0000_0010

    var updated = rawFlags & ~(ctrlMask | cmdMask | lCtrlDev | rCtrlDev | lCmdDev | rCmdDev)
    if (rawFlags & ctrlMask) != 0 { updated |= cmdMask }
    if (rawFlags & cmdMask) != 0 { updated |= ctrlMask }
    if (rawFlags & lCtrlDev) != 0 { updated |= lCmdDev }
    if (rawFlags & lCmdDev) != 0 { updated |= lCtrlDev }
    if (rawFlags & rCtrlDev) != 0 { updated |= rCmdDev }
    if (rawFlags & rCmdDev) != 0 { updated |= rCtrlDev }

    event.flags = CGEventFlags(rawValue: updated)
    return Unmanaged.passUnretained(event)
}
