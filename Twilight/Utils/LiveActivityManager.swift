import ActivityKit
import Foundation
import SwiftUI

class LiveActivityManager: ObservableObject {
  // Published property for live activity reference
  @Published var currentActivity: Activity<TwilightWidgetAttributes>?

  // Use AppStorage for persisting the activity ID across app launches
  @AppStorage("com.twilight.currentActivityId") private var storedActivityId: String = ""
  private var lastSentContentState: TwilightWidgetAttributes.ContentState?

  static let shared = LiveActivityManager()

  private init() {
    // Try to restore existing activity on initialization
    restoreExistingActivity()
  }

  private var isSupported: Bool {
    if #available(iOS 16.1, *) {
      return ActivityAuthorizationInfo().areActivitiesEnabled
    }
    return false
  }

  // Save activity ID using AppStorage
  private func saveActivityId(_ id: String) {
    storedActivityId = id
  }

  // Remove activity ID from AppStorage
  private func removeActivityId() {
    storedActivityId = ""
  }

  private func attachToActivity(_ activity: Activity<TwilightWidgetAttributes>) {
    currentActivity = activity
    saveActivityId(activity.id)
  }

  private func buildContentState(from session: BlockedProfileSession)
    -> TwilightWidgetAttributes.ContentState
  {
    TwilightWidgetAttributes.ContentState(
      startTime: session.startTime,
      isBreakActive: session.isBreakActive,
      breakStartTime: session.breakStartTime,
      breakEndTime: session.breakEndTime,
      sleepGoalSeconds: SleepSettings.shared.sleepGoalSeconds
    )
  }

  private func updateActivityIfNeeded(
    _ activity: Activity<TwilightWidgetAttributes>,
    with updatedState: TwilightWidgetAttributes.ContentState,
    reason: String
  ) {
    guard lastSentContentState != updatedState else {
      print("Skipped Live Activity update for \(reason); content unchanged")
      return
    }

    lastSentContentState = updatedState

    Task {
      await activity.update(using: updatedState)
      print("Updated Live Activity (\(reason)) with ID: \(activity.id)")
    }
  }

  // Restore existing activity from system if available
  @discardableResult
  private func restoreExistingActivity() -> Activity<TwilightWidgetAttributes>? {
    guard isSupported else { return nil }

    let activities = Activity<TwilightWidgetAttributes>.activities

    // Check if we have a saved activity ID
    if !storedActivityId.isEmpty {
      if let existingActivity = activities.first(where: {
        $0.id == storedActivityId
      }) {
        // Found the existing activity
        attachToActivity(existingActivity)
        print("Restored existing Live Activity with ID: \(existingActivity.id)")
        return existingActivity
      }
    }

    if let existingActivity = activities.first {
      attachToActivity(existingActivity)
      print("Recovered existing Live Activity with ID: \(existingActivity.id)")
      return existingActivity
    }

    if !storedActivityId.isEmpty {
      print("No existing activity found with saved ID, removing reference")
    }
    removeActivityId()
    currentActivity = nil
    lastSentContentState = nil
    return nil
  }

  private func currentOrRestoredActivity() -> Activity<TwilightWidgetAttributes>? {
    currentActivity ?? restoreExistingActivity()
  }

  func startSessionActivity(session: BlockedProfileSession) {
    // Check if Live Activities are supported
    guard isSupported else {
      print("Live Activities are not supported on this device")
      return
    }

    // Check if we already have an activity running
    if currentOrRestoredActivity() != nil {
      print("Live Activity is already running, will update instead")
      updateSessionActivity(session: session)
      return
    }

    if session.blockedProfile.enableLiveActivity == false {
      print("Activity is disabled for profile")
      return
    }

    // Create and start the activity
    let profileName = "Rejuvenating..."//session.blockedProfile.name
    let message = FocusMessages.getRandomMessage()
    let attributes = TwilightWidgetAttributes(name: profileName, message: message)
    let contentState = buildContentState(from: session)

    do {
      let activity = try Activity.request(
        attributes: attributes,
        contentState: contentState
      )
      attachToActivity(activity)
      lastSentContentState = contentState
      print("Started Live Activity with ID: \(activity.id) for profile: \(profileName)")
      return
    } catch {
      print("Error starting Live Activity: \(error.localizedDescription)")
      return
    }
  }

  func updateSessionActivity(session: BlockedProfileSession) {
    guard let activity = currentOrRestoredActivity() else {
      print("No Live Activity to update")
      return
    }

    let updatedState = buildContentState(from: session)
    updateActivityIfNeeded(activity, with: updatedState, reason: "session")
  }

  func updateBreakState(session: BlockedProfileSession) {
    guard let activity = currentOrRestoredActivity() else {
      print("No Live Activity to update for break state")
      return
    }

    let updatedState = buildContentState(from: session)
    updateActivityIfNeeded(activity, with: updatedState, reason: "break")
  }

  func endSessionActivity() {
    guard let activity = currentOrRestoredActivity() else {
      print("No Live Activity to end")
      removeActivityId()
      currentActivity = nil
      lastSentContentState = nil
      return
    }

    // End the activity
    let completedState = TwilightWidgetAttributes.ContentState(
      startTime: Date.now
    )

    Task {
      await activity.end(using: completedState, dismissalPolicy: .immediate)
      print("Ended Live Activity")
    }

    // Remove the stored activity ID when ending the activity
    removeActivityId()
    currentActivity = nil
    lastSentContentState = nil
  }
}
