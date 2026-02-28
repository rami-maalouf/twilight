import Foundation
import SwiftData

final class SleepSettings: ObservableObject {
    static let shared = SleepSettings()

    private let kOptimalSleepTime = "optimalSleepTime"
    private let kOptimalWakeTime = "optimalWakeTime"
    private let kOptimalSleepMinutes = "optimalSleepMinutes"
    private let kOptimalWakeMinutes = "optimalWakeMinutes"
    private let kSleepProfileId = "sleepProfileId"
    private let kIsOnboarded = "isOnboarded"
    private let kWindDownReminderEnabled = "windDownReminderEnabled"
    private let kLegacySessionTimeZoneIdentifier = "legacySessionTimeZoneIdentifier"
    private let kLegacySessionTimeZoneRepairVersion = "legacySessionTimeZoneRepairVersion"
    private let legacySessionTimeZoneRepairVersion = 1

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
            let minutes = minutesFromDate(newValue)
            UserDefaults.standard.set(minutes, forKey: kOptimalSleepMinutes)
            // Keep the legacy key populated for compatibility.
            UserDefaults.standard.set(dateFromMinutes(minutes), forKey: kOptimalSleepTime)
        }
    }

    var optimalWakeTime: Date {
        get {
            return dateFromMinutes(storedWakeMinutes())
        }
        set {
            let minutes = minutesFromDate(newValue)
            UserDefaults.standard.set(minutes, forKey: kOptimalWakeMinutes)
            // Keep the legacy key populated for compatibility.
            UserDefaults.standard.set(dateFromMinutes(minutes), forKey: kOptimalWakeTime)
        }
    }

    var sleepProfileId: UUID? {
        get {
            guard let str = UserDefaults.standard.string(forKey: kSleepProfileId) else { return nil }
            return UUID(uuidString: str)
        }
        set {
            UserDefaults.standard.set(newValue?.uuidString, forKey: kSleepProfileId)
        }
    }

    var legacySessionTimeZoneIdentifier: String? {
        get {
            UserDefaults.standard.string(forKey: kLegacySessionTimeZoneIdentifier)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: kLegacySessionTimeZoneIdentifier)
        }
    }

    var legacySessionTimeZone: TimeZone? {
        guard let identifier = legacySessionTimeZoneIdentifier else { return nil }
        return TimeZone(identifier: identifier)
    }

    var shouldRunLegacySessionTimeZoneRepair: Bool {
        UserDefaults.standard.integer(forKey: kLegacySessionTimeZoneRepairVersion)
            < legacySessionTimeZoneRepairVersion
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
            UserDefaults.standard.set(newValue, forKey: kWindDownReminderEnabled)
        }
    }

    private init() {
        self.isOnboarded = UserDefaults.standard.bool(forKey: kIsOnboarded)

        // One-time migration from legacy Date-based storage.
        if UserDefaults.standard.object(forKey: kOptimalSleepMinutes) == nil,
           let legacySleep = UserDefaults.standard.object(forKey: kOptimalSleepTime) as? Date {
            UserDefaults.standard.set(minutesFromDate(legacySleep), forKey: kOptimalSleepMinutes)
        }

        if UserDefaults.standard.object(forKey: kOptimalWakeMinutes) == nil,
           let legacyWake = UserDefaults.standard.object(forKey: kOptimalWakeTime) as? Date {
            UserDefaults.standard.set(minutesFromDate(legacyWake), forKey: kOptimalWakeMinutes)
        }
    }

    /// Resolves and caches a legacy timezone for sessions recorded before explicit capture existed.
    func resolveLegacySessionTimeZoneIfNeeded(from sessions: [BlockedProfileSession]) {
        guard legacySessionTimeZoneIdentifier == nil else { return }

        let legacySessions = sessions
            .filter { !$0.hasCapturedTimeZone && $0.endTime != nil && $0.isValidSession }
            .sorted { $0.startTime > $1.startTime }

        if legacySessions.isEmpty {
            legacySessionTimeZoneIdentifier = TimeZone.current.identifier
            return
        }

        let inferred = inferLegacySessionTimeZoneIdentifier(from: legacySessions)
        legacySessionTimeZoneIdentifier = inferred ?? TimeZone.current.identifier
        objectWillChange.send()
    }

    func markLegacySessionTimeZoneRepairCompleted() {
        UserDefaults.standard.set(
            legacySessionTimeZoneRepairVersion,
            forKey: kLegacySessionTimeZoneRepairVersion
        )
    }

    /// Manual override for support/recovery flows.
    func overrideLegacySessionTimeZoneIdentifier(_ identifier: String) {
        legacySessionTimeZoneIdentifier = identifier
        UserDefaults.standard.set(0, forKey: kLegacySessionTimeZoneRepairVersion)
        objectWillChange.send()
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

    private func inferLegacySessionTimeZoneIdentifier(
        from sessions: [BlockedProfileSession]
    ) -> String? {
        let targetSleepMinutes = minutesFromDate(optimalSleepTime)
        let targetWakeMinutes = minutesFromDate(optimalWakeTime)
        let sample = Array(sessions.prefix(120))

        var bestIdentifier: String?
        var bestScore = Double.greatestFiniteMagnitude

        for identifier in TimeZone.knownTimeZoneIdentifiers {
            guard let timeZone = TimeZone(identifier: identifier) else { continue }

            var calendar = Calendar.current
            calendar.timeZone = timeZone

            var score = 0.0
            for session in sample {
                guard let endTime = session.endTime else { continue }

                let startMinutes = minuteOfDay(for: session.startTime, calendar: calendar)
                let wakeMinutes = minuteOfDay(for: endTime, calendar: calendar)

                score += circularMinuteDistance(startMinutes, targetSleepMinutes)
                score += circularMinuteDistance(wakeMinutes, targetWakeMinutes)
            }

            if score < bestScore {
                bestScore = score
                bestIdentifier = identifier
            }
        }

        return bestIdentifier
    }

    private func minuteOfDay(for date: Date, calendar: Calendar) -> Int {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        return (hour * 60) + minute
    }

    private func circularMinuteDistance(_ lhs: Int, _ rhs: Int) -> Double {
        let raw = abs(lhs - rhs) % (24 * 60)
        return Double(min(raw, (24 * 60) - raw))
    }
}
