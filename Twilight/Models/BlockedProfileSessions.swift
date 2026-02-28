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
  var hasCapturedTimeZone: Bool = false

  var forceStarted: Bool = false

  var isActive: Bool {
    return endTime == nil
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
    if hasCapturedTimeZone,
      let timeZone = resolvedTimeZone(startTimeZoneIdentifier)
    {
      return timeZone
    }

    if let legacyTimeZone = SleepSettings.shared.legacySessionTimeZone {
      return legacyTimeZone
    }

    return resolvedTimeZone(startTimeZoneIdentifier) ?? .current
  }

  var endTimeZone: TimeZone {
    if hasCapturedTimeZone,
      let timeZone = resolvedTimeZone(endTimeZoneIdentifier)
    {
      return timeZone
    }

    if let legacyTimeZone = SleepSettings.shared.legacySessionTimeZone {
      return legacyTimeZone
    }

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
    self.hasCapturedTimeZone = true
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
    self.hasCapturedTimeZone = true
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
    self.hasCapturedTimeZone = true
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
    self.hasCapturedTimeZone = true

    SharedData.flushActiveSession()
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
      hasCapturedTimeZone: hasCapturedTimeZone,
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
      if snapshot.hasCapturedTimeZone {
        existingSession.hasCapturedTimeZone = true
      }
      existingSession.forceStarted = snapshot.forceStarted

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
    newSession.hasCapturedTimeZone = snapshot.hasCapturedTimeZone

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

  @discardableResult
  static func applyLegacyTimeZoneRepair(
    in context: ModelContext,
    withTimeZoneIdentifier identifier: String
  ) -> Int {
    guard TimeZone(identifier: identifier) != nil else { return 0 }

    let descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { $0.hasCapturedTimeZone == false }
    )

    guard let sessions = try? context.fetch(descriptor), !sessions.isEmpty else {
      return 0
    }

    for session in sessions {
      session.startTimeZoneIdentifier = identifier
      if session.endTime != nil {
        session.endTimeZoneIdentifier = identifier
      }
      if session.breakStartTime != nil {
        session.breakStartTimeZoneIdentifier = identifier
      }
      if session.breakEndTime != nil {
        session.breakEndTimeZoneIdentifier = identifier
      }
      session.hasCapturedTimeZone = true
    }

    try? context.save()
    return sessions.count
  }

  private func resolvedTimeZone(_ identifier: String?) -> TimeZone? {
    guard let identifier else { return nil }
    return TimeZone(identifier: identifier)
  }

  private func calendar(in timeZone: TimeZone) -> Calendar {
    var calendar = Calendar.current
    calendar.timeZone = timeZone
    return calendar
  }
}
