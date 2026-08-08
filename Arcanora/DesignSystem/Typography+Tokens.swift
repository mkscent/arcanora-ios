//
//  Typography+Tokens.swift
//  Arcanora
//
//  Design tokens — type scale. PRD §6.3. Every size maps to a Dynamic Type text style
//  via UIFontMetrics so the scale survives accessibility sizing through AX5. Never
//  hard-code point sizes outside this file.
//

import SwiftUI
import UIKit

enum DisplaySerif {
    /// TODO(D-2): Display serif licensing is unresolved (GT Sectra Fine / Canela Deck /
    /// Freight Display — budget ~$800–2,500). Until a font is chosen and its PostScript
    /// name registered via `Info.plist` `UIAppFonts`, this falls back to the system serif
    /// design (New York), which still satisfies the "high-contrast editorial serif" brief.
    static let postScriptName: String? = nil
}

/// Builds a `Font` for a fixed base size/weight/design that still scales with the user's
/// Dynamic Type setting, anchored to `textStyle`.
private func scaledFont(
    size: CGFloat,
    weight: UIFont.Weight = .regular,
    design: UIFontDescriptor.SystemDesign = .default,
    postScriptName: String? = nil,
    relativeTo textStyle: UIFont.TextStyle
) -> Font {
    var base = UIFont.systemFont(ofSize: size, weight: weight)
    if let postScriptName, let custom = UIFont(name: postScriptName, size: size) {
        base = custom
    } else if let descriptor = base.fontDescriptor.withDesign(design) {
        base = UIFont(descriptor: descriptor, size: size)
    }
    return Font(UIFontMetrics(forTextStyle: textStyle).scaledFont(for: base))
}

extension Font {
    /// Card name on reveal only. 40/46, display serif, largeTitle.
    static let ritual = scaledFont(size: 40, design: .serif, postScriptName: DisplaySerif.postScriptName, relativeTo: .largeTitle)
    /// Screen titles. 30/36, display serif, title1.
    static let title1 = scaledFont(size: 30, design: .serif, postScriptName: DisplaySerif.postScriptName, relativeTo: .title1)
    /// Section headers. 22/28, display serif, title2.
    static let title2 = scaledFont(size: 22, design: .serif, postScriptName: DisplaySerif.postScriptName, relativeTo: .title2)
    /// Interpretations, journal, encyclopedia. 17/27, reading serif (New York), body.
    static let bodyRead = scaledFont(size: 17, design: .serif, relativeTo: .body)
    /// Forms, settings, lists. 16/22, SF Pro Text, body.
    static let bodyUI = scaledFont(size: 16, relativeTo: .body)
    /// Timestamps, metadata. 13/18, SF Pro Text, caption1.
    static let caption = scaledFont(size: 13, relativeTo: .caption1)
    /// All-caps labels, +0.08em tracking. 11/14, SF Pro Text, caption2.
    static let overline = scaledFont(size: 11, weight: .semibold, relativeTo: .caption2)
}

enum LineSpacing {
    static let ritual: CGFloat = 6
    static let title1: CGFloat = 6
    static let title2: CGFloat = 6
    static let bodyRead: CGFloat = 10
    static let bodyUI: CGFloat = 6
    static let caption: CGFloat = 5
    static let overline: CGFloat = 3
}

private struct OverlineStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.overline)
            .lineSpacing(LineSpacing.overline)
            .tracking(0.88) // ≈ +0.08em at an 11pt base size
            .textCase(.uppercase)
    }
}

extension View {
    /// Applies the Overline token: font, tracking, all-caps. PRD §6.3.
    func overlineStyle() -> some View {
        modifier(OverlineStyle())
    }
}
