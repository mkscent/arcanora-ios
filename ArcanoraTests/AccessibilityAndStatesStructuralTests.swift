//
//  AccessibilityAndStatesStructuralTests.swift
//  ArcanoraTests
//
//  Implementation file 19's own step 9: "a repeatable accessibility audit checklist...
//  re-run any time a new screen is added." The markdown checklist
//  (docs/accessibility-and-states-checklist.md) is the human-facing half; these are the
//  parts of it precise enough to assert on directly, so a future `EmptyStateView(message:
//  "No entries")` regression fails CI rather than waiting for the next manual pass.
//

import XCTest
@testable import Arcanora

final class AccessibilityAndStatesStructuralTests: XCTestCase {
    private func swiftFiles(under relativePath: String) throws -> [URL] {
        let thisFile = URL(fileURLWithPath: #filePath)
        // ArcanoraTests/AccessibilityAndStatesStructuralTests.swift -> repo root
        let repoRoot = thisFile.deletingLastPathComponent().deletingLastPathComponent()
        let directory = repoRoot.appendingPathComponent(relativePath)

        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    // MARK: - §6.10 Empty state: an invitation, never an absence

    func testNoEmptyStateMessageReadsAsAnAbsence() throws {
        let files = try swiftFiles(under: "Arcanora")
        XCTAssertFalse(files.isEmpty, "sanity check: the app source directory must actually be found for this search to mean anything")

        // The PRD's own forbidden example is "No entries" — generalized to any "No <noun>"
        // opener, plus the literal "is empty" phrasing this file's audit found and fixed.
        let forbiddenPattern = try NSRegularExpression(pattern: #"EmptyStateView\(\s*message:\s*"([^"]*)""#)

        var violations: [String] = []
        for file in files {
            let contents = try String(contentsOf: file, encoding: .utf8)
            let range = NSRange(contents.startIndex..., in: contents)
            forbiddenPattern.enumerateMatches(in: contents, range: range) { match, _, _ in
                guard let match, let messageRange = Range(match.range(at: 1), in: contents) else { return }
                let message = String(contents[messageRange])
                let lowercased = message.lowercased()
                if lowercased.hasPrefix("no ") || lowercased.contains("is empty") || lowercased.contains("nothing here") {
                    violations.append("\(file.lastPathComponent): \"\(message)\"")
                }
            }
        }

        XCTAssertTrue(
            violations.isEmpty,
            "Empty-state copy must read as an invitation, never an absence (§6.10 — PRD's own example: "
                + "\"Your readings will gather here,\" not \"No entries\"). Violations: \(violations.joined(separator: "; "))"
        )
    }

    // MARK: - §6.11: gold is never used for body-paragraph (reading) text

    func testAccentGoldIsNeverAppliedToBodyReadText() throws {
        let files = try swiftFiles(under: "Arcanora")
        XCTAssertFalse(files.isEmpty)

        // Deliberately narrow to `.bodyRead` (the serif *reading/prose* style) only —
        // `.bodyUI` is legitimately used for short UI chrome (buttons, chips, fields), and
        // this file's own audit confirmed `TextButton`'s gold label on `.bodyUI` is an
        // intentional, documented carve-out (a button, not a paragraph). "Body text" in
        // the PRD's "gold is never used for body text" means paragraph prose specifically.
        for file in files {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains(".foregroundStyle(Color.accentGold)") {
                let windowStart = max(0, index - 3)
                let windowEnd = min(lines.count, index + 4)
                let window = lines[windowStart..<windowEnd].joined(separator: "\n")
                XCTAssertFalse(
                    window.contains(".font(.bodyRead)"),
                    "\(file.lastPathComponent):\(index + 1) applies Color.accentGold near a bodyRead font — gold must never be body/reading text (§6.11)"
                )
            }
        }
    }
}
