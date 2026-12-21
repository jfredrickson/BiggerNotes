//
//  TestSupport.swift
//  BiggerNotesUnitTests
//

import CoreData
@testable import BiggerNotes

extension PersistenceController {
    // The contents of all notes that have actually been saved, ignoring unsaved changes
    func savedContents() throws -> [String] {
        let context = container.newBackgroundContext()
        return try context.performAndWait {
            try context.fetch(NSFetchRequest<Note>(entityName: "Note")).map { $0.content ?? "" }
        }
    }
}

// Wait up to 5 seconds for a condition to become true
@MainActor
func waitUntil(_ condition: () throws -> Bool) async throws -> Bool {
    for _ in 0..<100 {
        if try condition() { return true }
        try await Task.sleep(for: .milliseconds(50))
    }
    return false
}
