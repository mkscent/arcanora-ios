//
//  EncyclopediaViewModel.swift
//  Arcanora
//
//  §7.7: three browse modes — Major Arcana, by suit, and search — over the full 78-card
//  set. Pure read/browse over file 02's content pipeline; no gating logic anywhere in this
//  feature (§13.2 — the encyclopedia is free in full, on every tier, deliberately).
//

import Combine
import Foundation

enum EncyclopediaBrowseMode: String, CaseIterable, Identifiable {
    case majorArcana = "Major Arcana"
    case bySuit = "By Suit"
    case search = "Search"
    var id: String { rawValue }
}

@MainActor
final class EncyclopediaViewModel: ObservableObject {
    @Published var browseMode: EncyclopediaBrowseMode = .majorArcana
    @Published var selectedSuit: String?
    @Published var searchQuery: String = "" {
        didSet { updateSearchResults() }
    }

    @Published private(set) var majorArcanaCards: [Card] = []
    @Published private(set) var suits: [String] = []
    @Published private(set) var searchResults: [Card] = []

    let deck: Deck
    private let contentRepository: ContentRepository
    private var allCards: [Card] = []
    private var minorArcanaCardsBySuit: [String: [Card]] = [:]

    init(deck: Deck, contentRepository: ContentRepository) {
        self.deck = deck
        self.contentRepository = contentRepository
    }

    func load() {
        guard let deckID = deck.id else { return }
        allCards = (try? contentRepository.cards(deckID: deckID)) ?? []

        majorArcanaCards = allCards.filter { $0.arcana == "major" }

        let minor = allCards.filter { $0.arcana == "minor" }
        minorArcanaCardsBySuit = Dictionary(grouping: minor, by: { $0.suit ?? "" })
        suits = minorArcanaCardsBySuit.keys.sorted()
        if selectedSuit == nil || !suits.contains(selectedSuit ?? "") {
            selectedSuit = suits.first
        }

        updateSearchResults()
    }

    var cardsForSelectedSuit: [Card] {
        guard let selectedSuit else { return [] }
        return minorArcanaCardsBySuit[selectedSuit] ?? []
    }

    private func updateSearchResults() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        searchResults = allCards.filter { ($0.name ?? "").localizedCaseInsensitiveContains(query) }
    }
}
