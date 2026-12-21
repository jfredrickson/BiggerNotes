//
//  NoteListStartTests.swift
//  BiggerNotesUnitTests
//

import Combine
import CoreData
import SwiftUI
import Testing
@testable import BiggerNotes

// Verifies when the "Show blank note on start" setting opens a new note.
@MainActor
@Suite(.serialized)
final class NoteListStartTests {
    private final class Phase: ObservableObject {
        @Published var current = ScenePhase.inactive
        var delivered: ScenePhase? // The last phase that the views have reacted to
    }

    private struct Host: View {
        @ObservedObject var phase: Phase
        let router: Router

        var body: some View {
            NoteList(router: router)
                .environment(\.scenePhase, phase.current)
                .onAppear { phase.delivered = phase.current }
                .onChange(of: phase.current) { phase.delivered = $0 }
        }
    }

    private let phase = Phase()
    private let router = Router()
    private let newNoteRequest = NewNoteRequest()
    private let appSettings = AppSettings()
    private let originalSetting: Bool
    private let window: UIWindow

    init() async throws {
        originalSetting = appSettings.startWithNewNote
        let persistence = PersistenceController(inMemory: true)
        window = try show(
            Host(phase: phase, router: router)
                .environment(\.managedObjectContext, persistence.container.viewContext)
                .environmentObject(NoteStore(withPersistenceController: persistence))
                .environmentObject(appSettings)
                .environmentObject(TextSettings())
                .environmentObject(newNoteRequest)
        )
        #expect(try await waitUntil { phase.delivered == .inactive })
    }

    private func finish() {
        window.isHidden = true
        appSettings.startWithNewNote = originalSetting
    }

    private func change(to phases: ScenePhase...) async throws {
        for newPhase in phases {
            phase.current = newPhase
            #expect(try await waitUntil { phase.delivered == newPhase })
            try await Task.sleep(for: .milliseconds(100)) // Let any navigation happen
        }
    }

    private func returnToList() async throws {
        router.displayNoteList()
        try await Task.sleep(for: .milliseconds(700))
    }

    @Test func opensNewNoteOnLaunchAndReturnFromBackground() async throws {
        defer { finish() }
        appSettings.startWithNewNote = true

        try await change(to: .active)
        #expect(router.path.count == 1)

        try await returnToList()
        try await change(to: .inactive, .background, .inactive, .active)
        #expect(router.path.count == 1)
    }

    @Test func briefInterruptionDoesNotOpenNewNote() async throws {
        defer { finish() }
        appSettings.startWithNewNote = true
        try await change(to: .active)
        try await returnToList()

        try await change(to: .inactive, .active)

        #expect(router.path.isEmpty)
    }

    @Test func briefInterruptionAfterRequestedNoteDoesNotOpenAnother() async throws {
        defer { finish() }
        appSettings.startWithNewNote = true
        newNoteRequest.submit()
        try await change(to: .active)
        #expect(router.path.count == 1)
        try await returnToList()

        try await change(to: .inactive, .active)

        #expect(router.path.isEmpty)
    }

    @Test func opensNothingWhenSettingIsOff() async throws {
        defer { finish() }
        appSettings.startWithNewNote = false

        try await change(to: .active, .inactive, .background, .active)

        #expect(router.path.isEmpty)
    }
}
