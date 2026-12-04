import Foundation

enum LaunchAtLogin {
    static let label = "io.github.doitintuitively.vibedisplay"
    private static let legacyLabel = "com.jason.vibedisplay"

    private static var launchAgentsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
    }

    private static var plistURL: URL {
        launchAgentsDir.appendingPathComponent("\(label).plist")
    }

    private static var legacyPlistURL: URL {
        launchAgentsDir.appendingPathComponent("\(legacyLabel).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func migrateLegacyIfNeeded() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: legacyPlistURL.path) else { return }
        if !fm.fileExists(atPath: plistURL.path) {
            setEnabled(true)
        }
        try? fm.removeItem(at: legacyPlistURL)
    }

    static func setEnabled(_ enabled: Bool) {
        try? FileManager.default.removeItem(at: legacyPlistURL)
        if enabled {
            let execPath = Bundle.main.executablePath ?? "/Applications/VibeDisplay.app/Contents/MacOS/VibeDisplay"
            let plist: [String: Any] = [
                "Label": label,
                "ProgramArguments": [execPath],
                "RunAtLoad": true,
                "KeepAlive": ["SuccessfulExit": false],
                "LimitLoadToSessionType": ["Aqua"]
            ]
            try? FileManager.default.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true)
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: plistURL)
            }
        } else {
            try? FileManager.default.removeItem(at: plistURL)
        }
    }
}
