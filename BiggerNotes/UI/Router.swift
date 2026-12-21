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

class Router: ObservableObject {
    static let shared = Router()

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
