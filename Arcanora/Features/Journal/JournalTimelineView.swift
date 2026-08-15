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
    let contentRepository: ContentRepository
    let entitlementGate: EntitlementGate
    let exportService: JournalExportService
    var onPaywallTriggered: ((String) -> Void)?

    @State private var selectedReading: Reading?
    @State private var showsFavouritesOnly = false
    @State private var exportPaywallMessage: String?
    @State private var isPreparingExport = false
    @State private var exportedFileURL: IdentifiableURL?
    @State private var isPresentingReadingFlow = false
    @State private var composerReading: Reading?
    @State private var composerReflectionPrompt: String = ""
    @State private var selectedFilter: JournalRowFilter = .all

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isEmpty {
                    // §6.10 Empty state: an invitation, not an absence — never "No entries."
                    EmptyStateView(
                        message: "Your readings will gather here.",
                        actionTitle: "Draw a card"
                    ) {
                        isPresentingReadingFlow = true
                    }
                } else {
                    list
                }
            }
            .navigationBarTitleDisplayMode(.inline)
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
                    viewModel: JournalEntryDetailViewModel(reading: reading, journalRepository: journalRepository, contentRepository: contentRepository),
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
        .fullScreenCover(isPresented: $isPresentingReadingFlow) {
            presentedReadingFlow
        }
        .appSheet(item: $composerReading) { reading in
            JournalComposerSheet(
                viewModel: makeComposerViewModel(for: reading, reflectionQuestion: composerReflectionPrompt),
                onSaved: { _ in viewModel.reload() }
            )
        }
        .sheet(item: $exportedFileURL) { item in
            ShareLink(item: item.url) {
                Label("Share export", systemImage: "square.and.arrow.up")
            }
            .padding(Spacing.screenMargin)
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private var presentedReadingFlow: some View {
        if let flowView = ReadingFlowView(
            entryContext: .spreadSelection,
            onSaveToJournal: { reading, prompt in
                composerReflectionPrompt = prompt
                composerReading = reading
            },
            onPaywallTriggered: onPaywallTriggered,
            onExit: { isPresentingReadingFlow = false }
        ) {
            flowView
        } else {
            VStack(spacing: Spacing.space16) {
                Text("Getting things ready…")
                    .font(.bodyRead)
                    .foregroundStyle(Color.textSecondary)
                SecondaryButton(title: "Close") { isPresentingReadingFlow = false }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.surfaceVoid.ignoresSafeArea())
        }
    }

    private var list: some View {
        List {
            headerSection
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

            filterChipsRow
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

            if filteredSections.isEmpty {
                EmptyStateView(message: "No readings match this filter yet.")
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            ForEach(filteredSections) { section in
                Section {
                    ForEach(section.rows) { row in
                        JournalRowView(row: row, spreadKindLabel: Self.spreadKindLabel(for: row))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: Spacing.space4, leading: Spacing.screenMargin, bottom: Spacing.space4, trailing: Spacing.screenMargin))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                guard viewModel.handleRowTapped(row) else {
                                    // §6.10 Locked state: tapping opens the paywall with
                                    // context about what specifically was locked, not a
                                    // dead-end alert — same fallback pattern as
                                    // `beginExport()` below, for when no presenter is wired.
                                    if let onPaywallTriggered {
                                        onPaywallTriggered(JournalTimelineViewModel.lockedRowMessage)
                                    } else {
                                        viewModel.lockedRowTapMessage = JournalTimelineViewModel.lockedRowMessage
                                    }
                                    return
                                }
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
        .screenBackdrop()
    }

    // MARK: - Header + filters (screens.png panel 04)

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: Spacing.space4) {
            Text("Journal")
                .font(.title1)
                .fontWeight(.bold)
                .foregroundStyle(Color.textPrimary)
            Text(journalSubtitle)
                .font(.bodyUI)
                .foregroundStyle(Color.textSecondary)
        }
        .padding(.horizontal, Spacing.screenMargin)
        .padding(.top, Spacing.space8)
        .padding(.bottom, Spacing.space16)
    }

    private var journalSubtitle: String {
        let allRows = viewModel.sections.flatMap(\.rows)
        guard let earliest = allRows.map(\.date).min() else {
            return "Your readings will gather here."
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "LLLL"
        let count = allRows.count
        return "\(count) reading\(count == 1 ? "" : "s") kept since \(formatter.string(from: earliest))."
    }

    private var filterChipsRow: some View {
        HStack(spacing: Spacing.space8) {
            ForEach(JournalRowFilter.allCases, id: \.self) { filter in
                let isSelected = selectedFilter == filter
                Button {
                    selectedFilter = filter
                } label: {
                    Text(filter.rawValue)
                        .font(.caption)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .foregroundStyle(isSelected ? Color.inkOnGold : Color.textPrimary)
                        .padding(.horizontal, Spacing.space16)
                        .frame(minHeight: 36)
                        .selectableChipBackground(isSelected: isSelected, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Spacing.screenMargin)
        .padding(.bottom, Spacing.space16)
    }

    private var filteredSections: [JournalMonthSection] {
        guard selectedFilter != .all else { return viewModel.sections }
        return viewModel.sections.compactMap { section in
            let rows = section.rows.filter(matchesSelectedFilter)
            guard !rows.isEmpty else { return nil }
            return JournalMonthSection(id: section.id, title: section.title, rows: rows)
        }
    }

    private func matchesSelectedFilter(_ row: JournalEntryRow) -> Bool {
        switch selectedFilter {
        case .all:
            return true
        case .questions:
            return !(row.reading?.question?.isEmpty ?? true)
        case .threeCard:
            return row.readingCards.count >= 3
        }
    }

    private static func spreadKindLabel(for row: JournalEntryRow) -> String {
        if row.reading?.spreadNameSnapshot == "Daily Card" {
            return "Card of the day"
        }
        return row.readingCards.count >= 3 ? "Three card" : "Single card"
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

    private func makeComposerViewModel(for reading: Reading, reflectionQuestion: String) -> JournalComposerViewModel {
        let moods = (try? journalRepository.availableMoods()) ?? []
        let curatedTags = (try? journalRepository.availableTags()) ?? []
        return JournalComposerViewModel(
            reading: reading,
            reflectionQuestion: reflectionQuestion,
            journalRepository: journalRepository,
            moods: moods,
            curatedTags: curatedTags
        )
    }

    private func beginExport() {
        if case .limitReached(let message) = (try? entitlementGate.checkExportAllowance()) ?? .allowed {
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

private enum JournalRowFilter: String, CaseIterable {
    case all = "All"
    case questions = "Questions"
    case threeCard = "Three card"
}

private struct JournalRowView: View {
    let row: JournalEntryRow
    let spreadKindLabel: String

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.space12) {
            thumbnailStack

            VStack(alignment: .leading, spacing: Spacing.space8) {
                HStack(spacing: Spacing.space8) {
                    Text(spreadKindLabel)
                        .overlineStyle()
                        .foregroundStyle(Color.textTertiary)
                    Spacer()
                    if row.isFavourite, !row.isLocked {
                        Image(systemName: "heart.fill")
                            .font(.caption)
                            .foregroundStyle(Color.accentBurgundy)
                    }
                    if row.isLocked {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(Color.textTertiary)
                    }
                }

                Text(row.titleText)
                    .font(.bodyUI)
                    .fontWeight(.bold)
                    .foregroundStyle(row.isLocked ? Color.textTertiary : Color.textPrimary)
                    .lineLimit(2)

                if !row.isLocked {
                    tagRow
                }
            }
        }
        .padding(Spacing.space16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(fallback: Color.surfaceOption, in: RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous))
        .opacity(row.isLocked ? 0.5 : 1)
    }

    @ViewBuilder
    private var tagRow: some View {
        if row.moodLabel != nil || cardSummaryText != nil {
            HStack(spacing: Spacing.space8) {
                if let moodLabel = row.moodLabel {
                    TagPill(text: moodLabel, style: .tinted)
                }
                if let cardSummaryText {
                    TagPill(text: cardSummaryText, style: .plain)
                }
            }
        }
    }

    private var cardSummaryText: String? {
        guard let first = row.readingCards.first?.card?.name else { return nil }
        let extra = row.readingCards.count - 1
        return extra > 0 ? "\(first) · +\(extra)" : first
    }

    private var thumbnailStack: some View {
        HStack(spacing: -12) {
            ForEach(Array(row.readingCards.prefix(3).enumerated()), id: \.offset) { _, card in
                CardArtworkResolver.image(assetName: card.card?.imageAssetName)
                    .resizable()
                    .aspectRatio(Geometry.cardAspectRatio, contentMode: .fill)
                    .frame(width: 36, height: 36 / Geometry.cardAspectRatio)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
        .frame(width: 48, alignment: .leading)
    }
}
