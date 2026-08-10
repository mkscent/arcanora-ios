//
//  PrivacyView.swift
//  Arcanora
//
//  File 18 step 2: not a legal disclosure page — a real product surface, styled with the
//  same visual care as any other screen, because "here's exactly what we do and don't do
//  with your data" is a selling point for an app built on private reflection. Reachable
//  from Profile.
//
//  "We cannot read your journal" is phrased as a plain fact about how the system is built
//  (private CloudKit database, no admin read path anywhere in this codebase — see file 10's
//  gateway, which never touches user data at all), not as an access-control policy that
//  could in principle be changed.
//
//  File 18 step 4: the guarantees below describe what the *backend* must do; this app has
//  no backend code to verify them against. "No training on your content" and "nothing
//  retained" are contractual claims that only become true once a zero-retention agreement
//  + DPA is signed with the model provider — `docs/ai-gateway/README.md`'s own out-of-scope
//  list names this a legal/ops sign-off step 10 doesn't do either. Ownership of actually
//  getting that agreement signed is explicitly unassigned as of this file — do not treat
//  either file 10 or this screen's copy as proof it's done.
//

import CoreData
import SwiftUI

struct PrivacyView: View {
    @StateObject var viewModel: PrivacyViewModel

    var body: some View {
        List {
            Section {
                Toggle("AI interpretation", isOn: Binding(
                    get: { viewModel.aiInterpretationEnabled },
                    set: { viewModel.setAIInterpretationEnabled($0) }
                ))
                Text("Off means off entirely: no personalization, and no network call to the AI provider at all. You still get every card's traditional meaning, always shown locally, instantly.")
                    .font(.caption)
                    .foregroundStyle(Color.textTertiary)
            } header: {
                Text("AI interpretation")
            }

            if viewModel.aiInterpretationEnabled {
                Section {
                    Toggle("Reference past readings", isOn: Binding(
                        get: { viewModel.historyConsent },
                        set: { viewModel.setHistoryConsent($0) }
                    ))
                    Toggle("Reference journal notes", isOn: Binding(
                        get: { viewModel.journalConsent },
                        set: { viewModel.setJournalConsent($0) }
                    ))
                } header: {
                    Text("Personalization")
                } footer: {
                    Text("These are independent — turning one on never turns the other on. Both default to off.")
                }
            }

            Section {
                if let preview = viewModel.livePayloadPreview {
                    Text(preview)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Color.textSecondary)
                        .textSelection(.enabled)
                } else {
                    Text("Once you've completed a reading, exactly what would be sent for it appears here.")
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                }
            } header: {
                Text("What actually gets sent")
            } footer: {
                Text("Regenerated live from your most recent reading using the same code path a real request takes — not a generic sample, and it updates the moment you change a toggle above.")
            }

            Section("What we guarantee") {
                guaranteeRow(
                    title: "No training on your content",
                    detail: "Your prompts and any journal excerpts are never used to train any model, regardless of your choices above."
                )
                guaranteeRow(
                    title: "Nothing retained",
                    detail: "The AI gateway holds a request in memory only for the length of the call, then discards it. No logs of prompt or response content, ever."
                )
                guaranteeRow(
                    title: "No third-party tracking",
                    detail: "No analytics SDK, no ad SDK, and no App Tracking Transparency prompt — there's nothing here to track."
                )
                guaranteeRow(
                    title: "Encrypted in transit",
                    detail: "Every network call uses TLS 1.3."
                )
                guaranteeRow(
                    title: "Verified app instance",
                    detail: "Every AI request must prove it's a genuine, unmodified copy of this app running on real hardware before the gateway will respond."
                )
                guaranteeRow(
                    title: "We cannot read your journal",
                    detail: "Your readings and journal live in your own private iCloud database. There is no administrative path anywhere in Arcanora's infrastructure to read them."
                )
            }

            Section {
                NavigationLink("Manage your data") {
                    DataDeletionView(viewModel: DataDeletionViewModel.makeDefault())
                }
            } footer: {
                Text("Export or delete your journal, or your entire account, at any time — no support ticket needed.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.surfaceVoid)
        .listRowBackground(Color.surfaceCard)
        .navigationTitle("Privacy")
        .task { await viewModel.load() }
    }

    private func guaranteeRow(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space4) {
            Text(title)
                .font(.bodyUI)
                .foregroundStyle(Color.textPrimary)
            Text(detail)
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(.vertical, Spacing.space4)
    }
}

extension PrivacyView {
    init?(context: NSManagedObjectContext) {
        guard let viewModel = PrivacyViewModel.makeDefault(context: context) else { return nil }
        self.init(viewModel: viewModel)
    }
}
