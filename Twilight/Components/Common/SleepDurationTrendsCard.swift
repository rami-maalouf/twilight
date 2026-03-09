import Charts
import SwiftUI

struct SleepDurationTrendsCard: View {
    let periods: [SleepTrendPeriod]
    let lastDate: Date?

    private var subtitle: String {
        guard let date = lastDate else { return "No data yet" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return "Last data point on \(formatter.string(from: date))"
    }

    private var insightText: String? {
        guard let sevenDay = periods.first(where: { $0.days == 7 }),
              let avg = sevenDay.averageDuration else { return nil }

        // e.g. "Over the last 7 days, you're averaging 7h 30m of sleep,"
        let avgFormatted = SleepDataUtils.formatDuration(avg * 3600.0) // formatDuration expects seconds
        var text = "Over the last 7 days, you're averaging **\(avgFormatted)** of sleep"

        if let change = sevenDay.changePercent {
            let rounded = Int(change.rounded())
            if rounded == 0 {
                text += ", about the same as the previous week."
            } else if rounded > 0 {
                text += ", up **\(rounded)%** from the previous week."
            } else {
                text += ", down **\(abs(rounded))%** from the previous week."
            }
        } else {
            text += "."
        }

        return text
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Trends Analysis")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                        Spacer()
                    }

                    if let insight = insightText {
                        Text(.init(insight))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }

                VStack(spacing: 0) {
                    HStack {
                        Text("Period")
                            .frame(width: 64, alignment: .leading)
                        Text("Average")
                            .frame(width: 70, alignment: .leading)
                        Spacer()
                        Text("Change")
                            .frame(width: 84, alignment: .leading)
                        Text("Trend")
                            .frame(width: 80, alignment: .trailing)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)

                    ForEach(periods) { period in
                        if period.id != periods.first?.id {
                            Divider()
                        }
                        TrendPeriodRow(period: period)
                            .padding(.vertical, 10)
                    }
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct TrendPeriodRow: View {
    let period: SleepTrendPeriod

    private var changeText: String {
        guard let pct = period.changePercent else { return "—" }
        let rounded = Int(pct.rounded())
        return rounded >= 0 ? "+\(rounded)%" : "\(rounded)%"
    }

    private var arrowName: String {
        guard let pct = period.changePercent else { return "minus" }
        if pct >= 0.5 { return "arrow.up" }
        if pct <= -0.5 { return "arrow.down" }
        return "minus"
    }

    private var arrowColor: Color {
        guard let pct = period.changePercent else { return .secondary }
        if pct >= 0.5 { return .blue }
        if pct <= -0.5 { return Color.orange }
        return .secondary
    }

    private var averageText: String {
        guard let avg = period.averageDuration else { return "—" }
        let h = Int(avg)
        let m = Int((avg - Double(h)) * 60)
        return m > 0 ? "\(h)h \(m)m" : "\(h)h"
    }

    var body: some View {
        HStack(alignment: .center) {
            Text("\(period.days)-day")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)

            Text(averageText)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
                .frame(width: 70, alignment: .leading)

            Spacer()

            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(arrowColor)
                        .frame(width: 26, height: 26)
                    Image(systemName: arrowName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                }
                Text(changeText)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: 84, alignment: .leading)

            SparklineView(values: period.sparkline, color: period.days <= 14 ? .indigo : .blue)
                .frame(width: 80, height: 32)
        }
    }
}

private struct SparklineView: View {
    let values: [Double]
    let color: Color

    var body: some View {
        if values.count >= 2 {
            let minValue = (values.min() ?? 0) - 0.1
            let indexed = values.enumerated().map { (index: $0.offset, value: $0.element) }
            Chart {
                ForEach(indexed, id: \.index) { point in
                    AreaMark(
                        x: .value("Index", point.index),
                        yStart: .value("Base", minValue),
                        yEnd: .value("Hours", point.value)
                    )
                    .foregroundStyle(color.opacity(0.15))
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Index", point.index),
                        y: .value("Hours", point.value)
                    )
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.catmullRom)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
        } else {
            Rectangle()
                .fill(color.opacity(0.2))
                .frame(height: 2)
        }
    }
}
