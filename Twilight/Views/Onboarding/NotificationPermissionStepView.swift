import SwiftUI
import TelemetryDeck

// MARK: - Step 3: Notification Permission
struct NotificationPermissionStepView: View {
    var isAuthorized: Bool
    var onRequestPermission: () -> Void
    var theme: AppTheme
    @Environment(\.colorScheme) var colorScheme

    private let contentMaxWidth: CGFloat = 640

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            // Animated starfield
            StarfieldView(starCount: 35, showShootingStars: true)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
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
                            "Remember, sleep is not the end of today, it's the beginning of tomorrow."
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
                    .fadeInSlide(delay: 0.0, slideOffset: 22, duration: 0.55)

                    VStack(spacing: 8) {
                        Text("Regain control of your sleep schedule")
                            .font(.title2)
                            .bold()
                            .foregroundColor(theme.textPrimary)
                            .multilineTextAlignment(.center)

                        Text(
                            "Consistency is key to better rest. Enable notifications so we can intelligently nudge you towards good sleeping habits"
                        )
                        .font(.body)
                        .foregroundColor(theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 10)
                    .fadeInSlide(delay: 0.1, slideOffset: 20, duration: 0.55)

                    // Feature List
                    VStack(spacing: 12) {
                        featureRow(
                            icon: "bell.fill",
                            color: theme.actionPrimary,
                            title: "Bedtime nudges",
                            subtitle: "Meaningful reminders to maximize your sleep quality."
                        )
                        featureRow(
                            icon: "chart.bar.fill",
                            color: theme.actionPrimary,
                            title: "Weekly insights",
                            subtitle: "Simple summaries of your sleep consistency."
                        )
                        featureRow(
                            icon: "exclamationmark.triangle.fill",
                            color: theme.actionPrimary,
                            title: "Only when needed",
                            subtitle: "We won't spam you with notifications."
                        )
                    }
                    .fadeInSlide(delay: 0.22, slideOffset: 24, duration: 0.55)
                }
                .frame(maxWidth: contentMaxWidth)
                .padding(.horizontal)
                .padding(.top, 20)
                .padding(.bottom, 140)
                .frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .bottom) {
            actionArea
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .onAppear {
            Analytics.track("Onboarding.Notifications.Viewed")
        }
    }

    private var actionArea: some View {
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
                    .foregroundColor(.black)
                    .cornerRadius(30)
                }
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track("Onboarding.Notifications.Continue.Tapped")
                })
            } else {
                Button(action: {
                    Analytics.track("Onboarding.Notifications.TurnOn.Tapped")
                    onRequestPermission()
                }) {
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
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track("Onboarding.Notifications.MaybeLater.Tapped")
                })
            }
        }
        .frame(maxWidth: contentMaxWidth)
        .fadeInSlide(delay: 0.34, slideOffset: 18, duration: 0.5)
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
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

#Preview("Not Authorized") {
    NavigationStack {
        NotificationPermissionStepView(
            isAuthorized: false,
            onRequestPermission: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}

#Preview("Authorized") {
    NavigationStack {
        NotificationPermissionStepView(
            isAuthorized: true,
            onRequestPermission: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
