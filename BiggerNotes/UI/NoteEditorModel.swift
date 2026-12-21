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
    private let note: Note
    private let noteStore: NoteStore
    private let autosaveDelay: Duration
    private var autosaveTask: Task<Void, Never>?
    private var noteChanges: AnyCancellable?

    init(note: Note, noteStore: NoteStore, autosaveDelay: Duration = .seconds(1)) {
        self.note = note
        self.noteStore = noteStore
        self.autosaveDelay = autosaveDelay
        // Pass on all changes to the note, including ones synced from other devices
        noteChanges = note.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    var text: String {
        get { note.content ?? "" }
        set {
            note.content = newValue
            scheduleAutosave()
        }
    }

    var isFavorite: Bool { note.favorite }

    func toggleFavorite() {
        noteStore.toggleFavorite(note)
    }

    func trash() {
        noteStore.trash(note)
    }

    // Save any remaining changes when the note is closed
    func close() {
        autosaveTask?.cancel()
        noteStore.save()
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
