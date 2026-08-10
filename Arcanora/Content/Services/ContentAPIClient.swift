//
//  ContentAPIClient.swift
//  Arcanora
//
//  Talks to the real backend Content API (file 09), live behind a development tunnel as of
//  this file. Endpoints are grouped by collection (cards/spreads/reflection-prompts); each
//  returns its full contents, or an all-or-nothing delta via `since=` — the live API has no
//  per-record fetch, so `ContentUpdateService` diffs per collection, not per manifest record.
//  See docs/api-reference.md §1 for the full contract.
//

import Foundation

struct CardMeaningsPage: Codable, Equatable {
    let cardContentVersion: String
    let cards: [CardMeaningPayload]
}

struct SpreadsPage: Codable, Equatable {
    let spreadsVersion: String
    let spreads: [SpreadPayload]
}

struct ReflectionPromptsPage: Codable, Equatable {
    let reflectionPromptsVersion: String
    let locale: String
    let prompts: [String]
}

protocol ContentAPIClient {
    func fetchManifest(locale: String) async throws -> ContentManifest
    /// `since`, when passed, must be the collection version (`CardMeaningsPage.cardContentVersion`)
    /// from a prior fetch — the server returns an empty `cards` array if nothing changed since
    /// then, or the full 78-record set otherwise (no partial deltas within the collection).
    func fetchCardMeanings(locale: String, since: String?) async throws -> CardMeaningsPage
    func fetchSpreads(since: String?) async throws -> SpreadsPage
    func fetchReflectionPrompts(locale: String, since: String?) async throws -> ReflectionPromptsPage
}

/// Talks to the real Content API over HTTPS.
final class RemoteContentAPIClient: ContentAPIClient {
    // Development tunnel for the live file 09 backend. Swap for the real deployed host once
    // one exists — everything below is written against the documented `/v1/content/*` shape,
    // not this specific host, so that swap should be the only thing that changes.
    static let defaultBaseURL = URL(string: "https://tijuana-dewclawed-shakia.ngrok-free.dev/v1/content/")!

    private let baseURL: URL
    private let session: URLSession

    init(baseURL: URL = RemoteContentAPIClient.defaultBaseURL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    func fetchManifest(locale: String) async throws -> ContentManifest {
        try await fetch("manifest", queryItems: [URLQueryItem(name: "locale", value: locale)])
    }

    func fetchCardMeanings(locale: String, since: String?) async throws -> CardMeaningsPage {
        try await fetch("cards", queryItems: [
            URLQueryItem(name: "locale", value: locale),
            since.map { URLQueryItem(name: "since", value: $0) },
        ].compactMap { $0 })
    }

    func fetchSpreads(since: String?) async throws -> SpreadsPage {
        try await fetch("spreads", queryItems: [since.map { URLQueryItem(name: "since", value: $0) }].compactMap { $0 })
    }

    func fetchReflectionPrompts(locale: String, since: String?) async throws -> ReflectionPromptsPage {
        try await fetch("reflection-prompts", queryItems: [
            URLQueryItem(name: "locale", value: locale),
            since.map { URLQueryItem(name: "since", value: $0) },
        ].compactMap { $0 })
    }

    private func fetch<T: Decodable>(_ path: String, queryItems: [URLQueryItem]) async throws -> T {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        let (data, _) = try await session.data(from: components.url!)
        return try JSONDecoder().decode(T.self, from: data)
    }
}
