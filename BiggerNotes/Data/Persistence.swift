//
//  Persistence.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 7/30/22.
//

import CloudKit
import CoreData

final class PersistenceController {
    static let shared = PersistenceController()

    static var preview: PersistenceController = {
        let persistenceController = PersistenceController(inMemory: true)
        let viewContext = persistenceController.container.viewContext
        let strings = [
            "Hello, world",
            "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.",
            "012345678901234567890123456789012345678901234567890123456789"
        ]
        for i in 0..<10 {
            let newNote = Note(context: viewContext)
            newNote.id = UUID()
            newNote.content = strings[Int.random(in: 0...2)]
            newNote.created = Date()
            newNote.modified = newNote.created
            newNote.favorite = (i % 3 == 0)
            newNote.trashed = (i % 5 == 0)
        }
        do {
            try viewContext.save()
        } catch {
            // Unhandled error is OK here since this is only for Xcode previews.
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
        return persistenceController
    }()

    // Share one model between containers. Loading it more than once makes Core Data unable to tell
    // which entity belongs to the Note class.
    private static let model: NSManagedObjectModel = {
        guard let url = Bundle.main.url(forResource: "BiggerNotes", withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url) else {
            fatalError("Could not load the BiggerNotes data model")
        }
        return model
    }()

    let container: NSPersistentCloudKitContainer
    private(set) var errorMessage: String?

    convenience init(inMemory: Bool = false) {
        self.init(localStoreURL: inMemory ? URL(fileURLWithPath: "/dev/null") : nil)
    }

    // Optionally use a store other than the user's own notes, such as for previews and tests
    init(localStoreURL: URL?) {
        container = NSPersistentCloudKitContainer(name: "BiggerNotes", managedObjectModel: Self.model)
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        container.viewContext.automaticallyMergesChangesFromParent = true

        if let localStoreURL {
            container.persistentStoreDescriptions.first?.url = localStoreURL
            // Never sync preview or test data to iCloud
            container.persistentStoreDescriptions.first?.cloudKitContainerOptions = nil
        }

        // Load persistent stores immediately (works locally even without CloudKit). This finishes before continuing, so
        // the error message is available as soon as this object is.
        container.loadPersistentStores { [weak self] (_, error) in
            if let error {
                self?.errorMessage = """
                    Your notes couldn't be opened, and anything you write now won't be saved. \
                    Try closing the app completely and opening it again.

                    \(error.localizedDescription)
                    """
            }
        }

        #if DEBUG
        guard localStoreURL == nil else { return }

        // Initialize CloudKit schema in debug builds (will fail gracefully if CloudKit unavailable)
        CKContainer.default().accountStatus { [weak self] status, _ in
            if status == .available {
                do {
                    try self?.container.initializeCloudKitSchema(options: [
                        // Useful options:
                        // .dryRun
                        // .printSchema
                    ])
                } catch {
                    // Schema initialization failed - not critical, sync will still work
                }
            }
        }
        #endif // DEBUG
    }
}
