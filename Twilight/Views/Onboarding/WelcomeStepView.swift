import SwiftUI

// MARK: - Step 1: Welcome
struct WelcomeStepView: View {
    var theme: AppTheme

    // Entrance animation states
    @State private var showMoon = false
    @State private var showTitle = false
    @State private var showSubtitle = false
    @State private var showBadges = false
    @State private var showButton = false

    var body: some View {
        ZStack {
            // Background gradient
            theme.backgroundGradient
                .ignoresSafeArea()

            // Animated starfield layer
            StarfieldView(starCount: 45, showShootingStars: true)
                .ignoresSafeArea()

            VStack(spacing: 30) {
                Spacer()

                // Glowing moon with breathing animation
                GlowingMoonView(accentColor: theme.accent, size: 100)
                    .opacity(showMoon ? 1 : 0)
                    .scaleEffect(showMoon ? 1 : 0.8)

                Text("A calmer way to track sleep")
                    .font(.largeTitle)
                    .bold()
                    .multilineTextAlignment(.center)
                    .foregroundColor(theme.textPrimary)
                    .opacity(showTitle ? 1 : 0)
                    .offset(y: showTitle ? 0 : 20)

                Text(
                    "Most sleep apps track everything. Twilight tracks only what you need and can control: your sleep and wake times. That's it."
                )
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(theme.textSecondary)
                .padding(.horizontal)
                .opacity(showSubtitle ? 1 : 0)
                .offset(y: showSubtitle ? 0 : 15)

                // Trust badges
                HStack(spacing: 16) {
                    trustBadge(icon: "lock.open.fill", text: "Open source")
                    trustBadge(icon: "wifi.slash", text: "Works offline")
                    trustBadge(icon: "heart.fill", text: "No subscription")
                }
                .padding(.horizontal)
                .opacity(showBadges ? 1 : 0)
                .offset(y: showBadges ? 0 : 10)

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
                .opacity(showButton ? 1 : 0)
                .offset(y: showButton ? 0 : 20)
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            startEntranceAnimation()
        }
    }

    private func startEntranceAnimation() {
        // Staggered entrance animations for polish
        withAnimation(.easeOut(duration: 0.8)) {
            showMoon = true
        }

        withAnimation(.easeOut(duration: 0.6).delay(0.3)) {
            showTitle = true
        }

        withAnimation(.easeOut(duration: 0.6).delay(0.5)) {
            showSubtitle = true
        }

        withAnimation(.easeOut(duration: 0.5).delay(0.7)) {
            showBadges = true
        }

        withAnimation(.easeOut(duration: 0.5).delay(0.9)) {
            showButton = true
        }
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
