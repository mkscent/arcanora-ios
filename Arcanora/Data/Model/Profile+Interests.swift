//
//  Profile+Interests.swift
//  Arcanora
//
//  Ergonomic array access over the JSON-encoded `interestsJSON` attribute. §7.2 step 2:
//  multi-select chips (Love, Career, Personal growth, Relationships, Spirituality,
//  General guidance), minimum one.
//

import Foundation

extension Profile {
    var interests: [String] {
        get { JSONStringList.decode(interestsJSON) }
        set { interestsJSON = JSONStringList.encode(newValue) }
    }
}
