import SwiftData
import SwiftUI

struct SleepDashboardView: View {
    @ObservedObject var sleepSettings = SleepSettings.shared
    @Environment(\.modelContext) private var context
    @EnvironmentObject var strategyManager: StrategyManager
    @Environment(\.colorScheme) var colorScheme

    // Fetch generic sleep profile to display stats
    @Query private var profiles: [BlockedProfiles]
    @Query(sort: \BlockedProfileSession.startTime, order: .reverse) private
        var sessions: [BlockedProfileSession]

    @State private var viewMode: ViewMode = .week
    @State private var showingSettings = false
    @State private var showingLogs = false
    @State private var chartData: [DailySleepData] = []
    @State private var currentGreeting: String = ""

    enum ViewMode: String, CaseIterable, Identifiable {
        case week = "Week"
        case month = "Month"

        var id: String { self.rawValue }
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
                    VStack(spacing: 30) {
                        // Header
                        HStack {
                            VStack(alignment: .leading) {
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
                                    shuffleGreeting()
                                }
                                Text(Date(), style: .date)
                                    .font(.subheadline)
                                    .foregroundColor(theme.textSecondary)
                            }
                            Spacer()

                            Button(action: { showingLogs = true }) {
                                Image(systemName: "list.bullet.clipboard")
                                    .font(.title2)
                                    .foregroundColor(theme.textPrimary)
                            }
                            .padding(.trailing, 8)

                            Button(action: { showingSettings = true }) {
                                Image(systemName: "gear")
                                    .font(.title2)
                                    .foregroundColor(theme.textPrimary)
                            }
                        }
                        .padding(.horizontal)

                        // History Section
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                Text("History")
                                    .font(.title2)
                                    .bold()
                                    .foregroundColor(theme.textPrimary)
                                Spacer()
                                Picker("View Mode", selection: $viewMode) {
                                    ForEach(ViewMode.allCases) { mode in
                                        Text(mode.rawValue).tag(mode)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 150)
                            }
                            .padding(.horizontal)

                            // Statistics Section (Average, Sleep Cons., Wake Cons., Accuracy)
                            HStack(spacing: 8) {
                                // 1. Average Sleep
                                let avgString =
                                    SleepDataUtils.formatAvgDuration(
                                        SleepDataUtils.calculateAverageDuration(
                                            for: chartData
                                        )
                                    )
                                StatView(
                                    title: "AVG. SLEEP",
                                    value:
                                        "\(avgString.hours)h \(avgString.minutes)m",
                                    theme: theme
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)

                                // 2. Sleep Consistency
                                let sleepCons =
                                    SleepDataUtils.calculateSleepConsistency(
                                        data: chartData
                                    )
                                StatView(
                                    title: "SLEEP CONS.",
                                    value: "\(sleepCons)%",
                                    theme: theme
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)

                                // 3. Wake Consistency
                                let wakeCons =
                                    SleepDataUtils.calculateWakeConsistency(
                                        data: chartData
                                    )
                                StatView(
                                    title: "WAKE CONS.",
                                    value: "\(wakeCons)%",
                                    theme: theme
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)

                                // 4. Accuracy
                                let accuracy = SleepDataUtils.calculateAccuracy(
                                    data: chartData,
                                    optimalSleepTime: sleepSettings
                                        .optimalSleepTime,
                                    optimalWakeTime: sleepSettings
                                        .optimalWakeTime
                                )
                                StatView(
                                    title: "ACCURACY",
                                    value: "\(accuracy)%",
                                    theme: theme
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal)

                            if viewMode == .week {
                                // Separated Chart Component
                                SleepChartView(
                                    chartData: chartData,
                                    optimalSleepTime: sleepSettings
                                        .optimalSleepTime,
                                    optimalWakeTime: sleepSettings
                                        .optimalWakeTime
                                )
                                .onAppear {
                                    updateChartData()
                                }
                                .onChange(of: sessions) { _ in
                                    updateChartData()
                                }

                            } else {
                                // Month / Calendar View
                                // Reuse existing blocked sessions habit tracker
                                BlockedSessionsHabitTracker(
                                    sessions: sessions.filter {
                                        // Filter only for sleep profile sessions if possible, or all sessions
                                        $0.blockedProfile.id
                                            == sleepSettings.sleepProfileId
                                            && $0.isValidSession
                                    }
                                )
                                .padding(.horizontal)
                            }
                        }

                        // Status Card (Sleep/Wake Actions)
                        VStack(spacing: 20) {
                            if isSleeping {
                                Text("😴 mode activated")
                                    .font(.headline)
                                    .foregroundColor(theme.textPrimary)
                                Text("Dream Big!")
                                    .font(.subheadline)
                                    .foregroundColor(theme.textSecondary)

                                Button(action: {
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
                                        .font(.title3)
                                        .bold()
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(theme.warning)  // Use warning color for Waking Up
                                        .foregroundColor(Color.white)
                                        .cornerRadius(15)
                                }

                                Text("Tap to wake up or scan your NFC tag")
                                    .font(.caption)
                                    .foregroundColor(theme.textSecondary)
                            } else {
                                HStack {
                                    VStack(alignment: .leading) {
                                        if let session = lastSleepSession {
                                            Text("Last Night's Sleep")
                                                .font(.headline)
                                                .foregroundColor(
                                                    theme.textPrimary
                                                )
                                            Text(
                                                "\(SleepDataUtils.formatDuration(session.duration))"
                                            )
                                            .font(
                                                .system(size: 34, weight: .bold)
                                            )
                                            .foregroundColor(theme.textPrimary)
                                        } else {
                                            VStack(
                                                alignment: .leading,
                                                spacing: 4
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
                                                                size: 24,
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
                                        .font(.title3)
                                        .bold()
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(theme.actionPrimary)
                                        .foregroundColor(.white)
                                        .cornerRadius(15)
                                }

                                Text(
                                    "Tap to start or scan your NFC tag to automatically start"
                                )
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

                        Spacer()
                    }
                    .padding(.top)
                }
            }  // End ZStack
            .sheet(isPresented: $showingSettings) {
                if let profile = sleepProfile {
                    BlockedProfileView(profile: profile)
                } else {
                    Text("Error: No Sleep Profile Found")
                }
            }
            .sheet(isPresented: $showingLogs) {
                if let profile = sleepProfile {
                    SleepLogsView(profile: profile)
                }
            }
            .onAppear {
                updateGreeting()
            }
        }
    }

    private func updateChartData() {
        guard let profileId = sleepSettings.sleepProfileId else {
            chartData = []
            return
        }

        // Filter sessions for the correct profile, excluding short sessions
        let profileSessions = sessions.filter {
            $0.blockedProfile.id == profileId && $0.isValidSession
        }

        // Process into DailySleepData
        chartData = SleepDataUtils.process(sessions: profileSessions)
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
