import SwiftUI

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

                Text("A calmer way to track sleep")
                    .font(.largeTitle)
                    .bold()
                    .multilineTextAlignment(.center)
                    .foregroundColor(theme.textPrimary)

                Text(
                    "Most sleep apps track everything. Twilight tracks only what you need and can control: your sleep and wake times. That’s it."
                )
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(theme.textSecondary)
                .padding(.horizontal)

                // Trust badges
                HStack(spacing: 16) {
                    trustBadge(icon: "lock.open.fill", text: "Open source")
                    trustBadge(icon: "wifi.slash", text: "Works offline")
                    trustBadge(icon: "heart.fill", text: "No subscription")
                }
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

    private func trustBadge(icon: String, text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(theme.accent)
            Text(text)
                .font(.caption)
                .foregroundColor(theme.textSecondary)
        }
    }
}

#Preview {
    NavigationStack {
        WelcomeStepView(theme: ThemeManager.shared.currentTheme(for: .dark))
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
