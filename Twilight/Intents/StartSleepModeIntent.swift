import AppIntents

struct StartSleepModeIntent: AppIntent {
  static var title: LocalizedStringResource = "Start Sleep Mode"
  static var description: IntentDescription = IntentDescription("Starts the configured sleep mode profile.")
  static var openAppWhenRun: Bool = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    SharedData.setPendingExternalAction(.startSleepMode)

    return .result(
      dialog: .init(stringLiteral: "Opening Twilight to start sleep mode.")
    )
  }
}
