//
//  JournalExportService.swift
//  Arcanora
//
//  §13's export requirement: Markdown + PDF, generated entirely on device from the local
//  store — never a JSON dump, never a network call. Premium-gated at the Journal UI's
//  trigger point (this type itself has no opinion on entitlement); file 18's
//  account-deletion flow calls these same generation methods directly, for free, per the
//  brief's explicit coordination note (step 11) — that's why gating lives at the call
//  site, not inside this service.
//

import CoreData
import UIKit

protocol JournalExportService {
    func generateMarkdown(entries: [JournalEntry]) -> String
    func generatePDF(entries: [JournalEntry]) throws -> Data
}

enum JournalExportError: Error {
    case renderingFailed
}

final class OnDeviceJournalExportService: JournalExportService {
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        return formatter
    }()

    func generateMarkdown(entries: [JournalEntry]) -> String {
        let sorted = entries.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
        var lines = ["# Arcanora Journal Export", "", "\(sorted.count) entries", ""]
        for entry in sorted {
            lines.append(contentsOf: markdownSection(for: entry))
        }
        return lines.joined(separator: "\n")
    }

    func generatePDF(entries: [JournalEntry]) throws -> Data {
        let markdown = generateMarkdown(entries: entries)
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter at 72dpi
        let margin: CGFloat = 48

        let formatter = UISimpleTextPrintFormatter(text: markdown)
        formatter.font = .systemFont(ofSize: 11)

        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        renderer.setValue(pageBounds, forKey: "paperRect")
        renderer.setValue(pageBounds.insetBy(dx: margin, dy: margin), forKey: "printableRect")

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, pageBounds, nil)
        defer { UIGraphicsEndPDFContext() }

        let pageCount = renderer.numberOfPages
        guard pageCount > 0 else { throw JournalExportError.renderingFailed }
        for pageIndex in 0..<pageCount {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: pageIndex, in: UIGraphicsGetPDFContextBounds())
        }

        return data as Data
    }

    // MARK: - Markdown assembly

    private func markdownSection(for entry: JournalEntry) -> [String] {
        var lines: [String] = []
        let date = entry.createdAt.map { Self.dateFormatter.string(from: $0) } ?? "Undated"
        lines.append("## \(date)")
        lines.append("")

        if let reading = entry.reading {
            if let spreadName = reading.spreadNameSnapshot {
                lines.append("**Spread:** \(spreadName)")
            }
            if let question = reading.question, !question.isEmpty {
                lines.append("**Question:** \(question)")
            }
            lines.append("")
            lines.append("### Cards")
            for card in reading.cards.sorted(by: { $0.positionIndex < $1.positionIndex }) {
                let orientation = card.isReversed ? "reversed" : "upright"
                let clarificationTag = card.isClarification ? " (Clarification)" : ""
                let positionSuffix = card.positionLabel.map { " — \($0)" } ?? ""
                lines.append("- \(card.card?.name ?? "Unknown card") (\(orientation))\(clarificationTag)\(positionSuffix)")
            }
            lines.append("")

            let messages = Self.sortedMessages(reading.aiConversation)
            if !messages.isEmpty {
                lines.append("### Conversation")
                for message in messages {
                    lines.append("**\(Self.speakerLabel(for: message.role)):** \(message.content ?? "")")
                    lines.append("")
                }
            }
        }

        if let note = entry.note, !note.isEmpty {
            lines.append("### Note")
            lines.append(note)
            lines.append("")
        }

        let metadata = metadataLine(for: entry)
        if let metadata {
            lines.append(metadata)
            lines.append("")
        }

        lines.append("---")
        lines.append("")
        return lines
    }

    private func metadataLine(for entry: JournalEntry) -> String? {
        var parts: [String] = []
        if let mood = entry.mood?.label { parts.append("Mood: \(mood)") }
        let tags = ((entry.tags as? Set<Tag>) ?? []).compactMap(\.label).sorted()
        if !tags.isEmpty { parts.append("Tags: \(tags.joined(separator: ", "))") }
        if entry.isFavourite { parts.append("Favourited") }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    private static func sortedMessages(_ conversation: AIConversation?) -> [AIMessage] {
        guard let conversation else { return [] }
        return ((conversation.messages as? Set<AIMessage>) ?? []).sorted {
            ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast)
        }
    }

    private static func speakerLabel(for role: String?) -> String {
        switch role {
        case AIMessageRole.user.rawValue: return "You"
        case AIMessageRole.assistant.rawValue: return "Arcanora"
        default: return "Note"
        }
    }
}
