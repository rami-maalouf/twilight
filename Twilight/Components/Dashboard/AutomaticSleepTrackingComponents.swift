import DeviceActivity
import SwiftUI

struct AutomaticSleepTrackingReportHost: View {
    let filter: DeviceActivityFilter
    let reloadID: UUID
    let onRefreshAttempt: () -> Void

    var body: some View {
        DeviceActivityReport(.overnightPhoneUsage, filter: filter)
            .frame(width: 1, height: 1)
            .clipped()
            .opacity(0.01)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .id(reloadID)
            .task(id: reloadID) {
                let delays: [UInt64] = [
                    350_000_000,
                    1_000_000_000,
                    2_000_000_000,
                ]

                for delay in delays {
                    try? await Task.sleep(nanoseconds: delay)
                    await MainActor.run {
                        onRefreshAttempt()
                    }
                }
            }
    }
}

struct AutomaticSleepEstimateCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let candidate: SleepInferenceCandidate
    let isBusy: Bool
    let onSave: () -> Void
    let onEdit: () -> Void
    let onDismiss: () -> Void

    private var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private var confidenceColor: Color {
        switch candidate.confidence {
        case .high:
            return theme.success
        case .medium:
            return theme.actionPrimary
        case .low:
            return theme.warning
        }
    }

    private var estimatedDurationText: String {
        SleepDataUtils.formatDuration(
            candidate.estimatedEnd.timeIntervalSince(candidate.estimatedStart)
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(confidenceColor.opacity(0.18))
                        .frame(width: 42, height: 42)

                    Image(systemName: "sparkles")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(confidenceColor)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Automatic sleep estimate")
                        .font(.headline)
                        .foregroundStyle(theme.textPrimary)

                    Text(candidate.sleepDate, format: .dateTime.weekday(.wide).month().day())
                        .font(.subheadline)
                        .foregroundStyle(theme.textSecondary)
                }

                Spacer()

                Text(candidate.confidence.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(confidenceColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(confidenceColor.opacity(0.14), in: Capsule())
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("We think you slept from")
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)

                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(candidate.estimatedStart, style: .time)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)

                    Image(systemName: "arrow.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(theme.textSecondary)

                    Text(candidate.estimatedEnd, style: .time)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                }

                Text("Estimated duration: \(estimatedDurationText)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(confidenceColor)
            }

            Text(candidate.summary)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button(action: onDismiss) {
                    Text("Dismiss")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(theme.actionSecondary.opacity(0.85))
                        .foregroundStyle(theme.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(isBusy)

                Button(action: onEdit) {
                    Text("Edit")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.white.opacity(colorScheme == .dark ? 0.08 : 0.22))
                        .foregroundStyle(theme.textPrimary)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(.white.opacity(colorScheme == .dark ? 0.12 : 0.18), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(isBusy)

                Button(action: onSave) {
                    Group {
                        if isBusy {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Text("Save")
                                .font(.subheadline.weight(.bold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(theme.actionPrimary)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(isBusy)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(theme.cardBackground.opacity(colorScheme == .dark ? 0.85 : 0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(.white.opacity(colorScheme == .dark ? 0.12 : 0.22), lineWidth: 1)
                )
        )
        .shadow(color: confidenceColor.opacity(colorScheme == .dark ? 0.22 : 0.08), radius: 24, x: 0, y: 12)
    }
}

struct SleepInferenceEditDraft: Identifiable {
    let candidate: SleepInferenceCandidate

    var id: String {
        candidate.id
    }
}

struct SleepInferenceReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let candidate: SleepInferenceCandidate
    let onSave: @MainActor (Date, Date) async throws -> Void

    @State private var sleepDate: Date
    @State private var wakeDate: Date
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(
        candidate: SleepInferenceCandidate,
        onSave: @escaping @MainActor (Date, Date) async throws -> Void
    ) {
        self.candidate = candidate
        self.onSave = onSave
        _sleepDate = State(initialValue: candidate.estimatedStart)
        _wakeDate = State(initialValue: candidate.estimatedEnd)
    }

    private var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    private var validationMessage: String? {
        guard wakeDate > sleepDate else {
            return "Wake time must be later than sleep time."
        }

        let duration = wakeDate.timeIntervalSince(sleepDate)
        guard duration >= BlockedProfileSession.minimumDuration else {
            return "Estimated sleep must be at least 5 minutes long."
        }

        return nil
    }

    private var durationText: String {
        SleepDataUtils.formatDuration(wakeDate.timeIntervalSince(sleepDate))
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
                        summaryCard
                        editorCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 104)
                }
            }
            .navigationTitle("Review Estimate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(theme.backgroundGradient, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                saveBar
            }
            .alert(
                "Couldn't Save Estimate",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { newValue in
                        if !newValue {
                            errorMessage = nil
                        }
                    }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "An unknown error occurred.")
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Estimated sleep")
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)

                Spacer()

                Text(durationText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.actionPrimary)
            }

            Text("Adjust the times before saving if Twilight got the estimate wrong.")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)

            Text(candidate.summary)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(panelBackground(glow: theme.actionPrimary))
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sleep window")
                .font(.headline)
                .foregroundStyle(theme.textPrimary)

            editorField(
                title: "Fell asleep",
                icon: "moon.fill",
                color: Color(hex: "#7B68EE"),
                selection: $sleepDate
            )

            editorField(
                title: "Woke up",
                icon: "sun.max.fill",
                color: Color(hex: "#FFB347"),
                selection: $wakeDate
            )

            if let validationMessage {
                Text(validationMessage)
                    .font(.caption)
                    .foregroundStyle(theme.warning)
            }
        }
        .padding(18)
        .background(panelBackground(glow: Color(hex: "#7B68EE")))
    }

    private func editorField(
        title: String,
        icon: String,
        color: Color,
        selection: Binding<Date>
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(color)

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
            }

            DatePicker(
                "",
                selection: selection,
                displayedComponents: [.date, .hourAndMinute]
            )
            .labelsHidden()
            .datePickerStyle(.compact)
            .tint(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.white.opacity(colorScheme == .dark ? 0.06 : 0.26))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(color.opacity(0.24), lineWidth: 1)
                    )
            )
        }
    }

    private var saveBar: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    Color.clear,
                    theme.cardBackground.opacity(colorScheme == .dark ? 0.92 : 0.98),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 12)

            Button {
                guard validationMessage == nil, !isSaving else { return }
                isSaving = true

                Task { @MainActor in
                    do {
                        try await onSave(sleepDate, wakeDate)
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                    }

                    isSaving = false
                }
            } label: {
                HStack(spacing: 10) {
                    if isSaving {
                        ProgressView()
                            .tint(.white)
                    }

                    Text("Save Estimate")
                    Image(systemName: "arrow.right")
                        .font(.subheadline.weight(.semibold))
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(validationMessage == nil ? theme.actionPrimary : theme.actionSecondary)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: theme.actionPrimary.opacity(0.3), radius: 16, x: 0, y: 8)
            }
            .disabled(validationMessage != nil || isSaving)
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
                    .stroke(.white.opacity(colorScheme == .dark ? 0.12 : 0.24), lineWidth: 1)
            )
            .shadow(color: glow.opacity(colorScheme == .dark ? 0.18 : 0.08), radius: 24, x: 0, y: 14)
    }
}
