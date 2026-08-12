import Foundation
import SwiftData

@Model
class BlockedProfileSession {
  @Attribute(.unique) var id: String
  var tag: String

  @Relationship var blockedProfile: BlockedProfiles

  var startTime: Date
  var endTime: Date?

  var breakStartTime: Date?
  var breakEndTime: Date?

  var startTimeZoneIdentifier: String?
  var endTimeZoneIdentifier: String?
  var breakStartTimeZoneIdentifier: String?
  var breakEndTimeZoneIdentifier: String?

  var forceStarted: Bool = false
  var needsHealthKitSync: Bool = true
  var healthKitSyncVersion: Int = 2
  var isHealthKitImported: Bool = false
  var healthKitExternalNightKey: String?
  var healthKitSourceBundleIdentifier: String?

  static let minimumHealthKitSyncVersion = 2
  static let appleHealthImportTag = "Apple Health"
  static let healthKitSyncIdentifierPrefix = "twilight.sleep-session."

  var isActive: Bool {
    return endTime == nil
  }

  var isTwilightOwnedForHealthKit: Bool {
    !isHealthKitImported
  }

  var healthKitSyncIdentifier: String {
    "\(Self.healthKitSyncIdentifierPrefix)\(id)"
  }

  var healthKitMetadataTimeZoneIdentifier: String? {
    validTimeZoneIdentifier(endTimeZoneIdentifier)
      ?? validTimeZoneIdentifier(startTimeZoneIdentifier)
  }

  var healthKitStartTimeZoneIdentifier: String? {
    validTimeZoneIdentifier(startTimeZoneIdentifier)
  }

  var healthKitEndTimeZoneIdentifier: String? {
    validTimeZoneIdentifier(endTimeZoneIdentifier)
  }

  var spansMultipleTrackedTimeZones: Bool {
    guard
      let startIdentifier = healthKitStartTimeZoneIdentifier,
      let endIdentifier = healthKitEndTimeZoneIdentifier
    else {
      return false
    }

    return startIdentifier != endIdentifier
  }

  var isBreakAvailable: Bool {
    return blockedProfile.enableBreaks == true
      && breakEndTime == nil
  }

  var isBreakActive: Bool {
    return blockedProfile.enableBreaks == true
      && breakStartTime != nil
      && breakEndTime == nil
  }

  var duration: TimeInterval {
    let end = endTime ?? Date()
    return end.timeIntervalSince(startTime)
  }

  /// Minimum session duration (5 minutes) to be considered valid sleep
  static let minimumDuration: TimeInterval = 5 * 60

  /// Whether this session is a valid sleep session (at least 5 minutes)
  var isValidSession: Bool {
    return duration >= BlockedProfileSession.minimumDuration
  }

  /// The canonical date this sleep session belongs to (based on wake time)
  /// Industry standard: sleep sessions are attributed to the day you wake up
  var sleepDate: Date {
    let calendar = calendarForEndTime
    guard let endTime = endTime else {
      // If still active, estimate wake date as tomorrow (session in progress)
      return calendar.startOfDay(
        for: calendar.date(byAdding: .day, value: 1, to: startTime) ?? startTime
      )
    }
    return calendar.startOfDay(for: endTime)
  }

  var startTimeZone: TimeZone {
    return resolvedTimeZone(startTimeZoneIdentifier) ?? .current
  }

  var endTimeZone: TimeZone {
    return resolvedTimeZone(endTimeZoneIdentifier) ?? startTimeZone
  }

  var calendarForStartTime: Calendar {
    calendar(in: startTimeZone)
  }

  var calendarForEndTime: Calendar {
    calendar(in: endTimeZone)
  }

  init(
    tag: String,
    blockedProfile: BlockedProfiles,
    forceStarted: Bool = false
  ) {
    self.id = UUID().uuidString
    self.tag = tag
    self.blockedProfile = blockedProfile
    self.startTime = Date()
    self.startTimeZoneIdentifier = TimeZone.current.identifier
    self.forceStarted = forceStarted

    // Add this session to the profile's sessions array
    blockedProfile.sessions.append(self)
  }

  func startBreak() {
    let breakStartTime = Date()
    let breakTimeZoneIdentifier = TimeZone.current.identifier

    SharedData.setBreakStartTime(
      date: breakStartTime,
      timeZoneIdentifier: breakTimeZoneIdentifier
    )
    self.breakStartTime = breakStartTime
    self.breakStartTimeZoneIdentifier = breakTimeZoneIdentifier
  }

  func endBreak() {
    let breakEndTime = Date()
    let breakTimeZoneIdentifier = TimeZone.current.identifier

    SharedData.setBreakEndTime(
      date: breakEndTime,
      timeZoneIdentifier: breakTimeZoneIdentifier
    )
    self.breakEndTime = breakEndTime
    self.breakEndTimeZoneIdentifier = breakTimeZoneIdentifier
  }

  func endSession() {
    let endTime = Date()
    let endTimeZoneIdentifier = TimeZone.current.identifier

    // Set the end time in shared data in case its being saved
    SharedData.setEndTime(
      date: endTime,
      timeZoneIdentifier: endTimeZoneIdentifier
    )
    self.endTime = endTime
    self.endTimeZoneIdentifier = endTimeZoneIdentifier
    markHealthKitSyncPending()

    SharedData.flushActiveSession()

    Task { @MainActor in
      try? self.modelContext?.save()
      await HealthKitSleepSyncManager.shared.syncSessionIfNeeded(self)
    }
  }

  func markHealthKitSyncPending(afterEdit: Bool = false) {
    if afterEdit && isHealthKitImported {
      adoptFromHealthKitImport()
    }

    if healthKitSyncVersion < BlockedProfileSession.minimumHealthKitSyncVersion {
      healthKitSyncVersion = BlockedProfileSession.minimumHealthKitSyncVersion
    }

    if afterEdit && !needsHealthKitSync {
      healthKitSyncVersion += 1
    }

    needsHealthKitSync = true
  }

  func markHealthKitSynced() {
    needsHealthKitSync = false
  }

  /// convert a health-owned import into a twilight-owned session that can write outbound.
  func adoptFromHealthKitImport() {
    guard isHealthKitImported else { return }
    isHealthKitImported = false
  }

  func applyHealthKitImport(
    startTime: Date,
    endTime: Date,
    nightKey: String,
    sourceBundleIdentifier: String?,
    timeZoneIdentifier: String?
  ) {
    self.startTime = startTime
    self.endTime = endTime
    self.tag = Self.appleHealthImportTag
    self.isHealthKitImported = true
    self.healthKitExternalNightKey = nightKey
    self.healthKitSourceBundleIdentifier = sourceBundleIdentifier
    self.needsHealthKitSync = false
    self.healthKitSyncVersion = Self.minimumHealthKitSyncVersion

    let resolvedTimeZone =
      timeZoneIdentifier.flatMap { TimeZone(identifier: $0)?.identifier }
      ?? TimeZone.current.identifier
    self.startTimeZoneIdentifier = resolvedTimeZone
    self.endTimeZoneIdentifier = resolvedTimeZone
  }

  @discardableResult
  func prepareForCurrentHealthKitPayload() -> Bool {
    guard healthKitSyncVersion < BlockedProfileSession.minimumHealthKitSyncVersion else {
      return false
    }

    healthKitSyncVersion = BlockedProfileSession.minimumHealthKitSyncVersion
    needsHealthKitSync = true
    return true
  }

  @discardableResult
  func forceHealthKitResync() -> Bool {
    if healthKitSyncVersion < BlockedProfileSession.minimumHealthKitSyncVersion {
      healthKitSyncVersion = BlockedProfileSession.minimumHealthKitSyncVersion
    }

    healthKitSyncVersion += 1
    needsHealthKitSync = true
    return true
  }

  func toSnapshot() -> SharedData.SessionSnapshot {
    return SharedData.SessionSnapshot(
      id: id,
      tag: tag,
      blockedProfileId: blockedProfile.id,
      startTime: startTime,
      endTime: endTime,
      breakStartTime: breakStartTime,
      breakEndTime: breakEndTime,
      startTimeZoneIdentifier: startTimeZone.identifier,
      endTimeZoneIdentifier: endTime.map { _ in endTimeZone.identifier },
      breakStartTimeZoneIdentifier: breakStartTimeZoneIdentifier,
      breakEndTimeZoneIdentifier: breakEndTimeZoneIdentifier,
      forceStarted: forceStarted
    )
  }

  static func mostRecentActiveSession(in context: ModelContext)
    -> BlockedProfileSession?
  {
    var descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { $0.endTime == nil },
      sortBy: [SortDescriptor(\.startTime, order: .reverse)]
    )
    descriptor.fetchLimit = 1

    return try? context.fetch(descriptor).first
  }

  static func createSession(
    in context: ModelContext,
    withTag tag: String,
    withProfile profile: BlockedProfiles,
    forceStart: Bool = false
  ) -> BlockedProfileSession {
    let newSession = BlockedProfileSession(
      tag: tag,
      blockedProfile: profile,
      forceStarted: forceStart
    )

    SharedData.createActiveSharedSession(for: newSession.toSnapshot())

    context.insert(newSession)
    return newSession
  }

  static func upsertSessionFromSnapshot(
    in context: ModelContext,
    withSnapshot snapshot: SharedData.SessionSnapshot
  ) {
    let profileID = snapshot.blockedProfileId

    guard let existingProfile = try? BlockedProfiles.findProfile(byID: profileID, in: context)
    else {
      print("Profile not found when creating session from snapshot")
      return
    }

    // Try to find an existing session by id
    if let existingSession = try? findSession(byID: snapshot.id, in: context) {
      let hadEndTime = existingSession.endTime != nil
      existingSession.tag = snapshot.tag
      existingSession.startTime = snapshot.startTime
      existingSession.endTime = snapshot.endTime
      existingSession.breakStartTime = snapshot.breakStartTime
      existingSession.breakEndTime = snapshot.breakEndTime
      if let startTimeZoneIdentifier = snapshot.startTimeZoneIdentifier {
        existingSession.startTimeZoneIdentifier = startTimeZoneIdentifier
      }
      if let endTimeZoneIdentifier = snapshot.endTimeZoneIdentifier {
        existingSession.endTimeZoneIdentifier = endTimeZoneIdentifier
      }
      if let breakStartTimeZoneIdentifier = snapshot.breakStartTimeZoneIdentifier {
        existingSession.breakStartTimeZoneIdentifier = breakStartTimeZoneIdentifier
      }
      if let breakEndTimeZoneIdentifier = snapshot.breakEndTimeZoneIdentifier {
        existingSession.breakEndTimeZoneIdentifier = breakEndTimeZoneIdentifier
      }
      existingSession.forceStarted = snapshot.forceStarted
      if snapshot.endTime != nil {
        existingSession.markHealthKitSyncPending(afterEdit: hadEndTime)
      }

      // manually save to ensure changes are persisted
      try? context.save()
      return
    }

    // Create new session from snapshot
    let newSession = BlockedProfileSession(
      tag: snapshot.tag,
      blockedProfile: existingProfile,
      forceStarted: snapshot.forceStarted
    )
    // Override auto-generated values with snapshot-provided ones
    newSession.id = snapshot.id
    newSession.startTime = snapshot.startTime
    newSession.endTime = snapshot.endTime
    newSession.breakStartTime = snapshot.breakStartTime
    newSession.breakEndTime = snapshot.breakEndTime
    newSession.startTimeZoneIdentifier = snapshot.startTimeZoneIdentifier ?? TimeZone.current.identifier
    newSession.endTimeZoneIdentifier = snapshot.endTimeZoneIdentifier
    newSession.breakStartTimeZoneIdentifier = snapshot.breakStartTimeZoneIdentifier
    newSession.breakEndTimeZoneIdentifier = snapshot.breakEndTimeZoneIdentifier

    // Let auto-save handle inserts
    context.insert(newSession)
  }

  static func findSession(
    byID id: String,
    in context: ModelContext
  ) throws -> BlockedProfileSession? {
    let descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { $0.id == id }
    )
    return try context.fetch(descriptor).first
  }

  static func recentInactiveSessions(
    in context: ModelContext,
    limit: Int = 50
  ) -> [BlockedProfileSession] {
    var descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { $0.endTime != nil },
      sortBy: [SortDescriptor(\.endTime, order: .reverse)]
    )
    descriptor.fetchLimit = limit

    let sessions = (try? context.fetch(descriptor)) ?? []

    // Filter out sessions shorter than minimum duration (5 minutes)
    return sessions.filter { $0.isValidSession }
  }

  private func resolvedTimeZone(_ identifier: String?) -> TimeZone? {
    guard let identifier else { return nil }
    return TimeZone(identifier: identifier)
  }

  private func validTimeZoneIdentifier(_ identifier: String?) -> String? {
    guard let identifier, TimeZone(identifier: identifier) != nil else { return nil }
    return identifier
  }

  private func calendar(in timeZone: TimeZone) -> Calendar {
    var calendar = Calendar.current
    calendar.timeZone = timeZone
    return calendar
  }
}
