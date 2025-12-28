import Foundation
import SwiftData

@MainActor
class SleepInsightsViewModel: ObservableObject {
    let profile: BlockedProfiles
    let sleepSettings = SleepSettings.shared

    private var allSessions: [BlockedProfileSession] {
        profile.sessions.filter { $0.endTime != nil }
            .sorted { $0.startTime < $1.startTime }
    }

    // MARK: - Aggregated Data
    @Published var sleepData: [DailySleepData] = []

    init(profile: BlockedProfiles) {
        self.profile = profile
        self.sleepData = SleepDataUtils.process(sessions: allSessions)
    }

    // MARK: - Sleep Summary Statistics

    /// Total sleep hours over a period (default 30 days)
    func totalSleepHours(days: Int = 30) -> Double {
        let sessions = sessionsInPeriod(days: days)
        let totalSeconds = sessions.reduce(0.0) { $0 + $1.duration }
        return totalSeconds / 3600.0
    }

    /// Average sleep duration per night
    func averageSleepDuration(days: Int = 30) -> TimeInterval {
        let sessions = sessionsInPeriod(days: days)
        guard !sessions.isEmpty else { return 0 }
        let totalSeconds = sessions.reduce(0.0) { $0 + $1.duration }
        return totalSeconds / Double(sessions.count)
    }

    /// Number of nights tracked in period
    func daysTracked(days: Int = 30) -> Int {
        return sessionsInPeriod(days: days).count
    }

    /// Sleep goal adherence rate (percentage of nights meeting optimal duration)
    func goalAdherenceRate(days: Int = 30) -> Int {
        let sessions = sessionsInPeriod(days: days)
        guard !sessions.isEmpty else { return 0 }

        let optimalDuration = calculateOptimalDuration()
        let tolerance: TimeInterval = 30 * 60 // 30 minute tolerance

        let meetingGoal = sessions.filter { session in
            abs(session.duration - optimalDuration) <= tolerance
        }.count

        return Int((Double(meetingGoal) / Double(sessions.count)) * 100)
    }

    // MARK: - Duration Insights

    /// Longest sleep session in period
    func longestNight(days: Int = 30) -> TimeInterval {
        let sessions = sessionsInPeriod(days: days)
        return sessions.map { $0.duration }.max() ?? 0
    }

    /// Shortest sleep session in period
    func shortestNight(days: Int = 30) -> TimeInterval {
        let sessions = sessionsInPeriod(days: days)
        return sessions.filter { $0.duration > 0 }.map { $0.duration }.min() ?? 0
    }

    /// Sleep debt (negative) or credit (positive) in hours since first tracked night
    func sleepDebtOrCredit() -> Double {
        guard !allSessions.isEmpty else { return 0 }

        let optimalDuration = calculateOptimalDuration()

        // Calculate total actual sleep
        let actualTotal = allSessions.reduce(0.0) { $0 + $1.duration }

        // Expected = optimal duration × number of nights tracked
        let expectedTotal = optimalDuration * Double(allSessions.count)

        return (actualTotal - expectedTotal) / 3600.0
    }

    // MARK: - Consistency Analysis

    /// Sleep time consistency (reusing SleepDataUtils)
    func sleepTimeConsistency() -> Int {
        return SleepDataUtils.calculateSleepConsistency(data: sleepData)
    }

    /// Wake time consistency (reusing SleepDataUtils)
    func wakeTimeConsistency() -> Int {
        return SleepDataUtils.calculateWakeConsistency(data: sleepData)
    }

    /// Schedule accuracy vs optimal times
    func scheduleAccuracy() -> Int {
        return SleepDataUtils.calculateAccuracy(
            data: sleepData,
            optimalSleepTime: sleepSettings.optimalSleepTime,
            optimalWakeTime: sleepSettings.optimalWakeTime
        )
    }

    /// Current streak of consecutive days meeting sleep goal
    func currentStreak() -> Int {
        let sortedSessions = allSessions.sorted { $0.startTime > $1.startTime }
        let optimalDuration = calculateOptimalDuration()
        let tolerance: TimeInterval = 60 * 60 // 1 hour tolerance

        var streak = 0
        let calendar = Calendar.current
        var expectedDate = calendar.startOfDay(for: Date())

        for session in sortedSessions {
            let sessionDate = calendar.startOfDay(for: session.startTime)

            // Check if this session is for today or yesterday (overnight sleep)
            let daysDiff = calendar.dateComponents([.day], from: sessionDate, to: expectedDate).day ?? 0

            if daysDiff <= 1 {
                if abs(session.duration - optimalDuration) <= tolerance {
                    streak += 1
                    expectedDate = calendar.date(byAdding: .day, value: -1, to: sessionDate) ?? sessionDate
                } else {
                    break
                }
            } else {
                break
            }
        }

        return streak
    }

    // MARK: - Weekly Patterns

    /// Average sleep duration by day of week
    func averageSleepByDayOfWeek() -> [DayOfWeekSleep] {
        let calendar = Calendar.current
        var dayTotals: [Int: (total: Double, count: Int)] = [:]

        for session in allSessions {
            let weekday = calendar.component(.weekday, from: session.startTime)
            let current = dayTotals[weekday] ?? (0, 0)
            dayTotals[weekday] = (current.total + session.duration, current.count + 1)
        }

        return (1...7).map { weekday in
            let dayName = calendar.shortWeekdaySymbols[weekday - 1]
            let data = dayTotals[weekday]
            let avgHours = data != nil ? (data!.total / Double(data!.count) / 3600.0) : 0
            return DayOfWeekSleep(weekday: weekday, dayName: dayName, averageHours: avgHours)
        }
    }

    /// Weekday vs Weekend comparison
    func weekdayVsWeekendComparison() -> (weekdayAvg: Double, weekendAvg: Double) {
        let calendar = Calendar.current
        var weekdayTotal: Double = 0
        var weekdayCount = 0
        var weekendTotal: Double = 0
        var weekendCount = 0

        for session in allSessions {
            let weekday = calendar.component(.weekday, from: session.startTime)
            if weekday == 1 || weekday == 7 { // Sunday or Saturday
                weekendTotal += session.duration
                weekendCount += 1
            } else {
                weekdayTotal += session.duration
                weekdayCount += 1
            }
        }

        let weekdayAvg = weekdayCount > 0 ? (weekdayTotal / Double(weekdayCount) / 3600.0) : 0
        let weekendAvg = weekendCount > 0 ? (weekendTotal / Double(weekendCount) / 3600.0) : 0

        return (weekdayAvg, weekendAvg)
    }

    // MARK: - Daily Aggregates for Charts

    /// Daily sleep data for the last N days
    func dailySleepAggregates(days: Int = 14) -> [DailySleepAggregate] {
        let calendar = Calendar.current
        let endDate = calendar.startOfDay(for: Date())

        return (0..<days).reversed().compactMap { daysAgo in
            guard let targetDate = calendar.date(byAdding: .day, value: -daysAgo, to: endDate) else {
                return nil
            }

            let session = allSessions.first { session in
                calendar.isDate(session.startTime, inSameDayAs: targetDate)
            }

            let durationHours = (session?.duration ?? 0) / 3600.0

            return DailySleepAggregate(
                date: targetDate,
                durationHours: durationHours,
                bedTimeOffset: SleepDataUtils.calculateTimeOffset(for: session?.startTime),
                wakeTimeOffset: session?.endTime.flatMap { SleepDataUtils.calculateTimeOffset(for: $0) }
            )
        }
    }

    // MARK: - Nerd Stats

    var firstTrackedNight: Date? {
        allSessions.first?.startTime
    }

    var totalSessionsTracked: Int {
        allSessions.count
    }

    var profileId: String {
        String(profile.id.uuidString.prefix(8))
    }

    var dataRangeDays: Int {
        guard let first = firstTrackedNight else { return 0 }
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: first, to: Date()).day ?? 0
    }

    // MARK: - Helpers

    private func sessionsInPeriod(days: Int) -> [BlockedProfileSession] {
        let calendar = Calendar.current
        guard let cutoffDate = calendar.date(byAdding: .day, value: -days, to: Date()) else {
            return []
        }
        return allSessions.filter { $0.startTime >= cutoffDate }
    }

    private func calculateOptimalDuration() -> TimeInterval {
        let calendar = Calendar.current
        let sleepComponents = calendar.dateComponents([.hour, .minute], from: sleepSettings.optimalSleepTime)
        let wakeComponents = calendar.dateComponents([.hour, .minute], from: sleepSettings.optimalWakeTime)

        let sleepHour = Double(sleepComponents.hour ?? 22) + Double(sleepComponents.minute ?? 0) / 60.0
        let wakeHour = Double(wakeComponents.hour ?? 7) + Double(wakeComponents.minute ?? 0) / 60.0

        var duration = wakeHour - sleepHour
        if duration < 0 {
            duration += 24
        }

        return duration * 3600.0 // Convert to seconds
    }

    // MARK: - Formatting

    func formatDuration(_ duration: TimeInterval) -> String {
        SleepDataUtils.formatDuration(duration)
    }

    func formatHours(_ hours: Double) -> String {
        String(format: "%.1fh", hours)
    }
}

// MARK: - Supporting Data Structures

struct DayOfWeekSleep: Identifiable {
    let id = UUID()
    let weekday: Int
    let dayName: String
    let averageHours: Double
}

struct DailySleepAggregate: Identifiable {
    let id = UUID()
    let date: Date
    let durationHours: Double
    let bedTimeOffset: Double?
    let wakeTimeOffset: Double?
}
