import DeviceActivity
import Foundation
import SwiftUI

enum AutoTrackingMode: String, CaseIterable, Identifiable {
    case manual
    case phoneUsageEstimate

    var id: String { rawValue }

    var isPhoneUsageEstimateEnabled: Bool {
        self == .phoneUsageEstimate
    }

    var displayTitle: String {
        switch self {
        case .manual:
            return "Manual"
        case .phoneUsageEstimate:
            return "Phone Usage Estimate"
        }
    }
}

enum SleepInferenceConfidence: String, Codable, CaseIterable {
    case low
    case medium
    case high

    var label: String {
        rawValue.capitalized
    }
}

struct PhoneUsageActivitySegment: Codable, Equatable, Identifiable {
    var id: String { dateInterval.start.ISO8601Format() }

    let dateInterval: DateInterval
    let totalActivityDuration: TimeInterval
    let longestActivity: DateInterval?
    let firstPickup: Date?
    let totalPickupsWithoutApplicationActivity: Int
}

struct SleepInferenceSnapshot: Codable, Equatable {
    let profileID: UUID
    let sleepDate: Date
    let estimatedStart: Date
    let estimatedEnd: Date
    let confidence: SleepInferenceConfidence
    let source: String
    let generatedAt: Date
    let signature: String
    let summary: String
}

extension SharedData {
    static var latestSleepInferenceSnapshot: SleepInferenceSnapshot? {
        get {
            guard let data = latestSleepInferenceSnapshotData else {
                return nil
            }

            return try? JSONDecoder().decode(SleepInferenceSnapshot.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                latestSleepInferenceSnapshotData = data
            } else {
                latestSleepInferenceSnapshotData = nil
            }
        }
    }
}

extension DeviceActivityReport.Context {
    static let overnightPhoneUsage = Self("OvernightPhoneUsage")
}

enum PhoneUsageSleepInferenceEngine {
    static let source = "phone_usage_estimate"
    private static let quietSegmentThreshold: TimeInterval = 2 * 60
    private static let wakeActivityThreshold: TimeInterval = 10 * 60
    private static let wakeRollingThreshold: TimeInterval = 15 * 60
    private static let reviewDelayAfterWake: TimeInterval = 60 * 60

    static func latestCompletedSleepDate(
        now: Date = Date(),
        optimalSleepMinutes: Int,
        optimalWakeMinutes: Int,
        calendar: Calendar = .current
    ) -> Date? {
        let today = calendar.startOfDay(for: now)
        guard
            let wakeDate = calendar.date(
                byAdding: .minute,
                value: optimalWakeMinutes,
                to: today
            )
        else {
            return nil
        }

        guard now >= wakeDate.addingTimeInterval(reviewDelayAfterWake) else {
            return nil
        }

        return today
    }

    static func analysisWindow(
        for sleepDate: Date,
        optimalSleepMinutes: Int,
        optimalWakeMinutes: Int,
        calendar: Calendar = .current
    ) -> DateInterval? {
        guard
            let targetSleepDate = bedtimeDate(
                for: sleepDate,
                optimalSleepMinutes: optimalSleepMinutes,
                calendar: calendar
            ),
            let targetWakeDate = calendar.date(
                byAdding: .minute,
                value: optimalWakeMinutes,
                to: sleepDate
            )
        else {
            return nil
        }

        return DateInterval(
            start: targetSleepDate.addingTimeInterval(-(4 * 60 * 60)),
            end: targetWakeDate.addingTimeInterval(6 * 60 * 60)
        )
    }

    static func infer(
        segments: [PhoneUsageActivitySegment],
        sleepDate: Date,
        profileID: UUID,
        optimalSleepMinutes: Int,
        optimalWakeMinutes: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> SleepInferenceSnapshot? {
        guard
            let window = analysisWindow(
                for: sleepDate,
                optimalSleepMinutes: optimalSleepMinutes,
                optimalWakeMinutes: optimalWakeMinutes,
                calendar: calendar
            ),
            let targetSleepDate = bedtimeDate(
                for: sleepDate,
                optimalSleepMinutes: optimalSleepMinutes,
                calendar: calendar
            ),
            let targetWakeDate = calendar.date(
                byAdding: .minute,
                value: optimalWakeMinutes,
                to: sleepDate
            )
        else {
            return nil
        }

        let windowSegments = segments
            .filter { $0.dateInterval.end > window.start && $0.dateInterval.start < window.end }
            .sorted { $0.dateInterval.start < $1.dateInterval.start }

        guard windowSegments.count >= 2 else {
            return nil
        }

        let quietRuns = makeQuietRuns(from: windowSegments)
        guard
            let selectedRun = quietRuns
                .filter({ $0.duration >= 2 * 60 * 60 })
                .max(by: { score($0, targetSleepDate: targetSleepDate, targetWakeDate: targetWakeDate) < score($1, targetSleepDate: targetSleepDate, targetWakeDate: targetWakeDate) })
        else {
            return nil
        }

        let quietStart = selectedRun.start.dateInterval.start
        let quietEnd = selectedRun.end.dateInterval.end

        let wakeCandidate = estimatedWake(
            after: selectedRun.endIndex,
            in: windowSegments
        ) ?? quietEnd

        guard wakeCandidate > quietStart else {
            return nil
        }

        let quietDuration = quietEnd.timeIntervalSince(quietStart)
        let confidence: SleepInferenceConfidence
        if quietDuration >= 5 * 60 * 60 && abs(wakeCandidate.timeIntervalSince(targetWakeDate)) <= 2 * 60 * 60 {
            confidence = .high
        } else if quietDuration >= 3 * 60 * 60 {
            confidence = .medium
        } else {
            confidence = .low
        }

        guard confidence != .low else {
            return nil
        }

        let signature = [
            quietStart.ISO8601Format(),
            wakeCandidate.ISO8601Format(),
            confidence.rawValue,
        ].joined(separator: "|")

        let quietHours = Int(round(quietDuration / 3600))
        let summary = "Quiet block lasted about \(quietHours)h. Estimated from iPhone pickups and hourly activity around your target schedule."

        return SleepInferenceSnapshot(
            profileID: profileID,
            sleepDate: sleepDate,
            estimatedStart: quietStart,
            estimatedEnd: wakeCandidate,
            confidence: confidence,
            source: source,
            generatedAt: now,
            signature: signature,
            summary: summary
        )
    }

    private static func bedtimeDate(
        for sleepDate: Date,
        optimalSleepMinutes: Int,
        calendar: Calendar
    ) -> Date? {
        let wakeDay = calendar.startOfDay(for: sleepDate)
        if optimalSleepMinutes < 12 * 60 {
            return calendar.date(byAdding: .minute, value: optimalSleepMinutes, to: wakeDay)
        }

        guard let previousDay = calendar.date(byAdding: .day, value: -1, to: wakeDay) else {
            return nil
        }
        return calendar.date(byAdding: .minute, value: optimalSleepMinutes, to: previousDay)
    }

    private static func makeQuietRuns(
        from segments: [PhoneUsageActivitySegment]
    ) -> [(startIndex: Int, endIndex: Int, start: PhoneUsageActivitySegment, end: PhoneUsageActivitySegment, duration: TimeInterval)] {
        var runs: [(Int, Int, PhoneUsageActivitySegment, PhoneUsageActivitySegment, TimeInterval)] = []
        var runStartIndex: Int?

        for index in segments.indices {
            let isQuiet = segments[index].totalActivityDuration <= quietSegmentThreshold

            if isQuiet {
                if runStartIndex == nil {
                    runStartIndex = index
                }
                continue
            }

            if let currentRunStartIndex = runStartIndex {
                let startSegment = segments[currentRunStartIndex]
                let endSegment = segments[index - 1]
                runs.append(
                    (
                        currentRunStartIndex,
                        index - 1,
                        startSegment,
                        endSegment,
                        endSegment.dateInterval.end.timeIntervalSince(startSegment.dateInterval.start)
                    )
                )
                runStartIndex = nil
            }
        }

        if let runStartIndex, let endSegment = segments.last {
            let startSegment = segments[runStartIndex]
            runs.append(
                (
                    runStartIndex,
                    segments.count - 1,
                    startSegment,
                    endSegment,
                    endSegment.dateInterval.end.timeIntervalSince(startSegment.dateInterval.start)
                )
            )
        }

        return runs
    }

    private static func estimatedWake(
        after quietEndIndex: Int,
        in segments: [PhoneUsageActivitySegment]
    ) -> Date? {
        let searchStart = quietEndIndex + 1
        guard searchStart < segments.count else {
            return nil
        }

        for index in searchStart..<segments.count {
            let segment = segments[index]
            let rollingActivity = segment.totalActivityDuration
                + (index + 1 < segments.count ? segments[index + 1].totalActivityDuration : 0)

            guard
                segment.totalActivityDuration >= wakeActivityThreshold
                    || rollingActivity >= wakeRollingThreshold
                    || segment.firstPickup != nil
            else {
                continue
            }

            return segment.firstPickup ?? segment.dateInterval.start
        }

        return nil
    }

    private static func score(
        _ run: (startIndex: Int, endIndex: Int, start: PhoneUsageActivitySegment, end: PhoneUsageActivitySegment, duration: TimeInterval),
        targetSleepDate: Date,
        targetWakeDate: Date
    ) -> Double {
        let startDistance = abs(run.start.dateInterval.start.timeIntervalSince(targetSleepDate))
        let wakeDistance = abs(run.end.dateInterval.end.timeIntervalSince(targetWakeDate))
        return run.duration - (startDistance * 0.25) - (wakeDistance * 0.1)
    }
}
