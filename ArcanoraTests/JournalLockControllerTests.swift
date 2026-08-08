//
//  JournalLockControllerTests.swift
//  ArcanoraTests
//
//  Covers implementation file 13 step 7/§21.3: the Journal tab's Face ID/passcode lock —
//  disabled means always-unlocked, enabled requires authentication, a failed attempt
//  surfaces a message rather than silently doing nothing, and the tab re-locks the instant
//  the scene leaves `.active` while locking is enabled (the mechanism the app-switcher
//  snapshot exclusion depends on).
//

import CoreData
import XCTest
@testable import Arcanora

private final class FakeBiometricAuthenticator: BiometricAuthenticating {
    var result = true
    private(set) var callCount = 0

    func authenticate(reason: String) async -> Bool {
        callCount += 1
        return result
    }
}

@MainActor
final class JournalLockControllerTests: XCTestCase {
    private var controller: PersistenceController!
    private var context: NSManagedObjectContext!
    private var preferencesRepository: PreferencesRepository!
    private var authenticator: FakeBiometricAuthenticator!

    override func setUpWithError() throws {
        controller = .inMemory
        context = controller.container.viewContext
        let userRepository = CoreDataUserRepository(context: context)
        preferencesRepository = CoreDataPreferencesRepository(context: context, userRepository: userRepository)
        authenticator = FakeBiometricAuthenticator()
    }

    private func makeLockController() -> JournalLockController {
        JournalLockController(preferencesRepository: preferencesRepository, authenticator: authenticator)
    }

    func testLockDisabledByDefaultNeverPromptsAndIsAlwaysUnlocked() {
        let lockController = makeLockController()
        XCTAssertFalse(lockController.isLockEnabled)

        lockController.handleTabBecameVisible()

        XCTAssertTrue(lockController.isUnlocked)
        XCTAssertEqual(authenticator.callCount, 0)
    }

    func testEnabledLockRequiresSuccessfulAuthenticationToUnlock() async throws {
        let lockController = makeLockController()
        lockController.setLockEnabled(true)
        authenticator.result = true

        await lockController.authenticate()

        XCTAssertTrue(lockController.isUnlocked)
        XCTAssertNil(lockController.authenticationFailedMessage)
    }

    func testFailedAuthenticationSurfacesAMessageRatherThanSilentlyFailing() async throws {
        let lockController = makeLockController()
        lockController.setLockEnabled(true)
        authenticator.result = false

        await lockController.authenticate()

        XCTAssertFalse(lockController.isUnlocked)
        XCTAssertNotNil(lockController.authenticationFailedMessage)
    }

    func testScenePhaseLeavingActiveRelocksWhenLockIsEnabled() async throws {
        let lockController = makeLockController()
        lockController.setLockEnabled(true)
        authenticator.result = true
        await lockController.authenticate()
        XCTAssertTrue(lockController.isUnlocked)

        lockController.handleScenePhaseChange(.background)

        XCTAssertFalse(lockController.isUnlocked, "content must re-lock before the system can snapshot it")
    }

    func testScenePhaseChangeIsANoOpWhenLockIsDisabled() {
        let lockController = makeLockController()
        lockController.setLockEnabled(false)
        lockController.handleTabBecameVisible()
        XCTAssertTrue(lockController.isUnlocked)

        lockController.handleScenePhaseChange(.background)

        XCTAssertTrue(lockController.isUnlocked, "nothing to protect when the lock was never enabled")
    }

    func testDisablingTheLockImmediatelyUnlocks() {
        let lockController = makeLockController()
        lockController.setLockEnabled(true)
        XCTAssertFalse(lockController.isUnlocked)

        lockController.setLockEnabled(false)

        XCTAssertTrue(lockController.isUnlocked)
    }
}
