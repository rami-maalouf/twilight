import Foundation
import HealthKit
import OSLog
import SwiftData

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
        return "Permission is required before Twilight can write sleep sessions."
      case .denied:
        return "Apple Health access is disabled for Twilight."
      case .authorized:
        return "Completed sleep sessions will sync to Apple Health."
      }
    }
  }

  @Published private(set) var authorizationState: AuthorizationState = .notDetermined
  @Published private(set) var isSyncingHistory = false
  @Published private(set) var lastErrorMessage: String?

  private let healthStore = HKHealthStore()
  private let sleepSettings = SleepSettings.shared
  private let logger = Logger(
    subsystem: "studio.orbitlabs.twilight",
    category: "HealthKitSleepSync"
  )
  private var inFlightSyncIdentifiers: Set<String> = []
  private var inFlightDeletionIdentifiers: Set<String> = []

  private lazy var sleepType: HKCategoryType = {
    HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
  }()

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
      if authorizationState != .authorized {
        try await healthStore.requestAuthorization(
          toShare: [sleepType],
          read: [sleepType]
        )
        refreshAuthorizationStatus()
      }

      guard authorizationState == .authorized else {
        lastErrorMessage = HealthKitSleepSyncError.permissionDenied.localizedDescription
        sleepSettings.healthSyncEnabled = false
        return false
      }

      sleepSettings.healthSyncEnabled = true
      lastErrorMessage = nil
      await forceResyncSleepHistory(in: context)
      return true
    } catch {
      lastErrorMessage = error.localizedDescription
      sleepSettings.healthSyncEnabled = false
      logger.error("HealthKit authorization failed: \(error.localizedDescription, privacy: .public)")
      return false
    }
  }

  func syncPendingSleepSessions(in context: ModelContext) async {
    await syncSleepHistory(in: context, forceResync: false)
  }

  func forceResyncSleepHistory(in context: ModelContext) async {
    await syncSleepHistory(in: context, forceResync: true)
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
      },
      sortBy: [SortDescriptor(\.startTime, order: .forward)]
    )

    let sessions = (try? context.fetch(descriptor)) ?? []
    if sessions.isEmpty {
      return
    }

    isSyncingHistory = true
    defer { isSyncingHistory = false }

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

    return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int, Error>) in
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
      return "Twilight needs Apple Health permission to export sleep sessions."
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
