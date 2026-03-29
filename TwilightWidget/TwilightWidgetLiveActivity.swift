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

    var countdownRange: ClosedRange<Date>? {
      let now = Date()
      guard goalEndTime > now else { return nil }
      return now...goalEndTime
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
      return "\(hours)h \(minutes)m"
    }

    func compactFormattedDuration(_ seconds: Double) -> String {
      let totalMinutes = max(0, Int(seconds) / 60)
      let hours = totalMinutes / 60
      let minutes = totalMinutes % 60

      if hours == 0 {
        return "\(minutes)m"
      }

      if minutes == 0 {
        return "\(hours)h"
      }

      return "\(hours)h\(minutes)m"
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

private struct DynamicIslandTitleRow: View {
  let accentColor: Color

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: "moon.fill")
        .foregroundColor(accentColor)
      Text("Rejuvenating...")
        .font(.subheadline)
        .fontWeight(.semibold)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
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

  private static let abbreviatedUnitLocale = Locale(identifier: "en_US")
  private static let elapsedDurationFormat = Date.ComponentsFormatStyle(
    style: .narrow,
    locale: abbreviatedUnitLocale,
    fields: [.hour, .minute]
  )

  var body: some View {
    Group {
      if #available(iOS 18.0, *) {
        Text(
          .dateRange(startingAt: state.adjustedStartTime),
          format: Self.elapsedDurationFormat
        )
      } else {
        Text(
          Date(timeIntervalSinceNow: state.getTimeIntervalSinceNow()),
          style: .timer
        )
      }
    }
    .font(font)
    .foregroundStyle(.primary)
    .monospacedDigit()
    .lineLimit(1)
    .minimumScaleFactor(0.75)
    .environment(\.locale, Self.abbreviatedUnitLocale)
  }
}

private struct CompactDynamicIslandTimerText: View {
  let state: TwilightWidgetAttributes.ContentState

  var body: some View {
    TimelineView(.periodic(from: state.adjustedStartTime, by: 60)) { timeline in
      Text(
        state.compactFormattedDuration(
          max(0, timeline.date.timeIntervalSince(state.adjustedStartTime))
        )
      )
      .font(.caption2.weight(.semibold))
      .foregroundStyle(.primary)
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .frame(width: 44, alignment: .trailing)
    }
  }
}

private struct LiveActivityRemainingText: View {
  let state: TwilightWidgetAttributes.ContentState
  let accentColor: Color
  var font: Font
  var secondaryFont: Font

  private static let abbreviatedUnitLocale = Locale(identifier: "en_US")
  private static let remainingDurationFormat = Duration.UnitsFormatStyle(
    allowedUnits: [.hours, .minutes],
    width: .narrow,
    maximumUnitCount: 2,
    zeroValueUnits: .hide,
    fractionalPart: .hide
  )

  var body: some View {
    if let countdownRange = state.countdownRange {
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Group {
          if #available(iOS 18.0, *) {
            Text(
              .durationOffset(to: state.goalEndTime),
              format: Self.remainingDurationFormat.locale(Self.abbreviatedUnitLocale)
            )
          } else {
            Text(
              timerInterval: countdownRange,
              pauseTime: nil,
              countsDown: true,
              showsHours: true
            )
          }
        }
        .font(font)
        .foregroundStyle(.primary)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .environment(\.locale, Self.abbreviatedUnitLocale)

        Text("left")
          .font(secondaryFont)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    } else {
      Text("Goal reached")
      .font(font)
      .foregroundStyle(accentColor)
      .frame(maxWidth: .infinity, alignment: .leading)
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
        .frame(maxWidth: .infinity, alignment: .leading)

        if !context.state.isBreakActive {
          LiveActivityProgressBar(
            state: context.state,
            accentColor: tealColor
          )

          LiveActivityRemainingText(
            state: context.state,
            accentColor: tealColor,
            font: .caption.weight(.semibold),
            secondaryFont: .caption
          )
          .frame(maxWidth: .infinity, alignment: .leading)
        } else {
          Text("Break is active")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.orange)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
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
              .frame(maxWidth: .infinity, alignment: .leading)

              if !context.state.isBreakActive {
                LiveActivityProgressBar(
                  state: context.state,
                  accentColor: tealColor,
                  compact: true
                )

                LiveActivityRemainingText(
                  state: context.state,
                  accentColor: tealColor,
                  font: .caption2.weight(.semibold),
                  secondaryFont: .caption2
                )
                .frame(maxWidth: .infinity, alignment: .leading)
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
            .frame(maxWidth: .infinity, alignment: .leading)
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
          CompactDynamicIslandTimerText(state: context.state)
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
