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
        note = noteStore.create(content: "Old")
    }

    private func makeEditor(autosaveDelay: Duration) -> NoteEditorModel {
        NoteEditorModel(route: .note(note), noteStore: noteStore, autosaveDelay: autosaveDelay)
    }

    @Test func savesAfterTypingPauses() async throws {
        let editor = makeEditor(autosaveDelay: .milliseconds(200))

        editor.text = "H"
        editor.text = "Hi"

        #expect(note.content == "Hi")
        #expect(try persistence.savedContents() == ["Old"], "Nothing should be saved while typing")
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

    @Test func typingInNoteTrashedByAnotherWindowRestoresIt() {
        let editor = makeEditor(autosaveDelay: .seconds(60))
        let otherWindow = makeEditor(autosaveDelay: .seconds(60))

        otherWindow.trash()
        editor.text = "Still writing"

        #expect(!note.trashed)
        #expect(noteStore.recentlyTrashedNote == nil)
        #expect(otherWindow.text == "Still writing")
    }

    // The text view can still report changes while it closes, such as an autocorrection
    @Test func lateChangeAfterTrashingKeepsNoteInTrash() {
        let editor = makeEditor(autosaveDelay: .seconds(60))

        editor.trash()
        editor.text = "Autocorrected"

        #expect(note.trashed)
        #expect(noteStore.recentlyTrashedNote == note)
    }

    @Test func togglesFavorite() {
        let editor = makeEditor(autosaveDelay: .seconds(60))

        editor.toggleFavorite()
        #expect(editor.isFavorite)
        #expect(note.favorite)

        editor.toggleFavorite()
        #expect(!editor.isFavorite)
    }

    // MARK: - Drafts

    private func makeDraftEditor(_ id: UUID = UUID()) -> NoteEditorModel {
        NoteEditorModel(route: .draft(id), noteStore: noteStore, autosaveDelay: .seconds(60))
    }

    @Test func blankDraftIsNeverStored() throws {
        let editor = makeDraftEditor()

        editor.toggleFavorite()
        editor.text = ""
        editor.close()
        editor.trash()

        #expect(try persistence.savedContents() == ["Old"])
        #expect(noteStore.recentlyTrashedNote == nil)
    }

    @Test func typingStoresDraftWithItsIDAndFavorite() throws {
        let id = UUID()
        let editor = makeDraftEditor(id)

        editor.toggleFavorite()
        #expect(editor.isFavorite)
        editor.text = "H"
        editor.text = "Hi"
        editor.close()

        let stored = try #require(noteStore.note(withID: id))
        #expect(stored.content == "Hi")
        #expect(stored.favorite)
        #expect(Set(try persistence.savedContents()) == ["Old", "Hi"])
    }

    @Test func sameDraftInTwoWindowsBecomesOneNote() throws {
        let id = UUID()
        let first = makeDraftEditor(id)
        let second = makeDraftEditor(id)

        first.text = "Hello"
        #expect(second.text == "Hello")
        second.text = "Hello there"

        #expect(first.text == "Hello there")
        first.close()
        #expect(Set(try persistence.savedContents()) == ["Old", "Hello there"])
    }

    @Test func typingAfterNoteWasDeletedStoresItAgain() throws {
        let editor = makeEditor(autosaveDelay: .seconds(60))
        noteStore.delete(note)

        editor.text = "Old and new"

        #expect(try persistence.savedContents() == ["Old and new"])
    }
}
