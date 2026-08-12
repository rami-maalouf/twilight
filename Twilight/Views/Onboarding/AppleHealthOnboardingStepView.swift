import SwiftUI
import TelemetryDeck

struct AppleHealthOnboardingStepView: View {
    let authorizationState: HealthKitSleepSyncManager.AuthorizationState
    let isSyncEnabled: Bool
    let lastErrorMessage: String?
    let isConnecting: Bool
    let onConnect: () -> Void
    let theme: AppTheme

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    private struct Benefit: Identifiable {
        let id: String
        let icon: String
        let title: String
    }

    private enum ScreenState: String {
        case connected
        case readyToEnable
        case notDetermined
        case denied
        case unavailable
    }

    private var screenState: ScreenState {
        switch authorizationState {
        case .authorized:
            return isSyncEnabled ? .connected : .readyToEnable
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .unavailable:
            return .unavailable
        }
    }

    private var accentColor: Color {
        switch screenState {
        case .connected:
            return theme.success
        case .readyToEnable, .notDetermined:
            return .red
        case .denied:
            return theme.warning
        case .unavailable:
            return theme.textSecondary
        }
    }

    private var title: String {
        switch screenState {
        case .connected:
            return "Apple Health connected"
        case .readyToEnable, .notDetermined:
            return "Sync with Apple Health"
        case .denied:
            return "Apple Health needs permission"
        case .unavailable:
            return "Apple Health isn't available here"
        }
    }

    private var subtitle: String {
        switch screenState {
        case .connected:
            return isConnecting
                ? "Importing your Apple Health sleep history into Twilight..."
                : "Your Apple Health sleep history is in Twilight. Twilight can import more nights and save the ones you log here back to Health."
        case .readyToEnable:
            return "Permission is already granted. Turn syncing back on whenever you want."
        case .notDetermined:
            return "Import your Apple Health sleep history now, and save nights you log in Twilight back to Health. Continue to review Apple's permission request."
        case .denied:
            return "Access is off for Twilight. Enable it in Settings or continue without it."
        case .unavailable:
            return "Twilight still works normally without Apple Health syncing."
        }
    }

    private var benefitsTitle: String? {
        switch screenState {
        case .connected:
            return "What you get"
        case .readyToEnable, .notDetermined, .denied:
            return "Why connect?"
        case .unavailable:
            return nil
        }
    }

    private var benefits: [Benefit] {
        switch screenState {
        case .unavailable:
            return []
        case .connected, .readyToEnable, .notDetermined, .denied:
            return [
                Benefit(
                    id: "import",
                    icon: "square.and.arrow.down.fill",
                    title: "Import existing Apple Health sleep history"
                ),
                Benefit(
                    id: "autosync",
                    icon: "arrow.triangle.2.circlepath",
                    title: "Save Twilight nights back to Apple Health"
                ),
                Benefit(
                    id: "privacy",
                    icon: "lock.fill",
                    title: "Only sleep data, and you can change this later"
                ),
            ]
        }
    }

    private var statusNote: String? {
        switch screenState {
        case .denied:
            return lastErrorMessage ?? "Apple Health access is currently off for Twilight."
        case .readyToEnable, .notDetermined:
            return "Twilight only uses sleep analysis data for this sync."
        case .connected, .unavailable:
            return nil
        }
    }

    private var primaryButtonTitle: String {
        switch screenState {
        case .connected, .unavailable:
            return isConnecting ? "Importing sleep..." : "Continue"
        case .readyToEnable:
            return isConnecting ? "Importing sleep..." : "Turn on Apple Health sync"
        case .notDetermined:
            return isConnecting ? "Importing sleep..." : "Continue"
        case .denied:
            return "Open Settings"
        }
    }

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            StarfieldView(starCount: 30, showShootingStars: true)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 18) {
                    iconHero
                        .fadeInSlide(delay: 0.0, slideOffset: 20, duration: 0.55)

                    VStack(spacing: 8) {
                        Text(title)
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)
                            .foregroundColor(theme.textPrimary)

                        Text(subtitle)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundColor(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .fadeInSlide(delay: 0.1, slideOffset: 20, duration: 0.55)

                    if let benefitsTitle {
                        benefitsCard(title: benefitsTitle)
                            .fadeInSlide(delay: 0.22, slideOffset: 24, duration: 0.55)
                    }

                    if let statusNote {
                        statusNoteCard(text: statusNote)
                            .fadeInSlide(delay: 0.3, slideOffset: 24, duration: 0.55)
                    }
                }
                .padding(.horizontal, 28)

                Spacer()
            }
        }
        .safeAreaInset(edge: .bottom) {
            actionArea
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .onAppear {
            Analytics.track(
                "Onboarding.AppleHealth.Viewed",
                with: ["state": screenState.rawValue]
            )
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            HealthKitSleepSyncManager.shared.refreshAuthorizationStatus()
        }
    }

    private var iconHero: some View {
        ZStack {
            Circle()
                .fill(accentColor.opacity(0.16))
                .frame(width: 96, height: 96)

            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 42, weight: .semibold))
                .foregroundColor(accentColor)
        }
    }

    private func benefitsCard(title: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
                .foregroundColor(theme.textPrimary)

            VStack(spacing: 12) {
                ForEach(benefits) { benefit in
                    benefitRow(benefit)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(theme.cardBackground.opacity(0.72))
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .stroke(accentColor.opacity(0.18), lineWidth: 1)
                )
        )
    }

    private var actionArea: some View {
        VStack(spacing: 14) {
            primaryAction
            secondaryAction
        }
        .frame(maxWidth: 640)
        .fadeInSlide(delay: 0.38, slideOffset: 18, duration: 0.5)
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                colors: [
                    Color.clear,
                    Color.black.opacity(colorScheme == .dark ? 0.22 : 0.06),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func benefitRow(_ benefit: Benefit) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.16))
                    .frame(width: 34, height: 34)

                Image(systemName: benefit.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(accentColor)
            }

            Text(benefit.title)
                .font(.subheadline)
                .foregroundColor(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    private func statusNoteCard(text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: screenState == .denied ? "gearshape.fill" : "info.circle.fill")
                .foregroundColor(accentColor)
                .padding(.top, 1)

            Text(text)
                .font(.caption)
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(theme.cardBackground.opacity(0.52))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.white.opacity(0.06), lineWidth: 1)
                )
        )
    }

    @ViewBuilder
    private var primaryAction: some View {
        switch screenState {
        case .connected, .unavailable:
            if isConnecting {
                Button {} label: {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(screenState == .connected ? .black : .white)
                        Text(primaryButtonTitle)
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(screenState == .connected ? theme.success : theme.actionPrimary)
                    .foregroundColor(screenState == .connected ? .black : .white)
                    .cornerRadius(30)
                }
                .disabled(true)
            } else {
                NavigationLink(value: OnboardingStep.sleepSchedule) {
                    Text(primaryButtonTitle)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(screenState == .connected ? theme.success : theme.actionPrimary)
                        .foregroundColor(screenState == .connected ? .black : .white)
                        .cornerRadius(30)
                }
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track("Onboarding.AppleHealth.Continue.Tapped")
                })
            }
        case .readyToEnable, .notDetermined:
            Button {
                Analytics.track(
                    screenState == .notDetermined
                        ? "Onboarding.AppleHealth.Continue.Tapped"
                        : "Onboarding.AppleHealth.Connect.Tapped"
                )
                onConnect()
            } label: {
                HStack(spacing: 10) {
                    if isConnecting {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "heart.fill")
                    }
                    Text(primaryButtonTitle)
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
                .background(theme.actionPrimary)
                .foregroundColor(.white)
                .cornerRadius(30)
            }
            .disabled(isConnecting)
        case .denied:
            Button {
                Analytics.track("Onboarding.AppleHealth.SystemSettings.Tapped")
                guard let url = URL(string: UIApplication.openSettingsURLString) else {
                    return
                }
                UIApplication.shared.open(url)
            } label: {
                Text(primaryButtonTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(theme.warning)
                    .foregroundColor(.black)
                    .cornerRadius(30)
            }
        }
    }

    @ViewBuilder
    private var secondaryAction: some View {
        switch screenState {
        case .connected, .unavailable:
            SwiftUI.EmptyView()
        case .readyToEnable, .denied:
            NavigationLink(value: OnboardingStep.sleepSchedule) {
                Text("Continue without Apple Health")
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
            }
            .simultaneousGesture(TapGesture().onEnded {
                Analytics.track("Onboarding.AppleHealth.Skip.Tapped")
            })
        case .notDetermined:
            SwiftUI.EmptyView()
        }
    }
}

#Preview("Not Connected") {
    NavigationStack {
        AppleHealthOnboardingStepView(
            authorizationState: .notDetermined,
            isSyncEnabled: false,
            lastErrorMessage: nil,
            isConnecting: false,
            onConnect: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}

#Preview("Connected") {
    NavigationStack {
        AppleHealthOnboardingStepView(
            authorizationState: .authorized,
            isSyncEnabled: true,
            lastErrorMessage: nil,
            isConnecting: false,
            onConnect: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
