import FamilyControls
import Foundation
import SwiftData

struct DemoSleepSessionSeed {
    let startDayOffset: Int
    let startMinute: Int
    let endDayOffset: Int
    let endMinute: Int
}

struct DemoSleepSessionSource {
    let startMinute: Int
    let durationMinutes: Int
}

private enum DemoSleepStartMinuteAdjustment {
    case none
    case recentAlignment
}

private enum DemoSleepDurationAdjustment {
    case none
    case recentBoost
}

enum DemoSleepDataPreset {
    // Flip this one line to switch the onboarding demo dataset.
    static let active: Self = .healthy

    case rami
    case healthy

    var onboardingTitle: String {
        switch self {
        case .rami:
            return "Explore Rami's sleep data"
        case .healthy:
            return "Get a glimpse of your future stats"
        }
    }

    var onboardingDescription: String {
        switch self {
        case .rami:
            return
                "Hello👋 I'm Rami, the person behind Twilight. Feel free to explore my own sleep data over the past 100 days to get a feel for how the app works"
        case .healthy:
            return
                "Here's how Twilight will look like if you stay consistent and get good sleep for the next 100 days"
        }
    }

    var exploreButtonTitle: String {
        switch self {
        case .rami:
            return "Explore Rami's data"
        case .healthy:
            return "Explore my data"
        }
    }

    var loadingButtonTitle: String {
        switch self {
        case .rami:
            return "Loading Rami's Data..."
        case .healthy:
            return "Loading your future data..."
        }
    }

    fileprivate var startMinuteAdjustment: DemoSleepStartMinuteAdjustment {
        switch self {
        case .rami:
            return .recentAlignment
        case .healthy:
            return .none
        }
    }

    fileprivate var durationAdjustment: DemoSleepDurationAdjustment {
        switch self {
        case .rami:
            return .recentBoost
        case .healthy:
            return .none
        }
    }
}

@MainActor
enum DemoSleepDataManager {
    static let profileID = UUID(
        uuidString: "D122B33A-0F7A-47A0-8C73-BB6D8ACCEB3E"
    )!

    private static let restoreBackupPathKey = "demoRestoreBackupPath"
    private static let optimalSleepMinutes = 0
    private static let optimalWakeMinutes = 420
    private static let sessionTimeZone = TimeZone.autoupdatingCurrent
    private static let normalizedLowerStartBound = 23 * 60 + 30
    private static let normalizedUpperStartBound = (24 * 60) + (6 * 60) + 15
    private static let outlierAdjustmentFactor = 0.35
    private static let recentAlignmentSessionCount = 23
    private static let recentBedtimeLowerBound = 0
    private static let recentBedtimeUpperBound = 120
    private static let recentBedtimeJitterAmplitude = 25
    private static let lastFewDaysSessionCount = 7
    private static let boostedRecentDurationMinimum = 360
    private static let boostedRecentDurationMaximum = 480
    private static let boostedRecentDurationStep = 15
    private static let boostedRecentDurationPatternCount = 7
    private static let healthyDurationMinimum = 395
    private static let healthyDurationMaximum = 505
    private static let healthyDurationShorteningMinutes = 35
    private static let healthyDurationDipOneMinutes = 20
    private static let healthyDurationDipTwoMinutes = 20
    private static let healthyDurationBoostMinutes = 15

    private static var activePreset: DemoSleepDataPreset {
        DemoSleepDataPreset.active
    }

    static func isCurrentProfileDemo(_ profileID: UUID?) -> Bool {
        profileID == Self.profileID
    }

    @discardableResult
    static func importDemoData(
        in context: ModelContext,
        nfcTagId: String?
    ) throws -> DataArchiveImportResult {
        let payload = makePayload(nfcTagId: nfcTagId)
        let result = try DataArchiveManager.importArchive(payload, in: context)
        persistRestoreBackupURL(result.automaticBackupURL)
        return result
    }

    static func removeDemoData(in context: ModelContext) throws {
        let restorePayload = try resolveRestorePayload(in: context)

        if let profile = try BlockedProfiles.findProfile(
            byID: profileID,
            in: context
        ) {
            try BlockedProfiles.deleteProfile(profile, in: context)
        }

        try context.save()

        if let restorePayload {
            _ = try DataArchiveManager.importArchive(
                restorePayload,
                in: context
            )
        } else {
            try restoreFallbackState(in: context)
        }

        try ensurePostDemoAppState(in: context)
        clearRestoreBackupURL()
        WindDownNotificationManager.shared.updateNotification()
    }

    private static func resolveRestorePayload(in context: ModelContext) throws
        -> DataArchivePayload?
    {
        let currentNonDemoProfileIDs = Set(
            try BlockedProfiles.fetchProfiles(in: context)
                .filter { $0.id != profileID }
                .map(\.id)
        )

        if let storedRestoreBackupURL,
            FileManager.default.fileExists(atPath: storedRestoreBackupURL.path),
            let payload = try? DataArchiveManager.decodeArchive(
                from: storedRestoreBackupURL
            ),
            isRestorablePayload(
                payload,
                matchingAnyOf: currentNonDemoProfileIDs
            )
        {
            return payload
        }

        clearRestoreBackupURL()

        guard !currentNonDemoProfileIDs.isEmpty else {
            return nil
        }

        for url in try DataArchiveManager.listAutomaticBackupURLs() {
            guard
                let payload = try? DataArchiveManager.decodeArchive(from: url),
                isRestorablePayload(
                    payload,
                    matchingAnyOf: currentNonDemoProfileIDs
                )
            else {
                continue
            }

            persistRestoreBackupURL(url)
            return payload
        }

        return nil
    }

    private static func isRestorablePayload(
        _ payload: DataArchivePayload,
        matchingAnyOf currentNonDemoProfileIDs: Set<UUID>
    ) -> Bool {
        guard payload.sleepSettings.sleepProfileId != profileID else {
            return false
        }
        guard !payload.profiles.contains(where: { $0.id == profileID }) else {
            return false
        }
        guard
            !payload.profiles.isEmpty
                || !payload.sessions.isEmpty
                || payload.sleepSettings.sleepProfileId != nil
        else {
            return false
        }

        if currentNonDemoProfileIDs.isEmpty {
            return true
        }

        let payloadProfileIDs = Set(payload.profiles.map(\.id))
        return !payloadProfileIDs.isDisjoint(with: currentNonDemoProfileIDs)
    }

    private static func restoreFallbackState(in context: ModelContext) throws {
        let fallbackProfile = try mostRecentNonDemoProfile(in: context)

        if let fallbackProfile {
            SleepSettings.shared.sleepProfileId = fallbackProfile.id
            SleepSettings.shared.isOnboarded = true
            return
        }

        let freshProfile = try BlockedProfiles.createProfile(
            in: context,
            name: "Sleep",
            selection: FamilyActivitySelection(),
            blockingStrategyId: NFCBlockingStrategy.id,
            strategyData: nil,
            enableLiveActivity: true,
            reminderTimeInSeconds: nil,
            customReminderMessage: "",
            enableBreaks: false,
            breakTimeInMinutes: 15,
            enableStrictMode: false,
            enableAllowMode: false,
            enableAllowModeDomains: false,
            enableSafariBlocking: true,
            useSleepSchedule: false,
            domains: nil,
            physicalUnblockNFCTagId: nil,
            physicalUnblockQRCodeId: nil,
            schedule: nil,
            disableBackgroundStops: false
        )

        SleepSettings.shared.sleepProfileId = freshProfile.id
        SleepSettings.shared.isOnboarded = true
    }

    private static func ensurePostDemoAppState(in context: ModelContext) throws
    {
        let nonDemoProfiles = try BlockedProfiles.fetchProfiles(in: context)
            .filter { $0.id != profileID }

        if let sleepProfileID = SleepSettings.shared.sleepProfileId,
            nonDemoProfiles.contains(where: { $0.id == sleepProfileID })
        {
            SleepSettings.shared.isOnboarded = true
            return
        }

        if let fallbackProfile = try mostRecentNonDemoProfile(in: context) {
            SleepSettings.shared.sleepProfileId = fallbackProfile.id
            SleepSettings.shared.isOnboarded = true
            return
        }

        try restoreFallbackState(in: context)
    }

    private static func mostRecentNonDemoProfile(in context: ModelContext)
        throws -> BlockedProfiles?
    {
        try BlockedProfiles.fetchProfiles(in: context)
            .filter { $0.id != profileID }
            .sorted {
                if $0.updatedAt != $1.updatedAt {
                    return $0.updatedAt > $1.updatedAt
                }
                return $0.createdAt > $1.createdAt
            }
            .first
    }

    private static var storedRestoreBackupURL: URL? {
        guard
            let path = UserDefaults.standard.string(
                forKey: restoreBackupPathKey
            ),
            !path.isEmpty
        else {
            return nil
        }

        return URL(fileURLWithPath: path)
    }

    private static func persistRestoreBackupURL(_ url: URL) {
        UserDefaults.standard.set(url.path, forKey: restoreBackupPathKey)
    }

    private static func clearRestoreBackupURL() {
        UserDefaults.standard.removeObject(forKey: restoreBackupPathKey)
    }

    private static func makePayload(nfcTagId: String?) -> DataArchivePayload {
        let calendar = demoCalendar
        let latestSleepDay = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        )
        let now = Date()
        let timeZoneIdentifier = sessionTimeZone.identifier
        let sessionSeeds = makeSessionSeeds(relativeTo: latestSleepDay)

        let profile = SharedData.ProfileSnapshot(
            id: profileID,
            name: "Sleep",
            selectedActivity: FamilyActivitySelection(),
            createdAt: now,
            updatedAt: now,
            blockingStrategyId: NFCBlockingStrategy.id,
            strategyData: nil,
            order: 0,
            enableLiveActivity: true,
            reminderTimeInSeconds: nil,
            customReminderMessage: nil,
            enableBreaks: false,
            breakTimeInMinutes: 15,
            enableStrictMode: false,
            enableAllowMode: false,
            enableAllowModeDomains: false,
            enableSafariBlocking: true,
            useSleepSchedule: false,
            domains: [],
            physicalUnblockNFCTagId: nfcTagId,
            physicalUnblockQRCodeId: nil,
            schedule: nil,
            disableBackgroundStops: false
        )

        let sessions = sessionSeeds.enumerated().map { index, seed in
            DataArchiveSessionRecord(
                id: "rami-demo-session-\(index + 1)",
                tag: "Demo Log",
                blockedProfileId: profileID,
                startTime: timestamp(
                    dayOffset: seed.startDayOffset,
                    minute: seed.startMinute,
                    relativeTo: latestSleepDay
                ),
                endTime: timestamp(
                    dayOffset: seed.endDayOffset,
                    minute: seed.endMinute,
                    relativeTo: latestSleepDay
                ),
                breakStartTime: nil,
                breakEndTime: nil,
                startTimeZoneIdentifier: timeZoneIdentifier,
                endTimeZoneIdentifier: timeZoneIdentifier,
                breakStartTimeZoneIdentifier: nil,
                breakEndTimeZoneIdentifier: nil,
                forceStarted: false,
                needsHealthKitSync: false,
                healthKitSyncVersion: BlockedProfileSession
                    .minimumHealthKitSyncVersion
            )
        }

        return DataArchivePayload(
            metadata: DataArchiveMetadata(
                archiveType: "twilight-full-backup",
                schemaVersion: DataArchiveManager.currentSchemaVersion,
                exportedAt: now,
                timeZoneIdentifier: timeZoneIdentifier,
                appVersion: nil
            ),
            sleepSettings: DataArchiveSleepSettings(
                isOnboarded: true,
                optimalSleepMinutes: optimalSleepMinutes,
                optimalWakeMinutes: optimalWakeMinutes,
                sleepProfileId: profileID,
                windDownReminderEnabled: SleepSettings.shared
                    .windDownReminderEnabled,
                healthSyncEnabled: false
            ),
            appearance: DataArchiveAppearanceSettings(
                themeMode: ThemeManager.shared.themeMode.rawValue,
                colorPalette: ThemeManager.shared.colorPalette.rawValue
            ),
            profiles: [profile],
            sessions: sessions,
            sharedState: DataArchiveSharedState(
                activeSharedSession: nil,
                completedScheduleSessions: []
            )
        )
    }

    private static var demoCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = sessionTimeZone
        return calendar
    }

    private static func timestamp(
        dayOffset: Int,
        minute: Int,
        relativeTo anchorDay: Date
    ) -> Date {
        let calendar = demoCalendar
        let day =
            calendar.date(byAdding: .day, value: dayOffset, to: anchorDay)
            ?? anchorDay
        let startOfDay = calendar.startOfDay(for: day)
        return calendar.date(byAdding: .minute, value: minute, to: startOfDay)
            ?? startOfDay
    }

    private static func makeSessionSeeds(relativeTo _: Date)
        -> [DemoSleepSessionSeed]
    {
        sessionSources.enumerated().map { index, source in
            let endDayOffset = index - (sessionSources.count - 1)
            let adjustedStartMinute = adjustedStartMinute(
                for: source.startMinute,
                sessionIndex: index
            )
            let adjustedDurationMinutes = adjustedDurationMinutes(
                for: source.durationMinutes,
                sessionIndex: index
            )
            let endMinute = adjustedStartMinute + adjustedDurationMinutes
            let crossesMidnight = endMinute >= 24 * 60

            return DemoSleepSessionSeed(
                startDayOffset: crossesMidnight
                    ? endDayOffset - 1 : endDayOffset,
                startMinute: adjustedStartMinute,
                endDayOffset: endDayOffset,
                endMinute: crossesMidnight ? endMinute - (24 * 60) : endMinute
            )
        }
    }

    private static func adjustedStartMinute(
        for sourceMinute: Int,
        sessionIndex: Int
    ) -> Int {
        let softenedStartMinute = softenedNormalizedStartMinute(
            for: sourceMinute
        )

        if activePreset.startMinuteAdjustment == .recentAlignment {
            if let remappedRecentStartMinute = remappedRecentStartMinute(
                from: softenedStartMinute,
                sourceMinute: sourceMinute,
                sessionIndex: sessionIndex
            ) {
                return roundedToNearestFiveMinutes(remappedRecentStartMinute)
            }
        }

        return roundedToNearestFiveMinutes(softenedStartMinute % (24 * 60))
    }

    private static func softenedNormalizedStartMinute(for sourceMinute: Int)
        -> Int
    {
        var adjustedNormalizedStartMinute = normalizedBedtimeMinute(
            sourceMinute
        )

        if adjustedNormalizedStartMinute < normalizedLowerStartBound {
            let difference =
                normalizedLowerStartBound - adjustedNormalizedStartMinute
            adjustedNormalizedStartMinute += Int(
                (Double(difference) * outlierAdjustmentFactor).rounded()
            )
        } else if adjustedNormalizedStartMinute > normalizedUpperStartBound {
            let difference =
                adjustedNormalizedStartMinute - normalizedUpperStartBound
            adjustedNormalizedStartMinute -= Int(
                (Double(difference) * outlierAdjustmentFactor).rounded()
            )
        }

        return adjustedNormalizedStartMinute
    }

    private static func remappedRecentStartMinute(
        from softenedStartMinute: Int,
        sourceMinute: Int,
        sessionIndex: Int
    ) -> Int? {
        let startIndex = max(
            sessionSources.count - recentAlignmentSessionCount,
            0
        )
        guard sessionIndex >= startIndex else { return nil }

        let recentSources = Array(sessionSources[startIndex...])
        let localSessionIndex = sessionIndex - startIndex
        let orderedRecentIndices = recentSources.indices.sorted { lhs, rhs in
            let lhsSoftenedStartMinute = softenedNormalizedStartMinute(
                for: recentSources[lhs].startMinute
            )
            let rhsSoftenedStartMinute = softenedNormalizedStartMinute(
                for: recentSources[rhs].startMinute
            )

            if lhsSoftenedStartMinute != rhsSoftenedStartMinute {
                return lhsSoftenedStartMinute < rhsSoftenedStartMinute
            }

            if recentSources[lhs].startMinute != recentSources[rhs].startMinute
            {
                return recentSources[lhs].startMinute
                    < recentSources[rhs].startMinute
            }

            return lhs < rhs
        }

        guard
            let recentRank = orderedRecentIndices.firstIndex(
                of: localSessionIndex
            )
        else {
            return softenedStartMinute % (24 * 60)
        }

        let normalizedRank: Double
        if orderedRecentIndices.count <= 1 {
            normalizedRank = 0.5
        } else {
            normalizedRank =
                Double(recentRank) / Double(orderedRecentIndices.count - 1)
        }

        let mappedMinute = Int(
            (Double(recentBedtimeLowerBound)
                + (Double(recentBedtimeUpperBound - recentBedtimeLowerBound)
                    * normalizedRank))
                .rounded()
        )
        let jitterSeed = (sourceMinute * 31) + (sessionIndex * 17)
        let jitterRange = (recentBedtimeJitterAmplitude * 2) + 1
        let jitter = (jitterSeed % jitterRange) - recentBedtimeJitterAmplitude

        return max(
            recentBedtimeLowerBound,
            min(recentBedtimeUpperBound, mappedMinute + jitter)
        )
    }

    private static func adjustedDurationMinutes(
        for sourceDurationMinutes: Int,
        sessionIndex: Int
    ) -> Int {
        guard activePreset.durationAdjustment == .recentBoost else {
            return sourceDurationMinutes
        }

        let startIndex = max(sessionSources.count - lastFewDaysSessionCount, 0)
        guard sessionIndex >= startIndex else { return sourceDurationMinutes }

        let minimumDuration =
            boostedRecentDurationMinimum
            + (((sessionIndex * 17) + sourceDurationMinutes)
                % boostedRecentDurationPatternCount) * boostedRecentDurationStep

        return min(
            max(sourceDurationMinutes, minimumDuration),
            boostedRecentDurationMaximum
        )
    }

    private static func normalizedBedtimeMinute(_ minute: Int) -> Int {
        minute >= 18 * 60 ? minute : minute + (24 * 60)
    }

    private static func roundedToNearestFiveMinutes(_ minute: Int) -> Int {
        let rounded = Int((Double(minute) / 5.0).rounded()) * 5
        return rounded % (24 * 60)
    }

    private static var sessionSources: [DemoSleepSessionSource] {
        switch activePreset {
        case .rami:
            ramiLeadInSessionSources + ramiRecordedSessionSources
        case .healthy:
            healthySessionSources
        }
    }

    // The available export on disk spans 89 calendar days, so prepend an 11-night lead-in
    // shaped from the same early-period distribution to keep the demo at a full 100 days.
    private static let ramiLeadInSessionSources: [DemoSleepSessionSource] = [
        DemoSleepSessionSource(startMinute: 85, durationMinutes: 402),
        DemoSleepSessionSource(startMinute: 145, durationMinutes: 352),
        DemoSleepSessionSource(startMinute: 170, durationMinutes: 330),
        DemoSleepSessionSource(startMinute: 150, durationMinutes: 349),
        DemoSleepSessionSource(startMinute: 90, durationMinutes: 410),
        DemoSleepSessionSource(startMinute: 180, durationMinutes: 340),
        DemoSleepSessionSource(startMinute: 1385, durationMinutes: 505),
        DemoSleepSessionSource(startMinute: 245, durationMinutes: 390),
        DemoSleepSessionSource(startMinute: 115, durationMinutes: 400),
        DemoSleepSessionSource(startMinute: 95, durationMinutes: 495),
        DemoSleepSessionSource(startMinute: 130, durationMinutes: 385),
    ]

    // These preserve the real nightly durations from the exported sleep history while letting
    // the generator slightly soften only the most extreme bedtimes.
    private static let ramiRecordedSessionSources: [DemoSleepSessionSource] = [
        DemoSleepSessionSource(startMinute: 100, durationMinutes: 395),
        DemoSleepSessionSource(startMinute: 156, durationMinutes: 358),
        DemoSleepSessionSource(startMinute: 179, durationMinutes: 324),
        DemoSleepSessionSource(startMinute: 157, durationMinutes: 344),
        DemoSleepSessionSource(startMinute: 79, durationMinutes: 416),
        DemoSleepSessionSource(startMinute: 169, durationMinutes: 332),
        DemoSleepSessionSource(startMinute: 1410, durationMinutes: 525),
        DemoSleepSessionSource(startMinute: 260, durationMinutes: 380),
        DemoSleepSessionSource(startMinute: 100, durationMinutes: 404),
        DemoSleepSessionSource(startMinute: 105, durationMinutes: 510),
        DemoSleepSessionSource(startMinute: 120, durationMinutes: 380),
        DemoSleepSessionSource(startMinute: 105, durationMinutes: 394),
        DemoSleepSessionSource(startMinute: 126, durationMinutes: 367),
        DemoSleepSessionSource(startMinute: 325, durationMinutes: 290),
        DemoSleepSessionSource(startMinute: 160, durationMinutes: 350),
        DemoSleepSessionSource(startMinute: 175, durationMinutes: 335),
        DemoSleepSessionSource(startMinute: 229, durationMinutes: 366),
        DemoSleepSessionSource(startMinute: 120, durationMinutes: 360),
        DemoSleepSessionSource(startMinute: 285, durationMinutes: 330),
        DemoSleepSessionSource(startMinute: 285, durationMinutes: 325),
        DemoSleepSessionSource(startMinute: 155, durationMinutes: 340),
        DemoSleepSessionSource(startMinute: 149, durationMinutes: 357),
        DemoSleepSessionSource(startMinute: 1410, durationMinutes: 435),
        DemoSleepSessionSource(startMinute: 81, durationMinutes: 469),
        DemoSleepSessionSource(startMinute: 102, durationMinutes: 362),
        DemoSleepSessionSource(startMinute: 50, durationMinutes: 390),
        DemoSleepSessionSource(startMinute: 20, durationMinutes: 475),
        DemoSleepSessionSource(startMinute: 120, durationMinutes: 355),
        DemoSleepSessionSource(startMinute: 60, durationMinutes: 375),
        DemoSleepSessionSource(startMinute: 110, durationMinutes: 375),
        DemoSleepSessionSource(startMinute: 59, durationMinutes: 427),
        DemoSleepSessionSource(startMinute: 88, durationMinutes: 400),
        DemoSleepSessionSource(startMinute: 69, durationMinutes: 418),
        DemoSleepSessionSource(startMinute: 105, durationMinutes: 382),
        DemoSleepSessionSource(startMinute: 95, durationMinutes: 383),
        DemoSleepSessionSource(startMinute: 195, durationMinutes: 345),
        DemoSleepSessionSource(startMinute: 140, durationMinutes: 330),
        DemoSleepSessionSource(startMinute: 175, durationMinutes: 429),
        DemoSleepSessionSource(startMinute: 175, durationMinutes: 360),
        DemoSleepSessionSource(startMinute: 197, durationMinutes: 421),
        DemoSleepSessionSource(startMinute: 167, durationMinutes: 316),
        DemoSleepSessionSource(startMinute: 164, durationMinutes: 320),
        DemoSleepSessionSource(startMinute: 135, durationMinutes: 365),
        DemoSleepSessionSource(startMinute: 160, durationMinutes: 320),
        DemoSleepSessionSource(startMinute: 100, durationMinutes: 520),
        DemoSleepSessionSource(startMinute: 132, durationMinutes: 410),
        DemoSleepSessionSource(startMinute: 108, durationMinutes: 341),
        DemoSleepSessionSource(startMinute: 1415, durationMinutes: 475),
        DemoSleepSessionSource(startMinute: 15, durationMinutes: 444),
        DemoSleepSessionSource(startMinute: 125, durationMinutes: 345),
        DemoSleepSessionSource(startMinute: 130, durationMinutes: 400),
        DemoSleepSessionSource(startMinute: 150, durationMinutes: 350),
        DemoSleepSessionSource(startMinute: 165, durationMinutes: 285),
        DemoSleepSessionSource(startMinute: 180, durationMinutes: 440),
        DemoSleepSessionSource(startMinute: 185, durationMinutes: 315),
        DemoSleepSessionSource(startMinute: 165, durationMinutes: 360),
        DemoSleepSessionSource(startMinute: 152, durationMinutes: 358),
        DemoSleepSessionSource(startMinute: 131, durationMinutes: 388),
        DemoSleepSessionSource(startMinute: 340, durationMinutes: 365),
        DemoSleepSessionSource(startMinute: 285, durationMinutes: 340),
        DemoSleepSessionSource(startMinute: 228, durationMinutes: 298),
        DemoSleepSessionSource(startMinute: 65, durationMinutes: 445),
        DemoSleepSessionSource(startMinute: 120, durationMinutes: 315),
        DemoSleepSessionSource(startMinute: 18, durationMinutes: 296),
        DemoSleepSessionSource(startMinute: 1400, durationMinutes: 310),
        DemoSleepSessionSource(startMinute: 1380, durationMinutes: 265),
        DemoSleepSessionSource(startMinute: 240, durationMinutes: 435),
        DemoSleepSessionSource(startMinute: 228, durationMinutes: 419),
        DemoSleepSessionSource(startMinute: 352, durationMinutes: 398),
        DemoSleepSessionSource(startMinute: 146, durationMinutes: 316),
        DemoSleepSessionSource(startMinute: 195, durationMinutes: 508),
        DemoSleepSessionSource(startMinute: 328, durationMinutes: 357),
        DemoSleepSessionSource(startMinute: 295, durationMinutes: 435),
        DemoSleepSessionSource(startMinute: 345, durationMinutes: 369),
        DemoSleepSessionSource(startMinute: 399, durationMinutes: 419),
        DemoSleepSessionSource(startMinute: 420, durationMinutes: 390),
        DemoSleepSessionSource(startMinute: 422, durationMinutes: 374),
        DemoSleepSessionSource(startMinute: 424, durationMinutes: 444),
        DemoSleepSessionSource(startMinute: 410, durationMinutes: 445),
        DemoSleepSessionSource(startMinute: 435, durationMinutes: 470),
        DemoSleepSessionSource(startMinute: 400, durationMinutes: 360),
        DemoSleepSessionSource(startMinute: 400, durationMinutes: 423),
        DemoSleepSessionSource(startMinute: 381, durationMinutes: 449),
        DemoSleepSessionSource(startMinute: 406, durationMinutes: 405),
        DemoSleepSessionSource(startMinute: 455, durationMinutes: 380),
        DemoSleepSessionSource(startMinute: 435, durationMinutes: 310),
        DemoSleepSessionSource(startMinute: 445, durationMinutes: 344),
        DemoSleepSessionSource(startMinute: 395, durationMinutes: 465),
        DemoSleepSessionSource(startMinute: 453, durationMinutes: 347),
    ]

    private static let healthySessionSources: [DemoSleepSessionSource] = {
        let bedtimePattern = [
            1410, 15, 1430, 35, 10, 85, 55, 1425, 25, 75, 100, 45, 1405, 60,
        ]
        let durationPattern = [
            455, 440, 475, 430, 460, 420, 495, 445, 470, 435, 485, 450, 465,
            425,
        ]

        return (0..<100).map { index in
            var startMinute = bedtimePattern[index % bedtimePattern.count]
            var durationMinutes = durationPattern[index % durationPattern.count]

            if index < 18 {
                startMinute += 25
                durationMinutes -= 20
            } else if index >= 70 {
                startMinute -= 15
                durationMinutes += 20
            } else if index >= 45 {
                startMinute -= 5
                durationMinutes += 10
            }

            startMinute += ((((index * 19) % 7) - 3) * 5)
            durationMinutes += ((((index * 11) % 5) - 2) * 5)

            if index % 16 == 5 {
                startMinute += 25
                durationMinutes -= 15
            }

            if index % 19 == 8 {
                startMinute -= 15
                durationMinutes += 20
            }

            if index % 21 == 13 {
                startMinute += 15
            }

            if index % 9 == 4 {
                durationMinutes -= healthyDurationDipOneMinutes
            }

            if index % 13 == 7 {
                durationMinutes += healthyDurationBoostMinutes
            }

            if index % 17 == 6 {
                durationMinutes -= healthyDurationDipTwoMinutes
            }

            let boundedDurationMinutes = min(
                max(durationMinutes, healthyDurationMinimum),
                healthyDurationMaximum
            )

            return DemoSleepSessionSource(
                startMinute: wrappedClockMinute(startMinute),
                durationMinutes: boundedDurationMinutes - healthyDurationShorteningMinutes
            )
        }
    }()

    private static func wrappedClockMinute(_ minute: Int) -> Int {
        let dayMinutes = 24 * 60
        return ((minute % dayMinutes) + dayMinutes) % dayMinutes
    }
}
