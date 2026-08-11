//
//  Geometry+Tokens.swift
//  Arcanora
//
//  Design tokens — geometry. PRD §6.4.
//

import CoreGraphics

enum Geometry {
    /// Width : height, matching a physical 2.75" × 4.75" tarot card. Fixed across every
    /// context — home, spread, encyclopedia, widget.
    static let cardAspectRatio: CGFloat = 1.72

    static let cardRadius: CGFloat = 10
    static let sheetRadius: CGFloat = 24
    static let buttonRadius: CGFloat = 12
    static let chipRadius: CGFloat = 8
    static let inputRadius: CGFloat = 12
    /// Onboarding option rows (ui.png reference) — a noticeably softer, "big pill card"
    /// radius than the rest of the app's cards/inputs, by design.
    static let optionRowRadius: CGFloat = 20
    /// Selection indicator (radio circle / checkbox) diameter in onboarding option rows.
    static let optionIndicatorSize: CGFloat = 24

    /// Minimum touch target size, with 8pt minimum separation between adjacent targets.
    static let minTouchTarget: CGFloat = 44
}
