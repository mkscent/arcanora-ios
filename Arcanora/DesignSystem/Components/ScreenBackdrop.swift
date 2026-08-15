//
//  ScreenBackdrop.swift
//  Arcanora
//
//  The two soft, oversized, heavily-blurred color blobs bleeding off the top-trailing and
//  bottom-leading corners on every screen in the screens.png reference. Purely decorative —
//  `.allowsHitTesting(false)` and kept low-opacity so it never competes with foreground text,
//  including at accessibility Dynamic Type sizes.
//

import SwiftUI

struct ScreenBackdrop: View {
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Circle()
                    .fill(Color.accentSage)
                    .frame(width: geometry.size.width * 0.9)
                    .position(x: geometry.size.width * 0.92, y: geometry.size.height * 0.06)

                Circle()
                    .fill(Color.accentGold)
                    .frame(width: geometry.size.width * 0.8)
                    .position(x: geometry.size.width * 0.05, y: geometry.size.height * 0.28)
            }
            .opacity(0.22)
            .blur(radius: 60)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

extension View {
    /// Layers the cream void background plus `ScreenBackdrop` behind content, replacing a bare
    /// `Color.surfaceVoid.ignoresSafeArea()` background.
    func screenBackdrop() -> some View {
        background(
            ZStack {
                Color.surfaceVoid
                ScreenBackdrop()
            }
            .ignoresSafeArea()
        )
    }
}

#Preview {
    Text("Content")
        .font(.title1)
        .foregroundStyle(Color.textPrimary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackdrop()
}
