//
//  DailyCardWidget.swift
//  ArcanoraWidgets
//
//  File 20 steps 1-2: Small (card face + name), Medium (card face + one interpretation
//  line), and Lock Screen (name only, `.accessoryRectangular`) — one `Widget` with all
//  three `supportedFamilies`, switching view on `\.widgetFamily`, matching the standard
//  WidgetKit pattern for a single-purpose widget with several sizes rather than three
//  separate `Widget` types.
//
//  Read-only consumer of `DailyCardWidgetSnapshot` (Arcanora/Shared/Widgets) — this
//  extension never touches Core Data/CloudKit itself (see that file's header comment for
//  why). Every tap deep-links back into the main app via `.widgetURL`, reusing file 05/06's
//  existing Daily Card entry point rather than building any reading logic here.
//

import SwiftUI
import WidgetKit

struct DailyCardTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: DailyCardWidgetSnapshot
}

struct DailyCardTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyCardTimelineEntry {
        DailyCardTimelineEntry(date: Date(), snapshot: .undrawn)
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyCardTimelineEntry) -> Void) {
        completion(DailyCardTimelineEntry(date: Date(), snapshot: WidgetSharing.readSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyCardTimelineEntry>) -> Void) {
        let entry = DailyCardTimelineEntry(date: Date(), snapshot: WidgetSharing.readSnapshot())
        // A single entry, refreshed opportunistically — the main app calls
        // `WidgetCenter.reloadTimelines(ofKind:)` the moment its own state actually
        // changes (file 20 step 3), so this periodic re-check only needs to catch a new
        // calendar day turning yesterday's drawn state stale if the app never reopens.
        let nextRefresh = Calendar.current.date(byAdding: .hour, value: 4, to: Date()) ?? Date().addingTimeInterval(4 * 60 * 60)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct DailyCardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSharing.dailyCardWidgetKind, provider: DailyCardTimelineProvider()) { entry in
            DailyCardWidgetView(snapshot: entry.snapshot)
                .containerBackground(WidgetColor.surfaceVoid, for: .widget)
        }
        .configurationDisplayName("Daily Card")
        .description("Today's tarot card, at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct DailyCardWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: DailyCardWidgetSnapshot

    var body: some View {
        Group {
            if !snapshot.isPremium {
                LockedDailyCardWidgetView(family: family)
            } else if !snapshot.isDrawn {
                UndrawnDailyCardWidgetView(family: family)
            } else {
                DrawnDailyCardWidgetView(snapshot: snapshot, family: family)
            }
        }
        .widgetURL(widgetURL)
    }

    private var widgetURL: URL? {
        snapshot.isPremium
            ? URL(string: "arcanora://daily-card")
            : URL(string: "arcanora://paywall")
    }
}

// MARK: - Locked (free tier, file 20 step 7)

private struct LockedDailyCardWidgetView: View {
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("Daily Card")
                    .font(.caption2)
                Text("Premium")
                    .font(.caption2.bold())
            }
        default:
            VStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .foregroundStyle(WidgetColor.textTertiary)
                Text("Widgets are a Premium feature")
                    .font(.caption)
                    .foregroundStyle(WidgetColor.textPrimary)
                    .multilineTextAlignment(.center)
            }
            .padding()
        }
    }
}

// MARK: - Undrawn (file 20 step 2)

private struct UndrawnDailyCardWidgetView: View {
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryRectangular:
            Text("Draw today's card")
                .font(.caption2)
        case .systemMedium:
            HStack(spacing: 12) {
                WidgetCardBack(size: 60)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today's card is waiting")
                        .font(.headline)
                        .foregroundStyle(WidgetColor.textPrimary)
                    Text("Tap to draw.")
                        .font(.caption)
                        .foregroundStyle(WidgetColor.textTertiary)
                }
                Spacer()
            }
            .padding()
        default:
            VStack(spacing: 8) {
                WidgetCardBack(size: 64)
                Text("Tap to draw")
                    .font(.caption)
                    .foregroundStyle(WidgetColor.textTertiary)
            }
            .padding()
        }
    }
}

/// A vector-only card back — deliberately duplicates `CardBackView`'s own asset-free
/// design (RoundedRectangle + a single SF Symbol) rather than needing any bundled artwork
/// in this target at all.
private struct WidgetCardBack: View {
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(WidgetColor.surfaceCard)
            .aspectRatio(1 / 1.72, contentMode: .fit)
            .frame(width: size)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(WidgetColor.textPrimary.opacity(0.12), lineWidth: 0.5)
            )
            .overlay(
                Image(systemName: "moon.stars")
                    .foregroundStyle(WidgetColor.accentGold)
            )
    }
}

// MARK: - Drawn

private struct DrawnDailyCardWidgetView: View {
    let snapshot: DailyCardWidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.cardName ?? "Today's card")
                    .font(.caption2.bold())
                    .lineLimit(1)
                if snapshot.isReversed {
                    Text("Reversed")
                        .font(.caption2)
                }
            }
        case .systemMedium:
            HStack(spacing: 12) {
                cardArt(width: 70)
                VStack(alignment: .leading, spacing: 4) {
                    nameLabel
                    if let snippet = snapshot.traditionalMeaningSnippet, !snippet.isEmpty {
                        Text(snippet)
                            .font(.caption)
                            .foregroundStyle(WidgetColor.textTertiary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding()
        default:
            VStack(spacing: 8) {
                cardArt(width: 64)
                nameLabel
            }
            .padding()
        }
    }

    private var nameLabel: some View {
        VStack(alignment: family == .systemMedium ? .leading : .center, spacing: 2) {
            Text(snapshot.cardName ?? "")
                .font(.caption.bold())
                .foregroundStyle(WidgetColor.textPrimary)
                .lineLimit(1)
            if snapshot.isReversed {
                Text("Reversed")
                    .font(.caption2)
                    .foregroundStyle(WidgetColor.accentBurgundy)
            }
        }
    }

    @ViewBuilder
    private func cardArt(width: CGFloat) -> some View {
        if let url = WidgetSharing.cardImageURL, let uiImage = UIImage(contentsOfFile: url.path) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(1 / 1.72, contentMode: .fit)
                .frame(width: width)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            WidgetCardBack(size: width)
        }
    }
}
