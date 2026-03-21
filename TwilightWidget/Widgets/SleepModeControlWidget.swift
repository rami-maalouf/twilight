import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct SleepModeControlWidget: ControlWidget {
  let kind: String = "SleepModeControlWidget"

  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: kind, provider: SleepModeControlValueProvider()) { isOn in
      ControlWidgetButton(action: ToggleSleepModeIntent(shouldStart: !isOn)) {
        controlLabel(isOn: isOn)
      }
    }
    .displayName("Twilight Sleep Mode")
    .description("Open Twilight and start or stop your sleep mode profile.")
  }

  @ViewBuilder
  private func controlLabel(isOn: Bool) -> some View {
    Label {
      Text(isOn ? "Wake Up" : "Start Sleep")
    } icon: {
      Image(systemName: isOn ? "sun.max.fill" : "moon.fill")
        .symbolRenderingMode(.hierarchical)
        .foregroundStyle(
          Color(
            red: isOn ? 1 : 0,
            green: isOn ? 191 / 255 : 212 / 255,
            blue: isOn ? 0 : 1
          )
        )
    }
    .controlWidgetStatus(isOn ? "On" : "Off")
    .controlWidgetActionHint("Open Twilight")
  }
}
