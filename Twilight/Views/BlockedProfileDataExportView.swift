import SwiftData
import SwiftUI
import UniformTypeIdentifiers

private struct DataManagementAlert: Identifiable {
  enum Kind {
    case error
    case success
    case importConfirmation
  }

  let id = UUID()
  let kind: Kind
  let message: String
}

struct BlockedProfileDataExportView: View {
  @EnvironmentObject private var themeManager: ThemeManager
  @EnvironmentObject private var strategyManager: StrategyManager
  @EnvironmentObject private var healthKitSyncManager: HealthKitSleepSyncManager
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.modelContext) private var context

  @Query(sort: [
    SortDescriptor(\BlockedProfiles.order, order: .forward),
    SortDescriptor(\BlockedProfiles.createdAt, order: .reverse),
  ]) private
    var profiles: [BlockedProfiles]

  @State private var selectedProfileIDs: Set<UUID> = []
  @State private var sortDirection: DataExportSortDirection = .ascending
  @State private var timeZone: DataExportTimeZone = .utc
  @State private var exportFormat: DataExportFormat = .csv

  @State private var isImportPickerPresented = false

  @State private var isGenerating = false
  @State private var isPreparingBackup = false
  @State private var isImporting = false
  @State private var isDeletingProfile = false
  @State private var activeAlert: DataManagementAlert?
  @State private var pendingImportPayload: DataArchivePayload?
  @State private var profilePendingDeletion: BlockedProfiles?

  private var theme: AppTheme {
    ThemeManager.shared.currentTheme(for: colorScheme)
  }

  private var isBusy: Bool {
    isGenerating || isPreparingBackup || isImporting || isDeletingProfile
  }

  private var isSessionExportDisabled: Bool {
    isBusy || selectedProfileIDs.isEmpty
  }

  private var defaultSessionExportFilename: String {
    "twilight_sessions_\(Int(Date().timeIntervalSince1970))"
  }

  private var defaultBackupFilename: String {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "yyyyMMdd_HHmmss"
    return "twilight_backup_\(formatter.string(from: Date()))"
  }

  var body: some View {
    NavigationStack {
      Form {
        Section(
          header: Text("Backup & Restore"),
          footer: Text(
            "Full backups include your profiles, sleep sessions, pending scheduler state, and core sleep settings. A backup of your current data is created automatically before every import."
          )
        ) {
          Button {
            exportFullBackup()
          } label: {
            actionRow(
              title: "Export Full Backup",
              subtitle: "Save a lossless JSON backup of all critical app data.",
              systemImage: "archivebox.fill",
              isLoading: isPreparingBackup
            )
          }
          .disabled(isBusy)

          Button {
            isImportPickerPresented = true
          } label: {
            actionRow(
              title: "Import Backup",
              subtitle: "Preview the incoming data, then confirm before anything changes.",
              systemImage: "square.and.arrow.down.fill",
              isLoading: isImporting
            )
          }
          .disabled(isBusy)
        }

        Section(header: Text("Profiles")) {
          if profiles.isEmpty {
            Text("No profiles yet")
              .foregroundStyle(.secondary)
          } else {
            ForEach(profiles) { profile in
              let isSelected = selectedProfileIDs.contains(profile.id)
              HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                  .foregroundStyle(isSelected ? .green : .secondary)
                VStack(alignment: .leading, spacing: 4) {
                  Text(profile.name)

                  Text(trackedDaysLabel(for: profile))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                  Text(profile.id.uuidString)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                }

                Spacer()
              }
              .contentShape(Rectangle())
              .onTapGesture { toggleSelection(for: profile.id) }
              .accessibilityAddTraits(.isButton)
              .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                  profilePendingDeletion = profile
                } label: {
                  Label("Delete", systemImage: "trash")
                }
                .disabled(isBusy)
              }
            }
          }
        }

        Section(
          header: Text("Sorting"),
          footer: Text("Controls the order of sessions in the export based on their start time.")
        ) {
          Picker("Sort order", selection: $sortDirection) {
            Text("Ascending (oldest first)").tag(DataExportSortDirection.ascending)
            Text("Descending (newest first)").tag(DataExportSortDirection.descending)
          }
          .pickerStyle(.menu)
        }

        Section(
          header: Text("Date & Time"),
          footer: Text(
            "Choose how timestamps are exported. UTC is portable across tools. Local uses your device's time zone. All timestamps use ISO 8601."
          )
        ) {
          Picker("Time zone", selection: $timeZone) {
            Text("UTC").tag(DataExportTimeZone.utc)
            Text("Local").tag(DataExportTimeZone.local)
          }
          .pickerStyle(.menu)
        }

        Section(
          header: Text("Session Export Format"),
          footer: Text(
            "CSV is ideal for spreadsheets and data tools. Markdown is structured for AI agents and analysis and includes a summary, per-profile stats, and a detailed session log."
          )
        ) {
          Picker("Export format", selection: $exportFormat) {
            Text("CSV").tag(DataExportFormat.csv)
            Text("Markdown (AI-friendly)").tag(DataExportFormat.markdown)
          }
          .pickerStyle(.menu)
        }

        Group {
          ActionButton(
            title: exportFormat == .csv ? "Export Sessions as CSV" : "Export Sessions as Markdown",
            backgroundColor: themeManager.themeColor,
            isLoading: isGenerating,
            isDisabled: isSessionExportDisabled
          ) {
            generateAndExportSessions()
          }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
      }
      .scrollContentBackground(.hidden)
      .background(theme.backgroundGradient)
      .navigationTitle("Data Management")
      .navigationBarTitleDisplayMode(.inline)
      .fileImporter(
        isPresented: $isImportPickerPresented,
        allowedContentTypes: [.json],
        allowsMultipleSelection: false,
        onCompletion: prepareImport
      )
      .confirmationDialog(
        "Delete Profile",
        isPresented: Binding(
          get: { profilePendingDeletion != nil },
          set: { isPresented in
            if !isPresented {
              profilePendingDeletion = nil
            }
          }
        ),
        titleVisibility: .visible,
        presenting: profilePendingDeletion
      ) { profile in
        Button("Delete Profile", role: .destructive) {
          deleteProfile(profile)
        }

        Button("Cancel", role: .cancel) {
          profilePendingDeletion = nil
        }
      } message: { profile in
        Text(
          "Are you sure you want to delete \"\(profile.name)\"? This removes the profile and its tracked sessions from this device."
        )
      }
      .alert(item: $activeAlert) { alert in
        switch alert.kind {
        case .error:
          return Alert(
            title: Text("Data Error"),
            message: Text(alert.message),
            dismissButton: .default(Text("OK"))
          )
        case .success:
          return Alert(
            title: Text("Import Complete"),
            message: Text(alert.message),
            dismissButton: .default(Text("OK"))
          )
        case .importConfirmation:
          return Alert(
            title: Text("Import Backup"),
            message: Text(alert.message),
            primaryButton: .cancel {
              pendingImportPayload = nil
            },
            secondaryButton: .default(Text("Import")) {
              runPendingImport()
            }
          )
        }
      }
    }
  }

  @ViewBuilder
  private func actionRow(
    title: String,
    subtitle: String,
    systemImage: String,
    isLoading: Bool
  ) -> some View {
    HStack(spacing: 12) {
      Image(systemName: systemImage)
        .font(.title3)
        .foregroundStyle(themeManager.themeColor)
        .frame(width: 28)

      VStack(alignment: .leading, spacing: 4) {
        Text(title)
          .foregroundStyle(theme.textPrimary)

        Text(subtitle)
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      Spacer()

      if isLoading {
        ProgressView()
          .controlSize(.small)
      } else {
        Image(systemName: "chevron.right")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
  }

  private func toggleSelection(for id: UUID) {
    if selectedProfileIDs.contains(id) {
      selectedProfileIDs.remove(id)
    } else {
      selectedProfileIDs.insert(id)
    }
  }

  private func trackedDaysLabel(for profile: BlockedProfiles) -> String {
    let trackedDays = Set(
      profile.sessions
        .filter { $0.endTime != nil && $0.isValidSession }
        .map(\.sleepDate)
    ).count

    if trackedDays == 1 {
      return "1 tracked day"
    }

    return "\(trackedDays) tracked days"
  }

  private func deleteProfile(_ profile: BlockedProfiles) {
    let activeSession = BlockedProfileSession.mostRecentActiveSession(in: context)
    if profile.id == activeSession?.blockedProfile.id {
      activeAlert = DataManagementAlert(
        kind: .error,
        message:
          "You cannot delete a profile that is currently active. Please switch to a different profile first."
      )
      profilePendingDeletion = nil
      return
    }

    profilePendingDeletion = nil
    isDeletingProfile = true

    let deletions = profile.sessions.map {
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
        try BlockedProfiles.deleteProfile(profile, in: context)

        let remainingProfiles = try BlockedProfiles.fetchProfiles(in: context)
        try BlockedProfiles.reorderProfiles(remainingProfiles, in: context)

        selectedProfileIDs.remove(profile.id)
      } catch {
        activeAlert = DataManagementAlert(
          kind: .error,
          message: error.localizedDescription
        )
      }

      isDeletingProfile = false
    }
  }

  private func exportFullBackup() {
    isPreparingBackup = true

    Task { @MainActor in
      await Task.yield()

      do {
        let json = try DataArchiveManager.exportArchiveJSON(in: context)
        let url = try TemporaryExportFileManager.write(
          text: json,
          baseFilename: defaultBackupFilename,
          pathExtension: "json"
        )
        isPreparingBackup = false
        try ShareSheetPresenter.presentExportedFile(at: url)
      } catch {
        isPreparingBackup = false
        activeAlert = DataManagementAlert(
          kind: .error,
          message: error.localizedDescription
        )
      }
    }
  }

  private func generateAndExportSessions() {
    isGenerating = true

    Task { @MainActor in
      await Task.yield()

      do {
        switch exportFormat {
        case .csv:
          let csv = try DataExporter.exportSessionsCSV(
            forProfileIDs: Array(selectedProfileIDs),
            in: context,
            sortDirection: sortDirection,
            timeZone: timeZone
          )
          let url = try TemporaryExportFileManager.write(
            text: csv,
            baseFilename: defaultSessionExportFilename,
            pathExtension: "csv"
          )
          isGenerating = false
          try ShareSheetPresenter.presentExportedFile(at: url)
        case .markdown:
          let markdown = try DataExporter.exportSessionsMarkdown(
            forProfileIDs: Array(selectedProfileIDs),
            in: context,
            sortDirection: sortDirection,
            timeZone: timeZone
          )
          let url = try TemporaryExportFileManager.write(
            text: markdown,
            baseFilename: defaultSessionExportFilename,
            pathExtension: "md"
          )
          isGenerating = false
          try ShareSheetPresenter.presentExportedFile(at: url)
        }
      } catch {
        isGenerating = false
        activeAlert = DataManagementAlert(
          kind: .error,
          message: error.localizedDescription
        )
      }
    }
  }

  private func prepareImport(_ result: Result<[URL], Error>) {
    do {
      let urls = try result.get()
      guard let url = urls.first else { return }

      let didAccess = url.startAccessingSecurityScopedResource()
      defer {
        if didAccess {
          url.stopAccessingSecurityScopedResource()
        }
      }

      let data = try Data(contentsOf: url)
      let payload = try DataArchiveManager.decodeArchive(from: data)
      let preview = try DataArchiveManager.previewImport(of: payload, in: context)

      pendingImportPayload = payload
      activeAlert = DataManagementAlert(
        kind: .importConfirmation,
        message: preview.confirmationMessage
      )
    } catch {
      if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled {
        return
      }

      let message: String
      if let archiveError = error as? DataArchiveError {
        message = archiveError.localizedDescription
      } else if let cocoaError = error as? CocoaError, cocoaError.code == .fileReadNoSuchFile {
        message = DataArchiveError.unreadableFile.localizedDescription
      } else {
        message = error.localizedDescription
      }

      activeAlert = DataManagementAlert(
        kind: .error,
        message: message
      )
    }
  }

  private func runPendingImport() {
    guard let payload = pendingImportPayload else { return }
    pendingImportPayload = nil
    isImporting = true

    Task { @MainActor in
      do {
        let result = try DataArchiveManager.importArchive(payload, in: context)
        strategyManager.loadActiveSession(context: context)
        WindDownNotificationManager.shared.updateNotification()
        healthKitSyncManager.refreshAuthorizationStatus()

        if SleepSettings.shared.healthSyncEnabled {
          await healthKitSyncManager.syncPendingSleepSessions(in: context)
        }

        activeAlert = DataManagementAlert(
          kind: .success,
          message: successMessage(for: result)
        )
      } catch {
        activeAlert = DataManagementAlert(
          kind: .error,
          message: error.localizedDescription
        )
      }

      isImporting = false
    }
  }

  private func successMessage(for result: DataArchiveImportResult) -> String {
    let preview = result.preview
    let backupName = result.automaticBackupURL.lastPathComponent

    return [
      "Profiles imported: \(preview.newProfiles) new, \(preview.updatedProfiles) updated.",
      "Sessions imported: \(preview.newSessions) new, \(preview.updatedSessions) updated.",
      "Safety backup saved as \(backupName).",
    ].joined(separator: "\n")
  }
}

#Preview {
  BlockedProfileDataExportView()
    .modelContainer(for: [BlockedProfiles.self, BlockedProfileSession.self], inMemory: true)
    .environmentObject(ThemeManager.shared)
    .environmentObject(StrategyManager.shared)
    .environmentObject(HealthKitSleepSyncManager.shared)
}
