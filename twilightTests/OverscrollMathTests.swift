import Foundation
import XCTest
@testable import twilight

final class OverscrollMathTests: XCTestCase {
    func testDistancesAreZeroInsideTheRange() {
        let distances = OverscrollMath.distances(
            offset: 200, contentHeight: 2000, containerHeight: 800, insetTop: 100, insetBottom: 80)
        XCTAssertEqual(distances, OverscrollDistances(top: 0, bottom: 0))
    }

    func testDistancesAtRestUseTheTopInset() {
        let distances = OverscrollMath.distances(
            offset: -100, contentHeight: 2000, containerHeight: 800, insetTop: 100, insetBottom: 80)
        XCTAssertEqual(distances, OverscrollDistances(top: 0, bottom: 0))
    }

    func testDistancesPastTheTop() {
        let distances = OverscrollMath.distances(
            offset: -160, contentHeight: 2000, containerHeight: 800, insetTop: 100, insetBottom: 80)
        XCTAssertEqual(distances.top, 60)
        XCTAssertEqual(distances.bottom, 0)
    }

    func testDistancesPastTheBottom() {
        // max offset = 2000 + 80 - 800 = 1280
        let distances = OverscrollMath.distances(
            offset: 1330, contentHeight: 2000, containerHeight: 800, insetTop: 100, insetBottom: 80)
        XCTAssertEqual(distances.top, 0)
        XCTAssertEqual(distances.bottom, 50)
    }

    func testShortContentPullsPastTheBottomFromTheRestOffset() {
        let distances = OverscrollMath.distances(
            offset: -70, contentHeight: 300, containerHeight: 800, insetTop: 100, insetBottom: 80)
        XCTAssertEqual(distances.top, 0)
        XCTAssertEqual(distances.bottom, 30)
    }

    func testIntensity() {
        XCTAssertEqual(OverscrollMath.intensity(0), 0)
        XCTAssertEqual(OverscrollMath.intensity(-20), 0)
        XCTAssertEqual(OverscrollMath.intensity(.nan), 0)
        XCTAssertEqual(OverscrollMath.intensity(160), 0.5, accuracy: 1e-9)
        XCTAssertEqual(OverscrollMath.intensity(480), 0.75, accuracy: 1e-9)
        XCTAssertLessThan(OverscrollMath.intensity(100_000), 1)
        XCTAssertGreaterThan(OverscrollMath.intensity(400), OverscrollMath.intensity(200))
    }

    func testGlowOpacityIsFullWellBeforeThePullEnds() {
        XCTAssertEqual(OverscrollMath.glowOpacity(0), 0)
        XCTAssertEqual(OverscrollMath.glowOpacity(0.2), 0.3, accuracy: 1e-9)
        XCTAssertEqual(OverscrollMath.glowOpacity(OverscrollMath.intensity(320)), 1, accuracy: 1e-9)
        XCTAssertEqual(OverscrollMath.glowOpacity(0.9), 1)
    }

    func testCloudsKeepAThirdClearAndClimbWithThePull() {
        XCTAssertEqual(OverscrollMath.cloudAway(ry: 300, distance: 100, intensity: 0), 160, accuracy: 1e-9)
        XCTAssertEqual(OverscrollMath.cloudAway(ry: 300, distance: 100, intensity: 0.5), 200, accuracy: 1e-9)
        XCTAssertEqual(
            OverscrollMath.cloudAway(ry: 300, distance: 100, intensity: 0, drift: 0.1), 190, accuracy: 1e-9)
    }

    func testSpreadGrowsAwayFromThePulledEdgeAndCaps() {
        XCTAssertEqual(OverscrollMath.spread(intensity: 0.5, fromEdge: 0), 0)
        XCTAssertEqual(OverscrollMath.spread(intensity: 0.5, fromEdge: 2), 10)
        XCTAssertEqual(OverscrollMath.spread(intensity: 0.5, fromEdge: 20), 30)
        XCTAssertEqual(OverscrollMath.spread(intensity: 0.5, fromEdge: -3), 0)

        let pulledDown = OverscrollDistances(top: 160, bottom: 0)
        XCTAssertEqual(OverscrollMath.spreadOffset(index: 2, count: 4, distances: pulledDown), 10)
        let pulledUp = OverscrollDistances(top: 0, bottom: 160)
        XCTAssertEqual(OverscrollMath.spreadOffset(index: 1, count: 4, distances: pulledUp), -10)
        XCTAssertEqual(OverscrollMath.spreadOffset(index: 3, count: 4, distances: pulledUp), 0)
    }

    func testLightMotionLoopsSeamlessly() {
        for index in 0..<5 {
            let start = OverscrollMath.lightMotion(time: 0, index: index)
            let end = OverscrollMath.lightMotion(time: 1, index: index)
            XCTAssertEqual(start.dx, end.dx, accuracy: 1e-9)
            XCTAssertEqual(start.dy, end.dy, accuracy: 1e-9)
            XCTAssertEqual(start.scale, end.scale, accuracy: 1e-9)
            XCTAssertEqual(start.flicker, end.flicker, accuracy: 1e-9)
        }
    }

    func testLightsMoveIndependently() {
        let first = OverscrollMath.lightMotion(time: 0.25, index: 0)
        let second = OverscrollMath.lightMotion(time: 0.25, index: 1)
        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(first, OverscrollMath.lightMotion(time: 0, index: 0))
    }

    func testLoopTimeRepeatsEveryTwelveSeconds() {
        let date = Date(timeIntervalSinceReferenceDate: 1_000_003)
        XCTAssertEqual(
            OverscrollMath.loopTime(at: date),
            OverscrollMath.loopTime(at: date.addingTimeInterval(12)),
            accuracy: 1e-6
        )
        XCTAssertEqual(OverscrollMath.loopTime(at: Date(timeIntervalSinceReferenceDate: 3)), 0.25, accuracy: 1e-9)
        XCTAssertEqual(OverscrollMath.loopTime(at: Date(timeIntervalSinceReferenceDate: -3)), 0.75, accuracy: 1e-9)
        let time = OverscrollMath.loopTime(at: Date())
        XCTAssertGreaterThanOrEqual(time, 0)
        XCTAssertLessThan(time, 1)
    }
}
