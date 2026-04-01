import SwiftUI
import TelemetryDeck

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

            // Animated starfield
            StarfieldView(starCount: 35, showShootingStars: true)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Hero Image
                Image("NFCBedstand")
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(height: 280)
                    .clipped()
                    .cornerRadius(24)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
                    .padding(.horizontal)
                    .padding(.top, 10)
                    .fadeInSlide(delay: 0.0, slideOffset: 20, duration: 0.55)

                Spacer().frame(height: 24)

                // Content
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Text("One-tap tracking")
                            .font(.title2)
                            .bold()
                            .foregroundColor(theme.textPrimary)

                        Text("Optional")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(theme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(theme.cardBackground)
                            .cornerRadius(6)
                    }

                    Text(
                        "Place an NFC tag on your nightstand. Tap your phone when you sleep and wake to automatically track your sleep (more automations coming soon)."
                    )
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundColor(theme.textSecondary)
                    .padding(.horizontal, 24)
                }
                .fadeInSlide(delay: 0.12, slideOffset: 22, duration: 0.55)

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
            Analytics.track("Onboarding.NFCSetup.Viewed")
        }
    }

    private var actionArea: some View {
        VStack(spacing: 16) {
            Button(action: {
                Analytics.track("Onboarding.NFCSetup.WriteTag.Tapped")
                onWrite()
            }) {
                HStack {
                    Image(systemName: scannedTag != nil ? "checkmark.circle.fill" : "wave.3.right")
                        .font(.title3)
                    Text(scannedTag != nil ? "NFC Tag Written!" : "Write NFC Tag")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(scannedTag != nil ? theme.success : theme.actionPrimary)
                .foregroundColor(scannedTag != nil ? .black : .white)
                .cornerRadius(30)
            }

            if scannedTag != nil {
                Button(action: {
                    Analytics.track("Onboarding.NFCSetup.Continue.Tapped")
                    onFinish()
                }) {
                    Text("Continue")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(theme.actionPrimary)
                        .foregroundColor(.white)
                        .cornerRadius(30)
                }
            } else {
                Button(action: {
                    Analytics.track("Onboarding.NFCSetup.Skip.Tapped")
                    onSkip()
                }) {
                    Text("I'll use the app instead")
                        .font(.subheadline)
                        .foregroundColor(theme.textSecondary)
                }
            }
        }
        .fadeInSlide(delay: 0.28, slideOffset: 18, duration: 0.5)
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
}

#Preview("No Tag Written") {
    NavigationStack {
        NFCSetupStepView(
            scannedTag: nil,
            onWrite: {},
            onFinish: {},
            onSkip: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}

#Preview("Tag Written") {
    NavigationStack {
        NFCSetupStepView(
            scannedTag: "ABC123",
            onWrite: {},
            onFinish: {},
            onSkip: {},
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
