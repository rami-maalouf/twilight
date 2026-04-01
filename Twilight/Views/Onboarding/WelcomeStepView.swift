import SwiftUI
import TelemetryDeck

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

                // Trust promises - animated cards
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        trustCard(icon: "dollarsign", title: "No subscription", color: Color(hex: "#4CD964"), delay: 0)
                        trustCard(icon: "mic.slash.fill", title: "No recording", color: Color(hex: "#AF52DE"), delay: 0.1)
                    }
                    HStack(spacing: 10) {
                        trustCard(icon: "iphone.slash", title: "100% offline", color: Color(hex: "#5AC8FA"), delay: 0.2)
                        trustCard(icon: "heart.text.square.fill", title: "Apple Health sync", color: Color(hex: "#FF5A5F"), delay: 0.3)
                    }
                }
                .padding(.horizontal, 20)
                .opacity(showBadges ? 1 : 0)

                Spacer()

                NavigationLink(value: OnboardingStep.featureOverview) {
                    Text("Get Started")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(theme.actionPrimary)
                        .foregroundColor(.white)
                        .cornerRadius(30)
                }
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track("Onboarding.Welcome.GetStarted.Tapped")
                })
                .padding(.horizontal)
                .padding(.bottom, 12)
                .opacity(showButton ? 1 : 0)
                .offset(y: showButton ? 0 : 20)
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            Analytics.track("Onboarding.Welcome.Viewed")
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

        withAnimation(.easeOut(duration: 0.5).delay(1.1)) {
            showButton = true
        }
    }

    @State private var cardAnimations: [Int: Bool] = [:]

    private func trustCard(icon: String, title: String, color: Color, delay: Double) -> some View {
        let cardIndex = icon.hashValue
        let isAnimated = cardAnimations[cardIndex] ?? false

        return HStack(spacing: 10) {
            ZStack {
                // Glow behind icon
                Circle()
                    .fill(color.opacity(0.3))
                    .frame(width: 32, height: 32)
                    .blur(radius: isAnimated ? 8 : 4)

                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(color)
            }

            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(theme.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(color.opacity(isAnimated ? 0.4 : 0.15), lineWidth: 1)
                )
        )
        .scaleEffect(isAnimated ? 1.0 : 0.95)
        .opacity(isAnimated ? 1 : 0)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8 + delay) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    cardAnimations[cardIndex] = true
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        WelcomeStepView(theme: ThemeManager.shared.currentTheme(for: .dark))
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
