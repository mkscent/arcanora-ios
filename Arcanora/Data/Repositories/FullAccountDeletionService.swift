//
//  FullAccountDeletionService.swift
//  Arcanora
//
//  File 18's "delete everything" action: immediate and unconditional, no grace period —
//  reuses `DeletionService.deleteAllJournalContent()` for journal content specifically
//  (per that type's own coordination note) and directly wipes every other user-data
//  entity. `User` is deleted last so its Cascade relationships (Profile, Preferences,
//  Subscription, NotificationPreference) do that work automatically rather than each
//  needing its own fetch+delete here.
//
//  Reference/seeded content (Deck, Card, CardMeaning, Spread, SpreadPosition, curated
//  Mood/Tag rows) is left untouched — deleting it would just force a redundant content
//  reseed on next launch, not remove anything that identifies the user.
//
//  Local subscription cache only: this clears the on-device `Subscription` row, not any
//  actual App Store/RevenueCat entitlement — an active subscription keeps billing until
//  the user cancels it directly with Apple, which is outside this app's control. Callers
//  must word confirmation copy honestly, never implying this cancels a subscription.
//

import CoreData

protocol FullAccountDeletionService {
    func deleteEverything() throws
}

final class CoreDataFullAccountDeletionService: FullAccountDeletionService {
    private let context: NSManagedObjectContext
    private let journalDeletionService: DeletionService
    private let userRepository: UserRepository

    init(context: NSManagedObjectContext, journalDeletionService: DeletionService, userRepository: UserRepository) {
        self.context = context
        self.journalDeletionService = journalDeletionService
        self.userRepository = userRepository
    }

    func deleteEverything() throws {
        try journalDeletionService.deleteAllJournalContent()

        try deleteAll(Reading.fetchRequest())
        try deleteAll(AIConversation.fetchRequest())
        try deleteAll(CardFavourite.fetchRequest())
        try deleteAll(InsightRun.fetchRequest())
        try deleteAll(LearningProgress.fetchRequest())
        try deleteAll(Achievement.fetchRequest())
        try deleteNonCuratedTags()
        try deleteAll(User.fetchRequest())

        try context.save()

        // Recreate the singleton root immediately (§11.2: exactly one `User` always
        // exists) so the rest of the app never observes a momentary absence — fresh, with
        // `Profile.onboardingCompletedAt == nil`, which routes back through onboarding
        // (`RootView`) the same as a brand-new install.
        _ = try userRepository.currentUser()
    }

    private func deleteAll<T: NSManagedObject>(_ request: NSFetchRequest<T>) throws {
        let objects = try context.fetch(request)
        objects.forEach(context.delete)
    }

    private func deleteNonCuratedTags() throws {
        let request = Tag.fetchRequest()
        request.predicate = NSPredicate(format: "isCurated == NO")
        try deleteAll(request)
    }
}
