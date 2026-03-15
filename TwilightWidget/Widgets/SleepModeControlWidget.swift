import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct SleepModeControlWidget: ControlWidget {
  let kind: String = "SleepModeControlWidget"

  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: kind) {
      ControlWidgetButton(action: OpenSleepModeControlIntent()) {
        Label("Sleep Mode", systemImage: "moon.fill")
      }
    }
    .displayName("Sleep Mode")
    .description("Start your sleep mode profile.")
  }
}
