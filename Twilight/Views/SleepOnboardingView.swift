import FamilyControls
import SwiftData
import SwiftUI
import TelemetryDeck
import UserNotifications

struct SleepOnboardingView: View {
    @ObservedObject var sleepSettings = SleepSettings.shared
    @EnvironmentObject var requestAuthorizer: RequestAuthorizer
    @EnvironmentObject private var healthKitSyncManager: HealthKitSleepSyncManager
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) var dismiss
    @Environment(\.colorScheme) var colorScheme

    @State private var path: [OnboardingStep] = []
    @State private var selection = FamilyActivitySelection()
    @State private var scannedTag: String? = nil

    // Pre-generate UUID for the profile so we can write it to tags
    @State private var profileId = UUID()

    // Notification Permission State
    @State private var notificationsAuthorized = false
    @State private var isConnectingHealthKit = false
    @State private var isImportingDemoData = false
    @State private var demoImportErrorMessage: String?

    // For NFC Writing
    @StateObject private var nfcWriter = NFCWriter()

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    var body: some View {
        NavigationStack(path: $path) {
            // Welcome Step (root view)
            WelcomeStepView(theme: theme)
                .navigationDestination(for: OnboardingStep.self) { step in
                    destinationView(for: step)
                }
        }
        .tint(theme.accent)
        .alert(
            "Couldn't Load Demo Data",
            isPresented: Binding(
                get: { demoImportErrorMessage != nil },
                set: { newValue in
                    if !newValue {
                        demoImportErrorMessage = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(demoImportErrorMessage ?? "An unknown error occurred.")
        }
        .onAppear {
            Analytics.track("Onboarding.Flow.Viewed")
            checkNotificationStatus()
            healthKitSyncManager.refreshAuthorizationStatus()
        }
    }

    @ViewBuilder
    private func destinationView(for step: OnboardingStep) -> some View {
        switch step {
        case .featureOverview:
            HealthAndTrackingStepView(
                theme: theme
            )
        case .appleHealth:
            AppleHealthOnboardingStepView(
                authorizationState: healthKitSyncManager.authorizationState,
                isSyncEnabled: sleepSettings.healthSyncEnabled,
                lastErrorMessage: healthKitSyncManager.lastErrorMessage,
                isConnecting: isConnectingHealthKit,
                onConnect: connectAppleHealth,
                theme: theme
            )
        case .sleepSchedule:
            SleepScheduleStepView(
                sleepTime: $sleepSettings.optimalSleepTime,
                wakeTime: $sleepSettings.optimalWakeTime,
                theme: theme
            )
        case .notifications:
            NotificationPermissionStepView(
                isAuthorized: notificationsAuthorized,
                onRequestPermission: requestNotificationPermission,
                theme: theme
            )
        case .nfcSetup:
            NFCSetupStepView(
                scannedTag: scannedTag,
                onWrite: {
                    let url =
                        "https://twilight.orbitlabs.studio/profile/\(profileId.uuidString)"
                    nfcWriter.writeURL(url) { tagId in
                        Analytics.track("Onboarding.NFCSetup.WriteTag.Success")
                        withAnimation { scannedTag = tagId }
                    }
                },
                onFinish: { path.append(.demoData) },
                onSkip: { path.append(.demoData) },
                theme: theme
            )
        case .demoData:
            DemoSleepDataStepView(
                isImporting: isImportingDemoData,
                onExplore: importDemoDataAndFinish,
                onSkip: { finishOnboarding(nfcTagId: scannedTag) },
                theme: theme
            )
        }
    }

    func connectAppleHealth() {
        guard !isConnectingHealthKit else { return }

        isConnectingHealthKit = true

        Task { @MainActor in
            let connected = await healthKitSyncManager.enableSync(in: context)
            isConnectingHealthKit = false

            Analytics.track(
                connected
                    ? "Onboarding.AppleHealth.Granted"
                    : "Onboarding.AppleHealth.Denied",
                with: ["status": healthKitSyncManager.authorizationState.rawValue]
            )

            advanceFromAppleHealth()
        }
    }

    func checkNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                notificationsAuthorized =
                    (settings.authorizationStatus == .authorized)
            }
        }
    }

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert, .sound, .badge,
        ]) { granted, _ in
            DispatchQueue.main.async {
                notificationsAuthorized = granted
                Analytics.track(
                    granted
                        ? "Onboarding.Notifications.Permission.Granted"
                        : "Onboarding.Notifications.Permission.Denied"
                )
            }
        }
    }

    func finishOnboarding(nfcTagId: String? = nil) {
        // Track onboarding completion
        Analytics.track("Onboarding.Completed", with: [
            "nfcTagWritten": nfcTagId != nil ? "true" : "false"
        ])

        // Check if a sleep profile already exists - reuse it to preserve sleep data
        if SleepSettings.shared.sleepProfileId != nil {
            // Profile already exists, just mark onboarding complete
            // Optionally update the NFC tag if one was written
            if nfcTagId != nil {
                // Update the existing profile's NFC tag (fetch and update)
                // For now just mark onboarding complete
            }
            SleepSettings.shared.isOnboarded = true
            return
        }

        // Create minimal sleep profile only if one doesn't exist
        do {
            let profile = try BlockedProfiles.createProfile(
                in: context,
                id: profileId,
                name: "Sleep",
                physicalUnblockNFCTagId: nfcTagId
            )

            // Save settings
            SleepSettings.shared.sleepProfileId = profile.id
            SleepSettings.shared.isOnboarded = true

        } catch {
            print("Error creating sleep profile: \(error)")
        }
    }

    func importDemoDataAndFinish() {
        guard !isImportingDemoData else { return }

        isImportingDemoData = true

        Task { @MainActor in
            do {
                _ = try DemoSleepDataManager.importDemoData(
                    in: context,
                    nfcTagId: scannedTag
                )
                WindDownNotificationManager.shared.updateNotification()
                Analytics.track("Onboarding.DemoData.Import.Succeeded")
            } catch {
                demoImportErrorMessage = error.localizedDescription
                Analytics.track("Onboarding.DemoData.Import.Failed")
            }

            isImportingDemoData = false
        }
    }

    @MainActor
    private func advanceFromAppleHealth() {
        guard path.last == .appleHealth else { return }
        path.append(.sleepSchedule)
    }
}

#Preview {
    SleepOnboardingView()
        .environmentObject(RequestAuthorizer())
        .environmentObject(HealthKitSleepSyncManager.shared)
        .preferredColorScheme(ThemeManager.shared.colorScheme)
}
