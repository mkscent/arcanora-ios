//
//  AIConversationRepository.swift
//  Arcanora
//
//  §7.5: persists the follow-up transcript alongside its `Reading` — one `AIConversation`
//  per `Reading`, created lazily (seeded with the interpretation already shown to the
//  user as message 1) the first time file 12's sheet needs it, never eagerly at
//  interpretation time. Unlike `Reading`/`ReadingCard`, `AIConversation`/`AIMessage` are
//  Xcode-codegen'd (no manual subclass) — messages are append-only in practice, but
//  nothing at the model layer needs to enforce that the way Reading's immutability does.
//

import CoreData

enum AIMessageRole: String {
    case user
    case assistant
    /// Transcript markers that aren't a model turn — e.g. "Clarification: The Tower
    /// (reversed) drawn." — kept in the same append-only log rather than a separate list
    /// so file 13's entry detail can render one linear transcript.
    case system
}

struct AIMessageDraft {
    let role: AIMessageRole
    let content: String
    let modelTier: String?
    let tokenCount: Int
}

protocol AIConversationRepository {
    func conversation(for reading: Reading) throws -> AIConversation?

    /// Idempotent: if `reading` already has a conversation, returns it unchanged rather
    /// than creating a second one — file 12's sheet calls this every time it opens, not
    /// just the first time.
    @discardableResult
    func createConversation(for reading: Reading, firstMessage: AIMessageDraft) throws -> AIConversation

    @discardableResult
    func appendMessage(to conversation: AIConversation, draft: AIMessageDraft) throws -> AIMessage

    func messages(in conversation: AIConversation) -> [AIMessage]
}

final class CoreDataAIConversationRepository: AIConversationRepository {
    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func conversation(for reading: Reading) throws -> AIConversation? {
        reading.aiConversation
    }

    @discardableResult
    func createConversation(for reading: Reading, firstMessage: AIMessageDraft) throws -> AIConversation {
        if let existing = reading.aiConversation {
            return existing
        }

        let now = Date()
        let conversation = AIConversation(context: context)
        conversation.id = UUID()
        conversation.startedAt = now
        conversation.lastMessageAt = now
        conversation.modelTierSnapshot = firstMessage.modelTier
        conversation.createdAt = now
        conversation.modifiedAt = now
        conversation.reading = reading

        let message = AIMessage(context: context)
        message.id = UUID()
        message.role = firstMessage.role.rawValue
        message.content = firstMessage.content
        message.modelTier = firstMessage.modelTier
        message.tokenCount = Int32(firstMessage.tokenCount)
        message.createdAt = now
        message.conversation = conversation

        try context.save()
        return conversation
    }

    @discardableResult
    func appendMessage(to conversation: AIConversation, draft: AIMessageDraft) throws -> AIMessage {
        let now = Date()
        let message = AIMessage(context: context)
        message.id = UUID()
        message.role = draft.role.rawValue
        message.content = draft.content
        message.modelTier = draft.modelTier
        message.tokenCount = Int32(draft.tokenCount)
        message.createdAt = now
        message.conversation = conversation

        conversation.lastMessageAt = now
        conversation.modifiedAt = now

        try context.save()
        return message
    }

    func messages(in conversation: AIConversation) -> [AIMessage] {
        ((conversation.messages as? Set<AIMessage>) ?? []).sorted {
            ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast)
        }
    }
}
