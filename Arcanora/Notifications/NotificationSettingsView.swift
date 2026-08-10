//
//  NotificationSettingsView.swift
//  Arcanora
//
//  §15 step 6. Reachable from Profile (file 16's `ProfileTabView`, the same minimal
//  stand-in that hosts the Subscription entry point) — file 18 or a dedicated Settings
//  pass may relocate this later; the placement itself isn't this file's concern, only
//  that a real, reachable Settings section exists.
//

import SwiftUI

struct NotificationSettingsView: View {
    @StateObject var viewModel: NotificationSettingsViewModel

    var body: some View {
        List {
            if viewModel.authorizationStatus == .denied || viewModel.authorizationStatus == .notDetermined {
                Section {
                    Text(viewModel.authorizationStatus == .denied
                        ? "Notifications are off at the system level. Enable them in Settings to receive any of the below."
                        : "Notifications haven't been turned on yet.")
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                    if viewModel.canReAskPermission {
                        Button("Turn on notifications") {
                            Task { await viewModel.requestPermissionAgain() }
                        }
                    }
                }
            }

            Section("Notifications") {
                ForEach(viewModel.rows) { row in
                    categoryRow(row)
                }
            }

            Section("Quiet hours") {
                Toggle("Quiet hours", isOn: Binding(
                    get: { viewModel.quietHoursEnabled },
                    set: { viewModel.setQuietHoursEnabled($0) }
                ))
                if viewModel.quietHoursEnabled {
                    DatePicker("Starts", selection: Binding(
                        get: { viewModel.quietHoursStart },
                        set: { viewModel.setQuietHoursStart($0) }
                    ), displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: Binding(
                        get: { viewModel.quietHoursEnd },
                        set: { viewModel.setQuietHoursEnd($0) }
                    ), displayedComponents: .hourAndMinute)
                    Text("Daily Card still arrives once quiet hours end; everything else is skipped that day.")
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.surfaceVoid)
        .listRowBackground(Color.surfaceCard)
        .navigationTitle("Notifications")
        .task { await viewModel.load() }
    }

    @ViewBuilder
    private func categoryRow(_ row: NotificationCategoryRow) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space8) {
            Toggle(row.category.displayName, isOn: Binding(
                get: { row.isEnabled },
                set: { viewModel.setEnabled($0, for: row.category) }
            ))
            if row.isEnabled, row.category.hasAdjustableTime {
                DatePicker("Time", selection: Binding(
                    get: { row.timeOfDay },
                    set: { viewModel.setTime($0, for: row.category) }
                ), displayedComponents: .hourAndMinute)
                .font(.caption)
            }
        }
    }
}
