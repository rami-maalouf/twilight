import Foundation

struct SleepRegularityResult {
    let comparisonDays: Int
    let rawScore: Double?

    // six adjacent-day comparisons require at least seven recorded days.
    var score: Double? { comparisonDays >= 6 ? rawScore : nil }
}

enum SleepRegularityIndex {
    private static let day: TimeInterval = 24 * 60 * 60

    /// session-based estimate of phillips et al. (2017), doi:10.1038/s41598-017-03171-4.
    /// logged intervals are treated as sleep; remaining time on recorded days is assumed awake.
    static func calculate(
        intervals: [DateInterval],
        days: Int?,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> SleepRegularityResult {
        let valid = intervals.filter {
            $0.duration > 0 && $0.duration <= day && $0.end <= referenceDate
        }
        guard let first = valid.map(\.start).min() else {
            return SleepRegularityResult(comparisonDays: 0, rawScore: nil)
        }
        let cutoff = days.flatMap {
            calendar.date(byAdding: .day, value: -($0 - 1), to: calendar.startOfDay(for: referenceDate))
        } ?? first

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
                guard end <= referenceDate, end >= cutoff,
                      end.timeIntervalSince(start) == day else { continue }
                let clippedStart = max(start, interval.start)
                let clippedEnd = min(end, interval.end)
                guard clippedEnd > clippedStart else { continue }
                recordedDays[start, default: []].append(DateInterval(start: clippedStart, end: clippedEnd))
            }
        }
        recordedDays = recordedDays.mapValues(merged)

        var disagreements: TimeInterval = 0
        var comparisons = 0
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
            disagreements += current.reduce(0) { $0 + $1.duration }
                + shifted.reduce(0) { $0 + $1.duration } - 2 * overlap
            comparisons += 1
        }
        let score = comparisons > 0
            ? 100 - 200 * disagreements / (Double(comparisons) * day)
            : nil
        return SleepRegularityResult(comparisonDays: comparisons, rawScore: score)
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
