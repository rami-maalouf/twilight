import Foundation

enum HealthKitSleepSampleKind: Equatable {
  case asleep
  case inBed
  case awake
  case other
}

/// healthkit-free sample snapshot so clustering and reconcile rules are unit-testable.
struct HealthKitSleepSampleSnapshot: Equatable {
  let uuid: UUID
  let startDate: Date
  let endDate: Date
  let kind: HealthKitSleepSampleKind
  let sourceBundleIdentifier: String
  let syncIdentifier: String?
  let timeZoneIdentifier: String?

  var duration: TimeInterval {
    endDate.timeIntervalSince(startDate)
  }
}

struct HealthKitSleepNightCluster: Equatable {
  let nightKey: String
  let startDate: Date
  let endDate: Date
  let sourceBundleIdentifier: String
  let timeZoneIdentifier: String?
  let sampleUUIDs: Set<UUID>

  var duration: TimeInterval {
    endDate.timeIntervalSince(startDate)
  }
}

struct HealthKitTwilightOrphan: Equatable {
  let sessionID: String
  let startDate: Date
  let endDate: Date
  let timeZoneIdentifier: String?
}

enum HealthKitSleepNightClusterer {
  static let maxGapBetweenSamples: TimeInterval = 3 * 60 * 60
  static let minimumNightDuration: TimeInterval = BlockedProfileSession.minimumDuration
  static let twilightSyncIdentifierPrefix = BlockedProfileSession.healthKitSyncIdentifierPrefix

  static func isTwilightAuthored(
    sample: HealthKitSleepSampleSnapshot,
    appBundleIdentifier: String
  ) -> Bool {
    if sample.sourceBundleIdentifier == appBundleIdentifier {
      return true
    }

    if let syncIdentifier = sample.syncIdentifier,
      syncIdentifier.hasPrefix(twilightSyncIdentifierPrefix)
    {
      return true
    }

    return false
  }

  static func clusterNights(
    from samples: [HealthKitSleepSampleSnapshot],
    appBundleIdentifier: String,
    calendar: Calendar = .current
  ) -> [HealthKitSleepNightCluster] {
    let foreignSamples = samples.filter { sample in
      !isTwilightAuthored(sample: sample, appBundleIdentifier: appBundleIdentifier)
        && sample.kind != .awake
        && sample.kind != .other
        && sample.endDate > sample.startDate
    }

    let groupedBySource = Dictionary(grouping: foreignSamples) {
      $0.sourceBundleIdentifier
    }

    var nights: [HealthKitSleepNightCluster] = []

    for (sourceBundleIdentifier, sourceSamples) in groupedBySource {
      let sorted = sourceSamples.sorted { lhs, rhs in
        if lhs.startDate == rhs.startDate {
          return lhs.endDate < rhs.endDate
        }
        return lhs.startDate < rhs.startDate
      }

      var currentBatch: [HealthKitSleepSampleSnapshot] = []

      for sample in sorted {
        if let last = currentBatch.last {
          let gap = sample.startDate.timeIntervalSince(last.endDate)
          if gap > maxGapBetweenSamples {
            if let night = makeNight(
              from: currentBatch,
              sourceBundleIdentifier: sourceBundleIdentifier,
              calendar: calendar
            ) {
              nights.append(night)
            }
            currentBatch = []
          }
        }

        currentBatch.append(sample)
      }

      if let night = makeNight(
        from: currentBatch,
        sourceBundleIdentifier: sourceBundleIdentifier,
        calendar: calendar
      ) {
        nights.append(night)
      }
    }

    return nights.sorted { $0.startDate < $1.startDate }
  }

  private static func makeNight(
    from samples: [HealthKitSleepSampleSnapshot],
    sourceBundleIdentifier: String,
    calendar: Calendar
  ) -> HealthKitSleepNightCluster? {
    guard !samples.isEmpty else { return nil }

    let asleepSamples = samples.filter { $0.kind == .asleep }
    let envelopeSamples = asleepSamples.isEmpty ? samples.filter { $0.kind == .inBed } : asleepSamples
    guard !envelopeSamples.isEmpty else { return nil }

    let startDate = envelopeSamples.map(\.startDate).min()!
    let endDate = envelopeSamples.map(\.endDate).max()!
    guard endDate.timeIntervalSince(startDate) >= minimumNightDuration else {
      return nil
    }

    let wakeDay = calendar.startOfDay(for: endDate)
    let wakeDayKey = wakeDay.timeIntervalSince1970
    let nightKey =
      "\(sourceBundleIdentifier)|\(Int(wakeDayKey))|\(Int(startDate.timeIntervalSince1970))"

    let timeZoneIdentifier =
      envelopeSamples.compactMap(\.timeZoneIdentifier).first
      ?? samples.compactMap(\.timeZoneIdentifier).first

    return HealthKitSleepNightCluster(
      nightKey: nightKey,
      startDate: startDate,
      endDate: endDate,
      sourceBundleIdentifier: sourceBundleIdentifier,
      timeZoneIdentifier: timeZoneIdentifier,
      sampleUUIDs: Set(samples.map(\.uuid))
    )
  }

  static func twilightSessionID(from sample: HealthKitSleepSampleSnapshot) -> String? {
    guard let syncIdentifier = sample.syncIdentifier,
      syncIdentifier.hasPrefix(twilightSyncIdentifierPrefix)
    else {
      return nil
    }

    let sessionID = String(syncIdentifier.dropFirst(twilightSyncIdentifierPrefix.count))
    return sessionID.isEmpty ? nil : sessionID
  }

  static func orphanedTwilightSessions(
    from samples: [HealthKitSleepSampleSnapshot],
    appBundleIdentifier: String,
    existingSessionIDs: Set<String>
  ) -> [HealthKitTwilightOrphan] {
    let twilightSamples = samples.filter { sample in
      isTwilightAuthored(sample: sample, appBundleIdentifier: appBundleIdentifier)
        && sample.kind != .awake
        && sample.endDate > sample.startDate
    }

    var grouped: [String: [HealthKitSleepSampleSnapshot]] = [:]
    for sample in twilightSamples {
      guard let sessionID = twilightSessionID(from: sample) else { continue }
      if existingSessionIDs.contains(sessionID) { continue }
      grouped[sessionID, default: []].append(sample)
    }

    return grouped.compactMap { sessionID, group in
      let envelope = group.filter { $0.kind == .asleep }
      let used = envelope.isEmpty ? group.filter { $0.kind == .inBed || $0.kind == .other } : envelope
      guard !used.isEmpty else { return nil }

      let startDate = used.map(\.startDate).min()!
      let endDate = used.map(\.endDate).max()!
      guard endDate.timeIntervalSince(startDate) >= minimumNightDuration else {
        return nil
      }

      return HealthKitTwilightOrphan(
        sessionID: sessionID,
        startDate: startDate,
        endDate: endDate,
        timeZoneIdentifier: used.compactMap(\.timeZoneIdentifier).first
      )
    }
    .sorted { $0.startDate < $1.startDate }
  }
}
