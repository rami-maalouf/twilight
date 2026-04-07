import Foundation
import WidgetKit

final class SleepSettings: ObservableObject {
    static let shared = SleepSettings()

    private let kOptimalSleepTime = "optimalSleepTime"
    private let kOptimalWakeTime = "optimalWakeTime"
    private let kOptimalSleepMinutes = "optimalSleepMinutes"
    private let kOptimalWakeMinutes = "optimalWakeMinutes"
    private let kSleepProfileId = "sleepProfileId"
    private let kIsOnboarded = "isOnboarded"
    private let kWindDownReminderEnabled = "windDownReminderEnabled"
    private let kHealthSyncEnabled = "healthSyncEnabled"
    private let kAutoTrackingMode = "autoTrackingMode"

    @Published var isOnboarded: Bool {
        didSet {
            UserDefaults.standard.set(isOnboarded, forKey: kIsOnboarded)
        }
    }

    var optimalSleepTime: Date {
        get {
            return dateFromMinutes(storedSleepMinutes())
        }
        set {
            objectWillChange.send()
            let minutes = minutesFromDate(newValue)
            UserDefaults.standard.set(minutes, forKey: kOptimalSleepMinutes)
            // Keep the legacy key populated for compatibility.
            UserDefaults.standard.set(dateFromMinutes(minutes), forKey: kOptimalSleepTime)
            SharedData.sharedOptimalSleepMinutes = minutes
        }
    }

    var optimalWakeTime: Date {
        get {
            return dateFromMinutes(storedWakeMinutes())
        }
        set {
            objectWillChange.send()
            let minutes = minutesFromDate(newValue)
            UserDefaults.standard.set(minutes, forKey: kOptimalWakeMinutes)
            // Keep the legacy key populated for compatibility.
            UserDefaults.standard.set(dateFromMinutes(minutes), forKey: kOptimalWakeTime)
            SharedData.sharedOptimalWakeMinutes = minutes
        }
    }

    var sleepProfileId: UUID? {
        get {
            guard let str = UserDefaults.standard.string(forKey: kSleepProfileId) else {
                return SharedData.sharedSleepProfileId
            }

            let profileId = UUID(uuidString: str)
            if SharedData.sharedSleepProfileId != profileId {
                SharedData.sharedSleepProfileId = profileId
            }
            return profileId
        }
        set {
            UserDefaults.standard.set(newValue?.uuidString, forKey: kSleepProfileId)
            SharedData.sharedSleepProfileId = newValue
            if #available(iOS 18.0, *) {
                ControlCenter.shared.reloadControls(ofKind: "SleepModeControlWidget")
            }
        }
    }

    /// Wind-down reminder 3 hours before sleep - defaults to true
    var windDownReminderEnabled: Bool {
        get {
            // Default to true if never set
            if UserDefaults.standard.object(forKey: kWindDownReminderEnabled) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: kWindDownReminderEnabled)
        }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: kWindDownReminderEnabled)
        }
    }

    var sleepGoalSeconds: TimeInterval {
        let calendar = Calendar.current
        let sleepComps = calendar.dateComponents([.hour, .minute], from: optimalSleepTime)
        let wakeComps  = calendar.dateComponents([.hour, .minute], from: optimalWakeTime)
        let sleepMins  = Double((sleepComps.hour ?? 22) * 60 + (sleepComps.minute ?? 0))
        let wakeMins   = Double((wakeComps.hour  ?? 7)  * 60 + (wakeComps.minute  ?? 0))
        var diffMins   = wakeMins - sleepMins
        if diffMins <= 0 { diffMins += 24 * 60 }
        return diffMins * 60
    }

    var healthSyncEnabled: Bool {
        get {
            UserDefaults.standard.bool(forKey: kHealthSyncEnabled)
        }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: kHealthSyncEnabled)
        }
    }

    var autoTrackingMode: AutoTrackingMode {
        get {
            guard
                let rawValue = UserDefaults.standard.string(forKey: kAutoTrackingMode),
                let mode = AutoTrackingMode(rawValue: rawValue)
            else {
                return .manual
            }
            return mode
        }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue.rawValue, forKey: kAutoTrackingMode)
            SharedData.sharedAutoTrackingMode = newValue.rawValue
            if newValue == .manual {
                SharedData.latestSleepInferenceSnapshotData = nil
            }
        }
    }

    private init() {
        self.isOnboarded = UserDefaults.standard.bool(forKey: kIsOnboarded)
        SharedData.sharedSleepProfileId = sleepProfileId

        // One-time migration from legacy Date-based storage.
        if UserDefaults.standard.object(forKey: kOptimalSleepMinutes) == nil,
           let legacySleep = UserDefaults.standard.object(forKey: kOptimalSleepTime) as? Date {
            UserDefaults.standard.set(minutesFromDate(legacySleep), forKey: kOptimalSleepMinutes)
        }

        if UserDefaults.standard.object(forKey: kOptimalWakeMinutes) == nil,
           let legacyWake = UserDefaults.standard.object(forKey: kOptimalWakeTime) as? Date {
            UserDefaults.standard.set(minutesFromDate(legacyWake), forKey: kOptimalWakeMinutes)
        }

        SharedData.sharedOptimalSleepMinutes = storedSleepMinutes()
        SharedData.sharedOptimalWakeMinutes = storedWakeMinutes()
        SharedData.sharedAutoTrackingMode = autoTrackingMode.rawValue
    }

    private func storedSleepMinutes() -> Int {
        let stored = UserDefaults.standard.object(forKey: kOptimalSleepMinutes) as? Int
        return clampedMinutes(stored ?? (22 * 60))
    }

    private func storedWakeMinutes() -> Int {
        let stored = UserDefaults.standard.object(forKey: kOptimalWakeMinutes) as? Int
        return clampedMinutes(stored ?? (7 * 60))
    }

    private func clampedMinutes(_ minutes: Int) -> Int {
        max(0, min((24 * 60) - 1, minutes))
    }

    private func minutesFromDate(_ date: Date) -> Int {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        return clampedMinutes((hour * 60) + minute)
    }

    private func dateFromMinutes(_ minutes: Int) -> Date {
        let clamped = clampedMinutes(minutes)
        let hour = clamped / 60
        let minute = clamped % 60
        return Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? Date()
    }
}
