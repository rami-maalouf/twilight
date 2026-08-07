import SwiftUI
import SwiftData
import TelemetryDeck

struct SleepSessionEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    // If nil, we are creating a new one
    var existingSession: BlockedProfileSession?
    var profile: BlockedProfiles

    @State private var sleepDate: Date
    @State private var wakeDate: Date

    // The canonical "sleep date" is based on wake time (industry standard)
    // This picker selects which day the user woke up on
    @State private var sessionDay: Date

    private var analyticsMode: String {
        existingSession == nil ? "new" : "edit"
    }

    private var navigationTitle: String {
        existingSession == nil ? "Log Sleep" : "Edit Log"
    }

    private var averageGoalDeviationMinutes: Int {
        let sleepTarget = minutesSinceStartOfDay(SleepSettings.shared.optimalSleepTime)
        let wakeTarget = minutesSinceStartOfDay(SleepSettings.shared.optimalWakeTime)
        let sleepActual = minutesSinceStartOfDay(sleepDate)
        let wakeActual = minutesSinceStartOfDay(wakeDate)

        let totalDeviation =
            wrappedMinuteDifference(between: sleepActual, and: sleepTarget)
            + wrappedMinuteDifference(between: wakeActual, and: wakeTarget)

        return totalDeviation / 2
    }

    private var goalMatchScore: Int {
        let deduction = Int((Double(averageGoalDeviationMinutes) / 60.0) * 30.0)
        return max(0, 100 - deduction)
    }

    private var goalMatchColor: Color {
        switch goalMatchScore {
        case 85...:
            return theme.success
        case 70...84:
            return theme.actionPrimary
        default:
            return theme.warning
        }
    }

    private var goalMatchSubtitle: String {
        switch averageGoalDeviationMinutes {
        case 0:
            return "Exactly on target"
        case 1...5:
            return "Within 5 min"
        default:
            return "\(averageGoalDeviationMinutes)m avg off goal"
        }
    }

    private func track(_ event: String, extra: [String: String] = [:]) {
        Analytics.track(
            event,
            with: [
                "mode": analyticsMode
            ].merging(extra) { _, newValue in
                newValue
            }
        )
    }

    init(session: BlockedProfileSession?, profile: BlockedProfiles) {
        self.existingSession = session
        self.profile = profile

        if let session = session {
            let displaySleepDate = Self.pickerDisplayDate(
                from: session.startTime,
                sourceTimeZone: session.startTimeZone
            )
            let displayWakeDate = Self.pickerDisplayDate(
                from: session.endTime ?? Date(),
                sourceTimeZone: session.endTimeZone
            )

            _sleepDate = State(initialValue: displaySleepDate)
            _wakeDate = State(initialValue: displayWakeDate)
            // Session day is based on wake time (the canonical sleep date)
            _sessionDay = State(initialValue: Calendar.current.startOfDay(for: displayWakeDate))
        } else {
            let now = Date()
            let calendar = Calendar.current
            let defaultWakeDay = Self.defaultSessionDay(now: now)

            // Fetch optimal settings
            var sleepHour = 22
            var sleepMinute = 0
            var wakeHour = 7
            var wakeMinute = 0

            if let optSleep = SleepSettings.shared.optimalSleepTime as Date? {
                sleepHour = calendar.component(.hour, from: optSleep)
                sleepMinute = calendar.component(.minute, from: optSleep)
            }
            if let optWake = SleepSettings.shared.optimalWakeTime as Date? {
                wakeHour = calendar.component(.hour, from: optWake)
                wakeMinute = calendar.component(.minute, from: optWake)
            }

            // Wake time is on the selected wake day.
            let end = calendar.date(
                bySettingHour: wakeHour,
                minute: wakeMinute,
                second: 0,
                of: defaultWakeDay
            ) ?? now

            // Sleep time: if before noon (0-11), it's same day as wake (post-midnight sleep)
            // If noon or later (12-23), it's previous day (pre-midnight sleep)
            let sleepDay: Date
            if sleepHour < 12 {
                // Post-midnight sleep (e.g., 12:30 AM) - same day as wake
                sleepDay = defaultWakeDay
            } else {
                // Pre-midnight sleep (e.g., 10 PM) - previous day
                sleepDay = calendar.date(byAdding: .day, value: -1, to: defaultWakeDay)
                    ?? defaultWakeDay
            }
            let start = calendar.date(
                bySettingHour: sleepHour,
                minute: sleepMinute,
                second: 0,
                of: sleepDay
            ) ?? now

            _sleepDate = State(initialValue: start)
            _wakeDate = State(initialValue: end)
            // Session day is when you wake up (industry standard)
            _sessionDay = State(initialValue: defaultWakeDay)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.backgroundGradient
                    .ignoresSafeArea()

                StarfieldView(starCount: 28, showShootingStars: true)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        controlsRow
                        scheduleCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 104)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        Analytics.track("Logs.SessionEditor.Cancelled")
                        dismiss()
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                saveBar
            }
            .onAppear {
                if existingSession == nil {
                    Analytics.track("Logs.SessionEditor.NewSession.Viewed")
                } else {
                    Analytics.track("Logs.SessionEditor.EditSession.Viewed")
                }
            }
        }
    }

    private var controlsRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                wakeDayField
                goalMatchField
            }

            VStack(spacing: 10) {
                wakeDayField
                goalMatchField
            }
        }
    }

    private var wakeDayField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Wake day")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)

            DatePicker("", selection: $sessionDay, displayedComponents: .date)
                .datePickerStyle(.compact)
                .labelsHidden()
                .tint(theme.actionPrimary)
                .colorScheme(colorScheme)
                .onChange(of: sessionDay) { _, newDay in
                    updateDatesRequestingNewDay(newDay)
                    track("Logs.SessionEditor.SessionDay.Changed")
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(compactPanelBackground(tint: theme.actionPrimary))
    }

    private var goalMatchField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Goal match")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)

            Text("\(goalMatchScore)%")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(theme.textPrimary)
                .monospacedDigit()

            Text(goalMatchSubtitle)
                .font(.caption)
                .foregroundStyle(goalMatchColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(compactPanelBackground(tint: goalMatchColor))
    }

    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Sleep window")
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)

                Spacer()

                Text("Drag the moon and sun")
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
            }

            OnboardingCircularTimePicker(
                sleepTime: $sleepDate,
                wakeTime: $wakeDate,
                theme: theme,
                size: 220
            )
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("circular-time-picker")
            .onChange(of: sleepDate) { _, _ in
                syncSleepDateWithWakeDate()
                track("Logs.SessionEditor.SleepTime.Changed")
            }
            .onChange(of: wakeDate) { _, _ in
                syncSleepDateWithWakeDate()
                track("Logs.SessionEditor.WakeTime.Changed")
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    editorTimeCard(
                        icon: "moon.fill",
                        color: Color(hex: "#7B68EE"),
                        title: "Bedtime",
                        time: sleepDate
                    )

                    editorTimeCard(
                        icon: "sun.max.fill",
                        color: Color(hex: "#FFB347"),
                        title: "Wake up",
                        time: wakeDate
                    )
                }

                VStack(spacing: 12) {
                    editorTimeCard(
                        icon: "moon.fill",
                        color: Color(hex: "#7B68EE"),
                        title: "Bedtime",
                        time: sleepDate
                    )

                    editorTimeCard(
                        icon: "sun.max.fill",
                        color: Color(hex: "#FFB347"),
                        title: "Wake up",
                        time: wakeDate
                    )
                }
            }
        }
        .padding(18)
        .background(panelBackground(glow: Color(hex: "#7B68EE")))
    }

    private var saveBar: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    Color.clear,
                    theme.cardBackground.opacity(colorScheme == .dark ? 0.92 : 0.98)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 12)

            Button {
                track("Logs.SessionEditor.Save.Tapped")
                save()
            } label: {
                HStack(spacing: 10) {
                    Text(existingSession == nil ? "Save Sleep Log" : "Save Changes")
                    Image(systemName: "arrow.right")
                        .font(.subheadline.weight(.semibold))
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(theme.actionPrimary)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: theme.actionPrimary.opacity(0.35), radius: 16, x: 0, y: 8)
            }
            .accessibilityIdentifier("save-log")
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(theme.backgroundGradient)
        }
    }

    private func panelBackground(glow: Color) -> some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(theme.cardBackground.opacity(colorScheme == .dark ? 0.82 : 0.9))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.white.opacity(colorScheme == .dark ? 0.12 : 0.24), lineWidth: 1)
            )
            .shadow(color: glow.opacity(colorScheme == .dark ? 0.18 : 0.1), radius: 26, x: 0, y: 14)
    }

    private func compactPanelBackground(tint: Color) -> some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(theme.cardBackground.opacity(colorScheme == .dark ? 0.74 : 0.9))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(tint.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: tint.opacity(colorScheme == .dark ? 0.12 : 0.06), radius: 14, x: 0, y: 8)
    }

    private func editorTimeCard(icon: String, color: Color, title: String, time: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(color)

                Text(title)
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
            }

            Text(time, style: .time)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(theme.textPrimary)

            Text(time, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                .font(.caption2)
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(colorScheme == .dark ? 0.06 : 0.26))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(color.opacity(0.22), lineWidth: 1)
                )
        )
    }

    private func minutesSinceStartOfDay(_ date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return ((components.hour ?? 0) * 60) + (components.minute ?? 0)
    }

    private func wrappedMinuteDifference(between lhs: Int, and rhs: Int) -> Int {
        let rawDifference = abs(lhs - rhs) % (24 * 60)
        return min(rawDifference, (24 * 60) - rawDifference)
    }

    /// Synchronizes the sleep date to be properly connected to wake date.
    /// Rule: Sleep time before noon (12-23h) = previous day, after midnight (0-11h) = same day as wake
    func syncSleepDateWithWakeDate() {
        let cal = Calendar.current
        let sleepHour = cal.component(.hour, from: sleepDate)
        let sleepMinute = cal.component(.minute, from: sleepDate)

        // Get the wake day (the canonical session day)
        let wakeDay = cal.startOfDay(for: wakeDate)

        // Determine which day the sleep time should be on
        let sleepDay: Date
        if sleepHour < 12 {
            // Post-midnight sleep (0:00 - 11:59) - same day as wake
            sleepDay = wakeDay
        } else {
            // Pre-midnight sleep (12:00 - 23:59) - previous day
            sleepDay = cal.date(byAdding: .day, value: -1, to: wakeDay) ?? wakeDay
        }

        // Update sleep date to the correct day (keeping time components)
        if let newSleep = cal.date(bySettingHour: sleepHour, minute: sleepMinute, second: 0, of: sleepDay) {
            // Only update if the day changed (avoid infinite loop from onChange)
            if cal.startOfDay(for: sleepDate) != cal.startOfDay(for: newSleep) {
                sleepDate = newSleep
            }
        }
    }

    // Propagate day change - adjusts times when user picks a new wake day
    func updateDatesRequestingNewDay(_ newDay: Date) {
        let cal = Calendar.current

        // 1. Update Wake Date to the new day (keeping same time)
        let wakeComps = cal.dateComponents([.hour, .minute], from: wakeDate)
        if let newWake = cal.date(bySettingHour: wakeComps.hour!, minute: wakeComps.minute!, second: 0, of: newDay) {
            wakeDate = newWake
        }

        // 2. Sync sleep date to be properly connected to the new wake date
        syncSleepDateWithWakeDate()
    }

    func save() {
        // Ensure wake is after sleep logic?
        // With Circular picker 0-24h, we have explicit dates.
        // But what if user sets Sleep 23:00 and Wake 07:00?
        // The picker sets them on the *same day* usually or we need to detect crossover.

        // Let's refine the specific date logic.
        // If wake time (components) < sleep time (components), assume wake is next day.
        let cal = Calendar.current
        let sleepH = cal.component(.hour, from: sleepDate)
        let wakeH = cal.component(.hour, from: wakeDate)
        let wakeM = cal.component(.minute, from: wakeDate)
        let sleepM = cal.component(.minute, from: sleepDate)

        // Comparison by minute of day
        let sleepMins = sleepH * 60 + sleepM
        let wakeMins = wakeH * 60 + wakeM

        // If wake is "earlier" in the day than sleep, it must be the next day
        if wakeMins < sleepMins {
             // Wake date should be sleep date's day + 1 + wake time
            if let nextDay = cal.date(byAdding: .day, value: 1, to: sleepDate),
               let adjustedWake = cal.date(bySettingHour: wakeH, minute: wakeM, second: 0, of: nextDay) {
                wakeDate = adjustedWake
            }
        } else {
             // Same day
            if let sameDayWake = cal.date(bySettingHour: wakeH, minute: wakeM, second: 0, of: sleepDate) {
                wakeDate = sameDayWake
            }
        }

        let startTimeZone = existingSession?.startTimeZone ?? .current
        let endTimeZone = existingSession?.endTimeZone ?? startTimeZone

        let persistedSleepDate = Self.absoluteDate(
            fromPickerDate: sleepDate,
            targetTimeZone: startTimeZone
        )
        let persistedWakeDate = Self.absoluteDate(
            fromPickerDate: wakeDate,
            targetTimeZone: endTimeZone
        )

        let sessionToSync: BlockedProfileSession

        if let session = existingSession {
            Analytics.track("Logs.SessionEditor.EditSession.Saved")
            session.startTime = persistedSleepDate
            session.endTime = persistedWakeDate
            session.startTimeZoneIdentifier = startTimeZone.identifier
            session.endTimeZoneIdentifier = endTimeZone.identifier
            session.markHealthKitSyncPending(afterEdit: true)
            sessionToSync = session
        } else {
            Analytics.track("Logs.SessionEditor.NewSession.Saved")
            let session = BlockedProfileSession(
                tag: "Manual Log",
                blockedProfile: profile
            )
            session.startTime = persistedSleepDate
            session.endTime = persistedWakeDate
            session.startTimeZoneIdentifier = startTimeZone.identifier
            session.endTimeZoneIdentifier = endTimeZone.identifier
            modelContext.insert(session)
            sessionToSync = session
        }

        try? modelContext.save()
        Task { @MainActor in
            await HealthKitSleepSyncManager.shared.syncSessionIfNeeded(sessionToSync)
        }
        dismiss()
    }

    private static func pickerDisplayDate(
        from storedDate: Date,
        sourceTimeZone: TimeZone
    ) -> Date {
        var sourceCalendar = Calendar.current
        sourceCalendar.timeZone = sourceTimeZone

        let components = sourceCalendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: storedDate
        )

        return Calendar.current.date(from: components) ?? storedDate
    }

    private static func absoluteDate(
        fromPickerDate pickerDate: Date,
        targetTimeZone: TimeZone
    ) -> Date {
        let pickerComponents = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: pickerDate
        )

        var targetCalendar = Calendar.current
        targetCalendar.timeZone = targetTimeZone

        return targetCalendar.date(from: pickerComponents) ?? pickerDate
    }

    private static func defaultSessionDay(now: Date) -> Date {
        Calendar.current.startOfDay(for: now)
    }
}

//#Preview{
//    SleepSessionEditorView(session: nil, profile: .shared)
//}
