import FamilyControls
import SwiftData
import SwiftUI

struct BlockedProfileListView: View {
  @Environment(\.modelContext) private var context
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var healthKitSyncManager: HealthKitSleepSyncManager
  @ObservedObject private var sleepSettings = SleepSettings.shared

  @Query(sort: [
    SortDescriptor(\BlockedProfiles.order, order: .forward),
    SortDescriptor(\BlockedProfiles.createdAt, order: .reverse),
  ]) private var profiles: [BlockedProfiles]

  @State private var showingCreateProfile = false
  @State private var showingDataExport = false

  @State private var profileToEdit: BlockedProfiles?
  @State private var showErrorAlert = false
  @State private var editMode: EditMode = .inactive

  private var isDemoSleepProfile: Bool {
    DemoSleepDataManager.isCurrentProfileDemo(sleepSettings.sleepProfileId)
  }

  private var isDataExportPresented: Binding<Bool> {
    Binding(
      get: { showingDataExport && !isDemoSleepProfile },
      set: { showingDataExport = $0 }
    )
  }

  private func track(_ event: String, extra: [String: String] = [:]) {
    Analytics.track(
      event,
      with: ["profileCount": "\(profiles.count)"].merging(extra) { _, newValue in
        newValue
      }
    )
  }

  var body: some View {
    NavigationStack {
      Group {
        if profiles.isEmpty {
          EmptyView(
            iconName: "person.crop.circle.badge.plus",
            headingText:
              "Group and switch between sets of blocked restrictions with customizable profiles"
          )
        } else {
          List {
            ForEach(profiles) { profile in
              ProfileRow(profile: profile)
                .contentShape(Rectangle())
                .onTapGesture {
                  if editMode == .inactive {
                    track("Profiles.List.Profile.Opened")
                    profileToEdit = profile
                  }
                }
            }
            .onDelete(perform: editMode == .active ? deleteProfiles : nil)
            .onMove(perform: editMode == .active ? moveProfiles : nil)
          }
          .environment(\.editMode, $editMode)
        }
      }
      .navigationTitle("Profiles")
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button(action: {
            track("Profiles.List.Dismissed")
            dismiss()
          }) {
            Image(systemName: "xmark")
          }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
          if editMode == .active {
            Button(action: {
              track("Profiles.List.EditMode.Disabled")
              editMode = .inactive
            }) {
              Image(systemName: "checkmark.circle")
            }
          }
          if !profiles.isEmpty {
            Menu {
              Button {
                track("Profiles.List.EditMode.Enabled")
                editMode = .active
              } label: {
                Label("Edit/Move", systemImage: "pencil")
              }

              if !isDemoSleepProfile {
                Button {
                  track("Profiles.List.DataManagement.Opened")
                  showingDataExport = true
                } label: {
                  Label("Export Data", systemImage: "square.and.arrow.up")
                }
              }
            } label: {
              Image(systemName: "ellipsis.circle")
            }
          }
          Button(action: {
            track("Profiles.List.Create.Opened")
            showingCreateProfile = true
          }) {
            Image(systemName: "plus")
          }
        }
      }
      .sheet(isPresented: $showingCreateProfile) {
        BlockedProfileView()
      }
      .sheet(item: $profileToEdit) { profile in
        BlockedProfileView(profile: profile)
      }
      .sheet(isPresented: isDataExportPresented) {
        BlockedProfileDataExportView()
      }
      .alert(
        "Cannot Delete Active Profile",
        isPresented: $showErrorAlert
      ) {
        Button("OK", role: .cancel) {
          track("Profiles.List.DeleteBlockedAlert.Dismissed")
        }
      } message: {
        Text(
          "You cannot delete a profile that is currently active. Please switch to a different profile first."
        )
      }
      .onAppear {
        track("Profiles.List.Viewed")
      }
    }
  }

  private func deleteProfiles(at offsets: IndexSet) {
    let activeSession = BlockedProfileSession.mostRecentActiveSession(
      in: context)

    // Check if any of the profiles to delete are active
    for index in offsets {
      let profile = profiles[index]
      if profile.id == activeSession?.blockedProfile.id {
        track("Profiles.List.Delete.BlockedActive")
        showErrorAlert = true
        return
      }
    }

    // Delete the profiles and reorder
    let profilesToDelete = offsets.map { profiles[$0] }

    Task { @MainActor in
      do {
        for profile in profilesToDelete {
          let deletions = profile.sessions.map {
            (syncIdentifier: $0.healthKitSyncIdentifier, profileID: $0.blockedProfile.id)
          }
          for deletion in deletions {
            await healthKitSyncManager.deleteSessionFromHealthKit(
              syncIdentifier: deletion.syncIdentifier,
              profileID: deletion.profileID
            )
          }

          try BlockedProfiles.deleteProfile(profile, in: context)
        }

        // Reorder remaining profiles to fix gaps in ordering
        let remainingProfiles = try BlockedProfiles.fetchProfiles(in: context)
        try BlockedProfiles.reorderProfiles(remainingProfiles, in: context)
        track(
          "Profiles.List.Delete.Completed",
          extra: ["deletedCount": "\(profilesToDelete.count)"]
        )
      } catch {
        print("Failed to delete or reorder profiles: \(error)")
      }
    }
  }

  private func moveProfiles(from source: IndexSet, to destination: Int) {
    var reorderedProfiles = Array(profiles)
    reorderedProfiles.move(fromOffsets: source, toOffset: destination)

    do {
      try BlockedProfiles.reorderProfiles(reorderedProfiles, in: context)
      track("Profiles.List.Reordered")
    } catch {
      print("Failed to reorder profiles: \(error)")
    }
  }
}

#Preview {
  BlockedProfileListView()
    .environmentObject(HealthKitSleepSyncManager.shared)
    .modelContainer(for: BlockedProfiles.self, inMemory: true)
}
