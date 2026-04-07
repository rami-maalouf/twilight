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
    case pendingExternalAction
    case sleepProfileId
    case optimalSleepMinutes
    case optimalWakeMinutes
    case autoTrackingMode
    case latestSleepInferenceSnapshot
  }

  enum ExternalAction: String {
    case startSleepMode
    case stopSleepMode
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

  static func setPendingExternalAction(_ action: ExternalAction) {
    suite.set(action.rawValue, forKey: Key.pendingExternalAction.rawValue)
  }

  static func consumePendingExternalAction() -> ExternalAction? {
    guard let rawValue = suite.string(forKey: Key.pendingExternalAction.rawValue) else {
      return nil
    }

    suite.removeObject(forKey: Key.pendingExternalAction.rawValue)
    return ExternalAction(rawValue: rawValue)
  }

  static var sharedSleepProfileId: UUID? {
    get {
      guard let rawValue = suite.string(forKey: Key.sleepProfileId.rawValue) else {
        return nil
      }
      return UUID(uuidString: rawValue)
    }
    set {
      suite.set(newValue?.uuidString, forKey: Key.sleepProfileId.rawValue)
    }
  }

  static var sharedOptimalSleepMinutes: Int? {
    get {
      let value = suite.object(forKey: Key.optimalSleepMinutes.rawValue) as? Int
      return value
    }
    set {
      suite.set(newValue, forKey: Key.optimalSleepMinutes.rawValue)
    }
  }

  static var sharedOptimalWakeMinutes: Int? {
    get {
      let value = suite.object(forKey: Key.optimalWakeMinutes.rawValue) as? Int
      return value
    }
    set {
      suite.set(newValue, forKey: Key.optimalWakeMinutes.rawValue)
    }
  }

  static var sharedAutoTrackingMode: String? {
    get {
      suite.string(forKey: Key.autoTrackingMode.rawValue)
    }
    set {
      suite.set(newValue, forKey: Key.autoTrackingMode.rawValue)
    }
  }

  static var latestSleepInferenceSnapshotData: Data? {
    get {
      suite.data(forKey: Key.latestSleepInferenceSnapshot.rawValue)
    }
    set {
      if let newValue {
        suite.set(newValue, forKey: Key.latestSleepInferenceSnapshot.rawValue)
      } else {
        suite.removeObject(forKey: Key.latestSleepInferenceSnapshot.rawValue)
      }
    }
  }

  static var isSleepModeActive: Bool {
    guard let sleepProfileId = sharedSleepProfileId,
      let activeSession = activeSharedSession,
      activeSession.endTime == nil
    else {
      return false
    }

    return activeSession.blockedProfileId == sleepProfileId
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
}
