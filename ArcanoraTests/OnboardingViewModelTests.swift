//
//  OnboardingViewModelTests.swift
//  ArcanoraTests
//
//  Covers implementation file 07's explicit acceptance criteria: interests gating,
//  persisted answers surviving back-navigation, frictionless notification decline with no
//  re-prompt, and completion writing `onboardingCompletedAt` with no account step anywhere.
//

import CoreData
import XCTest
@testable import Arcanora

private final class SpyNotificationPermissionRequester: NotificationPermissionRequesting {
    private(set) var requestCount = 0
    var grantResult = true

    func requestAuthorization() async -> Bool {
        requestCount += 1
        return grantResult
    }
}

@MainActor
final class OnboardingViewModelTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var profileRepository: ProfileRepository!
    private var preferencesRepository: PreferencesRepository!
    private var permissionRequester: SpyNotificationPermissionRequester!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        profileRepository = CoreDataProfileRepository(context: context, userRepository: userRepository)
        preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        permissionRequester = SpyNotificationPermissionRequester()
    }

    private func makeViewModel(onComplete: (() -> Void)? = nil) -> OnboardingViewModel {
        OnboardingViewModel(
            profileRepository: profileRepository,
            preferencesRepository: preferencesRepository,
            notificationPermissionRequester: permissionRequester,
            onComplete: onComplete
        )
    }

    // MARK: - Step 2 gating

    func testContinueFromInterestsDisabledUntilAtLeastOneSelected() {
        let viewModel = makeViewModel()
        viewModel.advanceFromIntroduction()
        XCTAssertEqual(viewModel.step, .interests)
        XCTAssertFalse(viewModel.canProceedFromInterests)

        viewModel.advanceFromInterests()
        XCTAssertEqual(viewModel.step, .interests, "must not proceed with zero interests selected")

        viewModel.selectedInterests.insert("Love")
        XCTAssertTrue(viewModel.canProceedFromInterests)
        viewModel.advanceFromInterests()
        XCTAssertEqual(viewModel.step, .experience)
    }

    // MARK: - Steps 3–4 gating and persistence timing

    func testExperienceAndReadingStyleAreNotSkippable() {
        let viewModel = makeViewModel()
        viewModel.advanceFromIntroduction()
        viewModel.selectedInterests.insert("Career")
        viewModel.advanceFromInterests()

        viewModel.advanceFromExperience()
        XCTAssertEqual(viewModel.step, .experience, "must not proceed with no experience level selected")

        viewModel.selectedExperience = "Occasional"
        viewModel.advanceFromExperience()
        XCTAssertEqual(viewModel.step, .readingStyle)

        viewModel.advanceFromReadingStyle()
        XCTAssertEqual(viewModel.step, .readingStyle, "must not proceed with no reading style selected")
    }

    func testAnswersArePersistedBeforeStep5SinceTheyShapeTheFirstInterpretation() throws {
        let viewModel = makeViewModel()
        viewModel.advanceFromIntroduction()
        viewModel.selectedInterests = ["Love", "Spirituality"]
        viewModel.advanceFromInterests()
        viewModel.selectedExperience = "New to tarot"
        viewModel.advanceFromExperience()
        viewModel.selectedReadingStyle = "Reflective"
        viewModel.advanceFromReadingStyle()

        XCTAssertEqual(viewModel.step, .firstReading)
        let profile = try profileRepository.currentProfile()
        XCTAssertEqual(Set(profile.interests), ["Love", "Spirituality"])
        XCTAssertEqual(profile.experienceLevel, "New to tarot")
        XCTAssertEqual(profile.readingStyle, "Reflective")
    }

    // MARK: - Back-navigation preserves prior answers

    func testBackingUpFromReadingStyleToExperiencePreservesTheReadingStyleAnswer() {
        let viewModel = makeViewModel()
        viewModel.advanceFromIntroduction()
        viewModel.selectedInterests.insert("Love")
        viewModel.advanceFromInterests()
        viewModel.selectedExperience = "Tried it"
        viewModel.advanceFromExperience()

        viewModel.selectedReadingStyle = "Short & direct"
        XCTAssertEqual(viewModel.step, .readingStyle)

        viewModel.goBack()
        XCTAssertEqual(viewModel.step, .experience)
        XCTAssertEqual(viewModel.selectedReadingStyle, "Short & direct", "the answer must survive navigating away and back")

        viewModel.advanceFromExperience()
        XCTAssertEqual(viewModel.step, .readingStyle)
        XCTAssertEqual(viewModel.selectedReadingStyle, "Short & direct", "returning to the step must not reset the prior selection")
    }

    func testBackIsUnavailableOnlyOnIntroduction() {
        let viewModel = makeViewModel()
        XCTAssertFalse(viewModel.canGoBack)
        viewModel.advanceFromIntroduction()
        XCTAssertTrue(viewModel.canGoBack)
    }

    // MARK: - Progress dots only on steps 2–4

    func testProgressDotsOnlyShowOnInterestsExperienceAndReadingStyle() {
        let viewModel = makeViewModel()
        XCTAssertFalse(viewModel.showsProgressDots, "must not show on introduction")

        viewModel.advanceFromIntroduction()
        XCTAssertTrue(viewModel.showsProgressDots)

        viewModel.selectedInterests.insert("Love")
        viewModel.advanceFromInterests()
        XCTAssertTrue(viewModel.showsProgressDots)

        viewModel.selectedExperience = "Occasional"
        viewModel.advanceFromExperience()
        XCTAssertTrue(viewModel.showsProgressDots)
    }

    // MARK: - Step 6 — Notifications: frictionless decline, no re-prompt

    func testDecliningNotificationsNeverCallsThePermissionRequesterAndCompletesOnboarding() throws {
        var completed = false
        let viewModel = makeViewModel(onComplete: { completed = true })

        viewModel.declineNotifications()

        XCTAssertEqual(permissionRequester.requestCount, 0, "declining must never trigger the system permission prompt")
        XCTAssertTrue(completed)
        let profile = try profileRepository.currentProfile()
        XCTAssertNotNil(profile.onboardingCompletedAt)

        let notificationPrefs = try preferencesRepository.notificationPreferences()
        XCTAssertEqual(notificationPrefs.first { $0.category == "dailyCard" }?.isEnabled, false)
    }

    func testAcceptingNotificationsRequestsPermissionExactlyOnceAndPersistsTheChosenTime() async throws {
        var completed = false
        let viewModel = makeViewModel(onComplete: { completed = true })
        var components = DateComponents()
        components.hour = 9
        components.minute = 30
        viewModel.dailyCardTime = Calendar.current.date(from: components) ?? Date()

        viewModel.acceptNotifications()

        for _ in 0..<50 where !completed {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        XCTAssertEqual(permissionRequester.requestCount, 1)
        XCTAssertTrue(completed)

        let notificationPrefs = try preferencesRepository.notificationPreferences()
        let dailyCardPref = notificationPrefs.first { $0.category == "dailyCard" }
        XCTAssertEqual(dailyCardPref?.isEnabled, true)
        XCTAssertNotNil(dailyCardPref?.timeOfDay)
    }

    func testDefaultNotificationTimeIsEightAM() {
        let components = Calendar.current.dateComponents([.hour, .minute], from: OnboardingViewModel.defaultNotificationTime)
        XCTAssertEqual(components.hour, 8)
        XCTAssertEqual(components.minute, 0)
    }

    // MARK: - Completion never shows an account step (structural: no such view exists to invoke)

    func testCompletionMarksOnboardingDoneExactlyOnceRoutingStraightToTheMainApp() throws {
        var completionCount = 0
        let viewModel = makeViewModel(onComplete: { completionCount += 1 })

        XCTAssertNil(try profileRepository.currentProfile().onboardingCompletedAt)
        viewModel.declineNotifications()
        XCTAssertEqual(completionCount, 1)
        XCTAssertNotNil(try profileRepository.currentProfile().onboardingCompletedAt)
    }
}
