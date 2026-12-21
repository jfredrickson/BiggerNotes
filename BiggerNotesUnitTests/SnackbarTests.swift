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
    private static let timeout = 1.0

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
            Snackbar(isShowing: $model.isShowing, timeout: SnackbarTests.timeout) {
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

        // The timer stops once the closing animation finishes, which can take a while on a slow machine
        var hasStopped = false
        for _ in 0..<10 where !hasStopped {
            let updateCount = model.updateCount
            try await Task.sleep(for: .seconds(1))
            hasStopped = model.updateCount == updateCount
        }
        #expect(hasStopped)
    }

    // Shown again either while the first message is still closing, or after it's gone
    @Test(arguments: [0.0, 1.5]) func timeoutStartsOverWhenShownAgain(delay: Double) async throws {
        let model = Model(isShowing: true)
        let window = try show(Host(model: model))
        defer { window.isHidden = true }
        #expect(try await waitUntil { !model.isShowing })
        try await Task.sleep(for: .seconds(delay))

        let start = ContinuousClock.now
        withAnimation {
            model.isShowing = true
        }
        #expect(try await waitUntil { !model.isShowing })

        // A slow machine can only make this longer
        #expect(ContinuousClock.now - start > .seconds(Self.timeout * 0.8))
    }
}
