import Darwin
import Foundation
import VibeDisplayCore

func printUsage() {
    let text = """
    Usage: vibedisplayctl <command> [arg]

    Commands:
      status                    Show VibeDisplay, physical monitor, and Sunshine health (JSON)
      on [preset]               Force virtual display ON
      off                       Release manual virtual display override
      sunshine-start [preset]   Start Sunshine session (auto-reads SUNSHINE_CLIENT_WIDTH/HEIGHT/FPS)
      sunshine-stop             End Sunshine session override
      auto <on|off>             Enable/disable auto virtual display when physical monitor is off
      adaptive <on|off>         Enable/disable Moonlight client aspect-ratio adaptation
      sleep-physical <on|off>   Enable/disable sleeping physical monitor when stream starts
      sunshine-recover <on|off> Enable/disable auto-restarting Sunshine when physical monitor is off
      swap-sunshine-modifiers <on|off>  Swap Ctrl<->Cmd only for Sunshine keyboard events (optional)
      fix-sunshine-cursor <on|off>      Reveal cursor after Sunshine moves following typing/IME switch (optional)
      restart-sunshine          Restart Sunshine LaunchAgent service immediately
      preset <id|alias>         Switch preset: full | touch | large | ipad11 | wide | qhd | 1610 | portrait
      quit                      Quit VibeDisplay cleanly
    """
    print(text)
}

func sendRequest(_ request: ControlRequest) -> ControlResponse? {
    let socketPath = VibeDisplayPaths.socketPath
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    defer { close(fd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
    let pathBytes = socketPath.utf8CString
    guard pathBytes.count <= maxLen else { return nil }

    withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
        ptr.withMemoryRebound(to: CChar.self, capacity: maxLen) { dst in
            pathBytes.withUnsafeBufferPointer { src in
                if let base = src.baseAddress {
                    strncpy(dst, base, maxLen - 1)
                }
            }
        }
    }

    let connectResult = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
            Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connectResult == 0 else { return nil }

    guard let payload = try? JSONEncoder().encode(request) else { return nil }
    let sent = payload.withUnsafeBytes { raw -> Int in
        guard let base = raw.baseAddress else { return -1 }
        return write(fd, base, payload.count)
    }
    guard sent == payload.count else { return nil }

    var responseData = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while true {
        let count = read(fd, &buffer, buffer.count)
        if count > 0 {
            responseData.append(contentsOf: buffer[0..<count])
            if buffer[0..<count].contains(0x0A) { break }
        } else {
            break
        }
    }
    return try? JSONDecoder().decode(ControlResponse.self, from: responseData)
}

func parseBoolArg(_ raw: String?) -> Bool {
    guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return true }
    return s != "off" && s != "0" && s != "false" && s != "no"
}

let args = Array(CommandLine.arguments.dropFirst())
guard let cmd = args.first else {
    printUsage()
    exit(1)
}

let arg1 = args.count > 1 ? args[1] : nil
let env = ProcessInfo.processInfo.environment
let request: ControlRequest

switch cmd {
case "status":
    request = ControlRequest(command: .status)
case "on", "enable":
    request = ControlRequest(command: .enable, presetID: arg1)
case "off", "disable":
    request = ControlRequest(command: .disable)
case "sunshine-start":
    let w = env["SUNSHINE_CLIENT_WIDTH"].flatMap(Int.init)
    let h = env["SUNSHINE_CLIENT_HEIGHT"].flatMap(Int.init)
    let fps = env["SUNSHINE_CLIENT_FPS"].flatMap(Double.init)
    request = ControlRequest(
        command: .sunshineStart,
        presetID: arg1,
        clientWidth: w,
        clientHeight: h,
        clientFPS: fps
    )
case "sunshine-stop":
    request = ControlRequest(command: .sunshineStop)
case "auto":
    request = ControlRequest(command: .setAuto, enabled: parseBoolArg(arg1))
case "adaptive":
    request = ControlRequest(command: .setAdaptive, enabled: parseBoolArg(arg1))
case "sleep-physical":
    request = ControlRequest(command: .setSleepPhysical, enabled: parseBoolArg(arg1))
case "sunshine-recover":
    request = ControlRequest(command: .setSunshineRecover, enabled: parseBoolArg(arg1))
case "swap-sunshine-modifiers":
    request = ControlRequest(command: .setSwapModifiers, enabled: parseBoolArg(arg1))
case "fix-sunshine-cursor":
    request = ControlRequest(command: .setFixCursor, enabled: parseBoolArg(arg1))
case "restart-sunshine":
    request = ControlRequest(command: .restartSunshine)
case "preset":
    guard let arg1 else {
        printUsage()
        exit(1)
    }
    request = ControlRequest(command: .setPreset, presetID: arg1)
case "quit":
    request = ControlRequest(command: .quit)
case "-h", "--help", "help":
    printUsage()
    exit(0)
default:
    printUsage()
    exit(1)
}

guard let response = sendRequest(request) else {
    fputs("Warning: Could not connect to VibeDisplay at \(VibeDisplayPaths.socketPath).\n", stderr)
    if request.command == .sunshineStart || request.command == .sunshineStop {
        exit(0)
    }
    exit(2)
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
if let data = try? encoder.encode(response), let text = String(data: data, encoding: .utf8) {
    print(text)
}
exit(response.ok ? 0 : 1)
