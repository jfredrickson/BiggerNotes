//
//  TestSupport.swift
//  BiggerNotesUnitTests
//

import CoreData
import SwiftUI
import Testing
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

// Display a view in a new window. Hide the window when finished with it.
@MainActor
func show(_ view: some View) throws -> UIWindow {
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    return window
}

// Wait at least 5 seconds for a condition to become true
@MainActor
func waitUntil(_ condition: () throws -> Bool) async throws -> Bool {
    for _ in 0..<100 {
        if try condition() { return true }
        try await Task.sleep(for: .milliseconds(50))
    }
    return false
}
