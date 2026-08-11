//
//  GlassSurface.swift
//  Arcanora
//
//  Liquid Glass adoption (iOS 26+). The `glassEffect` API and `GlassEffectContainer` are
//  hard-gated to iOS 26 by the SDK itself (confirmed against the installed SwiftUICore
//  26.5 interface — every symbol below carries `@available(iOS 26.0, ...)`), and this
//  app's deployment target stays at 17.0, so every call site branches on availability:
//  real glass on 26+, the pre-glass flat token fill everywhere below that. There is no
//  way to backport the actual translucent/refractive material to older OS versions —
//  the fallback is a deliberate visual downgrade, not a bug.
//

import SwiftUI

extension View {
    /// Shared by every gold-fill/card-fill toggle chip (mood, tag, category, suit, and
    /// onboarding option pickers) — selected chips get a gold-tinted interactive glass with
    /// a soft gold glow (the "lifted" look) on iOS 26+, unselected ones a plain glass pane,
    /// matching the existing gold-vs-card fill contract below iOS 26.
    func selectableChipBackground(isSelected: Bool, in shape: some InsettableShape = RoundedRectangle(cornerRadius: Geometry.chipRadius, style: .continuous)) -> some View {
        glassSurface(
            tint: isSelected ? Color.accentGold : nil,
            interactive: true,
            fallback: isSelected ? Color.accentGold : Color.surfaceCard,
            in: shape
        )
        .shadow(color: isSelected ? Color.accentGold.opacity(0.35) : .clear, radius: 8, y: 3)
    }

    /// A token-tinted glass surface on iOS 26+, or a flat `fallback` fill below that. The
    /// 26+ path adds a hairline rim highlight — real Liquid Glass reads as a flat tint
    /// without one, since the edge refraction that normally sells "glass" needs motion or
    /// rich content behind it to be visible, neither of which this app's flat surfaces
    /// reliably provide.
    @ViewBuilder
    func glassSurface(
        tint: Color? = nil,
        interactive: Bool = false,
        fallback: Color,
        in shape: some InsettableShape = RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous)
    ) -> some View {
        if #available(iOS 26.0, *) {
            self
                .glassEffect(
                    {
                        var glass = tint.map { Glass.regular.tint($0) } ?? .regular
                        if interactive { glass = glass.interactive() }
                        return glass
                    }(),
                    in: shape
                )
                .overlay(shape.strokeBorder(Color.textPrimary.opacity(0.1), lineWidth: 0.75))
        } else {
            self.background(fallback, in: shape)
        }
    }
}

/// Groups adjacent `glassSurface` views (iOS 26+) so they morph/merge as one Liquid Glass
/// material instead of rendering as separate overlapping panes — recommended by Apple for
/// any cluster of glass elements in close proximity (e.g. a chip grid). A no-op wrapper
/// below iOS 26.
@ViewBuilder
func glassGroup(@ViewBuilder content: () -> some View) -> some View {
    if #available(iOS 26.0, *) {
        GlassEffectContainer(content: content)
    } else {
        content()
    }
}
