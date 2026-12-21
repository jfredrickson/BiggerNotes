//
//  NoteEditingTests.swift
//  BiggerNotesUnitTests
//

import Combine
import CoreData
import SwiftUI
import Testing
@testable import BiggerNotes

// Verifies that typed text always goes to the note that is on screen.
@MainActor
@Suite(.serialized)
struct NoteEditingTests {

    private final class TextModel: ObservableObject {
        @Published var texts: [String] = ["first", "second"]
        @Published var current = 0
    }

    private struct TextViewHost: View {
        @ObservedObject var model: TextModel
        @State private var clearTrigger = UUID()

        var body: some View {
            TextView(text: $model.texts[model.current], clearTrigger: $clearTrigger)
        }
    }

    @Test func reusedTextViewWritesToCurrentBinding() async throws {
        let model = TextModel()
        let window = try show(TextViewHost(model: model))
        defer { window.isHidden = true }
        let original = try await textView(in: window, showing: "first")

        model.current = 1
        let reused = try await textView(in: window, showing: "second")
        #expect(reused === original, "This test is only meaningful if the UITextView is reused")
        reused.selectedRange = NSRange(location: reused.textStorage.length, length: 0)
        reused.insertText("!")

        #expect(model.texts == ["first", "second!"])
    }

    @Test func replacingOpenNoteDoesNotOverwriteIt() async throws {
        let persistence = PersistenceController(inMemory: true)
        let noteStore = NoteStore(withPersistenceController: persistence)
        let router = Router()
        let oldNote = noteStore.create(content: "Keep me")
        let window = try showNoteList(persistence, noteStore, router)
        defer { window.isHidden = true }

        router.displayNote(oldNote)
        _ = try await textView(in: window, showing: "Keep me")

        // Same step as the CreateNewNote intent
        router.displayNewNote()
        try await textView(in: window, showing: "").insertText("typed")

        #expect(Set(try persistence.savedContents()) == ["Keep me", "typed"])
    }

    @Test func newNoteOpenedBeforeListAppearsWorks() async throws {
        let persistence = PersistenceController(inMemory: true)
        let noteStore = NoteStore(withPersistenceController: persistence)
        let router = Router()

        // The CreateNewNote intent can run before the user interface exists
        router.displayNewNote()
        let window = try showNoteList(persistence, noteStore, router)
        defer { window.isHidden = true }
        try await textView(in: window, showing: "").insertText("typed")

        #expect(try persistence.savedContents() == ["typed"])
    }

    @Test func draftBecomesNoteWithoutReplacingEditor() async throws {
        let persistence = PersistenceController(inMemory: true)
        let noteStore = NoteStore(withPersistenceController: persistence)
        let router = Router()
        let window = try showNoteList(persistence, noteStore, router)
        defer { window.isHidden = true }

        router.displayNewNote()
        let editor = try await textView(in: window, showing: "")
        #expect(try persistence.savedContents().isEmpty)

        editor.insertText("t")
        #expect(try await textView(in: window, showing: "t") === editor)
        editor.insertText("yped")

        #expect(try await waitUntil { try persistence.savedContents() == ["typed"] })
        #expect(try await textView(in: window, showing: "typed") === editor)
        #expect(noteStore.note(withID: try #require(router.path.last?.noteID))?.content == "typed")
    }

    @Test func closingErasedNoteDeletesIt() async throws {
        let persistence = PersistenceController(inMemory: true)
        let noteStore = NoteStore(withPersistenceController: persistence)
        let router = Router()
        let note = noteStore.create(content: "Erase me")
        noteStore.create(content: "Keep me")
        let window = try showNoteList(persistence, noteStore, router)
        defer { window.isHidden = true }

        router.displayNote(note)
        try await textView(in: window, showing: "Erase me").clear()
        _ = try await textView(in: window, showing: "")
        router.displayNoteList()

        #expect(try await waitUntil { try persistence.savedContents() == ["Keep me"] })
    }

    // MARK: - Helpers

    private func showNoteList(_ persistence: PersistenceController, _ noteStore: NoteStore, _ router: Router) throws -> UIWindow {
        try show(
            NoteList()
                .environment(\.managedObjectContext, persistence.container.viewContext)
                .environmentObject(noteStore)
                .environmentObject(AppSettings())
                .environmentObject(TextSettings())
                .environmentObject(router)
        )
    }

    private func show(_ view: some View) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        return window
    }

    // Wait for the window to contain a single text view with the expected text
    private func textView(in window: UIWindow, showing text: String) async throws -> UITextView {
        for _ in 0..<100 {
            let textViews = findTextViews(in: window)
            if textViews.count == 1, textViews[0].text == text {
                return textViews[0]
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        return try #require(nil, "Timed out waiting for a text view showing \"\(text)\"")
    }

    private func findTextViews(in view: UIView) -> [UITextView] {
        if let textView = view as? UITextView { return [textView] }
        return view.subviews.flatMap(findTextViews)
    }
}
