import Darwin
import Foundation

@MainActor
final class SunshineWatchdog {
    private(set) var isHealthy: Bool = false
    private(set) var statusText: String = "Checking..."

    private var consecutiveFailures: Int = 0
    private var lastAutoRecoverDate: Date = .distantPast
    private var isRestarting: Bool = false

    private enum SunshineInstall {
        case launchAgent(label: String, plistPath: String)
        case appBundle(path: String)
    }

    private func detectInstall() -> SunshineInstall? {
        let fm = FileManager.default
        let launchAgents = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
        for label in ["sh.brew.sunshine", "sh.brew.sunshine-beta"] {
            let plistPath = launchAgents.appendingPathComponent("\(label).plist").path
            if fm.fileExists(atPath: plistPath) {
                return .launchAgent(label: label, plistPath: plistPath)
            }
        }

        let userApps = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Sunshine.app").path
        for appPath in ["/Applications/Sunshine.app", userApps] {
            if fm.fileExists(atPath: appPath) {
                return .appBundle(path: appPath)
            }
        }
        return nil
    }

    enum ClientState: Equatable {
        case connected
        case disconnected
        case noEvents
        case unavailable
    }

    var isServiceInstalled: Bool {
        detectInstall() != nil
    }

    nonisolated static func currentClientState(
        logURL: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/sunshine/sunshine.log"),
        maxTailBytes: UInt64 = 256 * 1024
    ) -> ClientState {
        guard let handle = try? FileHandle(forReadingFrom: logURL) else {
            return .unavailable
        }
        defer { try? handle.close() }

        let fileSize: UInt64
        do {
            fileSize = try handle.seekToEnd()
        } catch {
            return .unavailable
        }

        let startOffset = fileSize > maxTailBytes ? (fileSize - maxTailBytes) : 0
        do {
            try handle.seek(toOffset: startOffset)
            guard let data = try handle.readToEnd() else {
                return .unavailable
            }
            let text = String(decoding: data, as: UTF8.self)
            for line in text.split(whereSeparator: \.isNewline).reversed() {
                if line.contains("Info: CLIENT CONNECTED") {
                    return .connected
                }
                if line.contains("Info: CLIENT DISCONNECTED") {
                    return .disconnected
                }
            }
            return fileSize <= maxTailBytes ? .noEvents : .unavailable
        } catch {
            return .unavailable
        }
    }

    func currentClientState() -> ClientState {
        Self.currentClientState()
    }

    func checkHealth(
        autoRecoverEnabled: Bool,
        physicalDisplaysAllOff: Bool,
        virtualDisplayActive: Bool
    ) async -> Bool {
        guard isServiceInstalled else {
            isHealthy = false
            statusText = "Not Installed"
            consecutiveFailures = 0
            return false
        }

        let portOpen = await Task.detached(priority: .utility) {
            Self.canConnectTCP(host: "127.0.0.1", port: 47984, timeoutMs: 800)
        }.value

        if portOpen {
            isHealthy = true
            statusText = "Running (port 47984 OK)"
            consecutiveFailures = 0
            return true
        }

        consecutiveFailures += 1
        isHealthy = false
        statusText = "Unreachable (port 47984)"

        // Strictly only auto-recover when physical displays are all off/asleep AND virtual display is active.
        if autoRecoverEnabled && physicalDisplaysAllOff && virtualDisplayActive {
            let cooldownElapsed = Date().timeIntervalSince(lastAutoRecoverDate) >= 60.0
            if consecutiveFailures >= 2 && cooldownElapsed && !isRestarting {
                AppLog.write("Sunshine port 47984 unreachable while physical displays off (failures=\(consecutiveFailures)); auto-recovering...")
                lastAutoRecoverDate = Date()
                _ = await restartService()
            }
        } else {
            if !physicalDisplaysAllOff {
                consecutiveFailures = 0
            }
        }

        return false
    }

    func restartService() async -> Bool {
        guard !isRestarting else { return false }
        guard let install = detectInstall() else { return false }
        isRestarting = true
        statusText = "Restarting Sunshine..."
        defer { isRestarting = false }

        let uid = getuid()

        let result = await Task.detached(priority: .userInitiated) { () -> Bool in
            _ = Self.runCommand("/usr/bin/killall", arguments: ["-TERM", "sunshine"])
            usleep(600_000)
            if Self.canConnectTCP(host: "127.0.0.1", port: 47984, timeoutMs: 300) == false {
                _ = Self.runCommand("/usr/bin/killall", arguments: ["-KILL", "sunshine"])
                usleep(200_000)
            }

            switch install {
            case .launchAgent(let label, let plistPath):
                let serviceTarget = "gui/\(uid)/\(label)"
                let kick = Self.runCommand("/bin/launchctl", arguments: ["kickstart", "-k", serviceTarget])
                if kick != 0 {
                    _ = Self.runCommand("/bin/launchctl", arguments: ["bootstrap", "gui/\(uid)", plistPath])
                    _ = Self.runCommand("/bin/launchctl", arguments: ["kickstart", "-k", serviceTarget])
                }
            case .appBundle(let path):
                _ = Self.runCommand("/usr/bin/open", arguments: ["-gj", "-a", path])
            }

            for _ in 0..<16 {
                usleep(250_000)
                if Self.canConnectTCP(host: "127.0.0.1", port: 47984, timeoutMs: 400) {
                    return true
                }
            }
            return false
        }.value

        if result {
            isHealthy = true
            consecutiveFailures = 0
            statusText = "Running (port 47984 OK)"
            AppLog.write("Sunshine restarted and port 47984 is healthy")
        } else {
            isHealthy = false
            statusText = "Restarted (port unreachable)"
            AppLog.write("Sunshine restart finished but port 47984 is still unreachable")
        }
        return result
    }

    nonisolated private static func runCommand(_ path: String, arguments: [String]) -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = arguments
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus
        } catch {
            return -1
        }
    }

    nonisolated private static func canConnectTCP(host: String, port: UInt16, timeoutMs: Int32) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, host, &addr.sin_addr)

        let res = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }

        if res == 0 {
            return true
        }
        if errno != EINPROGRESS {
            return false
        }

        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let pollRes = Darwin.poll(&pfd, 1, timeoutMs)
        guard pollRes > 0, (pfd.revents & Int16(POLLOUT)) != 0 else {
            return false
        }

        var soError: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        if getsockopt(fd, SOL_SOCKET, SO_ERROR, &soError, &len) == 0 {
            return soError == 0
        }
        return false
    }
}
