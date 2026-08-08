//
//  ContentAPIClient.swift
//  Arcanora
//
//  Abstracts the backend Content API (file 09, not yet built) so ContentUpdateService can
//  be written, exercised, and tested against a fixture today. `RemoteContentAPIClient`
//  below is the eventual real implementation; only its base URL needs to change once file
//  09 ships.
//

import Foundation

protocol ContentAPIClient {
    func fetchManifest() async throws -> ContentManifest
    func fetchRecordData(at path: String) async throws -> Data
}

/// Talks to the real Content API over HTTPS. Unused until file 09 exists — nothing in the
/// app calls this yet, so the placeholder base URL never actually gets a network request.
final class RemoteContentAPIClient: ContentAPIClient {
    // TODO(file 09): replace with the real Content API base URL once the backend ships.
    // `.invalid` is the RFC 2606 reserved TLD for placeholder addresses that must never
    // resolve, so this can't be mistaken for a live endpoint before then.
    static let defaultBaseURL = URL(string: "https://content.arcanora.invalid/v1/")!

    private let baseURL: URL
    private let session: URLSession

    init(baseURL: URL = RemoteContentAPIClient.defaultBaseURL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    func fetchManifest() async throws -> ContentManifest {
        let (data, _) = try await session.data(from: baseURL.appendingPathComponent("manifest.json"))
        return try JSONDecoder().decode(ContentManifest.self, from: data)
    }

    func fetchRecordData(at path: String) async throws -> Data {
        let (data, _) = try await session.data(from: baseURL.appendingPathComponent(path))
        return data
    }
}
