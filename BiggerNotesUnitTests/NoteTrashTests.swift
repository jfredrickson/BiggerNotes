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
