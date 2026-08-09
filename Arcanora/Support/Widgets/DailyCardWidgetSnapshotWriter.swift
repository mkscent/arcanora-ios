//
//  DailyCardWidgetSnapshotWriter.swift
//  Arcanora
//
//  File 20 step 3: the main app's only write path into the shared App Group cache — the
//  widget extension only ever reads (`DailyCardWidgetSnapshot.readSnapshot()`). Main-app
//  only (not compiled into `ArcanoraWidgets`): rendering the card face to a PNG needs
//  `CardArtworkResolver` (bundled + delta-downloaded artwork resolution, file 00/§12) and
//  `ImageRenderer`, neither of which the widget extension needs — it just loads whatever
//  PNG this already produced.
//

import CoreData
import SwiftUI
import WidgetKit

@MainActor
enum DailyCardWidgetSnapshotWriter {
    /// Called from `HomeViewModel.refreshDailyCardState()` (on appear + every
    /// foreground, matching Home's own refresh cadence) so the widget reflects a Daily
    /// Card drawn on another device and synced in without the user ever opening this app.
    static func write(
        dailyCardState: DailyCardHomeState,
        contentRepository: ContentRepository,
        deck: Deck,
        subscriptionStatus: SubscriptionStatusProviding
    ) {
        let isPremium = (try? subscriptionStatus.isPremium()) ?? false

        switch dailyCardState {
        case .loading:
            // Nothing changed — leave whatever snapshot already exists (most likely
            // yesterday's drawn state or undrawn) rather than flashing the widget to
            // undrawn for the brief instant Home itself is still loading.
            return

        case .undrawn:
            DailyCardWidgetSnapshot.undrawn.updatedIsPremium(isPremium).writeAndReload()

        case .drawn(_, let readingCard, let meaningSnippet):
            let snapshot = DailyCardWidgetSnapshot(
                isDrawn: true,
                cardName: readingCard.card?.name,
                isReversed: readingCard.isReversed,
                traditionalMeaningSnippet: meaningSnippet,
                isPremium: isPremium,
                updatedAt: Date()
            )
            renderAndWriteCardImage(for: readingCard)
            snapshot.writeAndReload()
        }
    }

    private static func renderAndWriteCardImage(for readingCard: ReadingCard) {
        guard let url = WidgetSharing.cardImageURL else { return }
        let artwork = CardArtworkResolver.image(assetName: readingCard.card?.imageAssetName)
        let content = CardFaceView(artwork: artwork, isReversed: readingCard.isReversed)
            .frame(width: 240, height: 240 * Geometry.cardAspectRatio)
            .background(Color.surfaceVoid)

        let renderer = ImageRenderer(content: content)
        renderer.scale = UIScreen.main.scale
        guard let data = renderer.uiImage?.pngData() else { return }
        try? data.write(to: url, options: .atomic)
    }
}

private extension DailyCardWidgetSnapshot {
    func updatedIsPremium(_ isPremium: Bool) -> DailyCardWidgetSnapshot {
        var copy = self
        copy.isPremium = isPremium
        copy.updatedAt = Date()
        return copy
    }

    func writeAndReload() {
        WidgetSharing.writeSnapshot(self)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSharing.dailyCardWidgetKind)
    }
}
