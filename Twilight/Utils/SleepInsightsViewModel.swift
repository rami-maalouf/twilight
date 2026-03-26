import Foundation
import SwiftData

@MainActor
class SleepInsightsViewModel: ObservableObject {
    let profile: BlockedProfiles
    let sleepSettings = SleepSettings.shared

    private var allSessions: [BlockedProfileSession] {
        profile.sessions.filter { $0.endTime != nil && $0.isValidSession }
            .sorted { $0.startTime < $1.startTime }
    }

    // MARK: - Aggregated Data
    @Published var sleepData: [DailySleepData] = []

    init(profile: BlockedProfiles) {
        self.profile = profile
        refresh()
    }

    func refresh() {
        sleepData = SleepDataUtils.process(sessions: allSessions)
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
            let sessionDate = session.sleepDate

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
            let weekday = session.calendarForEndTime.component(.weekday, from: session.sleepDate)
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
        var weekdayTotal: Double = 0
        var weekdayCount = 0
        var weekendTotal: Double = 0
        var weekendCount = 0

        for session in allSessions {
            let weekday = session.calendarForEndTime.component(.weekday, from: session.sleepDate)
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
                calendar.isDate(session.sleepDate, inSameDayAs: targetDate)
            }

            let durationHours = (session?.duration ?? 0) / 3600.0

            return DailySleepAggregate(
                date: targetDate,
                durationHours: durationHours,
                bedTimeOffset: session.flatMap {
                    SleepDataUtils.calculateTimeOffset(
                        for: $0.startTime,
                        timeZone: $0.startTimeZone
                    )
                },
                wakeTimeOffset: session.flatMap { tracked in
                    tracked.endTime.flatMap {
                        SleepDataUtils.calculateTimeOffset(
                            for: $0,
                            timeZone: tracked.endTimeZone
                        )
                    }
                }
            )
        }
    }

    // MARK: - Rolling Weekly Consistency Charts

    /// Generate rolling 7-day consistency data for the last N days
    func rollingConsistencyData(days: Int = 30) -> [RollingConsistencyPoint] {
        let calendar = Calendar.current
        let endDate = calendar.startOfDay(for: Date())

        return (0..<days).reversed().compactMap { daysAgo in
            guard let targetDate = calendar.date(byAdding: .day, value: -daysAgo, to: endDate),
                  let windowStart = calendar.date(byAdding: .day, value: -6, to: targetDate) else {
                return nil
            }

            // Get sessions in the 7-day window ending on targetDate
            let windowSessions = allSessions.filter { session in
                let sessionDate = session.sleepDate
                return sessionDate >= windowStart && sessionDate <= targetDate
            }

            // Need at least 2 data points to calculate consistency
            guard windowSessions.count >= 2 else {
                return RollingConsistencyPoint(
                    date: targetDate,
                    sleepConsistency: nil,
                    wakeConsistency: nil,
                    scheduleAccuracy: nil
                )
            }

            // Calculate sleep time consistency (standard deviation based)
            let sleepOffsets = windowSessions.compactMap {
                SleepDataUtils.calculateTimeOffset(
                    for: $0.startTime,
                    timeZone: $0.startTimeZone
                )
            }
            let sleepConsistency = calculateConsistencyScore(values: sleepOffsets)

            // Calculate wake time consistency
            let wakeOffsets = windowSessions.compactMap { session -> Double? in
                guard let endTime = session.endTime else { return nil }
                return SleepDataUtils.calculateTimeOffset(
                    for: endTime,
                    timeZone: session.endTimeZone
                )
            }
            let wakeConsistency = calculateConsistencyScore(values: wakeOffsets)

            // Calculate schedule accuracy vs optimal times
            let accuracy = calculateAccuracyScore(sessions: windowSessions)

            return RollingConsistencyPoint(
                date: targetDate,
                sleepConsistency: sleepConsistency,
                wakeConsistency: wakeConsistency,
                scheduleAccuracy: accuracy
            )
        }
    }

    private func calculateConsistencyScore(values: [Double]) -> Int? {
        guard values.count >= 2 else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.map { pow($0 - mean, 2.0) }.reduce(0, +) / Double(values.count)
        let stdDev = sqrt(variance) // in hours

        // Deduct 40 points per hour of deviation
        let deduction = Int(stdDev * 40)
        return max(0, 100 - deduction)
    }

    private func calculateAccuracyScore(sessions: [BlockedProfileSession]) -> Int? {
        guard !sessions.isEmpty else { return nil }

        let targetSleep = SleepDataUtils.calculateTimeOffset(for: sleepSettings.optimalSleepTime)
        let targetWake = SleepDataUtils.calculateTimeOffset(for: sleepSettings.optimalWakeTime)

        guard let sleepTarget = targetSleep, let wakeTarget = targetWake else { return nil }

        var totalDeviation: Double = 0
        var count = 0

        for session in sessions {
            if let sleepOffset = SleepDataUtils.calculateTimeOffset(
                for: session.startTime,
                timeZone: session.startTimeZone
            ) {
                totalDeviation += abs(sleepOffset - sleepTarget)
                count += 1
            }
            if let endTime = session.endTime,
               let wakeOffset = SleepDataUtils.calculateTimeOffset(
                for: endTime,
                timeZone: session.endTimeZone
               ) {
                totalDeviation += abs(wakeOffset - wakeTarget)
                count += 1
            }
        }

        guard count > 0 else { return nil }
        let avgDeviation = totalDeviation / Double(count)

        // Deduct 30 points per hour of average deviation
        let deduction = Int(avgDeviation * 30)
        return max(0, 100 - deduction)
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
        return allSessions.filter { $0.sleepDate >= cutoffDate }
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

struct RollingConsistencyPoint: Identifiable {
    let id = UUID()
    let date: Date
    let sleepConsistency: Int?
    let wakeConsistency: Int?
    let scheduleAccuracy: Int?
}
