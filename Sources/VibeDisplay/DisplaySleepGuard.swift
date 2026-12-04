import Foundation
import IOKit.pwr_mgt

@MainActor
final class DisplaySleepGuard {
    private var assertionID: IOPMAssertionID = 0
    private var isHolding = false

    func setActive(_ active: Bool) {
        if active && !isHolding {
            var id: IOPMAssertionID = 0
            let reason = "VibeDisplay keeping headless virtual display awake for remote streaming" as CFString
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                reason,
                &id
            )
            if result == kIOReturnSuccess {
                assertionID = id
                isHolding = true
                AppLog.write("Acquired PreventUserIdleDisplaySleep assertion (id=\(id))")
            } else {
                AppLog.write("Failed to acquire display sleep assertion: \(result)")
            }
        } else if !active && isHolding {
            IOPMAssertionRelease(assertionID)
            AppLog.write("Released PreventUserIdleDisplaySleep assertion (id=\(assertionID))")
            assertionID = 0
            isHolding = false
        }
    }

    func wakeHeadlessSubsystem() {
        var activityID: IOPMAssertionID = 0
        let reason = "VibeDisplay waking headless virtual display" as CFString
        let res = IOPMAssertionDeclareUserActivity(reason, kIOPMUserActiveLocal, &activityID)
        if res == kIOReturnSuccess {
            AppLog.write("Declared user activity to wake headless display subsystem")
        }
    }
}
