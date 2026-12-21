//
//  NoteDetail.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 7/30/22.
//

import SwiftUI

struct NoteDetail: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var router: Router
    @EnvironmentObject var textSettings: TextSettings
    @StateObject private var editor: NoteEditorModel
    @FocusState var isEditing: Bool
    @State private var clearTrigger = UUID()

    // Give this view a different identity for each note, since the editor is only created once per identity
    init(note: Note, noteStore: NoteStore) {
        _editor = StateObject(wrappedValue: NoteEditorModel(note: note, noteStore: noteStore))
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TextView(text: $editor.text, clearTrigger: $clearTrigger)
                .font(textSettings.uiFont)
                .textColor(textSettings.uiTextColor)
                .backgroundColor(.clear)
                .background(Color(textSettings.uiBackgroundColor).ignoresSafeArea(.all))
                .onDisappear { editor.close() }
                .focused($isEditing)
            if (isEditing) {
                FloatingButton {
                    isEditing.toggle()
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .accessibility(value: Text("Hide keyboard"))
                }
                .padding(.bottom, 8)
                .padding(.trailing)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                // Text Settings
                SettingsButton(showingSheet: $router.showingTextSettings, title: "Text Settings", systemImage: "textformat.size") {
                    TextSettingsSheet()
                }
                // Favorite
                Button {
                    editor.toggleFavorite()
                } label: {
                    Label("Toggle Favorite",systemImage: editor.isFavorite ? "star.fill" : "star")
                        .foregroundColor(editor.isFavorite ? .yellow : .accentColor)
                }
                Menu {
                    // Erase
                    Button {
                        clearTrigger = UUID()
                    } label: {
                        Label("Erase all text", systemImage: "eraser")
                    }
                    // Delete
                    Button(role: .destructive) {
                        editor.trash()
                        dismiss()
                    } label: {
                        Label("Delete note", systemImage: "trash")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        }
        .ignoresSafeArea(.container, edges: findIgnoredEdges)
    }

    var findIgnoredEdges: Edge.Set {
        // Liquid Glass provides sufficient contrast regardless of custom color
        if #available(iOS 26.0, *) {
            .all
        } else {
            [.leading, .trailing, .bottom]
        }
    }
}

struct NoteDetailView_Previews: PreviewProvider {
    static var previews: some View {
        let noteStore = NoteStore(withPersistenceController: .preview)
        return NavigationView {
            NoteDetail(note: noteStore.new(), noteStore: noteStore)
                .environmentObject(TextSettings())
                .environmentObject(Router())
        }
    }
}
