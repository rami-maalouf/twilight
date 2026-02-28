import FamilyControls
import SwiftData
import SwiftUI

struct HomeView: View {
  @Environment(\.modelContext) private var context
  @EnvironmentObject var requestAuthorizer: RequestAuthorizer
  @EnvironmentObject var strategyManager: StrategyManager
  @EnvironmentObject var themeManager: ThemeManager
  @Query private var profiles: [BlockedProfiles]

  @ObservedObject var sleepSettings = SleepSettings.shared

  @State private var selectedTab: AppTab = .home
  @State private var showErrorAlert = false
  @State private var currentErrorMessage: String?

  enum AppTab: Hashable {
      case home
      case metrics
      case logs
      case settings
  }

  var sleepProfile: BlockedProfiles? {
      guard let sleepProfileID = sleepSettings.sleepProfileId else { return nil }
      return profiles.first(where: { $0.id == sleepProfileID })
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
              }
              .tint(themeManager.themeColor)
          }
      }
      .onAppear {
          runCalgaryTimeZoneMigrationIfNeeded()
          // Ensure strategy manager is loaded
          strategyManager.loadActiveSession(context: context)
      }
      // Keep required environment injections and overlay logic from original HomeView if any needed
      // but for "Simple Sleep Tracker" we simplify drastically.
      // We do need to handle the StrategyManager error alerts though.
      .onReceive(strategyManager.$errorMessage) { errorMessage in
          if let message = errorMessage {
              print("Error: \(message)")
              currentErrorMessage = message
              showErrorAlert = true
              // Clear the error message after capturing it
              strategyManager.errorMessage = nil
          }
      }
      .alert("Pause...", isPresented: $showErrorAlert) {
          Button("OK", role: .cancel) {
              currentErrorMessage = nil
          }
      } message: {
          Text(currentErrorMessage ?? "An error occurred")
      }
  }

  private func runCalgaryTimeZoneMigrationIfNeeded() {
      guard sleepSettings.shouldRunCalgaryTimeZoneMigration else { return }

      let calgaryTimeZoneIdentifier = SleepSettings.calgaryTimeZoneIdentifier
      guard TimeZone(identifier: calgaryTimeZoneIdentifier) != nil else { return }

      let persistedSessionCount = BlockedProfileSession.associateAllSessionsWithTimeZone(
          in: context,
          identifier: calgaryTimeZoneIdentifier
      )
      let sharedSessionCount = SharedData.associateStoredSessionsWithTimeZone(
          identifier: calgaryTimeZoneIdentifier
      )

      print(
          "Calgary timezone migration complete. Updated \(persistedSessionCount) persistent sessions and \(sharedSessionCount) shared sessions."
      )
      sleepSettings.markCalgaryTimeZoneMigrationCompleted()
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
    }
}

#Preview {
  HomeView()
    .environmentObject(RequestAuthorizer())
    .environmentObject(StrategyManager())
    .environmentObject(ThemeManager.shared)
}
