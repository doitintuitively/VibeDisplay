import AppKit
import CVirtualDisplay
@preconcurrency import CoreGraphics
import Foundation
import VibeDisplayCore

extension CGVirtualDisplayDescriptor: @unchecked @retroactive Sendable {}
extension CGVirtualDisplaySettings: @unchecked @retroactive Sendable {}
extension CGVirtualDisplay: @unchecked @retroactive Sendable {}

@MainActor
final class VirtualDisplayController {
    private static let maxCanvasWidth: UInt32 = 3840
    private static let maxCanvasHeight: UInt32 = 2752

    private var activeDisplay: CGVirtualDisplay?
    private var adoptedOrphanID: CGDirectDisplayID?
    private(set) var activePreset: DisplayPreset?

    var isActive: Bool {
        displayID != nil
    }

    var displayID: CGDirectDisplayID? {
        if let id = activeDisplay?.displayID, id != kCGNullDirectDisplay {
            return id
        }
        return adoptedOrphanID
    }

    enum ActivationResult {
        case failed
        case unchanged
        case updatedInPlace(CGDirectDisplayID)
        case createdNew(CGDirectDisplayID)
    }

    func activate(preset: DisplayPreset, forceRecreate: Bool = false) async -> ActivationResult {
        if forceRecreate, isActive {
            deactivate()
            try? await Task.sleep(nanoseconds: 400_000_000)
        }

        if let existing = activeDisplay, activePreset == preset, existing.displayID != kCGNullDirectDisplay {
            return .unchanged
        }

        // Update existing virtual display in-place via apply(_:) so its CGDirectDisplayID
        // never changes (keeping Sunshine's cached MacosInputState displayID valid).
        if let existing = activeDisplay, existing.displayID != kCGNullDirectDisplay {
            let settings = buildSettings(for: preset)
            let updated = await AsyncTimeout.run(seconds: 8.0, fallback: false) {
                existing.apply(settings)
            }
            if updated {
                activePreset = preset
                AppLog.write("Updated virtual display id=\(existing.displayID) in-place to \(preset.resolutionSummary)")
                return .updatedInPlace(existing.displayID)
            }
            deactivate()
            try? await Task.sleep(nanoseconds: 400_000_000)
        }

        // Check if an existing VibeDisplay virtual screen is already online and awake.
        if !forceRecreate, let existingID = findExistingVibeDisplayID(matching: preset),
           CGDisplayIsAsleep(existingID) == 0 {
            adoptedOrphanID = existingID
            activePreset = preset
            AppLog.write("Adopted existing online virtual display id=\(existingID) (\(preset.resolutionSummary))")
            return .unchanged
        }

        let candidateSerials: [UInt32] = [0x5642, UInt32.random(in: 0x10000...0x7FFF_FFFF)]
        var createdDisplay: CGVirtualDisplay?
        for serial in candidateSerials {
            let descriptor = CGVirtualDisplayDescriptor()
            let ppi: Double = 220.0
            descriptor.sizeInMillimeters = CGSize(
                width: Double(preset.pixelWidth) / ppi * 25.4,
                height: Double(preset.pixelHeight) / ppi * 25.4
            )
            // Use ceiling bounds covering all presets so future preset switches happen in-place.
            descriptor.maxPixelsWide = max(Self.maxCanvasWidth, UInt32(preset.pixelWidth))
            descriptor.maxPixelsHigh = max(Self.maxCanvasHeight, UInt32(preset.pixelHeight))
            descriptor.name = "VibeDisplay Virtual"
            descriptor.vendorID = 0xEEEE
            descriptor.productID = 0x0002
            descriptor.serialNum = serial
            descriptor.queue = DispatchQueue.main

            if let vd = CGVirtualDisplay(descriptor: descriptor) {
                createdDisplay = vd
                if serial != 0x5642 {
                    AppLog.write("Used fallback serialNum=0x\(String(serial, radix: 16))")
                }
                break
            }
        }

        guard let virtualDisplay = createdDisplay else {
            AppLog.write("Failed to instantiate CGVirtualDisplay")
            return .failed
        }

        let settings = buildSettings(for: preset)
        let applied = await AsyncTimeout.run(seconds: 8.0, fallback: false) {
            virtualDisplay.apply(settings)
        }

        guard applied, virtualDisplay.displayID != kCGNullDirectDisplay else {
            AppLog.write("CGVirtualDisplay applySettings failed or invalid displayID")
            return .failed
        }

        adoptedOrphanID = nil
        activeDisplay = virtualDisplay
        activePreset = preset

        let newID = virtualDisplay.displayID
        if let m = CGDisplayCopyDisplayMode(newID) {
            AppLog.write("Created virtual display id=\(newID): \(m.width)x\(m.height) (px \(m.pixelWidth)x\(m.pixelHeight) @ \(Int(m.refreshRate))Hz), isMain=\(CGDisplayIsMain(newID) != 0)")
        } else {
            AppLog.write("Created virtual display id=\(newID) (\(preset.resolutionSummary))")
        }

        return .createdNew(newID)
    }

    func deactivate() {
        adoptedOrphanID = nil
        guard let existing = activeDisplay else { return }
        let oldID = existing.displayID
        activeDisplay = nil
        activePreset = nil
        AppLog.write("Destroyed virtual display id=\(oldID)")
    }

    private func findExistingVibeDisplayID(matching preset: DisplayPreset) -> CGDirectDisplayID? {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        guard count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        for id in ids {
            if CGDisplayVendorNumber(id) == 0xEEEE && CGDisplayModelNumber(id) == 0x0002 {
                if let mode = CGDisplayCopyDisplayMode(id),
                   mode.pixelWidth == preset.pixelWidth,
                   mode.pixelHeight == preset.pixelHeight {
                    return id
                }
            }
        }
        return nil
    }

    private func buildSettings(for preset: DisplayPreset) -> CGVirtualDisplaySettings {
        let settings = CGVirtualDisplaySettings()
        settings.hiDPI = preset.hiDPI

        var modes: [CGVirtualDisplayMode] = []
        let rates: [Double] = preset.refreshRate < 90.0 ? [60.0, 120.0] : [120.0, 60.0]
        for rate in rates {
            if preset.hiDPI {
                modes.append(CGVirtualDisplayMode(
                    width: UInt(preset.logicalWidth),
                    height: UInt(preset.logicalHeight),
                    refreshRate: rate
                ))
            }
            modes.append(CGVirtualDisplayMode(
                width: UInt(preset.pixelWidth),
                height: UInt(preset.pixelHeight),
                refreshRate: rate
            ))
        }
        settings.modes = modes
        return settings
    }
}
