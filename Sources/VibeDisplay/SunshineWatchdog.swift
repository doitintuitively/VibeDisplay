import Darwin
import Foundation

@MainActor
final class SunshineWatchdog {
    private(set) var isHealthy: Bool = false
    private(set) var statusText: String = "检测中..."

    private var consecutiveFailures: Int = 0
    private var lastAutoRecoverDate: Date = .distantPast
    private var isRestarting: Bool = false

    private static var launchAgentPath: String {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/sh.brew.sunshine.plist").path
    }

    var isServiceInstalled: Bool {
        FileManager.default.fileExists(atPath: Self.launchAgentPath)
    }

    func checkHealth(
        autoRecoverEnabled: Bool,
        physicalDisplaysAllOff: Bool,
        virtualDisplayActive: Bool
    ) async -> Bool {
        guard isServiceInstalled else {
            isHealthy = false
            statusText = "未安装 LaunchAgent"
            consecutiveFailures = 0
            return false
        }

        let portOpen = await Task.detached(priority: .utility) {
            Self.canConnectTCP(host: "127.0.0.1", port: 47984, timeoutMs: 800)
        }.value

        if portOpen {
            isHealthy = true
            statusText = "运行中 (端口 47984 正常)"
            consecutiveFailures = 0
            return true
        }

        consecutiveFailures += 1
        isHealthy = false
        statusText = "未响应 (端口 47984 不可达)"

        // Strictly only auto-recover when physical displays are all off/asleep AND virtual display is active.
        if autoRecoverEnabled && physicalDisplaysAllOff && virtualDisplayActive {
            let cooldownElapsed = Date().timeIntervalSince(lastAutoRecoverDate) >= 60.0
            if consecutiveFailures >= 2 && cooldownElapsed && !isRestarting {
                AppLog.write("Sunshine port 47984 unreachable while physical displays off (failures=\(consecutiveFailures)); auto-recovering...")
                lastAutoRecoverDate = Date()
                _ = await restartService()
            }
        } else {
            // Reset failure streak when physical display is awake so we never trigger immediately on sleep.
            if !physicalDisplaysAllOff {
                consecutiveFailures = 0
            }
        }

        return false
    }

    func restartService() async -> Bool {
        guard !isRestarting else { return false }
        guard isServiceInstalled else { return false }
        isRestarting = true
        statusText = "正在重启 Sunshine..."
        defer { isRestarting = false }

        let uid = getuid()
        let plistPath = Self.launchAgentPath
        let serviceTarget = "gui/\(uid)/sh.brew.sunshine"

        let result = await Task.detached(priority: .userInitiated) { () -> Bool in
            // If Sunshine is wedged, terminate unresponsive processes first before kickstarting.
            _ = Self.runCommand("/usr/bin/killall", arguments: ["-TERM", "sunshine"])
            usleep(600_000)
            if Self.canConnectTCP(host: "127.0.0.1", port: 47984, timeoutMs: 300) == false {
                _ = Self.runCommand("/usr/bin/killall", arguments: ["-KILL", "sunshine"])
                usleep(200_000)
            }

            // Ensure LaunchAgent is bootstrapped if not loaded, then kickstart.
            let kick = Self.runCommand("/bin/launchctl", arguments: ["kickstart", "-k", serviceTarget])
            if kick != 0 {
                _ = Self.runCommand("/bin/launchctl", arguments: ["bootstrap", "gui/\(uid)", plistPath])
                _ = Self.runCommand("/bin/launchctl", arguments: ["kickstart", "-k", serviceTarget])
            }

            // Wait up to 4 seconds for port 47984 to start listening.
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
            statusText = "运行中 (端口 47984 正常)"
            AppLog.write("Sunshine restarted and port 47984 is healthy")
        } else {
            isHealthy = false
            statusText = "重启后端口仍不可达"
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
