//
//  WidgetColors.swift
//  ArcanoraWidgets
//
//  A deliberately tiny, hand-copied mirror of file 00's `Color` tokens (from
//  Arcanora/Assets.xcassets) — not shared code, because sharing it would mean bundling the
//  main app's full asset catalog into this extension just for six colors. Values must stay
//  in sync with the asset catalog by hand; if they ever drift, this is the file to fix.
//

import SwiftUI

enum WidgetColor {
    static let surfaceVoid = Color(red: 0x0A / 255, green: 0x0A / 255, blue: 0x0C / 255)
    static let surfaceCard = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x21 / 255)
    static let textPrimary = Color(red: 0xF2 / 255, green: 0xED / 255, blue: 0xE3 / 255)
    static let textTertiary = Color(red: 0x7C / 255, green: 0x76 / 255, blue: 0x7B / 255)
    static let accentGold = Color(red: 0xC9 / 255, green: 0xA2 / 255, blue: 0x27 / 255)
    static let accentBurgundy = Color(red: 0x7A / 255, green: 0x2B / 255, blue: 0x3D / 255)
}
