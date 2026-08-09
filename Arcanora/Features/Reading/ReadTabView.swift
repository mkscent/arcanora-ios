//
//  ReadTabView.swift
//  Arcanora
//
//  §7.1: the Read tab's P0 scope is "One Card + Three Card" — this is exactly
//  `ReadingFlowEntryContext.spreadSelection` (file 05's "entered from the Read tab, step 1
//  shows the spread selector too"), already fully built and tested but never actually
//  reachable from anywhere in the shipped tab bar until now.
//
//  Unlike Home's fullScreenCover presentation of the same flow, this tab embeds
//  `ReadingFlowView` directly as persistent tab content — SwiftUI keeps a `TabView`'s tabs
//  alive across switches, it doesn't recreate them, so a naive `ReadingFlowView()` here
//  would show the same completed reading indefinitely on every return visit. §7.4
//  deliberately has no draw-again control on the interpretation screen ("new readings
//  start fresh from Read or Home"), so this view supplies that "start fresh" behavior
//  itself: a finished reading (reached `.interpretation`) is swapped for a brand new one
//  the next time this tab becomes visible, while a reading still in progress (question/
//  draw/reveal) survives an incidental tab switch rather than losing the user's progress.
//

import CoreData
import SwiftUI

struct ReadTabView: View {
    @EnvironmentObject private var paywallPresenter: PaywallPresenter
    @State private var flowViewModel: ReadingFlowViewModel?
    @State private var composerReading: Reading?
    @State private var composerReflectionPrompt: String = ""

    var body: some View {
        Group {
            if let flowViewModel {
                ReadingFlowView(
                    viewModel: flowViewModel,
                    onSaveToJournal: { reading, prompt in
                        composerReflectionPrompt = prompt
                        composerReading = reading
                    },
                    onPaywallTriggered: { message in
                        _ = paywallPresenter.present(.limitReached(message: message))
                    }
                )
            } else {
                Color.surfaceVoid.ignoresSafeArea()
            }
        }
        .onAppear(perform: refreshFlowIfNeeded)
        .appSheet(item: $composerReading) { reading in
            JournalComposerSheet(
                viewModel: makeComposerViewModel(for: reading, reflectionQuestion: composerReflectionPrompt)
            )
        }
    }

    /// A fresh `ReadingFlowViewModel` whenever there's none yet, or the previous one
    /// already reached its end — never while a reading is still in progress.
    private func refreshFlowIfNeeded() {
        if let flowViewModel, flowViewModel.step != .interpretation {
            return
        }
        flowViewModel = ReadingFlowViewModel.makeDefault(entryContext: .spreadSelection)
    }

    private func makeComposerViewModel(for reading: Reading, reflectionQuestion: String) -> JournalComposerViewModel {
        let journalRepository = CoreDataJournalRepository(context: PersistenceController.shared.container.viewContext)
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
}
