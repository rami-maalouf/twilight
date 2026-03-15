import AppIntents

struct OpenSleepModeControlIntent: AppIntent {
  private static let sleepModeURL = URL(
    string: "twilight://sleep/start"
  )!

  static var title: LocalizedStringResource = "Open Sleep Mode"

  func perform() async throws -> some IntentResult & OpensIntent {
    .result(
      opensIntent: OpenURLIntent(OpenSleepModeControlIntent.sleepModeURL)
    )
  }
}
