//
//  CardMeaningPayload.swift
//  Arcanora
//
//  Decodes 1:1 against CardContent.schema.json / the CardMeaning entity (file 01).
//  Every field is required — the schema has no gaps even before real content exists.
//
//  `cardID`/`deckID` accept **either** key spelling on decode — the bundled fixture JSON
//  (`Content/Bundled/v0/meanings/...`) was authored against this file's original
//  `cardID`/`deckID` keys, but the live Content API backend (file 09) was confirmed to
//  serve `cardId`/`deckId` instead (checked directly against its OpenAPI spec and a live
//  `/v1/content/cards` response — docs/api-reference.md's samples still show the old
//  casing and need updating to match). Encoding always emits the canonical `cardID`/
//  `deckID` form used everywhere else in this codebase, so nothing downstream of decode
//  needs to know which spelling arrived on the wire.
//

import Foundation

struct CardMeaningPayload: Codable, Equatable {
    let cardID: String
    let deckID: String
    let locale: String
    let keywords: [String]
    let uprightMeaning: String
    let reversedMeaning: String
    let love: String
    let career: String
    let money: String
    let personalGrowth: String
    let spirituality: String
    let symbolism: String
    let longDescription: String
    let artworkDescription: String
    let element: String
    let astrologicalAssociation: String
    let numerology: String
    let relatedCards: [String]

    init(
        cardID: String, deckID: String, locale: String, keywords: [String],
        uprightMeaning: String, reversedMeaning: String, love: String, career: String,
        money: String, personalGrowth: String, spirituality: String, symbolism: String,
        longDescription: String, artworkDescription: String, element: String,
        astrologicalAssociation: String, numerology: String, relatedCards: [String]
    ) {
        self.cardID = cardID
        self.deckID = deckID
        self.locale = locale
        self.keywords = keywords
        self.uprightMeaning = uprightMeaning
        self.reversedMeaning = reversedMeaning
        self.love = love
        self.career = career
        self.money = money
        self.personalGrowth = personalGrowth
        self.spirituality = spirituality
        self.symbolism = symbolism
        self.longDescription = longDescription
        self.artworkDescription = artworkDescription
        self.element = element
        self.astrologicalAssociation = astrologicalAssociation
        self.numerology = numerology
        self.relatedCards = relatedCards
    }

    private enum CodingKeys: String, CodingKey {
        case cardID, deckID
        case cardIdAlt = "cardId", deckIdAlt = "deckId"
        case locale, keywords, uprightMeaning, reversedMeaning, love, career, money,
             personalGrowth, spirituality, symbolism, longDescription, artworkDescription,
             element, astrologicalAssociation, numerology, relatedCards
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cardID = try container.decodeIfPresent(String.self, forKey: .cardID)
            ?? container.decode(String.self, forKey: .cardIdAlt)
        deckID = try container.decodeIfPresent(String.self, forKey: .deckID)
            ?? container.decode(String.self, forKey: .deckIdAlt)
        locale = try container.decode(String.self, forKey: .locale)
        keywords = try container.decode([String].self, forKey: .keywords)
        uprightMeaning = try container.decode(String.self, forKey: .uprightMeaning)
        reversedMeaning = try container.decode(String.self, forKey: .reversedMeaning)
        love = try container.decode(String.self, forKey: .love)
        career = try container.decode(String.self, forKey: .career)
        money = try container.decode(String.self, forKey: .money)
        personalGrowth = try container.decode(String.self, forKey: .personalGrowth)
        spirituality = try container.decode(String.self, forKey: .spirituality)
        symbolism = try container.decode(String.self, forKey: .symbolism)
        longDescription = try container.decode(String.self, forKey: .longDescription)
        artworkDescription = try container.decode(String.self, forKey: .artworkDescription)
        element = try container.decode(String.self, forKey: .element)
        astrologicalAssociation = try container.decode(String.self, forKey: .astrologicalAssociation)
        numerology = try container.decode(String.self, forKey: .numerology)
        relatedCards = try container.decode([String].self, forKey: .relatedCards)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(cardID, forKey: .cardID)
        try container.encode(deckID, forKey: .deckID)
        try container.encode(locale, forKey: .locale)
        try container.encode(keywords, forKey: .keywords)
        try container.encode(uprightMeaning, forKey: .uprightMeaning)
        try container.encode(reversedMeaning, forKey: .reversedMeaning)
        try container.encode(love, forKey: .love)
        try container.encode(career, forKey: .career)
        try container.encode(money, forKey: .money)
        try container.encode(personalGrowth, forKey: .personalGrowth)
        try container.encode(spirituality, forKey: .spirituality)
        try container.encode(symbolism, forKey: .symbolism)
        try container.encode(longDescription, forKey: .longDescription)
        try container.encode(artworkDescription, forKey: .artworkDescription)
        try container.encode(element, forKey: .element)
        try container.encode(astrologicalAssociation, forKey: .astrologicalAssociation)
        try container.encode(numerology, forKey: .numerology)
        try container.encode(relatedCards, forKey: .relatedCards)
    }
}
