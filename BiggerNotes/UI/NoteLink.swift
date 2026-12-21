//
//  NoteLink.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 8/24/23.
//

import SwiftUI

struct NoteLink: View {
    @EnvironmentObject var noteStore: NoteStore
    @ObservedObject var note: Note
    
    var body: some View {
        NavigationLink(value: Route.note(note)) {
            NoteCell(note: note)
                .swipeActions(edge: .leading) {
                    Button {
                        withAnimation {
                            noteStore.toggleFavorite(note)
                        }
                    } label: {
                        Label("Toggle Favorite", systemImage: note.favorite ? "star.slash.fill" : "star.fill")
                    }
                    .tint(.yellow)
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        withAnimation {
                            noteStore.trash(note)
                        }
                    } label: {
                        Label("Trash", systemImage: "trash.fill")
                    }
                }
        }
    }
}

struct NoteLink_Previews: PreviewProvider {
    static var previews: some View {
        NoteLink(note: NoteStore(withPersistenceController: .preview).create(content: "Preview"))
            .environmentObject(NoteStore(withPersistenceController: .preview))
            .environmentObject(AppSettings())
    }
}
