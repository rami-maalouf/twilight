import SwiftData
import SwiftUI

struct BlockedProfileDataExportView: View {
  @EnvironmentObject var themeManager: ThemeManager
  @Environment(\.colorScheme) private var colorScheme

  var theme: AppTheme {
      ThemeManager.shared.currentTheme(for: colorScheme)
  }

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

  @State private var isCSVExportPresented: Bool = false
  @State private var isMarkdownExportPresented: Bool = false
  @State private var csvDocument: CSVDocument = .init(text: "")
  @State private var markdownDocument: MarkdownDocument = .init(text: "")
  @State private var isGenerating: Bool = false
  @State private var errorMessage: String? = nil

  private var isExportDisabled: Bool {
    isGenerating || selectedProfileIDs.isEmpty
  }

  private var defaultFilename: String {
    let timestamp = Int(Date().timeIntervalSince1970)
    return "twilight_sessions_\(timestamp)"
  }

  var body: some View {
    NavigationStack {
      Form {
        Section(header: Text("Profiles")) {
          if profiles.isEmpty {
            Text("No profiles yet")
              .foregroundStyle(.secondary)
          } else {
            ForEach(profiles) { profile in
              let isSelected = selectedProfileIDs.contains(profile.id)
              HStack {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                  .foregroundStyle(isSelected ? .green : .secondary)
                Text(profile.name)
                Spacer()
              }
              .contentShape(Rectangle())
              .onTapGesture { toggleSelection(for: profile.id) }
              .accessibilityAddTraits(.isButton)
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
          header: Text("Format"),
          footer: Text(
            "CSV is ideal for spreadsheets and data tools. Markdown is structured for AI agents and analysis — it includes a summary, per-profile stats, and a detailed session log."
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
            title: exportFormat == .csv ? "Export as CSV" : "Export as Markdown",
            backgroundColor: themeManager.themeColor,
            isLoading: isGenerating,
            isDisabled: isExportDisabled
          ) {
            generateAndExport()
          }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
      }
      .scrollContentBackground(.hidden)
      .background(theme.backgroundGradient)
      .navigationTitle("Export Data")
      .navigationBarTitleDisplayMode(.inline)
      .fileExporter(
        isPresented: $isCSVExportPresented,
        document: csvDocument,
        contentType: .commaSeparatedText,
        defaultFilename: defaultFilename,
        onCompletion: { result in
          if case .failure(let error) = result {
            errorMessage = error.localizedDescription
          }
        }
      )
      .fileExporter(
        isPresented: $isMarkdownExportPresented,
        document: markdownDocument,
        contentType: .init(filenameExtension: "md") ?? .plainText,
        defaultFilename: defaultFilename,
        onCompletion: { result in
          if case .failure(let error) = result {
            errorMessage = error.localizedDescription
          }
        }
      )
      .alert(
        "Export Error",
        isPresented: Binding(
          get: { errorMessage != nil },
          set: { if !$0 { errorMessage = nil } }
        )
      ) {
        Button("OK", role: .cancel) { errorMessage = nil }
      } message: {
        Text(errorMessage ?? "Unknown error")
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

  private func generateAndExport() {
    isGenerating = true
    do {
      switch exportFormat {
      case .csv:
        let csv = try DataExporter.exportSessionsCSV(
          forProfileIDs: Array(selectedProfileIDs),
          in: context,
          sortDirection: sortDirection,
          timeZone: timeZone
        )
        csvDocument = CSVDocument(text: csv)
        isCSVExportPresented = true
      case .markdown:
        let markdown = try DataExporter.exportSessionsMarkdown(
          forProfileIDs: Array(selectedProfileIDs),
          in: context,
          sortDirection: sortDirection,
          timeZone: timeZone
        )
        markdownDocument = MarkdownDocument(text: markdown)
        isMarkdownExportPresented = true
      }
    } catch {
      errorMessage = error.localizedDescription
    }
    isGenerating = false
  }
}

#Preview {
  BlockedProfileDataExportView()
    .modelContainer(for: [BlockedProfiles.self, BlockedProfileSession.self], inMemory: true)
}
