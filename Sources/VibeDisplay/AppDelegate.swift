import AppKit
import Foundation
import VibeDisplayCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let monitor = DisplayMonitor()
    private var socketServer: SocketServer?
    private var statusItem: NSStatusItem!
    private var latestSnapshot: StatusSnapshot?
    private var sigtermSource: DispatchSourceSignal?
    private var sigintSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let bundleID = Bundle.main.bundleIdentifier ?? "io.github.doitintuitively.vibedisplay"
        let running = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == bundleID }
        if running.count > 1 {
            NSLog("[VibeDisplay] Another instance is already running, exiting.")
            NSApp.terminate(nil)
            return
        }

        LaunchAtLogin.migrateLegacyIfNeeded()
        setupSignalHandlers()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateMenuBarIcon(active: false)

        monitor.onStateChanged = { [weak self] snapshot in
            self?.latestSnapshot = snapshot
            self?.updateMenuBarIcon(active: snapshot.virtualActive)
            self?.rebuildMenu(snapshot: snapshot)
        }

        let server = SocketServer { [weak self] request in
            await self?.handleSocketRequest(request) ?? ControlResponse(ok: false, message: "App unavailable")
        }
        server.start()
        socketServer = server

        monitor.start()
        latestSnapshot = monitor.snapshot()
        if let snap = latestSnapshot {
            rebuildMenu(snapshot: snap)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        sigtermSource?.cancel()
        sigintSource?.cancel()
        socketServer?.stop()
        monitor.stop()
    }

    private func setupSignalHandlers() {
        signal(SIGTERM, SIG_IGN)
        signal(SIGINT, SIG_IGN)

        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler {
            NSApp.terminate(nil)
        }
        term.resume()
        sigtermSource = term

        let intr = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intr.setEventHandler {
            NSApp.terminate(nil)
        }
        intr.resume()
        sigintSource = intr
    }

    // MARK: - Socket IPC

    private func handleSocketRequest(_ req: ControlRequest) async -> ControlResponse {
        switch req.command {
        case .status:
            return ControlResponse(ok: true, message: "OK", status: monitor.snapshot())
        case .enable:
            let preset = DisplayPreset.preset(for: req.presetID)
            let snap = await monitor.setManualOverride(true, preset: preset)
            return ControlResponse(ok: snap.virtualActive, message: snap.activeReason, status: snap)
        case .disable:
            let snap = await monitor.setManualOverride(false)
            return ControlResponse(ok: true, message: snap.activeReason, status: snap)
        case .sunshineStart:
            let preset = DisplayPreset.preset(for: req.presetID)
            let snap = await monitor.sunshineStart(
                preset: preset,
                clientWidth: req.clientWidth,
                clientHeight: req.clientHeight,
                clientFPS: req.clientFPS
            )
            return ControlResponse(ok: snap.virtualActive, message: snap.activeReason, status: snap)
        case .sunshineStop:
            let snap = await monitor.sunshineStop()
            return ControlResponse(ok: true, message: snap.activeReason, status: snap)
        case .setAuto:
            let snap = await monitor.setAutoMode(req.enabled ?? true)
            return ControlResponse(ok: true, message: snap.activeReason, status: snap)
        case .setPreset:
            guard let preset = DisplayPreset.preset(for: req.presetID) else {
                return ControlResponse(ok: false, message: "Unknown preset id")
            }
            let snap = await monitor.setPreset(preset)
            return ControlResponse(ok: true, message: snap.activeReason, status: snap)
        case .setAdaptive:
            let snap = await monitor.setAdaptiveClientMode(req.enabled ?? true)
            return ControlResponse(ok: true, message: snap.activeReason, status: snap)
        case .setSleepPhysical:
            let snap = await monitor.setSleepPhysicalOnStream(req.enabled ?? true)
            return ControlResponse(ok: true, message: "Updated sleepPhysicalOnStream", status: snap)
        case .setSunshineRecover:
            let snap = await monitor.setSunshineAutoRecover(req.enabled ?? true)
            return ControlResponse(ok: true, message: "Updated sunshineAutoRecover", status: snap)
        case .setSwapModifiers:
            let enabled = req.enabled ?? true
            let snap = await monitor.setSwapSunshineCtrlCmd(enabled, promptIfNeeded: false)
            return ControlResponse(
                ok: !enabled || snap.accessibilityGranted,
                message: enabled && !snap.accessibilityGranted
                    ? "Enabled setting, waiting for Accessibility permission"
                    : "Updated swapSunshineCtrlCmd",
                status: snap
            )
        case .setFixCursor:
            let enabled = req.enabled ?? true
            let snap = await monitor.setFixSunshineCursor(enabled, promptIfNeeded: false)
            return ControlResponse(
                ok: !enabled || snap.accessibilityGranted,
                message: enabled && !snap.accessibilityGranted
                    ? "Enabled setting, waiting for Accessibility permission"
                    : "Updated fixSunshineCursor",
                status: snap
            )
        case .restartSunshine:
            let (ok, snap) = await monitor.restartSunshineService()
            return ControlResponse(ok: ok, message: snap.sunshineStatusText, status: snap)
        case .quit:
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 100_000_000)
                NSApp.terminate(nil)
            }
            return ControlResponse(ok: true, message: "Terminating VibeDisplay")
        }
    }

    // MARK: - Menu Bar UI

    private func updateMenuBarIcon(active: Bool) {
        guard let button = statusItem.button else { return }
        let symbolName = active ? "ipad.landscape" : "display"
        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "VibeDisplay") {
            image.isTemplate = true
            button.image = image
        } else {
            button.title = active ? "VD:ON" : "VD"
        }
        button.toolTip = active ? "VibeDisplay: Virtual Screen Active" : "VibeDisplay: Standby"
    }

    private func rebuildMenu(snapshot: StatusSnapshot) {
        let menu = NSMenu()

        let displayedPreset = snapshot.activePreset ?? snapshot.currentPreset
        let statusTitle = snapshot.virtualActive
            ? "Virtual Active · \(displayedPreset.resolutionSummary) · \(snapshot.activeReason)"
            : "Standby · \(snapshot.activeReason)"
        let statusItemHeader = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        statusItemHeader.isEnabled = false
        menu.addItem(statusItemHeader)

        if !snapshot.physicalDisplays.isEmpty {
            for phys in snapshot.physicalDisplays {
                let state = phys.isAsleep ? "Asleep" : "Awake"
                let item = NSMenuItem(
                    title: "Physical: \(phys.name) [\(state) · \(phys.width)×\(phys.height)]",
                    action: nil,
                    keyEquivalent: ""
                )
                item.isEnabled = false
                menu.addItem(item)
            }
        } else {
            let item = NSMenuItem(title: "Physical: None online", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }

        let sunshineHeader = NSMenuItem(title: "Sunshine: \(snapshot.sunshineStatusText)", action: nil, keyEquivalent: "")
        sunshineHeader.isEnabled = false
        menu.addItem(sunshineHeader)

        menu.addItem(.separator())

        let autoItem = NSMenuItem(
            title: "Auto Virtual Display When Physical Off",
            action: #selector(toggleAutoMode),
            keyEquivalent: ""
        )
        autoItem.target = self
        autoItem.state = snapshot.autoMode ? .on : .off
        menu.addItem(autoItem)

        let adaptiveItem = NSMenuItem(
            title: "Adapt Aspect Ratio to Moonlight Client",
            action: #selector(toggleAdaptiveMode),
            keyEquivalent: ""
        )
        adaptiveItem.target = self
        adaptiveItem.state = snapshot.adaptiveClientMode ? .on : .off
        menu.addItem(adaptiveItem)

        let sleepPhysItem = NSMenuItem(
            title: "Sleep Physical Display on Stream Start",
            action: #selector(toggleSleepPhysical),
            keyEquivalent: ""
        )
        sleepPhysItem.target = self
        sleepPhysItem.state = snapshot.sleepPhysicalOnStream ? .on : .off
        menu.addItem(sleepPhysItem)

        let recoverItem = NSMenuItem(
            title: "Auto-Sync/Recover Sunshine (Only When Display Off)",
            action: #selector(toggleSunshineRecover),
            keyEquivalent: ""
        )
        recoverItem.target = self
        recoverItem.state = snapshot.sunshineAutoRecover ? .on : .off
        menu.addItem(recoverItem)

        let swapTitle = (snapshot.swapSunshineCtrlCmd && !snapshot.accessibilityGranted)
            ? "Swap Ctrl ↔ Cmd for Sunshine Input (Needs Accessibility)"
            : "Swap Ctrl ↔ Cmd for Sunshine Input"
        let swapItem = NSMenuItem(
            title: swapTitle,
            action: #selector(toggleSwapModifiers),
            keyEquivalent: ""
        )
        swapItem.tag = 1001
        swapItem.target = self
        swapItem.state = snapshot.swapSunshineCtrlCmd ? .on : .off
        menu.addItem(swapItem)

        let cursorTitle = (snapshot.fixSunshineCursor && !snapshot.accessibilityGranted)
            ? "Fix Sunshine Disappearing Cursor (Needs Accessibility)"
            : "Fix Sunshine Disappearing Cursor"
        let cursorItem = NSMenuItem(
            title: cursorTitle,
            action: #selector(toggleFixCursor),
            keyEquivalent: ""
        )
        cursorItem.tag = 1002
        cursorItem.target = self
        cursorItem.state = snapshot.fixSunshineCursor ? .on : .off
        menu.addItem(cursorItem)

        if snapshot.sunshineSessionActive {
            let endSessionItem = NSMenuItem(
                title: "End Sunshine Session",
                action: #selector(endSunshineSession),
                keyEquivalent: ""
            )
            endSessionItem.target = self
            menu.addItem(endSessionItem)
        }

        let manualItem = NSMenuItem(
            title: "Force Virtual Display On",
            action: #selector(toggleManualOverride),
            keyEquivalent: ""
        )
        manualItem.target = self
        manualItem.state = snapshot.manualOverride ? .on : .off
        menu.addItem(manualItem)

        menu.addItem(.separator())

        let presetHeader = NSMenuItem(title: "HiDPI Resolution Presets", action: nil, keyEquivalent: "")
        presetHeader.isEnabled = false
        menu.addItem(presetHeader)

        for preset in DisplayPreset.allPresets {
            let item = NSMenuItem(title: preset.title, action: #selector(selectPreset(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset.id
            item.state = (preset.id == snapshot.currentPreset.id) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let restartSunshineItem = NSMenuItem(
            title: "Restart Sunshine Now",
            action: #selector(restartSunshine),
            keyEquivalent: ""
        )
        restartSunshineItem.target = self
        menu.addItem(restartSunshineItem)

        let loginItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = LaunchAtLogin.isEnabled ? .on : .off
        menu.addItem(loginItem)

        let quitItem = NSMenuItem(title: "Quit VibeDisplay", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.delegate = self
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        monitor.inputRemapper.refreshIfNeeded(
            swapCtrlCmd: monitor.swapSunshineCtrlCmd,
            fixCursor: monitor.fixSunshineCursor
        )
        let granted = SunshineInputRemapper.isAccessibilityGranted(prompt: false)
        if let swapItem = menu.item(withTag: 1001) {
            swapItem.state = monitor.swapSunshineCtrlCmd ? .on : .off
            swapItem.title = (monitor.swapSunshineCtrlCmd && !granted)
                ? "Swap Ctrl ↔ Cmd for Sunshine Input (Needs Accessibility)"
                : "Swap Ctrl ↔ Cmd for Sunshine Input"
        }
        if let cursorItem = menu.item(withTag: 1002) {
            cursorItem.state = monitor.fixSunshineCursor ? .on : .off
            cursorItem.title = (monitor.fixSunshineCursor && !granted)
                ? "Fix Sunshine Disappearing Cursor (Needs Accessibility)"
                : "Fix Sunshine Disappearing Cursor"
        }
    }

    @objc private func toggleAutoMode() {
        Task { @MainActor in
            _ = await monitor.setAutoMode(!monitor.autoMode)
        }
    }

    @objc private func toggleAdaptiveMode() {
        Task { @MainActor in
            _ = await monitor.setAdaptiveClientMode(!monitor.adaptiveClientMode)
        }
    }

    @objc private func toggleSleepPhysical() {
        Task { @MainActor in
            _ = await monitor.setSleepPhysicalOnStream(!monitor.sleepPhysicalOnStream)
        }
    }

    @objc private func toggleSunshineRecover() {
        Task { @MainActor in
            _ = await monitor.setSunshineAutoRecover(!monitor.sunshineAutoRecover)
        }
    }

    @objc private func toggleSwapModifiers() {
        Task { @MainActor in
            _ = await monitor.setSwapSunshineCtrlCmd(!monitor.swapSunshineCtrlCmd, promptIfNeeded: true)
        }
    }

    @objc private func toggleFixCursor() {
        Task { @MainActor in
            _ = await monitor.setFixSunshineCursor(!monitor.fixSunshineCursor, promptIfNeeded: true)
        }
    }

    @objc private func endSunshineSession() {
        Task { @MainActor in
            _ = await monitor.sunshineStop()
        }
    }

    @objc private func toggleManualOverride() {
        Task { @MainActor in
            _ = await monitor.setManualOverride(!monitor.manualOverride)
        }
    }

    @objc private func selectPreset(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let preset = DisplayPreset.preset(for: id) else { return }
        Task { @MainActor in
            _ = await monitor.setPreset(preset)
        }
    }

    @objc private func restartSunshine() {
        Task { @MainActor in
            _ = await monitor.restartSunshineService()
        }
    }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLogin.setEnabled(!LaunchAtLogin.isEnabled)
        if let snap = latestSnapshot {
            rebuildMenu(snapshot: snap)
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
