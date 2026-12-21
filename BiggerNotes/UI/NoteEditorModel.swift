//
//  NoteEditorModel.swift
//  BiggerNotes
//

import Combine
import Foundation

// Owns the editing state of a single note.
// Each open note needs to be backed by its own instance of the NoteEditorModel.
@MainActor
final class NoteEditorModel: ObservableObject {
    private let noteID: UUID
    private var note: Note? // Nil for a draft, which isn't stored until it has some text
    private var isDraftFavorite = false
    private var wasTrashedHere = false
    private let noteStore: NoteStore
    private let autosaveDelay: Duration
    private var autosaveTask: Task<Void, Never>?
    private var noteChanges: AnyCancellable?
    private var noteCreated: AnyCancellable?

    init(route: Route, noteStore: NoteStore, autosaveDelay: Duration = .seconds(1)) {
        self.noteID = route.noteID ?? UUID()
        self.noteStore = noteStore
        self.autosaveDelay = autosaveDelay
        if case .note(let note) = route {
            use(note)
        }
        // Another window can have the same note open, and might store it again after it was deleted
        noteCreated = noteStore.noteCreated.sink { [weak self] note in
            guard let self, note.id == self.noteID else { return }
            self.use(note)
        }
    }

    var text: String {
        get { note?.content ?? "" }
        set {
            // A note has no context if it was deleted, for example by another device
            if let note, note.managedObjectContext != nil {
                // If the note was trashed elsewhere, keep it, since it's still being written
                if note.trashed && !wasTrashedHere {
                    noteStore.restore(note)
                }
                note.content = newValue
                scheduleAutosave()
            } else if !newValue.isEmpty {
                noteStore.create(id: noteID, content: newValue, favorite: isFavorite)
            }
        }
    }

    var isFavorite: Bool { note?.favorite ?? isDraftFavorite }

    func toggleFavorite() {
        if let note {
            noteStore.toggleFavorite(note)
        } else {
            objectWillChange.send()
            isDraftFavorite.toggle()
        }
    }

    func trash() {
        if let note {
            wasTrashedHere = true
            noteStore.trash(note)
        }
    }

    // Save any remaining changes when the note is closed, or delete the note if all of its text was erased
    func close() {
        autosaveTask?.cancel()
        noteStore.save()
        if let note {
            noteStore.discardIfEmpty(note)
        }
    }

    private func use(_ note: Note) {
        objectWillChange.send()
        self.note = note
        // Pass on all changes to the note, including ones synced from other devices
        noteChanges = note.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    // Save upon a typing pause. Restart the autosave countdown after every change.
    private func scheduleAutosave() {
        autosaveTask?.cancel()
        autosaveTask = Task { [noteStore, autosaveDelay] in
            try? await Task.sleep(for: autosaveDelay)
            guard !Task.isCancelled else { return }
            noteStore.save()
        }
    }
}
