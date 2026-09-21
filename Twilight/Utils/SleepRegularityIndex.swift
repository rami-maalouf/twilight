import Foundation

enum SleepRegularityWindow: Int, CaseIterable, Identifiable {
    case sevenDays = 7
    case fourteenDays = 14
    case twentyEightDays = 28

    var id: Int { rawValue }
    var title: String { "\(rawValue)D" }
    var comparisonCount: Int { rawValue - 1 }
}

struct SleepRegularityPoint: Identifiable, Equatable {
    var id: Date { date }
    let date: Date
    let dayToDayScore: Double?
    let rollingScore: Double?
    let comparisonDays: Int
    let segment: Int
}

enum SleepRegularityIndex {
    private static let day: TimeInterval = 24 * 60 * 60

    /// session-based estimate of phillips et al. (2017), doi:10.1038/s41598-017-03171-4.
    /// logged intervals are treated as sleep; remaining time on recorded days is assumed awake.
    static func series(
        intervals: [DateInterval],
        days: Int?,
        window: SleepRegularityWindow = .sevenDays,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [SleepRegularityPoint] {
        let valid = intervals.filter {
            $0.duration > 0 && $0.duration <= day && $0.end <= referenceDate
        }
        guard let first = valid.map(\.start).min() else {
            return []
        }
        func noon(containing date: Date) -> Date {
            let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date)!
            return date < noon ? calendar.date(byAdding: .day, value: -1, to: noon)! : noon
        }

        // keep every session, including naps, and union overlaps before measuring agreement.
        var recordedDays: [Date: [DateInterval]] = [:]
        for interval in valid {
            var start = noon(containing: interval.start)
            while start < interval.end {
                let end = calendar.date(byAdding: .day, value: 1, to: start)!
                defer { start = end }
                guard end <= referenceDate,
                      end.timeIntervalSince(start) == day else { continue }
                let clippedStart = max(start, interval.start)
                let clippedEnd = min(end, interval.end)
                guard clippedEnd > clippedStart else { continue }
                recordedDays[start, default: []].append(DateInterval(start: clippedStart, end: clippedEnd))
            }
        }
        recordedDays = recordedDays.mapValues(merged)

        var dailyScores: [Date: Double] = [:]
        for (start, current) in recordedDays {
            // missing days and daylight-saving transition days never become all-awake days.
            guard let next = recordedDays[start.addingTimeInterval(day)] else { continue }
            let shifted = next.map {
                DateInterval(start: $0.start.addingTimeInterval(-day), end: $0.end.addingTimeInterval(-day))
            }
            var overlap: TimeInterval = 0
            for left in current {
                for right in shifted {
                    overlap += max(0, min(left.end, right.end).timeIntervalSince(max(left.start, right.start)))
                }
            }
            let disagreement = current.reduce(0) { $0 + $1.duration }
                + shifted.reduce(0) { $0 + $1.duration } - 2 * overlap
            // symmetric difference measures mismatched states exactly, without epoch rounding.
            dailyScores[start.addingTimeInterval(2 * day)] = 100 - 200 * disagreement / day
        }

        let lastCompleteDay = noon(containing: referenceDate)
        var end = calendar.date(byAdding: .day, value: 1, to: noon(containing: first))!
        if let days {
            guard days > 0 else { return [] }
            let cutoff = calendar.date(byAdding: .day, value: -(days - 1), to: lastCompleteDay)!
            end = max(end, cutoff)
        }
        var result: [SleepRegularityPoint] = []
        var segment = 0
        while end <= lastCompleteDay {
            // n calendar days contain n - 1 adjacent-day comparisons. history filtering
            // happens after comparisons, so the first visible point retains its lookback.
            let comparisons = (0..<window.comparisonCount).compactMap { offset -> Double? in
                let date = calendar.date(byAdding: .day, value: -offset, to: end)!
                return dailyScores[date]
            }
            let rollingScore = comparisons.count == window.comparisonCount
                ? comparisons.reduce(0, +) / Double(window.comparisonCount) : nil
            if rollingScore == nil { segment += 1 }
            result.append(SleepRegularityPoint(
                date: end,
                dayToDayScore: dailyScores[end],
                rollingScore: rollingScore,
                comparisonDays: comparisons.count,
                segment: segment
            ))
            end = calendar.date(byAdding: .day, value: 1, to: end)!
        }
        return result
    }

    private static func merged(_ intervals: [DateInterval]) -> [DateInterval] {
        var result: [DateInterval] = []
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            if let last = result.last, interval.start <= last.end {
                result[result.count - 1] = DateInterval(start: last.start, end: max(last.end, interval.end))
            } else {
                result.append(interval)
            }
        }
        return result
    }
}
