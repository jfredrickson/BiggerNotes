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
    private let noteService: NoteService

    init() {
        noteService = NoteService(withPersistenceController: persistence)
    }

    private func makeNote(_ content: String) -> Note {
        let note = noteService.new()
        note.content = content
        noteService.save()
        return note
    }

    private func storedContents() throws -> [String?] {
        try persistence.container.viewContext.fetch(NSFetchRequest<Note>(entityName: "Note")).map(\.content)
    }

    @Test func undoRestoresTrashedNote() throws {
        let note = makeNote("Keep me")
        noteService.trash(note)
        #expect(note.trashed)

        noteService.restoreRecentlyTrashedNote()

        #expect(!note.trashed)
        #expect(noteService.recentlyTrashedNote == nil)
        #expect(noteService.errorMessage == nil)
        #expect(try storedContents() == ["Keep me"])
    }

    @Test func purgeOnlyRemovesTrashedNotes() throws {
        _ = makeNote("Keep me")
        noteService.trash(makeNote("Trash me"))

        noteService.deleteAll(onlyTrashed: true)

        #expect(try storedContents() == ["Keep me"])
    }

    @Test(arguments: [true, false])
    func permanentDeletionWithdrawsUndo(onlyTrashed: Bool) {
        noteService.trash(makeNote("Trash me"))

        noteService.deleteAll(onlyTrashed: onlyTrashed)

        #expect(noteService.recentlyTrashedNote == nil)
    }

    @Test func deletingAnotherNoteKeepsUndo() {
        let trashed = makeNote("Trash me")
        noteService.trash(trashed)

        noteService.delete(makeNote("Something else"))

        #expect(noteService.recentlyTrashedNote == trashed)
    }

    // MARK: - Empty notes

    private func makeEmptyNote(age: TimeInterval) -> Note {
        let note = noteService.new()
        note.modified = Date().addingTimeInterval(-age)
        noteService.save()
        return note
    }

    @Test func pruneOnlyRemovesOldEmptyNotes() throws {
        let day = NoteService.emptyNoteLifetime
        let recent = makeEmptyNote(age: day / 2)
        let open = makeEmptyNote(age: day * 2)
        _ = makeEmptyNote(age: day * 2)
        let written = makeNote("Keep me")

        noteService.prune(excluding: [open])

        let remaining = try persistence.container.viewContext.fetch(NSFetchRequest<Note>(entityName: "Note"))
        #expect(Set(remaining) == [recent, open, written])
    }

    @Test func discardOnlyDeletesEmptyNotes() throws {
        let empty = noteService.new()
        noteService.discardIfEmpty(empty)
        noteService.discardIfEmpty(empty) // Already deleted, so this should do nothing
        noteService.discardIfEmpty(makeNote("Keep me"))

        #expect(try storedContents() == ["Keep me"])
        #expect(noteService.errorMessage == nil)
    }

    @Test func undoReportsWhenNoteIsAlreadyGone() throws {
        noteService.trash(makeNote("Trash me"))
        // Delete through a separate service, so this one still offers undo
        NoteService(withPersistenceController: persistence).deleteAll(onlyTrashed: true)

        noteService.restoreRecentlyTrashedNote()

        #expect(noteService.errorMessage != nil)
        #expect(noteService.recentlyTrashedNote == nil)
        #expect(try storedContents().isEmpty)
    }
}
