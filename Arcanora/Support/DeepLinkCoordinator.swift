//
//  DeepLinkCoordinator.swift
//  Arcanora
//
//  File 20 step 2: the widget's tap target deep-links "directly into the Daily Card flow
//  ... reuse that exact entry point, don't build a second one." `ContentView` owns the
//  `arcanora://daily-card` URL parsing (via `.onOpenURL`) and switches to the Home tab;
//  `HomeView` — which already owns the one real Daily Card presentation path
//  (`present(.dailyCard)`, the same call its own Daily Card module button makes) — observes
//  this coordinator and triggers that existing path. Same environment-object pattern as
//  `AccountResetCoordinator`.
//

import Combine
import Foundation

enum DeepLink: Equatable {
    case dailyCard
    /// File 20 step 7: a free-tier widget renders its own locked-state view (WidgetKit
    /// can't present an in-app sheet directly) — tapping it deep-links here instead of
    /// `.dailyCard`, so the app opens straight to the paywall rather than the flow.
    case paywall
}

@MainActor
final class DeepLinkCoordinator: ObservableObject {
    @Published var pendingDeepLink: DeepLink?

    /// `arcanora://daily-card` and `arcanora://paywall` — the only deep links this app
    /// defines today (file 20's widget). Returns `nil` for anything else rather than
    /// guessing at intent.
    static func deepLink(for url: URL) -> DeepLink? {
        guard url.scheme == "arcanora" else { return nil }
        switch url.host {
        case "daily-card": return .dailyCard
        case "paywall": return .paywall
        default: return nil
        }
    }

    func handle(_ url: URL) {
        guard let deepLink = Self.deepLink(for: url) else { return }
        pendingDeepLink = deepLink
    }

    func consumePendingDeepLink() -> DeepLink? {
        defer { pendingDeepLink = nil }
        return pendingDeepLink
    }
}
