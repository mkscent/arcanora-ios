//
//  InsightRepository.swift
//  Arcanora
//
//  Storage only — the computation in §10 belongs to file 15. `InsightRun` records what was
//  computed, when, and against what sample, so an insight can be explained and audited
//  after the fact (§11.2).
//

import CoreData

struct InsightDraft {
    let type: String
    let summary: String
    let detail: String?
    let deviationScore: Double?
    let sampleSize: Int?
    let isSurfaced: Bool
}

protocol InsightRepository {
    @discardableResult
    func recordRun(
        sampleReadingCount: Int,
        sampleJournalCount: Int,
        engineVersion: String,
        insights: [InsightDraft]
    ) throws -> InsightRun

    func latestRun() throws -> InsightRun?
    func surfacedInsight() throws -> Insight?
}

final class CoreDataInsightRepository: InsightRepository {
    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    @discardableResult
    func recordRun(
        sampleReadingCount: Int,
        sampleJournalCount: Int,
        engineVersion: String,
        insights: [InsightDraft]
    ) throws -> InsightRun {
        let now = Date()

        let run = InsightRun(context: context)
        run.id = UUID()
        run.runAt = now
        run.engineVersion = engineVersion
        run.readingCountAtRun = Int32(sampleReadingCount)
        run.journalCountAtRun = Int32(sampleJournalCount)
        run.createdAt = now
        run.modifiedAt = now

        for draft in insights {
            let insight = Insight(context: context)
            insight.id = UUID()
            insight.type = draft.type
            insight.summary = draft.summary
            insight.detail = draft.detail
            insight.deviationScore = draft.deviationScore ?? 0
            if let sampleSize = draft.sampleSize {
                insight.sampleSize = Int32(sampleSize)
            }
            insight.isSurfaced = draft.isSurfaced
            insight.computedAt = now
            insight.createdAt = now
            insight.modifiedAt = now
            insight.run = run
        }

        try context.save()
        return run
    }

    func latestRun() throws -> InsightRun? {
        let request = InsightRun.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "runAt", ascending: false)]
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    func surfacedInsight() throws -> Insight? {
        let request = Insight.fetchRequest()
        request.predicate = NSPredicate(format: "isSurfaced == YES")
        request.sortDescriptors = [NSSortDescriptor(key: "computedAt", ascending: false)]
        request.fetchLimit = 1
        return try context.fetch(request).first
    }
}
