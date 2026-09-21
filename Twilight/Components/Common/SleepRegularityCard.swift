import SwiftUI

struct SleepRegularityCard: View {
    let result: SleepRegularityResult
    @State private var showingExplanation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sleep Regularity Index")
                        .font(.headline)
                    Text("Estimated from your sleep logs")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showingExplanation = true
                } label: {
                    Image(systemName: "info.circle")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("About Sleep Regularity Index")
            }

            if let score = result.score {
                Text(score, format: .number.precision(.fractionLength(0)))
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .accessibilityLabel("Sleep Regularity Index: \(Int(score.rounded()))")
                Text("100 means your sleep timing repeats each day. Higher scores mean more regular timing.")
                    .font(.subheadline)
                Text("Based on \(result.comparisonDays) adjacent-day comparisons in this period.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Building your baseline")
                    .font(.title3.weight(.semibold))
                Text("Log at least 7 consecutive days of sleep to see your estimate. Days finish at noon.")
                    .font(.subheadline)
                Text("\(result.comparisonDays) of 6 adjacent-day comparisons available")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityIdentifier("metrics.sleepRegularityIndex")
        .sheet(isPresented: $showingExplanation) {
            MetricsExplanationView()
        }
    }
}
