import DeviceActivity
import ExtensionKit
import Foundation
import SwiftUI

@main
struct TwilightDeviceActivityReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        OvernightPhoneUsageReport { _ in
            EmptyView()
        }
    }
}

struct OvernightPhoneUsageReport: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .overnightPhoneUsage
    let content: (String) -> EmptyView

    func makeConfiguration(
        representing data: DeviceActivityResults<DeviceActivityData>
    ) async -> String {
        guard
            SharedData.sharedAutoTrackingMode == AutoTrackingMode.phoneUsageEstimate.rawValue,
            let profileID = SharedData.sharedSleepProfileId,
            let optimalSleepMinutes = SharedData.sharedOptimalSleepMinutes,
            let optimalWakeMinutes = SharedData.sharedOptimalWakeMinutes,
            let sleepDate = PhoneUsageSleepInferenceEngine.latestCompletedSleepDate(
                optimalSleepMinutes: optimalSleepMinutes,
                optimalWakeMinutes: optimalWakeMinutes
            ),
            let window = PhoneUsageSleepInferenceEngine.analysisWindow(
                for: sleepDate,
                optimalSleepMinutes: optimalSleepMinutes,
                optimalWakeMinutes: optimalWakeMinutes
            )
        else {
            SharedData.latestSleepInferenceSnapshot = nil
            return "missing-shared-settings"
        }

        let segments = await collectSegments(from: data, window: window)
        let snapshot = PhoneUsageSleepInferenceEngine.infer(
            segments: segments,
            sleepDate: sleepDate,
            profileID: profileID,
            optimalSleepMinutes: optimalSleepMinutes,
            optimalWakeMinutes: optimalWakeMinutes
        )

        SharedData.latestSleepInferenceSnapshot = snapshot
        return snapshot?.signature ?? "no-inference"
    }

    private func collectSegments(
        from data: DeviceActivityResults<DeviceActivityData>,
        window: DateInterval
    ) async -> [PhoneUsageActivitySegment] {
        var segments: [PhoneUsageActivitySegment] = []

        for await activityData in data {
            for await segment in activityData.activitySegments {
                guard
                    segment.dateInterval.end > window.start
                        && segment.dateInterval.start < window.end
                else {
                    continue
                }

                segments.append(
                    PhoneUsageActivitySegment(
                        dateInterval: segment.dateInterval,
                        totalActivityDuration: segment.totalActivityDuration,
                        longestActivity: segment.longestActivity,
                        firstPickup: segment.firstPickup,
                        totalPickupsWithoutApplicationActivity: segment.totalPickupsWithoutApplicationActivity
                    )
                )
            }
        }

        return segments.sorted { $0.dateInterval.start < $1.dateInterval.start }
    }
}
