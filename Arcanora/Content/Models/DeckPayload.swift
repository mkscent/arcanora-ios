//
//  DeckPayload.swift
//  Arcanora
//

import Foundation

struct DeckPayload: Codable, Equatable {
    let id: String
    let name: String
    let isDefault: Bool
    let cardBackAssetName: String
    let releaseVersion: String
}
