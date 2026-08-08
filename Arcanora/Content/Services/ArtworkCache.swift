//
//  ArtworkCache.swift
//  Arcanora
//
//  Artwork is shared static content, not user data — it ships in the app bundle (the P0
//  78-card set) or downloads from the Content API/CDN as decks are added (§16.1). It never
//  syncs via CloudKit: `CKAsset` is reserved for artwork that would need to (none does in
//  P0), and storing shared static files in the user's private database would be both
//  wasteful of their iCloud quota and pointless, since it's identical for every user.
//
//  Downloaded delta-artwork is cached to disk here with a simple size-capped LRU. Bundled
//  P0 artwork lives directly in the asset catalog and never touches this cache at all —
//  see `CardArtworkResolver`.
//

import Foundation

final class ArtworkCache {
    static let shared = ArtworkCache()

    private let cacheDirectory: URL
    private let sizeCapBytes: Int
    private let fileManager: FileManager

    init(
        sizeCapBytes: Int = 200 * 1024 * 1024,
        fileManager: FileManager = .default,
        cacheDirectory: URL? = nil
    ) {
        self.sizeCapBytes = sizeCapBytes
        self.fileManager = fileManager
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.cacheDirectory = base.appendingPathComponent("ArtworkCache", isDirectory: true)
        }
        try? self.fileManager.createDirectory(at: self.cacheDirectory, withIntermediateDirectories: true)
    }

    func fileURL(forAssetName assetName: String) -> URL {
        cacheDirectory.appendingPathComponent(assetName)
    }

    func cachedData(forAssetName assetName: String) -> Data? {
        let url = fileURL(forAssetName: assetName)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        touch(url)
        return try? Data(contentsOf: url)
    }

    func store(_ data: Data, forAssetName assetName: String) throws {
        let url = fileURL(forAssetName: assetName)
        try data.write(to: url, options: .atomic)
        touch(url)
        enforceSizeCap()
    }

    /// Updates the file's modification date so it reads as most-recently-used —
    /// `enforceSizeCap` evicts the oldest modification dates first.
    private func touch(_ url: URL) {
        try? fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }

    private func enforceSizeCap() {
        guard
            let entries = try? fileManager.contentsOfDirectory(
                at: cacheDirectory,
                includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
            )
        else {
            return
        }

        let files = entries.compactMap { url -> (url: URL, size: Int, modified: Date)? in
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                  let size = values.fileSize
            else {
                return nil
            }
            return (url, size, values.contentModificationDate ?? .distantPast)
        }

        var totalSize = files.reduce(0) { $0 + $1.size }
        guard totalSize > sizeCapBytes else { return }

        for file in files.sorted(by: { $0.modified < $1.modified }) {
            guard totalSize > sizeCapBytes else { break }
            try? fileManager.removeItem(at: file.url)
            totalSize -= file.size
        }
    }
}
