import FamilyControls
import SwiftData
import SwiftUI

struct HomeView: View {
  @Environment(\.modelContext) private var context
  @Environment(\.scenePhase) private var scenePhase
  @EnvironmentObject var requestAuthorizer: RequestAuthorizer
  @EnvironmentObject var strategyManager: StrategyManager
  @EnvironmentObject var themeManager: ThemeManager
  @EnvironmentObject var healthKitSyncManager: HealthKitSleepSyncManager
  @Query private var profiles: [BlockedProfiles]

  @ObservedObject var sleepSettings = SleepSettings.shared

  @State private var selectedTab: AppTab = .home
  @State private var showErrorAlert = false
  @State private var currentErrorMessage: String?
  @State private var showExitDemoConfirmation = false
  @State private var isExitingDemo = false
  @State private var demoExitErrorMessage: String?
  @State private var didBootstrapAutomationDemo = false

  enum AppTab: String, Hashable {
      case home
      case metrics
      case logs
      case settings
  }

  var sleepProfile: BlockedProfiles? {
      guard let sleepProfileID = sleepSettings.sleepProfileId else { return nil }
      return profiles.first(where: { $0.id == sleepProfileID })
  }

  private var isDemoSleepProfile: Bool {
      DemoSleepDataManager.isCurrentProfileDemo(sleepProfile?.id ?? sleepSettings.sleepProfileId)
  }

  private var showsDemoExitControl: Bool {
      false
  }

  private func track(_ event: String, extra: [String: String] = [:]) {
      Analytics.track(
          event,
          with: [
              "isOnboarded": Analytics.boolString(sleepSettings.isOnboarded)
          ].merging(extra) { _, newValue in
              newValue
          }
      )
  }

  var body: some View {
      Group {
          if !sleepSettings.isOnboarded {
              SleepOnboardingView()
          } else {
              TabView(selection: $selectedTab) {
                  SleepDashboardView()
                      .tag(AppTab.home)
                      .tabItem {
                          Label("Home", systemImage: "house.fill")
                      }

                  if let profile = sleepProfile {
                      SleepMetricsView(profile: profile)
                          .tag(AppTab.metrics)
                          .tabItem {
                              Label("Metrics", systemImage: "chart.xyaxis.line")
                          }
                  } else {
                      MissingSleepProfileView(
                          title: "Metrics unavailable",
                          subtitle: "Set up your sleep profile to unlock long-range analytics."
                      )
                      .tag(AppTab.metrics)
                      .tabItem {
                          Label("Metrics", systemImage: "chart.xyaxis.line")
                      }
                  }

                  if let profile = sleepProfile {
                      SleepLogsView(
                          profile: profile,
                          showsDoneButton: false
                      )
                      .tag(AppTab.logs)
                      .tabItem {
                          Label("Logs", systemImage: "list.bullet.clipboard")
                      }
                  } else {
                      MissingSleepProfileView(
                          title: "Logs unavailable",
                          subtitle: "Set up your sleep profile to view and edit logs."
                      )
                      .tag(AppTab.logs)
                      .tabItem {
                          Label("Logs", systemImage: "list.bullet.clipboard")
                      }
                  }

                  if let profile = sleepProfile {
                      BlockedProfileView(
                          profile: profile,
                          presentationStyle: .screen
                      )
                      .tag(AppTab.settings)
                      .tabItem {
                          Label("Settings", systemImage: "gearshape.fill")
                      }
                  } else {
                      MissingSleepProfileView(
                          title: "Settings unavailable",
                          subtitle: "Complete onboarding to configure your sleep settings."
                      )
                      .tag(AppTab.settings)
                      .tabItem {
                          Label("Settings", systemImage: "gearshape.fill")
                      }
                  }
              }
              .tint(themeManager.themeColor)
              .overlay(alignment: .topTrailing) {
                  if isDemoSleepProfile && showsDemoExitControl {
                      demoExitButton
                  }
              }
              .confirmationDialog(
                  "Exit Demo?",
                  isPresented: $showExitDemoConfirmation,
                  titleVisibility: .visible
              ) {
                  Button("Exit Demo", role: .destructive) {
                      exitDemoData()
                  }

                  Button("Cancel", role: .cancel) {}
              } message: {
                  Text("This removes the sample history and restores the data and sleep profile you were using before demo mode.")
              }
              .alert(
                  "Couldn't Exit Demo",
                  isPresented: Binding(
                      get: { demoExitErrorMessage != nil },
                      set: { newValue in
                          if !newValue {
                              demoExitErrorMessage = nil
                          }
                      }
                  )
              ) {
                  Button("OK", role: .cancel) {}
              } message: {
                  Text(demoExitErrorMessage ?? "An unknown error occurred.")
              }
          }
      }
      .onAppear {
          if ProcessInfo.processInfo.arguments.contains("-automation-demo"),
              !didBootstrapAutomationDemo
          {
              didBootstrapAutomationDemo = true
              do {
                  _ = try DemoSleepDataManager.importDemoData(
                      in: context,
                      nfcTagId: nil
                  )
              } catch {
                  currentErrorMessage = error.localizedDescription
                  showErrorAlert = true
              }
          }
          track("App.Home.Viewed")
          if sleepSettings.isOnboarded {
              track("App.Tab.Selected", extra: ["tab": selectedTab.rawValue.lowercased()])
          }
          // Ensure strategy manager is loaded
          strategyManager.loadActiveSession(context: context)
          healthKitSyncManager.refreshAuthorizationStatus()
          Task {
              await healthKitSyncManager.syncPendingSleepSessions(in: context)
          }
      }
      .onChange(of: selectedTab) { _, newTab in
          track("App.Tab.Selected", extra: ["tab": newTab.rawValue.lowercased()])
      }
      .onChange(of: sleepSettings.isOnboarded) { _, isOnboarded in
          if isOnboarded {
              selectedTab = .home
              healthKitSyncManager.refreshAuthorizationStatus()
              Task {
                  await healthKitSyncManager.syncPendingSleepSessions(in: context)
              }
          }
      }
      .onChange(of: scenePhase) { _, newPhase in
          guard newPhase == .active else { return }
          strategyManager.loadActiveSession(context: context)
          healthKitSyncManager.refreshAuthorizationStatus()
          Task {
              await healthKitSyncManager.syncPendingSleepSessions(in: context)
          }
      }
      // Keep required environment injections and overlay logic from original HomeView if any needed
      // but for "Simple Sleep Tracker" we simplify drastically.
      // We do need to handle the StrategyManager error alerts though.
      .onReceive(strategyManager.$errorMessage) { errorMessage in
          if let message = errorMessage {
              print("Error: \(message)")
              track("App.ErrorAlert.Shown")
              currentErrorMessage = message
              showErrorAlert = true
              // Clear the error message after capturing it
              strategyManager.errorMessage = nil
          }
      }
      .alert("Pause...", isPresented: $showErrorAlert) {
          Button("OK", role: .cancel) {
              track("App.ErrorAlert.Dismissed")
              currentErrorMessage = nil
          }
      } message: {
          Text(currentErrorMessage ?? "An error occurred")
      }
  }

  private var demoExitButton: some View {
      Button {
          guard !isExitingDemo else { return }
          track("App.DemoData.ExitPrompt.Opened")
          showExitDemoConfirmation = true
      } label: {
          HStack(spacing: 8) {
              if isExitingDemo {
                  ProgressView()
                      .tint(.primary)
              } else {
                  Image(systemName: "xmark.circle.fill")
                      .foregroundStyle(themeManager.themeColor)
              }

              Text(isExitingDemo ? "Exiting..." : "Exit Demo")
                  .font(.subheadline.weight(.semibold))
                  .foregroundStyle(.primary)
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 10)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(
              Capsule()
                  .stroke(Color.white.opacity(0.16), lineWidth: 1)
          )
          .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
      }
      .padding(.top, 10)
      .padding(.trailing, 16)
      .disabled(isExitingDemo)
      .accessibilityLabel("Exit demo")
  }

  private func exitDemoData() {
      guard !isExitingDemo else { return }

      isExitingDemo = true

      Task { @MainActor in
          do {
              try DemoSleepDataManager.removeDemoData(in: context)
              selectedTab = .home
              track("App.DemoData.Exited")
          } catch {
              demoExitErrorMessage = error.localizedDescription
              track("App.DemoData.ExitFailed")
          }

          isExitingDemo = false
      }
  }

}

private struct MissingSleepProfileView: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let subtitle: String

    private var theme: AppTheme {
        ThemeManager.shared.currentTheme(for: colorScheme)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.backgroundGradient.ignoresSafeArea()

                VStack(spacing: 16) {
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 42))
                        .foregroundColor(theme.actionPrimary)

                    Text(title)
                        .font(.headline)
                        .foregroundColor(theme.textPrimary)

                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundColor(theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .background(.thinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.horizontal, 20)
            }
        }
        .onAppear {
            Analytics.track(
                "App.MissingSleepProfile.Viewed",
                with: ["title": title]
            )
        }
    }
}

#Preview {
  HomeView()
    .environmentObject(RequestAuthorizer())
    .environmentObject(StrategyManager())
    .environmentObject(ThemeManager.shared)
    .environmentObject(HealthKitSleepSyncManager.shared)
}
