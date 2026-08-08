//
//  ReadingFlowView.swift
//  Arcanora
//
//  §7.4: the one shared flow for every spread type. Hosts all 4 screens (question framing,
//  draw, reveal, interpretation-with-actions — PRD's "step 5" actions render at the bottom
//  of the interpretation screen, not as a separate push) behind one `ReadingFlowViewModel`.
//

import CoreData
import SwiftUI

struct ReadingFlowView: View {
    @StateObject private var viewModel: ReadingFlowViewModel
    @StateObject private var modalCoordinator = ModalCoordinator()
    var onSaveToJournal: ((Reading, String) -> Void)?
    var onAskFollowUp: (() -> Void)?
    var onShare: (() -> Void)?
    var onPaywallTriggered: ((String) -> Void)?
    var onExit: (() -> Void)?

    @State private var paywallPlaceholderMessage: String?
    @State private var conversationViewModel: AIConversationSheetViewModel?

    init(
        viewModel: ReadingFlowViewModel,
        onSaveToJournal: ((Reading, String) -> Void)? = nil,
        onAskFollowUp: (() -> Void)? = nil,
        onShare: (() -> Void)? = nil,
        onPaywallTriggered: ((String) -> Void)? = nil,
        onExit: (() -> Void)? = nil
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onSaveToJournal = onSaveToJournal
        self.onAskFollowUp = onAskFollowUp
        self.onShare = onShare
        self.onPaywallTriggered = onPaywallTriggered
        self.onExit = onExit
    }

    var body: some View {
        NavigationStack {
            stepContent
                .toolbar {
                    if let onExit {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close", action: onExit)
                        }
                    }
                }
        }
        .onChange(of: viewModel.blockedByAllowance) { _, newValue in
            guard case .limitReached(let message) = newValue else { return }
            viewModel.blockedByAllowance = nil
            // §6.12: never stack a second modal on top of the AI conversation sheet — if
            // it's open, this trigger is simply dropped rather than queued. The two can't
            // actually collide today (this fires only at the question→draw gate, well
            // before the interpretation step the conversation sheet opens from), but the
            // coordinator makes that invariant explicit rather than accidental.
            guard modalCoordinator.present(.paywall) else { return }
            // File 16 owns the real paywall; this is only the trigger point (implementation
            // file 05 step 9) naming the specific limit hit.
            if let onPaywallTriggered {
                onPaywallTriggered(message)
                // The external caller owns that presentation's lifecycle, not this view —
                // release the slot immediately rather than holding it with no dismiss hook.
                modalCoordinator.dismiss(.paywall)
            } else {
                paywallPlaceholderMessage = message
            }
        }
        .sheet(item: Binding(
            get: { paywallPlaceholderMessage.map(PaywallPlaceholderItem.init) },
            set: { newValue in
                paywallPlaceholderMessage = newValue?.message
                if newValue == nil { modalCoordinator.dismiss(.paywall) }
            }
        )) { item in
            PaywallPlaceholderView(message: item.message)
        }
        .appSheet(
            item: $conversationViewModel,
            onDismiss: { modalCoordinator.dismiss(.aiConversation) }
        ) { conversationViewModel in
            AIConversationSheet(viewModel: conversationViewModel)
        }
    }

    private func presentConversationSheet() {
        guard modalCoordinator.present(.aiConversation) else { return }
        guard let built = viewModel.makeConversationViewModel() else {
            modalCoordinator.dismiss(.aiConversation)
            return
        }
        conversationViewModel = built
    }

    @ViewBuilder
    private var stepContent: some View {
        switch viewModel.step {
        case .question:
            QuestionFramingStepView(viewModel: viewModel)
        case .draw:
            DrawStepView(viewModel: viewModel)
        case .reveal:
            RevealStepView(viewModel: viewModel)
        case .interpretation:
            InterpretationStepView(
                viewModel: viewModel,
                onSaveToJournal: onSaveToJournal,
                onAskFollowUp: onAskFollowUp ?? presentConversationSheet,
                onShare: onShare,
                onPaywallTriggered: onPaywallTriggered
            )
        }
    }
}

private struct PaywallPlaceholderItem: Identifiable {
    let message: String
    var id: String { message }
}

private struct PaywallPlaceholderView: View {
    let message: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Spacing.space24) {
            Text(message)
                .font(.bodyRead)
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.center)
            Text("The subscription screen is coming in a future update.")
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
            SecondaryButton(title: "Close") { dismiss() }
        }
        .padding(Spacing.screenMargin)
        .presentationDetents([.medium])
        .background(Color.surfaceRaised)
    }
}

// MARK: - Convenience construction

extension ReadingFlowView {
    /// Builds a fully-wired flow from the default persistence stack, for callers (Home,
    /// Read tab) that don't need custom dependencies. Returns `nil` if content hasn't been
    /// loaded yet (file 02) — callers should already guard against that earlier in launch.
    init?(
        entryContext: ReadingFlowEntryContext,
        isExemptFromAllowance: Bool = false,
        onSaveToJournal: ((Reading, String) -> Void)? = nil,
        onAskFollowUp: (() -> Void)? = nil,
        onShare: (() -> Void)? = nil,
        onPaywallTriggered: ((String) -> Void)? = nil,
        onExit: (() -> Void)? = nil
    ) {
        guard let viewModel = ReadingFlowViewModel.makeDefault(
            entryContext: entryContext,
            isExemptFromAllowance: isExemptFromAllowance
        ) else {
            return nil
        }

        self.init(
            viewModel: viewModel,
            onSaveToJournal: onSaveToJournal,
            onAskFollowUp: onAskFollowUp,
            onShare: onShare,
            onPaywallTriggered: onPaywallTriggered,
            onExit: onExit
        )
    }
}

extension ReadingFlowViewModel {
    /// Builds a fully-wired view model from the default persistence stack. Shared by
    /// `ReadingFlowView`'s convenience init and file 07's onboarding step 5, which needs
    /// direct access to the view model (not just the view) to observe `step` and know when
    /// the — not skippable, no close button — first reading has reached interpretation.
    static func makeDefault(
        entryContext: ReadingFlowEntryContext,
        isExemptFromAllowance: Bool = false
    ) -> ReadingFlowViewModel? {
        let context = PersistenceController.shared.container.viewContext
        let contentRepository = CoreDataContentRepository(context: context)
        guard let deck = try? contentRepository.defaultDeck() else { return nil }
        let spreads = (try? contentRepository.spreads()) ?? []

        let readingRepository = CoreDataReadingRepository(context: context)
        let journalRepository = CoreDataJournalRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        let profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        let preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        let subscriptionStatus = CoreDataSubscriptionStatusProvider(userRepository: userRepository)
        let entitlementGate = ReadingFlowEntitlementGate(readingRepository: readingRepository, subscriptionStatus: subscriptionStatus)
        let drawEngine = DrawEngine(readingRepository: readingRepository, preferencesRepository: preferencesRepository)
        let contextBuilder = AIContextBuilder(
            readingRepository: readingRepository,
            journalRepository: journalRepository,
            profileRepository: profileRepository,
            preferencesRepository: preferencesRepository,
            contentRepository: contentRepository,
            deck: deck
        )
        let networkStatus = NetworkStatusMonitor()
        networkStatus.beginMonitoring()
        let aiConversationRepository = CoreDataAIConversationRepository(context: context)

        return ReadingFlowViewModel(
            entryContext: entryContext,
            deck: deck,
            availableSpreads: spreads,
            drawEngine: drawEngine,
            contentRepository: contentRepository,
            entitlementGate: entitlementGate,
            aiClient: UnavailableAIInterpretationClient(),
            contextBuilder: contextBuilder,
            networkStatus: networkStatus,
            aiConversationRepository: aiConversationRepository,
            aiConversationClient: UnavailableAIConversationClient(),
            isExemptFromAllowance: isExemptFromAllowance
        )
    }
}
