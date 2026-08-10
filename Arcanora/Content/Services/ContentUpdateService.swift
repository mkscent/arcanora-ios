//
//  ContentUpdateService.swift
//  Arcanora
//
//  Runs on launch (and can be called periodically) to fetch a version manifest from the
//  Content API and download only the *collections* that changed — never a collection whose
//  version is already applied. New locales or decks ship this way with no app release
//  (§18.4). Uses `ContentLoader.applyCardMeanings(_:)` etc. so a delta update and the initial
//  bundled load can never disagree about what a record means.
//
//  Delta granularity is per collection (all 78 card meanings, all spreads, or all reflection
//  prompts), not per individual record — the live Content API has no per-record fetch, only
//  `since=<collectionVersion>` on each bulk endpoint, which returns nothing if unchanged or
//  the whole collection if anything in it changed. A single edited card meaning therefore
//  re-downloads all 78, but an untouched collection costs zero requests.
//

import CoreData
import Foundation

struct ContentUpdateSummary: Equatable {
    let recordsInManifest: Int
    let recordsUpdated: Int
    let bytesDownloaded: Int
}

final class ContentUpdateService {
    private let apiClient: ContentAPIClient
    private let loader: ContentLoader
    private let locale: String

    init(apiClient: ContentAPIClient, loader: ContentLoader, locale: String = "en") {
        self.apiClient = apiClient
        self.loader = loader
        self.locale = locale
    }

    @discardableResult
    func checkForUpdates() async throws -> ContentUpdateSummary {
        let manifest = try await apiClient.fetchManifest(locale: locale)
        let appliedVersions = ContentCollectionVersionStore.load()

        var recordsUpdated = 0
        var bytesDownloaded = 0
        var newlyApplied: [ContentCollectionVersionStore.Key: String] = [:]

        if appliedVersions[ContentCollectionVersionStore.Key.cardMeanings.rawValue] != manifest.cardContentVersion {
            let page = try await apiClient.fetchCardMeanings(
                locale: locale,
                since: appliedVersions[ContentCollectionVersionStore.Key.cardMeanings.rawValue]
            )
            if !page.cards.isEmpty {
                try loader.applyCardMeanings(page.cards)
                recordsUpdated += page.cards.count
                bytesDownloaded += (try? JSONEncoder().encode(page).count) ?? 0
            }
            newlyApplied[.cardMeanings] = page.cardContentVersion
        }

        if appliedVersions[ContentCollectionVersionStore.Key.spreads.rawValue] != manifest.spreadsVersion {
            let page = try await apiClient.fetchSpreads(
                since: appliedVersions[ContentCollectionVersionStore.Key.spreads.rawValue]
            )
            if !page.spreads.isEmpty {
                try loader.applySpreads(page.spreads)
                recordsUpdated += page.spreads.count
                bytesDownloaded += (try? JSONEncoder().encode(page).count) ?? 0
            }
            newlyApplied[.spreads] = page.spreadsVersion
        }

        if appliedVersions[ContentCollectionVersionStore.Key.reflectionPrompts.rawValue] != manifest.reflectionPromptsVersion {
            let page = try await apiClient.fetchReflectionPrompts(
                locale: locale,
                since: appliedVersions[ContentCollectionVersionStore.Key.reflectionPrompts.rawValue]
            )
            if !page.prompts.isEmpty {
                try loader.applyReflectionPrompts(
                    ReflectionPromptsPayload(locale: page.locale, prompts: page.prompts)
                )
                recordsUpdated += 1
                bytesDownloaded += (try? JSONEncoder().encode(page).count) ?? 0
            }
            newlyApplied[.reflectionPrompts] = page.reflectionPromptsVersion
        }

        if recordsUpdated > 0 {
            try loader.save()
        }
        ContentCollectionVersionStore.merge(newlyApplied)

        return ContentUpdateSummary(
            recordsInManifest: manifest.records.count,
            recordsUpdated: recordsUpdated,
            bytesDownloaded: bytesDownloaded
        )
    }
}
