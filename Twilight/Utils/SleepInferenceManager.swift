import Foundation
import SwiftData

enum SleepInferenceManager {
    @MainActor
    static func refreshCandidateFromSharedSnapshot(in context: ModelContext) {
        guard let snapshot = SharedData.latestSleepInferenceSnapshot else {
            return
        }

        guard snapshot.estimatedEnd > snapshot.estimatedStart else {
            return
        }

        guard !DemoSleepDataManager.isCurrentProfileDemo(snapshot.profileID) else {
            return
        }

        if hasConfirmedSession(
            for: snapshot.profileID,
            on: snapshot.sleepDate,
            in: context
        ) {
            removePendingCandidateIfNeeded(
                id: candidateID(for: snapshot),
                in: context
            )
            return
        }

        let candidateID = candidateID(for: snapshot)
        let descriptor = FetchDescriptor<SleepInferenceCandidate>(
            predicate: #Predicate { candidate in
                candidate.id == candidateID
            }
        )

        if let existingCandidate = try? context.fetch(descriptor).first {
            if existingCandidate.status == .accepted {
                return
            }

            if existingCandidate.status == .dismissed && existingCandidate.signature == snapshot.signature {
                return
            }

            existingCandidate.estimatedStart = snapshot.estimatedStart
            existingCandidate.estimatedEnd = snapshot.estimatedEnd
            existingCandidate.confidence = snapshot.confidence
            existingCandidate.generatedAt = snapshot.generatedAt
            existingCandidate.signature = snapshot.signature
            existingCandidate.summary = snapshot.summary
            existingCandidate.source = snapshot.source
            if existingCandidate.status != .accepted {
                existingCandidate.status = .pending
            }
        } else {
            context.insert(SleepInferenceCandidate(snapshot: snapshot))
        }

        try? context.save()
    }

    @MainActor
    static func dismiss(
        _ candidate: SleepInferenceCandidate,
        in context: ModelContext
    ) {
        candidate.status = .dismissed
        try? context.save()
    }

    @MainActor
    static func accept(
        _ candidate: SleepInferenceCandidate,
        start: Date? = nil,
        end: Date? = nil,
        in context: ModelContext
    ) async throws -> BlockedProfileSession {
        let resolvedStart = start ?? candidate.estimatedStart
        let resolvedEnd = end ?? candidate.estimatedEnd

        guard resolvedEnd > resolvedStart else {
            throw SleepInferenceManagerError.invalidInterval
        }

        guard resolvedEnd.timeIntervalSince(resolvedStart) >= BlockedProfileSession.minimumDuration else {
            throw SleepInferenceManagerError.tooShort
        }

        if hasConfirmedSession(
            for: candidate.blockedProfileID,
            on: candidate.sleepDate,
            in: context
        ) {
            candidate.status = .dismissed
            try? context.save()
            throw SleepInferenceManagerError.alreadyLogged
        }

        guard
            let profile = try BlockedProfiles.findProfile(
                byID: candidate.blockedProfileID,
                in: context
            )
        else {
            throw SleepInferenceManagerError.missingProfile
        }

        let session = BlockedProfileSession(
            tag: "Phone Usage Estimate",
            blockedProfile: profile
        )
        session.startTime = resolvedStart
        session.endTime = resolvedEnd
        session.startTimeZoneIdentifier = TimeZone.current.identifier
        session.endTimeZoneIdentifier = TimeZone.current.identifier
        session.markHealthKitSyncPending()

        context.insert(session)

        candidate.status = .accepted
        candidate.createdSessionID = session.id
        try context.save()

        await HealthKitSleepSyncManager.shared.syncSessionIfNeeded(session)

        return session
    }

    private static func candidateID(for snapshot: SleepInferenceSnapshot) -> String {
        candidateID(forProfileID: snapshot.profileID, sleepDate: snapshot.sleepDate)
    }

    private static func candidateID(forProfileID profileID: UUID, sleepDate: Date) -> String {
        "\(profileID.uuidString)-\(sleepDate.ISO8601Format())"
    }

    @MainActor
    private static func removePendingCandidateIfNeeded(
        id: String,
        in context: ModelContext
    ) {
        let pendingStatusRawValue = SleepInferenceCandidateStatus.pending.rawValue
        let descriptor = FetchDescriptor<SleepInferenceCandidate>(
            predicate: #Predicate { candidate in
                candidate.id == id
                    && candidate.statusRawValue == pendingStatusRawValue
            }
        )

        if let candidate = try? context.fetch(descriptor).first {
            context.delete(candidate)
            try? context.save()
        }
    }

    @MainActor
    private static func hasConfirmedSession(
        for profileID: UUID,
        on sleepDate: Date,
        in context: ModelContext
    ) -> Bool {
        let descriptor = FetchDescriptor<BlockedProfileSession>(
            predicate: #Predicate { session in
                session.blockedProfile.id == profileID
                    && session.endTime != nil
            }
        )

        let calendar = Calendar.current
        let sessions = (try? context.fetch(descriptor)) ?? []
        return sessions.contains { session in
            session.isValidSession && calendar.isDate(session.sleepDate, inSameDayAs: sleepDate)
        }
    }
}

private enum SleepInferenceManagerError: LocalizedError {
    case missingProfile
    case invalidInterval
    case tooShort
    case alreadyLogged

    var errorDescription: String? {
        switch self {
        case .missingProfile:
            return "Twilight couldn't find the current sleep profile."
        case .invalidInterval:
            return "The inferred sleep and wake times are not valid."
        case .tooShort:
            return "That estimated sleep session is too short to save."
        case .alreadyLogged:
            return "You already have a sleep log for that night."
        }
    }
}
