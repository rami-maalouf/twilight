import Foundation
import HealthKit
import OSLog
import SwiftData

struct HealthKitSleepPullResult: Equatable {
  let sampleCount: Int
  let nightCount: Int
  let insertedCount: Int
  let rehydratedCount: Int
  let message: String

  static func skipped(_ reason: String) -> HealthKitSleepPullResult {
    HealthKitSleepPullResult(
      sampleCount: 0,
      nightCount: 0,
      insertedCount: 0,
      rehydratedCount: 0,
      message: reason
    )
  }
}

@MainActor
final class HealthKitSleepSyncManager: ObservableObject {
  static let shared = HealthKitSleepSyncManager()

  enum AuthorizationState: String {
    case unavailable
    case notDetermined
    case denied
    case authorized

    var summary: String {
      switch self {
      case .unavailable:
        return "Apple Health is unavailable on this device."
      case .notDetermined:
        return "Permission is required before Twilight can sync sleep sessions."
      case .denied:
        return "Apple Health access is disabled for Twilight."
      case .authorized:
        return "Twilight can import sleep from Apple Health and save Twilight nights back."
      }
    }
  }

  @Published private(set) var authorizationState: AuthorizationState = .notDetermined
  @Published private(set) var isSyncingHistory = false
  @Published private(set) var lastErrorMessage: String?
  @Published private(set) var lastPullResult: HealthKitSleepPullResult?

  private let healthStore = HKHealthStore()
  private let sleepSettings = SleepSettings.shared
  private let logger = Logger(
    subsystem: "studio.orbitlabs.twilight",
    category: "HealthKitSleepSync"
  )
  private var inFlightSyncIdentifiers: Set<String> = []
  private var inFlightDeletionIdentifiers: Set<String> = []
  private var isBidirectionalSyncRunning = false

  private let queryAnchorDefaultsKey = "healthKitSleepSync.queryAnchor"
  private let importedSampleUUIDsDefaultsKey = "healthKitSleepSync.importedSampleUUIDs"

  private lazy var sleepType: HKCategoryType = {
    HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
  }()

  private var appBundleIdentifier: String {
    Bundle.main.bundleIdentifier ?? "studio.orbitlabs.twilight"
  }

  private init() {
    refreshAuthorizationStatus()
  }

  var isAvailable: Bool {
    HKHealthStore.isHealthDataAvailable()
  }

  func refreshAuthorizationStatus() {
    guard isAvailable else {
      authorizationState = .unavailable
      return
    }

    switch healthStore.authorizationStatus(for: sleepType) {
    case .notDetermined:
      authorizationState = .notDetermined
    case .sharingDenied:
      authorizationState = .denied
    case .sharingAuthorized:
      authorizationState = .authorized
    @unknown default:
      authorizationState = .denied
    }
  }

  @discardableResult
  func enableSync(in context: ModelContext) async -> Bool {
    guard isAvailable else {
      lastErrorMessage = HealthKitSleepSyncError.unavailable.localizedDescription
      sleepSettings.healthSyncEnabled = false
      refreshAuthorizationStatus()
      return false
    }

    do {
      // always request so read access is prompted even when write is already authorized.
      // authorizationStatus(for:) only reflects sharing (write), not read.
      try await healthStore.requestAuthorization(
        toShare: [sleepType],
        read: [sleepType]
      )
      refreshAuthorizationStatus()

      guard authorizationState == .authorized else {
        lastErrorMessage = HealthKitSleepSyncError.permissionDenied.localizedDescription
        sleepSettings.healthSyncEnabled = false
        return false
      }

      sleepSettings.healthSyncEnabled = true
      lastErrorMessage = nil
      await syncBidirectional(in: context, retryEmptyImport: true)
      return true
    } catch {
      lastErrorMessage = error.localizedDescription
      sleepSettings.healthSyncEnabled = false
      logger.error("HealthKit authorization failed: \(error.localizedDescription, privacy: .public)")
      return false
    }
  }

  func disableSync() {
    sleepSettings.healthSyncEnabled = false
    clearQueryAnchor()
    clearImportedSampleUUIDMap()
    refreshAuthorizationStatus()
  }

  /// inbound first, then outbound. safe to call whenever the app becomes active.
  func syncBidirectional(
    in context: ModelContext,
    retryEmptyImport: Bool = false
  ) async {
    guard sleepSettings.healthSyncEnabled else { return }

    refreshAuthorizationStatus()
    guard authorizationState == .authorized else { return }
    guard let sleepProfileId = sleepSettings.sleepProfileId else {
      logger.info("Skipping HealthKit sync because the sleep profile does not exist yet.")
      return
    }
    guard !DemoSleepDataManager.isCurrentProfileDemo(sleepProfileId) else { return }

    await runExclusiveHealthKitSync {
      do {
        var pullResult = try await importSleepHistory(in: context, forceFullRescan: false)

        // HealthKit can return an empty first read right after the permission sheet.
        if retryEmptyImport && pullResult.sampleCount == 0 {
          try await Task.sleep(for: .milliseconds(800))
          pullResult = try await importSleepHistory(in: context, forceFullRescan: true)
        }

        lastPullResult = pullResult
        logger.info("HealthKit inbound sync: \(pullResult.message, privacy: .public)")
        await syncSleepHistory(in: context, forceResync: false)
        lastErrorMessage = pullResult.insertedCount + pullResult.rehydratedCount == 0
          ? pullResult.message
          : nil
      } catch {
        lastErrorMessage = error.localizedDescription
        logger.error(
          "Bidirectional HealthKit sync failed: \(error.localizedDescription, privacy: .public)"
        )
      }
    }
  }

  func syncPendingSleepSessions(in context: ModelContext) async {
    await syncBidirectional(in: context)
  }

  func forceResyncSleepHistory(in context: ModelContext) async {
    guard sleepSettings.healthSyncEnabled else {
      lastPullResult = .skipped("Apple Health sync is turned off.")
      lastErrorMessage = lastPullResult?.message
      return
    }

    refreshAuthorizationStatus()
    guard authorizationState == .authorized else {
      lastPullResult = .skipped("Twilight does not have Apple Health permission.")
      lastErrorMessage = lastPullResult?.message
      return
    }
    guard sleepSettings.sleepProfileId != nil else {
      lastPullResult = .skipped("Create a sleep profile before pulling Apple Health data.")
      lastErrorMessage = lastPullResult?.message
      return
    }
    guard !DemoSleepDataManager.isCurrentProfileDemo(sleepSettings.sleepProfileId) else {
      lastPullResult = .skipped("Demo data does not sync with Apple Health.")
      lastErrorMessage = lastPullResult?.message
      return
    }

    await runExclusiveHealthKitSync {
      do {
        // keep tombstones; clear only the anchor so health history is re-read.
        clearQueryAnchor()
        clearImportedSampleUUIDMap()
        let pullResult = try await importSleepHistory(in: context, forceFullRescan: true)
        lastPullResult = pullResult
        await syncSleepHistory(in: context, forceResync: true)
        lastErrorMessage = pullResult.insertedCount + pullResult.rehydratedCount == 0
          ? pullResult.message
          : nil
      } catch {
        lastErrorMessage = error.localizedDescription
        lastPullResult = .skipped(error.localizedDescription)
        logger.error(
          "Forced HealthKit resync failed: \(error.localizedDescription, privacy: .public)"
        )
      }
    }
  }

  /// call after the sleep profile exists (onboarding finish) if sync was enabled earlier.
  func importIfNeeded(in context: ModelContext) async {
    guard sleepSettings.healthSyncEnabled else { return }
    await syncBidirectional(in: context)
  }

  private func syncSleepHistory(
    in context: ModelContext,
    forceResync: Bool
  ) async {
    guard sleepSettings.healthSyncEnabled else { return }

    refreshAuthorizationStatus()
    guard authorizationState == .authorized else { return }
    guard let sleepProfileId = sleepSettings.sleepProfileId else { return }
    guard !DemoSleepDataManager.isCurrentProfileDemo(sleepProfileId) else { return }

    if forceResync {
      prepareCompletedSessionsForForcedResync(
        in: context,
        profileID: sleepProfileId
      )
    } else {
      prepareCompletedSessionsForCurrentPayloadVersion(
        in: context,
        profileID: sleepProfileId
      )
    }

    let descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { session in
        session.blockedProfile.id == sleepProfileId
          && session.endTime != nil
          && session.needsHealthKitSync == true
          && session.isHealthKitImported == false
      },
      sortBy: [SortDescriptor(\.startTime, order: .forward)]
    )

    let sessions = (try? context.fetch(descriptor)) ?? []
    for session in sessions where session.isValidSession {
      await syncSessionIfNeeded(session)
    }
  }

  func syncSessionIfNeeded(_ session: BlockedProfileSession) async {
    guard sleepSettings.healthSyncEnabled else { return }

    refreshAuthorizationStatus()
    guard authorizationState == .authorized else { return }
    guard let sleepProfileId = sleepSettings.sleepProfileId else { return }
    guard !DemoSleepDataManager.isCurrentProfileDemo(sleepProfileId) else { return }
    guard session.blockedProfile.id == sleepProfileId else { return }
    guard session.endTime != nil else { return }
    guard session.isValidSession else { return }
    guard session.isTwilightOwnedForHealthKit else { return }

    if session.prepareForCurrentHealthKitPayload() {
      try? session.modelContext?.save()
    }

    guard session.needsHealthKitSync else { return }

    let syncIdentifier = session.healthKitSyncIdentifier
    guard !inFlightSyncIdentifiers.contains(syncIdentifier) else { return }
    inFlightSyncIdentifiers.insert(syncIdentifier)
    defer { inFlightSyncIdentifiers.remove(syncIdentifier) }

    do {
      let sample = try makeSample(for: session)
      try await save(sample)
      session.markHealthKitSynced()
      try? session.modelContext?.save()
      lastErrorMessage = nil
      logger.info("Synced sleep session \(session.id, privacy: .public) to Apple Health.")
    } catch {
      lastErrorMessage = error.localizedDescription
      logger.error(
        "Failed to sync sleep session \(session.id, privacy: .public): \(error.localizedDescription, privacy: .public)"
      )
    }
  }

  func handleLocalDeletion(
    of session: BlockedProfileSession,
    in context: ModelContext
  ) async {
    // capture before any mutation; adopt clears isHealthKitImported but keeps nightKey.
    let profileID = session.blockedProfile.id
    let syncIdentifier = session.healthKitSyncIdentifier
    let nightKey = session.healthKitExternalNightKey
    let shouldDeleteTwilightSamples = session.isTwilightOwnedForHealthKit
    let sessionID = session.id

    if let nightKey {
      upsertTombstone(nightKey: nightKey, in: context)
      removeImportedSampleUUIDs(for: sessionID)
      try? context.save()
    }

    // pure imports never wrote twilight samples; adopted / twilight-owned may have.
    if shouldDeleteTwilightSamples {
      await deleteSessionFromHealthKit(
        syncIdentifier: syncIdentifier,
        profileID: profileID
      )
    }
  }

  func deleteSessionFromHealthKit(
    syncIdentifier: String,
    profileID: UUID
  ) async {
    guard sleepSettings.healthSyncEnabled else { return }

    refreshAuthorizationStatus()
    guard authorizationState == .authorized else { return }
    guard sleepSettings.sleepProfileId == profileID else { return }
    guard !inFlightDeletionIdentifiers.contains(syncIdentifier) else { return }
    inFlightDeletionIdentifiers.insert(syncIdentifier)
    defer { inFlightDeletionIdentifiers.remove(syncIdentifier) }

    do {
      let deletedCount = try await deleteSamples(matching: syncIdentifier)
      lastErrorMessage = nil
      logger.info(
        "Deleted \(deletedCount, privacy: .public) Apple Health sample(s) for \(syncIdentifier, privacy: .public)."
      )
    } catch {
      lastErrorMessage = error.localizedDescription
      logger.error(
        "Failed to delete Apple Health sample(s) for \(syncIdentifier, privacy: .public): \(error.localizedDescription, privacy: .public)"
      )
    }
  }

  // MARK: - inbound

  @discardableResult
  private func importSleepHistory(
    in context: ModelContext,
    forceFullRescan: Bool
  ) async throws -> HealthKitSleepPullResult {
    guard let sleepProfileId = sleepSettings.sleepProfileId else {
      return .skipped("Create a sleep profile before pulling Apple Health data.")
    }
    guard
      let profile = try BlockedProfiles.findProfile(byID: sleepProfileId, in: context)
    else {
      logger.error(
        "Sleep profile \(sleepProfileId.uuidString, privacy: .public) was not found for HealthKit import."
      )
      return .skipped("Twilight couldn't find the sleep profile to import into.")
    }

    // sleep volume is small enough that a full sample read keeps night clustering
    // correct. anchored deltas alone can mis-cluster partial nights.
    _ = forceFullRescan
    let samples = try await fetchAllSleepSamples()
    let snapshots = samples.compactMap(makeSnapshot(from:))
    let nights = HealthKitSleepNightClusterer.clusterNights(
      from: snapshots,
      appBundleIdentifier: appBundleIdentifier
    )
    logger.info(
      "HealthKit returned \(samples.count, privacy: .public) sleep sample(s) clustered into \(nights.count, privacy: .public) night(s)."
    )

    let tombstonedNightKeys = Set(
      ((try? context.fetch(FetchDescriptor<HealthKitSleepTombstone>())) ?? []).map(\.nightKey)
    )
    let localSessions = fetchLocalSessionSnapshots(in: context, profileID: sleepProfileId)
    let healthNightKeys = Set(nights.map(\.nightKey))

    let actions = HealthKitSleepReconciler.reconcile(
      nights: nights,
      localSessions: localSessions,
      tombstonedNightKeys: tombstonedNightKeys
    )

    var didMutate = false
    var insertedCount = 0
    var updatedCount = 0
    var nextSampleUUIDMap: [String: Set<UUID>] = [:]

    for action in actions {
      switch action {
      case .skipTombstoned, .skipOverlapsTwilightOwned:
        continue
      case .skipOverlapsImported(let nightKey, let existingSessionID):
        logger.info(
          "Skipped Apple Health night \(nightKey, privacy: .public) overlapping imported session \(existingSessionID, privacy: .public)."
        )
        continue
      case .insert(let night):
        let session = BlockedProfileSession(
          tag: BlockedProfileSession.appleHealthImportTag,
          blockedProfile: profile,
          forceStarted: false
        )
        session.applyHealthKitImport(
          startTime: night.startDate,
          endTime: night.endDate,
          nightKey: night.nightKey,
          sourceBundleIdentifier: night.sourceBundleIdentifier,
          timeZoneIdentifier: night.timeZoneIdentifier
        )
        context.insert(session)
        nextSampleUUIDMap[session.id] = night.sampleUUIDs
        didMutate = true
        insertedCount += 1
        logger.info(
          "Imported Apple Health night \(night.nightKey, privacy: .public) as session \(session.id, privacy: .public)."
        )
      case .updateImported(let sessionID, let night):
        guard let session = try? BlockedProfileSession.findSession(byID: sessionID, in: context)
        else {
          continue
        }
        guard session.isHealthKitImported else { continue }

        let changed =
          session.startTime != night.startDate
          || session.endTime != night.endDate
          || session.healthKitExternalNightKey != night.nightKey

        if changed {
          session.applyHealthKitImport(
            startTime: night.startDate,
            endTime: night.endDate,
            nightKey: night.nightKey,
            sourceBundleIdentifier: night.sourceBundleIdentifier,
            timeZoneIdentifier: night.timeZoneIdentifier
          )
          didMutate = true
          updatedCount += 1
        }

        nextSampleUUIDMap[session.id] = night.sampleUUIDs
      }
    }

    let orphans = HealthKitSleepNightClusterer.orphanedTwilightSessions(
      from: snapshots,
      appBundleIdentifier: appBundleIdentifier,
      existingSessionIDs: Set(localSessions.map(\.id))
    )
    var rehydratedCount = 0

    for orphan in orphans {
      if (try? BlockedProfileSession.findSession(byID: orphan.sessionID, in: context)) != nil {
        continue
      }

      let session = BlockedProfileSession(
        tag: "Manual Log",
        blockedProfile: profile,
        forceStarted: false
      )
      session.id = orphan.sessionID
      session.startTime = orphan.startDate
      session.endTime = orphan.endDate
      session.isHealthKitImported = false
      session.needsHealthKitSync = false
      session.healthKitSyncVersion = BlockedProfileSession.minimumHealthKitSyncVersion
      let timeZone = orphan.timeZoneIdentifier ?? TimeZone.current.identifier
      session.startTimeZoneIdentifier = timeZone
      session.endTimeZoneIdentifier = timeZone
      context.insert(session)
      didMutate = true
      rehydratedCount += 1
      logger.info(
        "Rehydrated Twilight Apple Health session \(orphan.sessionID, privacy: .public)."
      )
    }

    // drop local imports that health no longer has, unless the user tombstoned them.
    for local in localSessions where local.isHealthKitImported {
      guard let nightKey = local.healthKitExternalNightKey else { continue }
      if tombstonedNightKeys.contains(nightKey) { continue }
      if healthNightKeys.contains(nightKey) { continue }

      if let session = try? BlockedProfileSession.findSession(byID: local.id, in: context) {
        context.delete(session)
        didMutate = true
        logger.info(
          "Removed imported session \(local.id, privacy: .public) after Apple Health night disappeared."
        )
      }
    }

    if didMutate {
      try context.save()
    }

    saveImportedSampleUUIDMap(nextSampleUUIDMap)

    // keep an anchor so future optimizations can switch to incremental reads.
    if let (_, _, newAnchor) = try? await fetchAnchoredSleepSamples(anchor: nil),
      let newAnchor
    {
      saveQueryAnchor(newAnchor)
    }

    let message: String
    if samples.isEmpty {
      message =
        "Apple Health on this device returned no sleep samples. Watch sleep usually lives on iPhone unless Health is syncing to this iPad. If sleep exists in the Health app, Twilight may not have read permission yet."
    } else if insertedCount + rehydratedCount + updatedCount == 0 {
      message =
        "Found \(samples.count) Apple Health sleep sample(s) in \(nights.count) night(s), but Twilight already has matching nights or they overlapped local sleep."
    } else {
      message =
        "Imported \(insertedCount + rehydratedCount) night(s) from Apple Health (\(samples.count) sample(s))."
    }

    return HealthKitSleepPullResult(
      sampleCount: samples.count,
      nightCount: nights.count + rehydratedCount,
      insertedCount: insertedCount,
      rehydratedCount: rehydratedCount,
      message: message
    )
  }

  private func fetchLocalSessionSnapshots(
    in context: ModelContext,
    profileID: UUID
  ) -> [HealthKitLocalSleepSessionSnapshot] {
    let descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { session in
        session.blockedProfile.id == profileID
      }
    )

    let sessions = (try? context.fetch(descriptor)) ?? []
    return sessions.map {
      HealthKitLocalSleepSessionSnapshot(
        id: $0.id,
        startDate: $0.startTime,
        endDate: $0.endTime,
        isHealthKitImported: $0.isHealthKitImported,
        healthKitExternalNightKey: $0.healthKitExternalNightKey
      )
    }
  }

  private func makeSnapshot(from sample: HKSample) -> HealthKitSleepSampleSnapshot? {
    guard let categorySample = sample as? HKCategorySample else { return nil }

    let kind: HealthKitSleepSampleKind
    switch categorySample.value {
    case HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
      HKCategoryValueSleepAnalysis.asleepCore.rawValue,
      HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
      HKCategoryValueSleepAnalysis.asleepREM.rawValue:
      kind = .asleep
    case HKCategoryValueSleepAnalysis.inBed.rawValue:
      kind = .inBed
    case HKCategoryValueSleepAnalysis.awake.rawValue:
      kind = .awake
    default:
      // unknown future sleep stages should still count as sleep, not get dropped.
      kind = .asleep
    }

    let syncIdentifier = categorySample.metadata?[HKMetadataKeySyncIdentifier] as? String
    let timeZoneIdentifier = categorySample.metadata?[HKMetadataKeyTimeZone] as? String

    return HealthKitSleepSampleSnapshot(
      uuid: categorySample.uuid,
      startDate: categorySample.startDate,
      endDate: categorySample.endDate,
      kind: kind,
      sourceBundleIdentifier: categorySample.sourceRevision.source.bundleIdentifier,
      syncIdentifier: syncIdentifier,
      timeZoneIdentifier: timeZoneIdentifier
    )
  }

  private func fetchAllSleepSamples() async throws -> [HKSample] {
    let predicate = HKSamplePredicate.categorySample(type: sleepType)
    let descriptor = HKSampleQueryDescriptor(
      predicates: [predicate],
      sortDescriptors: [SortDescriptor(\HKCategorySample.startDate, order: .forward)]
    )
    let samples = try await descriptor.result(for: healthStore)
    return samples
  }

  private func fetchAnchoredSleepSamples(
    anchor: HKQueryAnchor?
  ) async throws -> (added: [HKSample], deleted: [HKDeletedObject], anchor: HKQueryAnchor?) {
    try await withCheckedThrowingContinuation {
      (continuation: CheckedContinuation<
        (added: [HKSample], deleted: [HKDeletedObject], anchor: HKQueryAnchor?),
        Error
      >) in
      let query = HKAnchoredObjectQuery(
        type: sleepType,
        predicate: nil,
        anchor: anchor,
        limit: HKObjectQueryNoLimit
      ) { _, addedSamples, deletedObjects, newAnchor, error in
        if let error {
          continuation.resume(throwing: error)
          return
        }

        continuation.resume(
          returning: (
            added: addedSamples ?? [],
            deleted: deletedObjects ?? [],
            anchor: newAnchor
          )
        )
      }

      healthStore.execute(query)
    }
  }

  /// wait for any in-flight sync, then run exclusively on the main actor.
  private func runExclusiveHealthKitSync(_ body: () async -> Void) async {
    while isBidirectionalSyncRunning {
      try? await Task.sleep(for: .milliseconds(50))
    }
    isBidirectionalSyncRunning = true
    isSyncingHistory = true
    defer {
      isBidirectionalSyncRunning = false
      isSyncingHistory = false
    }
    await body()
  }

  // MARK: - outbound helpers

  private func makeSample(for session: BlockedProfileSession) throws -> HKCategorySample {
    guard let endTime = session.endTime, endTime > session.startTime else {
      throw HealthKitSleepSyncError.invalidInterval
    }

    guard let sessionTimeZoneIdentifier = session.healthKitMetadataTimeZoneIdentifier else {
      throw HealthKitSleepSyncError.missingTrackedTimeZone
    }

    if session.spansMultipleTrackedTimeZones {
      logger.warning(
        "Session \(session.id, privacy: .public) spans multiple tracked time zones. HealthKit supports one time zone per sample; using \(sessionTimeZoneIdentifier, privacy: .public)."
      )
    }

    var metadata: [String: Any] = [
      HKMetadataKeySyncIdentifier: session.healthKitSyncIdentifier,
      HKMetadataKeySyncVersion: NSNumber(
        value: max(
          BlockedProfileSession.minimumHealthKitSyncVersion,
          session.healthKitSyncVersion
        )
      ),
      HKMetadataKeyTimeZone: sessionTimeZoneIdentifier,
      HKMetadataKeyWasUserEntered: NSNumber(value: session.tag == "Manual Log"),
      "TwilightSessionID": session.id,
      "TwilightProfileID": session.blockedProfile.id.uuidString,
      "TwilightProfileName": session.blockedProfile.name,
    ]

    if let startTimeZoneIdentifier = session.healthKitStartTimeZoneIdentifier {
      metadata["TwilightStartTimeZoneIdentifier"] = startTimeZoneIdentifier
    }

    if let endTimeZoneIdentifier = session.healthKitEndTimeZoneIdentifier {
      metadata["TwilightEndTimeZoneIdentifier"] = endTimeZoneIdentifier
    }

    return HKCategorySample(
      type: sleepType,
      value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
      start: session.startTime,
      end: endTime,
      metadata: metadata
    )
  }

  private func save(_ sample: HKCategorySample) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      healthStore.save(sample) { success, error in
        if let error {
          continuation.resume(throwing: error)
          return
        }

        if success {
          continuation.resume(returning: ())
        } else {
          continuation.resume(throwing: HealthKitSleepSyncError.saveFailed)
        }
      }
    }
  }

  private func prepareCompletedSessionsForCurrentPayloadVersion(
    in context: ModelContext,
    profileID: UUID
  ) {
    let descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { session in
        session.blockedProfile.id == profileID
          && session.endTime != nil
          && session.isHealthKitImported == false
      }
    )

    let sessions = (try? context.fetch(descriptor)) ?? []
    var didMutate = false

    for session in sessions {
      didMutate = session.prepareForCurrentHealthKitPayload() || didMutate
    }

    if didMutate {
      try? context.save()
    }
  }

  private func prepareCompletedSessionsForForcedResync(
    in context: ModelContext,
    profileID: UUID
  ) {
    let descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { session in
        session.blockedProfile.id == profileID
          && session.endTime != nil
          && session.isHealthKitImported == false
      }
    )

    let sessions = (try? context.fetch(descriptor)) ?? []
    var didMutate = false

    for session in sessions where session.isValidSession {
      didMutate = session.forceHealthKitResync() || didMutate
    }

    if didMutate {
      try? context.save()
    }
  }

  private func deleteSamples(matching syncIdentifier: String) async throws -> Int {
    let predicate = HKQuery.predicateForObjects(
      withMetadataKey: HKMetadataKeySyncIdentifier,
      allowedValues: [syncIdentifier]
    )

    return try await withCheckedThrowingContinuation {
      (continuation: CheckedContinuation<Int, Error>) in
      healthStore.deleteObjects(of: sleepType, predicate: predicate) {
        success,
        deletedObjectCount,
        error in
        if let error {
          continuation.resume(throwing: error)
          return
        }

        if success {
          continuation.resume(returning: deletedObjectCount)
        } else {
          continuation.resume(throwing: HealthKitSleepSyncError.deleteFailed)
        }
      }
    }
  }

  private func upsertTombstone(nightKey: String, in context: ModelContext) {
    let descriptor = FetchDescriptor<HealthKitSleepTombstone>(
      predicate: #Predicate { $0.nightKey == nightKey }
    )

    if let existing = try? context.fetch(descriptor).first {
      existing.deletedAt = Date()
      return
    }

    context.insert(HealthKitSleepTombstone(nightKey: nightKey))
  }

  // MARK: - persisted sync state

  private func loadQueryAnchor() -> HKQueryAnchor? {
    guard let data = UserDefaults.standard.data(forKey: queryAnchorDefaultsKey) else {
      return nil
    }

    do {
      let anchor = try NSKeyedUnarchiver.unarchivedObject(
        ofClass: HKQueryAnchor.self,
        from: data
      )
      return anchor
    } catch {
      logger.error(
        "Failed to decode HealthKit query anchor: \(error.localizedDescription, privacy: .public)"
      )
      return nil
    }
  }

  private func saveQueryAnchor(_ anchor: HKQueryAnchor) {
    do {
      let data = try NSKeyedArchiver.archivedData(
        withRootObject: anchor,
        requiringSecureCoding: true
      )
      UserDefaults.standard.set(data, forKey: queryAnchorDefaultsKey)
    } catch {
      logger.error(
        "Failed to encode HealthKit query anchor: \(error.localizedDescription, privacy: .public)"
      )
    }
  }

  private func clearQueryAnchor() {
    UserDefaults.standard.removeObject(forKey: queryAnchorDefaultsKey)
  }

  private func loadImportedSampleUUIDMap() -> [String: Set<UUID>] {
    guard
      let raw = UserDefaults.standard.dictionary(forKey: importedSampleUUIDsDefaultsKey)
        as? [String: [String]]
    else {
      return [:]
    }

    var mapped: [String: Set<UUID>] = [:]
    for (sessionID, uuidStrings) in raw {
      mapped[sessionID] = Set(uuidStrings.compactMap(UUID.init(uuidString:)))
    }
    return mapped
  }

  private func saveImportedSampleUUIDMap(_ map: [String: Set<UUID>]) {
    let raw = map.mapValues { Array($0.map(\.uuidString)).sorted() }
    UserDefaults.standard.set(raw, forKey: importedSampleUUIDsDefaultsKey)
  }

  private func storeImportedSampleUUIDs(_ uuids: Set<UUID>, for sessionID: String) {
    var map = loadImportedSampleUUIDMap()
    map[sessionID] = uuids
    saveImportedSampleUUIDMap(map)
  }

  private func removeImportedSampleUUIDs(for sessionID: String) {
    var map = loadImportedSampleUUIDMap()
    map.removeValue(forKey: sessionID)
    saveImportedSampleUUIDMap(map)
  }

  private func clearImportedSampleUUIDMap() {
    UserDefaults.standard.removeObject(forKey: importedSampleUUIDsDefaultsKey)
  }
}

private enum HealthKitSleepSyncError: LocalizedError {
  case unavailable
  case permissionDenied
  case invalidInterval
  case missingTrackedTimeZone
  case saveFailed
  case deleteFailed

  var errorDescription: String? {
    switch self {
    case .unavailable:
      return "Apple Health is unavailable on this device."
    case .permissionDenied:
      return "Twilight needs Apple Health permission to sync sleep sessions."
    case .invalidInterval:
      return "This sleep session has an invalid sleep/wake interval."
    case .missingTrackedTimeZone:
      return "This sleep log is missing the time zone it was recorded in. Edit and save the log before syncing it to Apple Health."
    case .saveFailed:
      return "Apple Health rejected this sleep session."
    case .deleteFailed:
      return "Twilight couldn't remove the matching Apple Health sleep entry."
    }
  }
}
