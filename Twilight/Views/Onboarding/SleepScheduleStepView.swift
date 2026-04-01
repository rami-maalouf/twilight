import SwiftUI
import TelemetryDeck

// MARK: - Step 2: Sleep Schedule
struct SleepScheduleStepView: View {
    @Binding var sleepTime: Date
    @Binding var wakeTime: Date
    var theme: AppTheme
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        ZStack {
            // Background
            theme.backgroundGradient
                .ignoresSafeArea()

            // Animated starfield
            StarfieldView(starCount: 35, showShootingStars: true)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                // Header
                VStack(spacing: 10) {
                    Text("Design your (realistic) ideal night")
                        .font(.title2)
                        .bold()
                        .foregroundColor(theme.textPrimary)

                    Text(
                        "Drag the knobs to adjust your sleep schedule."
                    )
                    .multilineTextAlignment(.center)
                    .foregroundColor(theme.textSecondary)
                }
                .fadeInSlide(delay: 0.0, slideOffset: 20, duration: 0.55)
                .padding(.top, 20)

                Spacer()

                // Circular Time Picker
                OnboardingCircularTimePicker(
                    sleepTime: $sleepTime,
                    wakeTime: $wakeTime,
                    theme: theme,
                    size: 260
                )
                .fadeInSlide(delay: 0.12, slideOffset: 24, duration: 0.6)
                .onChange(of: sleepTime) { _, _ in
                    Analytics.track("Onboarding.SleepSchedule.SleepTime.Changed")
                }
                .onChange(of: wakeTime) { _, _ in
                    Analytics.track("Onboarding.SleepSchedule.WakeTime.Changed")
                }

                // Time labels below the picker
                HStack(spacing: 40) {
                    timeLabel(
                        icon: "moon.fill",
                        color: Color(hex: "#7B68EE"),
                        label: "Sleep",
                        time: sleepTime
                    )
                    timeLabel(
                        icon: "sun.max.fill",
                        color: Color(hex: "#FFB347"),
                        label: "Wake",
                        time: wakeTime
                    )
                }
                .fadeInSlide(delay: 0.22, slideOffset: 18, duration: 0.55)
                .padding(.top, 8)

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
            Analytics.track("Onboarding.SleepSchedule.Viewed")
        }
    }

    private var actionArea: some View {
        NavigationLink(value: OnboardingStep.notifications) {
            HStack {
                Text("Continue")
                Image(systemName: "arrow.right")
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding()
            .background(theme.actionPrimary)
            .foregroundColor(.white)
            .cornerRadius(30)
        }
        .simultaneousGesture(TapGesture().onEnded {
            Analytics.track("Onboarding.SleepSchedule.Continue.Tapped")
        })
        .fadeInSlide(delay: 0.32, slideOffset: 18, duration: 0.5)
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

    // MARK: - Time Label

    private func timeLabel(
        icon: String,
        color: Color,
        label: String,
        time: Date
    ) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(color)
                Text(label)
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
            }

            Text(time, style: .time)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundColor(theme.textPrimary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(theme.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(color.opacity(0.2), lineWidth: 1)
                )
        )
    }

}

#Preview {
    @Previewable @State var sleepTime = Calendar.current.date(
        from: DateComponents(hour: 22, minute: 0)
    )!
    @Previewable @State var wakeTime = Calendar.current.date(
        from: DateComponents(hour: 7, minute: 0)
    )!

    NavigationStack {
        SleepScheduleStepView(
            sleepTime: $sleepTime,
            wakeTime: $wakeTime,
            theme: ThemeManager.shared.currentTheme(for: .dark)
        )
    }
    .preferredColorScheme(ThemeManager.shared.colorScheme)
}
