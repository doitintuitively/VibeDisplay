import Darwin
import Foundation
import VibeDisplayCore

final class SocketServer {
    private let socketPath: String
    private let handler: @Sendable (ControlRequest) async -> ControlResponse
    private var listenFD: Int32 = -1
    private var acceptSource: DispatchSourceRead?
    private let queue = DispatchQueue(label: "io.github.doitintuitively.vibedisplay.socket")

    init(socketPath: String = VibeDisplayPaths.socketPath,
         handler: @escaping @Sendable (ControlRequest) async -> ControlResponse) {
        self.socketPath = socketPath
        self.handler = handler
    }

    func start() {
        let dir = URL(fileURLWithPath: socketPath).deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        unlink(socketPath)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            NSLog("[VibeDisplay] Failed to create UNIX socket: %d", errno)
            return
        }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        let pathBytes = socketPath.utf8CString
        guard pathBytes.count <= maxLen else {
            close(fd)
            NSLog("[VibeDisplay] Socket path too long")
            return
        }

        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: maxLen) { dst in
                pathBytes.withUnsafeBufferPointer { src in
                    if let base = src.baseAddress {
                        strncpy(dst, base, maxLen - 1)
                    }
                }
            }
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else {
            NSLog("[VibeDisplay] Failed to bind UNIX socket: %d", errno)
            close(fd)
            return
        }

        chmod(socketPath, 0o600)
        guard listen(fd, 8) == 0 else {
            NSLog("[VibeDisplay] Failed to listen on UNIX socket: %d", errno)
            close(fd)
            return
        }

        listenFD = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            self?.acceptConnection()
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.listenFD, fd >= 0 {
                close(fd)
                self?.listenFD = -1
            }
        }
        acceptSource = source
        source.resume()
        NSLog("[VibeDisplay] Control socket listening at %@", socketPath)
    }

    func stop() {
        acceptSource?.cancel()
        acceptSource = nil
        unlink(socketPath)
    }

    private func acceptConnection() {
        guard listenFD >= 0 else { return }
        let clientFD = accept(listenFD, nil, nil)
        guard clientFD >= 0 else { return }

        queue.async { [handler] in
            var buffer = [UInt8](repeating: 0, count: 4096)
            let bytesRead = read(clientFD, &buffer, buffer.count)
            guard bytesRead > 0 else {
                close(clientFD)
                return
            }

            let data = Data(buffer[0..<bytesRead])
            guard let request = try? JSONDecoder().decode(ControlRequest.self, from: data) else {
                let errResp = ControlResponse(ok: false, message: "Invalid JSON request")
                if let out = try? JSONEncoder().encode(errResp) {
                    out.withUnsafeBytes { raw in
                        if let base = raw.baseAddress {
                            _ = write(clientFD, base, out.count)
                        }
                    }
                }
                close(clientFD)
                return
            }

            Task {
                let response = await handler(request)
                if let out = try? JSONEncoder().encode(response) {
                    var payload = out
                    payload.append(0x0A)
                    payload.withUnsafeBytes { raw in
                        if let base = raw.baseAddress {
                            _ = write(clientFD, base, payload.count)
                        }
                    }
                }
                close(clientFD)
            }
        }
    }
}
