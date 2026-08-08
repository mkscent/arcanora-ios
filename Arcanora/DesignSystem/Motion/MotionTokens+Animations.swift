//
//  MotionTokens+Animations.swift
//  Arcanora
//
//  Idiomatic `Animation.motionX` call-site names for the general-purpose tokens (§6.6) —
//  button press, sheet dismiss, tab change, screen push, card movement/spread layout.
//  `motion/ritual` is deliberately not exposed here: it belongs to the reveal flip alone
//  (`RevealSequenceView`) and must never be reused elsewhere in the app.
//

import SwiftUI

extension Animation {
    /// Selection, toggles, chip states. 120ms easeOut.
    static let motionInstant = Motion.instant
    /// Button press, sheet dismiss, tab change. 220ms easeOut(0.2, 0, 0, 1).
    static let motionQuick = Motion.quick
    /// Screen push, sheet present. 320ms easeInOut.
    static let motionStandard = Motion.standard
    /// Card movement, spread layout. spring(response 0.5, damping 0.85).
    static let motionDeliberate = Motion.deliberate
}
