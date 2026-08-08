//
//  BiometricAuthenticating.swift
//  Arcanora
//
//  §17.2: the Journal tab's Face ID/passcode lock. `.deviceOwnerAuthentication` (rather
//  than `.deviceOwnerAuthenticationWithBiometrics`) is the one LAPolicy that automatically
//  offers the passcode fallback when biometrics fail or aren't available — exactly the
//  acceptance criterion ("Face ID fails, a passcode fallback is offered") without this
//  type having to orchestrate the fallback itself.
//

import Foundation
import LocalAuthentication

protocol BiometricAuthenticating {
    func authenticate(reason: String) async -> Bool
}

final class LAContextBiometricAuthenticator: BiometricAuthenticating {
    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return false
        }

        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
