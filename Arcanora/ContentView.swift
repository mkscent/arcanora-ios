//
//  ContentView.swift
//  Arcanora
//
//  Created by Crescent Musyoki on 08/08/2026.
//

import SwiftUI

private struct PlaceholderTabView: View {
    let title: String

    var body: some View {
        ZStack {
            Color.surfaceVoid.ignoresSafeArea()
            Text(title)
                .font(.title1)
                .foregroundStyle(Color.textPrimary)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var paywallPresenter: PaywallPresenter
    @EnvironmentObject private var deepLinkCoordinator: DeepLinkCoordinator
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            homeTab
                .tabItem { Label("Home", systemImage: "house") }
                .tag(0)

            // File 05 fills this in.
            PlaceholderTabView(title: "Read")
                .tabItem { Label("Read", systemImage: "moon.stars") }
                .tag(1)

            JournalTabView(onPaywallTriggered: { message in
                _ = paywallPresenter.present(.limitReached(message: message))
            })
                .tabItem { Label("Journal", systemImage: "book") }
                .tag(2)

            learnTab
                .tabItem { Label("Learn", systemImage: "sparkles") }
                .tag(3)

            profileTab
                .tabItem { Label("Profile", systemImage: "person") }
                .tag(4)
        }
        .safeAreaInset(edge: .top) { StatusBanner() }
        .tint(Color.accentGold)
        .preferredColorScheme(.dark)
        // File 20 step 2: the widget's deep link routes here — `arcanora://daily-card`
        // switches to Home, which owns the one real Daily Card presentation path and
        // observes `deepLinkCoordinator` itself to actually open it.
        .onOpenURL { url in
            guard let deepLink = DeepLinkCoordinator.deepLink(for: url) else { return }
            switch deepLink {
            case .dailyCard:
                selectedTab = 0
                deepLinkCoordinator.handle(url)
            case .paywall:
                _ = paywallPresenter.present(.lockedFeature(
                    featureName: "Widgets",
                    valueDescription: "See today's card right from your Home Screen or Lock Screen."
                ))
            }
        }
    }

    @ViewBuilder
    private var homeTab: some View {
        if let homeView = HomeView() {
            homeView
        } else {
            PlaceholderTabView(title: "Home")
        }
    }

    @ViewBuilder
    private var learnTab: some View {
        if let encyclopedia = EncyclopediaBrowseView(onPaywallTriggered: { message in
            _ = paywallPresenter.present(.limitReached(message: message))
        }) {
            encyclopedia
        } else {
            PlaceholderTabView(title: "Learn")
        }
    }

    @ViewBuilder
    private var profileTab: some View {
        if let profile = ProfileTabView() {
            profile
        } else {
            PlaceholderTabView(title: "Profile")
        }
    }
}

#Preview {
    ContentView()
}
