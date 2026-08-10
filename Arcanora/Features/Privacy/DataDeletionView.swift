//
//  DataDeletionView.swift
//  Arcanora
//
//  File 18 step 5: "delete all journal content" and "delete everything" — both immediate
//  and unconditional (no 24h grace window, unlike deleting one journal entry at a time —
//  `DeletionService`'s own doc comment already treats those as different actions). Each
//  destructive confirmation *automatically offers export first* right inside the dialog
//  itself (not a separate, skippable step above it) — choosing to export shows the share
//  sheet, and the delete only actually runs once that sheet is dismissed.
//

import SwiftUI

struct DataDeletionView: View {
    @StateObject var viewModel: DataDeletionViewModel
    @EnvironmentObject private var accountResetCoordinator: AccountResetCoordinator

    private enum PendingDeletion {
        case journalOnly
        case everything
    }

    @State private var exportedFileURL: IdentifiableURL?
    @State private var pendingDeletionAfterExport: PendingDeletion?
    @State private var isConfirmingDeleteJournal = false
    @State private var isConfirmingDeleteEverything = false
    @State private var didDeleteAllJournalContent = false

    var body: some View {
        Group {
            if viewModel.didDeleteEverything {
                deletionCompleteView
            } else {
                deletionOptionsList
            }
        }
        .navigationTitle("Manage your data")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: viewModel.didDeleteEverything) { _, didDelete in
            guard didDelete else { return }
            accountResetCoordinator.notifyAccountWasReset()
        }
        .sheet(item: $exportedFileURL, onDismiss: performPendingDeletionIfNeeded) { item in
            ShareLink(item: item.url) {
                Label("Share export", systemImage: "square.and.arrow.up")
            }
            .padding(Spacing.screenMargin)
            .presentationDetents([.medium])
        }
    }

    private var deletionOptionsList: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                // §6.10 Error state: inline, in place, what-happened-then-what-to-do.
                Section {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(Color.accentBurgundy)
                }
            }

            Section {
                Button {
                    exportedFileURL = viewModel.exportedJournalPDFURL().map(IdentifiableURL.init)
                } label: {
                    Label("Export journal (PDF)", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("Free, always — a full copy of your journal, generated entirely on this device. Both actions below offer this automatically too.")
            }

            Section {
                Button(role: .destructive) {
                    isConfirmingDeleteJournal = true
                } label: {
                    Text("Delete all journal content")
                }
                .confirmationDialog(
                    "Delete all journal content?",
                    isPresented: $isConfirmingDeleteJournal,
                    titleVisibility: .visible
                ) {
                    Button("Export first, then delete") {
                        beginExport(thenDelete: .journalOnly)
                    }
                    Button("Delete without exporting", role: .destructive) {
                        viewModel.deleteAllJournalContent()
                        didDeleteAllJournalContent = true
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Every journal entry is removed immediately — no 24-hour grace period, unlike deleting one entry at a time. Your readings and cards are not affected.")
                }
                if didDeleteAllJournalContent {
                    Text("All journal content has been deleted.")
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                }
            } header: {
                Text("Journal only")
            }

            Section {
                Button(role: .destructive) {
                    isConfirmingDeleteEverything = true
                } label: {
                    Text("Delete everything")
                }
                .confirmationDialog(
                    "Delete everything?",
                    isPresented: $isConfirmingDeleteEverything,
                    titleVisibility: .visible
                ) {
                    Button("Export first, then delete everything") {
                        beginExport(thenDelete: .everything)
                    }
                    Button("Delete everything without exporting", role: .destructive) {
                        viewModel.deleteEverything()
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This removes every reading, journal entry, favourite, insight, and preference Arcanora has stored for you, on this device and in your private iCloud database. This cannot be undone from within the app.")
                }
            } header: {
                Text("Everything")
            } footer: {
                VStack(alignment: .leading, spacing: Spacing.space8) {
                    Text("This does not cancel an active subscription — manage or cancel that separately in Settings \u{2192} Apple ID \u{2192} Subscriptions.")
                    Text("Data may remain in your own device or iCloud backups until those age out on Apple's own schedule, which this app doesn't control.")
                }
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.surfaceVoid)
        .listRowBackground(Color.surfaceCard)
    }

    private var deletionCompleteView: some View {
        VStack(spacing: Spacing.space24) {
            Spacer()
            Image(systemName: "checkmark.circle")
                .font(.system(size: 40))
                .foregroundStyle(Color.textTertiary)
            Text("Everything has been deleted")
                .font(.title2)
                .foregroundStyle(Color.textPrimary)
            Text("Arcanora is back to a fresh start.")
                .font(.bodyRead)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(Spacing.screenMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surfaceVoid.ignoresSafeArea())
    }

    private func beginExport(thenDelete deletion: PendingDeletion) {
        pendingDeletionAfterExport = deletion
        guard let url = viewModel.exportedJournalPDFURL() else {
            // Nothing to export (empty journal) — proceed straight to the delete the user
            // already confirmed, rather than silently doing nothing.
            performPendingDeletionIfNeeded()
            return
        }
        exportedFileURL = IdentifiableURL(url: url)
    }

    private func performPendingDeletionIfNeeded() {
        guard let pendingDeletionAfterExport else { return }
        self.pendingDeletionAfterExport = nil
        switch pendingDeletionAfterExport {
        case .journalOnly:
            viewModel.deleteAllJournalContent()
            didDeleteAllJournalContent = true
        case .everything:
            viewModel.deleteEverything()
        }
    }
}
