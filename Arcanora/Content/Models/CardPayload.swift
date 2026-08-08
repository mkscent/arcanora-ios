//
//  CardPayload.swift
//  Arcanora
//
//  The 78-card catalog: structural data (name, arcana, suit, number) that rarely changes,
//  separate from CardMeaningPayload's prose so the two update independently.
//

import Foundation

struct CardPayload: Codable, Equatable {
    let slug: String
    let deckID: String
    let name: String
    let arcana: String
    let suit: String?
    let number: Int
    let sortOrder: Int
    let imageAssetName: String
}
