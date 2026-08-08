//
//  ContentIntegrityChecker.swift
//  Arcanora
//
//  Runs in debug builds / CI (§12.1, §6.11): every Card must have a CardMeaning for the
//  active locale, every field non-empty, every artworkDescription present. Passing against
//  the placeholder bundle proves the schema is complete even before real copy exists —
//  it does not prove the copy is any good, only that nothing is silently missing.
//

import CoreData
import Foundation

struct ContentIntegrityIssue: Equatable, CustomStringConvertible {
    let cardSlug: String
    let reason: String

    var description: String { "\(cardSlug): \(reason)" }
}

enum ContentIntegrityChecker {
    /// Deck names/identifiers must never read "Rider-Waite" — it's a registered trademark
    /// (§12.2); the underlying 1909 artwork being public domain does not license the name.
    private static let forbiddenDeckNameSubstring = "rider-waite"

    static func check(context: NSManagedObjectContext, locale: String = "en") throws -> [ContentIntegrityIssue] {
        var issues: [ContentIntegrityIssue] = []

        let deckRequest = Deck.fetchRequest()
        for deck in try context.fetch(deckRequest) {
            let name = deck.name ?? ""
            if name.lowercased().contains(forbiddenDeckNameSubstring) {
                issues.append(ContentIntegrityIssue(cardSlug: deck.slug ?? "(unknown deck)", reason: "deck name must not contain \"Rider-Waite\" — use \"Smith-Waite\" or \"classic 78-card tradition\" (§12.2)"))
            }
        }

        let cardRequest = Card.fetchRequest()
        cardRequest.sortDescriptors = [NSSortDescriptor(key: "sortOrder", ascending: true)]
        let cards = try context.fetch(cardRequest)

        for card in cards {
            let slug = card.slug ?? "(missing slug)"
            let meanings = (card.meanings as? Set<CardMeaning>) ?? []
            guard let meaning = meanings.first(where: { $0.locale == locale }) else {
                issues.append(ContentIntegrityIssue(cardSlug: slug, reason: "no CardMeaning for locale \"\(locale)\""))
                continue
            }

            let requiredFields: [(String, String?)] = [
                ("uprightMeaning", meaning.uprightMeaning),
                ("reversedMeaning", meaning.reversedMeaning),
                ("love", meaning.love),
                ("career", meaning.career),
                ("money", meaning.money),
                ("personalGrowth", meaning.personalGrowth),
                ("spirituality", meaning.spirituality),
                ("symbolism", meaning.symbolism),
                ("longDescription", meaning.longDescription),
                ("artworkDescription", meaning.artworkDescription),
                ("element", meaning.element),
                ("astrologicalAssociation", meaning.astrologicalAssociation),
                ("numerology", meaning.numerology),
            ]
            for (field, value) in requiredFields where (value ?? "").isEmpty {
                issues.append(ContentIntegrityIssue(cardSlug: slug, reason: "\(field) is empty"))
            }
            if meaning.keywords.isEmpty {
                issues.append(ContentIntegrityIssue(cardSlug: slug, reason: "keywords is empty"))
            }
        }

        return issues
    }
}
