//
//  OnboardingViewModel.swift
//  Arcanora
//
//  §7.2: 6 steps, 4 of which precede the first reading — the reading-style and
//  experience-level answers materially change the very first interpretation the user
//  sees, so they're persisted before step 5 launches, not deferred to the end.
//

import Combine
import Foundation

enum OnboardingStep: Int, CaseIterable {
    case introduction
    case interests
    case experience
    case readingStyle
    case firstReading
    case notifications
}

@MainActor
final class OnboardingViewModel: ObservableObject {
    @Published private(set) var step: OnboardingStep = .introduction
    @Published var selectedInterests: Set<String> = []
    @Published var selectedExperience: String?
    @Published var selectedReadingStyle: String?
    @Published var dailyCardTime: Date = OnboardingViewModel.defaultNotificationTime
    @Published private(set) var isRequestingNotificationPermission = false

    /// Same set as the reading flow's category chips (§7.2, §7.4) — one shared vocabulary.
    let interestOptions = ["Love", "Career", "Personal growth", "Relationships", "Spirituality", "General guidance"]
    let experienceOptions = ["New to tarot", "Tried it", "Occasional", "Experienced"]
    let readingStyleOptions = ["Short & direct", "Detailed", "Reflective", "Traditional"]

    /// One sentence per experience level, shown as the row subtitle (ui.png reference).
    let experienceOptionSubtitles: [String: String] = [
        "New to tarot": "Never pulled a card. Start me at the beginning.",
        "Tried it": "A few readings, but the cards still blur together.",
        "Occasional": "I pull now and then and mostly follow along.",
        "Experienced": "I read for myself or others and know the spreads.",
    ]

    private let profileRepository: ProfileRepository
    private let preferencesRepository: PreferencesRepository
    private let notificationPermissionRequester: NotificationPermissionRequesting
    private(set) var onComplete: (() -> Void)?

    var canProceedFromInterests: Bool { !selectedInterests.isEmpty }
    var canProceedFromExperience: Bool { selectedExperience != nil }
    var canProceedFromReadingStyle: Bool { selectedReadingStyle != nil }

    /// Steps 2–4 only — the "bounded sequence" feeling applies specifically to the
    /// preference-gathering steps, never to the intro, the real reading, or notifications.
    var showsProgressDots: Bool {
        step == .interests || step == .experience || step == .readingStyle
    }

    var canGoBack: Bool { step != .introduction }

    init(
        profileRepository: ProfileRepository,
        preferencesRepository: PreferencesRepository,
        notificationPermissionRequester: NotificationPermissionRequesting = SystemNotificationPermissionRequester(),
        onComplete: (() -> Void)? = nil
    ) {
        self.profileRepository = profileRepository
        self.preferencesRepository = preferencesRepository
        self.notificationPermissionRequester = notificationPermissionRequester
        self.onComplete = onComplete
    }

    static let defaultNotificationTime: Date = {
        var components = DateComponents()
        components.hour = 8
        components.minute = 0
        return Calendar.current.date(from: components) ?? Date()
    }()

    // MARK: - Navigation

    func goBack() {
        guard let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        step = previous
    }

    func advanceFromIntroduction() {
        step = .interests
    }

    func advanceFromInterests() {
        guard canProceedFromInterests else { return }
        step = .experience
    }

    func advanceFromExperience() {
        guard canProceedFromExperience else { return }
        step = .readingStyle
    }

    /// Persists here, before step 5 launches — the first interpretation the user ever
    /// sees must already reflect these answers (§7.2's framing text).
    func advanceFromReadingStyle() {
        guard canProceedFromReadingStyle, let experience = selectedExperience, let readingStyle = selectedReadingStyle else {
            return
        }
        try? profileRepository.updateOnboardingAnswers(
            interests: Array(selectedInterests),
            experienceLevel: experience,
            readingStyle: readingStyle
        )
        step = .firstReading
    }

    /// Called once the embedded `ReadingFlowView` has reached its interpretation screen —
    /// the "real reading" requirement of step 5 is satisfied at that point.
    func advanceFromFirstReading() {
        step = .notifications
    }

    // MARK: - Step 6 — Notifications (framing + default time only; file 17 schedules)

    func acceptNotifications() {
        isRequestingNotificationPermission = true
        Task {
            let granted = await notificationPermissionRequester.requestAuthorization()
            isRequestingNotificationPermission = false
            try? preferencesRepository.setNotificationPreference(
                category: "dailyCard",
                isEnabled: granted,
                timeOfDay: dailyCardTime
            )
            finish()
        }
    }

    /// Declining must be frictionless and never re-prompted again this session (§7.2,
    /// §15) — there is nothing left to ask once this is called; onboarding simply ends.
    func declineNotifications() {
        try? preferencesRepository.setNotificationPreference(category: "dailyCard", isEnabled: false, timeOfDay: nil)
        // File 17 step 2: the 14-day re-ask cooldown starts here too — declining this
        // in-app pre-ask never shows the real system prompt, so `NotificationPermissionCoordinator`
        // (which only wraps `acceptNotifications`'s path) never gets a chance to record it.
        NotificationPermissionRequestStore.lastRequestedAt = Date()
        finish()
    }

    private func finish() {
        try? profileRepository.completeOnboarding()
        onComplete?()
    }
}
