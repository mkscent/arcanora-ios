//
//  ShareCardRenderer.swift
//  Arcanora
//
//  File 20 step 4: renders `ShareCardPosterView` to a `UIImage` entirely on-device via
//  `ImageRenderer` — same on-device-only export precedent `OnDeviceJournalExportService`
//  (file 13) already set for journal PDFs; a share image never touches a network call
//  either.
//

import SwiftUI
import UIKit

protocol ShareCardRendering {
    func renderImage(content: ShareCardContent) -> UIImage?
}

struct OnDeviceShareCardRenderer: ShareCardRendering {
    func renderImage(content: ShareCardContent) -> UIImage? {
        // Pinned to dark regardless of the device's system appearance — this is a
        // branded graphic posted outside the app, not an in-app screen, so it should
        // look the same for every viewer rather than following light/dark mode.
        let renderer = ImageRenderer(content: ShareCardPosterView(content: content).environment(\.colorScheme, .dark))
        renderer.scale = 2
        return renderer.uiImage
    }
}
