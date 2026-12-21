//
//  ExportNotesButton.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 12/20/26.
//

import SwiftUI
import UniformTypeIdentifiers

struct ExportNotesButton: View {
    @EnvironmentObject var noteService: NoteService
    @State private var isPreparing = false
    @State private var isPresentingExporter = false
    @State private var archive = ExportArchive(data: Data())
    @State private var errorMessage: String?

    var body: some View {
        Button {
            prepareExport()
        } label: {
            HStack {
                Text("Export all notes")
                if isPreparing {
                    Spacer()
                    ProgressView()
                }
            }
        }
        .disabled(isPreparing)
        .fileExporter(
            isPresented: $isPresentingExporter,
            document: archive,
            contentType: .zip,
            defaultFilename: "BiggerNotes Export \(Date.now.formatted(.iso8601.year().month().day()))"
        ) { result in
            // Cancelling the dialog is not an error, so only failures are reported.
            if case .failure(let error) = result {
                errorMessage = error.localizedDescription
            }
            archive = ExportArchive(data: Data())
        }
        .errorAlert(errorMessage: $errorMessage)
    }

    private func prepareExport() {
        let notes = noteService.exportableNotes()
        guard !notes.isEmpty else {
            errorMessage = "There are no notes to export."
            return
        }
        isPreparing = true
        Task {
            do {
                // Build the archive off the main thread, since there may be many notes.
                let data = try await Task.detached { try NoteExporter.archive(for: notes) }.value
                archive = ExportArchive(data: data)
                isPresentingExporter = true
            } catch {
                errorMessage = error.localizedDescription
            }
            isPreparing = false
        }
    }
}
