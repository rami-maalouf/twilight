import SwiftUI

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

            VStack(spacing: 25) {
                Text("One-tap tracking")
                    .font(.title)
                    .bold()
                    .foregroundColor(theme.textPrimary)

                Text("Optional")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(theme.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(theme.cardBackground)
                    .cornerRadius(8)

                Text(
                    "Place an NFC tag on your nightstand. Just tap your phone when you sleep and wake—no need to open the app."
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
                        .cornerRadius(30)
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
                        Text("I'll use the app instead")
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
