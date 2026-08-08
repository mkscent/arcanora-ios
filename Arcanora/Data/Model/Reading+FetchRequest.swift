//
//  Reading+FetchRequest.swift
//  Arcanora
//
//  Xcode only auto-generates `fetchRequest()` for entities with Class Definition codegen.
//  Reading and ReadingCard are manual (see their +CoreDataClass files), so this is written
//  by hand.
//

import CoreData

extension Reading {
    @nonobjc class func fetchRequest() -> NSFetchRequest<Reading> {
        NSFetchRequest<Reading>(entityName: "Reading")
    }
}

extension ReadingCard {
    @nonobjc class func fetchRequest() -> NSFetchRequest<ReadingCard> {
        NSFetchRequest<ReadingCard>(entityName: "ReadingCard")
    }
}
