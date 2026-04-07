import Foundation
import SwiftData

enum SleepInferenceCandidateStatus: String, Codable, CaseIterable {
    case pending
    case accepted
    case dismissed
}

@Model
final class SleepInferenceCandidate {
    @Attribute(.unique) var id: String
    var blockedProfileID: UUID
    var sleepDate: Date
    var estimatedStart: Date
    var estimatedEnd: Date
    var confidenceRawValue: String
    var statusRawValue: String
    var source: String
    var generatedAt: Date
    var signature: String
    var summary: String
    var createdSessionID: String?

    var confidence: SleepInferenceConfidence {
        get { SleepInferenceConfidence(rawValue: confidenceRawValue) ?? .medium }
        set { confidenceRawValue = newValue.rawValue }
    }

    var status: SleepInferenceCandidateStatus {
        get { SleepInferenceCandidateStatus(rawValue: statusRawValue) ?? .pending }
        set { statusRawValue = newValue.rawValue }
    }

    init(snapshot: SleepInferenceSnapshot) {
        self.id = "\(snapshot.profileID.uuidString)-\(snapshot.sleepDate.ISO8601Format())"
        self.blockedProfileID = snapshot.profileID
        self.sleepDate = snapshot.sleepDate
        self.estimatedStart = snapshot.estimatedStart
        self.estimatedEnd = snapshot.estimatedEnd
        self.confidenceRawValue = snapshot.confidence.rawValue
        self.statusRawValue = SleepInferenceCandidateStatus.pending.rawValue
        self.source = snapshot.source
        self.generatedAt = snapshot.generatedAt
        self.signature = snapshot.signature
        self.summary = snapshot.summary
    }
}
