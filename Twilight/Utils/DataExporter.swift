import Foundation
import SwiftData

enum DataExportSortDirection: Hashable {
  case ascending
  case descending
}

enum DataExportTimeZone: Hashable {
  case utc
  case local
}

enum DataExportFormat: Hashable {
  case csv
  case markdown
}

struct DataExporter {
  // MARK: - Markdown Export

  static func exportSessionsMarkdown(
    forProfileIDs profileIDs: [UUID],
    in context: ModelContext,
    sortDirection: DataExportSortDirection = .ascending,
    timeZone: DataExportTimeZone = .utc
  ) throws -> String {
    let dateFormatter = makeISO8601Formatter(timeZone: timeZone)
    let timeZoneLabel = timeZone == .utc ? "UTC" : TimeZone.current.identifier
    let sortLabel = sortDirection == .ascending ? "Ascending (oldest first)" : "Descending (newest first)"

    var sessions: [BlockedProfileSession] = []
    if !profileIDs.isEmpty {
      let order: SortOrder = (sortDirection == .ascending) ? .forward : .reverse
      let descriptor = FetchDescriptor<BlockedProfileSession>(
        predicate: #Predicate { session in
          profileIDs.contains(session.blockedProfile.id)
        },
        sortBy: [SortDescriptor(\.startTime, order: order)]
      )
      sessions = try context.fetch(descriptor)
    }

    let validSessions = sessions.filter { $0.endTime != nil }
    let totalDuration = validSessions.reduce(0.0) { $0 + $1.duration }
    let sessionsWithBreaks = validSessions.filter {
      $0.breakStartTime != nil && $0.breakEndTime != nil
    }

    // Group sessions by profile
    var sessionsByProfile: [(name: String, sessions: [BlockedProfileSession])] = []
    var seenIDs: [UUID: Int] = [:]
    for session in sessions {
      let pid = session.blockedProfile.id
      if let idx = seenIDs[pid] {
        sessionsByProfile[idx].sessions.append(session)
      } else {
        seenIDs[pid] = sessionsByProfile.count
        sessionsByProfile.append((name: session.blockedProfile.name, sessions: [session]))
      }
    }

    var lines: [String] = []

    // ── Document Header ──────────────────────────────────────────────────────
    lines += [
      "# Twilight Sleep Tracker — Data Export",
      "",
      "> This document contains structured sleep session data exported from the Twilight app.",
      "> It is formatted for use by AI agents and automated analysis tools.",
      "",
      "## Export Metadata",
      "",
      "| Field | Value |",
      "|-------|-------|",
      "| Generated At | \(dateFormatter.string(from: Date())) |",
      "| Timezone | \(timeZoneLabel) |",
      "| Sort Order | \(sortLabel) |",
      "| Profiles Included | \(sessionsByProfile.count) |",
      "| Total Sessions | \(sessions.count) |",
      "| Completed Sessions | \(validSessions.count) |",
      "| Sessions with Breaks | \(sessionsWithBreaks.count) |",
      "| Total Sleep Time | \(formatDuration(totalDuration)) |",
      "",
    ]

    // ── Aggregate Summary ────────────────────────────────────────────────────
    lines += [
      "## Aggregate Summary",
      "",
    ]

    if validSessions.isEmpty {
      lines += ["_No completed sessions in this export._", ""]
    } else {
      let durations = validSessions.map { $0.duration }
      let avgDuration = totalDuration / Double(validSessions.count)
      let maxDuration = durations.max() ?? 0
      let minDuration = durations.min() ?? 0
      let earliest = validSessions.compactMap { $0.startTime as Date? }.min()
      let latest = validSessions.compactMap { $0.endTime }.max()

      lines += [
        "| Metric | Value |",
        "|--------|-------|",
        "| Average Session Duration | \(formatDuration(avgDuration)) |",
        "| Longest Session | \(formatDuration(maxDuration)) |",
        "| Shortest Session | \(formatDuration(minDuration)) |",
        "| Earliest Start | \(earliest.map { dateFormatter.string(from: $0) } ?? "—") |",
        "| Latest End | \(latest.map { dateFormatter.string(from: $0) } ?? "—") |",
        "",
      ]
    }

    // ── Per-Profile Breakdown ────────────────────────────────────────────────
    lines += [
      "## Profiles",
      "",
    ]

    for group in sessionsByProfile {
      let completed = group.sessions.filter { $0.endTime != nil }
      let profileTotal = completed.reduce(0.0) { $0 + $1.duration }
      let avgSession = completed.isEmpty ? 0 : profileTotal / Double(completed.count)

      lines += [
        "### \(group.name)",
        "",
        "| Metric | Value |",
        "|--------|-------|",
        "| Total Sessions | \(group.sessions.count) |",
        "| Completed Sessions | \(completed.count) |",
        "| Total Sleep Time | \(formatDuration(profileTotal)) |",
        "| Average Duration | \(formatDuration(avgSession)) |",
        "",
      ]
    }

    // ── Detailed Session Log ─────────────────────────────────────────────────
    lines += [
      "## Session Log",
      "",
      "Each session represents a single blocking/sleep period.",
      "",
    ]

    if sessions.isEmpty {
      lines += ["_No sessions to display._", ""]
    } else {
      for (index, session) in sessions.enumerated() {
        let status = session.endTime == nil ? "🔴 In Progress" : "✅ Completed"
        let duration = session.endTime != nil ? formatDuration(session.duration) : "—"
        let endStr = session.endTime.map { dateFormatter.string(from: $0) } ?? "—"
        let breakStartStr = session.breakStartTime.map { dateFormatter.string(from: $0) } ?? "—"
        let breakEndStr = session.breakEndTime.map { dateFormatter.string(from: $0) } ?? "—"
        let breakDuration: String = {
          guard let bs = session.breakStartTime, let be = session.breakEndTime else { return "—" }
          return formatDuration(be.timeIntervalSince(bs))
        }()

        lines += [
          "### Session \(index + 1) — \(session.blockedProfile.name)",
          "",
          "| Field | Value |",
          "|-------|-------|",
          "| Status | \(status) |",
          "| Session ID | `\(session.id)` |",
          "| Profile | \(session.blockedProfile.name) |",
          "| Start Time | \(dateFormatter.string(from: session.startTime)) |",
          "| End Time | \(endStr) |",
          "| Duration | \(duration) |",
          "| Break Start | \(breakStartStr) |",
          "| Break End | \(breakEndStr) |",
          "| Break Duration | \(breakDuration) |",
          "",
        ]
      }
    }

    // ── Footer ───────────────────────────────────────────────────────────────
    lines += [
      "---",
      "",
      "_Exported by Twilight · All timestamps are in \(timeZoneLabel) · ISO 8601 format_",
    ]

    return lines.joined(separator: "\n")
  }

  // MARK: - CSV Export

  static func exportSessionsCSV(
    forProfileIDs profileIDs: [UUID],
    in context: ModelContext,
    sortDirection: DataExportSortDirection = .ascending,
    timeZone: DataExportTimeZone = .utc
  ) throws -> String {
    var lines: [String] = [
      "session_id,profile_name,start_time,end_time,break_start_time,break_end_time"
    ]

    if profileIDs.isEmpty {
      return lines.joined(separator: "\n")
    }

    let order: SortOrder = (sortDirection == .ascending) ? .forward : .reverse
    let descriptor = FetchDescriptor<BlockedProfileSession>(
      predicate: #Predicate { session in
        profileIDs.contains(session.blockedProfile.id)
      },
      sortBy: [SortDescriptor(\.startTime, order: order)]
    )

    let sessions = try context.fetch(descriptor)

    let dateFormatter = makeISO8601Formatter(timeZone: timeZone)
    lines.reserveCapacity(sessions.count + 1)
    for session in sessions {
      let id = session.id
      let profileName = session.blockedProfile.name
      let start = dateFormatter.string(from: session.startTime)
      let end = session.endTime.map { dateFormatter.string(from: $0) } ?? ""
      let breakStart = session.breakStartTime.map { dateFormatter.string(from: $0) } ?? ""
      let breakEnd = session.breakEndTime.map { dateFormatter.string(from: $0) } ?? ""

      let row = [id, profileName, start, end, breakStart, breakEnd]
        .map { escapeCSVField($0) }
        .joined(separator: ",")
      lines.append(row)
    }

    return lines.joined(separator: "\n")
  }

  private static func escapeCSVField(_ field: String) -> String {
    if field.contains(",") || field.contains("\"") || field.contains("\n") {
      let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
      return "\"\(escaped)\""
    }
    return field
  }

  private static func makeISO8601Formatter(timeZone: DataExportTimeZone) -> ISO8601DateFormatter {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    switch timeZone {
    case .utc:
      formatter.timeZone = TimeZone(secondsFromGMT: 0)
    case .local:
      formatter.timeZone = .current
    }
    return formatter
  }

  private static func formatDuration(_ seconds: TimeInterval) -> String {
    guard seconds > 0 else { return "0m" }
    let totalMinutes = Int(seconds / 60)
    let hours = totalMinutes / 60
    let minutes = totalMinutes % 60
    if hours > 0 {
      return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
    }
    return "\(minutes)m"
  }
}
