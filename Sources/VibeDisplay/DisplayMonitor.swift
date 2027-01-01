import AppKit
@preconcurrency import CoreGraphics
import Foundation
import VibeDisplayCore

private func displayReconfigurationCallback(
    displayID: CGDirectDisplayID,
    flags: CGDisplayChangeSummaryFlags,
    userInfo: UnsafeMutableRawPointer?
) {
    guard let userInfo else { return }
    guard !flags.contains(.beginConfigurationFlag) else { return }
    let monitor = Unmanaged<DisplayMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    Task { @MainActor in
        monitor.scheduleReconcile(reason: "Display reconfiguration (\(displayID))", delaySeconds: 1.2)
    }
}

@MainActor
final class DisplayMonitor {
    private let controller = VirtualDisplayController()
    private let sleepGuard = DisplaySleepGuard()
    let inputRemapper = SunshineInputRemapper()
    let watchdog = SunshineWatchdog()

    private enum DefaultsKey {
        static let autoMode = "VibeDisplay.autoMode"
        static let presetID = "VibeDisplay.presetID"
        static let adaptiveClientMode = "VibeDisplay.adaptiveClientMode"
        static let sleepPhysicalOnStream = "VibeDisplay.sleepPhysicalOnStream"
        static let sunshineAutoRecover = "VibeDisplay.sunshineAutoRecover"
        static let swapSunshineCtrlCmd = "VibeDisplay.swapSunshineCtrlCmd"
        static let fixSunshineCursor = "VibeDisplay.fixSunshineCursor"
    }

    private(set) var autoMode: Bool {
        didSet { UserDefaults.standard.set(autoMode, forKey: DefaultsKey.autoMode) }
    }

    private(set) var currentPreset: DisplayPreset {
        didSet { UserDefaults.standard.set(currentPreset.id, forKey: DefaultsKey.presetID) }
    }

    private(set) var adaptiveClientMode: Bool {
        didSet { UserDefaults.standard.set(adaptiveClientMode, forKey: DefaultsKey.adaptiveClientMode) }
    }

    private(set) var sleepPhysicalOnStream: Bool {
        didSet { UserDefaults.standard.set(sleepPhysicalOnStream, forKey: DefaultsKey.sleepPhysicalOnStream) }
    }

    private(set) var sunshineAutoRecover: Bool {
        didSet { UserDefaults.standard.set(sunshineAutoRecover, forKey: DefaultsKey.sunshineAutoRecover) }
    }

    private(set) var swapSunshineCtrlCmd: Bool {
        didSet { UserDefaults.standard.set(swapSunshineCtrlCmd, forKey: DefaultsKey.swapSunshineCtrlCmd) }
    }

    private(set) var fixSunshineCursor: Bool {
        didSet { UserDefaults.standard.set(fixSunshineCursor, forKey: DefaultsKey.fixSunshineCursor) }
    }

    private(set) var manualOverride: Bool = false
    private(set) var sunshineSessionActive: Bool = false
    private(set) var sessionAdaptivePreset: DisplayPreset?
    private(set) var activeReason: String = "Standby"
    private var sunshineSessionStartedAt: Date?
    private static let staleSunshineGraceSeconds: TimeInterval = 30.0

    var onStateChanged: ((StatusSnapshot) -> Void)?

    nonisolated(unsafe) private var callbackContext: UnsafeMutableRawPointer?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var systemWakeObserver: NSObjectProtocol?
    private var pollTimer: Timer?
    private var watchdogTimer: Timer?
    private var pendingReconcileTask: Task<Void, Never>?
    private var isReconciling = false

    init() {
        let defaults = UserDefaults.standard
        self.autoMode = defaults.object(forKey: DefaultsKey.autoMode) == nil ? true : defaults.bool(forKey: DefaultsKey.autoMode)
        self.adaptiveClientMode = defaults.object(forKey: DefaultsKey.adaptiveClientMode) == nil ? true : defaults.bool(forKey: DefaultsKey.adaptiveClientMode)
        self.sleepPhysicalOnStream = defaults.object(forKey: DefaultsKey.sleepPhysicalOnStream) == nil ? true : defaults.bool(forKey: DefaultsKey.sleepPhysicalOnStream)
        self.sunshineAutoRecover = defaults.object(forKey: DefaultsKey.sunshineAutoRecover) == nil ? true : defaults.bool(forKey: DefaultsKey.sunshineAutoRecover)
        self.swapSunshineCtrlCmd = defaults.object(forKey: DefaultsKey.swapSunshineCtrlCmd) == nil ? false : defaults.bool(forKey: DefaultsKey.swapSunshineCtrlCmd)
        self.fixSunshineCursor = defaults.object(forKey: DefaultsKey.fixSunshineCursor) == nil ? false : defaults.bool(forKey: DefaultsKey.fixSunshineCursor)
        let savedPresetID = defaults.string(forKey: DefaultsKey.presetID)
        self.currentPreset = DisplayPreset.preset(for: savedPresetID) ?? DisplayPreset.defaultPreset
    }

    func start() {
        let ctx = Unmanaged.passRetained(self).toOpaque()
        callbackContext = ctx
        CGDisplayRegisterReconfigurationCallback(displayReconfigurationCallback, ctx)

        let wsCenter = NSWorkspace.shared.notificationCenter
        sleepObserver = wsCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleReconcile(reason: "Screens did sleep", delaySeconds: 0.8)
            }
        }
        wakeObserver = wsCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleReconcile(reason: "Screens did wake", delaySeconds: 1.2)
            }
        }
        systemWakeObserver = wsCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleReconcile(reason: "System did wake", delaySeconds: 1.5)
            }
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.reconcileIfSleepStateChanged()
            }
        }

        watchdogTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.checkSunshineHealth()
            }
        }

        scheduleReconcile(reason: "Startup", delaySeconds: 0.4)
        if swapSunshineCtrlCmd || fixSunshineCursor {
            _ = inputRemapper.configure(
                swapCtrlCmd: swapSunshineCtrlCmd,
                fixCursor: fixSunshineCursor,
                promptIfNeeded: false
            )
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            await self?.checkSunshineHealth()
        }
    }

    func stop() {
        pendingReconcileTask?.cancel()
        pollTimer?.invalidate()
        pollTimer = nil
        watchdogTimer?.invalidate()
        watchdogTimer = nil

        let wsCenter = NSWorkspace.shared.notificationCenter
        if let sleepObserver { wsCenter.removeObserver(sleepObserver) }
        if let wakeObserver { wsCenter.removeObserver(wakeObserver) }
        if let systemWakeObserver { wsCenter.removeObserver(systemWakeObserver) }

        if let ctx = callbackContext {
            CGDisplayRemoveReconfigurationCallback(displayReconfigurationCallback, ctx)
            Unmanaged<DisplayMonitor>.fromOpaque(ctx).release()
            callbackContext = nil
        }

        inputRemapper.stop()
        sleepGuard.setActive(false)
        controller.deactivate()
    }

    // MARK: - Public Controls

    func setAutoMode(_ enabled: Bool) async -> StatusSnapshot {
        autoMode = enabled
        await reconcileNow(reason: enabled ? "Auto mode enabled" : "Auto mode disabled")
        return snapshot()
    }

    func setAdaptiveClientMode(_ enabled: Bool) async -> StatusSnapshot {
        adaptiveClientMode = enabled
        if !enabled {
            sessionAdaptivePreset = nil
        }
        await reconcileNow(reason: enabled ? "Adaptive client mode enabled" : "Adaptive client mode disabled")
        return snapshot()
    }

    func setSleepPhysicalOnStream(_ enabled: Bool) async -> StatusSnapshot {
        sleepPhysicalOnStream = enabled
        onStateChanged?(snapshot())
        return snapshot()
    }

    func setSunshineAutoRecover(_ enabled: Bool) async -> StatusSnapshot {
        sunshineAutoRecover = enabled
        onStateChanged?(snapshot())
        return snapshot()
    }

    func setSwapSunshineCtrlCmd(_ enabled: Bool, promptIfNeeded: Bool) async -> StatusSnapshot {
        swapSunshineCtrlCmd = enabled
        _ = inputRemapper.configure(
            swapCtrlCmd: swapSunshineCtrlCmd,
            fixCursor: fixSunshineCursor,
            promptIfNeeded: promptIfNeeded
        )
        let snap = snapshot()
        onStateChanged?(snap)
        return snap
    }

    func setFixSunshineCursor(_ enabled: Bool, promptIfNeeded: Bool) async -> StatusSnapshot {
        fixSunshineCursor = enabled
        _ = inputRemapper.configure(
            swapCtrlCmd: swapSunshineCtrlCmd,
            fixCursor: fixSunshineCursor,
            promptIfNeeded: promptIfNeeded
        )
        let snap = snapshot()
        onStateChanged?(snap)
        return snap
    }

    func refreshAccessibilityState() {
        inputRemapper.refreshIfNeeded(swapCtrlCmd: swapSunshineCtrlCmd, fixCursor: fixSunshineCursor)
        onStateChanged?(snapshot())
    }

    func setManualOverride(_ enabled: Bool, preset: DisplayPreset? = nil) async -> StatusSnapshot {
        if let preset {
            currentPreset = preset
            sessionAdaptivePreset = nil
        }
        manualOverride = enabled
        await reconcileNow(reason: enabled ? "Manual virtual ON" : "Manual virtual OFF")
        return snapshot()
    }

    func setPreset(_ preset: DisplayPreset) async -> StatusSnapshot {
        currentPreset = preset
        sessionAdaptivePreset = nil
        await reconcileNow(reason: "Preset changed to \(preset.id)")
        return snapshot()
    }

    func sunshineStart(
        preset: DisplayPreset? = nil,
        clientWidth: Int? = nil,
        clientHeight: Int? = nil,
        clientFPS: Double? = nil
    ) async -> StatusSnapshot {
        if let preset {
            currentPreset = preset
            sessionAdaptivePreset = nil
        } else if adaptiveClientMode, let w = clientWidth, let h = clientHeight {
            let sameRatio = currentPreset.matchesAspectRatio(width: w, height: h)
            let sameRate = clientFPS.map { abs($0 - currentPreset.refreshRate) < 15.0 } ?? true
            if !sameRatio || !sameRate {
                sessionAdaptivePreset = DisplayPreset.adaptive(clientWidth: w, clientHeight: h, fps: clientFPS)
                if let adapted = sessionAdaptivePreset {
                    AppLog.write("Adapted virtual preset for client \(w)x\(h)@\(Int(clientFPS ?? 120))Hz -> \(adapted.resolutionSummary)")
                }
            } else {
                sessionAdaptivePreset = nil
            }
        }

        sunshineSessionActive = true
        sunshineSessionStartedAt = Date()

        if sleepPhysicalOnStream {
            let physical = inspectPhysicalDisplays()
            let awakeCount = physical.filter { $0.isOnline && !$0.isAsleep }.count
            if awakeCount > 0 {
                AppLog.write("Sunshine starting with awake physical display; putting physical display to sleep")
                await triggerDisplaySleep()
                for _ in 0..<8 {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    let nowAwake = inspectPhysicalDisplays().filter { $0.isOnline && !$0.isAsleep }.count
                    if nowAwake == 0 { break }
                }
            }
        }

        await reconcileNow(reason: "Sunshine stream started")
        return snapshot()
    }

    func sunshineStop() async -> StatusSnapshot {
        sunshineSessionActive = false
        sunshineSessionStartedAt = nil
        sessionAdaptivePreset = nil
        await reconcileNow(reason: "Sunshine stream stopped")
        return snapshot()
    }

    func restartSunshineService() async -> (Bool, StatusSnapshot) {
        let ok = await watchdog.restartService()
        let snap = snapshot()
        onStateChanged?(snap)
        return (ok, snap)
    }

    func checkSunshineHealth() async {
        inputRemapper.refreshIfNeeded(swapCtrlCmd: swapSunshineCtrlCmd, fixCursor: fixSunshineCursor)
        let physical = inspectPhysicalDisplays()
        let physicalAllOff = physical.filter { $0.isOnline && !$0.isAsleep }.count == 0
        _ = await watchdog.checkHealth(
            autoRecoverEnabled: sunshineAutoRecover,
            physicalDisplaysAllOff: physicalAllOff,
            virtualDisplayActive: controller.isActive
        )
        onStateChanged?(snapshot())
    }

    // MARK: - Reconciliation

    func scheduleReconcile(reason: String, delaySeconds: Double) {
        pendingReconcileTask?.cancel()
        pendingReconcileTask = Task { @MainActor [weak self] in
            let ns = UInt64(max(delaySeconds, 0.1) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: ns)
            guard !Task.isCancelled else { return }
            await self?.reconcileNow(reason: reason)
        }
    }

    private var lastObservedAwakePhysicalCount: Int?

    private func staleSunshineReason(awakePhysicalCount: Int) -> String? {
        guard sunshineSessionActive, awakePhysicalCount > 0 else { return nil }
        let elapsed = Date().timeIntervalSince(sunshineSessionStartedAt ?? .distantPast)
        guard elapsed >= Self.staleSunshineGraceSeconds else { return nil }

        if watchdog.isServiceInstalled && watchdog.statusText != "Checking..." && !watchdog.isHealthy {
            return "Sunshine unreachable"
        }
        switch watchdog.currentClientState() {
        case .disconnected:
            return "no active client"
        case .noEvents:
            return "no client events in Sunshine log"
        case .connected, .unavailable:
            return nil
        }
    }

    private func reconcileIfSleepStateChanged() async {
        let physical = inspectPhysicalDisplays()
        let awakeCount = physical.filter { $0.isOnline && !$0.isAsleep }.count
        let virtualAsleep = controller.displayID.map { CGDisplayIsAsleep($0) != 0 } ?? false
        if let staleReason = staleSunshineReason(awakePhysicalCount: awakeCount) {
            await reconcileNow(reason: "Stale Sunshine session (\(staleReason))")
            return
        }
        if lastObservedAwakePhysicalCount != awakeCount || virtualAsleep {
            await reconcileNow(reason: virtualAsleep ? "Virtual display asleep" : "Physical display awake count changed (\(awakeCount))")
        }
    }

    func reconcileNow(reason: String) async {
        guard !isReconciling else { return }
        isReconciling = true
        defer { isReconciling = false }

        let physical = inspectPhysicalDisplays()
        let awakePhysicalCount = physical.filter { $0.isOnline && !$0.isAsleep }.count
        lastObservedAwakePhysicalCount = awakePhysicalCount

        if let staleReason = staleSunshineReason(awakePhysicalCount: awakePhysicalCount) {
            sunshineSessionActive = false
            sunshineSessionStartedAt = nil
            sessionAdaptivePreset = nil
            AppLog.write("Cleared stale Sunshine session (\(staleReason)) with \(awakePhysicalCount) awake physical display(s)")
        }

        let shouldBeActive: Bool
        let computedReason: String

        if sunshineSessionActive {
            shouldBeActive = true
            computedReason = sessionAdaptivePreset != nil ? "Sunshine adaptive stream" : "Sunshine session active"
        } else if manualOverride {
            shouldBeActive = true
            computedReason = "Manual override"
        } else if autoMode && awakePhysicalCount == 0 {
            shouldBeActive = true
            computedReason = physical.isEmpty ? "No physical display online" : "Physical display asleep/off"
        } else {
            shouldBeActive = false
            let names = physical.filter { $0.isOnline && !$0.isAsleep }.map(\.name).joined(separator: ", ")
            computedReason = names.isEmpty ? "Standby" : "Physical active (\(names))"
        }

        if shouldBeActive {
            let targetPreset = sessionAdaptivePreset ?? currentPreset
            let virtualAsleep = controller.displayID.map { CGDisplayIsAsleep($0) != 0 } ?? false
            if physical.isEmpty && (virtualAsleep || hasAsleepVirtualDisplay()) {
                sleepGuard.wakeHeadlessSubsystem()
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            let stillAsleep = controller.displayID.map { CGDisplayIsAsleep($0) != 0 } ?? false
            if stillAsleep {
                AppLog.write("Virtual display still asleep; recreating awake virtual display")
            }
            // Hold display-sleep prevention only when no physical monitor is awake.
            sleepGuard.setActive(awakePhysicalCount == 0)

            let activation = await controller.activate(preset: targetPreset, forceRecreate: stillAsleep)
            switch activation {
            case .failed:
                activeReason = "Failed to create virtual display (\(reason))"
            case .unchanged, .updatedInPlace:
                activeReason = computedReason
            case .createdNew(let newID):
                activeReason = computedReason
                // Sunshine caches CGMainDisplayID() once at startup in MacosInputState.
                // When a brand-new virtual display becomes active while physical monitors are off
                // and no active stream is in progress, refresh Sunshine so its input bounds
                // bind to the new displayID instead of clamping the cursor to (0, 0).
                if sunshineAutoRecover && awakePhysicalCount == 0 && !sunshineSessionActive && watchdog.isServiceInstalled {
                    AppLog.write("New virtual display id=\(newID) active with physical displays off; syncing Sunshine input displayID")
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    _ = await watchdog.restartService()
                }
            }
        } else {
            sleepGuard.setActive(false)
            if controller.isActive {
                controller.deactivate()
            }
            activeReason = computedReason
        }

        onStateChanged?(snapshot())
    }

    // MARK: - Display Introspection

    func snapshot() -> StatusSnapshot {
        StatusSnapshot(
            virtualActive: controller.isActive,
            virtualDisplayID: controller.displayID,
            autoMode: autoMode,
            manualOverride: manualOverride,
            sunshineSessionActive: sunshineSessionActive,
            adaptiveClientMode: adaptiveClientMode,
            sleepPhysicalOnStream: sleepPhysicalOnStream,
            sunshineAutoRecover: sunshineAutoRecover,
            swapSunshineCtrlCmd: swapSunshineCtrlCmd,
            fixSunshineCursor: fixSunshineCursor,
            accessibilityGranted: SunshineInputRemapper.isAccessibilityGranted(prompt: false),
            sunshineHealthy: watchdog.isHealthy,
            sunshineStatusText: watchdog.statusText,
            activeReason: activeReason,
            currentPreset: currentPreset,
            activePreset: controller.activePreset,
            physicalDisplays: inspectPhysicalDisplays()
        )
    }

    private func triggerDisplaySleep() async {
        await Task.detached(priority: .userInitiated) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            proc.arguments = ["displaysleepnow"]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try? proc.run()
            proc.waitUntilExit()
        }.value
    }

    private func hasAsleepVirtualDisplay() -> Bool {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        guard count > 0 else { return false }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.contains { CGDisplayIsAsleep($0) != 0 }
    }

    private func inspectPhysicalDisplays() -> [PhysicalDisplayInfo] {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        guard count > 0 else { return [] }

        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)

        let virtualID = controller.displayID
        var result: [PhysicalDisplayInfo] = []

        for id in ids {
            if id == virtualID { continue }
            let vendor = CGDisplayVendorNumber(id)
            let model = CGDisplayModelNumber(id)
            // Ignore macOS headless fallback ("unkn"/"virt") and software/virtual display vendors.
            if vendor == 0x756E6B6E || model == 0x76697274 ||
               vendor == 0xEEEE || (vendor == 2198 && model == 4119) || vendor == 0x3456 {
                continue
            }

            let screenName = NSScreen.screens.first(where: {
                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
            })?.localizedName ?? "Display \(id)"

            let mode = CGDisplayCopyDisplayMode(id)
            result.append(PhysicalDisplayInfo(
                displayID: id,
                name: screenName,
                isOnline: CGDisplayIsOnline(id) != 0,
                isAsleep: CGDisplayIsAsleep(id) != 0,
                isMain: CGDisplayIsMain(id) != 0,
                width: mode?.width ?? Int(CGDisplayPixelsWide(id)),
                height: mode?.height ?? Int(CGDisplayPixelsHigh(id))
            ))
        }
        return result
    }
}
