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

    // Give this view a different identity for each route, since the editor is only created once per identity
    init(route: Route, noteStore: NoteStore) {
        _editor = StateObject(wrappedValue: NoteEditorModel(route: route, noteStore: noteStore))
    }

    var body: some View {
        TextView(text: $editor.text, clearTrigger: $clearTrigger)
            .font(textSettings.uiFont)
            .textColor(textSettings.uiTextColor)
            .backgroundColor(.clear)
            .background(Color(textSettings.uiBackgroundColor).ignoresSafeArea(.all))
            .onDisappear { editor.close() }
            .focused($isEditing)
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
                    if #unavailable(iOS 27.0) {
                        Menu {
                            noteActions
                        } label: {
                            Label("More", systemImage: "ellipsis")
                        }
                    }
                }
                if #available(iOS 27.0, *) {
                    // Shares one menu with any buttons that don't fit, like on iPhone Duo
                    ToolbarOverflowMenu {
                        noteActions
                    }
                }
                // Hide Keyboard
                if isEditing {
                    if #available(iOS 27.0, *) {
                        // Pinned so that it stays visible when space is limited
                        ToolbarItem(placement: .topBarPinnedTrailing) {
                            hideKeyboardButton
                        }
                    } else {
                        ToolbarItem(placement: .topBarTrailing) {
                            hideKeyboardButton
                        }
                    }
                }
            }
            .ignoresSafeArea(.container, edges: findIgnoredEdges)
    }

    @ViewBuilder private var noteActions: some View {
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
    }

    private var hideKeyboardButton: some View {
        Button {
            isEditing = false
        } label: {
            Label("Hide Keyboard", systemImage: "keyboard.chevron.compact.down")
        }
    }

    var findIgnoredEdges: Edge.Set {
        // TextView keeps its text clear of the sides, which may have a toolbar (iPhone Duo) or a camera cutout (landscape)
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
        return NavigationView {
            NoteDetail(route: .draft(UUID()), noteStore: NoteStore(withPersistenceController: .preview))
                .environmentObject(TextSettings())
                .environmentObject(Router())
        }
    }
}
