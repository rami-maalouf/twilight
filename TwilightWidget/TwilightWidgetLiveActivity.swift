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

    func getTimeIntervalSinceNow() -> Double {
      // Calculate the break duration to subtract from elapsed time
      let breakDuration = calculateBreakDuration()

      // Calculate elapsed time minus break duration
      let adjustedStartTime = startTime.addingTimeInterval(breakDuration)

      return adjustedStartTime.timeIntervalSince1970
        - Date().timeIntervalSince1970
    }

    var elapsedSeconds: Double {
      max(0, -getTimeIntervalSinceNow())
    }

    var progressFraction: Double {
      guard sleepGoalSeconds > 0 else { return 0 }
      return min(elapsedSeconds / sleepGoalSeconds, 1.0)
    }

    func formattedDuration(_ seconds: Double) -> String {
      let totalMinutes = Int(seconds) / 60
      let hours = totalMinutes / 60
      let minutes = totalMinutes % 60
      if minutes == 0 { return "\(hours)h" }
      return "\(hours)h \(minutes)m"
    }

    private func calculateBreakDuration() -> TimeInterval {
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

struct TwilightWidgetLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TwilightWidgetAttributes.self) { context in
      // Lock screen/banner UI
      let tealColor = Color(red: 0, green: 212/255, blue: 1)

      VStack(alignment: .leading, spacing: 8) {
        // Row 1: app label + timer (or break badge)
        HStack(alignment: .center) {
          HStack(spacing: 4) {
            Text("Twilight")
              .font(.headline)
              .fontWeight(.bold)
              .foregroundColor(.primary)
            Image(systemName: "moon.fill")
              .foregroundColor(tealColor)
          }

          Spacer()

          if context.state.isBreakActive {
            HStack(spacing: 6) {
              Image(systemName: "cup.and.heat.waves.fill")
                .foregroundColor(.orange)
              Text("On a Break")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundColor(.orange)
            }
          } else {
            Text(
              Date(timeIntervalSinceNow: context.state.getTimeIntervalSinceNow()),
              style: .timer
            )
            .font(.title2)
            .fontWeight(.semibold)
            .foregroundColor(.primary)
            .monospacedDigit()
          }
        }

        if !context.state.isBreakActive {
          // Row 2: progress bar
          ProgressView(value: context.state.progressFraction)
            .progressViewStyle(.linear)
            .tint(tealColor)

          // Row 3: elapsed / goal labels
          HStack {
            Text(context.state.formattedDuration(context.state.elapsedSeconds))
              .font(.caption)
              .foregroundColor(.secondary)
            Spacer()
            Text("/ \(context.state.formattedDuration(context.state.sleepGoalSeconds)) goal")
              .font(.caption)
              .foregroundColor(.secondary)
          }
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)

    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.center) {
          let tealColor = Color(red: 0, green: 212/255, blue: 1)

          VStack(spacing: 6) {
            HStack(spacing: 6) {
              Image(systemName: "moon.fill")
                .foregroundColor(tealColor)
              Text(context.attributes.name)
                .font(.headline)
                .fontWeight(.medium)
            }

            if context.state.isBreakActive {
              VStack(spacing: 2) {
                Image(systemName: "cup.and.heat.waves.fill")
                  .font(.title2)
                  .foregroundColor(.orange)
                Text("On a Break")
                  .font(.subheadline)
                  .fontWeight(.semibold)
                  .foregroundColor(.orange)
              }
            } else {
              Text(
                Date(
                  timeIntervalSinceNow: context.state.getTimeIntervalSinceNow()
                ),
                style: .timer
              )
              .font(.title2)
              .fontWeight(.semibold)
              .monospacedDigit()
              .multilineTextAlignment(.center)

              ProgressView(value: context.state.progressFraction)
                .progressViewStyle(.linear)
                .tint(tealColor)
                .frame(maxWidth: .infinity)

              Text(
                "\(context.state.formattedDuration(context.state.elapsedSeconds)) / \(context.state.formattedDuration(context.state.sleepGoalSeconds)) goal"
              )
              .font(.caption2)
              .foregroundStyle(.secondary)
            }
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 4)
        }
      } compactLeading: {
        // Compact leading state
        Image(systemName: "moon.fill")
          .foregroundColor(Color(red: 0, green: 212/255, blue: 1))
      } compactTrailing: {
        // Compact trailing state
        Text("😴")
      } minimal: {
        // Minimal state
        Image(systemName: "moon.fill")
          .foregroundColor(Color(red: 0, green: 212/255, blue: 1))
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
