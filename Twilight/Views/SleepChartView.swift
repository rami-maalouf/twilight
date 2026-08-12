import SwiftUI
import Charts

struct SleepChartInsight: Identifiable {
    var id: String { title }
    let title: String
    let value: String
    let subtitle: String
    let tint: Color
}

struct SleepChartView: View {
    @EnvironmentObject var themeManager: ThemeManager
    let chartData: [DailySleepData]
    let optimalSleepTime: Date?
    let optimalWakeTime: Date?
    let insightItems: [SleepChartInsight]
    let emptyStateTitle: String
    let emptyStateSubtitle: String
    let emptyStateActionTitle: String?
    let isEmptyStateActionLoading: Bool
    let emptyStateAction: (() -> Void)?

    @State private var selectedDay: String?

    init(
        chartData: [DailySleepData],
        optimalSleepTime: Date?,
        optimalWakeTime: Date?,
        insightItems: [SleepChartInsight] = [],
        emptyStateTitle: String = "Your sleep story starts tonight",
        emptyStateSubtitle: String = "Log your first night to see your patterns here",
        emptyStateActionTitle: String? = nil,
        isEmptyStateActionLoading: Bool = false,
        emptyStateAction: (() -> Void)? = nil
    ) {
        self.chartData = chartData
        self.optimalSleepTime = optimalSleepTime
        self.optimalWakeTime = optimalWakeTime
        self.insightItems = insightItems
        self.emptyStateTitle = emptyStateTitle
        self.emptyStateSubtitle = emptyStateSubtitle
        self.emptyStateActionTitle = emptyStateActionTitle
        self.isEmptyStateActionLoading = isEmptyStateActionLoading
        self.emptyStateAction = emptyStateAction
    }

    private func normalizedDurationY(hours: Double, minY: Double, maxY: Double) -> Double {
        let top = -minY
        let bottom = -maxY
        let range = top - bottom
        return bottom + (hours / 12.0) * range
    }

    var body: some View {
        if chartData.isEmpty {
            // Empty State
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
                    Text(emptyStateTitle)
                        .font(.headline)
                        .foregroundColor(.primary)

                    Text(emptyStateSubtitle)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }

                if let emptyStateActionTitle, let emptyStateAction {
                    Button(action: emptyStateAction) {
                        HStack(spacing: 8) {
                            if isEmptyStateActionLoading {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: "heart.text.square.fill")
                            }
                            Text(
                                isEmptyStateActionLoading
                                    ? "Pulling Apple Health..."
                                    : emptyStateActionTitle
                            )
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(themeManager.themeColor)
                        .cornerRadius(20)
                    }
                    .disabled(isEmptyStateActionLoading)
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
                            colors: [
                                .white.opacity(0.4),
                                .white.opacity(0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)
            .padding(.horizontal)
        } else {
            let (minY, maxY) = SleepDataUtils.calculateYAxisDomain(
                data: chartData,
                optimalSleepTime: optimalSleepTime,
                optimalWakeTime: optimalWakeTime
            )

            // Pre-calculate optimal values for collision detection
            let optSleepOffset = SleepDataUtils.calculateTimeOffset(for: optimalSleepTime).map { -$0 }
            let optWakeOffset = SleepDataUtils.calculateTimeOffset(for: optimalWakeTime).map { -$0 }

            let optDuration: Double? = {
                guard let s = optimalSleepTime, let w = optimalWakeTime else { return nil }
                let calendar = Calendar.current
                let sHour = Double(calendar.component(.hour, from: s)) + Double(calendar.component(.minute, from: s))/60.0
                let wHour = Double(calendar.component(.hour, from: w)) + Double(calendar.component(.minute, from: w))/60.0
                let rawDiff = wHour - sHour
                return rawDiff < 0 ? rawDiff + 24 : rawDiff
            }()

            let collisionThreshold = 31.0 / 60.0 // 31 minutes in hours

            let durationValues = [0.0, 4.0, 8.0, 12.0]

            // Calculate explicit time axis values (every 2 hours) to allow collision detection
            // Domain is [-maxY ... -minY] aka [bottom ... top]
            // We want integer hours divisible by 2
            let top = -minY
            let bottom = -maxY
            let startHour = Int(ceil(bottom))
            let endHour = Int(floor(top))
            let timeValues: [Double] = (startHour...endHour).compactMap { hour in
                return hour.isMultiple(of: 4) ? Double(hour) : nil
            }

            VStack(alignment: .leading, spacing: 12) {
                if !insightItems.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(insightItems) { item in
                            SleepChartInsightPill(item: item)
                        }
                    }
                }

                Chart {
                    // 1. Duration Line (Background)
                    DurationChartContent(
                        minY: minY,
                        maxY: maxY,
                        optimalDuration: optDuration
                    )

                    // 2. Sleep Bars & Optimal Lidisablenes (Foreground)
                    SleepBarsContent(minY: minY, maxY: maxY)

                    // Selection indicator line only
                    if let selected = selectedDay {
                        RuleMark(x: .value("Selected", selected))
                            .foregroundStyle(Color.white.opacity(0.3))
                            .lineStyle(StrokeStyle(lineWidth: 2))
                    }
                }
                .chartYScale(domain: bottom...top)
                .chartXSelection(value: $selectedDay)
                .chartYAxis {
                    // Right Axis: Time
                    AxisMarks(position: .trailing, values: timeValues) { value in
                        AxisGridLine()
                        if let val = value.as(Double.self) {
                            // Hide label if it clashes with optimal sleep or wake times
                            let clashSleep = optSleepOffset != nil && abs(val - optSleepOffset!) < collisionThreshold
                            let clashWake = optWakeOffset != nil && abs(val - optWakeOffset!) < collisionThreshold

                            if !clashSleep && !clashWake {
                                let label = SleepDataUtils.formatTimeLabel(offset: -val)
                                AxisValueLabel(label)
                                    .font(.system(size: 12))
                                    .foregroundStyle(themeManager.themeColor)
                            }
                        }
                    }

                    // Left Axis: Duration (0-12h)
                    let range = top - bottom
                    let mappedValues = durationValues.map { bottom + ($0 / 12.0) * range }

                    AxisMarks(position: .leading, values: mappedValues) { value in
                        if let val = value.as(Double.self),
                           let index = mappedValues.firstIndex(of: val) {
                            let originalHour = durationValues[index]

                            // Hide label if it clashes with optimal duration
                            let clashDuration = optDuration != nil && abs(originalHour - optDuration!) < collisionThreshold

                            if !clashDuration {
                                AxisValueLabel("\(Int(originalHour))h")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.gray)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        if let day = value.as(String.self),
                           let data = chartData.first(where: { $0.dayLabel == day }) {
                            AxisValueLabel {
                                VStack(spacing: 2) {
                                    Text(day)
                                        .font(.system(size: 12, weight: .bold))
                                    Text("\(SleepDataUtils.formatDurationShort(data.duration))h")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        if let selected = selectedDay,
                           let selectedData = chartData.first(where: { $0.dayLabel == selected }),
                           let selectedIndex = chartData.firstIndex(where: { $0.dayLabel == selected }) {
                            let previousData =
                                selectedIndex > 0
                                ? SleepDataUtils.previousTrackedData(
                                    before: selectedData.date,
                                    in: Array(chartData[..<selectedIndex])
                                )
                                : nil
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
                .frame(height: insightItems.isEmpty ? 300 : 255)
                .accessibilityIdentifier("demo.dashboard.chart.week")
            }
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
    }

    // MARK: - Sub-Components

    @ChartContentBuilder
    func DurationChartContent(
        minY: Double,
        maxY: Double,
        optimalDuration: Double?
    ) -> some ChartContent {
        if let optimalDuration = optimalDuration {
            let normalizedY = normalizedDurationY(
                hours: optimalDuration,
                minY: minY,
                maxY: maxY
            )

            RuleMark(y: .value("Optimal Duration", normalizedY))
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                .foregroundStyle(.gray.opacity(0.8))
                .annotation(position: .leading) {
                    Text("\(String(format: "%.1f", optimalDuration))h")
                        .font(.caption2.bold())
                        .foregroundStyle(.gray)
                        .padding(.trailing, 2)
                }
        }

        ForEach(chartData.filter { $0.duration > 0 }) { data in
            let durationHours = data.duration / 3600.0
            let normalizedY = normalizedDurationY(
                hours: durationHours,
                minY: minY,
                maxY: maxY
            )

            LineMark(
                x: .value("Day", data.dayLabel),
                y: .value("Duration", normalizedY)
            )
            .foregroundStyle(.gray.opacity(0.3))
            .lineStyle(StrokeStyle(lineWidth: 3))
            .interpolationMethod(.catmullRom)

            PointMark(
                x: .value("Day", data.dayLabel),
                y: .value("Duration", normalizedY)
            )
            .foregroundStyle(.gray)
            .symbolSize(30)

        }
    }

    @ChartContentBuilder
    func SleepBarsContent(minY: Double, maxY: Double) -> some ChartContent {
        // Optimal Sleep Time Line (Indigo)
        if let sleepOffset = SleepDataUtils.calculateTimeOffset(for: optimalSleepTime) {
            RuleMark(y: .value("Optimal Sleep", -sleepOffset))
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                .foregroundStyle(.indigo)
                .annotation(position: .trailing) {
                    Text(optimalSleepTime?.formatted(date: .omitted, time: .shortened) ?? "")
                        .font(.caption2.bold())
                        .foregroundStyle(.indigo)
                        .padding(.leading, 2)
                }
        }

        // Optimal Wake Time Line (Orange)
        if let wakeOffset = SleepDataUtils.calculateTimeOffset(for: optimalWakeTime) {
            RuleMark(y: .value("Optimal Wake", -wakeOffset))
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                .foregroundStyle(.orange)
                .annotation(position: .trailing) {
                    Text(optimalWakeTime?.formatted(date: .omitted, time: .shortened) ?? "")
                        .font(.caption2.bold())
                        .foregroundStyle(.orange)
                        .padding(.leading, 2)
                }
        }

        ForEach(chartData) { data in
            BarMark(
                x: .value("Day", data.dayLabel),
                yStart: .value("Sleep Time", -data.startOffset),
                yEnd: .value("Wake Time", -data.endOffset),
                width: 25
            )
            .foregroundStyle(themeManager.themeColor.opacity(0.7))
            .cornerRadius(4)
        }
    }
}

private struct SleepChartInsightPill: View {
    let item: SleepChartInsight

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(item.title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(item.value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(item.tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(item.subtitle)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Sleep Data Popover
struct SleepDataPopover: View {
    let data: DailySleepData
    let previousData: DailySleepData?
    let optimalSleepTime: Date?
    let optimalWakeTime: Date?
    let themeColor: Color

    // Calculate deviation from optimal times in minutes
    var sleepDeviation: Int? {
        guard let optSleep = SleepDataUtils.calculateTimeOffset(for: optimalSleepTime) else { return nil }
        let diffHours = data.startOffset - optSleep
        return Int(diffHours * 60) // Convert to minutes
    }

    var wakeDeviation: Int? {
        guard let optWake = SleepDataUtils.calculateTimeOffset(for: optimalWakeTime) else { return nil }
        let diffHours = data.endOffset - optWake
        return Int(diffHours * 60) // Convert to minutes
    }

    // Calculate duration change from the previous tracked night.
    var durationChange: Double? {
        guard let prev = previousData, prev.duration > 0, data.duration > 0 else { return nil }
        return ((data.duration - prev.duration) / prev.duration) * 100
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Date Header
            Text(data.date, format: .dateTime.weekday().month().day())
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundColor(.primary)

            Divider()
                .background(Color.white.opacity(0.2))

            // Duration with comparison
            HStack(spacing: 6) {
                Image(systemName: "moon.zzz.fill")
                    .font(.caption2)
                    .foregroundColor(themeColor)
                Text(SleepDataUtils.formatDuration(data.duration))
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(.primary)

                // Day-over-day change
                if let change = durationChange {
                    let isPositive = change >= 0
                    HStack(spacing: 2) {
                        Image(systemName: isPositive ? "arrow.up.right" : "arrow.down.right")
                            .font(.system(size: 10, weight: .semibold))
                        Text("\(abs(Int(change)))%")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(isPositive ? .green : .red)
                }
            }

            // Deviation from ideal times
            VStack(alignment: .leading, spacing: 4) {
                // Bedtime deviation
                if let sleepDev = sleepDeviation {
                    deviationRow(
                        label: "Bedtime",
                        deviation: sleepDev,
                        color: .indigo
                    )
                }

                // Wake deviation
                if let wakeDev = wakeDeviation {
                    deviationRow(
                        label: "Wake",
                        deviation: wakeDev,
                        color: .orange
                    )
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.3), lineWidth: 1)
        )
        .fixedSize()
    }

    @ViewBuilder
    func deviationRow(label: String, deviation: Int, color: Color) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            if deviation == 0 {
                HStack(spacing: 2) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                    Text("On target")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundColor(.green)
            } else {
                let absMin = abs(deviation)
                let direction = deviation > 0 ? "late" : "early"
                let formattedTime = absMin >= 60 ? "\(absMin / 60)h \(absMin % 60)m" : "\(absMin)m"

                HStack(spacing: 2) {
                    Image(systemName: deviation > 0 ? "arrow.right" : "arrow.left")
                        .font(.system(size: 9))
                    Text("\(formattedTime) \(direction)")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundColor(absMin <= 15 ? .green : (absMin <= 31 ? .yellow : color))
            }
        }
    }
}
