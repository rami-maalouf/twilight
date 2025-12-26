import FamilyControls
import SwiftUI

// MARK: - Legacy: App Blocking Step (not currently used in onboarding)
struct AppBlockingInfoStep: View {
    @Binding var selection: FamilyActivitySelection
    var isAuthorized: Bool
    var onRequestAuthorization: () -> Void
    var onNext: () -> Void
    var theme: AppTheme

    // Internal state to track if we should show the picker
    @State private var showPicker = false

    var body: some View {
        VStack(spacing: 30) {
            Text("Block Distractions")
                .font(.title)
                .bold()
                .foregroundColor(theme.textPrimary)

            Text(
                "Select apps that keep you awake. We'll block them during your sleep schedule."
            )
            .font(.body)
            .multilineTextAlignment(.center)
            .foregroundColor(theme.textSecondary)

            VStack(spacing: 15) {
                if !isAuthorized {
                    Button(action: onRequestAuthorization) {
                        HStack {
                            Image(systemName: "lock.shield")
                            Text("Authorize Screen Time")
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(theme.warning)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }
                }

                Button(action: { showPicker = true }) {
                    HStack {
                        Image(systemName: "square.grid.2x2")
                        Text("Select Apps to Block")
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(theme.cardBackground)
                    .foregroundColor(theme.textPrimary)
                    .cornerRadius(10)
                }
                .familyActivityPicker(
                    isPresented: $showPicker,
                    selection: $selection
                )
            }

            Spacer()

            Button(action: onNext) {
                Text(
                    selection.categoryTokens.isEmpty
                        && selection.applicationTokens.isEmpty
                        && selection.webDomainTokens.isEmpty ? "Skip" : "Next"
                )
                .frame(maxWidth: .infinity)
                .padding()
                .background(theme.actionPrimary)
                .foregroundColor(.white)
                .cornerRadius(15)
            }
        }
    }
}

#Preview {
    @Previewable @State var selection = FamilyActivitySelection()

    AppBlockingInfoStep(
        selection: $selection,
        isAuthorized: false,
        onRequestAuthorization: {},
        onNext: {},
        theme: ThemeManager.shared.currentTheme(for: .dark)
    )
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
