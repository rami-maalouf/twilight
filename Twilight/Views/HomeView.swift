import FamilyControls
import SwiftData
import SwiftUI

struct HomeView: View {
  @Environment(\.modelContext) private var context
  @EnvironmentObject var requestAuthorizer: RequestAuthorizer
  @EnvironmentObject var strategyManager: StrategyManager

  @ObservedObject var sleepSettings = SleepSettings.shared

  @State private var showErrorAlert = false
  @State private var currentErrorMessage: String?

  var body: some View {
      Group {
          if !sleepSettings.isOnboarded {
              SleepOnboardingView()
          } else {
              SleepDashboardView()
          }
      }
      .onAppear {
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
}

#Preview {
  HomeView()
    .environmentObject(RequestAuthorizer())
    .environmentObject(StrategyManager())
}
