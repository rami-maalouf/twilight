import Charts
import SwiftData
import SwiftUI

struct SleepInsightsView: View {
    @StateObject private var viewModel: SleepInsightsViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) var colorScheme
    @EnvironmentObject var themeManager: ThemeManager
    @Query(sort: \BlockedProfileSession.startTime, order: .reverse) private
        var allSessions: [BlockedProfileSession]

    private struct SessionRefreshToken: Equatable {
        let id: String
        let startTime: Date
        let endTime: Date?
        let startTimeZoneIdentifier: String?
        let endTimeZoneIdentifier: String?
    }

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private var profileSessionRefreshTokens: [SessionRefreshToken] {
        allSessions
            .filter { $0.blockedProfile.id == viewModel.profile.id }
            .map { session in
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
        _viewModel = StateObject(wrappedValue: SleepInsightsViewModel(profile: profile))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header Description
                    Text(
                        "Deep insights into your sleep patterns. Track your progress, identify trends, and optimize your rest."
                    )
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)

                    // MARK: - Sleep Summary
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle("Sleep Summary")

                        MultiStatCard(
                            stats: [
                                .init(
                                    title: "Total Sleep (30d)",
                                    valueText: viewModel.formatHours(viewModel.totalSleepHours(days: 30)),
                                    systemImageName: "bed.double.fill",
                                    iconColor: theme.actionPrimary
                                ),
                                .init(
                                    title: "Average Duration",
                                    valueText: viewModel.formatDuration(viewModel.averageSleepDuration(days: 30)),
                                    systemImageName: "clock.fill",
                                    iconColor: theme.actionPrimary
                                ),
                                .init(
                                    title: "Nights Tracked",
                                    valueText: "\(viewModel.daysTracked(days: 30))",
                                    systemImageName: "calendar",
                                    iconColor: theme.actionPrimary
                                ),
                                .init(
                                    title: "Goal Adherence",
                                    valueText: "\(viewModel.goalAdherenceRate(days: 30))%",
                                    systemImageName: "target",
                                    iconColor: theme.actionPrimary
                                ),
                            ],
                            columns: 2
                        )
                    }

                    // MARK: - Duration Insights
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle("Duration Insights")

                        MultiStatCard(
                            stats: [
                                .init(
                                    title: "Longest Night",
                                    valueText: viewModel.formatDuration(viewModel.longestNight(days: 30)),
                                    systemImageName: "arrow.up.circle.fill",
                                    iconColor: .green
                                ),
                                .init(
                                    title: "Shortest Night",
                                    valueText: viewModel.formatDuration(viewModel.shortestNight(days: 30)),
                                    systemImageName: "arrow.down.circle.fill",
                                    iconColor: .orange
                                ),
                                .init(
                                    title: "Current Streak",
                                    valueText: "\(viewModel.currentStreak()) days",
                                    systemImageName: "flame.fill",
                                    iconColor: .red
                                ),
                                .init(
                                    title: "Sleep Debt/Credit",
                                    valueText: formatSleepDebt(viewModel.sleepDebtOrCredit()),
                                    systemImageName: sleepDebtIcon(viewModel.sleepDebtOrCredit()),
                                    iconColor: sleepDebtColor(viewModel.sleepDebtOrCredit())
                                ),
                            ],
                            columns: 2
                        )
                    }

                    // MARK: - Consistency Analysis
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle("Consistency Analysis")

                        MultiStatCard(
                            stats: [
                                .init(
                                    title: "Bedtime Consistency",
                                    valueText: "\(viewModel.sleepTimeConsistency())%",
                                    systemImageName: "moon.fill",
                                    iconColor: .indigo
                                ),
                                .init(
                                    title: "Wake Consistency",
                                    valueText: "\(viewModel.wakeTimeConsistency())%",
                                    systemImageName: "sunrise.fill",
                                    iconColor: .orange
                                ),
                                .init(
                                    title: "Schedule Accuracy",
                                    valueText: "\(viewModel.scheduleAccuracy())%",
                                    systemImageName: "checkmark.circle.fill",
                                    iconColor: .green
                                ),
                            ],
                            columns: 3
                        )
                    }

                    // MARK: - Consistency Trends
                    VStack(alignment: .leading, spacing: 16) {
                        SectionTitle("Consistency Trends")

                        ChartCard(
                            title: "Rolling 7-Day Consistency",
                            subtitle: "How consistent your sleep and wake times have been"
                        ) {
                            let data = viewModel.rollingConsistencyData(days: 30)
                            Chart {
                                ForEach(data.filter { $0.sleepConsistency != nil }) { point in
                                    LineMark(
                                        x: .value("Date", point.date, unit: .day),
                                        y: .value("Consistency", point.sleepConsistency!)
                                    )
                                    .foregroundStyle(.indigo)
                                    .lineStyle(StrokeStyle(lineWidth: 2))
                                    .symbol(.circle)
                                }

                                ForEach(data.filter { $0.wakeConsistency != nil }) { point in
                                    LineMark(
                                        x: .value("Date", point.date, unit: .day),
                                        y: .value("Consistency", point.wakeConsistency!)
                                    )
                                    .foregroundStyle(.orange)
                                    .lineStyle(StrokeStyle(lineWidth: 2))
                                    .symbol(.square)
                                }
                            }
                            .chartXAxis {
                                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                    AxisValueLabel(format: .dateTime.month().day())
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) { value in
                                    if let val = value.as(Int.self) {
                                        AxisValueLabel("\(val)%")
                                    }
                                }
                            }
                            .chartYScale(domain: 0...100)
                            .chartForegroundStyleScale([
                                "Bedtime": Color.indigo,
                                "Wake Time": Color.orange
                            ])
                        }

                        // Legend
                        HStack(spacing: 20) {
                            HStack(spacing: 6) {
                                Circle().fill(.indigo).frame(width: 10, height: 10)
                                Text("Bedtime").font(.caption).foregroundColor(theme.textSecondary)
                            }
                            HStack(spacing: 6) {
                                Rectangle().fill(.orange).frame(width: 10, height: 10)
                                Text("Wake Time").font(.caption).foregroundColor(theme.textSecondary)
                            }
                        }
                        .padding(.horizontal)

                        ChartCard(
                            title: "Schedule Accuracy Trend",
                            subtitle: "How closely you're following your optimal sleep times"
                        ) {
                            let data = viewModel.rollingConsistencyData(days: 30)
                            Chart {
                                ForEach(data.filter { $0.scheduleAccuracy != nil }) { point in
                                    AreaMark(
                                        x: .value("Date", point.date, unit: .day),
                                        y: .value("Accuracy", point.scheduleAccuracy!)
                                    )
                                    .foregroundStyle(.green.opacity(0.3))

                                    LineMark(
                                        x: .value("Date", point.date, unit: .day),
                                        y: .value("Accuracy", point.scheduleAccuracy!)
                                    )
                                    .foregroundStyle(.green)
                                    .lineStyle(StrokeStyle(lineWidth: 2))
                                }
                            }
                            .chartXAxis {
                                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                    AxisValueLabel(format: .dateTime.month().day())
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) { value in
                                    if let val = value.as(Int.self) {
                                        AxisValueLabel("\(val)%")
                                    }
                                }
                            }
                            .chartYScale(domain: 0...100)
                        }
                    }

                    // MARK: - Sleep Duration Trend
                    VStack(alignment: .leading, spacing: 16) {
                        SectionTitle("Sleep Trends")

                        ChartCard(
                            title: "Sleep Duration",
                            subtitle: "Hours slept per night over the last 14 days"
                        ) {
                            let data = viewModel.dailySleepAggregates(days: 14)
                            Chart {
                                ForEach(data) { item in
                                    BarMark(
                                        x: .value("Date", item.date, unit: .day),
                                        y: .value("Hours", item.durationHours)
                                    )
                                    .foregroundStyle(
                                        item.durationHours >= 7
                                            ? theme.actionPrimary.gradient
                                            : Color.orange.gradient
                                    )
                                    .cornerRadius(4)
                                }

                                // Optimal line at 7-9 hours
                                RuleMark(y: .value("Goal", 8))
                                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [5]))
                                    .foregroundStyle(.gray.opacity(0.5))
                            }
                            .chartXAxis {
                                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                    AxisValueLabel(format: .dateTime.month().day())
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading)
                            }
                            .chartYScale(domain: 0...12)
                        }

                        ChartCard(
                            title: "Bedtime Trend",
                            subtitle: "When you went to sleep over the last 14 days"
                        ) {
                            let data = viewModel.dailySleepAggregates(days: 14)
                            Chart {
                                ForEach(data.filter { $0.bedTimeOffset != nil }) { item in
                                    LineMark(
                                        x: .value("Date", item.date, unit: .day),
                                        y: .value("Time", item.bedTimeOffset!)
                                    )
                                    .foregroundStyle(.indigo)
                                    .lineStyle(StrokeStyle(lineWidth: 2))

                                    PointMark(
                                        x: .value("Date", item.date, unit: .day),
                                        y: .value("Time", item.bedTimeOffset!)
                                    )
                                    .foregroundStyle(.indigo)
                                    .symbolSize(30)
                                }
                            }
                            .chartXAxis {
                                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                    AxisValueLabel(format: .dateTime.month().day())
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) { value in
                                    if let offset = value.as(Double.self) {
                                        AxisValueLabel(SleepDataUtils.formatTimeLabel(offset: offset))
                                    }
                                }
                            }
                            .chartYScale(domain: 2...8) // 8PM to 2AM
                        }

                        ChartCard(
                            title: "Wake Time Trend",
                            subtitle: "When you woke up over the last 14 days"
                        ) {
                            let data = viewModel.dailySleepAggregates(days: 14)
                            Chart {
                                ForEach(data.filter { $0.wakeTimeOffset != nil }) { item in
                                    LineMark(
                                        x: .value("Date", item.date, unit: .day),
                                        y: .value("Time", item.wakeTimeOffset!)
                                    )
                                    .foregroundStyle(.orange)
                                    .lineStyle(StrokeStyle(lineWidth: 2))

                                    PointMark(
                                        x: .value("Date", item.date, unit: .day),
                                        y: .value("Time", item.wakeTimeOffset!)
                                    )
                                    .foregroundStyle(.orange)
                                    .symbolSize(30)
                                }
                            }
                            .chartXAxis {
                                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                                    AxisValueLabel(format: .dateTime.month().day())
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) { value in
                                    if let offset = value.as(Double.self) {
                                        AxisValueLabel(SleepDataUtils.formatTimeLabel(offset: offset))
                                    }
                                }
                            }
                            .chartYScale(domain: 10...16) // 4AM to 10AM
                        }
                    }

                    // MARK: - Weekly Patterns
                    VStack(alignment: .leading, spacing: 16) {
                        SectionTitle("Weekly Patterns")

                        ChartCard(
                            title: "Average Sleep by Day",
                            subtitle: "Your typical sleep patterns throughout the week"
                        ) {
                            let data = viewModel.averageSleepByDayOfWeek()
                            Chart {
                                ForEach(data) { item in
                                    BarMark(
                                        x: .value("Day", item.dayName),
                                        y: .value("Hours", item.averageHours)
                                    )
                                    .foregroundStyle(
                                        (item.weekday == 1 || item.weekday == 7)
                                            ? Color.purple.gradient
                                            : theme.actionPrimary.gradient
                                    )
                                    .cornerRadius(4)
                                }

                                RuleMark(y: .value("Goal", 8))
                                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [5]))
                                    .foregroundStyle(.gray.opacity(0.5))
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading)
                            }
                            .chartYScale(domain: 0...12)
                        }

                        // Weekday vs Weekend comparison
                        let comparison = viewModel.weekdayVsWeekendComparison()
                        MultiStatCard(
                            stats: [
                                .init(
                                    title: "Weekday Average",
                                    valueText: viewModel.formatHours(comparison.weekdayAvg),
                                    systemImageName: "briefcase.fill",
                                    iconColor: theme.actionPrimary
                                ),
                                .init(
                                    title: "Weekend Average",
                                    valueText: viewModel.formatHours(comparison.weekendAvg),
                                    systemImageName: "party.popper.fill",
                                    iconColor: .purple
                                ),
                            ],
                            columns: 2
                        )
                    }

                    // MARK: - Nerd Stats
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle("Details")

                        MultiStatCard(
                            stats: nerdStatsItems,
                            columns: 2
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Sleep Insights")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Analytics.track("SleepInsights.Dismissed")
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(theme.textPrimary)
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
        .onAppear {
            viewModel.refresh()
            Analytics.track("SleepInsights.Viewed")
        }
        .onChange(of: profileSessionRefreshTokens) { _, _ in
            viewModel.refresh()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            viewModel.refresh()
        }
    }

    // MARK: - Helpers

    private func formatSleepDebt(_ hours: Double) -> String {
        if hours >= 0 {
            return "+\(String(format: "%.1f", hours))h"
        } else {
            return "\(String(format: "%.1f", hours))h"
        }
    }

    private func sleepDebtIcon(_ hours: Double) -> String {
        hours >= 0 ? "plus.circle.fill" : "minus.circle.fill"
    }

    private func sleepDebtColor(_ hours: Double) -> Color {
        hours >= 0 ? .green : .red
    }

    private var nerdStatsItems: [MultiStatCard.StatItem] {
        var items: [MultiStatCard.StatItem] = [
            .init(
                title: "Profile ID",
                valueText: viewModel.profileId,
                systemImageName: "tag",
                iconColor: .gray
            ),
            .init(
                title: "Total Sessions",
                valueText: "\(viewModel.totalSessionsTracked)",
                systemImageName: "list.number",
                iconColor: .gray
            ),
            .init(
                title: "Data Range",
                valueText: "\(viewModel.dataRangeDays) days",
                systemImageName: "calendar.badge.clock",
                iconColor: .gray
            ),
        ]

        if let firstNight = viewModel.firstTrackedNight {
            items.append(
                .init(
                    title: "First Tracked",
                    valueText: firstNight.formatted(date: .abbreviated, time: .omitted),
                    systemImageName: "star.fill",
                    iconColor: .yellow
                )
            )
        }

        return items
    }
}

#Preview {
    let profile = BlockedProfiles(name: "Sleep")
    SleepInsightsView(profile: profile)
        .environmentObject(ThemeManager.shared)
}
