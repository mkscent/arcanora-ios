//
//  CardArtworkResolver.swift
//  Arcanora
//
//  Bridges a Card's `imageAssetName` to a renderable SwiftUI `Image` for `CardFaceView`
//  (file 00): bundled asset catalog artwork first, then delta-downloaded artwork from
//  `ArtworkCache`, then a placeholder so a missing asset degrades visibly instead of
//  crashing — real for every card once [DECISION D-5] resolves, placeholder-safe until then.
//

import SwiftUI
import UIKit

enum CardArtworkResolver {
    static func image(assetName: String?, cache: ArtworkCache = .shared, bundle: Bundle = .main) -> Image {
        guard let assetName else { return placeholder }

        if UIImage(named: assetName, in: bundle, compatibleWith: nil) != nil {
            return Image(assetName, bundle: bundle)
        }

        if let data = cache.cachedData(forAssetName: assetName), let uiImage = UIImage(data: data) {
            return Image(uiImage: uiImage)
        }

        return placeholder
    }

    private static let placeholder = Image(systemName: "moon.stars")
}
