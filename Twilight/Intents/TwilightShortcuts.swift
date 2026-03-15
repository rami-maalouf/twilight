import AppIntents

struct TwilightShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: StartSleepModeIntent(),
      phrases: [
        "Start sleep mode in \(.applicationName)",
        "Start sleep mode with \(.applicationName)"
      ],
      shortTitle: "Start Sleep Mode",
      systemImageName: "moon.fill"
    )
  }
}
