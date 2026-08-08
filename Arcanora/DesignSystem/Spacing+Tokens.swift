//
//  Spacing+Tokens.swift
//  Arcanora
//
//  Design tokens — spacing. PRD §6.4. Base unit 4pt.
//

import CoreGraphics

enum Spacing {
    static let space4: CGFloat = 4
    static let space8: CGFloat = 8
    static let space12: CGFloat = 12
    static let space16: CGFloat = 16
    static let space24: CGFloat = 24
    static let space32: CGFloat = 32
    static let space48: CGFloat = 48
    static let space64: CGFloat = 64
    static let space96: CGFloat = 96

    /// Standard screen margin.
    static let screenMargin: CGFloat = 20
    /// Ritual screens (draw, reveal) use a wider margin to slow the eye.
    static let ritualMargin: CGFloat = 32
}
