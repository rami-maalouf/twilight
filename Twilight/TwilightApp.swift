//
//  TwilightApp.swift
//  Twilight
//
//  Created by Ali Waseem on 2024-10-06.
//

import AppIntents
import BackgroundTasks
import SwiftData
import SwiftUI
import TelemetryDeck

private let container: ModelContainer = {
  do {
    return try ModelContainer(
      for: BlockedProfileSession.self,
      BlockedProfiles.self,
      HealthKitSleepTombstone.self
    )
  } catch {
    fatalError("Couldn't create ModelContainer: \(error)")
  }
}()

@main
struct TwilightApp: App {
  @Environment(\.scenePhase) private var scenePhase
  @StateObject private var requestAuthorizer = RequestAuthorizer()
  @StateObject private var donationManager = TipManager()
  @StateObject private var navigationManager = NavigationManager()
  @StateObject private var nfcWriter = NFCWriter()
  @StateObject private var ratingManager = RatingManager()
  @StateObject private var healthKitSyncManager = HealthKitSleepSyncManager.shared

  // Singletons for shared functionality
  @StateObject private var startegyManager = StrategyManager.shared
  @StateObject private var liveActivityManager = LiveActivityManager.shared
  @StateObject private var themeManager = ThemeManager.shared
  @StateObject private var sleepSettings = SleepSettings.shared

  init() {
    // Initialize TelemetryDeck
    #if !DEBUG
    let config = TelemetryDeck.Config(appID: "61CF9319-4B5B-4589-814F-79102A9E9163")
    TelemetryDeck.initialize(config: config)
    #endif

    TimersUtil.registerBackgroundTasks()

    // Schedule wind-down reminder notification on launch
    if !ProcessInfo.processInfo.arguments.contains("-automation-demo") {
      WindDownNotificationManager.shared.updateNotification()
    }

    let asyncDependency: @Sendable () async -> (ModelContainer) = {
      @MainActor in
      return container
    }
    AppDependencyManager.shared.add(
      key: "ModelContainer",
      dependency: asyncDependency
    )
  }

  var isSleeping: Bool {
    guard let activeProfileId = startegyManager.activeSession?.blockedProfile.id,
      let sleepProfileID = sleepSettings.sleepProfileId
    else { return false }
    return activeProfileId == sleepProfileID
  }

  var body: some Scene {
    WindowGroup {
      HomeView()
        .onAppear {
          handlePendingExternalAction()
        }
        .onOpenURL { url in
          handleUniversalLink(url)
        }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) {
          userActivity in
          guard let url = userActivity.webpageURL else {
            return
          }
          handleUniversalLink(url)

        }
        .environmentObject(requestAuthorizer)
        .environmentObject(donationManager)
        .environmentObject(startegyManager)
        .environmentObject(navigationManager)
        .environmentObject(nfcWriter)
        .environmentObject(ratingManager)
        .environmentObject(healthKitSyncManager)
        .environmentObject(liveActivityManager)
        .environmentObject(themeManager)
        .preferredColorScheme(themeManager.colorScheme)
        .grayscale(isSleeping ? 1.0 : 0.0)
    }
    .onChange(of: scenePhase) { _, newPhase in
      if newPhase == .active {
        handlePendingExternalAction()
      } else {
        startegyManager.stopTimer()
      }
    }
    .modelContainer(container)
  }

  private func handleUniversalLink(_ url: URL) {
    if handleSleepModeLink(url) {
      return
    }

    navigationManager.handleLink(url)

    // Check if this is a profile toggle link (glue code)
    if let profileId = navigationManager.profileId {
        // Validate that the NFC tag's profile ID matches the user's current sleep profile ID
        // This prevents outdated NFC tags from causing inconsistent app state
        guard let currentSleepProfileId = sleepSettings.sleepProfileId,
              profileId == currentSleepProfileId.uuidString else {
            print("NFC tag profile ID (\(profileId)) does not match current sleep profile ID (\(sleepSettings.sleepProfileId?.uuidString ?? "nil")). Ignoring.")
            #if !DEBUG
            TelemetryDeck.signal("NFC.Tag.RejectedOutdated")
            #endif
            startegyManager.errorMessage = "This NFC tag is outdated. Please update it by rewriting the tag in the app settings."
            navigationManager.profileId = nil
            return
        }

        startegyManager.toggleSessionFromDeeplink(
            profileId,
            url: url,
            context: container.mainContext
        )
        // Clear navigation ID so we don't re-trigger on view updates
        // forcing a "one-shot" action
        navigationManager.profileId = nil
    }
  }

  private func handleSleepModeLink(_ url: URL) -> Bool {
    let pathComponents =
      (url.host.map { [$0] } ?? [])
      + url.pathComponents.filter { $0 != "/" }
    guard pathComponents.count >= 2 else {
      return false
    }

    guard pathComponents[0] == "sleep" else {
      return false
    }

    switch pathComponents[1] {
    case "start":
      startSleepModeFromExternalTrigger(source: "deeplink")
      return true
    case "stop":
      stopSleepModeFromExternalTrigger(source: "deeplink")
      return true
    default:
      return false
    }
  }

  private func handlePendingExternalAction() {
    guard let action = SharedData.consumePendingExternalAction() else {
      return
    }

    switch action {
    case .startSleepMode:
      startSleepModeFromExternalTrigger(source: "intent")
    case .stopSleepMode:
      stopSleepModeFromExternalTrigger(source: "intent")
    }
  }

  private func trackExternalSleepModeEvent(
    _ event: String,
    action: String,
    source: String,
    reason: String? = nil
  ) {
    var parameters: [String: String] = [
      "action": action,
      "source": source
    ]

    if let reason {
      parameters["reason"] = reason
    }

    Analytics.track(event, with: parameters)
  }

  private func startSleepModeFromExternalTrigger(source: String) {
    guard let sleepProfileId = sleepSettings.sleepProfileId else {
      trackExternalSleepModeEvent(
        "SleepMode.ExternalAction.Failed",
        action: "start",
        source: source,
        reason: "missing_sleep_profile"
      )
      startegyManager.errorMessage =
        "Set up your sleep profile before using Sleep Mode controls."
      return
    }

    startegyManager.loadActiveSession(context: container.mainContext)

    if let activeSession = startegyManager.activeSession {
      if activeSession.blockedProfile.id == sleepProfileId {
        trackExternalSleepModeEvent(
          "SleepMode.ExternalAction.Failed",
          action: "start",
          source: source,
          reason: "sleep_mode_already_active"
        )
        startegyManager.errorMessage = "Sleep mode is already active."
      } else {
        trackExternalSleepModeEvent(
          "SleepMode.ExternalAction.Failed",
          action: "start",
          source: source,
          reason: "other_profile_active"
        )
        startegyManager.errorMessage =
          "\(activeSession.blockedProfile.name) is already active. Stop it before starting sleep mode."
      }
      return
    }

    trackExternalSleepModeEvent(
      "SleepMode.ExternalAction.Succeeded",
      action: "start",
      source: source
    )
    startegyManager.startSessionFromBackground(
      sleepProfileId,
      context: container.mainContext
    )
  }

  private func stopSleepModeFromExternalTrigger(source: String) {
    guard let sleepProfileId = sleepSettings.sleepProfileId else {
      trackExternalSleepModeEvent(
        "SleepMode.ExternalAction.Failed",
        action: "stop",
        source: source,
        reason: "missing_sleep_profile"
      )
      startegyManager.errorMessage =
        "Set up your sleep profile before using Sleep Mode controls."
      return
    }

    startegyManager.loadActiveSession(context: container.mainContext)

    guard let activeSession = startegyManager.activeSession else {
      trackExternalSleepModeEvent(
        "SleepMode.ExternalAction.Failed",
        action: "stop",
        source: source,
        reason: "sleep_mode_not_active"
      )
      startegyManager.errorMessage = "Sleep mode is not active."
      return
    }

    guard activeSession.blockedProfile.id == sleepProfileId else {
      trackExternalSleepModeEvent(
        "SleepMode.ExternalAction.Failed",
        action: "stop",
        source: source,
        reason: "different_profile_active"
      )
      startegyManager.errorMessage =
        "\(activeSession.blockedProfile.name) is active, not sleep mode."
      return
    }

    trackExternalSleepModeEvent(
      "SleepMode.ExternalAction.Succeeded",
      action: "stop",
      source: source
    )
    startegyManager.stopSessionFromBackground(
      sleepProfileId,
      context: container.mainContext
    )
  }
}
