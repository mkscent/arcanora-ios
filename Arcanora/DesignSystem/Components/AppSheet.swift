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
                .background(Color.surfaceRaised)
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
                .background(Color.surfaceRaised)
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
