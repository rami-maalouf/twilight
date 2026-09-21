import SwiftUI

struct MetricsExplanationView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Intro
                    Text("Understanding Your Data")
                        .font(.title2)
                        .bold()
                        .foregroundColor(theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text("We believe in transparency. Here's exactly how we calculate your sleep metrics so you know what you're tracking.")
                        .font(.body)
                        .foregroundColor(theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Divider()
                        .background(Color.white.opacity(0.2))

                    MetricExplanationItem(
                        icon: "moon.zzz.fill",
                        title: "Sleep Regularity Index (SRI)",
                        definition: "How often your sleep or wake state matches 24 hours later. 100 means identical timing; 0 means half the compared time matches. Negative scores are possible. This measures timing, not whether you get enough sleep.",
                        calculation: "SRI = 200 × matching fraction − 100.\n\nThe line shows SRI for the selected 7, 14, or 28 completed days ending on each date. It combines 6, 13, or 27 comparisons, respectively, of sleep/wake states exactly 24 hours apart. The faint bars show those individual day-to-day comparisons.\n\nDays run noon to noon in your current time zone. A rolling point needs every adjacent-day comparison in its selected window. Missing logs and daylight-saving transition days leave gaps. Changing 90D to All changes the visible history, not the calculation window.\n\nTwilight treats logged sessions, including naps, as sleep and the rest of a recorded day as awake. It cannot detect unlogged naps or awakenings within a session, including imported Apple Health sleep envelopes. Days without logs are unknown. Sessions over 24 hours are excluded. This is a log-based estimate; the selected duration is a display window, not a clinical threshold.",
                        theme: theme
                    )

                    Link("Read the original SRI research", destination: URL(string: "https://www.nature.com/articles/s41598-017-03171-4")!)
                        .font(.subheadline)

                    // 1. average sleep
                    MetricExplanationItem(
                        icon: "clock.fill",
                        title: "Average Sleep",
                        definition: "The average duration of your sleep sessions over the selected period.",
                        calculation: "Total sleep hours ÷ Number of tracked nights",
                        theme: theme
                    )

                    // 2. Sleep Consistency
                    MetricExplanationItem(
                        icon: "bed.double.fill",
                        title: "Sleep Consistency",
                        definition: "How consistent your bedtime is relative to your average bedtime.",
                        calculation: "We calculate the standard deviation of your bedtimes. You lose 40 points for every hour of deviation from your average.",
                        theme: theme
                    )

                    // 3. Wake Consistency
                    MetricExplanationItem(
                        icon: "sun.max.fill",
                        title: "Wake Consistency",
                        definition: "How consistent your wake-up time is relative to your average wake-up time.",
                        calculation: "Similar to sleep consistency, we look at the deviation of your wake times. 40 points deducted per hour of deviation.",
                        theme: theme
                    )

                    // 4. Accuracy
                    MetricExplanationItem(
                        icon: "target",
                        title: "Accuracy",
                        definition: "How closely you are adhering to your set Goal Times.",
                        calculation: "We measure the difference between your actual times and your goal times. You lose 30 points for every hour of difference (averaged between sleep and wake).",
                        theme: theme
                    )
                }
                .padding()
            }
            .background(theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Analytics Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        Analytics.track("Metrics.Guide.Dismissed")
                        dismiss()
                    }
                    .font(.headline)
                    .foregroundColor(theme.actionPrimary)
                }
            }
        }
        .onAppear {
            Analytics.track("Metrics.Guide.Viewed")
        }
    }
}

struct MetricExplanationItem: View {
    let icon: String
    let title: String
    let definition: String
    let calculation: String
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(theme.actionPrimary)
                    .frame(width: 32, height: 32)
                    .background(theme.actionPrimary.opacity(0.1))
                    .clipShape(Circle())

                Text(title)
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("What is it?")
                    .font(.caption)
                    .bold()
                    .foregroundColor(theme.textSecondary)
                    .textCase(.uppercase)

                Text(definition)
                    .font(.subheadline)
                    .foregroundColor(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("How it's calculated")
                    .font(.caption)
                    .bold()
                    .foregroundColor(theme.textSecondary)
                    .textCase(.uppercase)
                    .padding(.top, 4)

                Text(calculation)
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.2))
                    .cornerRadius(8)
            }
            .padding(.leading, 44) // Align with text start (32 + 12)
        }
        .padding(16)
        .background(Color.white.opacity(0.05))
        .cornerRadius(16)
    }
}
