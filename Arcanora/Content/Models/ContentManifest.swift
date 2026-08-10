//
//  ContentManifest.swift
//  Arcanora
//
//  The versioned manifest that makes content updates deliverable over-the-air without an
//  app release (§16.1, §18.4): a flat list of records, each independently versioned, so
//  ContentUpdateService can diff against what's already applied and fetch only what
//  changed — never the full 78-card set for one changed meaning.
//

import Foundation

struct ContentManifest: Codable, Equatable {
    let contentVersion: String
    let locale: String
    let deckSlug: String
    /// Per-collection version — what `ContentUpdateService` diffs against for the
    /// `/v1/content/cards` bulk endpoint, since the live API has no per-record fetch.
    let cardContentVersion: String
    let spreadsVersion: String
    let reflectionPromptsVersion: String
    let crisisResourcesVersion: String
    let records: [ContentManifestRecord]
}

struct ContentManifestRecord: Codable, Equatable {
    enum RecordType: String, Codable {
        case deck
        case cards
        case spreads
        case cardMeaning
        case reflectionPrompts
    }

    let id: String
    let type: RecordType
    let version: String
    let path: String
}
