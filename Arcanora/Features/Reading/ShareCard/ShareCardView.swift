//
//  ShareCardView.swift
//  Arcanora
//
//  File 20 step 5: every toggle here defaults to whatever `ShareCardOptions()` says
//  (traditional meaning on, journal/question/AI off) — this view only ever renders the
//  toggles for content the reading actually has, so a reading with no journal note yet
//  never shows a "Journal" toggle that would silently do nothing.
//

import SwiftUI

struct ShareCardView: View {
    @StateObject var viewModel: ShareCardViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var exportedFileURL: IdentifiableURL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.space24) {
                    previewImage
                    togglesSection
                }
                .padding(Spacing.screenMargin)
            }
            .background(Color.surfaceVoid.ignoresSafeArea())
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Share") { beginShare() }
                        .disabled(viewModel.renderedImage == nil)
                }
            }
            .sheet(item: $exportedFileURL) { item in
                ShareLink(item: item.url) {
                    Label("Share image", systemImage: "square.and.arrow.up")
                }
                .padding(Spacing.screenMargin)
                .presentationDetents([.medium])
            }
        }
    }

    private var previewImage: some View {
        Group {
            if let renderedImage = viewModel.renderedImage {
                Image(uiImage: renderedImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous)
                    .fill(Color.surfaceCard)
                    .aspectRatio(ShareCardPosterView.canvasSize.width / ShareCardPosterView.canvasSize.height, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var togglesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.space16) {
            Text("What's included")
                .overlineStyle()
                .foregroundStyle(Color.textTertiary)

            toggleRow(
                "Traditional meaning",
                isOn: Binding(
                    get: { viewModel.options.includeTraditionalMeaning },
                    set: { newValue in
                        var options = viewModel.options
                        options.includeTraditionalMeaning = newValue
                        viewModel.setOptions(options)
                    }
                )
            )

            if let question = viewModel.question, !question.isEmpty {
                toggleRow(
                    "Your question",
                    isOn: Binding(
                        get: { viewModel.options.includeQuestion },
                        set: { newValue in
                            var options = viewModel.options
                            options.includeQuestion = newValue
                            viewModel.setOptions(options)
                        }
                    )
                )
            }

            if let journalNote = viewModel.journalNote, !journalNote.isEmpty {
                toggleRow(
                    "Journal note",
                    isOn: Binding(
                        get: { viewModel.options.includeJournalNote },
                        set: { newValue in
                            var options = viewModel.options
                            options.includeJournalNote = newValue
                            viewModel.setOptions(options)
                        }
                    )
                )
            }

            if let aiInterpretation = viewModel.aiInterpretation, !aiInterpretation.isEmpty {
                toggleRow(
                    "AI interpretation",
                    isOn: Binding(
                        get: { viewModel.options.includeAIInterpretation },
                        set: { newValue in
                            var options = viewModel.options
                            options.includeAIInterpretation = newValue
                            viewModel.setOptions(options)
                        }
                    )
                )
            }

            Text("Journal notes, questions, and AI interpretations are never included unless you turn them on here.")
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .font(.bodyUI)
            .foregroundStyle(Color.textPrimary)
            .tint(Color.accentGold)
    }

    private func beginShare() {
        guard let image = viewModel.renderedImage, let data = image.pngData() else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Arcanora-Share-\(UUID().uuidString).png")
        guard (try? data.write(to: url)) != nil else { return }
        exportedFileURL = IdentifiableURL(url: url)
    }
}
