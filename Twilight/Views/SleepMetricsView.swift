import Charts
import SwiftData
import SwiftUI

struct SleepMetricsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var sleepSettings = SleepSettings.shared
    @Query(sort: \BlockedProfileSession.startTime, order: .reverse) private
        var allSessions: [BlockedProfileSession]

    let profile: BlockedProfiles

    @State private var analyzer: SleepMetricsAnalyzer
    @State private var rangeRecords: [SleepNightRecord]
    @State private var movingAverageSeries: [SleepMovingAveragePoint]
    @State private var overscroll = OverscrollState()
    @State private var consistencySeries: [SleepConsistencyPoint]
    @State private var debtSeries: [SleepDebtPoint]
    @State private var weekdayAverages: [SleepWeekdayAverage]
    @State private var durationBuckets: [SleepDurationBucket]
    @State private var trendPeriods: [SleepTrendPeriod]

    @State private var selectedRange: SleepMetricsRange = .ninetyDays
    @State private var showingMetricsGuide = false
    @State private var showingTimingSheet = false

    @State private var selectedCompositeDate: Date?
    @State private var selectedRegularityDate: Date?
    @State private var selectedDebtDate: Date?
    @State private var selectedRegularityFilter: RegularityComponentFilter = .bedtime

    private var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private struct SessionRefreshToken: Equatable {
        let id: String
        let startTime: Date
        let endTime: Date?
        let startTimeZoneIdentifier: String?
        let endTimeZoneIdentifier: String?
    }

    private var profileSessions: [BlockedProfileSession] {
        allSessions.filter { $0.blockedProfile.id == profile.id }
    }

    private var sessionRefreshTokens: [SessionRefreshToken] {
        profileSessions.map { session in
            SessionRefreshToken(
                id: session.id,
                startTime: session.startTime,
                endTime: session.endTime,
                startTimeZoneIdentifier: session.startTimeZoneIdentifier,
                endTimeZoneIdentifier: session.endTimeZoneIdentifier
            )
        }
    }

    init(profile: BlockedProfiles) {
        self.profile = profile

        let settings = SleepSettings.shared
        let initialAnalyzer = SleepMetricsAnalyzer(
            sessions: profile.sessions,
            optimalSleepTime: settings.optimalSleepTime,
            optimalWakeTime: settings.optimalWakeTime
        )
        let initialRecords = initialAnalyzer.records(in: .ninetyDays)

        _analyzer = State(initialValue: initialAnalyzer)
        _rangeRecords = State(initialValue: initialRecords)
        _movingAverageSeries = State(initialValue: initialAnalyzer.movingAverageSeries(initialRecords, window: 7))
        _consistencySeries = State(initialValue: initialAnalyzer.rollingConsistencySeries(initialRecords, window: 14))
        _debtSeries = State(initialValue: initialAnalyzer.cumulativeDebtSeries(initialRecords))
        _weekdayAverages = State(initialValue: initialAnalyzer.weekdayAverages(initialRecords))
        _durationBuckets = State(initialValue: initialAnalyzer.durationBuckets(initialRecords))
        _trendPeriods = State(initialValue: initialAnalyzer.durationTrendsAnalysis())
    }

    private var bedtimeRegularityPoints: [RegularityLinePoint] {
        consistencySeries.compactMap { point in
            guard let value = point.sleepConsistency else { return nil }
            return RegularityLinePoint(date: point.date, value: Double(value))
        }
    }

    private var wakeRegularityPoints: [RegularityLinePoint] {
        consistencySeries.compactMap { point in
            guard let value = point.wakeConsistency else { return nil }
            return RegularityLinePoint(date: point.date, value: Double(value))
        }
    }

    private var accuracyRegularityPoints: [RegularityLinePoint] {
        consistencySeries.compactMap { point in
            guard let value = point.scheduleAccuracy else { return nil }
            return RegularityLinePoint(date: point.date, value: Double(value))
        }
    }

    private var compositeRegularitySeries: [SleepCompositePoint] {
        consistencySeries.compactMap { point in
            guard
                let sleep = point.sleepConsistency,
                let wake = point.wakeConsistency,
                let accuracy = point.scheduleAccuracy
            else {
                return nil
            }

            let score = Int((Double(sleep + wake + accuracy) / 3.0).rounded())
            return SleepCompositePoint(date: point.date, score: score)
        }
    }

    private var targetDurationHours: Double {
        analyzer.targetDurationHours
    }

    private var selectedCompositePoint: SleepCompositePoint? {
        nearestCompositePoint(to: selectedCompositeDate)
    }

    private var selectedRegularityPoint: SleepConsistencyPoint? {
        nearestRegularityPoint(to: selectedRegularityDate)
    }

    private var selectedDebtPoint: SleepDebtPoint? {
        nearestDebtPoint(to: selectedDebtDate)
    }

    private var displayedRegularityComponents: [RegularityComponent] {
        switch selectedRegularityFilter {
        case .all:
            var components = RegularityComponent.allCases.filter {
                !isFlatSeries(points: regularityPoints(for: $0))
            }
            if components.isEmpty {
                components = [.bedtime]
            }
            return components
        case .bedtime:
            return [.bedtime]
        case .wake:
            return [.wake]
        case .accuracy:
            return [.accuracy]
        }
    }

    private var flatRegularityNotes: [String] {
        guard selectedRegularityFilter == .all else { return [] }

        return RegularityComponent.allCases.compactMap { component in
            let points = regularityPoints(for: component)
            guard isFlatSeries(points: points), let avg = average(points.map(\.value)) else {
                return nil
            }
            return "\(component.title) steady around \(Int(avg.rounded()))%"
        }
    }

    private var regularityDomain: ClosedRange<Double> {
        let values =
            bedtimeRegularityPoints.map(\.value)
            + wakeRegularityPoints.map(\.value)
            + accuracyRegularityPoints.map(\.value)

        guard let minimum = values.min(), let maximum = values.max() else {
            return 0...100
        }

        var lower = max(0, floor(minimum / 10.0) * 10.0 - 10.0)
        var upper = min(100, ceil(maximum / 10.0) * 10.0 + 10.0)

        if upper - lower < 30 {
            let midpoint = (upper + lower) / 2.0
            lower = max(0, midpoint - 15)
            upper = min(100, midpoint + 15)
        }

        return lower...upper
    }

    private var compositeSelectionBinding: Binding<Date?> {
        Binding {
            selectedCompositeDate
        } set: { newValue in
            guard let newValue else {
                selectedCompositeDate = nil
                return
            }
            selectedCompositeDate = nearestCompositePoint(to: newValue)?.date
        }
    }

    private var regularitySelectionBinding: Binding<Date?> {
        Binding {
            selectedRegularityDate
        } set: { newValue in
            guard let newValue else {
                selectedRegularityDate = nil
                return
            }
            selectedRegularityDate = nearestRegularityPoint(to: newValue)?.date
        }
    }

    private var debtSelectionBinding: Binding<Date?> {
        Binding {
            selectedDebtDate
        } set: { newValue in
            guard let newValue else {
                selectedDebtDate = nil
                return
            }
            selectedDebtDate = nearestDebtPoint(to: newValue)?.date
        }
    }

    private func track(_ event: String, extra: [String: String] = [:]) {
        Analytics.track(
            event,
            with: [
                "range": selectedRange.rawValue,
                "profileId": String(profile.id.uuidString.prefix(8)),
            ].merging(extra) { _, newValue in
                newValue
            }
        )
    }

    // the top level items of the scroll content, for the overscroll spread
    private var metricsSpreadCount: Int {
        rangeRecords.isEmpty ? 3 : 23
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.backgroundGradient.ignoresSafeArea()
                StarfieldView(starCount: 40, showShootingStars: true)
                    .ignoresSafeArea()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        Text(
                            "Long-range sleep intelligence from your full history: momentum, regularity, recovery, and behavior patterns."
                        )
                        .font(.subheadline)
                        .foregroundColor(theme.textSecondary)
                        .overscrollSpread(index: 0, count: metricsSpreadCount)

                        Picker("Range", selection: $selectedRange) {
                            ForEach(SleepMetricsRange.allCases) { range in
                                Text(range.rawValue).tag(range)
                            }
                        }
                        .pickerStyle(.segmented)
                        .overscrollSpread(index: 1, count: metricsSpreadCount)

                        if rangeRecords.isEmpty {
                            SleepMetricsEmptyState(theme: theme)
                                .overscrollSpread(index: 2, count: metricsSpreadCount)
                        } else {
                            SectionTitle("Overview")
                                .overscrollSpread(index: 2, count: metricsSpreadCount)
                            MultiStatCard(stats: overviewStats, columns: 2)
                                .overscrollSpread(index: 3, count: metricsSpreadCount)

                            SectionTitle("Highlights")
                                .overscrollSpread(index: 4, count: metricsSpreadCount)
                            MultiStatCard(stats: highlightStats, columns: 2)
                                .overscrollSpread(index: 5, count: metricsSpreadCount)

                            SectionTitle("Duration Momentum")
                                .overscrollSpread(index: 6, count: metricsSpreadCount)
                            ChartCard(
                                title: "Daily Duration + 7-Night Moving Average",
                                subtitle: "Bars are each tracked night. Line smooths short-term noise."
                            ) {
                                Chart {
                                    ForEach(movingAverageSeries) { point in
                                        BarMark(
                                            x: .value("Date", point.date, unit: .day),
                                            y: .value("Duration", point.durationHours)
                                        )
                                        .foregroundStyle(
                                            point.durationHours >= targetDurationHours
                                                ? Color.green.opacity(0.68)
                                                : Color.orange.opacity(0.65)
                                        )
                                        .cornerRadius(4)
                                    }

                                    ForEach(movingAverageSeries.filter { $0.movingAverageHours != nil }) { point in
                                        LineMark(
                                            x: .value("Date", point.date, unit: .day),
                                            y: .value("7-night average", point.movingAverageHours ?? 0)
                                        )
                                        .foregroundStyle(theme.actionPrimary)
                                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                                        .interpolationMethod(.catmullRom)
                                    }

                                    RuleMark(y: .value("Target", targetDurationHours))
                                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                                        .foregroundStyle(.gray.opacity(0.8))
                                }
                                .chartYAxis { AxisMarks(position: .leading) }
                                .chartXAxis {
                                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                        AxisValueLabel(format: .dateTime.month().day())
                                    }
                                }
                                .chartYScale(domain: 0...12)
                            }
                                .overscrollSpread(index: 7, count: metricsSpreadCount)

                            HStack(spacing: 8) {
                                MetricChip(
                                    title: "Recent 7-night trend",
                                    value: formatTrend(analyzer.durationTrendPercent(rangeRecords)),
                                    theme: theme
                                )
                                MetricChip(
                                    title: "Median duration",
                                    value: formatHours(analyzer.medianDuration(rangeRecords)),
                                    theme: theme
                                )
                            }
                                .overscrollSpread(index: 8, count: metricsSpreadCount)

                            SleepDurationTrendsCard(
                                periods: trendPeriods,
                                lastDate: analyzer.records.last?.date
                            )
                                .overscrollSpread(index: 9, count: metricsSpreadCount)

                            SectionTitle("Regularity")
                                .overscrollSpread(index: 10, count: metricsSpreadCount)
                            MultiStatCard(stats: regularityStats, columns: 2)
                                .overscrollSpread(index: 11, count: metricsSpreadCount)

                            HStack(spacing: 8) {
                                MetricChip(
                                    title: "Latest bedtime",
                                    value: formatPercent(latestRegularityValue(\.sleepConsistency)),
                                    theme: theme
                                )
                                MetricChip(
                                    title: "Latest wake",
                                    value: formatPercent(latestRegularityValue(\.wakeConsistency)),
                                    theme: theme
                                )
                            }
                                .overscrollSpread(index: 12, count: metricsSpreadCount)

                            HStack(spacing: 8) {
                                MetricChip(
                                    title: "Latest accuracy",
                                    value: formatPercent(latestRegularityValue(\.scheduleAccuracy)),
                                    theme: theme
                                )
                                MetricChip(
                                    title: "Latest rolling score",
                                    value: formatPercent(latestCompositeScore),
                                    theme: theme
                                )
                            }
                                .overscrollSpread(index: 13, count: metricsSpreadCount)

                            ChartCard(
                                title: "Rolling Consistency Score",
                                subtitle: "Single score trend (average of sleep consistency, wake consistency, and accuracy)."
                            ) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Chart {
                                        ForEach(compositeRegularitySeries) { point in
                                            AreaMark(
                                                x: .value("Date", point.date, unit: .day),
                                                yStart: .value("Baseline", regularityDomain.lowerBound),
                                                yEnd: .value("Score", Double(point.score))
                                            )
                                            .foregroundStyle(.teal.opacity(0.2))

                                            LineMark(
                                                x: .value("Date", point.date, unit: .day),
                                                y: .value("Score", Double(point.score))
                                            )
                                            .foregroundStyle(.teal)
                                            .lineStyle(StrokeStyle(lineWidth: 3))
                                            .interpolationMethod(.catmullRom)
                                        }

                                        RuleMark(y: .value("Strong target", 80.0))
                                            .foregroundStyle(.gray.opacity(0.8))
                                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

                                        if let selectedPoint = selectedCompositePoint {
                                            RuleMark(
                                                x: .value("Selected", selectedPoint.date, unit: .day)
                                            )
                                            .foregroundStyle(.white.opacity(0.45))
                                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                                            .annotation(position: .topLeading) {
                                                ChartSelectionBubble(
                                                    title: selectedPoint.date.formatted(
                                                        date: .abbreviated,
                                                        time: .omitted
                                                    ),
                                                    lines: ["Rolling Score \(selectedPoint.score)%"]
                                                )
                                            }

                                            PointMark(
                                                x: .value("Date", selectedPoint.date, unit: .day),
                                                y: .value("Score", Double(selectedPoint.score))
                                            )
                                            .foregroundStyle(.teal)
                                            .symbolSize(48)
                                        }
                                    }
                                    .chartXSelection(value: compositeSelectionBinding)
                                    .chartYScale(domain: regularityDomain)
                                    .chartYAxis { AxisMarks(position: .leading) }
                                    .chartXAxis {
                                        AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                            AxisValueLabel(format: .dateTime.month().day())
                                        }
                                    }
                                    .chartPlotStyle { plotArea in
                                        plotArea.clipped()
                                    }

                                    if let selectedPoint = selectedCompositePoint {
                                        SelectionSummaryRow(
                                            label: selectedPoint.date.formatted(date: .abbreviated, time: .omitted),
                                            value: "\(selectedPoint.score)%"
                                        )
                                    }
                                }
                            }
                                .overscrollSpread(index: 14, count: metricsSpreadCount)

                            ChartCard(
                                title: "Rolling 14-Night Components",
                                subtitle: "Clean component view with optional filtering for readability."
                            ) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Picker("Regularity Metric", selection: $selectedRegularityFilter) {
                                        ForEach(RegularityComponentFilter.allCases) { filter in
                                            Text(filter.rawValue).tag(filter)
                                        }
                                    }
                                    .pickerStyle(.segmented)

                                    if !flatRegularityNotes.isEmpty {
                                        VStack(alignment: .leading, spacing: 3) {
                                            ForEach(flatRegularityNotes, id: \.self) { note in
                                                Text(note)
                                                    .font(.caption)
                                                    .foregroundColor(theme.textSecondary)
                                            }
                                        }
                                    }

                                    HStack(spacing: 8) {
                                        if displayedRegularityComponents.contains(.bedtime) {
                                            MetricChip(
                                                title: "Bedtime",
                                                value: regularityChipValue(for: .bedtime),
                                                theme: theme
                                            )
                                        }

                                        if displayedRegularityComponents.contains(.wake) {
                                            MetricChip(
                                                title: "Wake",
                                                value: regularityChipValue(for: .wake),
                                                theme: theme
                                            )
                                        }

                                        if displayedRegularityComponents.contains(.accuracy) {
                                            MetricChip(
                                                title: "Accuracy",
                                                value: regularityChipValue(for: .accuracy),
                                                theme: theme
                                            )
                                        }
                                    }

                                    HStack(spacing: 12) {
                                        ForEach(displayedRegularityComponents, id: \.self) { component in
                                            HStack(spacing: 6) {
                                                Circle()
                                                    .fill(component.color)
                                                    .frame(width: 8, height: 8)
                                                Text(component.title)
                                                    .font(.caption)
                                                    .foregroundColor(theme.textSecondary)
                                            }
                                        }
                                    }

                                    Chart {
                                        if displayedRegularityComponents.contains(.bedtime) {
                                            ForEach(bedtimeRegularityPoints) { point in
                                                LineMark(
                                                    x: .value("Date", point.date, unit: .day),
                                                    y: .value("Bedtime", point.value),
                                                    series: .value("Metric", RegularityComponent.bedtime.title)
                                                )
                                                .foregroundStyle(RegularityComponent.bedtime.color)
                                                .lineStyle(StrokeStyle(lineWidth: 2.8))
                                                .interpolationMethod(.linear)
                                            }
                                        }

                                        if displayedRegularityComponents.contains(.wake) {
                                            ForEach(wakeRegularityPoints) { point in
                                                LineMark(
                                                    x: .value("Date", point.date, unit: .day),
                                                    y: .value("Wake", point.value),
                                                    series: .value("Metric", RegularityComponent.wake.title)
                                                )
                                                .foregroundStyle(RegularityComponent.wake.color)
                                                .lineStyle(StrokeStyle(lineWidth: 2.8))
                                                .interpolationMethod(.linear)
                                            }
                                        }

                                        if displayedRegularityComponents.contains(.accuracy) {
                                            ForEach(accuracyRegularityPoints) { point in
                                                LineMark(
                                                    x: .value("Date", point.date, unit: .day),
                                                    y: .value("Accuracy", point.value),
                                                    series: .value("Metric", RegularityComponent.accuracy.title)
                                                )
                                                .foregroundStyle(RegularityComponent.accuracy.color)
                                                .lineStyle(StrokeStyle(lineWidth: 2.8, dash: [4, 3]))
                                                .interpolationMethod(.linear)
                                            }
                                        }

                                        if let selectedPoint = selectedRegularityPoint {
                                            RuleMark(
                                                x: .value("Selected", selectedPoint.date, unit: .day)
                                            )
                                            .foregroundStyle(.white.opacity(0.45))
                                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                                            .annotation(position: .topLeading) {
                                                ChartSelectionBubble(
                                                    title: selectedPoint.date.formatted(
                                                        date: .abbreviated,
                                                        time: .omitted
                                                    ),
                                                    lines: filteredRegularitySelectionLines(selectedPoint)
                                                )
                                            }

                                            if displayedRegularityComponents.contains(.bedtime),
                                                let sleep = selectedPoint.sleepConsistency
                                            {
                                                PointMark(
                                                    x: .value("Date", selectedPoint.date, unit: .day),
                                                    y: .value("Bedtime", Double(sleep))
                                                )
                                                .foregroundStyle(RegularityComponent.bedtime.color)
                                                .symbolSize(44)
                                            }

                                            if displayedRegularityComponents.contains(.wake),
                                                let wake = selectedPoint.wakeConsistency
                                            {
                                                PointMark(
                                                    x: .value("Date", selectedPoint.date, unit: .day),
                                                    y: .value("Wake", Double(wake))
                                                )
                                                .foregroundStyle(RegularityComponent.wake.color)
                                                .symbolSize(44)
                                            }

                                            if displayedRegularityComponents.contains(.accuracy),
                                                let accuracy = selectedPoint.scheduleAccuracy
                                            {
                                                PointMark(
                                                    x: .value("Date", selectedPoint.date, unit: .day),
                                                    y: .value("Accuracy", Double(accuracy))
                                                )
                                                .foregroundStyle(RegularityComponent.accuracy.color)
                                                .symbolSize(44)
                                            }
                                        }
                                    }
                                    .chartXSelection(value: regularitySelectionBinding)
                                    .chartYScale(domain: regularityDomain)
                                    .chartYAxis {
                                        AxisMarks(position: .leading) { value in
                                            if let score = value.as(Double.self) {
                                                AxisValueLabel("\(Int(score.rounded()))%")
                                            }
                                        }
                                    }
                                    .chartXAxis {
                                        AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                            AxisValueLabel(format: .dateTime.month().day())
                                        }
                                    }

                                    if let selectedPoint = selectedRegularityPoint {
                                        SelectionSummaryRow(
                                            label: selectedPoint.date.formatted(date: .abbreviated, time: .omitted),
                                            value: filteredRegularitySelectionLines(selectedPoint).joined(separator: " • ")
                                        )
                                    }
                                }
                            }
                                .overscrollSpread(index: 15, count: metricsSpreadCount)

                            SectionTitle("Recovery")
                                .overscrollSpread(index: 16, count: metricsSpreadCount)
                            ChartCard(
                                title: "Cumulative Sleep Debt / Credit",
                                subtitle: "Tracks running surplus or deficit against your goal duration."
                            ) {
                                Chart {
                                    ForEach(debtSeries) { point in
                                        LineMark(
                                            x: .value("Date", point.date, unit: .day),
                                            y: .value("Debt/Credit", point.cumulativeHours)
                                        )
                                        .foregroundStyle(theme.accent)
                                        .lineStyle(StrokeStyle(lineWidth: 2.5))

                                        AreaMark(
                                            x: .value("Date", point.date, unit: .day),
                                            y: .value("Debt/Credit", point.cumulativeHours)
                                        )
                                        .foregroundStyle(theme.accent.opacity(0.18))
                                    }

                                    RuleMark(y: .value("Neutral", 0))
                                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                        .foregroundStyle(.gray.opacity(0.8))

                                    if let selectedPoint = selectedDebtPoint {
                                        RuleMark(
                                            x: .value("Selected", selectedPoint.date, unit: .day)
                                        )
                                        .foregroundStyle(.white.opacity(0.45))
                                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                                        .annotation(position: .topLeading) {
                                            ChartSelectionBubble(
                                                title: selectedPoint.date.formatted(date: .abbreviated, time: .omitted),
                                                lines: ["Debt/Credit \(formatSignedHours(selectedPoint.cumulativeHours))"]
                                            )
                                        }

                                        PointMark(
                                            x: .value("Date", selectedPoint.date, unit: .day),
                                            y: .value("Debt/Credit", selectedPoint.cumulativeHours)
                                        )
                                        .foregroundStyle(theme.accent)
                                        .symbolSize(46)
                                    }
                                }
                                .chartXSelection(value: debtSelectionBinding)
                                .chartYAxis {
                                    AxisMarks(position: .leading) { value in
                                        if let amount = value.as(Double.self) {
                                            AxisValueLabel(formatSignedHoursCompact(amount))
                                        }
                                    }
                                }
                                .chartXAxis {
                                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                        AxisValueLabel(format: .dateTime.month().day())
                                    }
                                }
                            }
                                .overscrollSpread(index: 17, count: metricsSpreadCount)

                            SectionTitle("Behavior Patterns")
                                .overscrollSpread(index: 18, count: metricsSpreadCount)
                            ChartCard(
                                title: "Average Sleep by Day of Week",
                                subtitle: "Highlights weekday vs weekend rhythm and where drift starts."
                            ) {
                                Chart {
                                    ForEach(weekdayAverages) { day in
                                        BarMark(
                                            x: .value("Day", day.dayName),
                                            y: .value("Average", day.averageHours)
                                        )
                                        .foregroundStyle(
                                            (day.weekday == 1 || day.weekday == 7)
                                                ? Color.purple.opacity(0.8)
                                                : theme.actionPrimary.opacity(0.8)
                                        )
                                        .cornerRadius(4)
                                    }
                                }
                                .chartYScale(domain: 0...12)
                                .chartYAxis { AxisMarks(position: .leading) }
                                .chartXAxis {
                                    AxisMarks(values: weekdayAverages.map(\.dayName)) { value in
                                        if let dayName = value.as(String.self),
                                            let day = weekdayAverages.first(where: { $0.dayName == dayName })
                                        {
                                            AxisValueLabel {
                                                VStack(spacing: 2) {
                                                    Text(dayName)
                                                        .font(.system(size: 11, weight: .bold))
                                                    Text(String(format: "%.1f", day.averageHours))
                                                        .font(.system(size: 10, weight: .medium))
                                                        .foregroundColor(.secondary)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                                .overscrollSpread(index: 19, count: metricsSpreadCount)

                            HStack(spacing: 8) {
                                MetricChip(
                                    title: "Weekday avg",
                                    value: formatHours(weekdayAverageDuration),
                                    theme: theme
                                )
                                MetricChip(
                                    title: "Weekend avg",
                                    value: formatHours(weekendAverageDuration),
                                    theme: theme
                                )
                            }
                                .overscrollSpread(index: 20, count: metricsSpreadCount)

                            ChartCard(
                                title: "Duration Distribution",
                                subtitle: "How often your nights fall into each duration band."
                            ) {
                                Chart {
                                    ForEach(durationBuckets) { bucket in
                                        BarMark(
                                            x: .value("Bucket", bucket.label),
                                            y: .value("Count", bucket.count)
                                        )
                                        .foregroundStyle(theme.accent.opacity(0.8))
                                        .annotation(position: .top) {
                                            Text("\(Int((bucket.share * 100).rounded()))%")
                                                .font(.caption2)
                                                .foregroundColor(theme.textSecondary)
                                        }
                                    }
                                }
                                .chartYAxis { AxisMarks(position: .leading) }
                            }
                                .overscrollSpread(index: 21, count: metricsSpreadCount)

                            MultiStatCard(stats: nerdStats, columns: 2)
                                .overscrollSpread(index: 22, count: metricsSpreadCount)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    // the lights hang off the content edges, behind the cards
                    .background(alignment: .top) { OverscrollGlow(edge: .top) }
                    .background(alignment: .bottom) { OverscrollGlow(edge: .bottom) }
                }
                .accessibilityIdentifier("demo.metrics.scroll")
                .overscrollTracking(overscroll)
            }
            .navigationTitle("Metrics")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: {
                        track("Metrics.Timeline.Opened")
                        showingTimingSheet = true
                    }) {
                        Image(systemName: "chart.bar.xaxis")
                            .foregroundColor(theme.textPrimary)
                    }
                    .accessibilityLabel("Sleep & Wake Timeline")

                    Button(action: {
                        track("Metrics.Guide.Opened")
                        showingMetricsGuide = true
                    }) {
                        Image(systemName: "info.circle")
                            .foregroundColor(theme.textPrimary)
                    }
                    .accessibilityLabel("Metrics Guide")
                }
            }
            .onChange(of: selectedRange) { _, newRange in
                Analytics.track(
                    "Metrics.Range.Changed",
                    with: [
                        "range": newRange.rawValue,
                        "profileId": String(profile.id.uuidString.prefix(8)),
                    ]
                )
                selectedCompositeDate = nil
                selectedRegularityDate = nil
                selectedDebtDate = nil
                refreshDerivedData()
            }
            .onChange(of: selectedRegularityFilter) { _, newFilter in
                track(
                    "Metrics.RegularityFilter.Changed",
                    extra: ["filter": newFilter.rawValue]
                )
                selectedRegularityDate = nil
            }
            .onChange(of: sessionRefreshTokens) { _, _ in
                refreshDerivedData()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }
                refreshDerivedData()
            }
            .onChange(of: sleepSettings.optimalSleepTime) {
                refreshDerivedData()
            }
            .onChange(of: sleepSettings.optimalWakeTime) {
                refreshDerivedData()
            }
            .onAppear {
                track("Metrics.Viewed")
                refreshDerivedData()
            }
            .sheet(isPresented: $showingTimingSheet) {
                SleepTimingTimelineSheet(
                    profile: profile,
                    initialRange: selectedRange
                )
                .presentationDetents([.fraction(0.82), .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingMetricsGuide) {
                MetricsExplanationView()
                    .presentationDetents([.fraction(0.6), .large])
            }
        }
    }

    private var overviewStats: [MultiStatCard.StatItem] {
        let coverage = analyzer.trackingCoverage(rangeRecords, in: selectedRange)

        return [
            .init(
                title: "Tracked Nights",
                valueText: "\(rangeRecords.count)",
                systemImageName: "moon.stars.fill",
                iconColor: theme.actionPrimary
            ),
            .init(
                title: "Data Coverage",
                valueText: "\(coverage)%",
                systemImageName: "chart.bar.xaxis",
                iconColor: .teal
            ),
            .init(
                title: "Average Duration",
                valueText: formatHours(analyzer.averageDuration(rangeRecords)),
                systemImageName: "clock.fill",
                iconColor: .green
            ),
            .init(
                title: "Goal Hit Rate",
                valueText: "\(analyzer.goalHitRate(rangeRecords))%",
                systemImageName: "target",
                iconColor: .orange
            ),
            .init(
                title: "Current Streak",
                valueText: "\(analyzer.currentStreak()) days",
                systemImageName: "flame.fill",
                iconColor: .red
            ),
            .init(
                title: "Best Streak",
                valueText: "\(analyzer.longestStreak()) days",
                systemImageName: "crown.fill",
                iconColor: .yellow
            ),
        ]
    }

    private var highlightStats: [MultiStatCard.StatItem] {
        [
            .init(
                title: "Longest Night",
                valueText: formatHours(analyzer.longestNight(rangeRecords)),
                systemImageName: "arrow.up.circle.fill",
                iconColor: .green
            ),
            .init(
                title: "Shortest Night",
                valueText: formatHours(analyzer.shortestNight(rangeRecords)),
                systemImageName: "arrow.down.circle.fill",
                iconColor: .orange
            ),
            .init(
                title: "Total Sleep",
                valueText: formatHours(analyzer.totalSleepHours(rangeRecords)),
                systemImageName: "bed.double.fill",
                iconColor: theme.actionPrimary
            ),
            .init(
                title: "Debt / Credit",
                valueText: formatSignedHours(analyzer.cumulativeDebtHours(rangeRecords)),
                systemImageName: "scale.3d",
                iconColor: analyzer.cumulativeDebtHours(rangeRecords) >= 0 ? .green : .red
            ),
        ]
    }

    private var regularityStats: [MultiStatCard.StatItem] {
        let jetlag = analyzer.socialJetlagHours(rangeRecords)

        return [
            .init(
                title: "Timing Consistency",
                valueText: "\(analyzer.regularityScore(rangeRecords))%",
                systemImageName: "waveform.path.ecg",
                iconColor: .indigo
            ),
            .init(
                title: "Bedtime Consistency",
                valueText: "\(analyzer.sleepConsistencyScore(rangeRecords))%",
                systemImageName: "moon.fill",
                iconColor: .indigo
            ),
            .init(
                title: "Wake Consistency",
                valueText: "\(analyzer.wakeConsistencyScore(rangeRecords))%",
                systemImageName: "sunrise.fill",
                iconColor: .orange
            ),
            .init(
                title: "Schedule Accuracy",
                valueText: "\(analyzer.scheduleAccuracyScore(rangeRecords))%",
                systemImageName: "scope",
                iconColor: .green
            ),
            .init(
                title: "Social Jetlag",
                valueText: formatHoursCompact(jetlag),
                systemImageName: "calendar.badge.exclamationmark",
                iconColor: .purple
            ),
            .init(
                title: "Debt / Credit",
                valueText: formatSignedHours(analyzer.cumulativeDebtHours(rangeRecords)),
                systemImageName: "scale.3d",
                iconColor: analyzer.cumulativeDebtHours(rangeRecords) >= 0 ? .green : .red
            ),
        ]
    }

    private var nerdStats: [MultiStatCard.StatItem] {
        let firstTracked = analyzer.firstTrackedDate?
            .formatted(date: .abbreviated, time: .omitted) ?? "-"

        return [
            .init(
                title: "Range Start",
                valueText: firstTracked,
                systemImageName: "calendar",
                iconColor: .gray
            ),
            .init(
                title: "Total Data Range",
                valueText: "\(analyzer.dataRangeDays) days",
                systemImageName: "calendar.badge.clock",
                iconColor: .gray
            ),
            .init(
                title: "All-Time Nights",
                valueText: "\(analyzer.records.count)",
                systemImageName: "moon.stars",
                iconColor: .gray
            ),
            .init(
                title: "Profile ID",
                valueText: String(profile.id.uuidString.prefix(8)),
                systemImageName: "number.square",
                iconColor: .gray
            ),
        ]
    }

    private var latestCompositeScore: Int? {
        compositeRegularitySeries.last?.score
    }

    private var weekdayAverageDuration: Double? {
        averageDuration(forWeekdays: Set(2...6))
    }

    private var weekendAverageDuration: Double? {
        averageDuration(forWeekdays: Set([1, 7]))
    }

    private func regularityPoints(for component: RegularityComponent) -> [RegularityLinePoint] {
        switch component {
        case .bedtime:
            return bedtimeRegularityPoints
        case .wake:
            return wakeRegularityPoints
        case .accuracy:
            return accuracyRegularityPoints
        }
    }

    private func point(_ point: SleepConsistencyPoint, has component: RegularityComponent) -> Bool {
        switch component {
        case .bedtime:
            return point.sleepConsistency != nil
        case .wake:
            return point.wakeConsistency != nil
        case .accuracy:
            return point.scheduleAccuracy != nil
        }
    }

    private func isFlatSeries(points: [RegularityLinePoint]) -> Bool {
        guard points.count >= 3 else { return false }
        let values = points.map(\.value)
        guard let minValue = values.min(), let maxValue = values.max() else {
            return false
        }
        return (maxValue - minValue) <= 2.0
    }

    private func latestRegularityValue(
        _ keyPath: KeyPath<SleepConsistencyPoint, Int?>
    ) -> Int? {
        consistencySeries.reversed().first(where: { $0[keyPath: keyPath] != nil })?[keyPath: keyPath]
    }

    private func regularityValue(
        _ point: SleepConsistencyPoint,
        for component: RegularityComponent
    ) -> Int? {
        switch component {
        case .bedtime:
            return point.sleepConsistency
        case .wake:
            return point.wakeConsistency
        case .accuracy:
            return point.scheduleAccuracy
        }
    }

    private func regularityChipValue(for component: RegularityComponent) -> String {
        let values = consistencySeries.compactMap { regularityValue($0, for: component) }
        guard let latest = values.last else { return "-" }
        let average = Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
        return "\(latest)% / avg \(average)%"
    }

    private func filteredRegularitySelectionLines(_ point: SleepConsistencyPoint) -> [String] {
        var lines: [String] = []

        if displayedRegularityComponents.contains(.bedtime), let sleep = point.sleepConsistency {
            lines.append("Bedtime \(sleep)%")
        }
        if displayedRegularityComponents.contains(.wake), let wake = point.wakeConsistency {
            lines.append("Wake \(wake)%")
        }
        if displayedRegularityComponents.contains(.accuracy), let accuracy = point.scheduleAccuracy {
            lines.append("Accuracy \(accuracy)%")
        }

        if let score = compositeScore(for: point) {
            lines.append("Rolling \(score)%")
        }

        return lines
    }

    private func compositeScore(for point: SleepConsistencyPoint) -> Int? {
        let values = [
            point.sleepConsistency,
            point.wakeConsistency,
            point.scheduleAccuracy,
        ].compactMap { $0 }

        guard !values.isEmpty else { return nil }
        let avg = Double(values.reduce(0, +)) / Double(values.count)
        return Int(avg.rounded())
    }

    private func refreshDerivedData() {
        let updatedAnalyzer = SleepMetricsAnalyzer(
            sessions: profileSessions,
            optimalSleepTime: sleepSettings.optimalSleepTime,
            optimalWakeTime: sleepSettings.optimalWakeTime
        )
        analyzer = updatedAnalyzer

        let updatedRecords = updatedAnalyzer.records(in: selectedRange)
        rangeRecords = updatedRecords
        movingAverageSeries = updatedAnalyzer.movingAverageSeries(updatedRecords, window: 7)
        consistencySeries = updatedAnalyzer.rollingConsistencySeries(updatedRecords, window: 14)
        debtSeries = updatedAnalyzer.cumulativeDebtSeries(updatedRecords)
        weekdayAverages = updatedAnalyzer.weekdayAverages(updatedRecords)
        durationBuckets = updatedAnalyzer.durationBuckets(updatedRecords)
        trendPeriods = updatedAnalyzer.durationTrendsAnalysis()
    }

    private func nearestIndex<T>(
        in sortedPoints: [T],
        to date: Date,
        date keyPath: KeyPath<T, Date>
    ) -> Int? {
        guard !sortedPoints.isEmpty else { return nil }

        var low = 0
        var high = sortedPoints.count

        while low < high {
            let mid = (low + high) / 2
            if sortedPoints[mid][keyPath: keyPath] < date {
                low = mid + 1
            } else {
                high = mid
            }
        }

        if low == 0 { return 0 }
        if low >= sortedPoints.count { return sortedPoints.count - 1 }

        let previousIndex = low - 1
        let previousDate = sortedPoints[previousIndex][keyPath: keyPath]
        let nextDate = sortedPoints[low][keyPath: keyPath]

        let previousDistance = abs(previousDate.timeIntervalSince(date))
        let nextDistance = abs(nextDate.timeIntervalSince(date))

        return previousDistance <= nextDistance ? previousIndex : low
    }

    private func nearestRegularityPoint(to date: Date?) -> SleepConsistencyPoint? {
        guard let date else { return nil }

        let visible = consistencySeries.filter { point in
            displayedRegularityComponents.contains { component in
                self.point(point, has: component)
            }
        }

        guard let index = nearestIndex(in: visible, to: date, date: \.date) else {
            return nil
        }
        return visible[index]
    }

    private func nearestCompositePoint(to date: Date?) -> SleepCompositePoint? {
        guard let date else { return nil }
        guard let index = nearestIndex(in: compositeRegularitySeries, to: date, date: \.date) else {
            return nil
        }
        return compositeRegularitySeries[index]
    }

    private func nearestDebtPoint(to date: Date?) -> SleepDebtPoint? {
        guard let date else { return nil }
        guard let index = nearestIndex(in: debtSeries, to: date, date: \.date) else {
            return nil
        }
        return debtSeries[index]
    }

    private func averageDuration(forWeekdays weekdays: Set<Int>) -> Double? {
        let filtered = rangeRecords.filter { record in
            weekdays.contains(Calendar.current.component(.weekday, from: record.date))
        }
        guard !filtered.isEmpty else { return nil }
        let total = filtered.reduce(0.0) { $0 + $1.durationHours }
        return total / Double(filtered.count)
    }

    private func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0.0, +) / Double(values.count)
    }

    private func formatHours(_ value: Double?) -> String {
        guard let value else { return "-" }
        let totalMinutes = Int((value * 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return "\(hours)h \(minutes)m"
    }

    private func formatPercent(_ value: Int?) -> String {
        guard let value else { return "-" }
        return "\(value)%"
    }

    private func formatHoursCompact(_ value: Double?) -> String {
        guard let value else { return "-" }
        return String(format: "%.1fh", value)
    }

    private func formatSignedHours(_ value: Double) -> String {
        let prefix = value >= 0 ? "+" : ""
        return "\(prefix)\(String(format: "%.1fh", value))"
    }

    private func formatSignedHoursCompact(_ value: Double) -> String {
        let prefix = value >= 0 ? "+" : ""
        return "\(prefix)\(String(format: "%.0f", value))h"
    }

    private func formatTrend(_ percent: Double?) -> String {
        guard let percent else { return "-" }
        let prefix = percent >= 0 ? "+" : ""
        return "\(prefix)\(Int(percent.rounded()))%"
    }
}

private enum RegularityComponentFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case bedtime = "Bedtime"
    case wake = "Wake"
    case accuracy = "Accuracy"

    var id: String { rawValue }
}

private enum RegularityComponent: CaseIterable, Hashable {
    case bedtime
    case wake
    case accuracy

    var title: String {
        switch self {
        case .bedtime:
            return "Bedtime"
        case .wake:
            return "Wake"
        case .accuracy:
            return "Accuracy"
        }
    }

    var color: Color {
        switch self {
        case .bedtime:
            return .indigo
        case .wake:
            return .orange
        case .accuracy:
            return .green
        }
    }
}

private struct RegularityLinePoint: Identifiable {
    var id: Date { date }
    let date: Date
    let value: Double
}

private struct SleepCompositePoint: Identifiable {
    var id: Date { date }
    let date: Date
    let score: Int
}

private struct SleepTimingPoint: Identifiable {
    var id: Date { date }
    let date: Date
    let bedtimeOffset: Double
    let wakeOffset: Double
}

private struct SelectionSummaryRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
        }
        .padding(.vertical, 6)
    }
}

private struct ChartSelectionBubble: View {
    let title: String
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))

            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.caption2)
            }
        }
        .foregroundColor(.primary)
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct MetricChip: View {
    let title: String
    let value: String
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(theme.textSecondary)
            Text(value)
                .font(.headline)
                .foregroundColor(theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct WeekdayValuePill: View {
    let dayName: String
    let value: String
    let theme: AppTheme

    var body: some View {
        VStack(spacing: 2) {
            Text(dayName)
                .font(.caption2.weight(.semibold))
                .foregroundColor(theme.textSecondary)
            Text(value)
                .font(.caption.weight(.medium))
                .foregroundColor(theme.textPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct SleepMetricsEmptyState: View {
    let theme: AppTheme

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.line.uptrend.xyaxis.circle.fill")
                .font(.system(size: 44))
                .foregroundColor(theme.actionPrimary)

            Text("Not enough nights for metrics yet")
                .font(.headline)
                .foregroundColor(theme.textPrimary)

            Text("Track a few nights and this tab will unlock trends, streaks, and long-range insights.")
                .font(.subheadline)
                .foregroundColor(theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct SleepTimingTimelineSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var sleepSettings = SleepSettings.shared
    @Query(sort: \BlockedProfileSession.startTime, order: .reverse) private
        var allSessions: [BlockedProfileSession]

    let profile: BlockedProfiles
    let initialRange: SleepMetricsRange

    @State private var analyzer: SleepMetricsAnalyzer
    @State private var records: [SleepNightRecord]
    @State private var timingPoints: [SleepTimingPoint]
    @State private var selectedRange: SleepMetricsRange

    init(profile: BlockedProfiles, initialRange: SleepMetricsRange) {
        self.profile = profile
        self.initialRange = initialRange

        let settings = SleepSettings.shared
        let initialAnalyzer = SleepMetricsAnalyzer(
            sessions: profile.sessions,
            optimalSleepTime: settings.optimalSleepTime,
            optimalWakeTime: settings.optimalWakeTime
        )
        let initialRecords = initialAnalyzer.records(in: initialRange)

        _analyzer = State(initialValue: initialAnalyzer)
        _records = State(initialValue: initialRecords)
        _timingPoints = State(initialValue: Self.makeTimingPoints(from: initialRecords))
        _selectedRange = State(initialValue: initialRange)
    }

    private var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private struct SessionRefreshToken: Equatable {
        let id: String
        let startTime: Date
        let endTime: Date?
        let startTimeZoneIdentifier: String?
        let endTimeZoneIdentifier: String?
    }

    private var profileSessions: [BlockedProfileSession] {
        allSessions.filter { $0.blockedProfile.id == profile.id }
    }

    private var sessionRefreshTokens: [SessionRefreshToken] {
        profileSessions.map { session in
            SessionRefreshToken(
                id: session.id,
                startTime: session.startTime,
                endTime: session.endTime,
                startTimeZoneIdentifier: session.startTimeZoneIdentifier,
                endTimeZoneIdentifier: session.endTimeZoneIdentifier
            )
        }
    }

    private var timingDomain: ClosedRange<Double> {
        let values =
            timingPoints.flatMap { [$0.bedtimeOffset, $0.wakeOffset] }
            + [analyzer.targetSleepOffset, analyzer.targetWakeOffset].compactMap { $0 }

        guard let minValue = values.min(), let maxValue = values.max() else {
            return 3...16
        }

        let padding = max(0.4, (maxValue - minValue) * 0.12)
        return (minValue - padding)...(maxValue + padding)
    }

    private var chartHeight: CGFloat {
        max(360, CGFloat(timingPoints.count) * 24)
    }

    private static func makeTimingPoints(from records: [SleepNightRecord]) -> [SleepTimingPoint] {
        records.map { record in
            SleepTimingPoint(
                date: record.date,
                bedtimeOffset: record.bedtimeOffset,
                wakeOffset: record.wakeOffset
            )
        }
    }

    private func refreshData() {
        let updatedAnalyzer = SleepMetricsAnalyzer(
            sessions: profileSessions,
            optimalSleepTime: sleepSettings.optimalSleepTime,
            optimalWakeTime: sleepSettings.optimalWakeTime
        )
        analyzer = updatedAnalyzer

        let updatedRecords = updatedAnalyzer.records(in: selectedRange)
        records = updatedRecords
        timingPoints = Self.makeTimingPoints(from: updatedRecords)
    }

    private func formatTimelineTime(_ offset: Double, includeMinutes: Bool) -> String {
        if includeMinutes {
            let minutesInDay = 24 * 60
            let absoluteMinutes = Int(((SleepDataUtils.baseHour + offset) * 60.0).rounded())
            let wrapped = ((absoluteMinutes % minutesInDay) + minutesInDay) % minutesInDay
            let hour = wrapped / 60
            let minute = wrapped % 60
            return String(format: "%02d:%02d", hour, minute)
        }

        let roundedHour = Int((SleepDataUtils.baseHour + offset).rounded())
        let wrappedHour = ((roundedHour % 24) + 24) % 24
        return "\(wrappedHour)"
    }

    private func track(_ event: String, extra: [String: String] = [:]) {
        Analytics.track(
            event,
            with: [
                "range": selectedRange.rawValue,
                "profileId": String(profile.id.uuidString.prefix(8)),
            ].merging(extra) { _, newValue in
                newValue
            }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.backgroundGradient.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 14) {
                    Text("Long-range Sleep/Wake Trend")
                        .font(.headline)
                        .foregroundColor(theme.textPrimary)

                    Text(
                        "Horizontal bars show each night from bedtime to wake-up. Use 30D, 90D, 1Y, or All to inspect drift over time."
                    )
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)

                    Picker("Range", selection: $selectedRange) {
                        ForEach(SleepMetricsRange.allCases) { range in
                            Text(range.rawValue).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)

                    if timingPoints.isEmpty {
                        SleepMetricsEmptyState(theme: theme)
                    } else {
                        HStack(spacing: 8) {
                            if let targetSleep = analyzer.targetSleepOffset {
                                TimingTargetPill(
                                    title: "Target Bed",
                                    time: formatTimelineTime(targetSleep, includeMinutes: true),
                                    color: .indigo
                                )
                            }

                            if let targetWake = analyzer.targetWakeOffset {
                                TimingTargetPill(
                                    title: "Target Wake",
                                    time: formatTimelineTime(targetWake, includeMinutes: true),
                                    color: .orange
                                )
                            }
                        }

                        ScrollView([.vertical]) {
                            Chart {
                                if let targetSleep = analyzer.targetSleepOffset {
                                    RuleMark(x: .value("Target Bedtime", targetSleep))
                                        .foregroundStyle(.indigo.opacity(0.7))
                                        .lineStyle(StrokeStyle(lineWidth: 1.4, dash: [4, 4]))
                                }

                                if let targetWake = analyzer.targetWakeOffset {
                                    RuleMark(x: .value("Target Wake", targetWake))
                                        .foregroundStyle(.orange.opacity(0.7))
                                        .lineStyle(StrokeStyle(lineWidth: 1.4, dash: [4, 4]))
                                }

                                ForEach(timingPoints) { point in
                                    BarMark(
                                        xStart: .value("Bedtime", point.bedtimeOffset),
                                        xEnd: .value("Wake", point.wakeOffset),
                                        y: .value("Date", point.date, unit: .day),
                                        height: .fixed(10)
                                    )
                                    .foregroundStyle(theme.actionPrimary.opacity(0.35))
                                    .cornerRadius(3)

                                    PointMark(
                                        x: .value("Bed", point.bedtimeOffset),
                                        y: .value("Date", point.date, unit: .day)
                                    )
                                    .foregroundStyle(.indigo)
                                    .symbolSize(24)

                                    PointMark(
                                        x: .value("Wake", point.wakeOffset),
                                        y: .value("Date", point.date, unit: .day)
                                    )
                                    .foregroundStyle(.orange)
                                    .symbolSize(24)
                                }
                            }
                            .chartXScale(domain: timingDomain)
                            .chartXAxis {
                                AxisMarks(values: .stride(by: 1)) { value in
                                    AxisGridLine()
                                    if let offset = value.as(Double.self) {
                                        AxisValueLabel(formatTimelineTime(offset, includeMinutes: false))
                                            .font(.caption2.monospacedDigit())
                                            .offset(x: -8)
                                    }
                                }
                            }
                            .chartYAxis {
                                AxisMarks(values: .automatic(desiredCount: min(10, max(4, timingPoints.count / 9)))) { value in
                                    AxisGridLine()
                                    AxisTick()
                                    AxisValueLabel(format: .dateTime.month().day())
                                }
                            }
                            .frame(height: chartHeight)
                        }
                        .background(.thinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }
                .padding(20)
            }
            .navigationTitle("Sleep/Wake Trend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        track("Metrics.Timeline.Dismissed")
                        dismiss()
                    }
                }
            }
            .onChange(of: selectedRange) { _, newRange in
                Analytics.track(
                    "Metrics.Timeline.Range.Changed",
                    with: [
                        "range": newRange.rawValue,
                        "profileId": String(profile.id.uuidString.prefix(8)),
                    ]
                )
                refreshData()
            }
            .onChange(of: sessionRefreshTokens) { _, _ in
                refreshData()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }
                refreshData()
            }
            .onChange(of: sleepSettings.optimalSleepTime) {
                refreshData()
            }
            .onChange(of: sleepSettings.optimalWakeTime) {
                refreshData()
            }
            .onAppear {
                track("Metrics.Timeline.Viewed")
                refreshData()
            }
        }
    }
}

private struct TimingTargetPill: View {
    let title: String
    let time: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)

            Text("\(title): \(time)")
                .font(.caption.weight(.semibold))
                .foregroundColor(.primary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.thinMaterial)
        .clipShape(Capsule())
    }
}

#Preview {
    let profile = BlockedProfiles(name: "Sleep")
    SleepMetricsView(profile: profile)
}
