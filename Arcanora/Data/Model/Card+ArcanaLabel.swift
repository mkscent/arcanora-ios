//
//  Card+ArcanaLabel.swift
//  Arcanora
//
//  Shared "Major XVII" / "Cups" style label, used by Home's arcana badge and the reading
//  screen's card identity header — extracted so both render identical text instead of two
//  independent roman-numeral implementations.
//

import Foundation

extension Card {
    var arcanaLabel: String {
        guard arcana == "major" else { return suit?.capitalized ?? "" }
        return "Major \(Self.romanNumeral(number))"
    }

    static func romanNumeral(_ number: Int32) -> String {
        guard number > 0 else { return "0" }
        let table: [(Int32, String)] = [
            (1000, "M"), (900, "CM"), (500, "D"), (400, "CD"),
            (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
            (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I"),
        ]
        var remaining = number
        var result = ""
        for (value, symbol) in table {
            while remaining >= value {
                result += symbol
                remaining -= value
            }
        }
        return result
    }
}
