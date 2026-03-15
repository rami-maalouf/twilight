import AppIntents

struct TwilightShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    return [
      AppShortcut(
        intent: StartSleepModeIntent(),
        phrases: [
          "Start sleep mode in \(.applicationName)",
          "Start sleep mode with \(.applicationName)"
        ],
        shortTitle: "Start Sleep Mode",
        systemImageName: "moon.fill"
      ),
      AppShortcut(
        intent: StopSleepModeIntent(),
        phrases: [
          "Stop sleep mode in \(.applicationName)",
          "Stop sleep mode with \(.applicationName)",
          "Wake up with \(.applicationName)",
          "Wake me up with \(.applicationName)"
        ],
        shortTitle: "Wake Up",
        systemImageName: "sun.max.fill"
      ),
    ]
  }
}
