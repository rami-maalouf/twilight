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

            VStack(spacing: 25) {
                Text("Setup NFC Tag")
                    .font(.title)
                    .bold()
                    .foregroundColor(theme.textPrimary)

                Text(
                    "Write to your NFC tag to control sleep mode. Tap 'Write' and hold your iPhone near a tag."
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
                        .cornerRadius(10)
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
                        Text("Skip & Use Manual Controls")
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
