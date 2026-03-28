import ActivityKit
import SwiftUI
import WidgetKit

struct TwilightWidgetAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    var startTime: Date
    var isBreakActive: Bool = false
    var breakStartTime: Date?
    var breakEndTime: Date?
    var sleepGoalSeconds: Double = 28800  // default 8 h

    var adjustedStartTime: Date {
      startTime.addingTimeInterval(completedBreakDuration)
    }

    var goalEndTime: Date {
      adjustedStartTime.addingTimeInterval(max(sleepGoalSeconds, 1))
    }

    var progressDateRange: ClosedRange<Date> {
      adjustedStartTime...goalEndTime
    }

    func getTimeIntervalSinceNow() -> Double {
      adjustedStartTime.timeIntervalSince1970 - Date().timeIntervalSince1970
    }

    var elapsedSeconds: Double {
      max(0, -getTimeIntervalSinceNow())
    }

    var remainingSeconds: Double {
      max(0, goalEndTime.timeIntervalSinceNow)
    }

    var progressFraction: Double {
      guard sleepGoalSeconds > 0 else { return 0 }
      return min(elapsedSeconds / sleepGoalSeconds, 1.0)
    }

    var compactProgressLabel: String {
      "\(Int(progressFraction * 100))%"
    }

    func formattedDuration(_ seconds: Double) -> String {
      let totalMinutes = max(0, Int(seconds) / 60)
      let hours = totalMinutes / 60
      let minutes = totalMinutes % 60
      switch (hours, minutes) {
      case (0, let minuteCount):
        return "\(minuteCount)m"
      case (let hourCount, 0):
        return "\(hourCount)h"
      default:
        return "\(hours)h \(minutes)m"
      }
    }

    func formattedHourMinuteDuration(_ seconds: Double, condensed: Bool = false) -> String {
      let totalMinutes = max(0, Int(seconds) / 60)
      let hours = totalMinutes / 60
      let minutes = totalMinutes % 60
      let separator = condensed ? "" : " "
      return "\(hours)h\(separator)\(minutes)m"
    }

    var dynamicIslandElapsedLabel: String {
      formattedHourMinuteDuration(elapsedSeconds)
    }

    private var completedBreakDuration: TimeInterval {
      guard let breakStart = breakStartTime else {
        return 0
      }

      if let breakEnd = breakEndTime {
        // Break is complete, return the full duration
        return breakEnd.timeIntervalSince(breakStart)
      }

      // Break is not yet ended, don't count it
      return 0
    }
  }

  var name: String
  var message: String
}

private struct SleepProgressSummary: View {
  enum TimerDisplayStyle {
    case liveTimer
    case hoursAndMinutes
  }

  let state: TwilightWidgetAttributes.ContentState
  let accentColor: Color
  var compact: Bool = false
  var timerDisplayStyle: TimerDisplayStyle = .liveTimer

  private var accentGradient: LinearGradient {
    LinearGradient(
      colors: [
        accentColor.opacity(0.95),
        Color(red: 130 / 255, green: 237 / 255, blue: 1).opacity(0.95),
      ],
      startPoint: .leading,
      endPoint: .trailing
    )
  }

  @ViewBuilder
  private var timerText: some View {
    switch timerDisplayStyle {
    case .liveTimer:
      Text(
        Date(timeIntervalSinceNow: state.getTimeIntervalSinceNow()),
        style: .timer
      )
      .font(timerFont)
      .foregroundStyle(.primary)
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.75)
    case .hoursAndMinutes:
      Text(state.dynamicIslandElapsedLabel)
        .font(timerFont)
        .foregroundStyle(.primary)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
  }

  private var timerFont: Font {
    .system(
      size: compact ? 30 : 42,
      weight: .semibold,
      design: .rounded
    )
  }

  var body: some View {
    VStack(alignment: .leading, spacing: compact ? 8 : 10) {
      Text("Rejuvenating")
        .font(compact ? .caption2.weight(.medium) : .caption.weight(.medium))
        .foregroundStyle(.secondary)

      timerText

      ZStack {
        Capsule()
          .fill(Color.white.opacity(0.10))

        Capsule()
          .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)

        ProgressView(timerInterval: state.progressDateRange, countsDown: false) {
          SwiftUI.EmptyView()
        } currentValueLabel: {
          SwiftUI.EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(accentGradient)
        .scaleEffect(x: 1, y: compact ? 1.45 : 1.7, anchor: .center)
        .padding(.horizontal, 6)
        .padding(.vertical, compact ? 5 : 6)

        Capsule()
          .fill(Color.white.opacity(0.28))
          .frame(width: 3, height: compact ? 10 : 12)
          .frame(maxWidth: .infinity, alignment: .trailing)
          .padding(.trailing, 8)
      }
      .frame(height: compact ? 16 : 18)

      if state.remainingSeconds > 0 {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
          Text(
            timerInterval: Date.now...state.goalEndTime,
            pauseTime: nil,
            countsDown: true,
            showsHours: true
          )
          .font(compact ? .caption2.weight(.semibold) : .caption.weight(.semibold))
          .foregroundStyle(.primary)
          .monospacedDigit()

          Text("left")
            .font(compact ? .caption2 : .caption)
            .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: .infinity, alignment: .leading)
      } else {
        Text("Optimal sleep reached")
          .font(compact ? .caption2.weight(.semibold) : .caption.weight(.semibold))
          .foregroundStyle(accentColor)
      }
    }
  }
}

private struct DynamicIslandTitleRow: View {
  let accentColor: Color

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: "moon.fill")
        .foregroundColor(accentColor)
      Text("Twilight")
        .font(.subheadline)
        .fontWeight(.semibold)
    }
  }
}

private struct DynamicIslandBreakStatus: View {
  var compact: Bool = false

  var body: some View {
    HStack(spacing: compact ? 4 : 6) {
      Image(systemName: "cup.and.heat.waves.fill")
        .font(compact ? .body : .title3)
        .foregroundColor(.orange)
      Text("On a Break")
        .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
        .foregroundColor(.orange)
    }
  }
}

private struct LiveActivityProgressBar: View {
  let state: TwilightWidgetAttributes.ContentState
  let accentColor: Color
  var compact: Bool = false

  private var accentGradient: LinearGradient {
    LinearGradient(
      colors: [
        accentColor.opacity(0.95),
        Color(red: 130 / 255, green: 237 / 255, blue: 1).opacity(0.95),
      ],
      startPoint: .leading,
      endPoint: .trailing
    )
  }

  var body: some View {
    ZStack {
      Capsule()
        .fill(Color.white.opacity(0.10))

      Capsule()
        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)

      ProgressView(timerInterval: state.progressDateRange, countsDown: false) {
        SwiftUI.EmptyView()
      } currentValueLabel: {
        SwiftUI.EmptyView()
      }
      .progressViewStyle(.linear)
      .tint(accentGradient)
      .scaleEffect(x: 1, y: compact ? 1.05 : 1.25, anchor: .center)
      .padding(.horizontal, compact ? 5 : 6)
      .padding(.vertical, compact ? 4 : 5)
    }
    .frame(height: compact ? 12 : 14)
  }
}

private struct LiveActivityTimerText: View {
  let state: TwilightWidgetAttributes.ContentState
  var font: Font
  var condensed: Bool = false

  private func elapsedSeconds(at date: Date) -> Double {
    max(0, date.timeIntervalSince(state.adjustedStartTime))
  }

  var body: some View {
    TimelineView(.periodic(from: state.adjustedStartTime, by: 60)) { timeline in
      Text(
        state.formattedHourMinuteDuration(
          elapsedSeconds(at: timeline.date),
          condensed: condensed
        )
      )
      .font(font)
      .foregroundStyle(.primary)
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.75)
    }
  }
}

private struct LiveActivityElapsedSummaryText: View {
  let state: TwilightWidgetAttributes.ContentState
  var font: Font

  private func elapsedSeconds(at date: Date) -> Double {
    max(0, date.timeIntervalSince(state.adjustedStartTime))
  }

  var body: some View {
    TimelineView(.periodic(from: state.adjustedStartTime, by: 60)) { timeline in
      Text("\(state.formattedDuration(elapsedSeconds(at: timeline.date))) asleep")
        .font(font)
        .foregroundStyle(.primary)
    }
  }
}

struct TwilightWidgetLiveActivity: Widget {
  private let tealColor = Color(red: 0, green: 212 / 255, blue: 1)

  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TwilightWidgetAttributes.self) { context in
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .center, spacing: 12) {
          DynamicIslandTitleRow(accentColor: tealColor)

          Spacer(minLength: 12)

          if context.state.isBreakActive {
            DynamicIslandBreakStatus(compact: true)
          } else {
            LiveActivityTimerText(
              state: context.state,
              font: .system(size: 28, weight: .semibold, design: .rounded)
            )
          }
        }

        if !context.state.isBreakActive {
          LiveActivityProgressBar(
            state: context.state,
            accentColor: tealColor
          )

          HStack(alignment: .firstTextBaseline, spacing: 8) {
            LiveActivityElapsedSummaryText(
              state: context.state,
              font: .caption.weight(.semibold)
            )

            Spacer(minLength: 8)

            if context.state.remainingSeconds > 0 {
              HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(
                  timerInterval: Date.now...context.state.goalEndTime,
                  pauseTime: nil,
                  countsDown: true,
                  showsHours: true
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                Text("left")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
            } else {
              Text("Goal reached")
                .font(.caption.weight(.semibold))
                .foregroundStyle(tealColor)
            }
          }
        } else {
          Text("Break is active")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.orange)
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)

    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.center) {
          ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 6) {
              HStack(alignment: .center, spacing: 10) {
                DynamicIslandTitleRow(accentColor: tealColor)

                Spacer(minLength: 8)

                if context.state.isBreakActive {
                  DynamicIslandBreakStatus(compact: true)
                } else {
                  LiveActivityTimerText(
                    state: context.state,
                    font: .system(size: 22, weight: .semibold, design: .rounded)
                  )
                }
              }

              if !context.state.isBreakActive {
                LiveActivityProgressBar(
                  state: context.state,
                  accentColor: tealColor,
                  compact: true
                )

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                  LiveActivityElapsedSummaryText(
                    state: context.state,
                    font: .caption2.weight(.semibold)
                  )

                  Spacer(minLength: 8)

                  if context.state.remainingSeconds > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                      Text(
                        timerInterval: Date.now...context.state.goalEndTime,
                        pauseTime: nil,
                        countsDown: true,
                        showsHours: true
                      )
                      .font(.caption2.weight(.semibold))
                      .foregroundStyle(.primary)
                      .monospacedDigit()
                      .lineLimit(1)
                      .minimumScaleFactor(0.75)

                      Text("left")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                  } else {
                    Text("Goal reached")
                      .font(.caption2.weight(.semibold))
                      .foregroundStyle(tealColor)
                  }
                }
              }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
              DynamicIslandTitleRow(accentColor: tealColor)

              if context.state.isBreakActive {
                Spacer(minLength: 8)
                DynamicIslandBreakStatus(compact: true)
              } else {
                Spacer(minLength: 8)
                LiveActivityTimerText(
                  state: context.state,
                  font: .system(size: 18, weight: .semibold, design: .rounded)
                )
              }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
          }
        }
      } compactLeading: {
        // Compact leading state
        Image(systemName: "moon.fill")
          .foregroundColor(Color(red: 0, green: 212/255, blue: 1))
      } compactTrailing: {
        if context.state.isBreakActive {
          Image(systemName: "cup.and.heat.waves.fill")
            .foregroundStyle(.orange)
        } else {
          LiveActivityTimerText(
            state: context.state,
            font: .caption2.weight(.semibold),
            condensed: true
          )
        }
      } minimal: {
        // Minimal state
        Image(systemName: context.state.isBreakActive ? "cup.and.heat.waves.fill" : "moon.fill")
          .foregroundColor(context.state.isBreakActive ? .orange : Color(red: 0, green: 212/255, blue: 1))
      }
      .widgetURL(URL(string: "https://twilight.orbitlabs.studio"))
      .keylineTint(Color(red: 0, green: 212/255, blue: 1))
    }
  }
}

extension TwilightWidgetAttributes {
  fileprivate static var preview: TwilightWidgetAttributes {
    TwilightWidgetAttributes(
      name: "Focus Session",
      message: "Stay focused and avoid distractions")
  }
}

extension TwilightWidgetAttributes.ContentState {
  // ~30 min into an 8-hour sleep goal
  fileprivate static var shortTime: TwilightWidgetAttributes.ContentState {
    TwilightWidgetAttributes.ContentState(
      startTime: Date(timeInterval: -1800, since: Date.now),
      isBreakActive: false,
      breakStartTime: nil,
      breakEndTime: nil,
      sleepGoalSeconds: 28800
    )
  }

  // ~6 hours into an 8-hour sleep goal
  fileprivate static var longTime: TwilightWidgetAttributes.ContentState {
    TwilightWidgetAttributes.ContentState(
      startTime: Date(timeInterval: -6 * 3600, since: Date.now),
      isBreakActive: false,
      breakStartTime: nil,
      breakEndTime: nil,
      sleepGoalSeconds: 28800
    )
  }

  fileprivate static var breakActive: TwilightWidgetAttributes.ContentState {
    TwilightWidgetAttributes.ContentState(
      startTime: Date(timeInterval: -3 * 3600, since: Date.now),
      isBreakActive: true,
      breakStartTime: Date.now,
      breakEndTime: nil,
      sleepGoalSeconds: 28800
    )
  }
}

#Preview("Notification", as: .content, using: TwilightWidgetAttributes.preview) {
  TwilightWidgetLiveActivity()
} contentStates: {
  TwilightWidgetAttributes.ContentState.shortTime
  TwilightWidgetAttributes.ContentState.longTime
  TwilightWidgetAttributes.ContentState.breakActive
}
