//
//  SpreadPayload.swift
//  Arcanora
//
//  Spreads are data, not code (§8.3) — this is what lets file 03's engine, and any future
//  custom spread (V1.1), ship without a release.
//

import Foundation

struct SpreadPositionPayload: Codable, Equatable {
    let index: Int
    let label: String
}

struct SpreadPayload: Codable, Equatable {
    let id: String
    let name: String
    let cardCount: Int
    let sortOrder: Int
    let positions: [SpreadPositionPayload]
}
