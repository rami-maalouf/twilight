import AppIntents

@available(iOS 18.0, *)
struct ToggleSleepModeIntent: AppIntent {
  static var title: LocalizedStringResource = "Toggle Sleep Mode"
  static var description: IntentDescription = IntentDescription("Starts or stops the configured sleep mode profile.")
  static var openAppWhenRun: Bool = true

  @Parameter(title: "Start Sleep Mode")
  var shouldStart: Bool

  init() {}

  init(shouldStart: Bool) {
    self.shouldStart = shouldStart
  }

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let action: SharedData.ExternalAction = shouldStart ? .startSleepMode : .stopSleepMode

    SharedData.setPendingExternalAction(action)

    return .result(
      dialog: .init(
        stringLiteral: shouldStart
          ? "Opening Twilight to start sleep mode."
          : "Opening Twilight to stop sleep mode."
      )
    )
  }
}
