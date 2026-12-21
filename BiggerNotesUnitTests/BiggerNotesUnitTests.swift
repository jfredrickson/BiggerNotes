//
//  BiggerNotesUnitTests.swift
//  BiggerNotesUnitTests
//
//  Created by Jeff Fredrickson on 2/5/26.
//

import Foundation
import Testing
@testable import BiggerNotes

struct BiggerNotesUnitTests {

    @Test func textSettingsDefaults() {
        #expect(TextSettings.MinTextSize == 20.0)
        #expect(TextSettings.MaxTextSize == 120.0)
        #expect(TextSettings.DefaultTextSize == 50.0)
        #expect(TextSettings.DefaultFont == "Helvetica Neue")
    }

    // MARK: - Export

    private func makeNote(_ content: String, favorite: Bool = false, id: UUID = UUID()) -> ExportedNote {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        return ExportedNote(id: id, content: content, created: date, modified: date, favorite: favorite)
    }

    @Test func exportTitleUsesFirstNonBlankLine() {
        #expect(NoteExporter.title(for: "\n  \nHello, world\nSecond line") == "Hello, world")
    }

    @Test func exportTitleRemovesIllegalCharacters() {
        #expect(NoteExporter.title(for: "a/b\\c:d?e*f\"g<h>i|j") == "a b c d e f g h i j")
    }

    @Test func exportTitleFallsBackToUntitled() {
        #expect(NoteExporter.title(for: "   \n\n") == "Untitled")
        #expect(NoteExporter.title(for: "...") == "Untitled")
    }

    @Test func exportTitleIsTruncated() {
        let title = NoteExporter.title(for: String(repeating: "x", count: 200))
        #expect(title.count == NoteExporter.maxFileNameTitleLength)
    }

    @Test func exportMarkdownHasFrontMatterAndContent() {
        let id = UUID()
        let markdown = NoteExporter.markdown(for: makeNote("Hello", favorite: true, id: id))
        #expect(markdown.hasPrefix("---\nid: \(id.uuidString)\n"))
        #expect(markdown.contains("\nfavorite: true\n---\n\nHello\n"))
    }

    @Test func exportPathsAreUniqueAndSeparateFavorites() {
        var used = Set<String>()
        let first = NoteExporter.uniquePath(for: makeNote("Same"), usedPaths: &used)
        let second = NoteExporter.uniquePath(for: makeNote("same"), usedPaths: &used)
        let favorite = NoteExporter.uniquePath(for: makeNote("Same", favorite: true), usedPaths: &used)
        #expect(first != second)
        #expect(first.hasPrefix("Notes/"))
        #expect(favorite.hasPrefix("Favorites/"))
        #expect(first.hasSuffix(".md"))
    }

    @Test func exportArchiveContainsEveryNote() throws {
        let notes = [makeNote("One"), makeNote("Two", favorite: true), makeNote("Ünïcödé ✓")]
        let data = try NoteExporter.archive(for: notes)

        // Read the end of central directory record, then each central directory entry.
        func u16(_ offset: Int) -> Int { Int(data[offset]) | Int(data[offset + 1]) << 8 }
        func u32(_ offset: Int) -> Int { u16(offset) | u16(offset + 2) << 16 }

        let eocd = data.count - 22
        #expect(u32(eocd) == 0x06054b50)
        #expect(u16(eocd + 10) == notes.count)

        var cursor = u32(eocd + 16)
        var names: [String] = []
        for note in notes {
            #expect(u32(cursor) == 0x02014b50)
            let crc = u32(cursor + 16)
            let size = u32(cursor + 24)
            let nameLength = u16(cursor + 28)
            let localOffset = u32(cursor + 42)
            let nameStart = cursor + 46
            names.append(String(decoding: data[nameStart..<nameStart + nameLength], as: UTF8.self))

            // Verify the local header and the stored contents.
            #expect(u32(localOffset) == 0x04034b50)
            let contentStart = localOffset + 30 + u16(localOffset + 26) + u16(localOffset + 28)
            let content = data[contentStart..<contentStart + size]
            #expect(String(decoding: content, as: UTF8.self) == NoteExporter.markdown(for: note))
            #expect(UInt32(crc) == ZipWriter.crc32(Data(content)))
            cursor = nameStart + nameLength
        }
        #expect(Set(names).count == notes.count)
    }

    @Test func zipCRC32MatchesKnownValue() {
        #expect(ZipWriter.crc32(Data("123456789".utf8)) == 0xCBF43926)
    }

}
