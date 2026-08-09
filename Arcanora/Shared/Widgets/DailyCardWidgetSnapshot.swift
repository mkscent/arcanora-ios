//
//  DailyCardWidgetSnapshot.swift
//  Arcanora
//
//  File 20 step 3: WidgetKit extensions run in their own sandboxed process — spinning up
//  `NSPersistentCloudKitContainer` there too would mean two processes independently
//  mirroring the same CloudKit zone, which Apple's own guidance warns against. This file
//  takes the brief's explicitly-sanctioned alternative instead: "a lightweight shared
//  cache written by the main app specifically for widget consumption." The main app is the
//  only writer; the widget extension is a read-only consumer. Shared between both targets
//  (this file compiles into both `Arcanora` and `ArcanoraWidgets`), so it has zero
//  dependency on Core Data, UIKit rendering, or anything else not available/appropriate in
//  a widget's constrained sandbox — plain Foundation only.
//

import Foundation

struct DailyCardWidgetSnapshot: Codable, Equatable {
    /// Whether today's Daily Card has been drawn yet (local calendar day, matching
    /// `DrawEngine.localDateString`).
    var isDrawn: Bool
    var cardName: String?
    var isReversed: Bool
    /// A single line — the same traditional-meaning snippet Home's own Daily Card module
    /// shows, never AI-generated text (§9.2's consent boundary doesn't apply to a widget
    /// that can't gate anything, so this snapshot only ever carries traditional/authored
    /// content).
    var traditionalMeaningSnippet: String?
    /// File 20 step 7: widgets are premium-only. The widget can't call `EntitlementGate`
    /// (no Core Data access), so the main app resolves this once and writes it here.
    var isPremium: Bool
    var updatedAt: Date

    static let undrawn = DailyCardWidgetSnapshot(
        isDrawn: false, cardName: nil, isReversed: false,
        traditionalMeaningSnippet: nil, isPremium: false, updatedAt: .distantPast
    )
}

enum WidgetSharing {
    /// Registered as an App Group capability on both the `Arcanora` and `ArcanoraWidgets`
    /// targets. TODO: this must be created for real in the Apple Developer portal under
    /// team WXU87WZ569 before this can run on a physical device or ship — the simulator
    /// does not require portal registration, so local builds/tests work today regardless
    /// (same caveat class as `ArcanoraApp.swift`'s RevenueCat placeholder API key).
    static let appGroupIdentifier = "group.com.proodolabs.ios.Arcanora"
    /// The `kind` string both `DailyCardWidget`'s `WidgetConfiguration` and the main app's
    /// `WidgetCenter.reloadTimelines(ofKind:)` call must agree on.
    static let dailyCardWidgetKind = "DailyCardWidget"

    private static let snapshotFileName = "daily-card-widget-snapshot.json"
    /// Read by the widget via `UIImage(contentsOfFile:)` — a plain file, not an asset
    /// catalog entry, since the widget extension never bundles the 78-card art set (see
    /// `DailyCardWidgetImageRenderer`'s header comment for why).
    static let cardImageFileName = "daily-card-widget-artwork.png"

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    static var cardImageURL: URL? {
        containerURL?.appendingPathComponent(cardImageFileName)
    }

    static func readSnapshot() -> DailyCardWidgetSnapshot {
        guard
            let url = containerURL?.appendingPathComponent(snapshotFileName),
            let data = try? Data(contentsOf: url),
            let snapshot = try? JSONDecoder.widgetSnapshot.decode(DailyCardWidgetSnapshot.self, from: data)
        else {
            return .undrawn
        }
        return snapshot
    }

    /// The main app's only write path — never called from the widget extension.
    static func writeSnapshot(_ snapshot: DailyCardWidgetSnapshot) {
        guard
            let url = containerURL?.appendingPathComponent(snapshotFileName),
            let data = try? JSONEncoder.widgetSnapshot.encode(snapshot)
        else {
            return
        }
        try? data.write(to: url, options: .atomic)
    }
}

private extension JSONEncoder {
    static let widgetSnapshot: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
}

private extension JSONDecoder {
    static let widgetSnapshot: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
