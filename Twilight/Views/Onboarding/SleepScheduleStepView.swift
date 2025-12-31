import SwiftUI
import TelemetryDeck

// MARK: - Step 2: Sleep Schedule
struct SleepScheduleStepView: View {
    @Binding var sleepTime: Date
    @Binding var wakeTime: Date
    var theme: AppTheme
    @Environment(\.colorScheme) var colorScheme

    // Entrance animation states
    @State private var showHeader = false
    @State private var showPicker = false
    @State private var showButton = false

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
                .opacity(showHeader ? 1 : 0)
                .offset(y: showHeader ? 0 : -20)
                .padding(.top, 20)

                Spacer()

                // Circular Time Picker
                OnboardingCircularTimePicker(
                    sleepTime: $sleepTime,
                    wakeTime: $wakeTime,
                    theme: theme,
                    size: 260
                )
                .opacity(showPicker ? 1 : 0)
                .scaleEffect(showPicker ? 1 : 0.9)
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
                .opacity(showPicker ? 1 : 0)
                .padding(.top, 8)

                Spacer()

                // Continue button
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
                .padding(.horizontal)
                .padding(.bottom, 30)
                .opacity(showButton ? 1 : 0)
                .offset(y: showButton ? 0 : 20)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .onAppear {
            Analytics.track("Onboarding.SleepSchedule.Viewed")
            startEntranceAnimations()
        }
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

    // MARK: - Animations

    private func startEntranceAnimations() {
        withAnimation(.easeOut(duration: 0.6)) {
            showHeader = true
        }

        withAnimation(.easeOut(duration: 0.8).delay(0.2)) {
            showPicker = true
        }

        withAnimation(.easeOut(duration: 0.5).delay(0.5)) {
            showButton = true
        }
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
