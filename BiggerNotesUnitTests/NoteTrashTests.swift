//
//  NoteTrashTests.swift
//  BiggerNotesUnitTests
//

import CoreData
import Testing
@testable import BiggerNotes

@MainActor
struct NoteTrashTests {
    private let persistence = PersistenceController(inMemory: true)
    private let noteStore: NoteStore

    init() {
        noteStore = NoteStore(withPersistenceController: persistence)
    }

    private func makeNote(_ content: String) -> Note {
        let note = noteStore.new()
        note.content = content
        noteStore.save()
        return note
    }

    private func storedContents() throws -> [String?] {
        try persistence.container.viewContext.fetch(NSFetchRequest<Note>(entityName: "Note")).map(\.content)
    }

    @Test func undoRestoresTrashedNote() throws {
        let note = makeNote("Keep me")
        noteStore.trash(note)
        #expect(note.trashed)

        noteStore.restoreRecentlyTrashedNote()

        #expect(!note.trashed)
        #expect(noteStore.recentlyTrashedNote == nil)
        #expect(noteStore.errorMessage == nil)
        #expect(try storedContents() == ["Keep me"])
    }

    @Test func purgeOnlyRemovesTrashedNotes() throws {
        _ = makeNote("Keep me")
        noteStore.trash(makeNote("Trash me"))

        noteStore.deleteAll(onlyTrashed: true)

        #expect(try storedContents() == ["Keep me"])
    }

    @Test(arguments: [true, false])
    func permanentDeletionWithdrawsUndo(onlyTrashed: Bool) {
        noteStore.trash(makeNote("Trash me"))

        noteStore.deleteAll(onlyTrashed: onlyTrashed)

        #expect(noteStore.recentlyTrashedNote == nil)
    }

    @Test func deletingAnotherNoteKeepsUndo() {
        let trashed = makeNote("Trash me")
        noteStore.trash(trashed)

        noteStore.delete(makeNote("Something else"))

        #expect(noteStore.recentlyTrashedNote == trashed)
    }

    @Test func findsNoteByID() throws {
        let note = makeNote("Find me")
        _ = makeNote("Not me")

        #expect(noteStore.note(withID: try #require(note.id)) == note)
        #expect(noteStore.note(withID: UUID()) == nil)
    }

    // MARK: - Empty notes

    private func makeEmptyNote(age: TimeInterval) -> Note {
        let note = noteStore.new()
        note.modified = Date().addingTimeInterval(-age)
        noteStore.save()
        return note
    }

    @Test func pruneOnlyRemovesOldEmptyNotes() throws {
        let day = NoteStore.emptyNoteLifetime
        let recent = makeEmptyNote(age: day / 2)
        let open = makeEmptyNote(age: day * 2)
        _ = makeEmptyNote(age: day * 2)
        let written = makeNote("Keep me")

        noteStore.prune(excluding: [open])

        let remaining = try persistence.container.viewContext.fetch(NSFetchRequest<Note>(entityName: "Note"))
        #expect(Set(remaining) == [recent, open, written])
    }

    @Test func discardOnlyDeletesEmptyNotes() throws {
        let empty = noteStore.new()
        noteStore.discardIfEmpty(empty)
        noteStore.discardIfEmpty(empty) // Already deleted, so this should do nothing
        noteStore.discardIfEmpty(makeNote("Keep me"))

        #expect(try storedContents() == ["Keep me"])
        #expect(noteStore.errorMessage == nil)
    }

    @Test func undoReportsWhenNoteIsAlreadyGone() throws {
        noteStore.trash(makeNote("Trash me"))
        // Delete through a separate service, so this one still offers undo
        NoteStore(withPersistenceController: persistence).deleteAll(onlyTrashed: true)

        noteStore.restoreRecentlyTrashedNote()

        #expect(noteStore.errorMessage != nil)
        #expect(noteStore.recentlyTrashedNote == nil)
        #expect(try storedContents().isEmpty)
    }
}
