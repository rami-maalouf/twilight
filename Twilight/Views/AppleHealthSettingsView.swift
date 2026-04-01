import SwiftData
import SwiftUI
import TelemetryDeck

struct AppleHealthSettingsView: View {
    @ObservedObject private var sleepSettings = SleepSettings.shared
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var healthKitSyncManager: HealthKitSleepSyncManager
    @EnvironmentObject private var themeManager: ThemeManager

    @State private var isConnecting = false

    private enum ConnectionState: String {
        case connected
        case readyToEnable
        case notDetermined
        case denied
        case unavailable
        case demo
    }

    private var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private var connectionState: ConnectionState {
        if DemoSleepDataManager.isCurrentProfileDemo(sleepSettings.sleepProfileId) {
            return .demo
        }

        switch healthKitSyncManager.authorizationState {
        case .authorized:
            return sleepSettings.healthSyncEnabled ? .connected : .readyToEnable
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .unavailable:
            return .unavailable
        }
    }

    private var accentColor: Color {
        switch connectionState {
        case .connected:
            return theme.success
        case .readyToEnable, .notDetermined:
            return theme.actionPrimary
        case .denied:
            return theme.warning
        case .unavailable:
            return theme.textSecondary
        case .demo:
            return theme.textSecondary
        }
    }

    private var statusLabel: String {
        switch connectionState {
        case .connected:
            return "Connected"
        case .readyToEnable:
            return "Ready to enable"
        case .notDetermined:
            return "Not connected"
        case .denied:
            return "Permission denied"
        case .unavailable:
            return "Unavailable"
        case .demo:
            return "Demo only"
        }
    }

    private var heroTitle: String {
        switch connectionState {
        case .connected:
            return "Apple Health is connected"
        case .readyToEnable:
            return "Apple Health is ready"
        case .notDetermined:
            return "Connect Apple Health"
        case .denied:
            return "Apple Health needs permission"
        case .unavailable:
            return "Apple Health is unavailable"
        case .demo:
            return "Demo data stays local"
        }
    }

    private var heroSubtitle: String {
        switch connectionState {
        case .connected:
            return "Completed sleep sessions now sync to Apple Health automatically, and Twilight keeps its own edits in sync too."
        case .readyToEnable:
            return "Twilight already has Apple Health access. Turn syncing back on and completed sleep sessions will start exporting again."
        case .notDetermined:
            return "Give Twilight permission once and completed sleep sessions will start syncing to Apple Health automatically."
        case .denied:
            return "Twilight cannot write sleep sessions until Apple Health access is enabled in Settings."
        case .unavailable:
            return "This device does not support Apple Health, so Twilight will keep sleep tracking local only."
        case .demo:
            return "This onboarding sample is for exploration only. Twilight keeps it local and will not export it to Apple Health."
        }
    }

    private var statusSummary: String {
        switch connectionState {
        case .connected:
            return "Completed sleep sessions sync automatically after each night ends. You can also resync your full history if needed."
        case .readyToEnable:
            return "Permission is already granted. Turning sync back on will not show the Apple Health prompt again."
        case .notDetermined:
            return "Twilight needs permission before it can write completed sleep sessions to Apple Health."
        case .denied:
            return "Apple Health access is disabled for Twilight. Open Settings and allow Health access to reconnect."
        case .unavailable:
            return "Apple Health is unavailable on this device."
        case .demo:
            return "The imported demo is intentionally excluded from Apple Health syncing, even if permission is already granted."
        }
    }

    private var primaryActionTitle: String? {
        switch connectionState {
        case .connected:
            return healthKitSyncManager.isSyncingHistory
                ? "Resyncing sleep history..."
                : "Resync all sleep history"
        case .readyToEnable:
            return isConnecting ? "Turning on sync..." : "Turn on Apple Health sync"
        case .notDetermined:
            return isConnecting ? "Connecting..." : "Connect Apple Health"
        case .denied:
            return "Open Settings"
        case .unavailable:
            return nil
        case .demo:
            return nil
        }
    }

    private var primaryActionIcon: String? {
        guard !isConnecting else { return nil }

        switch connectionState {
        case .connected:
            return "arrow.clockwise"
        case .readyToEnable, .notDetermined:
            return "heart.fill"
        case .denied:
            return "gearshape.fill"
        case .unavailable:
            return nil
        case .demo:
            return nil
        }
    }

    private var primaryActionColor: Color {
        switch connectionState {
        case .connected:
            return theme.success
        case .readyToEnable, .notDetermined:
            return theme.actionPrimary
        case .denied:
            return theme.warning
        case .unavailable:
            return theme.textSecondary
        case .demo:
            return theme.textSecondary
        }
    }

    private var shouldShowDisableAction: Bool {
        connectionState == .connected
    }

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            StarfieldView(starCount: 34, showShootingStars: true)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        heroCard
                        if connectionState == .demo {
                            demoCard
                        } else {
                            benefitsCard
                            permissionsCard
                        }
                        statusCard

                        if let lastErrorMessage = healthKitSyncManager.lastErrorMessage {
                            errorCard(message: lastErrorMessage)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                }

                actionArea
                    .padding(.horizontal)
                    .padding(.bottom, 30)
                    .padding(.top, 12)
                    .background(
                        LinearGradient(
                            colors: [
                                Color.clear,
                                Color.black.opacity(colorScheme == .dark ? 0.22 : 0.06),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
        }
        .navigationTitle("Apple Health")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .onAppear {
            healthKitSyncManager.refreshAuthorizationStatus()
            Analytics.track(
                "Settings.AppleHealth.Screen.Viewed",
                with: ["state": connectionState.rawValue]
            )
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.18))
                        .frame(width: 58, height: 58)

                    Image(systemName: "heart.text.square.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(accentColor)
                }

                VStack(alignment: .leading, spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: 10) {
                            Text(heroTitle)
                                .font(.title2.bold())
                                .foregroundColor(theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)

                            statusBadge
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text(heroTitle)
                                .font(.title2.bold())
                                .foregroundColor(theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)

                            statusBadge
                        }
                    }

                    Text(heroSubtitle)
                        .font(.subheadline)
                        .foregroundColor(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .foregroundColor(theme.textPrimary.opacity(0.8))
                    .padding(.top, 1)

                Text("Your sleep logs stay in Twilight whether or not you connect Apple Health. This screen only controls syncing for completed nights.")
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(theme.cardBackground.opacity(0.55))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
            .cornerRadius(14)
        }
        .padding(20)
        .background(cardBackground(glow: accentColor))
    }

    private var benefitsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                icon: "sparkles.rectangle.stack.fill",
                title: "Why connect it",
                subtitle: "Make Apple Health feel like a natural extension of Twilight instead of another place you need to manage manually."
            )

            VStack(spacing: 12) {
                featureRow(
                    icon: "arrow.triangle.2.circlepath.circle.fill",
                    color: theme.actionPrimary,
                    title: "Automatic sync after each completed night",
                    subtitle: "Twilight sends finished sleep sessions to Apple Health as soon as a session has both a sleep and wake time."
                )
                featureRow(
                    icon: "pencil.and.scribble",
                    color: .orange,
                    title: "Edits and deletions stay aligned",
                    subtitle: "Twilight reads the sleep entries it creates so changes you make in the app stay in sync."
                )
                featureRow(
                    icon: "clock.arrow.circlepath",
                    color: .pink,
                    title: "Resync your backlog anytime",
                    subtitle: "If you already have nights logged in Twilight, you can push your full history back into Apple Health from here."
                )
            }
        }
        .padding(20)
        .background(cardBackground(glow: theme.actionPrimary))
    }

    private var permissionsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                icon: "hand.raised.fill",
                title: "What Twilight can access",
                subtitle: "Only the Apple Health data needed to keep your sleep log in sync."
            )

            VStack(alignment: .leading, spacing: 12) {
                factRow(
                    icon: "checkmark.circle.fill",
                    title: "Writes completed sleep sessions",
                    subtitle: "Twilight exports the sleep sessions you finish inside the app."
                )
                factRow(
                    icon: "checkmark.circle.fill",
                    title: "Reads the matching sleep entries it created",
                    subtitle: "That lets Twilight keep edits and deletions in sync instead of leaving stale Apple Health entries behind."
                )
                factRow(
                    icon: "checkmark.circle.fill",
                    title: "You stay in control",
                    subtitle: "You can turn syncing off from this screen at any time without removing your local Twilight logs."
                )
            }
        }
        .padding(20)
        .background(cardBackground(glow: .red))
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                icon: "waveform.path.ecg.text.page.fill",
                title: "Current status",
                subtitle: "This is the live state of Twilight's Apple Health connection right now."
            )

            HStack {
                Text("Status")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(theme.textPrimary)
                Spacer()
                statusBadge
            }

            Text(statusSummary)
                .font(.subheadline)
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if connectionState == .readyToEnable {
                tipCallout(
                    icon: "bolt.fill",
                    text: "Permission is already granted, so turning sync back on is immediate."
                )
            }

            if connectionState == .denied {
                tipCallout(
                    icon: "gearshape.fill",
                    text: "Open the iPhone Settings app, then re-enable Health access for Twilight."
                )
            }

            if connectionState == .connected {
                tipCallout(
                    icon: "checkmark.seal.fill",
                    text: "Twilight will keep syncing completed sleep sessions in the background whenever you finish a night."
                )
            }

            if connectionState == .demo {
                tipCallout(
                    icon: "sparkles",
                    text: "If you want Apple Health sync later, exit the demo and keep going in Twilight with your own Sleep profile."
                )
            }
        }
        .padding(20)
        .background(cardBackground(glow: accentColor))
    }

    private var demoCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                icon: "person.crop.circle.badge.questionmark",
                title: "Why sync is disabled",
                subtitle: "The onboarding sample is meant to show Twilight's charts, logs, and trends without mixing demo history into your real Apple Health record."
            )

            VStack(alignment: .leading, spacing: 12) {
                factRow(
                    icon: "checkmark.circle.fill",
                    title: "Dates are shifted for privacy",
                    subtitle: "Only the sleep and wake timing patterns are carried forward."
                )
                factRow(
                    icon: "checkmark.circle.fill",
                    title: "Nothing exports to Apple Health",
                    subtitle: "This sample stays inside Twilight until you remove it."
                )
                factRow(
                    icon: "checkmark.circle.fill",
                    title: "Your data comes back",
                    subtitle: "Use the Exit Demo button or the Demo Data section in Settings to remove the sample and restore the sleep profile you were using before demo mode."
                )
            }
        }
        .padding(20)
        .background(cardBackground(glow: theme.textSecondary))
    }

    private var actionArea: some View {
        VStack(spacing: 12) {
            if let primaryActionTitle {
                ActionButton(
                    title: primaryActionTitle,
                    backgroundColor: primaryActionColor,
                    iconName: primaryActionIcon,
                    isLoading: isConnecting || healthKitSyncManager.isSyncingHistory && connectionState == .connected
                ) {
                    handlePrimaryAction()
                }
            }

            if shouldShowDisableAction {
                secondaryActionButton(
                    title: "Turn off Apple Health sync",
                    icon: "pause.circle.fill",
                    color: theme.textPrimary
                ) {
                    disableSync()
                }
            }
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(accentColor)
                .frame(width: 8, height: 8)

            Text(statusLabel)
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.textPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(theme.cardBackground.opacity(0.72))
        .overlay(
            Capsule()
                .stroke(accentColor.opacity(0.28), lineWidth: 1)
        )
        .clipShape(Capsule())
    }

    private func sectionHeader(
        icon: String,
        title: String,
        subtitle: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .foregroundColor(accentColor)
                Text(title)
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)
            }

            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func featureRow(
        icon: String,
        color: Color,
        title: String,
        subtitle: String
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.16))
                    .frame(width: 42, height: 42)

                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(color)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(theme.cardBackground.opacity(0.5))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .cornerRadius(16)
    }

    private func factRow(
        icon: String,
        title: String,
        subtitle: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(accentColor)
                .font(.system(size: 16, weight: .semibold))
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(theme.textPrimary)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    private func tipCallout(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(accentColor)
                .padding(.top, 1)

            Text(text)
                .font(.caption)
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(theme.cardBackground.opacity(0.55))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(accentColor.opacity(0.2), lineWidth: 1)
        )
        .cornerRadius(14)
    }

    private func errorCard(message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.red)
                Text("Something needs attention")
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)
            }

            Text(message)
                .font(.subheadline)
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(cardBackground(glow: .red))
    }

    private func secondaryActionButton(
        title: String,
        icon: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(.thinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
            )
            .cornerRadius(18)
            .foregroundColor(color)
        }
    }

    private func cardBackground(glow: Color) -> some View {
        RoundedRectangle(cornerRadius: 24)
            .fill(theme.cardBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(glow.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: glow.opacity(0.12), radius: 18, x: 0, y: 12)
    }

    private func handlePrimaryAction() {
        switch connectionState {
        case .connected:
            resyncHistory()
        case .readyToEnable, .notDetermined:
            connectAppleHealth()
        case .denied:
            openSystemSettings()
        case .unavailable, .demo:
            break
        }
    }

    private func connectAppleHealth() {
        guard !isConnecting else { return }

        Analytics.track(
            "Settings.AppleHealth.Connect.Tapped",
            with: ["state": connectionState.rawValue]
        )

        isConnecting = true

        Task { @MainActor in
            let enabled = await healthKitSyncManager.enableSync(in: modelContext)
            isConnecting = false

            Analytics.track(
                enabled
                    ? "Settings.AppleHealth.Authorization.Granted"
                    : "Settings.AppleHealth.Authorization.Denied",
                with: ["status": healthKitSyncManager.authorizationState.rawValue]
            )
        }
    }

    private func resyncHistory() {
        Analytics.track("Settings.AppleHealth.Resync.Tapped")
        Task { @MainActor in
            await healthKitSyncManager.forceResyncSleepHistory(in: modelContext)
        }
    }

    private func disableSync() {
        Analytics.track("Settings.AppleHealth.Disabled")
        sleepSettings.healthSyncEnabled = false
        healthKitSyncManager.refreshAuthorizationStatus()
    }

    private func openSystemSettings() {
        Analytics.track("Settings.AppleHealth.SystemSettings.Tapped")
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }
        UIApplication.shared.open(url)
    }
}
