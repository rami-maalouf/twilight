import Foundation
import XCTest
@testable import twilight

final class SleepRegularityIndexTests: XCTestCase {
    private let day: TimeInterval = 86400
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(secondsFromGMT: 0)!
        return result
    }
    private var base: Date { calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 12))! }

    private func sleep(_ index: Int, offset: Double = 11, hours: Double = 8) -> DateInterval {
        DateInterval(start: base.addingTimeInterval(Double(index) * day + offset * 3600), duration: hours * 3600)
    }

    private func series(_ intervals: [DateInterval], days: Int? = nil, now: Date? = nil) -> [SleepRegularityPoint] {
        SleepRegularityIndex.series(intervals: intervals, days: days,
            referenceDate: now ?? base.addingTimeInterval(7 * day), calendar: calendar)
    }

    func testIdenticalWeekScoresOneHundredOnlyAfterSevenDays() {
        let result = series((0..<7).map { sleep($0) })
        XCTAssertEqual(result.last?.rollingScore, 100)
        XCTAssertEqual(result.last?.comparisonDays, 6)
        XCTAssertTrue(result.dropLast().allSatisfy { $0.rollingScore == nil })
    }

    func testOneHourAlternatingShiftHasTwoHoursOfDisagreement() {
        let result = series((0..<7).map { sleep($0, offset: $0.isMultiple(of: 2) ? 11 : 12) })
        XCTAssertEqual(result.last!.rollingScore!, 100 - 200 * 2 / 24, accuracy: 0.000001)
    }

    func testOppositeTwelveHourSchedulesCanScoreNegative() {
        let result = series((0..<7).map { sleep($0, offset: $0.isMultiple(of: 2) ? 0 : 12, hours: 12) })
        XCTAssertEqual(result.last?.rollingScore, -100)
    }

    func testMissingDayIsNotAwakeAndDoesNotBridgeGap() {
        let result = series([0, 1, 2, 4, 5, 6].map { sleep($0) })
        XCTAssertEqual(result.last?.comparisonDays, 4)
        XCTAssertNil(result.last?.rollingScore)
        XCTAssertNil(result[3].dayToDayScore)
        XCTAssertNil(result[4].dayToDayScore)
        XCTAssertEqual(result.last?.dayToDayScore, 100)
    }

    func testDuplicatesAndOverlapsDoNotChangeScore() {
        let intervals = (0..<7).map { sleep($0) }
        let result = series(intervals + intervals + (0..<7).map { sleep($0, offset: 12, hours: 2) })
        XCTAssertEqual(result.last?.rollingScore, 100)
    }

    func testNapsContributeToScore() {
        let intervals = (0..<7).map { sleep($0) } + [0, 2, 4, 6].map { sleep($0, offset: 2, hours: 1) }
        XCTAssertEqual(series(intervals).last!.rollingScore!, 100 - 200 / 24, accuracy: 0.000001)
    }

    func testIncompleteAndFutureDaysAreExcluded() {
        let result = series((0..<9).map { sleep($0) }, now: base.addingTimeInterval(6 * day + 20 * 3600))
        XCTAssertEqual(result.last?.comparisonDays, 5)
        XCTAssertNil(result.last?.rollingScore)
        XCTAssertEqual(result.last?.date, base.addingTimeInterval(6 * day))
    }

    func testHistoryRangePreservesLookbackAndDoesNotChangeScores() {
        let intervals = (0..<14).map { sleep($0, offset: Double(9 + $0 % 4)) }
        let now = base.addingTimeInterval(14 * day)
        let full = series(intervals, now: now)
        let restricted = series(intervals, days: 3, now: now)
        XCTAssertEqual(restricted.map(\.date), full.suffix(3).map(\.date))
        XCTAssertEqual(restricted.map(\.rollingScore), full.suffix(3).map(\.rollingScore))
        XCTAssertNotNil(restricted.first?.rollingScore)
    }

    func testEmptyAndSingleDayDoNotProduceScore() {
        XCTAssertTrue(series([]).isEmpty)
        XCTAssertNil(series([sleep(0)]).last?.rollingScore)
        XCTAssertTrue(series([sleep(0)], days: 0).isEmpty)
    }

    func testLongSessionsAreExcluded() {
        XCTAssertTrue(series([sleep(0, hours: 48)]).isEmpty)
    }

    func testBothDSTTransitionsLeaveGapsInsteadOfWrongLag() {
        var local = calendar
        local.timeZone = TimeZone(identifier: "America/Toronto")!
        for (month, startDay) in [(3, 5), (10, 29)] {
            let start = local.date(from: DateComponents(year: 2026, month: month, day: startDay, hour: 23))!
            let intervals = (0..<9).map { index -> DateInterval in
                let night = local.date(byAdding: .day, value: index, to: start)!
                let morning = local.date(bySettingHour: 7, minute: 0, second: 0,
                    of: local.date(byAdding: .day, value: 1, to: night)!)!
                return DateInterval(start: night, end: morning)
            }
            let now = intervals.last!.end.addingTimeInterval(5 * 3600)
            let result = SleepRegularityIndex.series(intervals: intervals, days: nil, referenceDate: now, calendar: local)
            XCTAssertTrue(result.compactMap(\.dayToDayScore).allSatisfy { $0 == 100 })
            XCTAssertEqual(result.filter { $0.dayToDayScore == nil }.count, 3)
        }
    }

    func testRollingWindowDropsOldIrregularityAfterExactlySevenDays() {
        let intervals = (0..<14).map { sleep($0, offset: $0 == 0 ? 12 : 11) }
        let result = series(intervals, now: base.addingTimeInterval(14 * day))
        XCTAssertLessThan(result[6].rollingScore!, 100)
        XCTAssertEqual(result[7].rollingScore, 100)
        XCTAssertEqual(result[7].comparisonDays, 6)
    }

    func testScatteredComparisonsDoNotUnlockWeeklyScore() {
        let intervals = [0, 1, 3, 4, 6, 7, 9, 10, 12, 13, 15, 16].map { sleep($0) }
        let result = series(intervals, now: base.addingTimeInterval(17 * day))
        XCTAssertEqual(result.compactMap(\.dayToDayScore).count, 6)
        XCTAssertTrue(result.allSatisfy { $0.rollingScore == nil })
    }

    func testGapSplitsLineAndRecoversAfterFullWeek() {
        let intervals = (0..<16).filter { $0 != 7 }.map { sleep($0) }
        let result = series(intervals, now: base.addingTimeInterval(16 * day))
        XCTAssertEqual(result[6].rollingScore, 100)
        XCTAssertTrue(result[7...13].allSatisfy { $0.rollingScore == nil })
        XCTAssertEqual(result[14].rollingScore, 100)
        XCTAssertNotEqual(result[6].segment, result[14].segment)
    }

    func testStaleHistoryDoesNotMasqueradeAsCurrentScore() {
        let result = series((0..<7).map { sleep($0) }, now: base.addingTimeInterval(20 * day))
        XCTAssertEqual(result[6].rollingScore, 100)
        XCTAssertEqual(result.last?.date, base.addingTimeInterval(20 * day))
        XCTAssertNil(result.last?.rollingScore)
    }

    func testIntervalCalculationMatchesIndependentEpochDefinition() {
        var seed: UInt64 = 71
        func random(_ bound: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1
            return Int((seed >> 32) % UInt64(bound))
        }
        for _ in 0..<24 {
            let intervals = (0..<7).flatMap { index -> [DateInterval] in
                let startMinute = 300 + random(400)
                let durationMinutes = 240 + random(300)
                return [
                    sleep(index, offset: Double(startMinute) / 60, hours: Double(durationMinutes) / 60),
                    sleep(index, offset: Double(random(180)) / 60, hours: Double(10 + random(80)) / 60),
                ]
            }
            // independent oracle: compare binary states at each minute, 24 hours apart.
            // all generated boundaries are minute-aligned, making this exact at that resolution.
            var matches = 0
            for minute in 0..<(6 * 1440) {
                let time = base.addingTimeInterval((Double(minute) + 0.5) * 60)
                let next = time.addingTimeInterval(day)
                let asleep = intervals.contains { $0.start <= time && time < $0.end }
                let asleepNext = intervals.contains { $0.start <= next && next < $0.end }
                if asleep == asleepNext { matches += 1 }
            }
            let expected = 200 * Double(matches) / Double(6 * 1440) - 100
            XCTAssertEqual(series(intervals).last!.rollingScore!, expected, accuracy: 0.000001)
        }
    }

    func testFragmentationAndNoonCrossingAreComparedAsStates() {
        let intervals = (0..<9).flatMap { index in
            [sleep(index, offset: -1, hours: 3), sleep(index, offset: 12, hours: 3), sleep(index, offset: 16, hours: 3)]
        }
        let result = series(intervals, now: base.addingTimeInterval(10 * day))
        let week = result.first { $0.date == base.addingTimeInterval(7 * day) }
        XCTAssertEqual(week?.rollingScore, 100)
    }
    func testAllWindowLengthsRequireTheirOwnCompleteComparisons() {
        for window in SleepRegularityWindow.allCases {
            let days = window.rawValue
            let intervals = (0..<days).map { sleep($0, offset: $0.isMultiple(of: 2) ? 11 : 12) }
            let result = SleepRegularityIndex.series(
                intervals: intervals, days: nil, window: window,
                referenceDate: base.addingTimeInterval(Double(days) * day), calendar: calendar
            )
            XCTAssertTrue(result.dropLast().allSatisfy { $0.rollingScore == nil })
            XCTAssertEqual(result.last?.comparisonDays, days - 1)
            XCTAssertEqual(result.last!.rollingScore!, 100 - 200 * 2 / 24, accuracy: 0.000001)
        }
    }

    func testLongerWindowsRetainLookbackAndRejectMissingDays() {
        for window in [SleepRegularityWindow.fourteenDays, .twentyEightDays] {
            let intervals = (0..<35).map { sleep($0, offset: $0 == 15 ? 12 : 11) }
            let now = base.addingTimeInterval(35 * day)
            let full = SleepRegularityIndex.series(intervals: intervals, days: nil,
                window: window, referenceDate: now, calendar: calendar)
            let short = SleepRegularityIndex.series(intervals: intervals, days: 3,
                window: window, referenceDate: now, calendar: calendar)
            XCTAssertEqual(short.map(\.rollingScore), full.suffix(3).map(\.rollingScore))
            let missing = SleepRegularityIndex.series(intervals: Array(intervals.dropLast()), days: nil,
                window: window, referenceDate: now, calendar: calendar)
            XCTAssertNil(missing.last?.rollingScore)
            XCTAssertEqual(missing.last?.comparisonDays, window.comparisonCount - 1)
        }
    }

}
