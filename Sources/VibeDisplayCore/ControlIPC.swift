import Foundation

public enum VibeDisplayPaths {
    public static var appSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("VibeDisplay", isDirectory: true)
    }

    public static var socketPath: String {
        appSupportDirectory.appendingPathComponent("control.sock").path
    }
}

public enum ControlCommand: String, Codable, Sendable {
    case status
    case enable
    case disable
    case sunshineStart = "sunshine-start"
    case sunshineStop = "sunshine-stop"
    case setAuto = "set-auto"
    case setPreset = "set-preset"
    case setAdaptive = "set-adaptive"
    case setSleepPhysical = "set-sleep-physical"
    case setSunshineRecover = "set-sunshine-recover"
    case setSwapModifiers = "set-swap-modifiers"
    case setFixCursor = "set-fix-cursor"
    case restartSunshine = "restart-sunshine"
    case quit
}

public struct ControlRequest: Codable, Sendable {
    public let command: ControlCommand
    public let presetID: String?
    public let enabled: Bool?
    public let clientWidth: Int?
    public let clientHeight: Int?
    public let clientFPS: Double?

    public init(
        command: ControlCommand,
        presetID: String? = nil,
        enabled: Bool? = nil,
        clientWidth: Int? = nil,
        clientHeight: Int? = nil,
        clientFPS: Double? = nil
    ) {
        self.command = command
        self.presetID = presetID
        self.enabled = enabled
        self.clientWidth = clientWidth
        self.clientHeight = clientHeight
        self.clientFPS = clientFPS
    }
}

public struct PhysicalDisplayInfo: Codable, Sendable {
    public let displayID: UInt32
    public let name: String
    public let isOnline: Bool
    public let isAsleep: Bool
    public let isMain: Bool
    public let width: Int
    public let height: Int

    public init(
        displayID: UInt32,
        name: String,
        isOnline: Bool,
        isAsleep: Bool,
        isMain: Bool,
        width: Int,
        height: Int
    ) {
        self.displayID = displayID
        self.name = name
        self.isOnline = isOnline
        self.isAsleep = isAsleep
        self.isMain = isMain
        self.width = width
        self.height = height
    }
}

public struct StatusSnapshot: Codable, Sendable {
    public let virtualActive: Bool
    public let virtualDisplayID: UInt32?
    public let autoMode: Bool
    public let manualOverride: Bool
    public let sunshineSessionActive: Bool
    public let adaptiveClientMode: Bool
    public let sleepPhysicalOnStream: Bool
    public let sunshineAutoRecover: Bool
    public let swapSunshineCtrlCmd: Bool
    public let fixSunshineCursor: Bool
    public let accessibilityGranted: Bool
    public let sunshineHealthy: Bool
    public let sunshineStatusText: String
    public let activeReason: String
    public let currentPreset: DisplayPreset
    public let activePreset: DisplayPreset?
    public let physicalDisplays: [PhysicalDisplayInfo]

    public init(
        virtualActive: Bool,
        virtualDisplayID: UInt32?,
        autoMode: Bool,
        manualOverride: Bool,
        sunshineSessionActive: Bool,
        adaptiveClientMode: Bool,
        sleepPhysicalOnStream: Bool,
        sunshineAutoRecover: Bool,
        swapSunshineCtrlCmd: Bool,
        fixSunshineCursor: Bool,
        accessibilityGranted: Bool,
        sunshineHealthy: Bool,
        sunshineStatusText: String,
        activeReason: String,
        currentPreset: DisplayPreset,
        activePreset: DisplayPreset?,
        physicalDisplays: [PhysicalDisplayInfo]
    ) {
        self.virtualActive = virtualActive
        self.virtualDisplayID = virtualDisplayID
        self.autoMode = autoMode
        self.manualOverride = manualOverride
        self.sunshineSessionActive = sunshineSessionActive
        self.adaptiveClientMode = adaptiveClientMode
        self.sleepPhysicalOnStream = sleepPhysicalOnStream
        self.sunshineAutoRecover = sunshineAutoRecover
        self.swapSunshineCtrlCmd = swapSunshineCtrlCmd
        self.fixSunshineCursor = fixSunshineCursor
        self.accessibilityGranted = accessibilityGranted
        self.sunshineHealthy = sunshineHealthy
        self.sunshineStatusText = sunshineStatusText
        self.activeReason = activeReason
        self.currentPreset = currentPreset
        self.activePreset = activePreset
        self.physicalDisplays = physicalDisplays
    }
}

public struct ControlResponse: Codable, Sendable {
    public let ok: Bool
    public let message: String
    public let status: StatusSnapshot?

    public init(ok: Bool, message: String, status: StatusSnapshot? = nil) {
        self.ok = ok
        self.message = message
        self.status = status
    }
}
