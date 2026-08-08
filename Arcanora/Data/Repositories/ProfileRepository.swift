//
//  ProfileRepository.swift
//  Arcanora
//
//  Onboarding answers (§7.2 steps 2–4) and the display name shown on Home's greeting.
//

import CoreData

protocol ProfileRepository {
    func currentProfile() throws -> Profile
    func updateOnboardingAnswers(interests: [String], experienceLevel: String, readingStyle: String) throws
    func completeOnboarding() throws
    func setDisplayName(_ name: String?) throws
}

final class CoreDataProfileRepository: ProfileRepository {
    private let context: NSManagedObjectContext
    private let userRepository: UserRepository

    init(context: NSManagedObjectContext, userRepository: UserRepository) {
        self.context = context
        self.userRepository = userRepository
    }

    func currentProfile() throws -> Profile {
        let user = try userRepository.currentUser()
        if let profile = user.profile {
            return profile
        }
        // `UserRepository.currentUser()` always creates this child; this fallback only
        // guards against a graph edited out from under the repository (e.g. in tests).
        let now = Date()
        let profile = Profile(context: context)
        profile.id = UUID()
        profile.createdAt = now
        profile.modifiedAt = now
        profile.user = user
        try context.save()
        return profile
    }

    func updateOnboardingAnswers(interests: [String], experienceLevel: String, readingStyle: String) throws {
        let profile = try currentProfile()
        profile.interests = interests
        profile.experienceLevel = experienceLevel
        profile.readingStyle = readingStyle
        profile.modifiedAt = Date()
        try context.save()
    }

    func completeOnboarding() throws {
        let profile = try currentProfile()
        profile.onboardingCompletedAt = Date()
        profile.modifiedAt = Date()
        try context.save()
    }

    func setDisplayName(_ name: String?) throws {
        let profile = try currentProfile()
        profile.displayName = name
        profile.modifiedAt = Date()
        try context.save()
    }
}
