//
//  SnackbarTests.swift
//  BiggerNotesUnitTests
//

import Combine
import SwiftUI
import Testing
@testable import BiggerNotes

@MainActor
@Suite(.serialized)
struct SnackbarTests {
    private final class Model: ObservableObject {
        @Published var isShowing: Bool
        var updateCount = 0 // How many times the content was evaluated, which happens with each tick of the timer

        init(isShowing: Bool) {
            self.isShowing = isShowing
        }

        func countUpdate() -> String {
            updateCount += 1
            return "Message"
        }
    }

    private struct Host: View {
        @ObservedObject var model: Model

        var body: some View {
            Snackbar(isShowing: $model.isShowing, timeout: 0.3) {
                Text(model.countUpdate())
            } action: {
            } actionLabel: {
                Text("Undo")
            }
        }
    }

    @Test func doesNothingWhileHidden() async throws {
        let model = Model(isShowing: false)
        let window = try show(Host(model: model))
        defer { window.isHidden = true }

        try await Task.sleep(for: .seconds(1))

        #expect(model.updateCount == 0)
    }

    @Test func hidesAfterTimeoutAndStops() async throws {
        let model = Model(isShowing: true)
        let window = try show(Host(model: model))
        defer { window.isHidden = true }

        #expect(try await waitUntil { !model.isShowing })
        #expect(model.updateCount > 0)

        try await Task.sleep(for: .seconds(1)) // Let the closing animation finish
        let updateCount = model.updateCount
        try await Task.sleep(for: .seconds(1))
        #expect(model.updateCount == updateCount)
    }

    @Test func timeoutStartsOverWhenShownAgain() async throws {
        let model = Model(isShowing: true)
        let window = try show(Host(model: model))
        defer { window.isHidden = true }
        #expect(try await waitUntil { !model.isShowing })
        try await Task.sleep(for: .seconds(1))

        model.isShowing = true
        try await Task.sleep(for: .milliseconds(150))
        #expect(model.isShowing)
        #expect(try await waitUntil { !model.isShowing })
    }
}
