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

    var body: some View {
        if let message {
            Text(message)
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.space8)
                .padding(.horizontal, Spacing.screenMargin)
                .glassSurface(fallback: Color.surfaceRaised, in: Rectangle())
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
