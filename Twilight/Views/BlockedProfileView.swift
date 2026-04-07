import FamilyControls
import Foundation
import SwiftData
import SwiftUI
import TelemetryDeck

// Alert identifier for managing multiple alerts
struct AlertIdentifier: Identifiable {
    enum AlertType {
        case error
        case deleteProfile
        case removeDemoData
    }

    let id: AlertType
    var errorMessage: String? = nil
}

struct BlockedProfileView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var nfcWriter: NFCWriter
    @EnvironmentObject private var strategyManager: StrategyManager
    @EnvironmentObject private var donationManager: TipManager
    @EnvironmentObject private var healthKitSyncManager: HealthKitSleepSyncManager
    @Environment(\.colorScheme) var colorScheme
    @ObservedObject var sleepSettings = SleepSettings.shared

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private var analyticsContext: [String: String] {
        [
            "mode": isEditing ? "edit" : "create",
            "presentation": isSheetPresentation ? "sheet" : "screen",
        ]
    }

    private func track(_ event: String, extra: [String: String] = [:]) {
        Analytics.track(
            event,
            with: analyticsContext.merging(extra) { _, newValue in
                newValue
            }
        )
    }

    func calculateDuration(start: Date, end: Date) -> String {
        let calendar = Calendar.current
        let startComponents = calendar.dateComponents(
            [.hour, .minute],
            from: start
        )
        let endComponents = calendar.dateComponents(
            [.hour, .minute],
            from: end
        )

        let startMinutes =
            (startComponents.hour ?? 0) * 60 + (startComponents.minute ?? 0)
        let endMinutes =
            (endComponents.hour ?? 0) * 60 + (endComponents.minute ?? 0)

        var diffMinutes = endMinutes - startMinutes
        if diffMinutes < 0 {
            diffMinutes += 24 * 60
        }

        let hours = diffMinutes / 60
        let minutes = diffMinutes % 60

        if minutes == 0 {
            return "\(hours) hr"
        }
        return "\(hours) hr \(minutes) min"
    }

    // If profile is nil, we're creating a new profile
    var profile: BlockedProfiles?

    @State private var name: String = ""
    @State private var enableLiveActivity: Bool = true
    @State private var enableReminder: Bool = false
    @State private var enableBreaks: Bool = false
    @State private var breakTimeInMinutes: Int = 15
    @State private var enableStrictMode: Bool = false
    @State private var reminderTimeInMinutes: Int = 15
    @State private var customReminderMessage: String
    @State private var enableAllowMode: Bool = false
    @State private var enableAllowModeDomain: Bool = false
    @State private var enableSafariBlocking: Bool = true
    @State private var useSleepSchedule: Bool = false
    @State private var disableBackgroundStops: Bool = false
    @State private var domains: [String] = []

    @State private var physicalUnblockNFCTagId: String?
    @State private var physicalUnblockQRCodeId: String?

    @State private var schedule: BlockedProfileSchedule

    // QR code generator
    @State private var showingGeneratedQRCode = false

    // Sheet for activity picker
    @State private var showingActivityPicker = false

    // Sheet for domain picker
    @State private var showingDomainPicker = false

    // Sheet for schedule picker
    @State private var showingSchedulePicker = false

    // Alert management
    @State private var alertIdentifier: AlertIdentifier?

    // Sheet for physical unblock
    @State private var showingPhysicalUnblockView = false

    // Alert for cloning
    @State private var showingClonePrompt = false
    @State private var cloneName: String = ""

    @State private var showingSleepTips = false
    @State private var showingSupportView = false
    @State private var showingDataExport = false
    @State private var showingAppleHealthSettings = false

    @State private var selectedActivity = FamilyActivitySelection()
    @State private var selectedStrategy: BlockingStrategy? = nil

    private let physicalReader: PhysicalReader = PhysicalReader()

    private enum SaveOrigin {
        case manual
        case autosave
    }

    private var isEditing: Bool {
        profile != nil
    }

    enum PresentationStyle {
        case sheet
        case screen
    }

    private var isSheetPresentation: Bool {
        presentationStyle == .sheet
    }

    private var isBlocking: Bool {
        strategyManager.activeSession?.isActive ?? false
    }

    private var healthKitStatusLabel: String {
        if isDemoSleepProfile {
            return "Demo only"
        }

        switch healthKitSyncManager.authorizationState {
        case .authorized:
            return sleepSettings.healthSyncEnabled ? "Connected" : "Available"
        case .denied:
            return "Permission denied"
        case .notDetermined:
            return "Not connected"
        case .unavailable:
            return "Unavailable"
        }
    }

    private var healthKitStatusColor: Color {
        if isDemoSleepProfile {
            return .secondary
        }

        switch healthKitSyncManager.authorizationState {
        case .authorized:
            return .green
        case .denied:
            return .orange
        case .notDetermined, .unavailable:
            return .secondary
        }
    }

    private var healthKitSummaryText: String {
        if isDemoSleepProfile {
            return "This imported demo stays local to Twilight and never syncs to Apple Health."
        }

        switch healthKitSyncManager.authorizationState {
        case .authorized:
            return sleepSettings.healthSyncEnabled
                ? "Completed sleep sessions sync to Apple Health automatically."
                : "Permission is already granted. Tap to turn syncing back on."
        case .denied:
            return healthKitSyncManager.lastErrorMessage
                ?? "Apple Health access is disabled for Twilight."
        case .notDetermined:
            return "Connect Apple Health so Twilight can export completed sleep sessions automatically."
        case .unavailable:
            return "Apple Health is unavailable on this device."
        }
    }

    private let presentationStyle: PresentationStyle

    private var isDataExportPresented: Binding<Bool> {
        Binding(
            get: { showingDataExport && !isDemoSleepProfile },
            set: { showingDataExport = $0 }
        )
    }

    private var isDemoSleepProfile: Bool {
        DemoSleepDataManager.isCurrentProfileDemo(profile?.id ?? sleepSettings.sleepProfileId)
    }

    private var automaticTrackingBinding: Binding<Bool> {
        Binding(
            get: { sleepSettings.autoTrackingMode.isPhoneUsageEstimateEnabled },
            set: { isEnabled in
                sleepSettings.autoTrackingMode = isEnabled ? .phoneUsageEstimate : .manual
            }
        )
    }

    init(
        profile: BlockedProfiles? = nil,
        presentationStyle: PresentationStyle = .sheet
    ) {
        self.profile = profile
        self.presentationStyle = presentationStyle
        _name = State(initialValue: profile?.name ?? "")
        _selectedActivity = State(
            initialValue: profile?.selectedActivity ?? FamilyActivitySelection()
        )
        _enableLiveActivity = State(
            initialValue: profile?.enableLiveActivity ?? true
        )
        _enableBreaks = State(
            initialValue: profile?.enableBreaks ?? false
        )
        _breakTimeInMinutes = State(
            initialValue: profile?.breakTimeInMinutes ?? 15
        )
        _enableStrictMode = State(
            initialValue: profile?.enableStrictMode ?? false
        )
        _enableAllowMode = State(
            initialValue: profile?.enableAllowMode ?? false
        )
        _enableAllowModeDomain = State(
            initialValue: profile?.enableAllowModeDomains ?? false
        )
        _enableSafariBlocking = State(
            initialValue: profile?.enableSafariBlocking ?? true
        )
        _useSleepSchedule = State(
            initialValue: profile?.useSleepSchedule ?? false
        )
        _enableReminder = State(
            initialValue: profile?.reminderTimeInSeconds != nil
        )
        _disableBackgroundStops = State(
            initialValue: profile?.disableBackgroundStops ?? false
        )
        _reminderTimeInMinutes = State(
            initialValue: Int(profile?.reminderTimeInSeconds ?? 900) / 60
        )
        _customReminderMessage = State(
            initialValue: profile?.customReminderMessage ?? ""
        )
        _domains = State(
            initialValue: profile?.domains ?? []
        )
        _physicalUnblockNFCTagId = State(
            initialValue: profile?.physicalUnblockNFCTagId ?? nil
        )
        _physicalUnblockQRCodeId = State(
            initialValue: profile?.physicalUnblockQRCodeId ?? nil
        )
        _schedule = State(
            initialValue: profile?.schedule
                ?? BlockedProfileSchedule(
                    days: [],
                    startHour: 9,
                    startMinute: 0,
                    endHour: 17,
                    endMinute: 0,
                    updatedAt: Date()
                )
        )

        if let profileStrategyId = profile?.blockingStrategyId {
            _selectedStrategy = State(
                initialValue:
                    StrategyManager
                    .getStrategyFromId(id: profileStrategyId)
            )
        } else {
            _selectedStrategy = State(initialValue: NFCBlockingStrategy())
        }

    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    if !donationManager.hasPurchasedTip {
                        Section {
                            Button {
                                track("Settings.Support.Opened")
                                showingSupportView = true
                            } label: {
                                HStack {
                                    Image(systemName: "heart.fill")
                                        .foregroundColor(.red)
                                    Text(
                                        "Indie-built. Community-supported"
                                    )
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(.secondary)
                                }
                            }
                            .foregroundColor(theme.textPrimary)
                        }
                    }

                    // Show lock status when profile is active
                    if isBlocking {
                        Section {
                            HStack {
                                Image(systemName: "lock.fill")
                                    .font(.title2)
                                    .foregroundColor(.orange)
                                Text(
                                    "A session is currently active, profile editing is disabled."
                                )
                                .font(.subheadline)
                                .foregroundColor(.red)
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 4)
                        }
                    }

                    if profile?.scheduleIsOutOfSync == true {
                        Section {
                            ScheduleWarningPrompt(
                                onApply: {
                                    track("Settings.ScheduleOutOfSync.FixTapped")
                                    saveProfile()
                                },
                                disabled: isBlocking
                            )
                        }
                    }

                    // Section("Name") {
                    //     TextField("Profile Name", text: $name)
                    //         .textContentType(.none)
                    // }

                    Section("Sleep Goal") {
                        VStack(spacing: 20) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Label("Bedtime", systemImage: "moon.fill")
                                        .foregroundColor(.indigo)
                                        .font(.headline)
                                    DatePicker(
                                        "",
                                        selection: $sleepSettings
                                            .optimalSleepTime,
                                        displayedComponents: .hourAndMinute
                                    )
                                    .labelsHidden()
                                }

                                Spacer()

                                VStack(alignment: .leading) {
                                    Label(
                                        "Wake Up",
                                        systemImage: "sun.max.fill"
                                    )
                                    .foregroundColor(.orange)
                                    .font(.headline)
                                    DatePicker(
                                        "",
                                        selection: $sleepSettings
                                            .optimalWakeTime,
                                        displayedComponents: .hourAndMinute
                                    )
                                    .labelsHidden()
                                }
                            }

                            // Duration Pill
                            let duration = calculateDuration(
                                start: sleepSettings.optimalSleepTime,
                                end: sleepSettings.optimalWakeTime
                            )
                            HStack {
                                Image(systemName: "clock")
                                Text("Goal: \(duration)")
                            }
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 16)
                            .background(
                                Capsule()
                                    .fill(Color(white: 0.15))
                            )
                        }
                        .padding(.vertical, 5)

                        // App blocking features removed
                        // CustomToggle(
                        //     title: "Use Sleep Schedule",
                        //     description: "Block apps during your bed time",
                        //     isOn: $useSleepSchedule,
                        //     isDisabled: isBlocking
                        // )
                    }

                    Section("Tracking") {
                        CustomToggle(
                            title: "Automatic Wake Detection",
                            description:
                                "Estimate when you woke up from sustained iPhone usage after a quiet night. Twilight will ask you to review the suggestion before it becomes a sleep log.",
                            isOn: automaticTrackingBinding,
                            isDisabled: isDemoSleepProfile,
                            errorMessage: isDemoSleepProfile
                                ? "Automatic tracking is unavailable while demo sleep data is active."
                                : nil,
                            analyticsEvent:
                                "Settings.Tracking.AutoWakeDetection.Toggled",
                            analyticsParameters: analyticsContext
                        )

                        if automaticTrackingBinding.wrappedValue {
                            Text("Twilight only saves an estimate after you confirm or edit it on the Home screen.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // App blocking UI removed
                    // if useSleepSchedule {
                    //     Section((enableAllowMode ? "Allowed" : "Blocked") + " Apps") {
                    //         BlockedProfileAppSelector(
                    //             selection: selectedActivity,
                    //             buttonAction: { showingActivityPicker = true },
                    //             allowMode: enableAllowMode,
                    //             disabled: isBlocking
                    //         )

                    //         CustomToggle(
                    //             title: "Apps Allow Mode",
                    //             description:
                    //                 "Pick apps to allow and block everything else. This will erase any other selection you've made.",
                    //             isOn: $enableAllowMode,
                    //             isDisabled: isBlocking
                    //         )

                    //         CustomToggle(
                    //             title: "Block Safari",
                    //             description:
                    //                 "Block Safari websites that are selected in the app selector above. When disabled, Safari will remain unrestricted regardless of the websites you pick.",
                    //             isOn: $enableSafariBlocking,
                    //             isDisabled: isBlocking
                    //         )
                    //     }

                    //     Section(
                    //         (enableAllowModeDomain ? "Allowed" : "Blocked") + " Domains"
                    //     ) {
                    //         BlockedProfileDomainSelector(
                    //             domains: domains,
                    //             buttonAction: { showingDomainPicker = true },
                    //             allowMode: enableAllowModeDomain,
                    //             disabled: isBlocking
                    //         )

                    //         CustomToggle(
                    //             title: "Domain Allow Mode",
                    //             description:
                    //                 "Pick domains to allow and block everything else. This will erase any other selection you've made.",
                    //             isOn: $enableAllowModeDomain,
                    //             isDisabled: isBlocking
                    //         )
                    //     }
                    // }

                    //    BlockingStrategyList(
                    //      strategies: StrategyManager.availableStrategies,
                    //      selectedStrategy: $selectedStrategy,
                    //      disabled: isBlocking
                    //    )

                    //        Section("Breaks") {
                    //          CustomToggle(
                    //            title: "Allow Timed Breaks",
                    //            description:
                    //              "Take a single break during your session. The break will automatically end after the selected duration.",
                    //            isOn: $enableBreaks,
                    //            isDisabled: isBlocking
                    //          )

                    //          if enableBreaks {
                    //            Picker("Break Duration", selection: $breakTimeInMinutes) {
                    //              Text("5 minutes").tag(5)
                    //              Text("10 minutes").tag(10)
                    //              Text("15 minutes").tag(15)
                    //              Text("30 minutes").tag(30)
                    //            }
                    //            .disabled(isBlocking)
                    //          }
                    //        }

                    // Section("Safeguards") {
                    //     CustomToggle(
                    //         title: "Strict",
                    //         description:
                    //             "Block deleting apps from your phone, stops you from deleting Twilight to access apps",
                    //         isOn: $enableStrictMode,
                    //         isDisabled: isBlocking
                    //     )

                    //     CustomToggle(
                    //         title: "Disable Background Stops",
                    //         description:
                    //             "Disable the ability to stop a profile from the background, this includes shortcuts and scanning links from NFC tags or QR codes.",
                    //         isOn: $disableBackgroundStops,
                    //         isDisabled: isBlocking
                    //     )
                    // }

                    // NFC/QR section removed with blocking features
                    if isEditing {
                        NFCandQRShortcutsSection(
                            physicalUnblockNFCTagId: $physicalUnblockNFCTagId,
                            showingGeneratedQRCode: $showingGeneratedQRCode,
                            isBlocking: isBlocking,
                            onWriteProfile: { callback in
                                writeProfile(onSuccess: callback)
                            }
                        )
                    }

                    Section("App Appearance") {
                        Picker(
                            "Display Mode",
                            selection: $themeManager.themeMode
                        ) {
                            ForEach(ThemeManager.ThemeMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .onChange(of: themeManager.themeMode) { _, _ in
                            track(
                                "Settings.Appearance.ThemeMode.Changed",
                                extra: ["value": themeManager.themeMode.rawValue]
                            )
                            UIImpactFeedbackGenerator(style: .medium)
                                .impactOccurred()
                        }

                        Picker(
                            "Theme Color",
                            selection: $themeManager.colorPalette
                        ) {
                            ForEach(ThemeManager.ColorPalette.allCases) {
                                palette in
                                Text(palette.displayName).tag(palette)
                            }
                        }
                        .onChange(of: themeManager.colorPalette) { _, _ in
                            track(
                                "Settings.Appearance.ThemeColor.Changed",
                                extra: ["value": themeManager.colorPalette.displayName]
                            )
                            UIImpactFeedbackGenerator(style: .medium)
                                .impactOccurred()
                        }
                    }

                    Section("Notifications") {
                        CustomToggle(
                            title: "Wind-Down Reminder",
                            description:
                                "Get reminded 3 hours before bedtime of optimal sleep habits like dimming the screen, using lamps, and eating and drinking",
                            isOn: $sleepSettings.windDownReminderEnabled,
                            isDisabled: isBlocking,
                            analyticsEvent:
                                "Settings.Notifications.WindDownReminder.Toggled",
                            analyticsParameters: analyticsContext
                        )
                        .onChange(of: sleepSettings.windDownReminderEnabled) {
                            _,
                            _ in
                            WindDownNotificationManager.shared
                                .updateNotification()
                        }

                        Button {
                            track("Settings.SleepTips.Opened")
                            showingSleepTips = true
                        } label: {
                            HStack {
                                Text("View wind-down routine")
                                    .font(.subheadline)
                                Image(systemName: "arrow.right")
                                    .font(.caption)
                            }
                            .foregroundStyle(themeManager.themeColor)
                        }

                        CustomToggle(
                            title: "Live Activity",
                            description:
                                "Shows a live activity on your lock screen with some inspirational quote",
                            isOn: $enableLiveActivity,
                            isDisabled: isBlocking,
                            analyticsEvent:
                                "Settings.Notifications.LiveActivity.Toggled",
                            analyticsParameters: analyticsContext
                        )

                        // CustomToggle(
                        //     title: "Reminder",
                        //     description:
                        //         "Sends a reminder to start this profile when its ended",
                        //     isOn: $enableReminder,
                        //     isDisabled: isBlocking
                        // )
                        // if enableReminder {
                        //     HStack {
                        //         Text("Reminder time")
                        //         Spacer()
                        //         TextField(
                        //             "",
                        //             value: $reminderTimeInMinutes,
                        //             format: .number
                        //         )
                        //         .keyboardType(.numberPad)
                        //         .multilineTextAlignment(.trailing)
                        //         .frame(width: 50)
                        //         .disabled(isBlocking)
                        //         .font(.subheadline)
                        //         .foregroundColor(.secondary)

                        //         Text("minutes")
                        //             .font(.subheadline)
                        //             .foregroundColor(.secondary)
                        //     }.listRowSeparator(.visible)
                        //     VStack(alignment: .leading) {
                        //         Text("Reminder message")
                        //         TextField(
                        //             "Reminder message",
                        //             text: $customReminderMessage,
                        //             prompt: Text(
                        //                 strategyManager.defaultReminderMessage(
                        //                     forProfile: profile
                        //                 )
                        //             ),
                        //             axis: .vertical
                        //         )
                        //         .foregroundColor(.secondary)
                        //         .lineLimit(...3)
                        //         .onChange(of: customReminderMessage) {
                        //             _,
                        //             newValue in
                        //             if newValue.count > 178 {
                        //                 customReminderMessage = String(
                        //                     newValue.prefix(178)
                        //                 )
                        //             }
                        //         }
                        //         .disabled(isBlocking)
                        //     }
                        // }

                        if !isBlocking {
                            Button {
                                track("Settings.Notifications.SystemSettings.Tapped")
                                if let url = URL(
                                    string: UIApplication.openSettingsURLString
                                ) {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Text("Go to settings to disable globally")
                                    .foregroundStyle(themeManager.themeColor)
                                    .font(.caption)
                            }
                        }
                    }
                    Section("Apple Health") {
                        Button {
                            track("Settings.AppleHealth.Opened")
                            showingAppleHealthSettings = true
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 10) {
                                    Image(systemName: "heart.text.square.fill")
                                        .foregroundColor(.red)

                                    Text("Apple Health")
                                        .foregroundColor(theme.textPrimary)

                                    Spacer()

                                    Text(healthKitStatusLabel)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(healthKitStatusColor)

                                    Image(systemName: "chevron.right")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }

                                Text(healthKitSummaryText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Section {
                        Link(
                            destination: URL(
                                string: "https://discord.gg/9tj7J5MESv"
                            )!
                        ) {
                            HStack {
                                Image("Discord")
                                    .renderingMode(.template)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 24, height: 24)
                                    .foregroundColor(theme.textPrimary)
                                Text("Join our Discord")
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .simultaneousGesture(TapGesture().onEnded {
                            Analytics.track("Settings.Community.Discord.Tapped")
                        })
                        .foregroundColor(theme.textPrimary)

                        Link(
                            destination: URL(
                                "https://www.linkedin.com/company/orbitlabsdotstudio"
                            )!
                        ) {
                            HStack {
                                Image("LinkedIn")
                                    .renderingMode(.template)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 28, height: 28)
                                    .foregroundColor(theme.textPrimary)
                                Text("Follow us on LinkedIn")
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .simultaneousGesture(TapGesture().onEnded {
                            Analytics.track("Settings.Community.LinkedIn.Tapped")
                        })
                        .foregroundColor(theme.textPrimary)

                        Link(destination: URL(string: INSTAGRAM_URL)!) {
                            HStack {
                                Image("Instagram")
                                    .renderingMode(.template)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 24, height: 24)
                                    .foregroundColor(theme.textPrimary)
                                Text("Follow us on Instagram")
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .simultaneousGesture(TapGesture().onEnded {
                            Analytics.track("Settings.Community.Instagram.Tapped")
                        })
                        .foregroundColor(theme.textPrimary)
                    } header: {
                        Text("Community")
                    } footer: {
                        Text("Would love to hear your feedback & suggestions!")
                    }

                    if !isDemoSleepProfile {
                        Section("Data") {
                            Button {
                                track("Settings.DataManagement.Opened")
                                showingDataExport = true
                            } label: {
                                HStack {
                                    Text("Import & Export Data")
                                    Spacer()
                                    Image(systemName: "externaldrive.badge.arrow.up.and.down")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .foregroundColor(theme.textPrimary)
                        }
                    }

                    if isDemoSleepProfile {
                        Section("Demo Data") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("This sample was loaded from onboarding so you could explore the app with real sleep patterns.")
                                    .font(.subheadline)
                                    .foregroundColor(theme.textPrimary)

                                Text("The dates are shifted for privacy. Exiting the sample removes the imported history and restores the sleep data you had before demo mode.")
                                    .font(.caption)
                                    .foregroundColor(theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Button(role: .destructive) {
                                track("Settings.DemoData.RemovePrompt.Opened")
                                alertIdentifier = AlertIdentifier(id: .removeDemoData)
                            } label: {
                                Text("Exit Demo and Continue in App")
                            }
                        }
                    }

                    Section("Development") {
                        Button("Restart Onboarding") {
                            Analytics.track("Settings.Development.RestartOnboarding.Tapped")
                            SleepSettings.shared.isOnboarded = false
                            dismissIfNeeded()
                        }
                        .foregroundColor(.red)

                        Button("Reset Sleep Data") {
                            Analytics.track("Settings.Development.ResetSleepData.Tapped")
                            if let sessions = profile?.sessions {
                                let deletions = sessions.map {
                                    (syncIdentifier: $0.healthKitSyncIdentifier, profileID: $0.blockedProfile.id)
                                }
                                Task { @MainActor in
                                    for deletion in deletions {
                                        await healthKitSyncManager.deleteSessionFromHealthKit(
                                            syncIdentifier: deletion.syncIdentifier,
                                            profileID: deletion.profileID
                                        )
                                    }
                                }
                                for session in sessions {
                                    modelContext.delete(session)
                                }
                                try? modelContext.save()
                            }
                        }
                        .foregroundColor(.red)
                    }

                }
                .listRowBackground(Rectangle().fill(.thinMaterial))
            }
            .scrollContentBackground(.hidden)
            .background(theme.backgroundGradient)
            .onAppear {
                track("Settings.Viewed")
            }
            .onChange(of: enableAllowMode) {
                _,
                newValue in
                selectedActivity = FamilyActivitySelection(
                    includeEntireCategory: newValue
                )
            }
            .onChange(of: sleepSettings.optimalSleepTime) { _, _ in
                track("Settings.SleepGoal.Bedtime.Changed")
                // Reschedule wind-down notification when sleep time changes
                WindDownNotificationManager.shared.updateNotification()
            }
            .onChange(of: sleepSettings.optimalWakeTime) { _, _ in
                track("Settings.SleepGoal.WakeTime.Changed")
            }
            .onChange(of: enableLiveActivity) { oldValue, newValue in
                guard oldValue != newValue else { return }
                autosaveProfileIfNeeded()
            }
            .onChange(of: physicalUnblockNFCTagId) { oldValue, newValue in
                guard oldValue != newValue else { return }
                autosaveProfileIfNeeded()
            }
            .onChange(of: physicalUnblockQRCodeId) { oldValue, newValue in
                guard oldValue != newValue else { return }
                autosaveProfileIfNeeded()
            }
            // Schedule update handlers removed with blocking features
            // .onChange(of: useSleepSchedule) { _, newValue in
            //     guard let existingProfile = profile else { return }
            //     if let updatedProfile = try? BlockedProfiles.updateProfile(
            //         existingProfile,
            //         in: modelContext,
            //         useSleepSchedule: newValue
            //     ) {
            //         DeviceActivityCenterUtil.scheduleTimerActivity(for: updatedProfile)
            //     }
            // }
            // .onChange(of: sleepSettings.optimalSleepTime) { _, _ in
            //     guard let existingProfile = profile, useSleepSchedule else { return }
            //     DeviceActivityCenterUtil.scheduleTimerActivity(for: existingProfile)
            // }
            // .onChange(of: sleepSettings.optimalWakeTime) { _, _ in
            //     guard let existingProfile = profile, useSleepSchedule else { return }
            //     DeviceActivityCenterUtil.scheduleTimerActivity(for: existingProfile)
            // }
            .navigationTitle(isEditing ? "Sleep Settings" : "New Sleep Profile")
            .toolbar {
                if isSheetPresentation {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: {
                            track("Settings.Cancel.Tapped")
                            dismiss()
                        }) {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel("Cancel")
                    }
                }

                if isEditing, donationManager.hasPurchasedTip {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: {
                            track("Settings.Support.Opened")
                            showingSupportView = true
                        }) {
                            Image(systemName: "heart.fill")
                                .foregroundColor(.red)
                        }
                        .accessibilityLabel("Support the Developer")
                    }
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.flexible, placement: .topBarTrailing)
                }

                if !isBlocking && !isEditing {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: {
                            track("Settings.Save.Tapped")
                            saveProfile()
                        }) {
                            Image(systemName: "checkmark")
                        }
                        .disabled(name.isEmpty)
                        .accessibilityLabel(isEditing ? "Update" : "Create")
                    }
                }
            }
            .sheet(isPresented: $showingActivityPicker) {
                AppPicker(
                    selection: $selectedActivity,
                    isPresented: $showingActivityPicker,
                    allowMode: enableAllowMode
                )
            }
            .sheet(isPresented: $showingDomainPicker) {
                DomainPicker(
                    domains: $domains,
                    isPresented: $showingDomainPicker,
                    allowMode: enableAllowModeDomain
                )
            }
            .sheet(isPresented: $showingSchedulePicker) {
                SchedulePicker(
                    schedule: $schedule,
                    isPresented: $showingSchedulePicker
                )
            }
            .sheet(isPresented: $showingGeneratedQRCode) {
                if let profileToWrite = profile {
                    let url = BlockedProfiles.getProfileDeepLink(profileToWrite)
                    QRCodeView(
                        url: url,
                        profileName: profileToWrite
                            .name
                    )
                }
            }
            .sheet(isPresented: $showingSleepTips) {
                SleepHygieneTipsView()
            }
            .sheet(isPresented: $showingSupportView) {
                SupportView()
            }
            .sheet(isPresented: isDataExportPresented) {
                BlockedProfileDataExportView()
            }
            .navigationDestination(isPresented: $showingAppleHealthSettings) {
                AppleHealthSettingsView()
            }
            .background(
                TextFieldAlert(
                    isPresented: $showingClonePrompt,
                    title: "Duplicate Profile",
                    message: nil,
                    text: $cloneName,
                    placeholder: "Profile Name",
                    confirmTitle: "Create",
                    cancelTitle: "Cancel",
                    onConfirm: { enteredName in
                        let trimmed = enteredName.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        )
                        guard !trimmed.isEmpty else { return }
                        do {
                            if let source = profile {
                                let clonedProfile =
                                    try BlockedProfiles.cloneProfile(
                                        source,
                                        in: modelContext,
                                        newName: trimmed
                                    )
                                DeviceActivityCenterUtil.scheduleTimerActivity(
                                    for: clonedProfile
                                )
                            }
                        } catch {
                            showError(message: error.localizedDescription)
                        }
                    }
                )
            )
            .sheet(isPresented: $showingPhysicalUnblockView) {
                BlockingStrategyActionView(
                    customView: physicalReader.readQRCode(
                        onSuccess: {
                            showingPhysicalUnblockView = false
                            physicalUnblockQRCodeId = $0
                        },
                        onFailure: { _ in
                            showingPhysicalUnblockView = false
                            showError(
                                message:
                                    "Failed to read QR code, please try again or use a different QR code."
                            )
                        }
                    )
                )
            }
            .alert(item: $alertIdentifier) { alert in
                switch alert.id {
                case .error:
                    return Alert(
                        title: Text("Error"),
                        message: Text(
                            alert.errorMessage ?? "An unknown error occurred"
                        ),
                        dismissButton: .default(Text("OK"))
                    )
                case .deleteProfile:
                    return Alert(
                        title: Text("Delete Profile"),
                        message: Text(
                            "Are you sure you want to delete this profile? This action cannot be undone."
                        ),
                        primaryButton: .cancel(),
                        secondaryButton: .destructive(Text("Delete")) {
                            dismissIfNeeded()
                            if let profileToDelete = profile {
                                let deletions = profileToDelete.sessions.map {
                                    (syncIdentifier: $0.healthKitSyncIdentifier, profileID: $0.blockedProfile.id)
                                }

                                Task { @MainActor in
                                    for deletion in deletions {
                                        await healthKitSyncManager.deleteSessionFromHealthKit(
                                            syncIdentifier: deletion.syncIdentifier,
                                            profileID: deletion.profileID
                                        )
                                    }

                                    do {
                                        try BlockedProfiles.deleteProfile(
                                            profileToDelete,
                                            in: modelContext
                                        )
                                    } catch {
                                        showError(
                                            message: error.localizedDescription
                                        )
                                    }
                                }
                            }
                        }
                    )
                case .removeDemoData:
                    return Alert(
                        title: Text("Remove Demo Data"),
                        message: Text("This deletes the imported sample history and restores the sleep data and profile you were using before demo mode."),
                        primaryButton: .cancel(),
                        secondaryButton: .destructive(Text("Exit Demo")) {
                            Task { @MainActor in
                                do {
                                    try DemoSleepDataManager.removeDemoData(in: modelContext)
                                    dismissIfNeeded()
                                } catch {
                                    showError(message: error.localizedDescription)
                                }
                            }
                        }
                    )
                }
            }
        }
    }

    private func showError(message: String) {
        track("Settings.Error.Shown")
        alertIdentifier = AlertIdentifier(id: .error, errorMessage: message)
    }

    private func writeProfile(onSuccess: ((String) -> Void)? = nil) {
        if let profileToWrite = profile {
            let url = BlockedProfiles.getProfileDeepLink(profileToWrite)
            nfcWriter.writeURL(url, onSuccess: onSuccess)
        }
    }

    private func autosaveProfileIfNeeded() {
        guard isEditing, profile != nil, !isBlocking else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        persistProfile(origin: .autosave, dismissAfterSaving: false)
    }

    private func saveProfile() {
        persistProfile(origin: .manual, dismissAfterSaving: true)
    }

    private func persistProfile(
        origin: SaveOrigin,
        dismissAfterSaving: Bool
    ) {
        do {
            track(origin == .autosave ? "Settings.AutoSave.Attempted" : "Settings.Save.Attempted")
            // Update schedule date
            schedule.updatedAt = Date()

            // Calculate reminder time in seconds or nil if disabled
            let reminderTimeSeconds: UInt32? =
                enableReminder ? UInt32(reminderTimeInMinutes * 60) : nil

            if let existingProfile = profile {
                // Update existing profile
                let updatedProfile = try BlockedProfiles.updateProfile(
                    existingProfile,
                    in: modelContext,
                    name: name,
                    selection: selectedActivity,
                    blockingStrategyId: selectedStrategy?.getIdentifier(),
                    enableLiveActivity: enableLiveActivity,
                    reminderTime: reminderTimeSeconds,
                    customReminderMessage: customReminderMessage,
                    enableBreaks: enableBreaks,
                    breakTimeInMinutes: breakTimeInMinutes,
                    enableStrictMode: enableStrictMode,
                    enableAllowMode: enableAllowMode,
                    enableAllowModeDomains: enableAllowModeDomain,
                    enableSafariBlocking: enableSafariBlocking,
                    useSleepSchedule: useSleepSchedule,
                    domains: domains,
                    physicalUnblockNFCTagId: physicalUnblockNFCTagId,
                    physicalUnblockQRCodeId: physicalUnblockQRCodeId,
                    schedule: schedule,
                    disableBackgroundStops: disableBackgroundStops
                )

                // Schedule restrictions
                DeviceActivityCenterUtil.scheduleTimerActivity(
                    for: updatedProfile
                )
            } else {
                let newProfile = try BlockedProfiles.createProfile(
                    in: modelContext,
                    name: name,
                    selection: selectedActivity,
                    blockingStrategyId: selectedStrategy?
                        .getIdentifier() ?? NFCBlockingStrategy.id,
                    enableLiveActivity: enableLiveActivity,
                    reminderTimeInSeconds: reminderTimeSeconds,
                    customReminderMessage: customReminderMessage,
                    enableBreaks: enableBreaks,
                    breakTimeInMinutes: breakTimeInMinutes,
                    enableStrictMode: enableStrictMode,
                    enableAllowMode: enableAllowMode,
                    enableAllowModeDomains: enableAllowModeDomain,
                    enableSafariBlocking: enableSafariBlocking,
                    useSleepSchedule: useSleepSchedule,
                    domains: domains,
                    physicalUnblockNFCTagId: physicalUnblockNFCTagId,
                    physicalUnblockQRCodeId: physicalUnblockQRCodeId,
                    schedule: schedule,
                    disableBackgroundStops: disableBackgroundStops
                )

                // Schedule restrictions
                DeviceActivityCenterUtil.scheduleTimerActivity(for: newProfile)
            }

            track(origin == .autosave ? "Settings.AutoSave.Succeeded" : "Settings.Save.Succeeded")
            if dismissAfterSaving {
                dismissIfNeeded()
            }
        } catch {
            track(origin == .autosave ? "Settings.AutoSave.Failed" : "Settings.Save.Failed")
            alertIdentifier = AlertIdentifier(
                id: .error,
                errorMessage: error.localizedDescription
            )
        }
    }

    private func dismissIfNeeded() {
        if isSheetPresentation {
            dismiss()
        }
    }
}

// Preview provider for SwiftUI previews
#Preview {
    BlockedProfileView()
        .environmentObject(NFCWriter())
        .environmentObject(StrategyManager())
        .environmentObject(HealthKitSleepSyncManager.shared)
        .environmentObject(ThemeManager.shared)
        .environmentObject(TipManager())
        .modelContainer(for: BlockedProfiles.self, inMemory: true)
}

#Preview {
    let previewProfile = BlockedProfiles(
        name: "test",
        selectedActivity: FamilyActivitySelection(),
        reminderTimeInSeconds: 60
    )

    BlockedProfileView(profile: previewProfile)
        .environmentObject(NFCWriter())
        .environmentObject(StrategyManager())
        .environmentObject(HealthKitSleepSyncManager.shared)
        .environmentObject(ThemeManager.shared)
        .environmentObject(TipManager())
        .modelContainer(for: BlockedProfiles.self, inMemory: true)
}
