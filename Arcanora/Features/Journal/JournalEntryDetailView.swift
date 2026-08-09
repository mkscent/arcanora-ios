//
//  JournalEntryDetailView.swift
//  Arcanora
//
//  §7.6 step 4: the full reading (cards, positions, question, interpretation, conversation
//  transcript — clarification cards from file 12 flagged inline) with the note editable in
//  place. Works even when no `JournalEntry` exists yet for this `Reading` (Home's "Recent
//  reading" row reaches this view directly) — `hasEntry` gates note/mood/tag editing behind
//  creating one first.
//

import SwiftUI

struct JournalEntryDetailView: View {
    @ObservedObject var viewModel: JournalEntryDetailViewModel
    let journalRepository: JournalRepository
    @Environment(\.dismiss) private var dismiss
    @State private var isEditingMoodAndTags = false
    @State private var draftTagLabels: Set<String> = []
    @FocusState private var isNoteFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space24) {
                cardsSection
                if let question = viewModel.question, !question.isEmpty {
                    labeledSection(label: "Question") {
                        Text(question).font(.bodyRead).foregroundStyle(Color.textSecondary)
                    }
                }
                if let interpretation = viewModel.interpretationText, !interpretation.isEmpty {
                    labeledSection(label: "Interpretation") {
                        InterpretationBlockShell { Text(interpretation) }
                    }
                }
                if !viewModel.conversationTurns.isEmpty {
                    conversationSection
                }
                noteSection
                metadataSection
            }
            .padding(Spacing.screenMargin)
        }
        .background(Color.surfaceVoid.ignoresSafeArea())
        .navigationTitle(viewModel.spreadName ?? "Reading")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if viewModel.hasEntry {
                    Button {
                        viewModel.toggleFavourite()
                    } label: {
                        Image(systemName: viewModel.isFavourite ? "heart.fill" : "heart")
                    }
                }
            }
        }
        .sheet(isPresented: $isEditingMoodAndTags) {
            moodAndTagsEditor
        }
        .onDisappear {
            // Safety net for a swipe-back that doesn't resign focus cleanly — the note is
            // otherwise saved when the editor loses focus, below.
            guard viewModel.hasEntry else { return }
            viewModel.saveNote()
        }
    }

    // MARK: - Cards

    private var cardsSection: some View {
        HStack(spacing: Spacing.space12) {
            ForEach(viewModel.readingCards, id: \.id) { card in
                VStack(spacing: Spacing.space4) {
                    CardFaceView(
                        artwork: CardArtworkResolver.image(assetName: card.card?.imageAssetName),
                        isReversed: card.isReversed,
                        name: card.card?.name,
                        artworkDescription: viewModel.meaning(for: card)?.artworkDescription
                    )
                    if card.isClarification {
                        Text("Clarification")
                            .overlineStyle()
                            .foregroundStyle(Color.accentGold)
                    } else if let label = card.positionLabel, !label.isEmpty {
                        Text(label)
                            .overlineStyle()
                            .foregroundStyle(Color.textTertiary)
                    }
                }
            }
        }
    }

    // MARK: - Conversation

    private var conversationSection: some View {
        labeledSection(label: "Conversation") {
            VStack(alignment: .leading, spacing: Spacing.space16) {
                ForEach(viewModel.conversationTurns) { turn in
                    switch turn.role {
                    case .user:
                        Text(turn.content)
                            .font(.bodyUI)
                            .foregroundStyle(Color.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    case .assistant:
                        InterpretationBlockShell { Text(turn.content) }
                    case .system:
                        Text(turn.content)
                            .font(.caption)
                            .foregroundStyle(Color.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
        }
    }

    // MARK: - Note (editable in place)

    private var noteSection: some View {
        labeledSection(label: "Note") {
            VStack(alignment: .leading, spacing: Spacing.space8) {
                TextEditor(text: Binding(
                    get: { viewModel.note },
                    set: { viewModel.note = $0 }
                ))
                .font(.bodyRead)
                .foregroundStyle(Color.textPrimary)
                .frame(minHeight: 120)
                .scrollContentBackground(.hidden)
                .background(Color.surfaceCard)
                .clipShape(RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous))
                .focused($isNoteFocused)
                .onChange(of: isNoteFocused) { wasFocused, isFocused in
                    guard wasFocused, !isFocused, viewModel.hasEntry else { return }
                    viewModel.saveNote()
                }

                if !viewModel.hasEntry {
                    SecondaryButton(title: "Save to journal") {
                        viewModel.createEntryIfNeeded(journalRepository: journalRepository)
                    }
                }
            }
        }
    }

    // MARK: - Mood / tags

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: Spacing.space8) {
            if viewModel.hasEntry {
                Button {
                    draftTagLabels = Set(viewModel.tagLabels)
                    isEditingMoodAndTags = true
                } label: {
                    HStack(spacing: Spacing.space8) {
                        Text(viewModel.moodLabel ?? "Add mood")
                            .font(.bodyUI)
                            .foregroundStyle(Color.textSecondary)
                        if !viewModel.tagLabels.isEmpty {
                            Text(viewModel.tagLabels.joined(separator: ", "))
                                .font(.caption)
                                .foregroundStyle(Color.textTertiary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Color.textTertiary)
                    }
                }
            }
        }
    }

    private var moodAndTagsEditor: some View {
        NavigationStack {
            Form {
                Section("Mood") {
                    MoodSelectorShell(
                        options: (try? journalRepository.availableMoods().compactMap(\.label)) ?? [],
                        selection: Binding(
                            get: { viewModel.moodLabel },
                            set: { newLabel in
                                let mood = (try? journalRepository.availableMoods())?.first { $0.label == newLabel }
                                viewModel.setMood(mood)
                            }
                        )
                    )
                }
                Section("Tags") {
                    ForEach((try? journalRepository.availableTags().compactMap(\.label)) ?? [], id: \.self) { label in
                        Toggle(label, isOn: Binding(
                            get: { draftTagLabels.contains(label) },
                            set: { isOn in
                                if isOn { draftTagLabels.insert(label) } else { draftTagLabels.remove(label) }
                                viewModel.setTagLabels(draftTagLabels)
                            }
                        ))
                    }
                }
            }
            .navigationTitle("Mood & tags")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isEditingMoodAndTags = false }
                }
            }
        }
    }

    private func labeledSection(label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space12) {
            Text(label)
                .overlineStyle()
                .foregroundStyle(Color.textTertiary)
            content()
        }
    }
}
