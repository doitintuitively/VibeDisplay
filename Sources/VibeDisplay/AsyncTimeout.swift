import Foundation

enum AsyncTimeout {
    static func run<T: Sendable>(
        seconds: Double,
        fallback: T,
        operation: @escaping @Sendable () -> T
    ) async -> T {
        await withCheckedContinuation { continuation in
            let lock = NSLock()
            var resumed = false

            DispatchQueue.global(qos: .userInitiated).async {
                let result = operation()
                lock.lock()
                let shouldResume = !resumed
                resumed = true
                lock.unlock()
                if shouldResume {
                    continuation.resume(returning: result)
                }
            }

            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
                lock.lock()
                let shouldResume = !resumed
                resumed = true
                lock.unlock()
                if shouldResume {
                    AppLog.write("Operation timed out after \(String(format: "%.1f", seconds))s")
                    continuation.resume(returning: fallback)
                }
            }
        }
    }
}
