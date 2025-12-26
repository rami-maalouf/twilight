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

            VStack(spacing: 30) {
                Text("Your Sleep Schedule")
                    .font(.title)
                    .bold()
                    .foregroundColor(theme.textPrimary)

                Text(
                    "Set your ideal sleep and wake times. You can always change this later in settings."
                )
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(theme.textSecondary)
                .padding(.horizontal)

                VStack(spacing: 20) {
                    HStack {
                        VStack(alignment: .leading) {
                            Label("Bedtime", systemImage: "moon.fill")
                                .foregroundColor(theme.actionPrimary)
                                .font(.headline)
                            DatePicker(
                                "Bedtime",
                                selection: $sleepTime,
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            .datePickerStyle(.compact)
                            .background(theme.cardBackground)
                            .cornerRadius(10)
                        }

                        Spacer()

                        VStack(alignment: .leading) {
                            Label("Wake Up", systemImage: "sun.max.fill")
                                .foregroundColor(theme.actionPrimary)
                                .font(.headline)
                            DatePicker(
                                "Wake Up",
                                selection: $wakeTime,
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            .datePickerStyle(.compact)
                            .background(theme.cardBackground)
                            .cornerRadius(10)
                        }
                    }
                    .padding(.horizontal)

                    let durationString = durationString(
                        from: sleepTime,
                        to: wakeTime
                    )

                    HStack {
                        Image(systemName: "clock")
                        Text("Sleep Goal: \(durationString)")
                    }
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(theme.textPrimary)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(
                        Capsule()
                            .fill(theme.cardBackground)
                    )
                }
                .padding()

                Spacer()

                NavigationLink(value: OnboardingStep.notifications) {
                    HStack {
                        Text("Set Schedule")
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
            .padding(.top, 20)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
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
