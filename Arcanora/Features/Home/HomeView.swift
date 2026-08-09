//
//  HomeView.swift
//  Arcanora
//
//  §7.3: sections render top-to-bottom in exactly this order — order encodes priority.
//  Greeting → Daily Card module → Quick actions → Continue (conditional) → Recent reading
//  → Insight preview.
//

import CoreData
import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel: HomeViewModel
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var paywallPresenter: PaywallPresenter
    @EnvironmentObject private var deepLinkCoordinator: DeepLinkCoordinator

    @State private var isPresentingFlow = false
    @State private var flowEntryContext: ReadingFlowEntryContext = .dailyCard
    @State private var composerReading: Reading?
    @State private var composerReflectionPrompt: String = ""
    @State private var journalDetailTarget: Reading?

    private let oneCardSpread: Spread?
    private let threeCardSpread: Spread?

    init(viewModel: HomeViewModel, oneCardSpread: Spread?, threeCardSpread: Spread?) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.oneCardSpread = oneCardSpread
        self.threeCardSpread = threeCardSpread
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space32) {
                greetingSection
                dailyCardModule
                quickActionsRow

                if let continueReading = viewModel.continueReading {
                    continueRow(for: continueReading)
                }

                if let recentReading = viewModel.recentReading {
                    recentReadingRow(for: recentReading)
                }

                insightPreview
            }
            .padding(.horizontal, Spacing.screenMargin)
            .padding(.vertical, Spacing.space24)
        }
        .background(Color.surfaceVoid.ignoresSafeArea())
        .onAppear {
            viewModel.refresh()
            handlePendingDeepLinkIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            viewModel.refresh()
        }
        .onChange(of: deepLinkCoordinator.pendingDeepLink) { _, _ in
            handlePendingDeepLinkIfNeeded()
        }
        .fullScreenCover(isPresented: $isPresentingFlow) {
            presentedFlow
        }
        .appSheet(item: $composerReading) { reading in
            JournalComposerSheet(
                viewModel: makeComposerViewModel(for: reading, reflectionQuestion: composerReflectionPrompt),
                onSaved: { _ in viewModel.refresh() }
            )
        }
        .sheet(item: $journalDetailTarget) { reading in
            NavigationStack {
                JournalEntryDetailView(
                    viewModel: JournalEntryDetailViewModel(reading: reading, journalRepository: makeJournalRepository(), contentRepository: makeContentRepository()),
                    journalRepository: makeJournalRepository()
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { journalDetailTarget = nil }
                    }
                }
            }
        }
    }

    private func makeJournalRepository() -> JournalRepository {
        CoreDataJournalRepository(context: PersistenceController.shared.container.viewContext)
    }

    private func makeContentRepository() -> ContentRepository {
        CoreDataContentRepository(context: PersistenceController.shared.container.viewContext)
    }

    private func makeComposerViewModel(for reading: Reading, reflectionQuestion: String) -> JournalComposerViewModel {
        let journalRepository = makeJournalRepository()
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

    @ViewBuilder
    private var presentedFlow: some View {
        if let flowView = ReadingFlowView(
            entryContext: flowEntryContext,
            onSaveToJournal: { reading, prompt in
                composerReflectionPrompt = prompt
                composerReading = reading
            },
            onPaywallTriggered: { message in
                _ = paywallPresenter.present(.limitReached(message: message))
            },
            onExit: {
                isPresentingFlow = false
                viewModel.refresh()
            }
        ) {
            flowView
        } else {
            VStack(spacing: Spacing.space16) {
                Text("Getting things ready…")
                    .font(.bodyRead)
                    .foregroundStyle(Color.textSecondary)
                SecondaryButton(title: "Close") { isPresentingFlow = false }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.surfaceVoid.ignoresSafeArea())
        }
    }

    private func present(_ context: ReadingFlowEntryContext) {
        flowEntryContext = context
        isPresentingFlow = true
    }

    /// File 20 step 2: reuses whichever of the Daily Card module's own two entry points
    /// (`.dailyCard` to draw, `.resume` to reopen what's already drawn) its own button
    /// would use for the current state — never a second, widget-only entry point.
    private func handlePendingDeepLinkIfNeeded() {
        guard let deepLink = deepLinkCoordinator.consumePendingDeepLink() else { return }
        switch deepLink {
        case .dailyCard:
            if case .drawn(let reading, _, _) = viewModel.dailyCardState {
                present(.resume(reading))
            } else {
                present(.dailyCard)
            }
        case .paywall:
            // Handled entirely in `ContentView.onOpenURL` (opens the paywall directly,
            // never reaches `deepLinkCoordinator.pendingDeepLink`) — unreachable here.
            break
        }
    }

    // MARK: - Greeting

    private var greetingSection: some View {
        Text(viewModel.greeting)
            .font(.title1)
            .foregroundStyle(Color.textPrimary)
    }

    // MARK: - Daily Card module (~55% of the viewport)

    @ViewBuilder
    private var dailyCardModule: some View {
        VStack(spacing: Spacing.space16) {
            switch viewModel.dailyCardState {
            case .loading:
                CardBackView()
                    .frame(maxWidth: 240)
                    .redacted(reason: .placeholder)

            case .undrawn:
                CardBackView()
                    .frame(maxWidth: 240)
                Text(Self.todayDateFormatter.string(from: Date()))
                    .font(.caption)
                    .foregroundStyle(Color.textTertiary)
                PrimaryButton(title: "Draw today's card") {
                    present(.dailyCard)
                }
            case .drawn(let reading, let readingCard, let snippet):
                CardFaceView(
                    artwork: CardArtworkResolver.image(assetName: readingCard.card?.imageAssetName),
                    isReversed: readingCard.isReversed,
                    name: readingCard.card?.name,
                    artworkDescription: viewModel.meaning(for: readingCard)?.artworkDescription
                )
                .frame(maxWidth: 160)
                Text(readingCard.card?.name ?? "")
                    .font(.title2)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityHidden(true)
                Text(snippet)
                    .font(.bodyRead)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                SecondaryButton(title: "Continue reflecting") {
                    present(.resume(reading))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .containerRelativeFrame(.vertical) { length, _ in length * 0.55 }
    }

    private static let todayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        return formatter
    }()

    // MARK: - Quick actions (no gold anywhere on this row — §7.3)

    private var quickActionsRow: some View {
        HStack(spacing: Spacing.space12) {
            SecondaryButton(title: "One Card") {
                guard let oneCardSpread else { return }
                present(.presetSpread(oneCardSpread))
            }
            SecondaryButton(title: "Three Card") {
                guard let threeCardSpread else { return }
                present(.presetSpread(threeCardSpread))
            }
            SecondaryButton(title: "Ask Tarot") {
                guard let oneCardSpread else { return }
                present(.presetSpread(oneCardSpread))
            }
        }
    }

    // MARK: - Continue

    private func continueRow(for reading: Reading) -> some View {
        Button {
            present(.resume(reading))
        } label: {
            HStack(spacing: Spacing.space12) {
                VStack(alignment: .leading, spacing: Spacing.space4) {
                    Text("Continue")
                        .overlineStyle()
                        .foregroundStyle(Color.textTertiary)
                    Text(reading.spreadNameSnapshot ?? "Reading")
                        .font(.bodyUI)
                        .foregroundStyle(Color.textPrimary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(Color.textTertiary)
            }
            .padding(Spacing.space16)
            .frame(minHeight: Geometry.minTouchTarget)
            .background(Color.surfaceCard)
            .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Recent reading (a single row, never a carousel — §7.3)

    private func recentReadingRow(for reading: Reading) -> some View {
        Button {
            journalDetailTarget = reading
        } label: {
            HStack(spacing: Spacing.space12) {
                VStack(alignment: .leading, spacing: Spacing.space4) {
                    Text("Recent reading")
                        .overlineStyle()
                        .foregroundStyle(Color.textTertiary)
                    Text(reading.spreadNameSnapshot ?? "Reading")
                        .font(.bodyUI)
                        .foregroundStyle(Color.textPrimary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(Color.textTertiary)
            }
            .padding(Spacing.space16)
            .frame(minHeight: Geometry.minTouchTarget)
            .background(Color.surfaceCard)
            .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Insight preview (P0: honest progress line only, never a fabricated statistic)

    private var insightPreview: some View {
        Text(viewModel.insightProgressText)
            .font(.caption)
            .foregroundStyle(Color.textTertiary)
    }
}

// MARK: - Convenience construction

extension HomeView {
    /// Builds Home from the default persistence stack. Returns `nil` only if bundled
    /// content (file 02) somehow hasn't loaded — which `ArcanoraApp` guarantees happens
    /// synchronously before any tab is shown, so this is a defensive guard, not an
    /// expected path.
    init?() {
        let context = PersistenceController.shared.container.viewContext
        let contentRepository = CoreDataContentRepository(context: context)
        guard let deck = try? contentRepository.defaultDeck() else { return nil }

        let readingRepository = CoreDataReadingRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        let profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        let subscriptionStatus = CoreDataSubscriptionStatusProvider(userRepository: userRepository)

        let viewModel = HomeViewModel(
            readingRepository: readingRepository,
            profileRepository: profileRepository,
            contentRepository: contentRepository,
            subscriptionStatus: subscriptionStatus,
            deck: deck
        )

        self.init(
            viewModel: viewModel,
            oneCardSpread: try? contentRepository.spread(slug: "one-card"),
            threeCardSpread: try? contentRepository.spread(slug: "past-present-future")
        )
    }
}

#Preview {
    if let homeView = HomeView() {
        homeView
    } else {
        Text("Content not loaded")
    }
}
