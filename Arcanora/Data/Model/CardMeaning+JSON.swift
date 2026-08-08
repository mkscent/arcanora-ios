//
//  CardMeaning+JSON.swift
//  Arcanora
//
//  Ergonomic array access over the JSON-encoded list attributes. File 02 populates the
//  actual authored content; this just defines the access convention those writers use.
//

import Foundation

extension CardMeaning {
    var keywords: [String] {
        get { JSONStringList.decode(keywordsJSON) }
        set { keywordsJSON = JSONStringList.encode(newValue) }
    }

    /// Stable content slugs (e.g. "the-magician"), not local Core Data UUIDs — the content
    /// bundle references related cards by slug, and the device-generated UUID doesn't
    /// exist until the card is loaded (file 02). Resolve to an actual `Card` via
    /// `ContentRepository` at read time.
    var relatedCardSlugs: [String] {
        get { JSONStringList.decode(relatedCardIDsJSON) }
        set { relatedCardIDsJSON = JSONStringList.encode(newValue) }
    }
}
