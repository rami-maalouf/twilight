import Charts
import SwiftUI

struct SleepRegularityCard: View {
    let series: [SleepRegularityPoint]
    @Environment(\.colorScheme) private var colorScheme
    @State private var showingExplanation = false
    @State private var selectedDate: Date?

    private var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private var selectedPoint: SleepRegularityPoint? {
        guard let selectedDate else { return series.last }
        return series.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }

    private var weekChange: Double? {
        guard let point = selectedPoint, let score = point.rollingScore,
              let previousDate = Calendar.current.date(byAdding: .day, value: -7, to: point.date),
              let previous = series.first(where: { $0.date == previousDate })?.rollingScore else { return nil }
        return score - previous
    }

    private var scoreDomain: ClosedRange<Double> {
        let values = series.flatMap { [$0.dayToDayScore, $0.rollingScore].compactMap { $0 } }
        let minimum = values.min() ?? 0
        return min(0, floor(minimum / 25) * 25)...100
    }

    private var hasComparisons: Bool { series.contains { $0.dayToDayScore != nil } }

    private var windowLabel: String {
        guard let end = selectedPoint?.date,
              let firstDay = Calendar.current.date(byAdding: .day, value: -6, to: end) else {
            return "Waiting for completed sleep days"
        }
        return "\(firstDay.formatted(.dateTime.month(.abbreviated).day())) - \(end.formatted(.dateTime.month(.abbreviated).day()))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sleep Regularity Index")
                        .font(.headline)
                        .foregroundStyle(theme.textPrimary)
                    Text("Estimated from your sleep logs")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer(minLength: 0)
                Button {
                    showingExplanation = true
                } label: {
                    Image(systemName: "info.circle")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("About Sleep Regularity Index")
            }

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(selectedPoint?.rollingScore.map { String(Int($0.rounded())) } ?? "-")
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(theme.actionPrimary)
                    .accessibilityIdentifier("metrics.sri.score")
                VStack(alignment: .leading, spacing: 2) {
                    Text("7-day rolling SRI")
                        .font(.subheadline.weight(.semibold))
                    Text(windowLabel)
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                        .accessibilityIdentifier("metrics.sri.window")
                }
                Spacer(minLength: 0)
                if let change = weekChange {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%+.0f pts", change))
                            .font(.subheadline.monospacedDigit())
                        Text("vs last week")
                            .font(.caption2)
                    }
                    .foregroundStyle(theme.textSecondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(Int(change.rounded())) points versus one week earlier")
                }
            }

            if hasComparisons {
                Chart {
                    ForEach(series) { point in
                        if let score = point.dayToDayScore {
                            BarMark(
                                x: .value("Date", point.date, unit: .day),
                                y: .value("Day-to-day agreement", score),
                                width: .ratio(0.7)
                            )
                                .foregroundStyle(theme.textSecondary.opacity(0.25))
                        }
                        if let score = point.rollingScore {
                            LineMark(
                                x: .value("Date", point.date),
                                y: .value("7-day SRI", score),
                                series: .value("Continuous period", point.segment)
                            )
                            .foregroundStyle(theme.actionPrimary)
                            .lineStyle(StrokeStyle(lineWidth: 3))
                            .interpolationMethod(.linear)
                            PointMark(x: .value("Date", point.date), y: .value("7-day SRI", score))
                                .foregroundStyle(theme.actionPrimary)
                                .symbolSize(10)
                        }
                    }
                    if let point = selectedPoint {
                        RuleMark(x: .value("Selected date", point.date))
                            .foregroundStyle(theme.textSecondary.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        if let score = point.rollingScore {
                            PointMark(x: .value("Date", point.date), y: .value("Selected SRI", score))
                                .foregroundStyle(theme.actionPrimary)
                                .symbolSize(60)
                        }
                    }
                }
                .chartXSelection(value: $selectedDate)
                .chartGesture { proxy in
                    DragGesture(minimumDistance: 0)
                        .onChanged { proxy.selectXValue(at: $0.location.x) }
                        .onEnded { proxy.selectXValue(at: $0.location.x) }
                }
                .chartYScale(domain: scoreDomain)
                .chartYAxis { AxisMarks(position: .leading) }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: .dateTime.month().day())
                    }
                }
                .frame(height: 210)
                .accessibilityIdentifier("metrics.sri.chart")

                HStack(spacing: 16) {
                    Label("7-day SRI", systemImage: "waveform.path")
                        .foregroundStyle(theme.actionPrimary)
                    Label("Day-to-day", systemImage: "chart.bar.fill")
                        .foregroundStyle(theme.textSecondary)
                }
                .font(.caption)
            }

            if selectedPoint?.rollingScore != nil {
                Text("Six day-to-day comparisons across seven days. Tap or drag the chart to explore.")
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(hasComparisons ? "This week is incomplete" : "Building your baseline")
                        .font(.subheadline.weight(.semibold))
                    Text("\(selectedPoint?.comparisonDays ?? 0) of 6 comparisons available. A trend point needs seven fully logged days. Days finish at noon; missing days leave gaps.")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .onChange(of: series) { _, _ in selectedDate = nil }
        .sheet(isPresented: $showingExplanation) {
            MetricsExplanationView()
        }
    }
}
