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
