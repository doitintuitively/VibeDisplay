import ApplicationServices
@preconcurrency import CoreGraphics
import Darwin
import Foundation

/// Optional event tap for Sunshine-injected input:
/// 1) Swaps Control <-> Command only for events posted by Sunshine.
/// 2) Reveals the cursor after Sunshine mouse movement (working around macOS
///    NSCursor.setHiddenUntilMouseMoves + CGWarpMouseCursorPosition cursor invisibility).
/// Never requests Accessibility permission unless the user enables one of these toggles.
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
    func configure(swapCtrlCmd: Bool, fixCursor: Bool, promptIfNeeded: Bool = false) -> Bool {
        state.setOptions(swapCtrlCmd: swapCtrlCmd, fixCursor: fixCursor)
        let needsTap = swapCtrlCmd || fixCursor

        if !needsTap {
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

    func refreshIfNeeded(swapCtrlCmd: Bool, fixCursor: Bool) {
        state.setOptions(swapCtrlCmd: swapCtrlCmd, fixCursor: fixCursor)
        let needsTap = swapCtrlCmd || fixCursor
        if needsTap && eventTap == nil && Self.isAccessibilityGranted(prompt: false) {
            _ = startTap()
        } else if !needsTap && eventTap != nil {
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
            AppLog.write("Stopped Sunshine input remapper")
        }
        state.clearCache()
    }

    private func startTap() -> Bool {
        CursorRevealer.shared.prepareBackgroundAccess()

        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.rightMouseDragged.rawValue)

        let userInfo = Unmanaged.passUnretained(state).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: sunshineRemapCallback,
            userInfo: userInfo
        ) else {
            AppLog.write("Failed to create CGEventTap for Sunshine input")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        state.setTap(tap)
        AppLog.write("Started Sunshine input event tap")
        return true
    }
}

private final class CursorRevealer: @unchecked Sendable {
    static let shared = CursorRevealer()

    private typealias ConnFn = @convention(c) () -> Int32
    private typealias SetPropFn = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    private typealias ShowFn = @convention(c) (Int32) -> Int32

    private let lock = NSLock()
    private var prepared = false
    private var lastRevealTime: CFAbsoluteTime = 0
    private var connFn: ConnFn?
    private var setPropFn: SetPropFn?
    private var forceShowFn: ShowFn?

    private init() {
        if let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY) {
            if let sym = dlsym(handle, "_CGSDefaultConnection") {
                connFn = unsafeBitCast(sym, to: ConnFn.self)
            }
            if let sym = dlsym(handle, "CGSSetConnectionProperty") {
                setPropFn = unsafeBitCast(sym, to: SetPropFn.self)
            }
            if let sym = dlsym(handle, "CGSForceShowCursor") {
                forceShowFn = unsafeBitCast(sym, to: ShowFn.self)
            }
        }
    }

    func prepareBackgroundAccess() {
        lock.lock()
        defer { lock.unlock() }
        guard !prepared, let connFn, let setPropFn else { return }
        let cid = connFn()
        _ = setPropFn(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        prepared = true
    }

    func scheduleRevealIfNeeded() {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        guard now - lastRevealTime >= 0.25 else {
            lock.unlock()
            return
        }
        lastRevealTime = now
        lock.unlock()

        // Run slightly after Sunshine finishes its CGWarpMouseCursorPosition call.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            self?.revealNow()
        }
    }

    private func revealNow() {
        prepareBackgroundAccess()
        if let connFn, let forceShowFn {
            let cid = connFn()
            _ = forceShowFn(cid)
        } else {
            CGDisplayShowCursor(CGMainDisplayID())
        }
    }
}

private final class RemapperState: @unchecked Sendable {
    private let lock = NSLock()
    private var pidCache: [pid_t: Bool] = [:]
    private var tap: CFMachPort?
    private var swapCtrlCmd = false
    private var fixCursor = false

    func setOptions(swapCtrlCmd: Bool, fixCursor: Bool) {
        lock.lock()
        self.swapCtrlCmd = swapCtrlCmd
        self.fixCursor = fixCursor
        lock.unlock()
    }

    func currentOptions() -> (swapCtrlCmd: Bool, fixCursor: Bool) {
        lock.lock()
        let result = (swapCtrlCmd, fixCursor)
        lock.unlock()
        return result
    }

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

    let sourcePID = pid_t(event.getIntegerValueField(.eventSourceUnixProcessID))
    guard state.isSunshinePID(sourcePID) else {
        return Unmanaged.passUnretained(event)
    }

    let opts = state.currentOptions()

    switch type {
    case .mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .rightMouseDragged:
        if opts.fixCursor {
            CursorRevealer.shared.scheduleRevealIfNeeded()
        }
        return Unmanaged.passUnretained(event)

    case .keyDown, .keyUp, .flagsChanged:
        guard opts.swapCtrlCmd else {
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

    default:
        return Unmanaged.passUnretained(event)
    }
}
