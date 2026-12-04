import Foundation

public struct DisplayPreset: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let logicalWidth: Int
    public let logicalHeight: Int
    public let hiDPI: Bool
    public let refreshRate: Double

    public init(
        id: String,
        title: String,
        pixelWidth: Int,
        pixelHeight: Int,
        logicalWidth: Int,
        logicalHeight: Int,
        hiDPI: Bool = true,
        refreshRate: Double = 120.0
    ) {
        self.id = id
        self.title = title
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.logicalWidth = logicalWidth
        self.logicalHeight = logicalHeight
        self.hiDPI = hiDPI
        self.refreshRate = refreshRate
    }

    public var resolutionSummary: String {
        "\(logicalWidth)×\(logicalHeight) HiDPI (\(pixelWidth)×\(pixelHeight)px)"
    }

    public var aspectRatio: Double {
        guard pixelHeight > 0 else { return 1.0 }
        return Double(pixelWidth) / Double(pixelHeight)
    }

    public func matchesAspectRatio(width: Int, height: Int, tolerance: Double = 0.03) -> Bool {
        guard width > 0, height > 0 else { return false }
        let clientRatio = Double(width) / Double(height)
        return abs(clientRatio - aspectRatio) / aspectRatio <= tolerance
    }

    public static let builtInPresets: [DisplayPreset] = [
        DisplayPreset(
            id: "ipad13_full",
            title: "iPad Pro 13\" Native (4:3 · 1376×1032 HiDPI)",
            pixelWidth: 2752,
            pixelHeight: 2064,
            logicalWidth: 1376,
            logicalHeight: 1032,
            hiDPI: true,
            refreshRate: 120.0
        ),
        DisplayPreset(
            id: "ipad13_touch",
            title: "iPad Pro 13\" Touch Zoom (4:3 · 1152×864 HiDPI)",
            pixelWidth: 2304,
            pixelHeight: 1728,
            logicalWidth: 1152,
            logicalHeight: 864,
            hiDPI: true,
            refreshRate: 120.0
        ),
        DisplayPreset(
            id: "ipad13_large",
            title: "iPad Pro 13\" Large UI (4:3 · 1024×768 HiDPI)",
            pixelWidth: 2048,
            pixelHeight: 1536,
            logicalWidth: 1024,
            logicalHeight: 768,
            hiDPI: true,
            refreshRate: 120.0
        ),
        DisplayPreset(
            id: "ipad11_full",
            title: "iPad Pro 11\" Native (1210×834 HiDPI)",
            pixelWidth: 2420,
            pixelHeight: 1668,
            logicalWidth: 1210,
            logicalHeight: 834,
            hiDPI: true,
            refreshRate: 120.0
        ),
        DisplayPreset(
            id: "ipad13_wide",
            title: "16:9 Keyboard Space (1920×1080 HiDPI)",
            pixelWidth: 3840,
            pixelHeight: 2160,
            logicalWidth: 1920,
            logicalHeight: 1080,
            hiDPI: true,
            refreshRate: 120.0
        ),
        DisplayPreset(
            id: "qhd_hidpi",
            title: "16:9 QHD Scaled (1280×720 HiDPI)",
            pixelWidth: 2560,
            pixelHeight: 1440,
            logicalWidth: 1280,
            logicalHeight: 720,
            hiDPI: true,
            refreshRate: 120.0
        ),
        DisplayPreset(
            id: "ipad13_1610",
            title: "16:10 Workspace (1440×900 HiDPI)",
            pixelWidth: 2880,
            pixelHeight: 1800,
            logicalWidth: 1440,
            logicalHeight: 900,
            hiDPI: true,
            refreshRate: 120.0
        ),
        DisplayPreset(
            id: "ipad13_portrait",
            title: "iPad Pro 13\" Portrait (3:4 · 1032×1376 HiDPI)",
            pixelWidth: 2064,
            pixelHeight: 2752,
            logicalWidth: 1032,
            logicalHeight: 1376,
            hiDPI: true,
            refreshRate: 120.0
        )
    ]

    public static var customPresetsFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/vibedisplay/presets.json")
    }

    public static var allPresets: [DisplayPreset] {
        guard let data = try? Data(contentsOf: customPresetsFileURL),
              let custom = try? JSONDecoder().decode([DisplayPreset].self, from: data),
              !custom.isEmpty else {
            return builtInPresets
        }
        var merged = builtInPresets
        for item in custom {
            if let idx = merged.firstIndex(where: { $0.id == item.id }) {
                merged[idx] = item
            } else {
                merged.append(item)
            }
        }
        return merged
    }

    public static let defaultPreset: DisplayPreset = builtInPresets[0]

    private static let aliases: [String: String] = [
        "full": "ipad13_full",
        "touch": "ipad13_touch",
        "large": "ipad13_large",
        "ipad11": "ipad11_full",
        "wide": "ipad13_wide",
        "1080p": "ipad13_wide",
        "4k": "ipad13_wide",
        "qhd": "qhd_hidpi",
        "720p": "qhd_hidpi",
        "1610": "ipad13_1610",
        "portrait": "ipad13_portrait"
    ]

    public static func preset(for idOrAlias: String?) -> DisplayPreset? {
        guard let raw = idOrAlias?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !raw.isEmpty else { return nil }
        let resolvedID = aliases[raw] ?? raw
        return allPresets.first { $0.id.lowercased() == resolvedID }
    }

    public static func adaptive(clientWidth: Int, clientHeight: Int, fps: Double?) -> DisplayPreset? {
        guard clientWidth >= 640, clientHeight >= 480,
              clientWidth <= 7680, clientHeight <= 4320 else {
            return nil
        }

        let clampedRate: Double
        if let fps, fps >= 30, fps <= 120 {
            clampedRate = fps
        } else {
            clampedRate = 120.0
        }

        if let exact = allPresets.first(where: { $0.pixelWidth == clientWidth && $0.pixelHeight == clientHeight }) {
            return DisplayPreset(
                id: exact.id,
                title: exact.title,
                pixelWidth: exact.pixelWidth,
                pixelHeight: exact.pixelHeight,
                logicalWidth: exact.logicalWidth,
                logicalHeight: exact.logicalHeight,
                hiDPI: true,
                refreshRate: clampedRate
            )
        }

        let useDoubleCanvas = clientWidth < 2000 && clientHeight < 1400
        let canvasW = (useDoubleCanvas ? clientWidth * 2 : clientWidth) & ~1
        let canvasH = (useDoubleCanvas ? clientHeight * 2 : clientHeight) & ~1
        let logicalW = max((canvasW / 2) & ~1, 640)
        let logicalH = max((canvasH / 2) & ~1, 480)

        return DisplayPreset(
            id: "adaptive_\(canvasW)x\(canvasH)",
            title: "Adaptive Client (\(logicalW)×\(logicalH) HiDPI)",
            pixelWidth: canvasW,
            pixelHeight: canvasH,
            logicalWidth: logicalW,
            logicalHeight: logicalH,
            hiDPI: true,
            refreshRate: clampedRate
        )
    }
}
