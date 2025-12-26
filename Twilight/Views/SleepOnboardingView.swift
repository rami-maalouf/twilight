import FamilyControls
import SwiftData
import SwiftUI
import UserNotifications

// MARK: - Onboarding Navigation Steps
enum OnboardingStep: Hashable {
    case sleepSchedule
    case notifications
    case nfcSetup
}

struct SleepOnboardingView: View {
    @ObservedObject var sleepSettings = SleepSettings.shared
    @EnvironmentObject var requestAuthorizer: RequestAuthorizer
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
        .onAppear {
            checkNotificationStatus()
        }
    }

    @ViewBuilder
    private func destinationView(for step: OnboardingStep) -> some View {
        switch step {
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
                        withAnimation { scannedTag = tagId }
                    }
                },
                onFinish: { finishOnboarding(nfcTagId: scannedTag) },
                onSkip: { finishOnboarding(nfcTagId: nil) },
                theme: theme
            )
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
            }
        }
    }

    func finishOnboarding(nfcTagId: String? = nil) {
        // Check if a sleep profile already exists - reuse it to preserve sleep data
        if let existingProfileId = SleepSettings.shared.sleepProfileId {
            // Profile already exists, just mark onboarding complete
            // Optionally update the NFC tag if one was written
            if let nfcTagId = nfcTagId {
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
}

// MARK: - Step 1: Welcome
struct WelcomeStepView: View {
    var theme: AppTheme

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 30) {
                Spacer()

                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 80))
                    .foregroundColor(theme.accent)

                Text("Welcome to Twilight Sleep")
                    .font(.largeTitle)
                    .bold()
                    .multilineTextAlignment(.center)
                    .foregroundColor(theme.textPrimary)

                Text(
                    "Regain control of your rest. Twilight helps you disconnect from distractions and build healthy sleep habits."
                )
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(theme.textSecondary)
                .padding(.horizontal)

                Spacer()

                NavigationLink(value: OnboardingStep.sleepSchedule) {
                    Text("Get Started")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(theme.actionPrimary)
                        .foregroundColor(.white)
                        .cornerRadius(15)
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
        }
        .navigationBarHidden(true)
    }
}

// MARK: - Step 2: Sleep Schedule
struct SleepScheduleStepView: View {
    @Binding var sleepTime: Date
    @Binding var wakeTime: Date
    var theme: AppTheme
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 30) {
                Text("Your Sleep Schedule")
                    .font(.title)
                    .bold()
                    .foregroundColor(theme.textPrimary)

                Text(
                    "Set your ideal sleep and wake times. You can always change this later in settings."
                )
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(theme.textSecondary)
                .padding(.horizontal)

                VStack(spacing: 20) {
                    HStack {
                        VStack(alignment: .leading) {
                            Label("Bedtime", systemImage: "moon.fill")
                                .foregroundColor(theme.actionPrimary)
                                .font(.headline)
                            DatePicker(
                                "Bedtime",
                                selection: $sleepTime,
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            .datePickerStyle(.compact)
                            .background(theme.cardBackground)
                            .cornerRadius(10)
                        }

                        Spacer()

                        VStack(alignment: .leading) {
                            Label("Wake Up", systemImage: "sun.max.fill")
                                .foregroundColor(theme.actionPrimary)
                                .font(.headline)
                            DatePicker(
                                "Wake Up",
                                selection: $wakeTime,
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            .datePickerStyle(.compact)
                            .background(theme.cardBackground)
                            .cornerRadius(10)
                        }
                    }
                    .padding(.horizontal)

                    let durationString = durationString(
                        from: sleepTime,
                        to: wakeTime
                    )

                    HStack {
                        Image(systemName: "clock")
                        Text("Sleep Goal: \(durationString)")
                    }
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(theme.textPrimary)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(
                        Capsule()
                            .fill(theme.cardBackground)
                    )
                }
                .padding()

                Spacer()

                NavigationLink(value: OnboardingStep.notifications) {
                    HStack {
                        Text("Set Schedule")
                        Image(systemName: "arrow.right")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(theme.actionPrimary)
                    .foregroundColor(.white)
                    .cornerRadius(15)
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
            .padding(.top, 20)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
    }

    private func durationString(from start: Date, to end: Date) -> String {
        let calendar = Calendar.current
        let startComponents = calendar.dateComponents(
            [.hour, .minute],
            from: start
        )
        let endComponents = calendar.dateComponents(
            [.hour, .minute],
            from: end
        )
        let startMinutes =
            (startComponents.hour ?? 0) * 60 + (startComponents.minute ?? 0)
        let endMinutes =
            (endComponents.hour ?? 0) * 60 + (endComponents.minute ?? 0)
        var diffMinutes = endMinutes - startMinutes
        if diffMinutes < 0 { diffMinutes += 24 * 60 }
        let hours = diffMinutes / 60
        let minutes = diffMinutes % 60
        return minutes == 0 ? "\(hours) hr" : "\(hours) hr \(minutes) min"
    }
}

// MARK: - Step 3: Notification Permission
struct NotificationPermissionStepView: View {
    var isAuthorized: Bool
    var onRequestPermission: () -> Void
    var theme: AppTheme
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer().frame(height: 20)

                // Notification Preview Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "moon.fill")
                            .foregroundColor(.white)
                            .padding(6)
                            .background(theme.actionPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                        Text("SLEEP TRACKER")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(theme.textSecondary)

                        Spacer()

                        Text("Now")
                            .font(.caption)
                            .foregroundColor(theme.textSecondary)
                    }

                    Text("Time to wind down 🌙")
                        .font(.headline)
                        .foregroundColor(theme.textPrimary)

                    Text(
                        "Your 8-hour sleep goal is within reach. Start your routine now to wake up refreshed."
                    )
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding()
                .background(theme.cardBackground)
                .cornerRadius(20)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
                .padding(.horizontal)

                VStack(spacing: 8) {
                    Text("Don't miss your sleep window")
                        .font(.title2)
                        .bold()
                        .foregroundColor(theme.textPrimary)
                        .multilineTextAlignment(.center)

                    Text(
                        "Consistency is key to better rest. Enable notifications so we can gently remind you when it's time to rest."
                    )
                    .font(.body)
                    .foregroundColor(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                }
                .padding(.top, 10)

                // Feature List
                VStack(spacing: 12) {
                    featureRow(
                        icon: "bell.fill",
                        color: theme.actionPrimary,
                        title: "Bedtime nudges",
                        subtitle: "Gentle reminders to start your routine."
                    )
                    featureRow(
                        icon: "chart.bar.fill",
                        color: theme.actionPrimary,
                        title: "Weekly insights",
                        subtitle: "Summaries of your sleep quality."
                    )
                }
                .padding(.horizontal)

                Spacer()

                // Actions
                VStack(spacing: 16) {
                    if isAuthorized {
                        NavigationLink(value: OnboardingStep.nfcSetup) {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                Text("Notifications Enabled")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(theme.success)
                            .foregroundColor(.white)
                            .cornerRadius(30)
                        }
                    } else {
                        Button(action: onRequestPermission) {
                            Text("Turn on Notifications")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(theme.actionPrimary)
                                .foregroundColor(.white)
                                .cornerRadius(30)
                        }

                        NavigationLink(value: OnboardingStep.nfcSetup) {
                            Text("Maybe later")
                                .foregroundColor(theme.textSecondary)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
    }

    private func featureRow(
        icon: String,
        color: Color,
        title: String,
        subtitle: String
    ) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(theme.cardBackground)
                    .frame(width: 44, height: 44)

                Image(systemName: icon)
                    .foregroundColor(color)
                    .font(.system(size: 20))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding()
        .background(theme.cardBackground.opacity(0.5))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }
}

// MARK: - Step 4: NFC Setup
struct NFCSetupStepView: View {
    var scannedTag: String?
    var onWrite: () -> Void
    var onFinish: () -> Void
    var onSkip: () -> Void
    var theme: AppTheme
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 25) {
                Text("Setup NFC Tag")
                    .font(.title)
                    .bold()
                    .foregroundColor(theme.textPrimary)

                Text(
                    "Write to your NFC tag to control sleep mode. Tap 'Write' and hold your iPhone near a tag."
                )
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(theme.textSecondary)
                .padding(.horizontal)

                VStack(spacing: 15) {
                    // Single Tag Button
                    Button(action: onWrite) {
                        HStack {
                            Image(systemName: "wave.3.right")
                            Text(
                                scannedTag != nil
                                    ? "NFC Tag Written!" : "Write NFC Tag"
                            )
                            if scannedTag != nil {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(
                            scannedTag != nil
                                ? theme.success : theme.actionPrimary
                        )
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }
                }
                .padding(.horizontal)

                Spacer()

                if scannedTag != nil {
                    Button(action: onFinish) {
                        Text("Finish Setup")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(theme.success)
                            .foregroundColor(.white)
                            .cornerRadius(15)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 30)
                } else {
                    Button(action: onSkip) {
                        Text("Skip & Use Manual Controls")
                            .font(.headline)
                            .foregroundColor(theme.textSecondary)
                    }
                    .padding(.bottom, 30)
                }
            }
            .padding(.top, 20)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
    }
}

// MARK: - Legacy Step Views (Kept for reference, can be removed)
// App Blocking step removed - no longer requesting Screen Time permission
struct AppBlockingInfoStep: View {
    @Binding var selection: FamilyActivitySelection
    var isAuthorized: Bool
    var onRequestAuthorization: () -> Void
    var onNext: () -> Void
    var theme: AppTheme

    // Internal state to track if we should show the picker
    @State private var showPicker = false

    var body: some View {
        VStack(spacing: 30) {
            Text("Block Distractions")
                .font(.title)
                .bold()
                .foregroundColor(theme.textPrimary)

            Text(
                "Select apps that keep you awake. We'll block them during your sleep schedule."
            )
            .font(.body)
            .multilineTextAlignment(.center)
            .foregroundColor(theme.textSecondary)

            VStack(spacing: 15) {
                if !isAuthorized {
                    Button(action: onRequestAuthorization) {
                        HStack {
                            Image(systemName: "lock.shield")
                            Text("Authorize Screen Time")
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(theme.warning)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }
                }

                Button(action: { showPicker = true }) {
                    HStack {
                        Image(systemName: "square.grid.2x2")
                        Text("Select Apps to Block")
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(theme.cardBackground)
                    .foregroundColor(theme.textPrimary)
                    .cornerRadius(10)
                }
                .familyActivityPicker(
                    isPresented: $showPicker,
                    selection: $selection
                )
            }

            Spacer()

            Button(action: onNext) {
                Text(
                    selection.categoryTokens.isEmpty
                        && selection.applicationTokens.isEmpty
                        && selection.webDomainTokens.isEmpty ? "Skip" : "Next"
                )
                .frame(maxWidth: .infinity)
                .padding()
                .background(theme.actionPrimary)
                .foregroundColor(.white)
                .cornerRadius(15)
            }
        }
    }
}

#Preview {
    @Previewable @State var selection = FamilyActivitySelection()

    AppBlockingInfoStep(
        selection: $selection,
        isAuthorized: false,
        onRequestAuthorization: {},
        onNext: {},
        theme: ThemeManager.shared.currentTheme(for: .dark)
    )
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
