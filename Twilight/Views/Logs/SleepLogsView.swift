import SwiftData
import SwiftUI
import TelemetryDeck

struct SleepLogsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var healthKitSyncManager: HealthKitSleepSyncManager

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    // We filter by the active sleep profile
    var profile: BlockedProfiles
    var showsDoneButton: Bool = true

    // Sort by start time descending
    @Query(sort: \BlockedProfileSession.startTime, order: .reverse)
    private var allSessions: [BlockedProfileSession]

    // Filtered list
    var sessions: [BlockedProfileSession] {
        allSessions.filter { $0.blockedProfile.id == profile.id && $0.endTime != nil && $0.isValidSession }
    }

    @State private var sessionToEdit: BlockedProfileSession?
    @State private var showingAddSheet = false
    @State private var overscroll = OverscrollState()

    var body: some View {
        NavigationStack {
            List {
                ForEach(sessions) { session in
                    Button(action: { sessionToEdit = session }) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(
                                    DateFormatters.formatDay(
                                        session.sleepDate,
                                        timeZone: session.endTimeZone
                                    )
                                )
                                    .font(.headline)
                                    .foregroundColor(.primary)

                                HStack(spacing: 4) {
                                    Text(
                                        DateFormatters.formatTime(
                                            session.startTime,
                                            timeZone: session.startTimeZone
                                        )
                                    )
                                    Text("→")
                                    if let end = session.endTime {
                                        Text(
                                            DateFormatters.formatTime(
                                                end,
                                                timeZone: session.endTimeZone
                                            )
                                        )
                                    }
                                }
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            }

                            Spacer()

                            if let end = session.endTime {
                                let duration = end.timeIntervalSince(session.startTime)
                                Text(formatDuration(duration))
                                    .font(.body)
                                    .monospacedDigit()
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color(UIColor.secondarySystemBackground))
                                    .cornerRadius(8)
                            }
                        }
                    }
                    .simultaneousGesture(TapGesture().onEnded {
                        Analytics.track("Logs.EditSession.Tapped")
                    })
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            Analytics.track("Logs.DeleteSession.Completed")
                            delete(session)
                        }
                    }
                }
            }
            .navigationTitle("Sleep Logs")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: {
                        Analytics.track("Logs.AddSession.Tapped")
                        showingAddSheet = true
                    }) {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("add-log")
                }
                if showsDoneButton {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .sheet(item: $sessionToEdit) { session in
                SleepSessionEditorView(session: session, profile: profile)
            }
            .sheet(isPresented: $showingAddSheet) {
                SleepSessionEditorView(session: nil, profile: profile)
            }
            .scrollContentBackground(.hidden)
            // the lights sit behind the rows, in the gap a pull opens
            .background { OverscrollContainerGlow().ignoresSafeArea() }
            .background(theme.backgroundGradient)
            .overscrollTracking(overscroll)
        }
        .onAppear {
            Analytics.track("Logs.Viewed")
        }
    }

    private func delete(_ session: BlockedProfileSession) {
        Task { @MainActor in
            await healthKitSyncManager.handleLocalDeletion(of: session, in: context)
            context.delete(session)
            try? context.save()
        }
    }

    func formatDuration(_ interval: TimeInterval) -> String {
        let h = Int(interval) / 3600
        let m = (Int(interval) % 3600) / 60
        return "\(h)h \(m)m"
    }
}
