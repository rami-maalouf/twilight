import FamilyControls
import Foundation

enum SharedData {
  private static let suite = UserDefaults(
    suiteName: "group.studio.orbitlabs.twilight"
  )!

  // MARK: – Keys
  private enum Key: String {
    case profileSnapshots
    case activeScheduleSession
    case completedScheduleSessions
  }

  // MARK: – Serializable snapshot of a profile (no sessions)
  struct ProfileSnapshot: Codable, Equatable {
    var id: UUID
    var name: String
    var selectedActivity: FamilyActivitySelection
    var createdAt: Date
    var updatedAt: Date
    var blockingStrategyId: String?
    var strategyData: Data?
    var order: Int

    var enableLiveActivity: Bool
    var reminderTimeInSeconds: UInt32?
    var customReminderMessage: String?
    var enableBreaks: Bool
    var breakTimeInMinutes: Int = 15
    var enableStrictMode: Bool
    var enableAllowMode: Bool
    var enableAllowModeDomains: Bool
    public let enableSafariBlocking: Bool
    public let useSleepSchedule: Bool

    public let domains: [String]?
    var physicalUnblockNFCTagId: String?
    var physicalUnblockQRCodeId: String?

    var schedule: BlockedProfileSchedule?

    var disableBackgroundStops: Bool?
  }

  // MARK: – Serializable snapshot of a session (no profile object)
  struct SessionSnapshot: Codable, Equatable {
    var id: String
    var tag: String
    var blockedProfileId: UUID

    var startTime: Date
    var endTime: Date?

    var breakStartTime: Date?
    var breakEndTime: Date?

    var startTimeZoneIdentifier: String? = nil
    var endTimeZoneIdentifier: String? = nil
    var breakStartTimeZoneIdentifier: String? = nil
    var breakEndTimeZoneIdentifier: String? = nil

    var forceStarted: Bool
  }

  // MARK: – Persisted snapshots keyed by profile ID (UUID string)
  static var profileSnapshots: [String: ProfileSnapshot] {
    get {
      guard let data = suite.data(forKey: Key.profileSnapshots.rawValue) else { return [:] }
      return (try? JSONDecoder().decode([String: ProfileSnapshot].self, from: data)) ?? [:]
    }
    set {
      if let data = try? JSONEncoder().encode(newValue) {
        suite.set(data, forKey: Key.profileSnapshots.rawValue)
      } else {
        suite.removeObject(forKey: Key.profileSnapshots.rawValue)
      }
    }
  }

  static func snapshot(for profileID: String) -> ProfileSnapshot? {
    profileSnapshots[profileID]
  }

  static func setSnapshot(_ snapshot: ProfileSnapshot, for profileID: String) {
    var all = profileSnapshots
    all[profileID] = snapshot
    profileSnapshots = all
  }

  static func removeSnapshot(for profileID: String) {
    var all = profileSnapshots
    all.removeValue(forKey: profileID)
    profileSnapshots = all
  }

  // MARK: – Persisted array of scheduled sessions
  static var completedSessionsInSchedular: [SessionSnapshot] {
    get {
      guard let data = suite.data(forKey: Key.completedScheduleSessions.rawValue) else { return [] }
      return (try? JSONDecoder().decode([SessionSnapshot].self, from: data)) ?? []
    }
    set {
      if let data = try? JSONEncoder().encode(newValue) {
        suite.set(data, forKey: Key.completedScheduleSessions.rawValue)
      } else {
        suite.removeObject(forKey: Key.completedScheduleSessions.rawValue)
      }
    }
  }

  // MARK: – Persisted array of scheduled sessions
  static var activeSharedSession: SessionSnapshot? {
    get {
      guard let data = suite.data(forKey: Key.activeScheduleSession.rawValue) else { return nil }
      return (try? JSONDecoder().decode(SessionSnapshot.self, from: data)) ?? nil
    }
    set {
      if let data = try? JSONEncoder().encode(newValue) {
        suite.set(data, forKey: Key.activeScheduleSession.rawValue)
      } else {
        suite.removeObject(forKey: Key.activeScheduleSession.rawValue)
      }
    }
  }

  static func createSessionForSchedular(for profileID: UUID) {
    activeSharedSession = SessionSnapshot(
      id: UUID().uuidString,
      tag: profileID.uuidString,
      blockedProfileId: profileID,
      startTime: Date(),
      startTimeZoneIdentifier: TimeZone.current.identifier,
      forceStarted: true)
  }

  static func createActiveSharedSession(for session: SessionSnapshot) {
    activeSharedSession = session
  }

  static func getActiveSharedSession() -> SessionSnapshot? {
    activeSharedSession
  }

  static func endActiveSharedSession() {
    guard var existingScheduledSession = activeSharedSession else { return }

    existingScheduledSession.endTime = Date()
    existingScheduledSession.endTimeZoneIdentifier = TimeZone.current.identifier
    completedSessionsInSchedular.append(existingScheduledSession)

    activeSharedSession = nil
  }

  static func flushActiveSession() {
    activeSharedSession = nil
  }

  static func getCompletedSessionsForSchedular() -> [SessionSnapshot] {
    completedSessionsInSchedular
  }

  static func flushCompletedSessionsForSchedular() {
    completedSessionsInSchedular = []
  }

  static func setBreakStartTime(
    date: Date,
    timeZoneIdentifier: String = TimeZone.current.identifier
  ) {
    activeSharedSession?.breakStartTime = date
    activeSharedSession?.breakStartTimeZoneIdentifier = timeZoneIdentifier
  }

  static func setBreakEndTime(
    date: Date,
    timeZoneIdentifier: String = TimeZone.current.identifier
  ) {
    activeSharedSession?.breakEndTime = date
    activeSharedSession?.breakEndTimeZoneIdentifier = timeZoneIdentifier
  }

  static func setEndTime(
    date: Date,
    timeZoneIdentifier: String = TimeZone.current.identifier
  ) {
    activeSharedSession?.endTime = date
    activeSharedSession?.endTimeZoneIdentifier = timeZoneIdentifier
  }

  @discardableResult
  static func associateStoredSessionsWithTimeZone(identifier: String) -> Int {
    guard TimeZone(identifier: identifier) != nil else { return 0 }

    var updatedCount = 0

    if let activeSession = activeSharedSession {
      activeSharedSession = associatedSnapshot(
        activeSession,
        withTimeZoneIdentifier: identifier
      )
      updatedCount += 1
    }

    if !completedSessionsInSchedular.isEmpty {
      completedSessionsInSchedular = completedSessionsInSchedular.map { snapshot in
        associatedSnapshot(snapshot, withTimeZoneIdentifier: identifier)
      }
      updatedCount += completedSessionsInSchedular.count
    }

    return updatedCount
  }

  private static func associatedSnapshot(
    _ snapshot: SessionSnapshot,
    withTimeZoneIdentifier identifier: String
  ) -> SessionSnapshot {
    var updatedSnapshot = snapshot
    updatedSnapshot.startTimeZoneIdentifier = identifier
    updatedSnapshot.endTimeZoneIdentifier = snapshot.endTime == nil ? nil : identifier
    updatedSnapshot.breakStartTimeZoneIdentifier =
      snapshot.breakStartTime == nil ? nil : identifier
    updatedSnapshot.breakEndTimeZoneIdentifier =
      snapshot.breakEndTime == nil ? nil : identifier
    return updatedSnapshot
  }
}
