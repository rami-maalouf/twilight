import SwiftUI
import Charts

struct HorizontalSleepChartView: View {
    @EnvironmentObject var themeManager: ThemeManager
    let chartData: [DailySleepData]
    let optimalSleepTime: Date?
    let optimalWakeTime: Date?

    @State private var selectedDay: String?

    var body: some View {
        if chartData.isEmpty {
            emptyStateView
        } else {
            chartView
        }
    }

    // MARK: - Empty State
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 50))
                .foregroundStyle(
                    LinearGradient(
                        colors: [themeManager.themeColor.opacity(0.6), themeManager.themeColor],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            VStack(spacing: 6) {
                Text("Your sleep story starts tonight")
                    .font(.headline)
                    .foregroundColor(.primary)

                Text("Log your first night to see your patterns here")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(height: 300)
        .frame(maxWidth: .infinity)
        .padding()
        .background(.thinMaterial)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.4), .white.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)
        .padding(.horizontal)
    }

    // MARK: - Chart View
    private var chartView: some View {
        let (minX, maxX) = calculateXAxisDomain()

        return Chart {
            // Sleep bars for each day
            ForEach(chartData) { data in
                if data.duration > 0 {
                    BarMark(
                        xStart: .value("Sleep", data.startOffset),
                        xEnd: .value("Wake", data.endOffset),
                        y: .value("Day", data.dayLabel)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                themeManager.themeColor.opacity(0.8),
                                themeManager.themeColor
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(6)
                }
            }

            // Optimal bedtime vertical line
            if let sleepOffset = SleepDataUtils.calculateTimeOffset(for: optimalSleepTime) {
                RuleMark(x: .value("Optimal Sleep", sleepOffset))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .foregroundStyle(.indigo)
                    .annotation(position: .top, alignment: .leading) {
                        Text("Bed")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(.indigo)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(.indigo.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                    }
            }

            // Optimal wake time vertical line
            if let wakeOffset = SleepDataUtils.calculateTimeOffset(for: optimalWakeTime) {
                RuleMark(x: .value("Optimal Wake", wakeOffset))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .foregroundStyle(.orange)
                    .annotation(position: .top, alignment: .trailing) {
                        Text("Wake")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(.orange)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                    }
            }

            // Selection indicator
            if let selected = selectedDay {
                RuleMark(y: .value("Selected", selected))
                    .foregroundStyle(Color.white.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
        }
        .chartXScale(domain: minX...maxX)
        .chartYSelection(value: $selectedDay)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { value in
                AxisGridLine()
                if let offset = value.as(Double.self) {
                    AxisValueLabel(SleepDataUtils.formatTimeLabel(offset: offset))
                        .font(.system(size: 11))
                }
            }
        }
        .chartYAxis {
            AxisMarks { value in
                if let day = value.as(String.self),
                   let data = chartData.first(where: { $0.dayLabel == day }) {
                    AxisValueLabel {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(day)
                                .font(.system(size: 12, weight: .semibold))
                            if data.duration > 0 {
                                Text(SleepDataUtils.formatDurationShort(data.duration) + "h")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let selected = selectedDay,
                   let selectedData = chartData.first(where: { $0.dayLabel == selected }),
                   let selectedIndex = chartData.firstIndex(where: { $0.dayLabel == selected }),
                   selectedData.duration > 0 {
                    let previousData = selectedIndex > 0 ? chartData[selectedIndex - 1] : nil

                    SleepDataPopover(
                        data: selectedData,
                        previousData: previousData,
                        optimalSleepTime: optimalSleepTime,
                        optimalWakeTime: optimalWakeTime,
                        themeColor: themeManager.themeColor
                    )
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                }
            }
        }
        .frame(height: 300)
        .padding()
        .background(.thinMaterial)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.4), .white.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)
        .padding(.horizontal)
    }

    // MARK: - Dynamic X-Axis Domain
    private func calculateXAxisDomain() -> (Double, Double) {
        // Reuse existing logic from SleepDataUtils
        let (minY, maxY) = SleepDataUtils.calculateYAxisDomain(
            data: chartData,
            optimalSleepTime: optimalSleepTime,
            optimalWakeTime: optimalWakeTime
        )
        // Add small padding (0.5 hour on each side)
        return (minY - 0.5, maxY + 0.5)
    }
}
