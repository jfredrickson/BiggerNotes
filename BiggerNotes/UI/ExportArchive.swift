//
//  ExportArchive.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 12/20/26.
//

import SwiftUI
import UniformTypeIdentifiers

// A zip archive that can be saved with the system file exporter.
struct ExportArchive: FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
