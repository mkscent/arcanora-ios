//
//  AIConversationClient.swift
//  Arcanora
//
//  The seam between this file and file 10 (AI gateway)/file 11 (safety policy), neither of
//  which has real backend code in this repo (both were scoped as contract-only — see
//  docs/ai-gateway/ and docs/safety-policy/). `AIConversationStreamEvent` mirrors file 10's
//  documented SSE contract exactly (docs/ai-gateway/README.md's "SSE event types" table):
//  a follow-up turn can yield tokens, complete normally, get suppressed by file 11's input
//  classifier before any model call, or hit the free-tier paywall — the classifier itself
//  never runs client-side, this just has to handle every shape its output can take.
//
//  `UnavailableAIConversationClient` is the honest placeholder (same pattern as file 08's
//  `UnavailableAIInterpretationClient`): it fails immediately rather than faking a
//  response, so the sheet's offline/unavailable states are exercised for real today.
//

import Foundation

enum AIConversationStreamEvent: Equatable {
    case token(String)
    case done
    case suppressed(supportMessage: String, crisisMarket: String?)
    case paywall(message: String)
}

struct AIFollowUpRequest {
    let reading: Reading
    /// File 08's context-assembly payload, rebuilt fresh per turn (§9.2) so the shared
    /// System + Card reference prefix stays byte-identical across a whole conversation.
    let payload: AIRequestPayload
    let priorMessages: [ConversationMessage]
    let userMessage: String
}

enum AIConversationClientError: Error {
    case notYetImplemented
}

protocol AIConversationClient {
    /// One or more `.token` events followed by exactly one terminal event
    /// (`.done`/`.suppressed`/`.paywall`), or a thrown error for a transport failure.
    func streamFollowUp(request: AIFollowUpRequest) -> AsyncThrowingStream<AIConversationStreamEvent, Error>

    /// Up to 3 suggested follow-up chips generated from the actual cards drawn (step 3) —
    /// called once when the sheet first appears. A thrown/empty result just means zero
    /// AI-suggested chips render; the client-owned "Draw a clarifying card" chip (see
    /// `AIConversationSheetViewModel`) is never dependent on this call succeeding.
    func suggestedFollowUpChips(for reading: Reading, interpretationText: String) async throws -> [String]
}

final class UnavailableAIConversationClient: AIConversationClient {
    func streamFollowUp(request: AIFollowUpRequest) -> AsyncThrowingStream<AIConversationStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: AIConversationClientError.notYetImplemented)
        }
    }

    func suggestedFollowUpChips(for reading: Reading, interpretationText: String) async throws -> [String] {
        throw AIConversationClientError.notYetImplemented
    }
}
