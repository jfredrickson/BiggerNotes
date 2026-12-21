//
//  Router.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 8/5/22.
//

import SwiftUI

// A screen that can be opened from the note list
enum Route: Hashable {
    // A blank note that isn't stored until the user types something. It is then stored with this ID, but the route stays
    // the same, so that the editor isn't replaced while the user is typing.
    case draft(UUID)
    case note(Note)

    var noteID: UUID? {
        switch self {
        case .draft(let id): return id
        case .note(let note): return note.id
        }
    }
}

// A request to open a new note that comes from outside of any window, such as from an intent. It stays pending until an
// active window claims it, so it can be made before the user interface exists.
@MainActor
final class NewNoteRequest: ObservableObject {
    static let shared = NewNoteRequest()

    @Published private(set) var isPending = false

    func submit() {
        isPending = true
    }

    // Returns true for only one caller per request, so that only one window opens a new note
    func claim() -> Bool {
        guard isPending else { return false }
        isPending = false
        return true
    }
}

// Keeps track of what is being displayed in a single window
class Router: ObservableObject {
    @Published var path: [Route] = []
    @Published var showingAppSettings = false
    @Published var showingTextSettings = false
    
    func displayNote(_ note: Note) {
        display(.note(note))
    }

    func displayNewNote() {
        display(.draft(UUID()))
    }

    private func display(_ route: Route) {
        showingAppSettings = false
        showingTextSettings = false
        if path.last != route {
            path = [route]
        }
    }

    func displayNoteList() {
        path.removeAll()
    }
}
