import AppIntents

struct StopSleepModeIntent: AppIntent {
  static var title: LocalizedStringResource = "Stop Sleep Mode"
  static var description: IntentDescription = IntentDescription("Stops the active sleep mode profile.")
  static var openAppWhenRun: Bool = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    SharedData.setPendingExternalAction(.stopSleepMode)

    return .result(
      dialog: .init(stringLiteral: "Opening Twilight to stop sleep mode.")
    )
  }
}
