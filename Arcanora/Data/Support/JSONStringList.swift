//
//  JSONStringList.swift
//  Arcanora
//
//  A handful of attributes (Profile.interests, CardMeaning.keywords/relatedCards) are
//  small string lists. CloudKit mirroring works with plain attribute types most reliably,
//  so these are stored as JSON-encoded String attributes rather than Transformable, with
//  ergonomic array access layered on top at the model-extension level.
//

import Foundation

enum JSONStringList {
    static func encode(_ values: [String]) -> String {
        guard let data = try? JSONEncoder().encode(values), let string = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return string
    }

    static func decode(_ json: String?) -> [String] {
        guard let json, let data = json.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }
}
