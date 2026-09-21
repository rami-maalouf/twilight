import Charts
import SwiftUI

struct SleepRegularityCard: View {
    let series: [SleepRegularityPoint]
    @Binding var window: SleepRegularityWindow
    var historyRange: Binding<DashboardHistoryRange>? = nil
    @Environment(\.colorScheme) private var colorScheme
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
              let firstDay = Calendar.current.date(byAdding: .day, value: -(window.rawValue - 1), to: end) else {
            return "Waiting for completed sleep days"
        }
        return "\(firstDay.formatted(.dateTime.month(.abbreviated).day())) - \(end.formatted(.dateTime.month(.abbreviated).day()))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Picker("SRI calculation window", selection: $window) {
                    ForEach(SleepRegularityWindow.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 188)
                .accessibilityIdentifier("metrics.sri.calculation-window")

                Spacer(minLength: 8)

                Text(selectedPoint?.rollingScore.map { String(Int($0.rounded())) } ?? "-")
                    .font(.headline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(theme.actionPrimary)
                    .accessibilityLabel("\(window.rawValue)-day SRI")
                    .accessibilityValue(selectedPoint?.rollingScore.map { String(Int($0.rounded())) } ?? "Insufficient data")
                    .accessibilityIdentifier("metrics.sri.score")

                if let historyRange {
                    DashboardHistoryRangeChip(range: historyRange, theme: theme)
                }
            }

            HStack {
                Text(windowLabel)
                    .accessibilityIdentifier("metrics.sri.window")
                Spacer(minLength: 8)
                if let change = weekChange {
                    Text(String(format: "%+.0f pts vs last week", change))
                        .monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(theme.textSecondary)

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
                                y: .value("\(window.rawValue)-day SRI", score),
                                series: .value("Continuous period", point.segment)
                            )
                            .foregroundStyle(theme.actionPrimary)
                            .lineStyle(StrokeStyle(lineWidth: 3))
                            .interpolationMethod(.linear)
                            PointMark(x: .value("Date", point.date), y: .value("\(window.rawValue)-day SRI", score))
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

            } else {
                Text("Log \(window.rawValue) consecutive days of sleep to see your SRI trend.")
                    .font(.subheadline)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.vertical, 24)
            }

        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .onChange(of: series) { _, _ in selectedDate = nil }
        .onChange(of: window) { _, _ in selectedDate = nil }
    }
}
