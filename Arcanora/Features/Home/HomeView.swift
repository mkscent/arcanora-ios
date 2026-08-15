//
//  HomeView.swift
//  Arcanora
//
//  §7.3: sections render top-to-bottom in exactly this order — order encodes priority.
//  Greeting → Daily Card module → Quick actions → Continue (conditional) → Recent reading
//  → Insight preview. Visual language matches the Home.png reference: a tan "card of the
//  day" module with polarity/arcana badges, icon-topped quick actions, a real day-streak
//  badge, and a readings-progress bar — every number on this screen is real, derived state
//  (§7.3/§10.3's own rule: never a fabricated statistic).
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
    @State private var isPresentingDrawTypePicker = false
    @State private var drawTypePickerInitialSelection: DrawType = .singleCard

    private let oneCardSpread: Spread?
    private let threeCardSpread: Spread?

    init(viewModel: HomeViewModel, oneCardSpread: Spread?, threeCardSpread: Spread?) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.oneCardSpread = oneCardSpread
        self.threeCardSpread = threeCardSpread
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space24) {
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
        .screenBackdrop()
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
        .sheet(isPresented: $isPresentingDrawTypePicker) {
            DrawTypePickerSheet(
                selection: drawTypePickerInitialSelection,
                isDailyCardDrawn: isDailyCardDrawn,
                onConfirm: handleDrawTypeConfirmed
            )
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

    private var isDailyCardDrawn: Bool {
        if case .drawn = viewModel.dailyCardState { return true }
        return false
    }

    private func openDrawTypePicker(_ initialSelection: DrawType) {
        drawTypePickerInitialSelection = initialSelection
        isPresentingDrawTypePicker = true
    }

    private func handleDrawTypeConfirmed(_ drawType: DrawType) {
        switch drawType {
        case .dailyCard:
            if case .drawn(let reading, _, _) = viewModel.dailyCardState {
                present(.resume(reading))
            } else {
                present(.dailyCard)
            }
        case .singleCard:
            guard let oneCardSpread else { return }
            present(.presetSpread(oneCardSpread))
        case .threeCard:
            guard let threeCardSpread else { return }
            present(.presetSpread(threeCardSpread))
        case .askQuestion:
            present(.spreadSelection)
        }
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
        HStack(alignment: .top, spacing: Spacing.space12) {
            VStack(alignment: .leading, spacing: Spacing.space4) {
                Text(viewModel.greeting)
                    .font(.title1)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.textPrimary)
                Text(Self.headerDateFormatter.string(from: Date()))
                    .overlineStyle()
                    .foregroundStyle(Color.textTertiary)
            }
            Spacer(minLength: Spacing.space12)
            // A real streak, not a placeholder — zero simply doesn't render a badge.
            if viewModel.dailyCardStreak > 0 {
                streakBadge
            }
        }
    }

    private var streakBadge: some View {
        HStack(spacing: Spacing.space4) {
            Image(systemName: "sun.max.fill")
            Text("\(viewModel.dailyCardStreak) days in a row")
        }
        .font(.caption)
        .fontWeight(.semibold)
        .foregroundStyle(Color.accentSageText)
        .padding(.horizontal, Spacing.space12)
        .padding(.vertical, Spacing.space8)
        .glassSurface(tint: Color.accentSage, fallback: Color.accentSage, in: Capsule())
        .fixedSize()
    }

    private static let headerDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMMM"
        return formatter
    }()

    // MARK: - Daily Card module

    @ViewBuilder
    private var dailyCardModule: some View {
        switch viewModel.dailyCardState {
        case .loading:
            dailyCardContainer {
                CardBackView().frame(width: 110)
                VStack(alignment: .leading, spacing: Spacing.space8) {
                    Text("Card of the day").overlineStyle().foregroundStyle(Color.accentGoldText)
                    Text("Loading…")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(Color.textPrimary)
                }
            }
            .redacted(reason: .placeholder)

        case .undrawn:
            VStack(spacing: Spacing.space16) {
                dailyCardContainer {
                    CardBackView().frame(width: 110)
                    VStack(alignment: .leading, spacing: Spacing.space8) {
                        Text("Card of the day").overlineStyle().foregroundStyle(Color.accentGoldText)
                        Text("Ready when you are")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundStyle(Color.textPrimary)
                        Text(Self.todayDateFormatter.string(from: Date()))
                            .font(.bodyUI)
                            .foregroundStyle(Color.textSecondary)
                    }
                }
                PrimaryButton(title: "Draw today's card", showsArrow: true) {
                    present(.dailyCard)
                }
            }

        case .drawn(let reading, let readingCard, let snippet):
            VStack(spacing: Spacing.space16) {
                dailyCardContainer {
                    CardFaceView(
                        artwork: CardArtworkResolver.image(assetName: readingCard.card?.imageAssetName),
                        isReversed: readingCard.isReversed,
                        name: readingCard.card?.name,
                        artworkDescription: viewModel.meaning(for: readingCard)?.artworkDescription
                    )
                    .frame(width: 110)

                    VStack(alignment: .leading, spacing: Spacing.space8) {
                        Text("Card of the day").overlineStyle().foregroundStyle(Color.accentGoldText)
                        Text(readingCard.card?.name ?? "")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundStyle(Color.textPrimary)
                            .accessibilityHidden(true)
                        HStack(spacing: Spacing.space8) {
                            polarityBadge(isReversed: readingCard.isReversed)
                            if let card = readingCard.card {
                                arcanaBadge(for: card)
                            }
                        }
                        Text(snippet)
                            .font(.bodyUI)
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(4)
                        TextButton(title: "Read the full pull →") {
                            present(.resume(reading))
                        }
                    }
                }
                PrimaryButton(title: "Continue reflecting", showsArrow: true) {
                    present(.resume(reading))
                }
            }
        }
    }

    private func dailyCardContainer(@ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .top, spacing: Spacing.space16) {
            content()
        }
        .padding(Spacing.space16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(fallback: Color.surfaceOption, in: RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous))
    }

    private func polarityBadge(isReversed: Bool) -> some View {
        Text(isReversed ? "Reversed" : "Upright")
            .font(.caption)
            .foregroundStyle(Color.accentGoldText)
            .padding(.horizontal, Spacing.space12)
            .padding(.vertical, Spacing.space4)
            .glassSurface(fallback: Color.surfaceOptionSelected, in: Capsule())
    }

    private func arcanaBadge(for card: Card) -> some View {
        Text(card.arcanaLabel)
            .font(.caption)
            .foregroundStyle(Color.accentSageText)
            .padding(.horizontal, Spacing.space12)
            .padding(.vertical, Spacing.space4)
            .glassSurface(tint: Color.accentSage, fallback: Color.accentSage, in: Capsule())
    }

    private static let todayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        return formatter
    }()

    // MARK: - Draw something new (screens.png panel 01)

    private var quickActionsRow: some View {
        VStack(alignment: .leading, spacing: Spacing.space12) {
            Text("Draw something new")
                .overlineStyle()
                .foregroundStyle(Color.textTertiary)

            glassGroup {
                HStack(spacing: Spacing.space12) {
                    drawOptionCard(
                        title: "Single card",
                        subtitle: "One clear read",
                        systemImage: "rectangle.portrait"
                    ) {
                        openDrawTypePicker(.singleCard)
                    }
                    drawOptionCard(
                        title: "Three card",
                        subtitle: "Past, present, next",
                        systemImage: "rectangle.split.3x1"
                    ) {
                        openDrawTypePicker(.threeCard)
                    }
                }
            }

            askQuestionRow
        }
    }

    private func drawOptionCard(title: String, subtitle: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.space8) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(Color.accentGold)
                Text(title)
                    .font(.bodyUI)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.textPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.space16)
            .glassSurface(fallback: Color.surfaceCard, in: RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous)
                    .strokeBorder(Color.surfaceHairline, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private var askQuestionRow: some View {
        Button {
            openDrawTypePicker(.askQuestion)
        } label: {
            HStack(spacing: Spacing.space12) {
                ZStack {
                    Circle().fill(Color.accentGold.opacity(0.15))
                    Image(systemName: "questionmark.circle")
                        .foregroundStyle(Color.accentGold)
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: Spacing.space4) {
                    Text("Ask a question")
                        .font(.bodyUI)
                        .fontWeight(.bold)
                        .foregroundStyle(Color.textPrimary)
                    Text("Type it out, then pull for it")
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                }
                Spacer()
            }
            .padding(Spacing.space16)
            .frame(minHeight: Geometry.minTouchTarget)
            .glassSurface(fallback: Color.surfaceOption, in: RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Continue / Recent reading (single-row cards, never a carousel — §7.3)

    private func continueRow(for reading: Reading) -> some View {
        infoRow(icon: "arrow.right.circle", overline: "Continue", title: reading.spreadNameSnapshot ?? "Reading", trailing: nil) {
            present(.resume(reading))
        }
    }

    private func recentReadingRow(for reading: Reading) -> some View {
        infoRow(
            icon: "clock",
            overline: "Recent reading",
            title: reading.spreadNameSnapshot ?? "Reading",
            trailing: reading.drawnAt.map(Self.relativeDateText(for:))
        ) {
            journalDetailTarget = reading
        }
    }

    private func infoRow(icon: String, overline: String, title: String, trailing: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.space12) {
                ZStack {
                    Circle().fill(Color.accentSage)
                    Image(systemName: icon).foregroundStyle(Color.accentSageText)
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: Spacing.space4) {
                    Text(overline).overlineStyle().foregroundStyle(Color.textTertiary)
                    Text(title).font(.bodyUI).fontWeight(.bold).foregroundStyle(Color.textPrimary)
                }
                Spacer()
                if let trailing {
                    Text(trailing).font(.bodyUI).foregroundStyle(Color.textSecondary)
                }
                Image(systemName: "chevron.right").foregroundStyle(Color.textTertiary)
            }
            .padding(Spacing.space16)
            .frame(minHeight: Geometry.minTouchTarget)
            .glassSurface(fallback: Color.surfaceOption, in: RoundedRectangle(cornerRadius: Geometry.optionRowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private static func relativeDateText(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    // MARK: - Insight preview (P0: honest progress only, never a fabricated statistic)

    private var insightPreview: some View {
        VStack(alignment: .leading, spacing: Spacing.space8) {
            HStack {
                Text("Patterns appear after \(HomeViewModel.insightThreshold) readings")
                    .font(.caption)
                    .foregroundStyle(Color.textTertiary)
                Spacer()
                Text("\(min(viewModel.completedReadingCount, HomeViewModel.insightThreshold)) / \(HomeViewModel.insightThreshold)")
                    .font(.caption)
                    .foregroundStyle(Color.textSecondary)
            }
            InsightProgressBar(progress: Double(viewModel.completedReadingCount) / Double(HomeViewModel.insightThreshold))
        }
    }
}

private struct InsightProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.accentSage)
                Capsule()
                    .fill(Color.accentSageFill)
                    .frame(width: geometry.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 6)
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
