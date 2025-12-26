import FamilyControls
import Foundation
import SwiftData
import SwiftUI

// Alert identifier for managing multiple alerts
struct AlertIdentifier: Identifiable {
    enum AlertType {
        case error
        case deleteProfile
    }

    let id: AlertType
    var errorMessage: String?
}

struct BlockedProfileView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var nfcWriter: NFCWriter
    @EnvironmentObject private var strategyManager: StrategyManager
    @Environment(\.colorScheme) var colorScheme
    @ObservedObject var sleepSettings = SleepSettings.shared

    var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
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
    @State private var enableLiveActivity: Bool = false
    @State private var enableReminder: Bool = false
    @State private var enableBreaks: Bool = false
    @State private var breakTimeInMinutes: Int = 15
    @State private var enableStrictMode: Bool = false
    @State private var reminderTimeInMinutes: Int = 15
    @State private var customReminderMessage: String
    @State private var enableAllowMode: Bool = false
    @State private var enableAllowModeDomain: Bool = false
    @State private var enableSafariBlocking: Bool = true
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


    @State private var showingInsights = false

    @State private var selectedActivity = FamilyActivitySelection()
    @State private var selectedStrategy: BlockingStrategy? = nil

    // State for strict wake tag toggle
    @State private var useStrictWakeTag: Bool = false

    private let physicalReader: PhysicalReader = PhysicalReader()

    private var isEditing: Bool {
        profile != nil
    }

    private var isBlocking: Bool {
        strategyManager.activeSession?.isActive ?? false
    }

    init(profile: BlockedProfiles? = nil) {
        self.profile = profile
        _name = State(initialValue: profile?.name ?? "")
        _selectedActivity = State(
            initialValue: profile?.selectedActivity ?? FamilyActivitySelection()
        )
        _enableLiveActivity = State(
            initialValue: profile?.enableLiveActivity ?? false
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

    // Initialize strict wake tag state based on existing profile data
    _useStrictWakeTag = State(
      initialValue: profile?.physicalUnblockNFCTagId != nil || profile?.physicalUnblockQRCodeId != nil
    )
  }

    var body: some View {
        NavigationStack {
            Form {
                Group {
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
                                onApply: { saveProfile() },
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
                    }

                    Section("App Appearance") {
                        Picker(
                            "Theme Color",
                            selection: $themeManager.selectedColorName
                        ) {
                            ForEach(ThemeManager.availableColors, id: \.name) {
                                colorOption in
                                HStack {
                                    Circle()
                                        .fill(colorOption.color)
                                        .frame(width: 20, height: 20)
                                    Text(colorOption.name)
                                }
                                .tag(colorOption.name)
                            }
                        }
                        .onChange(of: themeManager.selectedColorName) { _, _ in
                            UIImpactFeedbackGenerator(style: .medium)
                                .impactOccurred()
                        }

                        Picker(
                            "Display Mode",
                            selection: $themeManager.themeMode
                        ) {
                            ForEach(ThemeManager.ThemeMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .onChange(of: themeManager.themeMode) { _, _ in
                            UIImpactFeedbackGenerator(style: .medium)
                                .impactOccurred()
                        }
                    }

                    //        Section((enableAllowMode ? "Allowed" : "Blocked") + " Apps") {
                    //          BlockedProfileAppSelector(
                    //            selection: selectedActivity,
                    //            buttonAction: { showingActivityPicker = true },
                    //            allowMode: enableAllowMode,
                    //            disabled: isBlocking
                    //          )

                    //          CustomToggle(
                    //            title: "Apps Allow Mode",
                    //            description:
                    //              "Pick apps to allow and block everything else. This will erase any other selection you've made.",
                    //            isOn: $enableAllowMode,
                    //            isDisabled: isBlocking
                    //          )
                    //
                    //          CustomToggle(
                    //            title: "Block Safari",
                    //            description:
                    //              "Block Safari websites that are selected in the app selector above. When disabled, Safari will remain unrestricted regardless of the websites you pick.",
                    //            isOn: $enableSafariBlocking,
                    //            isDisabled: isBlocking
                    //          )
                    //        }

                    //        Section((enableAllowModeDomain ? "Allowed" : "Blocked") + " Domains") {
                    //          BlockedProfileDomainSelector(
                    //            domains: domains,
                    //            buttonAction: { showingDomainPicker = true },
                    //            allowMode: enableAllowModeDomain,
                    //            disabled: isBlocking
                    //          )
                    //
                    //          CustomToggle(
                    //            title: "Domain Allow Mode",
                    //            description:
                    //              "Pick domains to allow and block everything else. This will erase any other selection you've made.",
                    //            isOn: $enableAllowModeDomain,
                    //            isDisabled: isBlocking
                    //          )
                    //        }

                    //        BlockingStrategyList(
                    //          strategies: StrategyManager.availableStrategies,
                    //          selectedStrategy: $selectedStrategy,
                    //          disabled: isBlocking
                    //        )

                    //        Section("Schedule") {
                    //          BlockedProfileScheduleSelector(
                    //            schedule: schedule,
                    //            buttonAction: { showingSchedulePicker = true },
                    //            disabled: isBlocking
                    //          )
                    //        }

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

                        // Replaced Strict Unlocks with NFC & QR Shortcuts
                        if isEditing {
                            Section("NFC & QR Shortcuts") {
                                Toggle("Use separate tag to wake up", isOn: Binding(
                                    get: { useStrictWakeTag },
                                    set: { newValue in
                                        useStrictWakeTag = newValue
                                        if !newValue {
                                            // Reset strict tags when disabling
                                            physicalUnblockNFCTagId = nil
                                            physicalUnblockQRCodeId = nil
                                        }
                                    }
                                ))
                                .disabled(isBlocking)

                                if !useStrictWakeTag {
                                    // Single Tag Mode
                                    Button(action: writeProfile) {
                                        Label("Write Sleep/Wake Tag", systemImage: "tag")
                                    }
                                    .disabled(isBlocking)

                                    Button(action: { showingGeneratedQRCode = true }) {
                                        Label("Show QR Code", systemImage: "qrcode")
                                    }
                                    .disabled(isBlocking)
                                } else {
                                    // Separate Tags Mode
                                    Button(action: writeProfile) {
                                        Label("Write Sleep Tag", systemImage: "tag")
                                    }
                                    .disabled(isBlocking)

                                    Group {
                                        if let tagId = physicalUnblockNFCTagId {
                                            HStack {
                                                Label("Wake Tag Registered", systemImage: "checkmark.circle.fill")
                                                    .foregroundColor(.green)
                                                Spacer()
                                                Button(action: { physicalUnblockNFCTagId = nil }) {
                                                    Image(systemName: "trash")
                                                        .foregroundColor(.red)
                                                }
                                            }
                                        } else {
                                             Button(action: {
                                                 physicalReader.readNFCTag(
                                                    onSuccess: { physicalUnblockNFCTagId = $0 }
                                                 )
                                             }) {
                                                Label("Register Wake Tag", systemImage: "lock.shield")
                                             }
                                        }

                                        // Optional: Write Wake Tag (URL)
                                        Button(action: writeProfile) {
                                             Label("Write Wake Tag (Optional)", systemImage: "tag.fill")
                                        }
                                    }
                                    .disabled(isBlocking)

                                    Group {
                                        if let qrId = physicalUnblockQRCodeId {
                                            HStack {
                                                Label("Wake QR Registered", systemImage: "checkmark.circle.fill")
                                                    .foregroundColor(.green)
                                                Spacer()
                                                Button(action: { physicalUnblockQRCodeId = nil }) {
                                                    Image(systemName: "trash")
                                                        .foregroundColor(.red)
                                                }
                                            }
                                        } else {
                                             Button(action: {
                                                 showingPhysicalUnblockView = true
                                             }) {
                                                Label("Register Wake QR", systemImage: "qrcode.viewfinder")
                                             }
                                        }

                                        Button(action: { showingGeneratedQRCode = true }) {
                                             Label("Show Wake QR Code (Optional)", systemImage: "qrcode")
                                        }
                                    }
                                    .disabled(isBlocking)
                                }
                            }
                        }


                    Section("Notifications") {
                        CustomToggle(
                            title: "Live Activity",
                            description:
                                "Shows a live activity on your lock screen with some inspirational quote",
                            isOn: $enableLiveActivity,
                            isDisabled: isBlocking
                        )

                        CustomToggle(
                            title: "Reminder",
                            description:
                                "Sends a reminder to start this profile when its ended",
                            isOn: $enableReminder,
                            isDisabled: isBlocking
                        )
                        if enableReminder {
                            HStack {
                                Text("Reminder time")
                                Spacer()
                                TextField(
                                    "",
                                    value: $reminderTimeInMinutes,
                                    format: .number
                                )
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 50)
                                .disabled(isBlocking)
                                .font(.subheadline)
                                .foregroundColor(.secondary)

                                Text("minutes")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }.listRowSeparator(.visible)
                            VStack(alignment: .leading) {
                                Text("Reminder message")
                                TextField(
                                    "Reminder message",
                                    text: $customReminderMessage,
                                    prompt: Text(
                                        strategyManager.defaultReminderMessage(
                                            forProfile: profile
                                        )
                                    ),
                                    axis: .vertical
                                )
                                .foregroundColor(.secondary)
                                .lineLimit(...3)
                                .onChange(of: customReminderMessage) {
                                    _,
                                    newValue in
                                    if newValue.count > 178 {
                                        customReminderMessage = String(
                                            newValue.prefix(178)
                                        )
                                    }
                                }
                                .disabled(isBlocking)
                            }
                        }

                        if !isBlocking {
                            Button {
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

                    Section("Development") {
                        Button("Restart Onboarding") {
                            SleepSettings.shared.isOnboarded = false
                            dismiss()
                        }
                        .foregroundColor(.red)

                        Button("Reset Sleep Data") {
                            if let sessions = profile?.sessions {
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
            .onChange(of: enableAllowMode) {
                _,
                newValue in
                selectedActivity = FamilyActivitySelection(
                    includeEntireCategory: newValue
                )
            }
            .navigationTitle(isEditing ? "Sleep Settings" : "New Sleep Profile")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Cancel")
                }

                if isEditing, let validProfile = profile {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button(action: { showingInsights = true }) {
                            Image(systemName: "eyeglasses")
                        }
                        .accessibilityLabel("View Insights")
                    }
                }

                if #available(iOS 26.0, *) {
                    ToolbarSpacer(.flexible, placement: .topBarTrailing)
                }

                if !isBlocking {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: { saveProfile() }) {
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
            .sheet(isPresented: $showingInsights) {
                if let validProfile = profile {
                    ProfileInsightsView(profile: validProfile)
                }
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
                            dismiss()
                            if let profileToDelete = profile {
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
                    )
                }
            }
        }
    }

    private func showError(message: String) {
        alertIdentifier = AlertIdentifier(id: .error, errorMessage: message)
    }

    private func writeProfile() {
        if let profileToWrite = profile {
            let url = BlockedProfiles.getProfileDeepLink(profileToWrite)
            nfcWriter.writeURL(url)
        }
    }

    private func saveProfile() {
        do {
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
                    domains: domains,
                    physicalUnblockNFCTagId: physicalUnblockNFCTagId,
                    physicalUnblockQRCodeId: physicalUnblockQRCodeId,
                    schedule: schedule,
                    disableBackgroundStops: disableBackgroundStops
                )

                // Schedule restrictions
                DeviceActivityCenterUtil.scheduleTimerActivity(for: newProfile)
            }

            dismiss()
        } catch {
            alertIdentifier = AlertIdentifier(
                id: .error,
                errorMessage: error.localizedDescription
            )
        }
    }
}

// Preview provider for SwiftUI previews
#Preview {
    BlockedProfileView()
        .environmentObject(NFCWriter())
        .environmentObject(StrategyManager())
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
        .modelContainer(for: BlockedProfiles.self, inMemory: true)
}
