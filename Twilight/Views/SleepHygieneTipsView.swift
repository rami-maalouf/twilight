import SwiftUI

struct SleepHygieneTipsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var themeManager: ThemeManager

    private let sleepSettings = SleepSettings.shared

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    // Calculate times relative to optimal sleep time
    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }

    private func timeString(hoursBeforeSleep: Int) -> String {
        let calendar = Calendar.current
        let sleepTime = sleepSettings.optimalSleepTime

        if let adjustedTime = calendar.date(byAdding: .hour, value: -hoursBeforeSleep, to: sleepTime) {
            return timeFormatter.string(from: adjustedTime)
        }
        return ""
    }

    private var bedtimeString: String {
        timeFormatter.string(from: sleepSettings.optimalSleepTime)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your Wind-Down Routine")
                            .font(.title.bold())
                            .foregroundColor(theme.textPrimary)
                        Text("Follow this timeline for better sleep")
                            .font(.subheadline)
                            .foregroundColor(theme.textSecondary)
                    }
                    .padding(.bottom, 8)

                    // Timeline - left aligned
                    VStack(alignment: .leading, spacing: 0) {
                        TimelineItem(
                            time: "\(timeString(hoursBeforeSleep: 3)) (3 Hours Before)",
                            emoji: "🍽️",
                            color: .yellow,
                            items: [
                                "Finish your last meal",
                                "Switch to water only",
                                "No more caffeine or alcohol"
                            ],
                            isLast: false
                        )

                        TimelineItem(
                            time: "\(timeString(hoursBeforeSleep: 2)) (2 Hours Before)",
                            emoji: "💡",
                            color: .orange,
                            items: [
                                "Dim overhead lights & Switch to lamps or candles",
                                "Stop water intake",
                                "Enable night mode + blue light filters on devices"
                            ],
                            isLast: false
                        )

                        TimelineItem(
                            time: "\(timeString(hoursBeforeSleep: 1)) (1 Hour Before)",
                            emoji: "📵",
                            color: .purple,
                            items: [
                                "Stop all stimulating activities",
                                "Do something relaxing (read, stretch)",
                                "Keep your room between 17-20°C (63-68°F)"
                            ],
                            isLast: false
                        )

                        TimelineItem(
                            time: "\(bedtimeString) (Bedtime)",
                            emoji: "🛏️",
                            color: .indigo,
                            items: [
                                "Complete darkness",
                                "Quiet environment",
                                "Start the timer here ;)"
                            ],
                            isLast: true
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Why it matters
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Why This Works")
                            .font(.headline)
                            .foregroundColor(theme.textPrimary)

                        Text("Your body needs time to transition to sleep mode. Bright lights suppress melatonin, late meals keep your digestive system active, and screens stimulate your brain. Following this routine signals to your body that it's time to rest.")
                            .font(.subheadline)
                            .foregroundColor(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding()
                    .background(.ultraThinMaterial)
                    .cornerRadius(12)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(theme.backgroundGradient)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        Analytics.track("Settings.SleepTips.Dismissed")
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            Analytics.track("Settings.SleepTips.Viewed")
        }
    }
}

struct TimelineItem: View {
    let time: String
    let emoji: String
    let color: Color
    let items: [String]
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            // Timeline dot and line
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.2))
                        .frame(width: 44, height: 44)
                    Text(emoji)
                        .font(.title2)
                }

                if !isLast {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 44)

            // Content
            VStack(alignment: .leading, spacing: 8) {
                Text(time)
                    .font(.headline)
                    .foregroundColor(color)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(items, id: \.self) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Text("•")
                                .foregroundColor(.secondary)
                            Text(item)
                                .font(.subheadline)
                                .foregroundColor(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.bottom, 20)
            }

            Spacer(minLength: 0)
        }
    }
}

#Preview {
    SleepHygieneTipsView()
        .environmentObject(ThemeManager.shared)
}
