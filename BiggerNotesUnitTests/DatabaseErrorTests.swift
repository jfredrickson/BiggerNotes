//
//  DatabaseErrorTests.swift
//  BiggerNotesUnitTests
//

import CoreData
import Foundation
import Testing
@testable import BiggerNotes

// Verifies that the app reports a database that can't be opened, and doesn't crash without one.
@MainActor
struct DatabaseErrorTests {
    private let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).sqlite")
    private let contents = Data("This is not a database".utf8)
    private let noteStore: NoteStore

    init() throws {
        try contents.write(to: fileURL)
        noteStore = NoteStore(withPersistenceController: PersistenceController(localStoreURL: fileURL))
    }

    @Test func reportsErrorAndLeavesFileAlone() throws {
        #expect(noteStore.errorMessage?.contains("Your notes couldn't be opened") == true)
        #expect(try Data(contentsOf: fileURL) == contents)
    }

    @Test func launchCleanupKeepsErrorMessage() {
        let errorMessage = noteStore.errorMessage

        noteStore.deleteAll(onlyTrashed: true)
        noteStore.prune()

        #expect(noteStore.errorMessage == errorMessage)
    }

    @Test func editingDoesNotCrash() {
        let editor = NoteEditorModel(route: .draft(UUID()), noteStore: noteStore)

        editor.text = "Hello"
        editor.toggleFavorite()
        #expect(editor.text == "Hello")
        #expect(editor.isFavorite)

        editor.close()
        editor.trash()
        noteStore.restoreRecentlyTrashedNote()
        noteStore.deleteAll()
    }

    @Test func workingDatabaseHasNoError() {
        #expect(NoteStore(withPersistenceController: PersistenceController(inMemory: true)).errorMessage == nil)
    }
}
