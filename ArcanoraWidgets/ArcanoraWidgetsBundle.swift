//
//  ArcanoraWidgetsBundle.swift
//  ArcanoraWidgets
//
//  File 20 step 1: one widget extension, one widget kind (V1.2 scope names only the Daily
//  Card widget in Small/Medium/Lock Screen — a `WidgetBundle` is still the right shape
//  even for one widget, since it's the extension's actual entry point and leaves room to
//  add another kind later without restructuring).
//

import WidgetKit
import SwiftUI

@main
struct ArcanoraWidgetsBundle: WidgetBundle {
    var body: some Widget {
        DailyCardWidget()
    }
}
