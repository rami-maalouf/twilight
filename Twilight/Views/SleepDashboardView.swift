import Charts
import SwiftData
import SwiftUI

enum DashboardHistoryRange: String {
    case ninetyDays = "90D"
    case all = "All"
}

private enum TimingPalette {
    // earlier is the restorative direction. later is drift.
    static let earlier = Color(hex: "#2EE6A6")
    static let later = Color(hex: "#FF6B6B")
    // series identity, not judgment
    static let sleep = Color(hex: "#6B7CFF")
    static let wake = Color(hex: "#E8B86D")

    static func mix(
        from: (Double, Double, Double),
        to: (Double, Double, Double),
        amount: Double
    ) -> Color {
        let t = min(max(amount, 0), 1)
        return Color(
            red: from.0 + (to.0 - from.0) * t,
            green: from.1 + (to.1 - from.1) * t,
            blue: from.2 + (to.2 - from.2) * t
        )
    }

    static func sleepAverage(richness: Double) -> Color {
        mix(from: (0.16, 0.20, 0.48), to: (0.86, 0.89, 1.0), amount: richness)
    }

    static func wakeAverage(richness: Double) -> Color {
        mix(from: (0.38, 0.28, 0.10), to: (1.0, 0.94, 0.78), amount: richness)
    }
}

private enum DashboardTimingMetric: String, CaseIterable, Identifiable {
    case sleep = "Sleep"
    case wake = "Wake"
    case both = "Both"

    var id: String { rawValue }

    var accent: Color {
        switch self {
        case .sleep: TimingPalette.sleep
        case .wake: TimingPalette.wake
        case .both: .white
        }
    }
}

private enum DashboardMovingAverageWindow: Int, CaseIterable, Identifiable {
    case sevenNight = 7
    case thirtyNight = 30

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .sevenNight: "7-Night"
        case .thirtyNight: "Monthly"
        }
    }

    var nightCount: Int { rawValue }

    var lookbackLabel: String {
        "vs \(nightCount)d ago"
    }

    var emptyStateText: String {
        "Track at least \(nightCount) nights to unlock your rolling average trend."
    }

    var needMoreNightsText: String {
        "Need >\(nightCount * 2) nights"
    }
}

struct SleepDashboardView: View {
    @ObservedObject var sleepSettings = SleepSettings.shared
    @Environment(\.modelContext) private var context
    @EnvironmentObject var strategyManager: StrategyManager
    @EnvironmentObject var healthKitSyncManager: HealthKitSleepSyncManager
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.scenePhase) var scenePhase

    // Fetch generic sleep profile to display stats
    @Query private var profiles: [BlockedProfiles]
    @Query(sort: \BlockedProfileSession.startTime, order: .reverse) private
        var sessions: [BlockedProfileSession]

    @State private var viewMode: ViewMode =
        ProcessInfo.processInfo.arguments.contains("-automation-demo")
        ? .movingAverage
        : .week
    @State private var dashboardHistoryRange: DashboardHistoryRange = .ninetyDays
    @State private var movingAverageWindow: DashboardMovingAverageWindow = .sevenNight
    @State private var showingMetricsInfo = false
    @State private var showingAppleHealthPullResult = false
    @State private var chartData: [DailySleepData] = []
    @State private var sevenNightSeries: [SleepMovingAveragePoint] = []
    @State private var thirtyNightSeries: [SleepMovingAveragePoint] = []
    @State private var sleepTimingSeries: [SleepTimingAveragePoint] = []
    @State private var wakeTimingSeries: [SleepTimingAveragePoint] = []
    @State private var targetSleepOffset: Double?
    @State private var targetWakeOffset: Double?
    @State private var timingMetric: DashboardTimingMetric = .sleep
    @State private var alignmentSeries: [SleepAlignmentScorePoint] = []
    @State private var sriWindow: SleepRegularityWindow = .sevenDays
    @State private var sriSeries: [SleepRegularityPoint] = []
    @State private var movingAverageTargetHours: Double = 8.0
    @State private var currentStreak: Int = 0
    @State private var durationChangePercent: Double? = nil
    @State private var currentGreeting: String = ""
    @State private var overscroll = OverscrollState()

    enum ViewMode: String, CaseIterable, Identifiable {
        case week = "Week"
        case movingAverage = "Trend"
        case timing = "Time"
        case sri = "SRI"
        case alignment = "Score"

        var id: String { self.rawValue }

        var automationIdentifier: String {
            switch self {
            case .week: "week"
            case .movingAverage: "trend"
            case .timing: "time"
            case .alignment: "score"
            case .sri: "sri"
            }
        }
    }

    var sleepProfile: BlockedProfiles? {
        if let id = sleepSettings.sleepProfileId {
            return profiles.first(where: { $0.id == id })
        }
        return nil
    }

    var lastSleepSession: BlockedProfileSession? {
        return sessions.first(where: {
            $0.blockedProfile.id == sleepSettings.sleepProfileId
                && $0.endTime != nil
                && $0.isValidSession
        })
    }

    var isSleeping: Bool {
        guard let active = strategyManager.activeSession?.blockedProfile.id,
            let current = sleepProfile?.id
        else { return false }
        return active == current
    }

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private struct SessionRefreshToken: Equatable {
        let id: String
        let startTime: Date
        let endTime: Date?
        let startTimeZoneIdentifier: String?
        let endTimeZoneIdentifier: String?
    }

    private var canPullAppleHealth: Bool {
        guard sleepSettings.healthSyncEnabled else { return false }
        guard healthKitSyncManager.authorizationState == .authorized else { return false }
        return !DemoSleepDataManager.isCurrentProfileDemo(sleepSettings.sleepProfileId)
    }

    private var profileSessions: [BlockedProfileSession] {
        guard let profileId = sleepSettings.sleepProfileId else { return [] }

        return sessions.filter { session in
            session.blockedProfile.id == profileId && session.isValidSession
        }
    }

    private var profileSessionRefreshTokens: [SessionRefreshToken] {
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

    private var weeklyInsightItems: [SleepChartInsight] {
        let avg = SleepDataUtils.formatAvgDuration(
            SleepDataUtils.calculateAverageDuration(for: chartData)
        )
        let sleepConsistency = SleepDataUtils.calculateSleepConsistency(data: chartData)
        let wakeConsistency = SleepDataUtils.calculateWakeConsistency(data: chartData)
        let accuracy = SleepDataUtils.calculateAccuracy(
            data: chartData,
            optimalSleepTime: sleepSettings.optimalSleepTime,
            optimalWakeTime: sleepSettings.optimalWakeTime
        )

        return [
            SleepChartInsight(
                title: "avg sleep",
                value: "\(avg.hours)h \(avg.minutes)m",
                subtitle: "last 7 nights",
                tint: theme.actionPrimary
            ),
            SleepChartInsight(
                title: "sleep cons.",
                value: "\(sleepConsistency)%",
                subtitle: "bedtime rhythm",
                tint: .indigo
            ),
            SleepChartInsight(
                title: "wake cons.",
                value: "\(wakeConsistency)%",
                subtitle: "wake rhythm",
                tint: .orange
            ),
            SleepChartInsight(
                title: "accuracy",
                value: "\(accuracy)%",
                subtitle: "target match",
                tint: .green
            ),
        ]
    }

    private var activeMovingAverageSeries: [SleepMovingAveragePoint] {
        switch movingAverageWindow {
        case .sevenNight:
            sevenNightSeries
        case .thirtyNight:
            thirtyNightSeries
        }
    }

    private var visibleMovingAverageSeries: [SleepMovingAveragePoint] {
        activeMovingAverageSeries.filter { includesInDashboardHistoryRange($0.date) }
    }

    private var visibleAlignmentSeries: [SleepAlignmentScorePoint] {
        alignmentSeries.filter { includesInDashboardHistoryRange($0.date) }
    }

    private var visibleSleepTimingSeries: [SleepTimingAveragePoint] {
        sleepTimingSeries.filter { includesInDashboardHistoryRange($0.date) }
    }

    private var visibleWakeTimingSeries: [SleepTimingAveragePoint] {
        wakeTimingSeries.filter { includesInDashboardHistoryRange($0.date) }
    }

    private func track(_ event: String, extra: [String: String] = [:]) {
        Analytics.track(
            event,
            with: [
                "viewMode": viewMode.rawValue,
                "isSleeping": Analytics.boolString(isSleeping),
            ].merging(extra) { _, newValue in
                newValue
            }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // Global Background
                theme.backgroundGradient
                    .ignoresSafeArea()

                // Animated starfield
                StarfieldView(starCount: 40, showShootingStars: true)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        // Header
                        HStack {
                            VStack(alignment: .leading) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(
                                        currentGreeting.isEmpty
                                            ? (isSleeping
                                                ? "Good Night 🌙" : "Good Morning ☀️")
                                            : currentGreeting
                                    )
                                    .font(.largeTitle)
                                    .bold()
                                    .foregroundColor(theme.textPrimary)
                                    .onTapGesture {
                                        track("Dashboard.Greeting.Tapped")
                                        shuffleGreeting()
                                    }

                                    Button(action: {
                                        track("Dashboard.MetricsInfo.Opened")
                                        showingMetricsInfo = true
                                    }) {
                                        Image(systemName: "info.circle")
                                            .font(.subheadline)
                                            .foregroundColor(theme.textSecondary)
                                    }
                                }

                                Text(Date(), style: .date)
                                    .font(.subheadline)
                                    .foregroundColor(theme.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal)
                        .overscrollSpread(index: 0, count: 3)

                            // Analytics Section
                        VStack(alignment: .leading, spacing: 16) {
                            Picker("View Mode", selection: $viewMode) {
                                ForEach(ViewMode.allCases) { mode in
                                    Text(mode.rawValue)
                                        .tag(mode)
                                        .accessibilityIdentifier(
                                            "demo.dashboard.mode.\(mode.automationIdentifier)"
                                        )
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal)

                            switch viewMode {
                            case .week:
                                SleepChartView(
                                    chartData: chartData,
                                    optimalSleepTime: sleepSettings
                                        .optimalSleepTime,
                                    optimalWakeTime: sleepSettings
                                        .optimalWakeTime,
                                    insightItems: weeklyInsightItems,
                                    emptyStateTitle: canPullAppleHealth
                                        ? "No Apple Health sleep yet"
                                        : "Your sleep story starts tonight",
                                    emptyStateSubtitle: canPullAppleHealth
                                        ? "Pull your existing nights from Apple Health, or log tonight in Twilight."
                                        : "Log your first night to see your patterns here",
                                    emptyStateActionTitle: canPullAppleHealth
                                        ? "Pull from Apple Health"
                                        : nil,
                                    isEmptyStateActionLoading:
                                        healthKitSyncManager.isSyncingHistory,
                                    emptyStateAction: canPullAppleHealth
                                        ? { pullAppleHealthSleep() }
                                        : nil
                                )
                            case .movingAverage:
                                HomeMovingAverageCard(
                                    series: visibleMovingAverageSeries,
                                    targetDurationHours: movingAverageTargetHours,
                                    window: $movingAverageWindow,
                                    historyRange: $dashboardHistoryRange,
                                    theme: theme
                                )
                            case .timing:
                                HomeTimingCard(
                                    sleepSeries: visibleSleepTimingSeries,
                                    wakeSeries: visibleWakeTimingSeries,
                                    targetSleepOffset: targetSleepOffset,
                                    targetWakeOffset: targetWakeOffset,
                                    targetDurationHours: movingAverageTargetHours,
                                    metric: $timingMetric,
                                    historyRange: $dashboardHistoryRange,
                                    theme: theme
                                )
                            case .alignment:
                                HomeSleepAlignmentCard(
                                    series: visibleAlignmentSeries,
                                    title: "Sleep Alignment Score",
                                    includesTimingAndPhase: true,
                                    historyRange: $dashboardHistoryRange,
                                    theme: theme
                                )
                            case .sri:
                                SleepRegularityCard(
                                    series: sriSeries,
                                    window: $sriWindow,
                                    historyRange: $dashboardHistoryRange
                                )
                                .padding(.horizontal)
                            }
                        }
                        .overscrollSpread(index: 1, count: 3)

                        // Status Card (Sleep/Wake Actions)
                        VStack(spacing: 10) {
                            if isSleeping {
                                Text("😴 mode activated")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(theme.textPrimary)

                                Button(action: {
                                    track("Dashboard.Sleep.StopTapped")
                                    // Stop Sleeping
                                    if let profile = sleepProfile {
                                        strategyManager.toggleBlocking(
                                            context: context,
                                            activeProfile: profile,
                                            useManual: true
                                        )
                                    }
                                }) {
                                    Text("Wake Up")
                                        .font(.headline)
                                        .bold()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(theme.warning)  // Use warning color for Waking Up
                                        .foregroundColor(Color.white)
                                        .cornerRadius(12)
                                        .overscrollShine(color: theme.warning, cornerRadius: 12)
                                }

                                Text("Tap to wake up or scan your NFC tag")
                                    .font(.caption)
                                    .foregroundColor(theme.textSecondary)
                            } else {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        if let session = lastSleepSession {
                                            HStack(alignment: .center, spacing: 8) {
                                                Text("Last Night's Sleep")
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundColor(theme.textPrimary)

                                                if currentStreak > 0 {
                                                    StreakIndicatorView(streak: currentStreak)
                                                        .fixedSize()
                                                        .transaction { transaction in
                                                            transaction.animation = nil
                                                        }
                                                }
                                            }

                                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                                Text(
                                                    "\(SleepDataUtils.formatDuration(session.duration))"
                                                )
                                                .font(
                                                    .system(size: 26, weight: .bold)
                                                )
                                                .foregroundColor(theme.textPrimary)

                                                // Day-over-day change indicator
                                                if let change = durationChangePercent {
                                                    let isPositive = change >= 0
                                                    HStack(spacing: 2) {
                                                        Image(systemName: isPositive ? "arrow.up.right" : "arrow.down.right")
                                                            .font(.system(size: 11, weight: .bold))
                                                        Text("\(abs(Int(change)))%")
                                                            .font(.system(size: 13, weight: .semibold))
                                                    }
                                                    .foregroundColor(isPositive ? .green : .red)
                                                }
                                            }
                                        } else {
                                            VStack(
                                                alignment: .leading,
                                                spacing: 2
                                            ) {
                                                HStack(spacing: 6) {
                                                    Image(
                                                        systemName:
                                                            "moon.stars.fill"
                                                    )
                                                    .foregroundColor(
                                                        theme.actionPrimary
                                                    )
                                                    Text("Start tonight!")
                                                        .font(
                                                            .system(
                                                                size: 20,
                                                                weight: .bold
                                                            )
                                                        )
                                                        .foregroundColor(
                                                            theme.textPrimary
                                                        )
                                                }
                                                Text(
                                                    "Track your first night to see insights"
                                                )
                                                .font(.caption)
                                                .foregroundColor(
                                                    theme.textSecondary
                                                )
                                            }
                                        }
                                    }
                                    Spacer()
                                }

                                Button(action: {
                                    track("Dashboard.Sleep.StartTapped")
                                    // Start Sleeping
                                    if let profile = sleepProfile {
                                        strategyManager.toggleBlocking(
                                            context: context,
                                            activeProfile: profile,
                                            useManual: true
                                        )
                                    }
                                }) {
                                    Text("Go to Sleep")
                                        .font(.headline)
                                        .bold()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(theme.actionPrimary)
                                        .foregroundColor(.white)
                                        .cornerRadius(12)
                                        .overscrollShine(color: theme.actionPrimary, cornerRadius: 12)
                                }
                                .accessibilityIdentifier("demo.dashboard.go-to-sleep")

                                Text(
                                    "Tap to start or scan your NFC tag to automatically start"
                                )
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(.thinMaterial)
                        .cornerRadius(20)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(
                                    LinearGradient(
                                        colors: [
                                            .white.opacity(0.4),
                                            .white.opacity(0.1),
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1
                                )
                        )
                        .shadow(
                            color: .black.opacity(0.1),
                            radius: 10,
                            x: 0,
                            y: 5
                        )
                        .padding(.horizontal)
                        .overscrollSpread(index: 2, count: 3)

                        Spacer()
                    }
                    .padding(.top)
                    // the lights hang off the content edges, behind the cards
                    .background(alignment: .top) { OverscrollGlow(edge: .top) }
                    .background(alignment: .bottom) { OverscrollGlow(edge: .bottom) }
                }
                .overscrollTracking(overscroll)
            }  // End ZStack
            .sheet(isPresented: $showingMetricsInfo) {
                MetricsExplanationView()
                    .presentationDetents([.fraction(0.6), .large])
                    .presentationDragIndicator(.visible)
            }
            .onAppear {
                track(
                    "Dashboard.Viewed",
                    extra: ["hasLastSession": Analytics.boolString(lastSleepSession != nil)]
                )
                updateGreeting()
                updateChartData()
            }
            .onChange(of: viewMode) { _, newValue in
                Analytics.track(
                    "Dashboard.ViewMode.Changed",
                    with: ["viewMode": newValue.rawValue]
                )
            }
            .onChange(of: dashboardHistoryRange) { _, newValue in
                updateChartData()
                track(
                    "Dashboard.HistoryRange.Toggled",
                    extra: ["range": newValue.rawValue]
                )
            }
            .onChange(of: sriWindow) { _, _ in
                updateChartData()
            }
            .onChange(of: movingAverageWindow) { _, newValue in
                track(
                    "Dashboard.MovingAverageWindow.Changed",
                    extra: ["window": newValue.title]
                )
            }
            .onChange(of: timingMetric) { _, newValue in
                track(
                    "Dashboard.TimingMetric.Changed",
                    extra: ["metric": newValue.rawValue]
                )
            }
            .onChange(of: profileSessionRefreshTokens) { _, _ in
                updateChartData()
                updateGreeting()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }
                updateChartData()
                updateGreeting()
            }
            .onChange(of: strategyManager.activeSession) { _, _ in
                updateChartData()
                updateGreeting()
            }
            .alert(
                "Apple Health",
                isPresented: $showingAppleHealthPullResult
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(
                    healthKitSyncManager.lastPullResult?.message
                        ?? "Twilight finished pulling from Apple Health."
                )
            }
        }
    }

    private func includesInDashboardHistoryRange(_ date: Date) -> Bool {
        guard dashboardHistoryRange == .ninetyDays else { return true }
        let calendar = Calendar.current
        guard
            let startDate = calendar.date(
                byAdding: .day,
                value: -89,
                to: calendar.startOfDay(for: Date())
            )
        else {
            return true
        }

        return calendar.startOfDay(for: date) >= startDate
    }

    private func pullAppleHealthSleep() {
        guard canPullAppleHealth else { return }
        guard !healthKitSyncManager.isSyncingHistory else { return }

        track("Dashboard.AppleHealth.Pull.Tapped")
        Task { @MainActor in
            await healthKitSyncManager.forceResyncSleepHistory(in: context)
            updateChartData()
            updateGreeting()
            showingAppleHealthPullResult = true
        }
    }

    private func updateChartData() {
        guard sleepSettings.sleepProfileId != nil else {
            chartData = []
            sevenNightSeries = []
            thirtyNightSeries = []
            sleepTimingSeries = []
            wakeTimingSeries = []
            targetSleepOffset = nil
            targetWakeOffset = nil
            alignmentSeries = []
            sriSeries = []
            movingAverageTargetHours = 8.0
            currentStreak = 0
            durationChangePercent = nil
            return
        }

        // Filter sessions for the correct profile, excluding short sessions
        // Process into DailySleepData
        chartData = SleepDataUtils.process(sessions: profileSessions)

        let metricsAnalyzer = SleepMetricsAnalyzer(
            sessions: profileSessions,
            optimalSleepTime: sleepSettings.optimalSleepTime,
            optimalWakeTime: sleepSettings.optimalWakeTime
        )
        movingAverageTargetHours = metricsAnalyzer.targetDurationHours
        sriSeries = metricsAnalyzer.sleepRegularitySeries(
            in: dashboardHistoryRange == .ninetyDays ? .ninetyDays : .all,
            window: sriWindow
        )
        let allRecords = metricsAnalyzer.records(in: .all)
        sevenNightSeries = metricsAnalyzer.movingAverageSeries(allRecords, window: 7)
        thirtyNightSeries = metricsAnalyzer.movingAverageSeries(allRecords, window: 30)
        sleepTimingSeries = metricsAnalyzer.timingMovingAverageSeries(
            allRecords,
            keyPath: \.bedtimeOffset,
            window: 7
        )
        wakeTimingSeries = metricsAnalyzer.timingMovingAverageSeries(
            allRecords,
            keyPath: \.wakeOffset,
            window: 7
        )
        targetSleepOffset = metricsAnalyzer.targetSleepOffset
        targetWakeOffset = metricsAnalyzer.targetWakeOffset
        alignmentSeries = metricsAnalyzer.sleepAlignmentSeries(allRecords)

        // Calculate streak
        currentStreak = SleepDataUtils.calculateStreak(sessions: profileSessions)

        // Compare the latest tracked night against the prior tracked night,
        // not against a placeholder empty bucket in the 7-day chart.
        let trackedChartData = SleepDataUtils.trackedDataPoints(from: chartData)
        if trackedChartData.count >= 2 {
            let latest = trackedChartData[trackedChartData.count - 1]
            let previous = trackedChartData[trackedChartData.count - 2]
            durationChangePercent =
                previous.duration > 0
                ? ((latest.duration - previous.duration) / previous.duration) * 100
                : nil
        } else {
            durationChangePercent = nil
        }
    }

    private func updateGreeting() {
        currentGreeting = SleepGreetings.getGreeting(
            optimalSleepTime: sleepSettings.optimalSleepTime,
            optimalWakeTime: sleepSettings.optimalWakeTime,
            isSleeping: isSleeping
        )
    }

    private func shuffleGreeting() {
        currentGreeting = SleepGreetings.getShuffledGreeting(
            currentGreeting: currentGreeting,
            optimalSleepTime: sleepSettings.optimalSleepTime,
            optimalWakeTime: sleepSettings.optimalWakeTime,
            isSleeping: isSleeping
        )
    }
}

private struct HomeSleepAlignmentCard: View {
    let series: [SleepAlignmentScorePoint]
    let title: String
    let includesTimingAndPhase: Bool
    @Binding var historyRange: DashboardHistoryRange
    let theme: AppTheme

    @State private var selectedDate: Date?

    private let maximumScore = 100.0
    private let targetScore = 70.0
    private let ignoredComponentThreshold = 0.03

    fileprivate struct AlignmentComponent: Identifiable {
        let id: String
        let title: String
        let score: Double
        let tint: Color
        let isIgnored: Bool
    }

    private struct AlignmentDisplayPoint: Identifiable {
        var id: Date { date }
        let date: Date
        let dailyScore: Double
        let trendScore: Double
        let source: SleepAlignmentScorePoint
    }

    private var plottedSeries: [AlignmentDisplayPoint] {
        var previousTrendScore: Double?
        return series.map { point in
            let dailyScore = compositeScore(for: point)
            let trendScore =
                if let previousTrendScore {
                    (0.8 * previousTrendScore) + (0.2 * dailyScore)
                } else {
                    dailyScore
                }

            previousTrendScore = trendScore

            return AlignmentDisplayPoint(
                date: point.date,
                dailyScore: dailyScore,
                trendScore: trendScore,
                source: point
            )
        }
    }

    private var latestPoint: AlignmentDisplayPoint? {
        plottedSeries.last
    }

    private var selectedPoint: AlignmentDisplayPoint? {
        nearestPoint(to: selectedDate) ?? latestPoint
    }

    private var weekAgoPoint: AlignmentDisplayPoint? {
        guard plottedSeries.count > 7 else { return nil }
        return plottedSeries[plottedSeries.count - 8]
    }

    private var weekDeltaScore: Double? {
        guard
            let latest = latestPoint,
            let weekAgo = weekAgoPoint
        else { return nil }
        return latest.trendScore - weekAgo.trendScore
    }

    private var selectedDailyDelta: Double? {
        guard
            let selectedPoint,
            let index = plottedSeries.firstIndex(where: { $0.date == selectedPoint.date }),
            index > 0
        else { return nil }
        return selectedPoint.dailyScore - plottedSeries[index - 1].dailyScore
    }

    private var currentTargetStreak: Int {
        plottedSeries.reversed().prefix { $0.dailyScore >= targetScore }.count
    }

    private var bestTargetStreak: Int {
        var best = 0
        var current = 0

        for point in plottedSeries {
            if point.dailyScore >= targetScore {
                current += 1
                best = max(best, current)
            } else {
                current = 0
            }
        }

        return best
    }

    private var trendDirectionText: String {
        guard let delta = weekDeltaScore else { return "Need >7 nights" }
        if delta > 1.0 { return "Improving" }
        if delta < -1.0 { return "Declining" }
        return "Stable"
    }

    private var trendColor: Color {
        guard let delta = weekDeltaScore else { return theme.textSecondary }
        if delta > 1.0 { return .green }
        if delta < -1.0 { return .red }
        return .orange
    }

    private var weakestComponent: AlignmentComponent? {
        guard let selectedPoint else { return nil }
        return components(for: selectedPoint.source)
            .filter { !$0.isIgnored }
            .min { $0.score < $1.score }
    }

    private var selectionBinding: Binding<Date?> {
        Binding {
            selectedDate
        } set: { newValue in
            guard let newValue else {
                selectedDate = nil
                return
            }
            selectedDate = nearestPoint(to: newValue)?.date
        }
    }

    private func nearestPoint(to date: Date?) -> AlignmentDisplayPoint? {
        guard let date else { return nil }
        return plottedSeries.min(by: {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        })
    }

    private func components(for point: SleepAlignmentScorePoint) -> [AlignmentComponent] {
        let components = [
            AlignmentComponent(
                id: "duration",
                title: "Duration",
                score: point.durationScore,
                tint: theme.actionPrimary,
                isIgnored: isIgnored(point.durationScore)
            ),
            AlignmentComponent(
                id: "timing",
                title: "Timing",
                score: point.timingScore,
                tint: .green,
                isIgnored: isIgnored(point.timingScore)
            ),
            AlignmentComponent(
                id: "phase",
                title: "Phase",
                score: point.phaseScore,
                tint: .indigo,
                isIgnored: isIgnored(point.phaseScore)
            ),
            AlignmentComponent(
                id: "consistency",
                title: "Consistency",
                score: point.consistencyScore,
                tint: .orange,
                isIgnored: isIgnored(point.consistencyScore)
            ),
        ]

        guard !includesTimingAndPhase else { return components }
        return components.filter { $0.id == "duration" || $0.id == "consistency" }
    }

    private func compositeScore(for point: SleepAlignmentScorePoint) -> Double {
        if includesTimingAndPhase {
            return extrapolatedCompositeScore([
                (score: point.durationScore, weight: 0.35),
                (score: point.timingScore, weight: 0.30),
                (score: point.phaseScore, weight: 0.20),
                (score: point.consistencyScore, weight: 0.15),
            ])
        }

        return extrapolatedCompositeScore([
            (score: point.durationScore, weight: 0.35),
            (score: point.consistencyScore, weight: 0.15),
        ])
    }

    private func extrapolatedCompositeScore(_ components: [(score: Double, weight: Double)])
        -> Double
    {
        let activeComponents = components.compactMap { component -> (score: Double, weight: Double)? in
            let score = min(max(component.score, 0), 1)
            guard score > ignoredComponentThreshold, component.weight > 0 else { return nil }
            return (score: score, weight: component.weight)
        }
        let activeWeight = activeComponents.reduce(0.0) { $0 + $1.weight }
        guard activeWeight > 0 else { return 0 }

        let weightedScore = activeComponents.reduce(1.0) { product, component in
            product * pow(component.score, component.weight / activeWeight)
        }
        return min(max(weightedScore * maximumScore, 0), maximumScore)
    }

    private func isIgnored(_ score: Double) -> Bool {
        score >= 0 && score <= ignoredComponentThreshold
    }

    private func formatScore(_ value: Double?) -> String {
        guard let value else { return "-" }
        return "\(Int(value.rounded()))"
    }

    private func formatSignedScore(_ value: Double?) -> String {
        guard let value else { return "-" }
        let rounded = Int(value.rounded())
        return rounded >= 0 ? "+\(rounded)" : "\(rounded)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 8)

                Text(formatScore(latestPoint?.trendScore))
                    .font(.headline.weight(.semibold))
                    .foregroundColor(theme.actionPrimary)

                DashboardHistoryRangeChip(range: $historyRange, theme: theme)
            }

            if plottedSeries.isEmpty {
                Text("Track a completed night with an ideal sleep and wake time to unlock your alignment trend.")
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 24)
            } else {
                HStack(spacing: 8) {
                    MovingAverageInsightPill(
                        title: "daily",
                        value: formatScore(selectedPoint?.dailyScore),
                        subtitle: formatSignedScore(selectedDailyDelta),
                        tint: theme.actionPrimary
                    )

                    MovingAverageInsightPill(
                        title: "trend",
                        value: formatScore(selectedPoint?.trendScore),
                        subtitle: trendDirectionText,
                        tint: trendColor
                    )

                    MovingAverageInsightPill(
                        title: "main drag",
                        value: weakestComponent?.title ?? "-",
                        subtitle: formatScore((weakestComponent?.score).map { $0 * 100 }),
                        tint: weakestComponent?.tint ?? theme.textSecondary
                    )

                    AlignmentStreakInsightPill(
                        currentStreak: currentTargetStreak,
                        bestStreak: bestTargetStreak
                    )
                }

                Chart {
                    ForEach(plottedSeries) { point in
                        BarMark(
                            x: .value("Date", point.date, unit: .day),
                            y: .value("Daily score", point.dailyScore)
                        )
                        .foregroundStyle(
                            point.dailyScore >= targetScore
                                ? .green.opacity(0.68)
                                : Color.orange.opacity(0.65)
                        )
                    }

                    ForEach(plottedSeries) { point in
                        LineMark(
                            x: .value("Date", point.date, unit: .day),
                            y: .value("Trend score", point.trendScore)
                        )
                        .foregroundStyle(theme.actionPrimary)
                        .lineStyle(StrokeStyle(lineWidth: 3))
                        .interpolationMethod(.catmullRom)
                    }

                    RuleMark(y: .value("Target", targetScore))
                        .foregroundStyle(.green.opacity(0.65))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))

                    if let selectedPoint {
                        RuleMark(x: .value("Selected", selectedPoint.date, unit: .day))
                            .foregroundStyle(.white.opacity(0.4))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))

                        PointMark(
                            x: .value("Date", selectedPoint.date, unit: .day),
                            y: .value("Trend score", selectedPoint.trendScore)
                        )
                        .foregroundStyle(.white)
                        .symbolSize(56)
                    }
                }
                .chartXSelection(value: selectionBinding)
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 25, 50, 70, 100]) { value in
                        if let score = value.as(Int.self) {
                            AxisValueLabel("\(score)")
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                        AxisValueLabel(format: .dateTime.month().day())
                    }
                }
                .frame(height: 220)
                .accessibilityIdentifier("demo.dashboard.chart.score")

                if let selectedPoint {
                    HStack {
                        Text(
                            selectedPoint.date.formatted(
                                date: .abbreviated,
                                time: .omitted
                            )
                        )
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)

                        Spacer()

                        HStack(spacing: 6) {
                            Text("Score \(formatScore(selectedPoint.dailyScore))")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.textPrimary)

                            Text("•")
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)

                            let delta = selectedPoint.dailyScore - targetScore
                            Text("\(formatSignedScore(delta)) vs target")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(delta >= 0 ? .green : .orange)
                        }
                    }

                    VStack(spacing: 8) {
                        ForEach(components(for: selectedPoint.source)) { component in
                            AlignmentComponentRow(component: component, theme: theme)
                        }
                    }
                    .padding(.top, 2)
                }
            }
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

private struct AlignmentComponentRow: View {
    let component: HomeSleepAlignmentCard.AlignmentComponent
    let theme: AppTheme

    private var percent: Double {
        component.score * 100.0
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(component.title)
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.textSecondary)
                .frame(width: 82, alignment: .leading)

            ProgressView(value: component.score, total: 1.0)
                .tint(component.tint)
                .progressViewStyle(.linear)
                .opacity(component.isIgnored ? 0.45 : 1.0)

            Text(component.isIgnored ? "Ignored" : "\(Int(percent.rounded()))")
                .font(.caption.weight(.semibold))
                .foregroundColor(component.isIgnored ? theme.textSecondary : theme.textPrimary)
                .monospacedDigit()
                .frame(width: 48, alignment: .trailing)
        }
    }
}

private struct AlignmentStreakInsightPill: View {
    let currentStreak: Int
    let bestStreak: Int
    private let flameSize: CGFloat = 18

    private var valueText: String {
        currentStreak > 0 ? "\(currentStreak)" : "0"
    }

    private var subtitleText: String {
        bestStreak > 0 ? "best \(bestStreak)d" : "hit 70+"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
//            Text("STREAK")
//                .font(.system(size: 10, weight: .bold))
//                .foregroundColor(.secondary)
//                .lineLimit(1)
//                .minimumScaleFactor(0.8)

            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.yellow, .orange, .red],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: .orange.opacity(0.35), radius: 4, x: 0, y: 0)
                    .frame(width: flameSize, height: flameSize)

                Text(valueText)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.orange)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .monospacedDigit()
            }

            Text(subtitleText)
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

private struct HomeTimingCard: View {
    let sleepSeries: [SleepTimingAveragePoint]
    let wakeSeries: [SleepTimingAveragePoint]
    let targetSleepOffset: Double?
    let targetWakeOffset: Double?
    let targetDurationHours: Double
    @Binding var metric: DashboardTimingMetric
    @Binding var historyRange: DashboardHistoryRange
    let theme: AppTheme

    @State private var selectedDate: Date?

    private struct PairedNight: Identifiable {
        var id: Date { date }
        let date: Date
        let sleep: SleepTimingAveragePoint
        let wake: SleepTimingAveragePoint
    }

    private var series: [SleepTimingAveragePoint] {
        switch metric {
        case .sleep: sleepSeries
        case .wake: wakeSeries
        case .both: sleepSeries
        }
    }

    private var targetOffset: Double? {
        switch metric {
        case .sleep: targetSleepOffset
        case .wake: targetWakeOffset
        case .both: nil
        }
    }

    private var pairedNights: [PairedNight] {
        let wakeByDate = Dictionary(uniqueKeysWithValues: wakeSeries.map { ($0.date, $0) })
        return sleepSeries.compactMap { sleep in
            guard let wake = wakeByDate[sleep.date] else { return nil }
            return PairedNight(date: sleep.date, sleep: sleep, wake: wake)
        }
    }

    private var latestPoint: SleepTimingAveragePoint? {
        series.last
    }

    private var selectedPoint: SleepTimingAveragePoint? {
        nearestPoint(in: series, to: selectedDate) ?? latestPoint
    }

    private var selectedPair: PairedNight? {
        nearestPair(to: selectedDate) ?? pairedNights.last
    }

    private var lookbackPoint: SleepTimingAveragePoint? {
        guard series.count > 7 else { return nil }
        return series[series.count - 8]
    }

    private var selectionBinding: Binding<Date?> {
        Binding {
            selectedDate
        } set: { newValue in
            guard let newValue else {
                selectedDate = nil
                return
            }
            selectedDate = nearestDate(to: newValue)
        }
    }

    private var chartDomain: ClosedRange<Double> {
        var values: [Double] = []
        switch metric {
        case .sleep, .wake:
            values.append(contentsOf: series.map(\.actualOffset))
            values.append(contentsOf: series.compactMap(\.movingAverageOffset))
            if let targetOffset {
                values.append(targetOffset)
            }
        case .both:
            values.append(contentsOf: sleepSeries.map(\.actualOffset))
            values.append(contentsOf: wakeSeries.map(\.actualOffset))
            values.append(contentsOf: sleepSeries.compactMap(\.movingAverageOffset))
            values.append(contentsOf: wakeSeries.compactMap(\.movingAverageOffset))
            if let targetSleepOffset { values.append(targetSleepOffset) }
            if let targetWakeOffset { values.append(targetWakeOffset) }
        }

        guard let dataMin = values.min(), let dataMax = values.max() else {
            return (-14)...(-4)
        }

        let dataRange = max(0.25, dataMax - dataMin)
        let padding = max(0.35, dataRange * 0.12)
        let lower = dataMin - padding
        let upper = dataMax + padding
        // invert so earlier evening sits at the top, matching the week chart
        return (-upper)...(-lower)
    }

    private func plotY(_ offset: Double) -> Double {
        -offset
    }

    private var versusAverageHours: Double? {
        guard
            let selected = selectedPoint,
            let average = selected.movingAverageOffset
        else { return nil }
        return selected.actualOffset - average
    }

    private var sleepVersusAverageHours: Double? {
        guard
            let selected = selectedPair?.sleep,
            let average = selected.movingAverageOffset
        else { return nil }
        return selected.actualOffset - average
    }

    private var wakeVersusAverageHours: Double? {
        guard
            let selected = selectedPair?.wake,
            let average = selected.movingAverageOffset
        else { return nil }
        return selected.actualOffset - average
    }

    private var versusIdealHours: Double? {
        guard let selected = selectedPoint, let targetOffset else { return nil }
        return selected.actualOffset - targetOffset
    }

    private var averageDriftHours: Double? {
        guard
            let latest = latestPoint?.movingAverageOffset,
            let previous = lookbackPoint?.movingAverageOffset
        else { return nil }
        return latest - previous
    }

    private var selectedNightHours: Double? {
        guard let pair = selectedPair else { return nil }
        return pair.wake.actualOffset - pair.sleep.actualOffset
    }

    private var averageNightHours: Double? {
        guard
            let pair = selectedPair,
            let sleepAverage = pair.sleep.movingAverageOffset,
            let wakeAverage = pair.wake.movingAverageOffset
        else { return nil }
        return wakeAverage - sleepAverage
    }

    private var nightVersusAverageHours: Double? {
        guard let selectedNightHours, let averageNightHours else { return nil }
        return selectedNightHours - averageNightHours
    }

    private var progressText: String {
        guard
            let targetOffset,
            let latest = latestPoint?.movingAverageOffset,
            let previous = lookbackPoint?.movingAverageOffset
        else {
            return series.count >= 7 ? "Need more nights" : "Need 7 nights"
        }

        let latestDistance = abs(latest - targetOffset)
        let previousDistance = abs(previous - targetOffset)
        if latestDistance < previousDistance - 0.04 { return "Toward ideal" }
        if latestDistance > previousDistance + 0.04 { return "Away from ideal" }
        return "Holding pattern"
    }

    private var progressColor: Color {
        switch progressText {
        case "Toward ideal": TimingPalette.earlier
        case "Away from ideal": TimingPalette.later
        default: theme.textSecondary
        }
    }

    private func nearestPoint(
        in points: [SleepTimingAveragePoint],
        to date: Date?
    ) -> SleepTimingAveragePoint? {
        guard let date else { return nil }
        return points.min(by: {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        })
    }

    private func nearestPair(to date: Date?) -> PairedNight? {
        guard let date else { return nil }
        return pairedNights.min(by: {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        })
    }

    private func nearestDate(to date: Date) -> Date? {
        if metric == .both {
            return nearestPair(to: date)?.date
        }
        return nearestPoint(in: series, to: date)?.date
    }

    private func directionColor(_ hours: Double?) -> Color {
        guard let hours else { return theme.textSecondary }
        if abs(hours) <= 0.008 { return TimingPalette.earlier }
        return hours > 0 ? TimingPalette.later : TimingPalette.earlier
    }

    private func formatSignedMinutes(_ hours: Double?) -> String {
        guard let hours else { return "-" }
        if abs(hours) <= 0.008 { return "same time" }

        let totalMinutes = Int((abs(hours) * 60.0).rounded())
        let hourPart = totalMinutes / 60
        let minutePart = totalMinutes % 60
        let direction = hours > 0 ? "later" : "earlier"

        if hourPart > 0 && minutePart > 0 {
            return "\(hourPart)h \(minutePart)m \(direction)"
        }
        if hourPart > 0 {
            return "\(hourPart)h \(direction)"
        }
        return "\(minutePart)m \(direction)"
    }

    private func formatNightLength(_ hours: Double?) -> String {
        guard let hours else { return "-" }
        let totalMinutes = max(0, Int((hours * 60.0).rounded()))
        let hourPart = totalMinutes / 60
        let minutePart = totalMinutes % 60
        if minutePart == 0 {
            return "\(hourPart)h"
        }
        return "\(hourPart)h \(minutePart)m"
    }

    private func formatNightDelta(_ hours: Double?) -> String {
        guard let hours else { return "vs 7-night avg" }
        if abs(hours) <= 0.008 { return "same length" }
        let totalMinutes = Int((abs(hours) * 60.0).rounded())
        let hourPart = totalMinutes / 60
        let minutePart = totalMinutes % 60
        let direction = hours > 0 ? "longer" : "shorter"
        if hourPart > 0 && minutePart > 0 {
            return "\(hourPart)h \(minutePart)m \(direction)"
        }
        if hourPart > 0 {
            return "\(hourPart)h \(direction)"
        }
        return "\(minutePart)m \(direction)"
    }

    private func averageDurationHours(for pair: PairedNight) -> Double? {
        guard
            let sleep = pair.sleep.movingAverageOffset,
            let wake = pair.wake.movingAverageOffset
        else { return nil }
        return wake - sleep
    }

    private var durationAverageRange: ClosedRange<Double> {
        let hours = pairedNights.compactMap(averageDurationHours)
        guard let minHours = hours.min(), let maxHours = hours.max() else {
            return (targetDurationHours - 1)...targetDurationHours
        }
        let span = max(maxHours - minHours, 0.2)
        return minHours...(minHours + span)
    }

    private func durationRichness(hours: Double) -> Double {
        let range = durationAverageRange
        let linear = min(
            max((hours - range.lowerBound) / (range.upperBound - range.lowerBound), 0),
            1
        )
        // pull mid values toward the ends so the wash reads more clearly
        return min(max((linear - 0.5) * 1.35 + 0.5, 0), 1)
    }

    private func durationGradient(isSleep: Bool) -> LinearGradient {
        let hours = pairedNights.compactMap(averageDurationHours)
        let colors: [Color]
        if hours.count < 2 {
            let fallback = isSleep ? TimingPalette.sleep : TimingPalette.wake
            colors = [fallback, fallback]
        } else {
            let strideBy = max(1, hours.count / 24)
            var sampled = stride(from: 0, to: hours.count, by: strideBy).map { hours[$0] }
            if sampled.last != hours.last {
                sampled.append(hours.last!)
            }
            colors = sampled.map { value in
                let richness = durationRichness(hours: value)
                return isSleep
                    ? TimingPalette.sleepAverage(richness: richness)
                    : TimingPalette.wakeAverage(richness: richness)
            }
        }

        return LinearGradient(
            colors: colors,
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    @ChartContentBuilder
    private func durationTintedLineMarks(
        series: [SleepTimingAveragePoint],
        seriesName: String,
        isSleep: Bool
    ) -> some ChartContent {
        let gradient = durationGradient(isSleep: isSleep)
        ForEach(series) { point in
            if let average = point.movingAverageOffset {
                LineMark(
                    x: .value("Date", point.date, unit: .day),
                    y: .value("Average", plotY(average)),
                    series: .value("Metric", seriesName)
                )
                .foregroundStyle(gradient)
                .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round))
                .interpolationMethod(.catmullRom)
            }
        }
    }

    private var headlineView: some View {
        Group {
            if metric == .both, let pair = selectedPair {
                HStack(spacing: 4) {
                    Text(SleepDataUtils.formatClockTime24Hour(offset: pair.sleep.actualOffset))
                        .foregroundColor(TimingPalette.sleep)
                    Text("–")
                        .foregroundColor(theme.textSecondary)
                    Text(SleepDataUtils.formatClockTime24Hour(offset: pair.wake.actualOffset))
                        .foregroundColor(TimingPalette.wake)
                }
                .font(.subheadline.weight(.semibold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            } else {
                Text(
                    selectedPoint.map {
                        SleepDataUtils.formatClockTime24Hour(offset: $0.actualOffset)
                    } ?? "-"
                )
                .font(.headline.weight(.semibold))
                .foregroundColor(metric.accent)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("Timing metric", selection: $metric) {
                    ForEach(DashboardTimingMetric.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: metric == .both ? 230 : 188)
                .accessibilityIdentifier("demo.dashboard.timing.metric")

                Spacer(minLength: 6)

                headlineView

                DashboardHistoryRangeChip(range: $historyRange, theme: theme)
            }

            if series.isEmpty {
                Text("Track a completed night to see when you sleep against your average.")
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 24)
            } else {
                if metric == .both {
                    HStack(spacing: 8) {
                        MovingAverageInsightPill(
                            title: "sleep vs avg",
                            value: formatSignedMinutes(sleepVersusAverageHours),
                            subtitle: "bedtime",
                            tint: directionColor(sleepVersusAverageHours)
                        )

                        MovingAverageInsightPill(
                            title: "wake vs avg",
                            value: formatSignedMinutes(wakeVersusAverageHours),
                            subtitle: "wake time",
                            tint: directionColor(wakeVersusAverageHours)
                        )

                        MovingAverageInsightPill(
                            title: "night",
                            value: formatNightLength(selectedNightHours),
                            subtitle: formatNightDelta(nightVersusAverageHours),
                            tint: theme.actionPrimary
                        )
                    }
                } else {
                    HStack(spacing: 8) {
                        MovingAverageInsightPill(
                            title: "vs average",
                            value: formatSignedMinutes(versusAverageHours),
                            subtitle: "than 7-night avg",
                            tint: directionColor(versusAverageHours)
                        )

                        MovingAverageInsightPill(
                            title: "vs ideal",
                            value: formatSignedMinutes(versusIdealHours),
                            subtitle: targetOffset == nil ? "set a goal time" : "from your target",
                            tint: directionColor(versusIdealHours)
                        )

                        MovingAverageInsightPill(
                            title: "avg drift",
                            value: formatSignedMinutes(averageDriftHours),
                            subtitle: progressText,
                            tint: progressColor
                        )
                    }
                }

                Chart {
                    if metric == .both {
                        bothChartMarks
                    } else {
                        singleChartMarks
                    }
                }
                .chartXSelection(value: selectionBinding)
                .chartYScale(domain: chartDomain)
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 5)) { value in
                        if let offset = value.as(Double.self) {
                            AxisValueLabel(SleepDataUtils.formatTimeLabel(offset: -offset))
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                        AxisValueLabel(format: .dateTime.month().day())
                    }
                }
                .chartPlotStyle { plotArea in
                    plotArea.clipped()
                }
                .frame(height: 220)
                .accessibilityIdentifier("demo.dashboard.chart.timing")

                HStack {
                    Text(
                        selectedPoint?.date.formatted(
                            date: .abbreviated,
                            time: .omitted
                        ) ?? "Latest"
                    )
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)

                    Spacer()

                    footerSummary
                }
            }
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
        .onChange(of: metric) { _, _ in
            selectedDate = nil
        }
    }

    @ViewBuilder
    private var footerSummary: some View {
        if metric == .both, let pair = selectedPair {
            HStack(spacing: 6) {
                Text(SleepDataUtils.formatClockTime24Hour(offset: pair.sleep.actualOffset))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(TimingPalette.sleep)
                Text("–")
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
                Text(SleepDataUtils.formatClockTime24Hour(offset: pair.wake.actualOffset))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(TimingPalette.wake)
            }
        } else if let selected = selectedPoint {
            HStack(spacing: 6) {
                Text(SleepDataUtils.formatClockTime24Hour(offset: selected.actualOffset))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(theme.textPrimary)

                if versusAverageHours != nil {
                    Text("•")
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)

                    Text(formatSignedMinutes(versusAverageHours))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(directionColor(versusAverageHours))
                }
            }
        }
    }

    @ChartContentBuilder
    private var singleChartMarks: some ChartContent {
        if let targetOffset {
            RuleMark(y: .value("Ideal", plotY(targetOffset)))
                .foregroundStyle(metric.accent.opacity(0.7))
                .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))

            ForEach(series) { point in
                if let average = point.movingAverageOffset {
                    AreaMark(
                        x: .value("Date", point.date, unit: .day),
                        yStart: .value("Ideal", plotY(targetOffset)),
                        yEnd: .value("Average", plotY(average))
                    )
                    .foregroundStyle(
                        average >= targetOffset
                            ? TimingPalette.later.opacity(0.14)
                            : TimingPalette.earlier.opacity(0.14)
                    )
                }
            }
        }

        ForEach(series) { point in
            if let average = point.movingAverageOffset {
                let later = point.actualOffset > average
                BarMark(
                    x: .value("Date", point.date, unit: .day),
                    yStart: .value("Average", plotY(average)),
                    yEnd: .value("Actual", plotY(point.actualOffset)),
                    width: .fixed(selectedPoint?.date == point.date ? 3 : 1.6)
                )
                .foregroundStyle(
                    later
                        ? TimingPalette.later.opacity(0.78)
                        : TimingPalette.earlier.opacity(0.78)
                )
            }
        }

        ForEach(series) { point in
            let laterThanAverage =
                point.movingAverageOffset.map { point.actualOffset > $0 } ?? false
            PointMark(
                x: .value("Date", point.date, unit: .day),
                y: .value("Actual", plotY(point.actualOffset))
            )
            .foregroundStyle(laterThanAverage ? TimingPalette.later : TimingPalette.earlier)
            .symbolSize(selectedPoint?.date == point.date ? 52 : 18)
        }

        if metric == .sleep {
            durationTintedLineMarks(series: sleepSeries, seriesName: "Sleep", isSleep: true)
        } else {
            durationTintedLineMarks(series: wakeSeries, seriesName: "Wake", isSleep: false)
        }

        if let selected = selectedPoint {
            RuleMark(x: .value("Selected", selected.date, unit: .day))
                .foregroundStyle(.white.opacity(0.35))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))

            PointMark(
                x: .value("Date", selected.date, unit: .day),
                y: .value("Actual", plotY(selected.actualOffset))
            )
            .foregroundStyle(.white)
            .symbolSize(56)
        }
    }

    @ChartContentBuilder
    private var bothChartMarks: some ChartContent {
        if let targetSleepOffset {
            RuleMark(y: .value("Ideal sleep", plotY(targetSleepOffset)))
                .foregroundStyle(TimingPalette.sleep.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 1.1, dash: [4, 4]))
        }

        if let targetWakeOffset {
            RuleMark(y: .value("Ideal wake", plotY(targetWakeOffset)))
                .foregroundStyle(TimingPalette.wake.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 1.1, dash: [4, 4]))
        }

        ForEach(pairedNights) { pair in
            if let sleepAverage = pair.sleep.movingAverageOffset,
                let wakeAverage = pair.wake.movingAverageOffset
            {
                AreaMark(
                    x: .value("Date", pair.date, unit: .day),
                    yStart: .value("Sleep average", plotY(sleepAverage)),
                    yEnd: .value("Wake average", plotY(wakeAverage))
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            TimingPalette.sleep.opacity(0.18),
                            TimingPalette.wake.opacity(0.12),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }

        ForEach(sleepSeries) { point in
            PointMark(
                x: .value("Date", point.date, unit: .day),
                y: .value("Sleep", plotY(point.actualOffset))
            )
            .foregroundStyle(TimingPalette.sleep)
            .symbolSize(selectedPair?.date == point.date ? 44 : 14)
        }

        ForEach(wakeSeries) { point in
            PointMark(
                x: .value("Date", point.date, unit: .day),
                y: .value("Wake", plotY(point.actualOffset))
            )
            .foregroundStyle(TimingPalette.wake)
            .symbolSize(selectedPair?.date == point.date ? 44 : 14)
        }

        durationTintedLineMarks(series: sleepSeries, seriesName: "Sleep", isSleep: true)
        durationTintedLineMarks(series: wakeSeries, seriesName: "Wake", isSleep: false)

        if let selected = selectedPair {
            RuleMark(x: .value("Selected", selected.date, unit: .day))
                .foregroundStyle(.white.opacity(0.35))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))

            PointMark(
                x: .value("Date", selected.date, unit: .day),
                y: .value("Sleep", plotY(selected.sleep.actualOffset))
            )
            .foregroundStyle(.white)
            .symbolSize(48)

            PointMark(
                x: .value("Date", selected.date, unit: .day),
                y: .value("Wake", plotY(selected.wake.actualOffset))
            )
            .foregroundStyle(.white)
            .symbolSize(48)
        }
    }
}

private struct HomeMovingAverageCard: View {
    let series: [SleepMovingAveragePoint]
    let targetDurationHours: Double
    @Binding var window: DashboardMovingAverageWindow
    @Binding var historyRange: DashboardHistoryRange
    let theme: AppTheme

    @State private var selectedDate: Date?

    private enum MovingAverageTargetZone: String {
        case above = "Above Target"
        case below = "Below Target"

        var tint: Color {
            switch self {
            case .above:
                return .green.opacity(0.22)
            case .below:
                return .red.opacity(0.22)
            }
        }
    }

    private struct MovingAverageAreaPoint: Identifiable {
        let id: String
        let date: Date
        let hours: Double
    }

    private struct MovingAverageAreaSegment: Identifiable {
        let id: Int
        let zone: MovingAverageTargetZone
        let points: [MovingAverageAreaPoint]
    }

    private var plottedSeries: [SleepMovingAveragePoint] {
        series.filter { $0.movingAverageHours != nil }
    }

    private func targetZone(for hours: Double) -> MovingAverageTargetZone {
        hours >= targetDurationHours ? .above : .below
    }

    private var areaSegments: [MovingAverageAreaSegment] {
        let values: [(date: Date, hours: Double)] = plottedSeries.compactMap { point in
            guard let hours = point.movingAverageHours else { return nil }
            return (point.date, hours)
        }

        guard let first = values.first else { return [] }

        var segments: [MovingAverageAreaSegment] = []
        var segmentID = 0
        var activeZone = targetZone(for: first.hours)
        var activePoints: [MovingAverageAreaPoint] = [
            MovingAverageAreaPoint(
                id: "\(segmentID)-0",
                date: first.date,
                hours: first.hours
            )
        ]

        for index in 1..<values.count {
            let previous = values[index - 1]
            let current = values[index]

            let previousZone = targetZone(for: previous.hours)
            let currentZone = targetZone(for: current.hours)

            if previousZone == currentZone
                || abs(current.hours - previous.hours) < 0.000_001
            {
                activePoints.append(
                    MovingAverageAreaPoint(
                        id: "\(segmentID)-\(index)",
                        date: current.date,
                        hours: current.hours
                    )
                )
                continue
            }

            let ratio = (targetDurationHours - previous.hours)
                / (current.hours - previous.hours)
            let clampedRatio = min(max(ratio, 0), 1)
            let crossingDate = previous.date.addingTimeInterval(
                current.date.timeIntervalSince(previous.date) * clampedRatio
            )

            let crossingPoint = MovingAverageAreaPoint(
                id: "\(segmentID)-cross-\(index)",
                date: crossingDate,
                hours: targetDurationHours
            )
            activePoints.append(crossingPoint)

            segments.append(
                MovingAverageAreaSegment(
                    id: segmentID,
                    zone: activeZone,
                    points: activePoints
                )
            )

            segmentID += 1
            activeZone = currentZone
            activePoints = [
                MovingAverageAreaPoint(
                    id: "\(segmentID)-cross-\(index)",
                    date: crossingDate,
                    hours: targetDurationHours
                ),
                MovingAverageAreaPoint(
                    id: "\(segmentID)-\(index)",
                    date: current.date,
                    hours: current.hours
                ),
            ]
        }

        segments.append(
            MovingAverageAreaSegment(
                id: segmentID,
                zone: activeZone,
                points: activePoints
            )
        )

        return segments
    }

    private var latestPoint: SleepMovingAveragePoint? {
        plottedSeries.last
    }

    private var lookbackPoint: SleepMovingAveragePoint? {
        guard plottedSeries.count > window.nightCount else { return nil }
        return plottedSeries[plottedSeries.count - window.nightCount - 1]
    }

    private var selectedPoint: SleepMovingAveragePoint? {
        nearestPoint(to: selectedDate) ?? latestPoint
    }

    private var selectionBinding: Binding<Date?> {
        Binding {
            selectedDate
        } set: { newValue in
            guard let newValue else {
                selectedDate = nil
                return
            }
            selectedDate = nearestPoint(to: newValue)?.date
        }
    }

    private var chartDomain: ClosedRange<Double> {
        let dataValues = plottedSeries.compactMap(\.movingAverageHours)
        guard let dataMin = dataValues.min(), let dataMax = dataValues.max() else {
            return 6...9
        }

        // Keep the line readable while minimizing dead space above/below the trend.
        let dataRange = max(0.01, dataMax - dataMin)
        let padding = max(0.18, dataRange * 0.12)

        var lower = max(0, dataMin - padding)
        var upper = min(12, dataMax + padding)

        // Ensure the target line is still visible without adding large empty margins.
        if targetDurationHours < lower {
            lower = max(0, targetDurationHours - 0.14)
        } else if targetDurationHours > upper {
            upper = min(12, targetDurationHours + 0.14)
        }

        if upper - lower < 0.9 {
            let midpoint = (upper + lower) / 2.0
            lower = max(0, midpoint - 0.45)
            upper = min(12, midpoint + 0.45)
        }

        return lower...upper
    }

    private var lookbackTrendText: String {
        guard
            let latest = latestPoint?.movingAverageHours,
            let previous = lookbackPoint?.movingAverageHours
        else {
            return "-"
        }

        let delta = latest - previous
        let prefix = delta >= 0 ? "+" : ""
        return "\(prefix)\(String(format: "%.1f", delta))h \(window.lookbackLabel)"
    }

    private var lookbackDeltaHours: Double? {
        guard
            let latest = latestPoint?.movingAverageHours,
            let previous = lookbackPoint?.movingAverageHours
        else { return nil }
        return latest - previous
    }

    private var latestTargetDeltaHours: Double? {
        guard let latest = latestPoint?.movingAverageHours else { return nil }
        return latest - targetDurationHours
    }

    private var rangeHours: (Double, Double)? {
        let values = plottedSeries.compactMap(\.movingAverageHours)
        guard let minValue = values.min(), let maxValue = values.max() else {
            return nil
        }
        return (minValue, maxValue)
    }

    private var rangeText: String {
        guard let rangeHours else { return "-" }
        return "\(String(format: "%.1f", rangeHours.0))-\(String(format: "%.1f", rangeHours.1))h"
    }

    private var trendDirectionText: String {
        guard let delta = lookbackDeltaHours else { return window.needMoreNightsText }
        if delta > 0.05 { return "Improving" }
        if delta < -0.05 { return "Declining" }
        return "Stable"
    }

    private var trendColor: Color {
        guard let delta = lookbackDeltaHours else { return theme.textSecondary }
        if delta > 0.05 { return .green }
        if delta < -0.05 { return .red }
        return .orange
    }

    private var targetDirectionText: String {
        guard let delta = latestTargetDeltaHours else { return "-" }
        if delta >= 0 { return "Above target" }
        return "Below target"
    }

    private var targetDeltaColor: Color {
        guard let delta = latestTargetDeltaHours else { return theme.textSecondary }
        return delta >= 0 ? .green : .orange
    }

    private func nearestPoint(to date: Date?) -> SleepMovingAveragePoint? {
        guard let date else { return nil }
        return plottedSeries.min(by: {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        })
    }

    private func formatHours(_ value: Double?) -> String {
        guard let value else { return "-" }
        return "\(String(format: "%.1f", value))h"
    }

    private func formatSignedHours(_ value: Double?) -> String {
        guard let value else { return "-" }
        let prefix = value >= 0 ? "+" : ""
        return "\(prefix)\(String(format: "%.1f", value))h"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("Moving average window", selection: $window) {
                    ForEach(DashboardMovingAverageWindow.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 188)
                .accessibilityIdentifier("demo.dashboard.trend.window")

                Spacer(minLength: 8)

                Text(formatHours(latestPoint?.movingAverageHours))
                    .font(.headline.weight(.semibold))
                    .foregroundColor(theme.actionPrimary)

                DashboardHistoryRangeChip(range: $historyRange, theme: theme)
            }

            if plottedSeries.isEmpty {
                Text(window.emptyStateText)
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 24)
            } else {
                HStack(spacing: 8) {
                    MovingAverageInsightPill(
                        title: window.lookbackLabel,
                        value: formatSignedHours(lookbackDeltaHours),
                        subtitle: trendDirectionText,
                        tint: trendColor
                    )

                    MovingAverageInsightPill(
                        title: "vs target",
                        value: formatSignedHours(latestTargetDeltaHours),
                        subtitle: targetDirectionText,
                        tint: targetDeltaColor
                    )

                    MovingAverageInsightPill(
                        title: "range",
                        value: rangeText,
                        subtitle: "selected span",
                        tint: theme.actionPrimary
                    )
                }

                Chart {
                    ForEach(areaSegments) { segment in
                        ForEach(segment.points) { point in
                            AreaMark(
                                x: .value("Date", point.date, unit: .day),
                                yStart: .value("Target", targetDurationHours),
                                yEnd: .value("Rolling average", point.hours),
                                series: .value("Segment", segment.id)
                            )
                            .foregroundStyle(
                                by: .value("Target Zone", segment.zone.rawValue)
                            )
                        }
                    }

                    ForEach(plottedSeries) { point in
                        if let hours = point.movingAverageHours {
                            LineMark(
                                x: .value("Date", point.date, unit: .day),
                                y: .value("Rolling average", hours)
                            )
                            .foregroundStyle(theme.actionPrimary)
                            .lineStyle(StrokeStyle(lineWidth: 3))
                            .interpolationMethod(.catmullRom)
                        }
                    }

                    RuleMark(y: .value("Target", targetDurationHours))
                        .foregroundStyle(.gray.opacity(0.8))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))

                    if let selected = selectedPoint,
                        let selectedHours = selected.movingAverageHours
                    {
                        RuleMark(x: .value("Selected", selected.date, unit: .day))
                            .foregroundStyle(.white.opacity(0.4))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))

                        PointMark(
                            x: .value("Date", selected.date, unit: .day),
                            y: .value("Rolling average", selectedHours)
                        )
                        .foregroundStyle(.white)
                        .symbolSize(56)
                    }
                }
                .chartXSelection(value: selectionBinding)
                .chartForegroundStyleScale([
                    MovingAverageTargetZone.above.rawValue:
                        MovingAverageTargetZone.above.tint,
                    MovingAverageTargetZone.below.rawValue:
                        MovingAverageTargetZone.below.tint,
                ])
                .chartYScale(domain: chartDomain)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        if let hours = value.as(Double.self) {
                            AxisValueLabel("\(String(format: "%.1f", hours))h")
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                        AxisValueLabel(format: .dateTime.month().day())
                    }
                }
                .chartPlotStyle { plotArea in
                    plotArea.clipped()
                }
                .frame(height: 220)
                .accessibilityIdentifier("demo.dashboard.chart.trend")

                HStack {
                    Text(
                        selectedPoint?.date.formatted(
                            date: .abbreviated,
                            time: .omitted
                        ) ?? "Latest"
                    )
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)

                    Spacer()

                    if let selected = selectedPoint?.movingAverageHours {
                        HStack(spacing: 6) {
                            Text("Avg \(formatHours(selected))")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.textPrimary)

                            let delta = selected - targetDurationHours
                            Text("•")
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)

                            Text("\(formatSignedHours(delta)) vs target")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(delta >= 0 ? .green : .orange)
                        }
                    }
                }

                Text(lookbackTrendText)
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
            }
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
        .onChange(of: window) { _, _ in
            selectedDate = nil
        }
    }
}

struct DashboardHistoryRangeChip: View {
    @Binding var range: DashboardHistoryRange
    let theme: AppTheme

    var body: some View {
        Button {
            range = range == .ninetyDays ? .all : .ninetyDays
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                    .font(.system(size: 11, weight: .semibold))
                Text(range.rawValue)
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
            }
            .foregroundColor(theme.textPrimary)
            .frame(width: 58, height: 32)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(theme.actionPrimary.opacity(0.35), lineWidth: 1)
            )
        }
        .accessibilityLabel(
            range == .ninetyDays
                ? "Show all chart history"
                : "Show past 90 days"
        )
        .accessibilityIdentifier("demo.dashboard.history-range")
    }
}

private struct MovingAverageInsightPill: View {
    let title: String
    let value: String
    let subtitle: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(subtitle)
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

struct StatView: View {
    let title: String
    let value: String
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10, weight: .bold))  // Smaller title
                .foregroundColor(theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(value)
                .font(.system(size: 20, weight: .semibold))  // Slightly smaller value
                .foregroundColor(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)  // Allow shrinking
        }
    }
}

struct StreakIndicatorView: View {
    let streak: Int
    private let flameSize: CGFloat = 20

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .font(.system(size: 18)) // Larger flame
                .foregroundStyle(
                    LinearGradient(
                        colors: [.yellow, .orange, .red],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .orange.opacity(0.35), radius: 4, x: 0, y: 0)
                .opacity(0.92)
                .frame(width: flameSize, height: flameSize)

            Text("\(streak)")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(.primary)

            // Text("day streak")
            //     .font(.system(size: 12, weight: .medium))
            //     .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .fixedSize()
        .background(
            Capsule()
                .fill(Color.orange.opacity(0.1)) // Subtle highlight background
                .overlay(
                    Capsule()
                        .stroke(Color.orange.opacity(0.2), lineWidth: 1)
                )
        )
        .transaction { transaction in
            transaction.animation = nil
        }
    }
}
