//
//  NoteEditorModelTests.swift
//  BiggerNotesUnitTests
//

import Combine
import CoreData
import Testing
@testable import BiggerNotes

@MainActor
struct NoteEditorModelTests {
    private let persistence = PersistenceController(inMemory: true)
    private let noteStore: NoteStore
    private let note: Note

    init() {
        noteStore = NoteStore(withPersistenceController: persistence)
        note = noteStore.new()
    }

    private func makeEditor(autosaveDelay: Duration) -> NoteEditorModel {
        NoteEditorModel(note: note, noteStore: noteStore, autosaveDelay: autosaveDelay)
    }

    @Test func savesAfterTypingPauses() async throws {
        let editor = makeEditor(autosaveDelay: .milliseconds(200))

        editor.text = "H"
        editor.text = "Hi"

        #expect(note.content == "Hi")
        #expect(try persistence.savedContents() == [""], "Nothing should be saved while typing")
        #expect(try await waitUntil { try persistence.savedContents() == ["Hi"] })
    }

    @Test func closingSavesImmediately() throws {
        let editor = makeEditor(autosaveDelay: .seconds(60))

        editor.text = "Hi"
        editor.close()

        #expect(try persistence.savedContents() == ["Hi"])
    }

    // This is what happens when the app goes to the background with a note open
    @Test func savingStoreIncludesUnsavedTyping() throws {
        let editor = makeEditor(autosaveDelay: .seconds(60))

        editor.text = "Hi"
        noteStore.save()

        #expect(try persistence.savedContents() == ["Hi"])
    }

    @Test func showsChangesMadeElsewhere() async throws {
        let editor = makeEditor(autosaveDelay: .seconds(60))
        var changeCount = 0
        let subscription = editor.objectWillChange.sink { changeCount += 1 }
        defer { subscription.cancel() }

        // Save from another context, as iCloud sync does
        let context = persistence.container.newBackgroundContext()
        try context.performAndWait {
            let sameNote = try #require(try context.fetch(NSFetchRequest<Note>(entityName: "Note")).first)
            sameNote.content = "From another device"
            try context.save()
        }

        #expect(try await waitUntil { editor.text == "From another device" })
        #expect(changeCount > 0)
    }

    @Test func togglesFavorite() {
        let editor = makeEditor(autosaveDelay: .seconds(60))

        editor.toggleFavorite()
        #expect(editor.isFavorite)
        #expect(note.favorite)

        editor.toggleFavorite()
        #expect(!editor.isFavorite)
    }
}
