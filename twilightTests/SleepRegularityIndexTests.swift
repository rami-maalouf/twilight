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

    private func calculate(_ intervals: [DateInterval], days: Int? = nil, now: Date? = nil) -> SleepRegularityResult {
        SleepRegularityIndex.calculate(intervals: intervals, days: days,
            referenceDate: now ?? base.addingTimeInterval(7 * day), calendar: calendar)
    }

    func testIdenticalWeekScoresOneHundred() {
        let result = calculate((0..<7).map { sleep($0) })
        XCTAssertEqual(result.score, 100)
        XCTAssertEqual(result.comparisonDays, 6)
    }

    func testOneHourAlternatingShiftHasTwoHoursOfDisagreement() {
        let result = calculate((0..<7).map { sleep($0, offset: $0.isMultiple(of: 2) ? 11 : 12) })
        XCTAssertEqual(result.score!, 100 - 200 * 2 / 24, accuracy: 0.000001)
    }

    func testOppositeTwelveHourSchedulesCanScoreNegative() {
        let result = calculate((0..<7).map { sleep($0, offset: $0.isMultiple(of: 2) ? 0 : 12, hours: 12) })
        XCTAssertEqual(result.score, -100)
    }

    func testMissingDayIsNotAwakeAndDoesNotBridgeGap() {
        let result = calculate([0, 1, 2, 4, 5, 6].map { sleep($0) })
        XCTAssertEqual(result.comparisonDays, 4)
        XCTAssertNil(result.score)
        XCTAssertEqual(result.rawScore, 100)
    }

    func testDuplicatesAndOverlapsDoNotChangeScore() {
        let intervals = (0..<7).map { sleep($0) }
        let result = calculate(intervals + intervals + (0..<7).map { sleep($0, offset: 12, hours: 2) })
        XCTAssertEqual(result.score, 100)
    }

    func testNapsContributeToScore() {
        let intervals = (0..<7).map { sleep($0) } + [0, 2, 4, 6].map { sleep($0, offset: 2, hours: 1) }
        XCTAssertEqual(calculate(intervals).score!, 100 - 200 / 24, accuracy: 0.000001)
    }

    func testIncompleteAndFutureDaysAreExcluded() {
        let result = calculate((0..<9).map { sleep($0) }, now: base.addingTimeInterval(6 * day + 20 * 3600))
        XCTAssertEqual(result.comparisonDays, 5)
        XCTAssertNil(result.score)
    }

    func testSelectedRangeExcludesOlderDays() {
        let result = calculate((0..<7).map { sleep($0) }, days: 3)
        XCTAssertEqual(result.comparisonDays, 2)
        XCTAssertNil(result.score)
    }

    func testEmptyAndSingleDayDoNotProduceScore() {
        XCTAssertNil(calculate([]).score)
        XCTAssertNil(calculate([sleep(0)]).score)
    }

    func testLongSessionsAreExcluded() {
        XCTAssertEqual(calculate([sleep(0, hours: 48)]).comparisonDays, 0)
    }

    func testDSTDayIsExcludedInsteadOfComparedAtWrongLag() {
        var local = calendar
        local.timeZone = TimeZone(identifier: "America/Toronto")!
        let intervals = (5...12).map { date -> DateInterval in
            let start = local.date(from: DateComponents(year: 2026, month: 3, day: date, hour: 23))!
            let end = local.date(from: DateComponents(year: 2026, month: 3, day: date + 1, hour: 7))!
            return DateInterval(start: start, end: end)
        }
        let result = SleepRegularityIndex.calculate(intervals: intervals, days: nil,
            referenceDate: local.date(from: DateComponents(year: 2026, month: 3, day: 13, hour: 12))!,
            calendar: local)
        XCTAssertEqual(result.comparisonDays, 5)
        XCTAssertEqual(result.rawScore, 100)
    }
}
