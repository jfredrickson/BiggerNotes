//
//  NoteStore.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 8/1/22.
//

import Combine
import CoreData
import SwiftUI

// Contains all note data functionality. The app and intents should use the shared instance to ensure
// they agree on data state.
class NoteStore: NSObject, ObservableObject {
    static let shared = NoteStore(withPersistenceController: .shared)

    // How long a stored note may stay empty before it is pruned
    static let emptyNoteLifetime: TimeInterval = 24 * 60 * 60

    private let managedObjectContext: NSManagedObjectContext
    @Published var errorMessage: String?
    @Published var recentlyTrashedNote: Note?

    // Announces each new note, so that every window editing the note with that ID switches to it
    let noteCreated = PassthroughSubject<Note, Never>()
    
    init(withPersistenceController persistenceController: PersistenceController) {
        self.errorMessage = persistenceController.errorMessage
        self.managedObjectContext = persistenceController.container.viewContext
        super.init()
    }

    // Whether the database could be opened. If it couldn't, Core Data crashes when saving or deleting.
    private var isDatabaseOpen: Bool {
        managedObjectContext.persistentStoreCoordinator?.persistentStores.isEmpty == false
    }

    // Save the entire Core Data context
    func save() {
        // If the database isn't open, the user was already told that nothing will be saved
        guard isDatabaseOpen, managedObjectContext.hasChanges else { return }
        do {
            try managedObjectContext.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // Delete empty notes that were left behind, for example because the app was closed right after erasing one.
    // Only call this at launch, when no notes are open. Recent ones are kept, since they may be in use on another device.
    func prune() {
        let cutoff = Date().addingTimeInterval(-NoteStore.emptyNoteLifetime)
        let fetchRequest = NSFetchRequest<Note>(entityName: "Note")
        fetchRequest.predicate = NSPredicate(format: "content == '' AND modified < %@", cutoff as NSDate)
        do {
            try managedObjectContext.fetch(fetchRequest).forEach(delete)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // Delete a note if the user left it empty
    func discardIfEmpty(_ note: Note) {
        // The note has no context if it was already deleted
        guard note.managedObjectContext != nil, !note.isDeleted, note.content?.isEmpty ?? true else { return }
        delete(note)
    }

    // Find a note by its ID
    func note(withID id: UUID) -> Note? {
        let fetchRequest = NSFetchRequest<Note>(entityName: "Note")
        fetchRequest.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        fetchRequest.fetchLimit = 1
        return try? managedObjectContext.fetch(fetchRequest).first
    }

    // Create and save a new note
    @discardableResult
    func create(id: UUID = UUID(), content: String, favorite: Bool = false) -> Note {
        let note = Note(context: managedObjectContext)
        note.id = id
        note.content = content
        note.favorite = favorite
        save()
        noteCreated.send(note)
        return note
    }
    
    // Trash a specific note, or just completely delete it if it's empty
    func trash(_ note: Note) {
        if let content = note.content, !content.isEmpty {
            note.trashed = true
            self.recentlyTrashedNote = note
            save()
        } else {
            delete(note)
        }
    }
    
    // Restore the most recently trashed note
    func restoreRecentlyTrashedNote() {
        if let recentlyTrashedNote {
            restore(recentlyTrashedNote)
        }
        recentlyTrashedNote = nil
    }
    
    // Restore a specific note from the trash
    func restore(_ note: Note) {
        recentlyTrashedNote = nil
        guard exists(note) else {
            errorMessage = "This note was permanently deleted and can't be restored."
            return
        }
        note.trashed = false
        save()
    }

    // Whether a note is still stored. It may have been permanently deleted, possibly by another device.
    private func exists(_ note: Note) -> Bool {
        let fetchRequest = NSFetchRequest<Note>(entityName: "Note")
        fetchRequest.predicate = NSPredicate(format: "SELF == %@", note.objectID)
        return ((try? managedObjectContext.count(for: fetchRequest)) ?? 0) > 0
    }

    // Delete a specific note
    func delete(_ note: Note) {
        managedObjectContext.delete(note)
        if recentlyTrashedNote == note {
            recentlyTrashedNote = nil
        }
        save()
    }
    
    // Delete all notes, optionally only deleting trashed notes
    func deleteAll(onlyTrashed: Bool = false) {
        guard isDatabaseOpen else { return }
        let fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: "Note")
        if onlyTrashed {
            fetchRequest.predicate = NSPredicate(format: "trashed == YES")
        }
        let batchDeleteRequest = NSBatchDeleteRequest(fetchRequest: fetchRequest)
        batchDeleteRequest.resultType = .resultTypeObjectIDs
        do {
            let batchDeleteResult = try managedObjectContext.execute(batchDeleteRequest) as? NSBatchDeleteResult
            recentlyTrashedNote = nil
            if let result = batchDeleteResult?.result {
                let deletedNotes = [NSDeletedObjectsKey: result]
                NSManagedObjectContext.mergeChanges(fromRemoteContextSave: deletedNotes, into: [managedObjectContext])
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // Snapshots of all non-trashed, non-empty notes, oldest first, for exporting
    func exportableNotes() -> [ExportedNote] {
        let fetchRequest = NSFetchRequest<Note>(entityName: "Note")
        fetchRequest.predicate = NSPredicate(format: "trashed == NO AND content != ''")
        fetchRequest.sortDescriptors = [NSSortDescriptor(key: "created", ascending: true)]
        do {
            return try managedObjectContext.fetch(fetchRequest).map { note in
                let created = note.created ?? note.modified ?? Date()
                return ExportedNote(
                    id: note.id ?? UUID(),
                    content: note.content ?? "",
                    created: created,
                    modified: note.modified ?? created,
                    favorite: note.favorite
                )
            }
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
    }

    // Toggle the favorite status of a note
    func toggleFavorite(_ note: Note) {
        note.favorite.toggle()
        save()
    }
    
    // Generate some test data for development
    func generateTestData() {
        let strings = [
            "Hello, world",
            "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.",
            "012345678901234567890123456789012345678901234567890123456789"
        ]
        for i in 0..<10 {
            let newNote = create(content: strings[Int.random(in: 0...2)], favorite: i % 3 == 0)
            let randomOffset = TimeInterval(-i * 3600 - Int.random(in: 0...3599)) // Each note 1+ hours apart
            newNote.created = Date().addingTimeInterval(randomOffset)
            newNote.modified = newNote.created
        }
        save()
    }

    // Load the notes shown in App Store screenshots
    func loadScreenshotData() {
        let strings = [
            "Hello! I'm deaf, we can type to each other here.",
            "The quick brown fox jumped over the lazy dog.",
            "I'd like a large iced tea, please."
        ]
        for i in 0..<strings.count {
            let newNote = Note(context: managedObjectContext)
            newNote.id = UUID(uuidString: "00000000-0000-0000-0000-00000000000\(i)")
            newNote.content = strings[i]
            newNote.created = Date.now
            newNote.modified = newNote.created
            newNote.favorite = (i == 0)
            newNote.trashed = false
        }
        do {
            try managedObjectContext.save()
        } catch {
            // Unhandled error is OK here since this is only for screenshots.
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
    }
}
