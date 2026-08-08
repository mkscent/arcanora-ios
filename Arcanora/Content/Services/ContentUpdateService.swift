//
//  ContentUpdateService.swift
//  Arcanora
//
//  Runs on launch (and can be called periodically) to fetch a version manifest from the
//  Content API and download only the records that changed — never the full 78-card set
//  for a single edited meaning. New locales or decks ship this way with no app release
//  (§18.4). Uses `ContentLoader.apply(record:data:)` so a delta update and the initial
//  bundled load can never disagree about what a record means.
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

    init(apiClient: ContentAPIClient, loader: ContentLoader) {
        self.apiClient = apiClient
        self.loader = loader
    }

    @discardableResult
    func checkForUpdates() async throws -> ContentUpdateSummary {
        let manifest = try await apiClient.fetchManifest()
        let appliedVersions = ContentRecordVersionStore.load()

        var newlyApplied: [String: String] = [:]
        var bytesDownloaded = 0

        for record in manifest.records {
            guard appliedVersions[record.id] != record.version else { continue }

            let data = try await apiClient.fetchRecordData(at: record.path)
            bytesDownloaded += data.count
            try loader.apply(record: record, data: data)
            newlyApplied[record.id] = record.version
        }

        if !newlyApplied.isEmpty {
            try loader.save()
        }
        ContentRecordVersionStore.merge(newlyApplied)

        return ContentUpdateSummary(
            recordsInManifest: manifest.records.count,
            recordsUpdated: newlyApplied.count,
            bytesDownloaded: bytesDownloaded
        )
    }
}
