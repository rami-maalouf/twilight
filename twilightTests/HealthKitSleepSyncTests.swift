import Foundation
import XCTest
@testable import twilight

final class HealthKitSleepNightClustererTests: XCTestCase {
  private let appBundle = "studio.orbitlabs.twilight"
  private let watchBundle = "com.apple.health.watch"
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }()

  func testCollapsesStageSamplesIntoOneNight() {
    let nightStart = date(2026, 8, 10, 23, 0)
    let samples = [
      sample(start: nightStart, end: nightStart.addingTimeInterval(2 * 3600), kind: .asleep),
      sample(
        start: nightStart.addingTimeInterval(2 * 3600),
        end: nightStart.addingTimeInterval(4 * 3600),
        kind: .asleep
      ),
      sample(
        start: nightStart.addingTimeInterval(4 * 3600),
        end: nightStart.addingTimeInterval(7 * 3600),
        kind: .asleep
      ),
    ]

    let nights = HealthKitSleepNightClusterer.clusterNights(
      from: samples,
      appBundleIdentifier: appBundle,
      calendar: calendar
    )

    XCTAssertEqual(nights.count, 1)
    XCTAssertEqual(nights[0].startDate, nightStart)
    XCTAssertEqual(nights[0].endDate, nightStart.addingTimeInterval(7 * 3600))
  }

  func testGapOverThreeHoursSplitsNights() {
    let firstStart = date(2026, 8, 10, 1, 0)
    let secondStart = date(2026, 8, 10, 8, 0)
    let samples = [
      sample(start: firstStart, end: firstStart.addingTimeInterval(2 * 3600), kind: .asleep),
      sample(start: secondStart, end: secondStart.addingTimeInterval(2 * 3600), kind: .asleep),
    ]

    let nights = HealthKitSleepNightClusterer.clusterNights(
      from: samples,
      appBundleIdentifier: appBundle,
      calendar: calendar
    )

    XCTAssertEqual(nights.count, 2)
  }

  func testIgnoresTwilightAuthoredSamples() {
    let start = date(2026, 8, 10, 23, 0)
    let samples = [
      sample(
        start: start,
        end: start.addingTimeInterval(7 * 3600),
        kind: .asleep,
        source: appBundle,
        syncIdentifier: "twilight.sleep-session.abc"
      ),
      sample(
        start: start.addingTimeInterval(24 * 3600),
        end: start.addingTimeInterval(31 * 3600),
        kind: .asleep
      ),
    ]

    let nights = HealthKitSleepNightClusterer.clusterNights(
      from: samples,
      appBundleIdentifier: appBundle,
      calendar: calendar
    )

    XCTAssertEqual(nights.count, 1)
    XCTAssertEqual(nights[0].startDate, start.addingTimeInterval(24 * 3600))
  }

  func testPrefersAsleepEnvelopeOverInBed() {
    let start = date(2026, 8, 10, 22, 0)
    let asleepStart = start.addingTimeInterval(3600)
    let samples = [
      sample(start: start, end: start.addingTimeInterval(9 * 3600), kind: .inBed),
      sample(start: asleepStart, end: asleepStart.addingTimeInterval(7 * 3600), kind: .asleep),
    ]

    let nights = HealthKitSleepNightClusterer.clusterNights(
      from: samples,
      appBundleIdentifier: appBundle,
      calendar: calendar
    )

    XCTAssertEqual(nights.count, 1)
    XCTAssertEqual(nights[0].startDate, asleepStart)
    XCTAssertEqual(nights[0].endDate, asleepStart.addingTimeInterval(7 * 3600))
  }

  func testRehydratesOrphanedTwilightSamples() {
    let start = date(2026, 8, 10, 23, 0)
    let samples = [
      sample(
        start: start,
        end: start.addingTimeInterval(7 * 3600),
        kind: .asleep,
        source: appBundle,
        syncIdentifier: "twilight.sleep-session.old-night"
      ),
      sample(
        start: start.addingTimeInterval(24 * 3600),
        end: start.addingTimeInterval(31 * 3600),
        kind: .asleep,
        source: appBundle,
        syncIdentifier: "twilight.sleep-session.already-local"
      ),
    ]

    let orphans = HealthKitSleepNightClusterer.orphanedTwilightSessions(
      from: samples,
      appBundleIdentifier: appBundle,
      existingSessionIDs: ["already-local"]
    )

    XCTAssertEqual(orphans.map(\.sessionID), ["old-night"])
    XCTAssertEqual(orphans[0].startDate, start)
  }

  private func sample(
    start: Date,
    end: Date,
    kind: HealthKitSleepSampleKind,
    source: String? = nil,
    syncIdentifier: String? = nil
  ) -> HealthKitSleepSampleSnapshot {
    HealthKitSleepSampleSnapshot(
      uuid: UUID(),
      startDate: start,
      endDate: end,
      kind: kind,
      sourceBundleIdentifier: source ?? watchBundle,
      syncIdentifier: syncIdentifier,
      timeZoneIdentifier: "UTC"
    )
  }

  private func date(
    _ year: Int,
    _ month: Int,
    _ day: Int,
    _ hour: Int,
    _ minute: Int
  ) -> Date {
    calendar.date(
      from: DateComponents(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute
      )
    )!
  }
}

final class HealthKitSleepReconcilerTests: XCTestCase {
  private let watchBundle = "com.apple.health.watch"
  private let autoSleepBundle = "com.tantsissa.AutoSleep"

  func testSkipsTombstonedNight() {
    let night = makeNight(startOffset: 0, duration: 7 * 3600)
    let action = HealthKitSleepReconciler.reconcile(
      night: night,
      localSessions: [],
      tombstonedNightKeys: [night.nightKey]
    )

    XCTAssertEqual(action, .skipTombstoned(nightKey: night.nightKey))
  }

  func testSkipsOverlapWithTwilightOwnedSession() {
    let night = makeNight(startOffset: 0, duration: 7 * 3600)
    let local = HealthKitLocalSleepSessionSnapshot(
      id: "local-1",
      startDate: night.startDate.addingTimeInterval(30 * 60),
      endDate: night.endDate.addingTimeInterval(-30 * 60),
      isHealthKitImported: false,
      healthKitExternalNightKey: nil
    )

    let action = HealthKitSleepReconciler.reconcile(
      night: night,
      localSessions: [local],
      tombstonedNightKeys: []
    )

    XCTAssertEqual(
      action,
      .skipOverlapsTwilightOwned(nightKey: night.nightKey, sessionID: "local-1")
    )
  }

  func testUpdatesImportedNight() {
    let night = makeNight(startOffset: 0, duration: 8 * 3600)
    let local = HealthKitLocalSleepSessionSnapshot(
      id: "imported-1",
      startDate: night.startDate,
      endDate: night.endDate.addingTimeInterval(-3600),
      isHealthKitImported: true,
      healthKitExternalNightKey: night.nightKey
    )

    let action = HealthKitSleepReconciler.reconcile(
      night: night,
      localSessions: [local],
      tombstonedNightKeys: []
    )

    XCTAssertEqual(action, .updateImported(sessionID: "imported-1", night: night))
  }

  func testInsertsWhenNoLocalMatch() {
    let night = makeNight(startOffset: 0, duration: 7 * 3600)
    let action = HealthKitSleepReconciler.reconcile(
      night: night,
      localSessions: [],
      tombstonedNightKeys: []
    )

    XCTAssertEqual(action, .insert(night))
  }

  func testSkipsOverlapWithExistingImportedSession() {
    let existing = makeNight(
      startOffset: 0,
      duration: 7 * 3600,
      source: watchBundle
    )
    let overlapping = makeNight(
      startOffset: 30 * 60,
      duration: 7 * 3600,
      source: autoSleepBundle
    )
    let local = HealthKitLocalSleepSessionSnapshot(
      id: "imported-1",
      startDate: existing.startDate,
      endDate: existing.endDate,
      isHealthKitImported: true,
      healthKitExternalNightKey: existing.nightKey
    )

    let action = HealthKitSleepReconciler.reconcile(
      night: overlapping,
      localSessions: [local],
      tombstonedNightKeys: []
    )

    XCTAssertEqual(
      action,
      .skipOverlapsImported(nightKey: overlapping.nightKey, existingSessionID: "imported-1")
    )
  }

  func testBatchUpdatesMatchingImportedAndSkipsOverlappingForeign() {
    let existing = makeNight(
      startOffset: 0,
      duration: 7 * 3600,
      source: watchBundle
    )
    let overlapping = makeNight(
      startOffset: 30 * 60,
      duration: 7 * 3600,
      source: autoSleepBundle
    )
    let local = HealthKitLocalSleepSessionSnapshot(
      id: "imported-1",
      startDate: existing.startDate,
      endDate: existing.endDate,
      isHealthKitImported: true,
      healthKitExternalNightKey: existing.nightKey
    )

    let actions = HealthKitSleepReconciler.reconcile(
      nights: [overlapping, existing],
      localSessions: [local],
      tombstonedNightKeys: []
    )

    XCTAssertEqual(
      actions,
      [
        .updateImported(sessionID: "imported-1", night: existing),
        .skipOverlapsImported(
          nightKey: overlapping.nightKey,
          existingSessionID: "imported-1"
        ),
      ]
    )
  }

  func testBatchSkipsLaterOverlappingForeignInsert() {
    let earlier = makeNight(
      startOffset: 0,
      duration: 7 * 3600,
      source: watchBundle
    )
    let later = makeNight(
      startOffset: 45 * 60,
      duration: 6 * 3600,
      source: autoSleepBundle
    )

    // reverse input order so startDate sorting is what keeps the earlier night.
    let actions = HealthKitSleepReconciler.reconcile(
      nights: [later, earlier],
      localSessions: [],
      tombstonedNightKeys: []
    )

    XCTAssertEqual(actions.count, 2)
    XCTAssertEqual(actions[0], .insert(earlier))
    XCTAssertEqual(
      actions[1],
      .skipOverlapsImported(nightKey: later.nightKey, existingSessionID: earlier.nightKey)
    )
  }

  func testDeletionIgnoresTwilightAuthoredSamples() {
    let deleted = Set([UUID()])
    let actions = HealthKitSleepReconciler.deletionAction(
      deletedSampleUUIDs: deleted,
      nightSampleUUIDsBySessionID: ["imported-1": deleted],
      importedSessionIDs: ["imported-1"],
      twilightAuthoredSampleUUIDs: deleted
    )

    XCTAssertEqual(actions, [.ignore])
  }

  func testDeletionRemovesImportedSessionForForeignSamples() {
    let deleted = UUID()
    let actions = HealthKitSleepReconciler.deletionAction(
      deletedSampleUUIDs: [deleted],
      nightSampleUUIDsBySessionID: ["imported-1": [deleted]],
      importedSessionIDs: ["imported-1"],
      twilightAuthoredSampleUUIDs: []
    )

    XCTAssertEqual(actions, [.deleteImportedSession(sessionID: "imported-1")])
  }

  private func makeNight(
    startOffset: TimeInterval,
    duration: TimeInterval,
    source: String? = nil
  ) -> HealthKitSleepNightCluster {
    let bundle = source ?? watchBundle
    let start = Date(timeIntervalSince1970: 1_776_000_000 + startOffset)
    let end = start.addingTimeInterval(duration)
    return HealthKitSleepNightCluster(
      nightKey: "\(bundle)|test|\(Int(start.timeIntervalSince1970))",
      startDate: start,
      endDate: end,
      sourceBundleIdentifier: bundle,
      timeZoneIdentifier: "UTC",
      sampleUUIDs: [UUID()]
    )
  }
}
