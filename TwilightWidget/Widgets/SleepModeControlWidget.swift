import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct SleepModeControlWidget: ControlWidget {
  let kind: String = "SleepModeControlWidget"

  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: kind) {
      ControlWidgetButton(action: StartSleepModeIntent()) {
        Label {
          Text("Start Sleep")
        } icon: {
          Image(systemName: "moon.fill")
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(Color(red: 0, green: 212 / 255, blue: 1))
        }
          .controlWidgetActionHint("Start sleep mode")
      }
    }
    .displayName("Sleep Mode")
    .description("Start your sleep mode profile.")
  }
}
