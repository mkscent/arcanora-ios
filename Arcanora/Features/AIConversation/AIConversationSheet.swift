//
//  AIConversationSheet.swift
//  Arcanora
//
//  §7.5: a detented bottom sheet over the reading, opening at medium detent (the reading
//  stays visible above it — enforced by presenting via `.appSheet`, not by anything in
//  this file re-rendering the cards). Explicitly not a messaging-app look: no avatars, no
//  bubble tails, no typing-dots indicator. AI turns reuse `InterpretationBlockShell`
//  (file 00) so they read as continuous prose, visually flowing from the interpretation
//  block already on screen above the sheet.
//

import SwiftUI

struct AIConversationSheet: View {
    @ObservedObject var viewModel: AIConversationSheetViewModel
    @FocusState private var isInputFocused: Bool
    @State private var availableWidth: CGFloat = 320
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            transcript
            Divider()
            inputBar
        }
        .background(Color.surfaceRaised)
        .background(widthReader)
        .onAppear { viewModel.loadOrCreateConversation() }
        .fullScreenCover(item: $viewModel.pendingClarificationCard) { presentation in
            RevealSequenceView(
                content: presentation.content,
                onShuffleBegin: {},
                onSequenceComplete: { viewModel.handleClarificationRevealComplete() }
            )
        }
    }

    private var widthReader: some View {
        GeometryReader { geometry in
            Color.clear
                .onAppear { availableWidth = geometry.size.width }
                .onChange(of: geometry.size.width) { _, newValue in availableWidth = newValue }
        }
    }

    // MARK: - Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.space16) {
                    ForEach(viewModel.messages) { message in
                        MessageRow(message: message, maxUserBubbleWidth: availableWidth * 0.9)
                            .id(message.id)
                    }

                    if viewModel.isDrawingClarificationCard {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                    }

                    if !viewModel.chips.isEmpty {
                        chipsRow
                    }

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(Color.accentBurgundy)
                    }
                }
                .padding(Spacing.screenMargin)
            }
            .onChange(of: viewModel.messages.count) { _, _ in
                guard let last = viewModel.messages.last else { return }
                withAnimation(Motion.quick) { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    private var chipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space8) {
                ForEach(viewModel.chips, id: \.self) { chip in
                    Button {
                        viewModel.handleChipTapped(chip)
                    } label: {
                        Text(chip)
                            .font(.bodyUI)
                            .foregroundStyle(Color.textPrimary)
                            .padding(.horizontal, Spacing.space16)
                            .frame(minHeight: Geometry.minTouchTarget)
                            .background(Color.surfaceCard)
                            .clipShape(RoundedRectangle(cornerRadius: Geometry.chipRadius, style: .continuous))
                    }
                    .disabled(viewModel.isInputDisabled)
                }
            }
        }
    }

    // MARK: - Input

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: Spacing.space4) {
            if let pausedReason = viewModel.pausedReason {
                Text(pausedReason)
                    .font(.caption)
                    .foregroundStyle(Color.textTertiary)
            } else if viewModel.isOffline {
                Text("You're offline. Follow-up needs a connection.")
                    .font(.caption)
                    .foregroundStyle(Color.textTertiary)
            }

            HStack(alignment: .bottom, spacing: Spacing.space8) {
                TextField("Ask a follow-up…", text: $viewModel.draftText, axis: .vertical)
                    .font(.bodyUI)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 1...12 : 1...4)
                    .padding(Spacing.space12)
                    .background(Color.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous))
                    .focused($isInputFocused)
                    .disabled(viewModel.isInputDisabled)

                Button {
                    viewModel.sendMessage()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                        .foregroundStyle(isSendEnabled ? Color.accentGold : Color.textTertiary)
                }
                .frame(minWidth: Geometry.minTouchTarget, minHeight: Geometry.minTouchTarget)
                .disabled(!isSendEnabled)
                .accessibilityLabel("Send")
            }
        }
        .padding(Spacing.screenMargin)
    }

    private var isSendEnabled: Bool {
        !viewModel.isInputDisabled && !viewModel.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Message row

private struct MessageRow: View {
    let message: ConversationMessage
    let maxUserBubbleWidth: CGFloat

    var body: some View {
        switch message.role {
        case .user:
            Text(message.content)
                .font(.bodyUI)
                .foregroundStyle(Color.textPrimary)
                .padding(Spacing.space12)
                .background(Color.surfaceCard)
                .clipShape(RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous))
                .frame(maxWidth: maxUserBubbleWidth, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)

        case .assistant:
            InterpretationBlockShell {
                if message.content.isEmpty {
                    Text("Writing…")
                        .foregroundStyle(Color.textTertiary)
                } else {
                    Text(message.content)
                }
            }

        case .system:
            Text(message.content)
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}
