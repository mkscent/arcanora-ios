//
//  CardMeaningPayload.swift
//  Arcanora
//
//  Decodes 1:1 against CardContent.schema.json / the CardMeaning entity (file 01).
//  Every field is required — the schema has no gaps even before real content exists.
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
}
