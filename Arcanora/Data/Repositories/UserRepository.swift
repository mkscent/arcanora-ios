//
//  UserRepository.swift
//  Arcanora
//
//  The device-local singleton root (§11.2). There is exactly one `User` per install —
//  identity is the iCloud account (§16.2, [DECISION D-8]), not a server-issued ID — so this
//  repository's only job is fetch-or-create of that singleton and its required children.
//

import CoreData

protocol UserRepository {
    func currentUser() throws -> User
}

final class CoreDataUserRepository: UserRepository {
    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func currentUser() throws -> User {
        let request = User.fetchRequest()
        request.fetchLimit = 1
        if let existing = try context.fetch(request).first {
            return existing
        }
        return try createUser()
    }

    private func createUser() throws -> User {
        let now = Date()

        let user = User(context: context)
        user.id = UUID()
        user.createdAt = now
        user.modifiedAt = now

        let profile = Profile(context: context)
        profile.id = UUID()
        profile.createdAt = now
        profile.modifiedAt = now
        profile.user = user

        let preferences = Preferences(context: context)
        preferences.id = UUID()
        preferences.reversalsEnabled = true
        preferences.aiHistoryConsentAsked = false
        preferences.aiHistoryConsent = false
        preferences.aiJournalConsentAsked = false
        preferences.aiJournalConsent = false
        preferences.aiInterpretationEnabled = true
        preferences.journalLockEnabled = false
        preferences.createdAt = now
        preferences.modifiedAt = now
        preferences.user = user

        let subscription = Subscription(context: context)
        subscription.id = UUID()
        subscription.tier = "free"
        subscription.createdAt = now
        subscription.modifiedAt = now
        subscription.user = user

        try context.save()
        return user
    }
}
