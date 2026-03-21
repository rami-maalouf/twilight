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

  @State private var sortDirection: DataExportSortDirection = .ascending
  @State private var timeZone: DataExportTimeZone = .utc
  @State private var exportFormat: DataExportFormat = .csv

  @State private var isImportPickerPresented = false

  @State private var isGenerating = false
  @State private var isPreparingBackup = false
  @State private var isImporting = false
  @State private var activeAlert: DataManagementAlert?
  @State private var pendingImportPayload: DataArchivePayload?

  private var theme: AppTheme {
    ThemeManager.shared.currentTheme(for: colorScheme)
  }

  private var isBusy: Bool {
    isGenerating || isPreparingBackup || isImporting
  }

  private var isSessionExportDisabled: Bool {
    isBusy || exportProfileIDs.isEmpty
  }

  private var exportProfileIDs: [UUID] {
    profiles.map(\.id)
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

  private func track(_ event: String, extra: [String: String] = [:]) {
    Analytics.track(
      event,
      with: [
        "profileCount": "\(profiles.count)",
        "sortDirection": sortDirectionAnalyticsValue,
        "timeZone": timeZoneAnalyticsValue,
        "format": exportFormatAnalyticsValue,
      ].merging(extra) { _, newValue in
        newValue
      }
    )
  }

  private var sortDirectionAnalyticsValue: String {
    sortDirection == .ascending ? "ascending" : "descending"
  }

  private var timeZoneAnalyticsValue: String {
    timeZone == .utc ? "utc" : "local"
  }

  private var exportFormatAnalyticsValue: String {
    exportFormat == .csv ? "csv" : "markdown"
  }

  private var sessionExportTitle: String {
    exportFormat == .csv ? "Export Sessions as CSV" : "Export Sessions as Markdown"
  }

  @ViewBuilder
  private var backupRestoreSection: some View {
    Section(
      header: Text("Backup & Restore"),
      footer: Text(
        "Full backups include your profiles, sleep sessions, pending scheduler state, and core sleep settings. A backup of your current data is created automatically before every import."
      )
    ) {
      Button {
        track("Settings.DataManagement.BackupExport.Tapped")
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
        track("Settings.DataManagement.ImportPicker.Opened")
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
  }

  @ViewBuilder
  private var sortingSection: some View {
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
  }

  @ViewBuilder
  private var timeZoneSection: some View {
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
  }

  @ViewBuilder
  private var formatSection: some View {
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
  }

  @ViewBuilder
  private var sessionExportSection: some View {
    Group {
      ActionButton(
        title: sessionExportTitle,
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

  private func alert(for alert: DataManagementAlert) -> Alert {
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

  private var formContent: some View {
    Form {
      backupRestoreSection
      sortingSection
      timeZoneSection
      formatSection
      sessionExportSection
    }
  }

  private var screenContent: some View {
    formContent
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
      .alert(item: $activeAlert, content: alert(for:))
      .onAppear(perform: handleAppear)
      .onChange(of: sortDirection) { _, newValue in
        handleSortDirectionChanged(newValue)
      }
      .onChange(of: timeZone) { _, newValue in
        handleTimeZoneChanged(newValue)
      }
      .onChange(of: exportFormat) { _, newValue in
        handleExportFormatChanged(newValue)
      }
  }

  var body: some View {
    NavigationStack {
      screenContent
    }
  }

  private func handleAppear() {
    track("Settings.DataManagement.Viewed")
  }

  private func handleSortDirectionChanged(_ newValue: DataExportSortDirection) {
    Analytics.track(
      "Settings.DataManagement.SortDirection.Changed",
      with: ["sortDirection": newValue == .ascending ? "ascending" : "descending"]
    )
  }

  private func handleTimeZoneChanged(_ newValue: DataExportTimeZone) {
    Analytics.track(
      "Settings.DataManagement.TimeZone.Changed",
      with: ["timeZone": newValue == .utc ? "utc" : "local"]
    )
  }

  private func handleExportFormatChanged(_ newValue: DataExportFormat) {
    Analytics.track(
      "Settings.DataManagement.ExportFormat.Changed",
      with: ["format": newValue == .csv ? "csv" : "markdown"]
    )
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
        track("Settings.DataManagement.BackupExport.Succeeded")
      } catch {
        isPreparingBackup = false
        track("Settings.DataManagement.BackupExport.Failed")
        activeAlert = DataManagementAlert(
          kind: .error,
          message: error.localizedDescription
        )
      }
    }
  }

  private func generateAndExportSessions() {
    track("Settings.DataManagement.SessionExport.Tapped")
    isGenerating = true

    Task { @MainActor in
      await Task.yield()

      do {
        switch exportFormat {
        case .csv:
          let csv = try DataExporter.exportSessionsCSV(
            forProfileIDs: exportProfileIDs,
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
          track("Settings.DataManagement.SessionExport.Succeeded")
        case .markdown:
          let markdown = try DataExporter.exportSessionsMarkdown(
            forProfileIDs: exportProfileIDs,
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
          track("Settings.DataManagement.SessionExport.Succeeded")
        }
      } catch {
        isGenerating = false
        track("Settings.DataManagement.SessionExport.Failed")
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
      track("Settings.DataManagement.Import.Prepared")
      activeAlert = DataManagementAlert(
        kind: .importConfirmation,
        message: preview.confirmationMessage
      )
    } catch {
      if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled {
        track("Settings.DataManagement.ImportPicker.Cancelled")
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
      track("Settings.DataManagement.Import.PreparedFailed")
    }
  }

  private func runPendingImport() {
    guard let payload = pendingImportPayload else { return }
    pendingImportPayload = nil
    isImporting = true
    track("Settings.DataManagement.Import.Confirmed")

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
        track("Settings.DataManagement.Import.Succeeded")
      } catch {
        activeAlert = DataManagementAlert(
          kind: .error,
          message: error.localizedDescription
        )
        track("Settings.DataManagement.Import.Failed")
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
