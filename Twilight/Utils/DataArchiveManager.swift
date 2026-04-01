import Foundation
import SwiftData

private let twilightArchiveType = "twilight-full-backup"

struct DataArchiveMetadata: Codable, Equatable {
  var archiveType: String
  var schemaVersion: Int
  var exportedAt: Date
  var timeZoneIdentifier: String
  var appVersion: String?
}

struct DataArchiveSleepSettings: Codable, Equatable {
  var isOnboarded: Bool
  var optimalSleepMinutes: Int
  var optimalWakeMinutes: Int
  var sleepProfileId: UUID?
  var windDownReminderEnabled: Bool
  var healthSyncEnabled: Bool
}

struct DataArchiveAppearanceSettings: Codable, Equatable {
  var themeMode: String
  var colorPalette: String
}

struct DataArchiveSessionRecord: Codable, Equatable {
  var id: String
  var tag: String
  var blockedProfileId: UUID
  var startTime: Date
  var endTime: Date?
  var breakStartTime: Date?
  var breakEndTime: Date?
  var startTimeZoneIdentifier: String?
  var endTimeZoneIdentifier: String?
  var breakStartTimeZoneIdentifier: String?
  var breakEndTimeZoneIdentifier: String?
  var forceStarted: Bool
  var needsHealthKitSync: Bool
  var healthKitSyncVersion: Int
}

struct DataArchiveSharedState: Codable, Equatable {
  var activeSharedSession: SharedData.SessionSnapshot?
  var completedScheduleSessions: [SharedData.SessionSnapshot]
}

struct DataArchivePayload: Codable, Equatable {
  var metadata: DataArchiveMetadata
  var sleepSettings: DataArchiveSleepSettings
  var appearance: DataArchiveAppearanceSettings
  var profiles: [SharedData.ProfileSnapshot]
  var sessions: [DataArchiveSessionRecord]
  var sharedState: DataArchiveSharedState
}

struct DataArchivePreview: Identifiable {
  let id = UUID()
  var exportedAt: Date
  var appVersion: String?
  var profileCount: Int
  var newProfiles: Int
  var updatedProfiles: Int
  var sessionCount: Int
  var newSessions: Int
  var updatedSessions: Int
  var settingsChanges: Int
  var appearanceChanges: Int
  var completedScheduleSessionChanges: Int
  var hasIncomingActiveSharedSession: Bool
  var hasActiveSessionConflict: Bool

  var confirmationMessage: String {
    var lines = [
      "Are you sure you want to import this data?",
      "",
      "Exported: \(exportedAt.formatted(date: .abbreviated, time: .shortened)).",
    ]

    if let appVersion, !appVersion.isEmpty {
      lines.append("Backup app version: \(appVersion).")
    }

    lines += [
      "This import merges with your current data and does not delete local records.",
      "Profiles: \(profileCount) total, \(newProfiles) new, \(updatedProfiles) updated.",
      "Sessions: \(sessionCount) total, \(newSessions) new, \(updatedSessions) updated.",
    ]

    if settingsChanges > 0 {
      lines.append("Sleep settings changes: \(settingsChanges).")
    }

    if appearanceChanges > 0 {
      lines.append("Appearance changes: \(appearanceChanges).")
    }

    if completedScheduleSessionChanges > 0 {
      lines.append("Pending scheduler sessions to merge: \(completedScheduleSessionChanges).")
    }

    if hasIncomingActiveSharedSession {
      lines.append("This backup includes an active shared session snapshot.")
    }

    if hasActiveSessionConflict {
      lines.append("Your device already has an active session; the most recent active session will remain authoritative.")
    }

    lines.append("A full backup of your current data will be created automatically before import.")

    return lines.joined(separator: "\n")
  }
}

struct DataArchiveImportResult {
  var preview: DataArchivePreview
  var automaticBackupURL: URL
}

enum DataArchiveError: LocalizedError {
  case invalidArchiveType
  case unsupportedSchemaVersion(Int)
  case duplicateProfile(UUID)
  case duplicateSession(String)
  case missingProfileReference(UUID)
  case invalidSleepProfileReference(UUID)
  case unreadableFile

  var errorDescription: String? {
    switch self {
    case .invalidArchiveType:
      return "This file is not a Twilight full backup."
    case .unsupportedSchemaVersion(let version):
      return "This backup uses schema version \(version), which this app version cannot import."
    case .duplicateProfile(let id):
      return "The backup contains duplicate profile IDs (\(id.uuidString))."
    case .duplicateSession(let id):
      return "The backup contains duplicate session IDs (\(id))."
    case .missingProfileReference(let id):
      return "The backup references a profile that is missing from the archive (\(id.uuidString))."
    case .invalidSleepProfileReference(let id):
      return "The saved sleep profile (\(id.uuidString)) is missing from the backup."
    case .unreadableFile:
      return "The selected file could not be read."
    }
  }
}

@MainActor
enum DataArchiveManager {
  static let currentSchemaVersion = 1

  static func exportArchiveJSON(in context: ModelContext) throws -> String {
    let payload = try makeArchive(in: context)
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

    let data = try encoder.encode(payload)
    guard let json = String(data: data, encoding: .utf8) else {
      throw CocoaError(.fileWriteInapplicableStringEncoding)
    }

    return json
  }

  static func decodeArchive(from data: Data) throws -> DataArchivePayload {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601

    let payload = try decoder.decode(DataArchivePayload.self, from: data)
    try validate(payload)
    return payload
  }

  static func decodeArchive(from url: URL) throws -> DataArchivePayload {
    let data = try Data(contentsOf: url)
    return try decodeArchive(from: data)
  }

  static func previewImport(
    of payload: DataArchivePayload,
    in context: ModelContext
  ) throws -> DataArchivePreview {
    try validate(payload)

    let existingProfiles = try fetchProfiles(in: context)
    let existingSessions = try fetchSessions(in: context)
    let existingProfilesByID = Dictionary(uniqueKeysWithValues: existingProfiles.map { ($0.id, $0) })
    let existingSessionsByID = Dictionary(uniqueKeysWithValues: existingSessions.map { ($0.id, $0) })

    var newProfiles = 0
    var updatedProfiles = 0
    for archivedProfile in payload.profiles {
      if let current = existingProfilesByID[archivedProfile.id] {
        if BlockedProfiles.getSnapshot(for: current) != archivedProfile {
          updatedProfiles += 1
        }
      } else {
        newProfiles += 1
      }
    }

    var newSessions = 0
    var updatedSessions = 0
    var incomingActiveModelSessions = 0
    for archivedSession in payload.sessions {
      if archivedSession.endTime == nil {
        incomingActiveModelSessions += 1
      }

      if let current = existingSessionsByID[archivedSession.id] {
        if archiveRecord(from: current) != archivedSession {
          updatedSessions += 1
        }
      } else {
        newSessions += 1
      }
    }

    let settingsChanges = countSleepSettingsChanges(
      current: currentSleepSettings(),
      incoming: payload.sleepSettings
    )
    let appearanceChanges = countAppearanceChanges(
      current: currentAppearanceSettings(),
      incoming: payload.appearance
    )

    let currentCompleted = SharedData.getCompletedSessionsForSchedular()
    let incomingCompleted = payload.sharedState.completedScheduleSessions
    let completedScheduleSessionChanges = mergeSessionSnapshots(
      current: currentCompleted,
      incoming: incomingCompleted
    ).count - currentCompleted.count

    let currentActiveModelSessions = existingSessions.filter { $0.endTime == nil }.count
    let hasActiveSessionConflict = currentActiveModelSessions > 0
      && (incomingActiveModelSessions > 0 || payload.sharedState.activeSharedSession != nil)

    return DataArchivePreview(
      exportedAt: payload.metadata.exportedAt,
      appVersion: payload.metadata.appVersion,
      profileCount: payload.profiles.count,
      newProfiles: newProfiles,
      updatedProfiles: updatedProfiles,
      sessionCount: payload.sessions.count,
      newSessions: newSessions,
      updatedSessions: updatedSessions,
      settingsChanges: settingsChanges,
      appearanceChanges: appearanceChanges,
      completedScheduleSessionChanges: max(0, completedScheduleSessionChanges),
      hasIncomingActiveSharedSession: payload.sharedState.activeSharedSession != nil,
      hasActiveSessionConflict: hasActiveSessionConflict
    )
  }

  static func importArchive(
    _ payload: DataArchivePayload,
    in context: ModelContext
  ) throws -> DataArchiveImportResult {
    let preview = try previewImport(of: payload, in: context)
    let automaticBackupURL = try createAutomaticBackup(fromCurrentDataIn: context)

    let existingProfiles = try fetchProfiles(in: context)
    let existingSessions = try fetchSessions(in: context)
    var profilesByID = Dictionary(uniqueKeysWithValues: existingProfiles.map { ($0.id, $0) })
    let sessionsByID = Dictionary(uniqueKeysWithValues: existingSessions.map { ($0.id, $0) })

    for archivedProfile in payload.profiles {
      if let existingProfile = profilesByID[archivedProfile.id] {
        apply(archivedProfile, to: existingProfile)
      } else {
        let profile = makeProfile(from: archivedProfile)
        context.insert(profile)
        profilesByID[profile.id] = profile
      }
    }

    for archivedSession in payload.sessions {
      guard let profile = profilesByID[archivedSession.blockedProfileId] else {
        throw DataArchiveError.missingProfileReference(archivedSession.blockedProfileId)
      }

      if let existingSession = sessionsByID[archivedSession.id] {
        apply(archivedSession, to: existingSession, profile: profile)
      } else {
        let session = makeSession(from: archivedSession, profile: profile)
        context.insert(session)
      }
    }

    do {
      try context.save()
    } catch {
      context.rollback()
      throw error
    }

    applySleepSettings(payload.sleepSettings)
    applyAppearanceSettings(payload.appearance)
    applySharedState(payload.sharedState, profilesByID: profilesByID)

    return DataArchiveImportResult(
      preview: preview,
      automaticBackupURL: automaticBackupURL
    )
  }

  private static func makeArchive(in context: ModelContext) throws -> DataArchivePayload {
    let profiles = try fetchProfiles(in: context)
    let sessions = try fetchSessions(in: context)

    return DataArchivePayload(
      metadata: DataArchiveMetadata(
        archiveType: twilightArchiveType,
        schemaVersion: currentSchemaVersion,
        exportedAt: Date(),
        timeZoneIdentifier: TimeZone.current.identifier,
        appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
      ),
      sleepSettings: currentSleepSettings(),
      appearance: currentAppearanceSettings(),
      profiles: profiles.map { BlockedProfiles.getSnapshot(for: $0) },
      sessions: sessions.map { archiveRecord(from: $0) },
      sharedState: DataArchiveSharedState(
        activeSharedSession: SharedData.getActiveSharedSession(),
        completedScheduleSessions: SharedData.getCompletedSessionsForSchedular()
      )
    )
  }

  private static func validate(_ payload: DataArchivePayload) throws {
    guard payload.metadata.archiveType == twilightArchiveType else {
      throw DataArchiveError.invalidArchiveType
    }

    guard payload.metadata.schemaVersion == currentSchemaVersion else {
      throw DataArchiveError.unsupportedSchemaVersion(payload.metadata.schemaVersion)
    }

    let profileIDs = try makeUniqueProfileSet(from: payload.profiles)
    _ = try makeUniqueSessionSet(from: payload.sessions)

    if let sleepProfileId = payload.sleepSettings.sleepProfileId, !profileIDs.contains(sleepProfileId) {
      throw DataArchiveError.invalidSleepProfileReference(sleepProfileId)
    }

    for session in payload.sessions where !profileIDs.contains(session.blockedProfileId) {
      throw DataArchiveError.missingProfileReference(session.blockedProfileId)
    }

    for session in payload.sharedState.completedScheduleSessions where !profileIDs.contains(session.blockedProfileId) {
      throw DataArchiveError.missingProfileReference(session.blockedProfileId)
    }

    if let activeSharedSession = payload.sharedState.activeSharedSession,
      !profileIDs.contains(activeSharedSession.blockedProfileId)
    {
      throw DataArchiveError.missingProfileReference(activeSharedSession.blockedProfileId)
    }
  }

  private static func makeUniqueProfileSet(
    from profiles: [SharedData.ProfileSnapshot]
  ) throws -> Set<UUID> {
    var ids = Set<UUID>()
    for profile in profiles {
      if !ids.insert(profile.id).inserted {
        throw DataArchiveError.duplicateProfile(profile.id)
      }
    }
    return ids
  }

  private static func makeUniqueSessionSet(
    from sessions: [DataArchiveSessionRecord]
  ) throws -> Set<String> {
    var ids = Set<String>()
    for session in sessions {
      if !ids.insert(session.id).inserted {
        throw DataArchiveError.duplicateSession(session.id)
      }
    }
    return ids
  }

  private static func createAutomaticBackup(fromCurrentDataIn context: ModelContext) throws -> URL {
    let payload = try makeArchive(in: context)
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

    let data = try encoder.encode(payload)
    let directory = try automaticBackupDirectory()
    let url = directory.appendingPathComponent("\(automaticBackupFilename()).json")
    try data.write(to: url, options: .atomic)
    return url
  }

  private static func automaticBackupDirectory() throws -> URL {
    let fileManager = FileManager.default
    let baseURL = try fileManager.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    let directory = baseURL.appendingPathComponent("DataBackups", isDirectory: true)
    try fileManager.createDirectory(
      at: directory,
      withIntermediateDirectories: true,
      attributes: nil
    )
    return directory
  }

  static func listAutomaticBackupURLs() throws -> [URL] {
    let directory = try automaticBackupDirectory()
    let urls = try FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles]
    )

    return urls
      .filter {
        $0.pathExtension.lowercased() == "json"
          && $0.lastPathComponent.hasPrefix("twilight_pre_import_backup_")
      }
      .sorted { $0.lastPathComponent > $1.lastPathComponent }
  }

  private static func automaticBackupFilename() -> String {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "yyyyMMdd_HHmmss"
    return "twilight_pre_import_backup_\(formatter.string(from: Date()))"
  }

  private static func fetchProfiles(in context: ModelContext) throws -> [BlockedProfiles] {
    try context.fetch(
      FetchDescriptor<BlockedProfiles>(
        sortBy: [
          SortDescriptor(\.order, order: .forward),
          SortDescriptor(\.createdAt, order: .forward),
        ]
      )
    )
  }

  private static func fetchSessions(in context: ModelContext) throws -> [BlockedProfileSession] {
    try context.fetch(
      FetchDescriptor<BlockedProfileSession>(
        sortBy: [SortDescriptor(\.startTime, order: .forward)]
      )
    )
  }

  private static func archiveRecord(from session: BlockedProfileSession) -> DataArchiveSessionRecord {
    DataArchiveSessionRecord(
      id: session.id,
      tag: session.tag,
      blockedProfileId: session.blockedProfile.id,
      startTime: session.startTime,
      endTime: session.endTime,
      breakStartTime: session.breakStartTime,
      breakEndTime: session.breakEndTime,
      startTimeZoneIdentifier: session.startTimeZoneIdentifier,
      endTimeZoneIdentifier: session.endTimeZoneIdentifier,
      breakStartTimeZoneIdentifier: session.breakStartTimeZoneIdentifier,
      breakEndTimeZoneIdentifier: session.breakEndTimeZoneIdentifier,
      forceStarted: session.forceStarted,
      needsHealthKitSync: session.needsHealthKitSync,
      healthKitSyncVersion: session.healthKitSyncVersion
    )
  }

  private static func makeProfile(from record: SharedData.ProfileSnapshot) -> BlockedProfiles {
    BlockedProfiles(
      id: record.id,
      name: record.name,
      selectedActivity: record.selectedActivity,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
      blockingStrategyId: record.blockingStrategyId ?? NFCBlockingStrategy.id,
      strategyData: record.strategyData,
      enableLiveActivity: record.enableLiveActivity,
      reminderTimeInSeconds: record.reminderTimeInSeconds,
      customReminderMessage: record.customReminderMessage,
      enableBreaks: record.enableBreaks,
      breakTimeInMinutes: record.breakTimeInMinutes,
      enableStrictMode: record.enableStrictMode,
      enableAllowMode: record.enableAllowMode,
      enableAllowModeDomains: record.enableAllowModeDomains,
      enableSafariBlocking: record.enableSafariBlocking,
      useSleepSchedule: record.useSleepSchedule,
      order: record.order,
      domains: record.domains,
      physicalUnblockNFCTagId: record.physicalUnblockNFCTagId,
      physicalUnblockQRCodeId: record.physicalUnblockQRCodeId,
      schedule: record.schedule,
      disableBackgroundStops: record.disableBackgroundStops ?? false
    )
  }

  private static func apply(_ record: SharedData.ProfileSnapshot, to profile: BlockedProfiles) {
    profile.id = record.id
    profile.name = record.name
    profile.selectedActivity = record.selectedActivity
    profile.createdAt = record.createdAt
    profile.updatedAt = record.updatedAt
    profile.blockingStrategyId = record.blockingStrategyId
    profile.strategyData = record.strategyData
    profile.order = record.order
    profile.enableLiveActivity = record.enableLiveActivity
    profile.reminderTimeInSeconds = record.reminderTimeInSeconds
    profile.customReminderMessage = record.customReminderMessage
    profile.enableBreaks = record.enableBreaks
    profile.breakTimeInMinutes = record.breakTimeInMinutes
    profile.enableStrictMode = record.enableStrictMode
    profile.enableAllowMode = record.enableAllowMode
    profile.enableAllowModeDomains = record.enableAllowModeDomains
    profile.enableSafariBlocking = record.enableSafariBlocking
    profile.useSleepSchedule = record.useSleepSchedule
    profile.domains = record.domains
    profile.physicalUnblockNFCTagId = record.physicalUnblockNFCTagId
    profile.physicalUnblockQRCodeId = record.physicalUnblockQRCodeId
    profile.schedule = record.schedule
    profile.disableBackgroundStops = record.disableBackgroundStops ?? false
  }

  private static func makeSession(
    from record: DataArchiveSessionRecord,
    profile: BlockedProfiles
  ) -> BlockedProfileSession {
    let session = BlockedProfileSession(
      tag: record.tag,
      blockedProfile: profile,
      forceStarted: record.forceStarted
    )
    apply(record, to: session, profile: profile)
    return session
  }

  private static func apply(
    _ record: DataArchiveSessionRecord,
    to session: BlockedProfileSession,
    profile: BlockedProfiles
  ) {
    session.id = record.id
    session.tag = record.tag
    session.blockedProfile = profile
    session.startTime = record.startTime
    session.endTime = record.endTime
    session.breakStartTime = record.breakStartTime
    session.breakEndTime = record.breakEndTime
    session.startTimeZoneIdentifier = record.startTimeZoneIdentifier
    session.endTimeZoneIdentifier = record.endTimeZoneIdentifier
    session.breakStartTimeZoneIdentifier = record.breakStartTimeZoneIdentifier
    session.breakEndTimeZoneIdentifier = record.breakEndTimeZoneIdentifier
    session.forceStarted = record.forceStarted
    session.needsHealthKitSync = record.needsHealthKitSync
    session.healthKitSyncVersion = record.healthKitSyncVersion
  }

  private static func currentSleepSettings() -> DataArchiveSleepSettings {
    let settings = SleepSettings.shared
    return DataArchiveSleepSettings(
      isOnboarded: settings.isOnboarded,
      optimalSleepMinutes: minutesFromDate(settings.optimalSleepTime),
      optimalWakeMinutes: minutesFromDate(settings.optimalWakeTime),
      sleepProfileId: settings.sleepProfileId,
      windDownReminderEnabled: settings.windDownReminderEnabled,
      healthSyncEnabled: settings.healthSyncEnabled
    )
  }

  private static func currentAppearanceSettings() -> DataArchiveAppearanceSettings {
    let manager = ThemeManager.shared
    return DataArchiveAppearanceSettings(
      themeMode: manager.themeMode.rawValue,
      colorPalette: manager.colorPalette.rawValue
    )
  }

  private static func countSleepSettingsChanges(
    current: DataArchiveSleepSettings,
    incoming: DataArchiveSleepSettings
  ) -> Int {
    var changes = 0

    if current.isOnboarded != incoming.isOnboarded { changes += 1 }
    if current.optimalSleepMinutes != incoming.optimalSleepMinutes { changes += 1 }
    if current.optimalWakeMinutes != incoming.optimalWakeMinutes { changes += 1 }
    if current.sleepProfileId != incoming.sleepProfileId { changes += 1 }
    if current.windDownReminderEnabled != incoming.windDownReminderEnabled { changes += 1 }
    if current.healthSyncEnabled != incoming.healthSyncEnabled { changes += 1 }

    return changes
  }

  private static func countAppearanceChanges(
    current: DataArchiveAppearanceSettings,
    incoming: DataArchiveAppearanceSettings
  ) -> Int {
    var changes = 0
    if current.themeMode != incoming.themeMode { changes += 1 }
    if current.colorPalette != incoming.colorPalette { changes += 1 }
    return changes
  }

  private static func applySleepSettings(_ settings: DataArchiveSleepSettings) {
    let shared = SleepSettings.shared
    shared.isOnboarded = settings.isOnboarded
    shared.optimalSleepTime = dateFromMinutes(settings.optimalSleepMinutes)
    shared.optimalWakeTime = dateFromMinutes(settings.optimalWakeMinutes)
    shared.sleepProfileId = settings.sleepProfileId
    shared.windDownReminderEnabled = settings.windDownReminderEnabled
    shared.healthSyncEnabled = settings.healthSyncEnabled
  }

  private static func applyAppearanceSettings(_ settings: DataArchiveAppearanceSettings) {
    let manager = ThemeManager.shared
    if let themeMode = ThemeManager.ThemeMode(rawValue: settings.themeMode) {
      manager.themeMode = themeMode
    }
    if let colorPalette = ThemeManager.ColorPalette(rawValue: settings.colorPalette) {
      manager.colorPalette = colorPalette
    }
  }

  private static func applySharedState(
    _ sharedState: DataArchiveSharedState,
    profilesByID: [UUID: BlockedProfiles]
  ) {
    SharedData.profileSnapshots = Dictionary(
      uniqueKeysWithValues: profilesByID.values.map {
        ($0.id.uuidString, BlockedProfiles.getSnapshot(for: $0))
      }
    )

    if let activeSharedSession = sharedState.activeSharedSession {
      SharedData.createActiveSharedSession(for: activeSharedSession)
    }

    SharedData.completedSessionsInSchedular = mergeSessionSnapshots(
      current: SharedData.getCompletedSessionsForSchedular(),
      incoming: sharedState.completedScheduleSessions
    )
  }

  private static func mergeSessionSnapshots(
    current: [SharedData.SessionSnapshot],
    incoming: [SharedData.SessionSnapshot]
  ) -> [SharedData.SessionSnapshot] {
    var merged = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
    for snapshot in incoming {
      merged[snapshot.id] = snapshot
    }
    return merged.values.sorted { $0.startTime < $1.startTime }
  }

  private static func minutesFromDate(_ date: Date) -> Int {
    let calendar = Calendar.current
    let components = calendar.dateComponents([.hour, .minute], from: date)
    let hour = components.hour ?? 0
    let minute = components.minute ?? 0
    return max(0, min((24 * 60) - 1, (hour * 60) + minute))
  }

  private static func dateFromMinutes(_ minutes: Int) -> Date {
    let clamped = max(0, min((24 * 60) - 1, minutes))
    let hour = clamped / 60
    let minute = clamped % 60
    return Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? Date()
  }
}
