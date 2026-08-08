//
//  RepositoryError.swift
//  Arcanora
//

import Foundation

enum RepositoryError: Error {
    case notFound
    /// Thrown when feature code attempts to modify a record that must not change after
    /// creation — e.g. a completed `Reading` or its `ReadingCard`s (§11.2).
    case immutable(entity: String)
    case invalidState(String)
    case underlying(Error)
}
