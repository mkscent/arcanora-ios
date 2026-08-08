//
//  FirstReadingStepView.swift
//  Arcanora
//
//  §7.2 step 5: the full reading flow (file 05), for real, with live AI interpretation —
//  not a mocked demo. Exempt from every free-tier allowance (§9.4/§13.2). Not skippable:
//  no close button is wired (unlike every other `ReadingFlowView` presentation in the
//  app), and the only way past this screen is reaching the interpretation step for real.
//

import CoreData
import SwiftUI

struct FirstReadingStepView: View {
    let onReachedInterpretation: () -> Void

    @StateObject private var readingViewModel: ReadingFlowViewModel

    init?(onReachedInterpretation: @escaping () -> Void) {
        let context = PersistenceController.shared.container.viewContext
        let contentRepository = CoreDataContentRepository(context: context)
        guard let oneCardSpread = try? contentRepository.spread(slug: "one-card") else { return nil }
        guard let viewModel = ReadingFlowViewModel.makeDefault(
            entryContext: .presetSpread(oneCardSpread),
            isExemptFromAllowance: true
        ) else {
            return nil
        }

        self.onReachedInterpretation = onReachedInterpretation
        _readingViewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ReadingFlowView(viewModel: readingViewModel)

            if readingViewModel.step == .interpretation {
                VStack {
                    PrimaryButton(title: "Continue", action: onReachedInterpretation)
                }
                .padding(Spacing.screenMargin)
                .background(
                    LinearGradient(
                        colors: [Color.surfaceVoid.opacity(0), Color.surfaceVoid],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .allowsHitTesting(false)
                )
                .transition(.opacity)
            }
        }
        .animation(Motion.quick, value: readingViewModel.step)
    }
}
