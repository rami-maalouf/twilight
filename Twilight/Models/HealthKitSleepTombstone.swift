import Foundation
import SwiftData

@Model
final class HealthKitSleepTombstone {
  @Attribute(.unique) var nightKey: String
  var deletedAt: Date

  init(nightKey: String, deletedAt: Date = Date()) {
    self.nightKey = nightKey
    self.deletedAt = deletedAt
  }
}
