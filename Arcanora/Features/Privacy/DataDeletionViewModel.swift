//
//  DataDeletionViewModel.swift
//  Arcanora
//
//  File 18 step 11: export and full deletion share this screen because the honest
//  sequence is export-first, delete-second — `exportedJournalPDFURL()` calls
//  `JournalExportService` directly, ungated, per that type's own coordination note (file 13
//  premium-gates the *same* generation methods at its own call site; this one doesn't).
//

import Combine
import CoreData
import Foundation

@MainActor
final class DataDeletionViewModel: ObservableObject {
    @Published private(set) var didDeleteEverything = false
    /// §6.10 Error state: a failed deletion must say so, not leave the button silently
    /// doing nothing.
    @Published var errorMessage: String?

    private let journalRepository: JournalRepository
    private let journalDeletionService: DeletionService
    private let exportService: JournalExportService
    private let fullAccountDeletionService: FullAccountDeletionService

    init(
        journalRepository: JournalRepository,
        journalDeletionService: DeletionService,
        exportService: JournalExportService,
        fullAccountDeletionService: FullAccountDeletionService
    ) {
        self.journalRepository = journalRepository
        self.journalDeletionService = journalDeletionService
        self.exportService = exportService
        self.fullAccountDeletionService = fullAccountDeletionService
    }

    /// `nil` when there's nothing to export, or generation fails — callers treat both the
    /// same way (no export offered), rather than surfacing a technical error for what is,
    /// either way, a non-blocking convenience step ahead of a delete the user already
    /// asked for.
    func exportedJournalPDFURL() -> URL? {
        let entries = (try? journalRepository.entries(includeArchived: true, includeDeleted: false)) ?? []
        guard !entries.isEmpty, let data = try? exportService.generatePDF(entries: entries) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Arcanora-Journal-\(UUID().uuidString).pdf")
        guard (try? data.write(to: url)) != nil else { return nil }
        return url
    }

    func deleteAllJournalContent() {
        errorMessage = nil
        do {
            try journalDeletionService.deleteAllJournalContent()
        } catch {
            errorMessage = "That didn't go through. Try again?"
        }
    }

    func deleteEverything() {
        errorMessage = nil
        do {
            try fullAccountDeletionService.deleteEverything()
            didDeleteEverything = true
        } catch {
            errorMessage = "That didn't go through. Try again?"
        }
    }
}

extension DataDeletionViewModel {
    static func makeDefault() -> DataDeletionViewModel {
        let context = PersistenceController.shared.container.viewContext
        let journalRepository = CoreDataJournalRepository(context: context)
        let userRepository = CoreDataUserRepository(context: context)
        let journalDeletionService = JournalDeletionService(journalRepository: journalRepository)
        let fullAccountDeletionService = CoreDataFullAccountDeletionService(
            context: context,
            journalDeletionService: journalDeletionService,
            userRepository: userRepository
        )
        return DataDeletionViewModel(
            journalRepository: journalRepository,
            journalDeletionService: journalDeletionService,
            exportService: OnDeviceJournalExportService(),
            fullAccountDeletionService: fullAccountDeletionService
        )
    }
}
