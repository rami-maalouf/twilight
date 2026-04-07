import SwiftUI
import TelemetryDeck

struct DemoSleepDataStepView: View {
    let isImporting: Bool
    let onExplore: () -> Void
    let onSkip: () -> Void
    let theme: AppTheme

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            StarfieldView(starCount: 35, showShootingStars: true)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 20) {
                    iconHero
                        .fadeInSlide(delay: 0.0, slideOffset: 20, duration: 0.55)

                    VStack(spacing: 8) {
                        Text(DemoSleepDataPreset.active.onboardingTitle)
                            .font(.title2.bold())
                            .foregroundColor(theme.textPrimary)
                            .multilineTextAlignment(.center)

                        Text(DemoSleepDataPreset.active.onboardingDescription)
                            .font(.body)
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .fadeInSlide(delay: 0.1, slideOffset: 20, duration: 0.55)

                    detailCard
                        .fadeInSlide(delay: 0.22, slideOffset: 24, duration: 0.55)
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
            Analytics.track("Onboarding.DemoData.Viewed")
        }
    }

    private var iconHero: some View {
        ZStack {
            Circle()
                .fill(theme.actionPrimary.opacity(0.22))
                .frame(width: 96, height: 96)

            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(theme.actionPrimary)
        }
    }

    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Why try it?")
                .font(.headline)
                .foregroundColor(theme.textPrimary)

            detailRow(
                icon: "sparkles",
                text: "See Twilight with real charts and trends right away"
            )
//            detailRow(
//                icon: "square.text.square",
//                text: "Browse a full sleep log instead of starting from a blank slate"
//            )
            detailRow(
                icon: "chart.bar.xaxis",
                text: "Get a feel for Twilight's insights before tracking your own nights"
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(theme.cardBackground.opacity(0.72))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var actionArea: some View {
        VStack(spacing: 14) {
            Button(action: {
                Analytics.track("Onboarding.DemoData.Explore.Tapped")
                onExplore()
            }) {
                HStack(spacing: 10) {
                    if isImporting {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.headline)
                    }

                    Text(
                        isImporting
                            ? DemoSleepDataPreset.active.loadingButtonTitle
                            : DemoSleepDataPreset.active.exploreButtonTitle
                    )
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(theme.actionPrimary)
                .foregroundColor(.white)
                .cornerRadius(30)
            }
            .disabled(isImporting)

            Button(action: {
                Analytics.track("Onboarding.DemoData.Skip.Tapped")
                onSkip()
            }) {
                Text("Skip for now")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(theme.textSecondary)
            }
            .disabled(isImporting)
        }
        .fadeInSlide(delay: 0.34, slideOffset: 18, duration: 0.5)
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

    private func detailRow(icon: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(theme.actionPrimary)

            Text(text)
                .font(.subheadline)
                .foregroundColor(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }
}

#Preview {
    NavigationStack {
        DemoSleepDataStepView(
            isImporting: false,
            onExplore: {},
            onSkip: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
