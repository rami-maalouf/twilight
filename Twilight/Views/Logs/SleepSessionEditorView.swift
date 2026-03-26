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
            // Default to optimal schedule relative to "last night"
            let now = Date()
            let calendar = Calendar.current
            let defaultWakeDay = Self.defaultSessionDay(for: profile, now: now)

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
            ScrollView {
                VStack(spacing: 30) {
                    // Date Picker (The day you woke up - canonical sleep date)
                    DatePicker("Wake Date", selection: $sessionDay, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .padding()
                        .background(.thinMaterial)
                        .cornerRadius(15)
                        .padding(.horizontal)
                        .onChange(of: sessionDay) { _, newDay in
                           updateDatesRequestingNewDay(newDay)
                           track("Logs.SessionEditor.SessionDay.Changed")
                        }

                    // Circular Editor
                    VStack {
                        Text("Edit Schedule")
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading)

                        // Pass bindings that update the internal dates
                        // We need to ensure that if the user drags "wake" past sleep, it might handle day change logic?
                        // For simplicity, CircularPicker just updates Time components.
                        // We handle "Next Day" logic by comparing angles or time.
                        CircularTimePickerBetter(
                            sleepTime: $sleepDate,
                            wakeTime: $wakeDate,
                            size: 260
                        )
                        .padding(.vertical, 20)
                        .onChange(of: sleepDate) { _, _ in
                            syncSleepDateWithWakeDate()
                            track("Logs.SessionEditor.SleepTime.Changed")
                        }
                        .onChange(of: wakeDate) { _, _ in
                            syncSleepDateWithWakeDate()
                            track("Logs.SessionEditor.WakeTime.Changed")
                        }
                    }
                    .background(.thinMaterial)
                    .cornerRadius(15)
                    .padding(.horizontal)

                    // Numeric Display (Detail)
                    HStack {
                        VStack {
                            Label("Bedtime", systemImage: "bed.double.fill")
                                .foregroundColor(.indigo)
                                .font(.caption)
                            Text(sleepDate, style: .time)
                                .font(.title3)
                                .bold()
                            Text(sleepDate, format: .dateTime.weekday().day().month())
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)

                        Divider()

                        VStack {
                            Label("Wake Up", systemImage: "alarm.fill")
                                .foregroundColor(.orange)
                                .font(.caption)
                            Text(wakeDate, style: .time)
                                .font(.title3)
                                .bold()
                            // If wake date is < sleep date, it means next day?
                            // Or rather, checking if it's different day
                            Text(wakeDate, format: .dateTime.weekday().day().month())
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding()
                    .background(.thinMaterial)
                    .cornerRadius(15)
                    .padding(.horizontal)
                }
                .padding(.top)
            }
            .scrollContentBackground(.hidden)
            .background(theme.backgroundGradient)
            .navigationTitle(existingSession == nil ? "Log Sleep" : "Edit Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        Analytics.track("Logs.SessionEditor.Cancelled")
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        track("Logs.SessionEditor.Save.Tapped")
                        save()
                    }
                    .bold()
                }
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

    private static func defaultSessionDay(
        for profile: BlockedProfiles,
        now: Date
    ) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)

        let trackedDays = Set(
            profile.sessions.compactMap { session -> Date? in
                guard session.endTime != nil, session.isValidSession else {
                    return nil
                }

                return calendar.startOfDay(for: session.sleepDate)
            }
        )

        if !trackedDays.contains(today) {
            return today
        }

        for daysAgo in 1...30 {
            guard
                let candidateDay = calendar.date(
                    byAdding: .day,
                    value: -daysAgo,
                    to: today
                )
            else {
                continue
            }

            if !trackedDays.contains(candidateDay) {
                return candidateDay
            }
        }

        return today
    }
}

//#Preview{
//    SleepSessionEditorView(session: nil, profile: .shared)
//}
