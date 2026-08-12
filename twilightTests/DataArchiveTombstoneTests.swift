import Foundation
import XCTest
@testable import twilight

final class DataArchiveTombstoneTests: XCTestCase {
  func testHealthKitSleepTombstonesRoundTrip() throws {
    let deletedAt = Date(timeIntervalSince1970: 1_723_420_800)
    let payload = makeMinimalPayload(
      tombstones: [
        DataArchiveHealthKitSleepTombstoneRecord(
          nightKey: "2026-08-10",
          deletedAt: deletedAt
        )
      ]
    )

    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode(payload)

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let decoded = try decoder.decode(DataArchivePayload.self, from: data)

    XCTAssertEqual(decoded.healthKitSleepTombstones.count, 1)
    XCTAssertEqual(decoded.healthKitSleepTombstones[0].nightKey, "2026-08-10")
    XCTAssertEqual(
      decoded.healthKitSleepTombstones[0].deletedAt.timeIntervalSince1970,
      deletedAt.timeIntervalSince1970,
      accuracy: 1
    )
  }

  func testMissingHealthKitSleepTombstonesKeyDecodesAsEmpty() throws {
    let payload = makeMinimalPayload(tombstones: [])
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode(payload)

    var jsonObject = try XCTUnwrap(
      JSONSerialization.jsonObject(with: data) as? [String: Any]
    )
    jsonObject.removeValue(forKey: "healthKitSleepTombstones")
    let strippedData = try JSONSerialization.data(withJSONObject: jsonObject)

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let decoded = try decoder.decode(DataArchivePayload.self, from: strippedData)

    XCTAssertEqual(decoded.healthKitSleepTombstones, [])
  }

  private func makeMinimalPayload(
    tombstones: [DataArchiveHealthKitSleepTombstoneRecord]
  ) -> DataArchivePayload {
    DataArchivePayload(
      metadata: DataArchiveMetadata(
        archiveType: "twilight-full-backup",
        schemaVersion: 2,
        exportedAt: Date(timeIntervalSince1970: 1_723_421_000),
        timeZoneIdentifier: "UTC",
        appVersion: "1.0"
      ),
      sleepSettings: DataArchiveSleepSettings(
        isOnboarded: true,
        optimalSleepMinutes: 23 * 60,
        optimalWakeMinutes: 7 * 60,
        sleepProfileId: nil,
        windDownReminderEnabled: false,
        healthSyncEnabled: true
      ),
      appearance: DataArchiveAppearanceSettings(
        themeMode: "system",
        colorPalette: "default"
      ),
      profiles: [],
      sessions: [],
      sharedState: DataArchiveSharedState(
        activeSharedSession: nil,
        completedScheduleSessions: []
      ),
      healthKitSleepTombstones: tombstones
    )
  }
}
