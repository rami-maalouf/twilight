import Foundation

struct HealthKitLocalSleepSessionSnapshot: Equatable {
  let id: String
  let startDate: Date
  let endDate: Date?
  let isHealthKitImported: Bool
  let healthKitExternalNightKey: String?
}

enum HealthKitSleepReconcileAction: Equatable {
  case skipTombstoned(nightKey: String)
  case skipOverlapsTwilightOwned(nightKey: String, sessionID: String)
  case skipOverlapsImported(nightKey: String, existingSessionID: String)
  case insert(HealthKitSleepNightCluster)
  case updateImported(
    sessionID: String,
    night: HealthKitSleepNightCluster
  )
}

enum HealthKitSleepDeletionAction: Equatable {
  case ignore
  case deleteImportedSession(sessionID: String)
}

enum HealthKitSleepReconciler {
  static func reconcile(
    nights: [HealthKitSleepNightCluster],
    localSessions: [HealthKitLocalSleepSessionSnapshot],
    tombstonedNightKeys: Set<String>
  ) -> [HealthKitSleepReconcileAction] {
    // prefer first by startDate ascending; skip later overlapping inserts
    // within the same reconcile batch by tracking newly accepted insert intervals.
    let sorted = nights.sorted { $0.startDate < $1.startDate }
    var actions: [HealthKitSleepReconcileAction] = []
    var acceptedInserts: [(nightKey: String, start: Date, end: Date)] = []

    for night in sorted {
      var action = reconcile(
        night: night,
        localSessions: localSessions,
        tombstonedNightKeys: tombstonedNightKeys
      )

      if case .insert = action {
        if let kept = acceptedInserts.first(where: {
          intervalsOverlap(
            nightStart: night.startDate,
            nightEnd: night.endDate,
            sessionStart: $0.start,
            sessionEnd: $0.end
          )
        }) {
          // existingSessionID carries the kept night's nightKey for in-batch skips
          // (no local session id yet).
          action = .skipOverlapsImported(
            nightKey: night.nightKey,
            existingSessionID: kept.nightKey
          )
        } else {
          acceptedInserts.append(
            (nightKey: night.nightKey, start: night.startDate, end: night.endDate)
          )
        }
      }

      actions.append(action)
    }

    return actions
  }

  static func reconcile(
    night: HealthKitSleepNightCluster,
    localSessions: [HealthKitLocalSleepSessionSnapshot],
    tombstonedNightKeys: Set<String>
  ) -> HealthKitSleepReconcileAction {
    if tombstonedNightKeys.contains(night.nightKey) {
      return .skipTombstoned(nightKey: night.nightKey)
    }

    if let imported = localSessions.first(where: {
      $0.isHealthKitImported && $0.healthKitExternalNightKey == night.nightKey
    }) {
      return .updateImported(sessionID: imported.id, night: night)
    }

    if let overlappingOwned = localSessions.first(where: {
      !$0.isHealthKitImported && intervalsOverlap(
        nightStart: night.startDate,
        nightEnd: night.endDate,
        sessionStart: $0.startDate,
        sessionEnd: $0.endDate
      )
    }) {
      return .skipOverlapsTwilightOwned(
        nightKey: night.nightKey,
        sessionID: overlappingOwned.id
      )
    }

    if let overlappingImported = localSessions.first(where: {
      $0.isHealthKitImported && intervalsOverlap(
        nightStart: night.startDate,
        nightEnd: night.endDate,
        sessionStart: $0.startDate,
        sessionEnd: $0.endDate
      )
    }) {
      return .skipOverlapsImported(
        nightKey: night.nightKey,
        existingSessionID: overlappingImported.id
      )
    }

    return .insert(night)
  }

  static func deletionAction(
    deletedSampleUUIDs: Set<UUID>,
    nightSampleUUIDsBySessionID: [String: Set<UUID>],
    importedSessionIDs: Set<String>,
    twilightAuthoredSampleUUIDs: Set<UUID>
  ) -> [HealthKitSleepDeletionAction] {
    guard !deletedSampleUUIDs.isEmpty else { return [] }

    let foreignDeletes = deletedSampleUUIDs.subtracting(twilightAuthoredSampleUUIDs)
    guard !foreignDeletes.isEmpty else {
      return [.ignore]
    }

    var actions: [HealthKitSleepDeletionAction] = []

    for (sessionID, sampleUUIDs) in nightSampleUUIDsBySessionID {
      guard importedSessionIDs.contains(sessionID) else { continue }
      if !sampleUUIDs.isDisjoint(with: foreignDeletes) {
        // if any sample from this imported night disappeared, drop the local
        // import. a later anchored pull can recreate a rebuilt night if health
        // still has remaining samples.
        actions.append(.deleteImportedSession(sessionID: sessionID))
      }
    }

    if actions.isEmpty {
      actions.append(.ignore)
    }

    return actions
  }

  static func intervalsOverlap(
    nightStart: Date,
    nightEnd: Date,
    sessionStart: Date,
    sessionEnd: Date?
  ) -> Bool {
    let resolvedSessionEnd = sessionEnd ?? .distantFuture
    return nightStart < resolvedSessionEnd && sessionStart < nightEnd
  }
}
