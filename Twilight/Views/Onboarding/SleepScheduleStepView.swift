import SwiftUI

// MARK: - Step 2: Sleep Schedule
struct SleepScheduleStepView: View {
    @Binding var sleepTime: Date
    @Binding var wakeTime: Date
    var theme: AppTheme
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack(spacing: 24) {
                // Header
                VStack(spacing: 12) {
                    Text("Set your ideal times")
                        .font(.title)
                        .bold()
                        .foregroundColor(theme.textPrimary)

                    Text(
                        "Consistency is key to better rest. Pick your ideal times—we'll help you stick to them."
                    )
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundColor(theme.textSecondary)
                    .padding(.horizontal)
                }
                .padding(.top, 10)

                // Time Cards
                VStack(spacing: 16) {
                    // Bedtime Card
                    timeCard(
                        icon: "moon.fill",
                        iconColor: Color(hex: "#7B68EE"),
                        title: "Bedtime",
                        time: $sleepTime
                    )

                    // Wake Up Card
                    timeCard(
                        icon: "sun.max.fill",
                        iconColor: Color(hex: "#FFB347"),
                        title: "Wake up",
                        time: $wakeTime
                    )
                }
                .padding(.horizontal)

                // Sleep Duration Indicator
                let (hours, minutes) = sleepDuration
                let isHealthy = hours >= 7 && hours <= 9

                VStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "bed.double.fill")
                            .font(.system(size: 16))
                        Text("\(hours)h \(minutes)m")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                        Text("of sleep")
                            .font(.subheadline)
                            .foregroundColor(theme.textSecondary)
                    }
                    .foregroundColor(isHealthy ? theme.success : theme.warning)

                    Text(sleepQualityMessage(hours: hours))
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)
                }
                .padding(.vertical, 16)
                .padding(.horizontal, 24)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(theme.cardBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(
                                    isHealthy ? theme.success.opacity(0.3) : theme.warning.opacity(0.3),
                                    lineWidth: 1
                                )
                        )
                )
                .animation(.easeInOut(duration: 0.3), value: hours)

                Spacer()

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
                    .cornerRadius(15)
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
    }

    private func timeCard(icon: String, iconColor: Color, title: String, time: Binding<Date>) -> some View {
        HStack(spacing: 16) {
            // Icon container
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.2))
                    .frame(width: 56, height: 56)

                Image(systemName: icon)
                    .font(.system(size: 24))
                    .foregroundColor(iconColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)

                DatePicker(
                    title,
                    selection: time,
                    displayedComponents: .hourAndMinute
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .scaleEffect(1.1, anchor: .leading)
            }

            Spacer()
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(theme.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }

    private var sleepDuration: (hours: Int, minutes: Int) {
        let calendar = Calendar.current
        let startComponents = calendar.dateComponents([.hour, .minute], from: sleepTime)
        let endComponents = calendar.dateComponents([.hour, .minute], from: wakeTime)
        let startMinutes = (startComponents.hour ?? 0) * 60 + (startComponents.minute ?? 0)
        let endMinutes = (endComponents.hour ?? 0) * 60 + (endComponents.minute ?? 0)
        var diffMinutes = endMinutes - startMinutes
        if diffMinutes < 0 { diffMinutes += 24 * 60 }
        return (diffMinutes / 60, diffMinutes % 60)
    }

    private func sleepQualityMessage(hours: Int) -> String {
        switch hours {
        case 0..<6:
            return "Consider adding more sleep time"
        case 6..<7:
            return "Almost there! 7-9 hours is ideal"
        case 7...9:
            return "Perfect! This is the recommended amount"
        default:
            return "That's a lot of rest!"
        }
    }

    private func durationString(from start: Date, to end: Date) -> String {
        let calendar = Calendar.current
        let startComponents = calendar.dateComponents(
            [.hour, .minute],
            from: start
        )
        let endComponents = calendar.dateComponents(
            [.hour, .minute],
            from: end
        )
        let startMinutes =
            (startComponents.hour ?? 0) * 60 + (startComponents.minute ?? 0)
        let endMinutes =
            (endComponents.hour ?? 0) * 60 + (endComponents.minute ?? 0)
        var diffMinutes = endMinutes - startMinutes
        if diffMinutes < 0 { diffMinutes += 24 * 60 }
        let hours = diffMinutes / 60
        let minutes = diffMinutes % 60
        return minutes == 0 ? "\(hours) hr" : "\(hours) hr \(minutes) min"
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
