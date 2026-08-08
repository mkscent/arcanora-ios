//
//  AIInterpretationClient.swift
//  Arcanora
//
//  The seam between this file and file 10 (AI gateway), which doesn't exist yet. File 08's
//  context builder *does* exist, so the payload is assembled for real at beat 2 — only the
//  network call is still stubbed. `UnavailableAIInterpretationClient` is the honest
//  placeholder — it fails immediately rather than faking streamed prose, so the reading
//  flow's Partial/retry states (§6.7 — "an AI failure degrades to a fully valid tarot
//  reading") are exercised for real today, not merely designed for later.
//

import Foundation

struct AIInterpretationRequest {
    let reading: Reading
    /// Assembled by file 08's `AIContextBuilder` at beat 2, before the user has seen
    /// anything (§6.7's decoupling rule) — this is what file 10 will eventually POST.
    let payload: AIRequestPayload
}

enum AIInterpretationClientError: Error {
    case notYetImplemented
}

protocol AIInterpretationClient {
    /// Yields text chunks as they arrive. Throws (ending the stream) on failure. This
    /// protocol carries no timeout policy of its own — the 8s slow-hint and 20s hard
    /// timeout in §6.7's table are enforced by `ReadingFlowViewModel`, not here.
    func streamInterpretation(request: AIInterpretationRequest) -> AsyncThrowingStream<String, Error>
}

final class UnavailableAIInterpretationClient: AIInterpretationClient {
    func streamInterpretation(request: AIInterpretationRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: AIInterpretationClientError.notYetImplemented)
        }
    }
}
