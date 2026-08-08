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
    var body: some View {
        TabView {
            homeTab
                .tabItem { Label("Home", systemImage: "house") }

            // File 05 fills this in.
            PlaceholderTabView(title: "Read")
                .tabItem { Label("Read", systemImage: "moon.stars") }

            JournalTabView()
                .tabItem { Label("Journal", systemImage: "book") }

            learnTab
                .tabItem { Label("Learn", systemImage: "sparkles") }

            // No dedicated file yet.
            PlaceholderTabView(title: "Profile")
                .tabItem { Label("Profile", systemImage: "person") }
        }
        .tint(Color.accentGold)
        .preferredColorScheme(.dark)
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
        if let encyclopedia = EncyclopediaBrowseView() {
            encyclopedia
        } else {
            PlaceholderTabView(title: "Learn")
        }
    }
}

#Preview {
    ContentView()
}
