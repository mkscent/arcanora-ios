//
//  JournalTimelineView.swift
//  Arcanora
//
//  §7.6 step 1: entries grouped by month, quiet/diary-like rows — no stat chips, no
//  counters. Step 8: a locked row still renders (opacity-reduced + lock glyph), never
//  simply absent, and tapping it names the specific limit rather than doing nothing.
//

import SwiftUI

struct JournalTimelineView: View {
    @ObservedObject var viewModel: JournalTimelineViewModel
    @ObservedObject var lockController: JournalLockController
    let journalRepository: JournalRepository
    let subscriptionStatus: SubscriptionStatusProviding
    let exportService: JournalExportService
    var onPaywallTriggered: ((String) -> Void)?

    @State private var selectedReading: Reading?
    @State private var showsFavouritesOnly = false
    @State private var exportPaywallMessage: String?
    @State private var isPreparingExport = false
    @State private var exportedFileURL: IdentifiableURL?

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isEmpty {
                    EmptyStateView(message: "Your journal is empty. Save a reading to start your first entry.")
                } else {
                    list
                }
            }
            .navigationTitle("Journal")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    lockToggleButton
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showsFavouritesOnly.toggle()
                            viewModel.favouritesOnly = showsFavouritesOnly
                        } label: {
                            Label(showsFavouritesOnly ? "Showing favourites" : "Favourites only", systemImage: showsFavouritesOnly ? "heart.fill" : "heart")
                        }
                        Menu("Mood") {
                            Button("Any mood") { viewModel.moodFilterID = nil }
                            ForEach(availableMoods, id: \.id) { mood in
                                Button(mood.label ?? "") { viewModel.moodFilterID = mood.id }
                            }
                        }
                        Divider()
                        Button {
                            beginExport()
                        } label: {
                            Label("Export journal", systemImage: "square.and.arrow.up")
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .searchable(text: $viewModel.searchQuery, prompt: "Search notes, questions, cards, tags")
            .navigationDestination(item: $selectedReading) { reading in
                JournalEntryDetailView(
                    viewModel: JournalEntryDetailViewModel(reading: reading, journalRepository: journalRepository),
                    journalRepository: journalRepository
                )
            }
        }
        .onAppear { viewModel.load() }
        .alert(
            "Journal history",
            isPresented: Binding(get: { viewModel.lockedRowTapMessage != nil }, set: { if !$0 { viewModel.lockedRowTapMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.lockedRowTapMessage ?? "")
        }
        .alert(
            "Premium feature",
            isPresented: Binding(get: { exportPaywallMessage != nil }, set: { if !$0 { exportPaywallMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportPaywallMessage ?? "")
        }
        .sheet(item: $exportedFileURL) { item in
            ShareLink(item: item.url) {
                Label("Share export", systemImage: "square.and.arrow.up")
            }
            .padding(Spacing.screenMargin)
            .presentationDetents([.medium])
        }
    }

    private var list: some View {
        List {
            ForEach(viewModel.sections) { section in
                Section {
                    ForEach(section.rows) { row in
                        JournalRowView(row: row)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                guard viewModel.handleRowTapped(row) else { return }
                                selectedReading = row.reading
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    viewModel.delete(entryID: row.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    Text(section.title)
                        .font(.title2)
                        .foregroundStyle(Color.textPrimary)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.surfaceVoid)
    }

    private var lockToggleButton: some View {
        Button {
            lockController.setLockEnabled(!lockController.isLockEnabled)
        } label: {
            Image(systemName: lockController.isLockEnabled ? "lock.fill" : "lock.open")
        }
        .accessibilityLabel(lockController.isLockEnabled ? "Journal lock on" : "Journal lock off")
    }

    private var availableMoods: [Mood] {
        (try? journalRepository.availableMoods()) ?? []
    }

    private func beginExport() {
        guard (try? subscriptionStatus.isPremium()) == true else {
            let message = "Exporting your journal is a Premium feature."
            if let onPaywallTriggered {
                onPaywallTriggered(message)
            } else {
                exportPaywallMessage = message
            }
            return
        }
        guard !isPreparingExport else { return }
        isPreparingExport = true
        defer { isPreparingExport = false }

        let entries = (try? journalRepository.entries(includeArchived: true, includeDeleted: false)) ?? []
        guard let pdfData = try? exportService.generatePDF(entries: entries) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Arcanora-Journal-\(UUID().uuidString).pdf")
        guard (try? pdfData.write(to: url)) != nil else { return }
        exportedFileURL = IdentifiableURL(url: url)
    }
}

struct IdentifiableURL: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct JournalRowView: View {
    let row: JournalEntryRow

    var body: some View {
        HStack(spacing: Spacing.space12) {
            thumbnailStack
            VStack(alignment: .leading, spacing: Spacing.space4) {
                Text(row.titleText)
                    .font(.bodyUI)
                    .foregroundStyle(row.isLocked ? Color.textTertiary : Color.textPrimary)
                    .lineLimit(1)
                Text(Self.dateFormatter.string(from: row.date))
                    .font(.caption)
                    .foregroundStyle(Color.textTertiary)
            }
            Spacer()
            if row.isFavourite, !row.isLocked {
                Image(systemName: "heart.fill")
                    .font(.caption)
                    .foregroundStyle(Color.accentBurgundy)
            }
            if row.isLocked {
                Image(systemName: "lock.fill")
                    .foregroundStyle(Color.textTertiary)
            } else if let moodLabel = row.moodLabel {
                Circle()
                    .fill(Color.accentGold)
                    .frame(width: 8, height: 8)
                    .accessibilityLabel(moodLabel)
            }
        }
        .padding(.vertical, Spacing.space8)
        .opacity(row.isLocked ? 0.5 : 1)
    }

    private var thumbnailStack: some View {
        HStack(spacing: -12) {
            ForEach(Array(row.readingCards.prefix(3).enumerated()), id: \.offset) { _, card in
                CardArtworkResolver.image(assetName: card.card?.imageAssetName)
                    .resizable()
                    .aspectRatio(Geometry.cardAspectRatio, contentMode: .fill)
                    .frame(width: 32, height: 32 / Geometry.cardAspectRatio)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
        .frame(width: 44, alignment: .leading)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter
    }()
}
