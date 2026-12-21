//
//  NoteCell.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 8/24/23.
//

import SwiftUI

struct NoteCell: View {
    @EnvironmentObject private var appSettings: AppSettings
    @ObservedObject var note: Note
    
    var body: some View {
        VStack(alignment: .leading) {
            Text(note.content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
                .lineLimit(1)
                .font(appSettings.listDensity.primaryFont)
            Text(dateFormatter.string(from: note.modified ?? Date()))
                .font(appSettings.listDensity.secondaryFont)
                .foregroundColor(.secondary)
        }
        .accessibilityIdentifier(note.id?.uuidString ?? "")
    }
    
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
}

struct NoteCell_Previews: PreviewProvider {
    static var previews: some View {
        NoteCell(note: NoteStore(withPersistenceController: .preview).create(content: "Preview"))
            .environmentObject(AppSettings())
    }
}
