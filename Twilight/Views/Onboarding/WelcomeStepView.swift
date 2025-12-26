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

#Preview {
    NavigationStack {
        WelcomeStepView(theme: ThemeManager.shared.currentTheme(for: .dark))
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
