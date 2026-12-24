//
//  NoteList.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 7/30/22.
//

import SwiftUI
import CoreData

// Composite identity for note rows, including favorite status so SwiftUI
// treats favorite changes as structural changes (row replacement) rather
// than state changes (row update). This fixes iOS 26 animation glitches
// where the swipe menu state was preserved during row reordering.
// https://stackoverflow.com/a/79847249
struct NoteRowID: Hashable {
    var objectID: NSManagedObjectID
    var favorite: Bool
}

struct NoteList: View {
    @Environment(\.scenePhase) var scenePhase
    @EnvironmentObject var appSettings: AppSettings
    @EnvironmentObject var noteStore: NoteStore
    @EnvironmentObject var newNoteRequest: NewNoteRequest
    @StateObject private var router: Router
    @SceneStorage("recentlyActiveNoteId") var recentlyActiveNoteId: String?
    @State var showUndoTrashSnackbar = false
    // Whether the next activation is a start (a launch or a return from the background), rather than the end of a brief
    // interruption such as Control Center
    @State private var isStarting = true
    
    @SectionedFetchRequest<String, Note>(
        sectionIdentifier: \.categoryName,
        sortDescriptors: [
            NSSortDescriptor(keyPath: \Note.favorite, ascending: false),
            NSSortDescriptor(keyPath: \Note.modified, ascending: false)
        ],
        // Empty notes are hidden, since they are about to be deleted
        predicate: NSPredicate(format: "trashed == NO AND content != ''"),
        animation: .default
    )
    var notes: SectionedFetchResults<String, Note>
    
    // Each window has its own note list, and therefore its own router
    init(router: @autoclosure @escaping () -> Router = Router()) {
        _router = StateObject(wrappedValue: router())
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            ZStack(alignment: .bottomTrailing) {
                List {
                    ForEach(notes) { section in
                        Section {
                            ForEach(section) { note in
                                NoteLink(note: note)
                                    // Workaround for iOS 26 list animation glitches
                                    .id(NoteRowID(objectID: note.objectID, favorite: note.favorite))
                            }
                        } header: {
                            Label(section.id, systemImage: section.id == "Favorites" ? "star.fill" : "note.text")
                        }
                    }
                }
                .listStyle(SidebarListStyle())
                .navigationBarTitle("Notes")
                .navigationDestination(for: Route.self) { route in
                    NoteDetail(route: route, noteStore: noteStore)
                        // Use a new editor for each note, even if one note directly replaces another
                        .id(route)
                }
                .toolbar {
                    ToolbarItemGroup(placement: .navigationBarLeading) {
                        SettingsButton(showingSheet: $router.showingAppSettings, title: "App Settings") {
                            AppSettingsSheet()
                        }
                    }
                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        if (appSettings.newNoteButtonPosition.includesTop) {
                            newNoteButton
                        }
                    }
                    if #available(iOS 26.0, *), appSettings.newNoteButtonPosition.includesBottom {
                        // The system chooses where this goes, like the lower part of the side toolbar on iPhone Duo
                        ToolbarSpacer(.flexible, placement: .bottomBar)
                        ToolbarItem(placement: .bottomBar) {
                            newNoteButton
                        }
                    }
                }
                .errorAlert(errorMessage: $noteStore.errorMessage)

                if #unavailable(iOS 26.0), appSettings.newNoteButtonPosition.includesBottom {
                    FloatingButton {
                        router.displayNewNote()
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .accessibility(value: Text("New Note"))
                    }
                    .padding()
                    .offset(CGSize(width: 0, height: showUndoTrashSnackbar ? -60 : 0))
                }
                
                Snackbar(isShowing: $showUndoTrashSnackbar, timeout: 5) {
                    Text("Deleted note.")
                } action: {
                    withAnimation {
                        noteStore.restoreRecentlyTrashedNote()
                        showUndoTrashSnackbar = false
                    }
                } actionLabel: {
                    HStack {
                        Image(systemName: "arrow.uturn.backward.circle")
                        Text("Undo")
                    }
                }
                .id(noteStore.recentlyTrashedNote)
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .onAppear {
                if scenePhase == .active {
                    openRequestedNote()
                }
            }
            .onDisappear {
                showUndoTrashSnackbar = false
            }
            .onChange(of: noteStore.recentlyTrashedNote) { trashedNote in
                withAnimation {
                    showUndoTrashSnackbar = (trashedNote != nil)
                }
            }
            .onChange(of: router.path) { newPath in
                // Save/clear note ID whenever navigation changes
                if let currentRoute = newPath.last {
                    recentlyActiveNoteId = currentRoute.noteID?.uuidString
                } else {
                    // User returned to NoteList - clear the saved note
                    recentlyActiveNoteId = nil
                }
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    becomeActive()
                } else if phase == .background {
                    isStarting = true
                }
            }
            .onChange(of: newNoteRequest.isPending) { _ in
                if scenePhase == .active {
                    openRequestedNote()
                }
            }
        }
        .environmentObject(router)
    }

    private var newNoteButton: some View {
        Button {
            router.displayNewNote()
        } label: {
            Label("New Note", systemImage: "square.and.pencil")
        }
    }

    private func becomeActive() {
        let wasStarting = isStarting
        isStarting = false

        // Only choose what to display when starting, and only if nothing is displayed already
        if openRequestedNote() || !wasStarting || !router.path.isEmpty {
            return
        }
        if appSettings.startWithNewNote {
            router.displayNewNote()
        } else if let recentlyActiveNoteId, let id = UUID(uuidString: recentlyActiveNoteId),
                  let note = noteStore.note(withID: id) {
            // Restore the note that was open when the app was last closed
            router.displayNote(note)
        }
    }

    // Open a new note if one was requested from outside of the app
    @discardableResult
    private func openRequestedNote() -> Bool {
        guard newNoteRequest.claim() else { return false }
        router.displayNewNote()
        return true
    }
}

struct NoteList_Previews: PreviewProvider {
    static var viewContext = PersistenceController.preview.container.viewContext
    
    static var previews: some View {
        NoteList()
            .environment(\.managedObjectContext, viewContext)
            .environmentObject(AppSettings())
            .environmentObject(NoteStore(withPersistenceController: .preview))
            .environmentObject(NewNoteRequest())
    }
}
