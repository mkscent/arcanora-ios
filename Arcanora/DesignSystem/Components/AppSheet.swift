//
//  AppSheet.swift
//  Arcanora
//
//  §6.5 Core components — Sheet. Detented bottom sheet (medium/large). Used for card
//  detail, AI conversation, and journal composer.
//

import SwiftUI

extension View {
    func appSheet(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> some View
    ) -> some View {
        sheet(isPresented: isPresented) {
            content()
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(Geometry.sheetRadius)
                .presentationDragIndicator(.visible)
                .appSheetBackground()
        }
    }

    /// Identity-driven variant (file 12: the AI conversation sheet is keyed by its view
    /// model, not a plain flag) — same detents/chrome as the `Bool` overload above.
    func appSheet<Item: Identifiable>(
        item: Binding<Item?>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> some View
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { value in
            content(value)
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(Geometry.sheetRadius)
                .presentationDragIndicator(.visible)
                .appSheetBackground()
        }
    }

    /// iOS 26+: leaves the sheet's own presentation background alone, so the system's
    /// native Liquid Glass sheet chrome shows through instead of a flat fill. Below that,
    /// there's no OS-level glass to defer to, so it keeps the original opaque surface.
    @ViewBuilder
    private func appSheetBackground() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else {
            self.background(Color.surfaceRaised)
        }
    }
}

#Preview {
    struct PreviewHost: View {
        @State private var isPresented = true
        var body: some View {
            Color.surfaceVoid
                .ignoresSafeArea()
                .appSheet(isPresented: $isPresented) {
                    Text("Sheet content")
                        .font(.bodyUI)
                        .foregroundStyle(Color.textPrimary)
                }
        }
    }
    return PreviewHost()
}
