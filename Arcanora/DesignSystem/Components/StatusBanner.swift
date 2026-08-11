//
//  StatusBanner.swift
//  Arcanora
//
//  §6.10 Offline state ("persistent but unobtrusive banner") and §16.4/§16.5's own doc
//  comment ("a small indicator in Journal/Home, never a modal, never a blocking spinner")
//  — one component satisfies both, since both are "ambient state, always visible when it
//  applies, never interrupts." Mounted once at the app root (`ContentView`) via
//  `.safeAreaInset(edge: .top)` so every tab shows it consistently, not per-screen.
//
//  Network takes priority over sync — being offline subsumes "not synced right now," and
//  showing both at once would just be noise.
//

import SwiftUI

struct StatusBanner: View {
    @EnvironmentObject private var networkStatusMonitor: NetworkStatusMonitor
    @EnvironmentObject private var syncStatusMonitor: SyncStatusMonitor

    /// The specific message text the user last closed — dismissal is per-message, not a
    /// blanket "never show this banner again," so a genuinely new state (or the same one
    /// recurring after going away) still surfaces.
    @State private var dismissedMessage: String?

    var body: some View {
        // `onChange` needs to observe `message` even while the banner itself is hidden
        // (nothing shown, or dismissed) — nesting it inside the `if let` below would stop
        // tracking the instant the banner disappears, which is exactly the transition it
        // needs to see. The `Group` keeps a stable view identity across that toggle.
        Group {
            if let message, message != dismissedMessage {
                HStack(spacing: Spacing.space8) {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        dismissedMessage = message
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption)
                            .foregroundStyle(Color.textTertiary)
                            .frame(minWidth: Geometry.minTouchTarget, minHeight: Geometry.minTouchTarget)
                    }
                    .accessibilityLabel("Dismiss")
                }
                .padding(.leading, Spacing.screenMargin)
                .padding(.trailing, Spacing.space8)
                .glassSurface(fallback: Color.surfaceRaised, in: Rectangle())
            }
        }
        // Reconnecting/resyncing clears the message entirely — that transition also
        // clears the dismissal, so the next distinct issue (even the same wording)
        // starts undismissed rather than staying silently hidden forever.
        .onChange(of: message) { _, newValue in
            if newValue == nil { dismissedMessage = nil }
        }
    }

    private var message: String? {
        guard networkStatusMonitor.isConnected else {
            return "You're offline. Readings, journal, and the encyclopedia still work \u{2014} AI features resume once you're back online."
        }
        switch syncStatusMonitor.status {
        case .synced:
            return nil
        case .localOnly:
            return "Saved on this device. Sign in to iCloud to keep it across devices."
        case .storageFull:
            return "iCloud storage is full \u{2014} new entries are still saved on this device."
        case .error:
            return "iCloud sync is paused \u{2014} your data is still saved on this device."
        }
    }
}
