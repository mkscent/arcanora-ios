//
//  Motion+Tokens.swift
//  Arcanora
//
//  Design tokens — motion durations, curves and springs. PRD §6.6.
//  Values only. The reveal sequence itself is built in file 04.
//

import SwiftUI

enum Motion {
    // MARK: Durations (seconds)

    static let instantDuration: Double = 0.12
    static let quickDuration: Double = 0.22
    static let standardDuration: Double = 0.32
    static let deliberateDuration: Double = 0.52
    static let ritualDuration: Double = 0.9

    // MARK: Curves

    /// Selection, toggles, chip states.
    static let instant = Animation.easeOut(duration: instantDuration)
    /// Button press, sheet dismiss, tab change.
    static let quick = Animation.timingCurve(0.2, 0, 0, 1, duration: quickDuration)
    /// Screen push, sheet present.
    static let standard = Animation.easeInOut(duration: standardDuration)
    /// Card movement, spread layout.
    static let deliberate = Animation.spring(response: 0.5, dampingFraction: 0.85)
    /// The reveal flip only.
    static let ritual = Animation.spring(response: 0.55, dampingFraction: 0.80)
}
