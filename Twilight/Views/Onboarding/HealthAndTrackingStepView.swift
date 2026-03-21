import SwiftUI
import TelemetryDeck

struct HealthAndTrackingStepView: View {
    let authorizationState: HealthKitSleepSyncManager.AuthorizationState
    let lastErrorMessage: String?
    let isConnecting: Bool
    let onConnect: () -> Void
    let theme: AppTheme

    @Environment(\.colorScheme) private var colorScheme

    private var controlCenterCopy: String {
        if #available(iOS 18.0, *) {
            return "Use NFC, manual logs, Shortcuts, or Control Center to start and stop sleep in seconds."
        } else {
            return "Use NFC, manual logs, or Shortcuts to start and stop sleep in seconds."
        }
    }

    private var healthStatusText: String? {
        switch authorizationState {
        case .authorized:
            return "Apple Health connected. Twilight will sync completed sleep sessions there."
        case .denied, .unavailable:
            return lastErrorMessage ?? authorizationState.summary
        case .notDetermined:
            return lastErrorMessage
        }
    }

    private var healthStatusColor: Color {
        switch authorizationState {
        case .authorized:
            return theme.success
        case .denied, .unavailable:
            return theme.warning
        case .notDetermined:
            return theme.textSecondary
        }
    }

    private var primaryButtonLabel: String {
        switch authorizationState {
        case .authorized:
            return "Continue"
        case .unavailable:
            return "Continue"
        case .denied:
            return "Continue without Apple Health"
        case .notDetermined:
            return isConnecting ? "Connecting..." : "Connect Apple Health"
        }
    }

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            StarfieldView(starCount: 38, showShootingStars: true)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        hero
                        metricsCard
                        trackingCard
                        healthCard
                    }
                    .padding(.horizontal)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                }

                actionArea
                    .padding(.horizontal)
                    .padding(.bottom, 30)
                    .padding(.top, 12)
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
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .onAppear {
            Analytics.track("Onboarding.FeatureOverview.Viewed")
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(theme.actionPrimary.opacity(0.18))
                        .frame(width: 56, height: 56)

                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 26))
                        .foregroundColor(theme.actionPrimary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Twilight goes way beyond a simple sleep timer")
                        .font(.title2)
                        .bold()
                        .foregroundColor(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Track your nights, learn your patterns, and log sleep from whatever flow fits your routine.")
                        .font(.subheadline)
                        .foregroundColor(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(20)
        .background(cardBackground(glow: theme.actionPrimary))
    }

    private var metricsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                icon: "chart.xyaxis.line",
                title: "Sleep metrics you can actually use",
                subtitle: "Twilight already tracks the deeper signals behind better sleep, not just bedtime and wake time."
            )

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10),
                ],
                spacing: 10
            ) {
                metricChip(title: "Average Duration", icon: "clock.fill", color: .green)
                metricChip(title: "Goal Hit Rate", icon: "target", color: .orange)
                metricChip(title: "Bedtime Consistency", icon: "moon.fill", color: .indigo)
                metricChip(title: "Wake Consistency", icon: "sunrise.fill", color: .yellow)
                metricChip(title: "Regularity Score", icon: "waveform.path.ecg", color: .teal)
                metricChip(title: "Sleep Debt / Credit", icon: "scale.3d", color: .pink)
            }
        }
        .padding(20)
        .background(cardBackground(glow: .teal))
    }

    private var trackingCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                icon: "sparkles.rectangle.stack.fill",
                title: "Track sleep your way",
                subtitle: "Pick the input flow that feels natural instead of forcing yourself into one rigid tracker."
            )

            VStack(spacing: 12) {
                featureRow(
                    icon: "pencil.and.list.clipboard",
                    color: theme.actionPrimary,
                    title: "Manual logs",
                    subtitle: "Add or edit nights directly in the app whenever you want precise control."
                )
                featureRow(
                    icon: "wave.3.right",
                    color: Color(hex: "#AF52DE"),
                    title: "NFC tap tracking",
                    subtitle: "Tap your nightstand tag to start sleep and tap again when you wake."
                )
                featureRow(
                    icon: "bolt.fill",
                    color: Color(hex: "#FFB347"),
                    title: "Shortcuts and quick controls",
                    subtitle: controlCenterCopy
                )
            }
        }
        .padding(20)
        .background(cardBackground(glow: Color(hex: "#AF52DE")))
    }

    private var healthCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "heart.text.square.fill")
                    .font(.title3)
                    .foregroundColor(.red)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("Apple Health")
                            .font(.headline)
                            .foregroundColor(theme.textPrimary)

                        Text("Optional")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(theme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(theme.cardBackground.opacity(0.75))
                            .cornerRadius(6)
                    }

                    Text("Connect Apple Health so Twilight can sync completed sleep sessions there automatically.")
                        .font(.subheadline)
                        .foregroundColor(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ViewThatFits(in: .vertical) {
                HStack(spacing: 12) {
                    benefitPill("Private")
                    benefitPill("Sleep sessions only")
                    benefitPill("Skip anytime")
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        benefitPill("Private")
                        benefitPill("Sleep sessions only")
                    }

                    benefitPill("Skip anytime")
                }
            }

            if let healthStatusText {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: authorizationState == .authorized ? "checkmark.circle.fill" : "info.circle.fill")
                        .foregroundColor(healthStatusColor)
                        .padding(.top, 1)

                    Text(healthStatusText)
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(theme.cardBackground.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(healthStatusColor.opacity(0.25), lineWidth: 1)
                )
                .cornerRadius(14)
            }
        }
        .padding(20)
        .background(cardBackground(glow: .red))
    }

    private var actionArea: some View {
        VStack(spacing: 14) {
            switch authorizationState {
            case .authorized, .denied, .unavailable:
                NavigationLink(value: OnboardingStep.sleepSchedule) {
                    HStack {
                        if authorizationState == .authorized {
                            Image(systemName: "checkmark.circle.fill")
                        } else if authorizationState == .denied {
                            Image(systemName: "arrow.right.circle.fill")
                        }
                        Text(primaryButtonLabel)
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(authorizationState == .authorized ? theme.success : theme.actionPrimary)
                    .foregroundColor(authorizationState == .authorized ? .black : .white)
                    .cornerRadius(30)
                }
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track("Onboarding.FeatureOverview.Continue.Tapped")
                })
            case .notDetermined:
                Button(action: {
                    Analytics.track("Onboarding.FeatureOverview.ConnectAppleHealth.Tapped")
                    onConnect()
                }) {
                    HStack(spacing: 10) {
                        if isConnecting {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "heart.fill")
                        }
                        Text(primaryButtonLabel)
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(theme.actionPrimary)
                    .foregroundColor(.white)
                    .cornerRadius(30)
                }
                .disabled(isConnecting)
            }

            if authorizationState == .notDetermined {
                NavigationLink(value: OnboardingStep.sleepSchedule) {
                    Text("Skip for now")
                        .font(.subheadline)
                        .foregroundColor(theme.textSecondary)
                }
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track("Onboarding.FeatureOverview.SkipAppleHealth.Tapped")
                })
            }
        }
    }

    private func sectionHeader(icon: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .foregroundColor(theme.actionPrimary)
                Text(title)
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)
            }

            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func metricChip(title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.system(size: 15, weight: .semibold))

            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(theme.cardBackground.opacity(0.6))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(color.opacity(0.16), lineWidth: 1)
        )
        .cornerRadius(14)
    }

    private func featureRow(
        icon: String,
        color: Color,
        title: String,
        subtitle: String
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.16))
                    .frame(width: 42, height: 42)

                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(color)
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

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(theme.cardBackground.opacity(0.5))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .cornerRadius(16)
    }

    private func benefitPill(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundColor(theme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(theme.cardBackground.opacity(0.65))
            .cornerRadius(999)
    }

    private func cardBackground(glow: Color) -> some View {
        RoundedRectangle(cornerRadius: 24)
            .fill(theme.cardBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(glow.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: glow.opacity(0.12), radius: 18, x: 0, y: 12)
    }
}

#Preview("Health Not Determined") {
    NavigationStack {
        HealthAndTrackingStepView(
            authorizationState: .notDetermined,
            lastErrorMessage: nil,
            isConnecting: false,
            onConnect: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}

#Preview("Health Authorized") {
    NavigationStack {
        HealthAndTrackingStepView(
            authorizationState: .authorized,
            lastErrorMessage: nil,
            isConnecting: false,
            onConnect: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
