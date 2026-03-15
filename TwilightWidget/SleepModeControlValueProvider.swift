import WidgetKit

struct SleepModeControlValueProvider: ControlValueProvider {
  let previewValue: Bool = false

  func currentValue() async throws -> Bool {
    SharedData.isSleepModeActive
  }
}
