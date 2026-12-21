//
//  NoteExporter.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 12/20/26.
//

import Foundation

// An immutable, thread-safe snapshot of a note, used so that the export can be built off the main thread.
struct ExportedNote: Sendable, Equatable {
    let id: UUID
    let content: String
    let created: Date
    let modified: Date
    let favorite: Bool
}

// Builds a zip archive containing one Markdown file per note.
// Favorites go in "Favorites/" and everything else in "Notes/". Each file begins with YAML front matter
// holding the note's metadata, followed by the note's text.
enum NoteExporter {
    static let maxFileNameTitleLength = 40

    static func archive(for notes: [ExportedNote]) throws -> Data {
        var zip = ZipWriter()
        var usedPaths = Set<String>()
        for note in notes {
            let path = uniquePath(for: note, usedPaths: &usedPaths)
            try zip.addFile(path: path, data: Data(markdown(for: note).utf8), modified: note.modified)
        }
        return try zip.finish()
    }

    // The note's text preceded by YAML front matter.
    static func markdown(for note: ExportedNote) -> String {
        var text = """
        ---
        id: \(note.id.uuidString)
        created: \(note.created.formatted(.iso8601))
        modified: \(note.modified.formatted(.iso8601))
        favorite: \(note.favorite)
        ---


        """
        text += note.content
        if !text.hasSuffix("\n") {
            text += "\n"
        }
        return text
    }

    // A path like "Notes/2026-12-20 1430 - First line of note.md", made unique among the paths already used.
    static func uniquePath(for note: ExportedNote, usedPaths: inout Set<String>) -> String {
        let folder = note.favorite ? "Favorites" : "Notes"
        let base = "\(folder)/\(timestamp(note.created)) - \(title(for: note.content))"
        // Compare case-insensitively, since the archive may be extracted onto a case-insensitive file system.
        var candidate = "\(base).md"
        if usedPaths.contains(candidate.lowercased()) {
            candidate = "\(base) (\(note.id.uuidString.prefix(8))).md"
        }
        var counter = 2
        while usedPaths.contains(candidate.lowercased()) {
            candidate = "\(base) (\(note.id.uuidString.prefix(8)) \(counter)).md"
            counter += 1
        }
        usedPaths.insert(candidate.lowercased())
        return candidate
    }

    // A file-system-safe title derived from the first non-blank line of the note.
    static func title(for content: String) -> String {
        let firstLine = content
            .split(whereSeparator: \.isNewline)
            .first { !$0.allSatisfy(\.isWhitespace) }
            .map(String.init) ?? ""

        let illegal = CharacterSet(charactersIn: "/\\:?*\"<>|").union(.controlCharacters)
        let cleaned = String(String.UnicodeScalarView(firstLine.unicodeScalars.map { illegal.contains($0) ? " " : $0 }))
        let collapsed = cleaned.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let truncated = String(collapsed.prefix(maxFileNameTitleLength))
        // Trailing dots and spaces are not allowed on some file systems.
        let trimmed = truncated.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return trimmed.isEmpty ? "Untitled" : trimmed
    }

    private static func timestamp(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d-%02d-%02d %02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
}

// A minimal zip writer that stores entries uncompressed. Notes are small plain text, so compression isn't worth the
// complexity, and every zip tool can read stored entries.
struct ZipWriter {
    enum ZipError: LocalizedError {
        case archiveTooLarge

        var errorDescription: String? {
            "The notes are too large to export in a single archive."
        }
    }

    private struct Entry {
        let name: Data
        let crc: UInt32
        let size: UInt32
        let dosTime: UInt16
        let dosDate: UInt16
        let offset: UInt32
    }

    private var body = Data()
    private var entries: [Entry] = []

    mutating func addFile(path: String, data: Data, modified: Date) throws {
        guard entries.count < Int(UInt16.max),
              data.count < Int(UInt32.max),
              body.count < Int(UInt32.max) - data.count - 1024 else {
            throw ZipError.archiveTooLarge
        }
        let name = Data(path.utf8)
        let (dosTime, dosDate) = Self.dosTimestamp(modified)
        let entry = Entry(name: name, crc: Self.crc32(data), size: UInt32(data.count),
                          dosTime: dosTime, dosDate: dosDate, offset: UInt32(body.count))

        body.append(le: UInt32(0x04034b50)) // Local file header signature
        body.append(le: UInt16(20))         // Version needed to extract
        body.append(le: UInt16(0x0800))     // Flags: file names are UTF-8
        body.append(le: UInt16(0))          // Compression method: stored
        body.append(le: entry.dosTime)
        body.append(le: entry.dosDate)
        body.append(le: entry.crc)
        body.append(le: entry.size)         // Compressed size
        body.append(le: entry.size)         // Uncompressed size
        body.append(le: UInt16(name.count))
        body.append(le: UInt16(0))          // Extra field length
        body.append(name)
        body.append(data)
        entries.append(entry)
    }

    // Appends the central directory and returns the finished archive.
    func finish() throws -> Data {
        var result = body
        let directoryOffset = result.count
        for entry in entries {
            result.append(le: UInt32(0x02014b50)) // Central directory header signature
            result.append(le: UInt16(20))         // Version made by
            result.append(le: UInt16(20))         // Version needed to extract
            result.append(le: UInt16(0x0800))
            result.append(le: UInt16(0))
            result.append(le: entry.dosTime)
            result.append(le: entry.dosDate)
            result.append(le: entry.crc)
            result.append(le: entry.size)
            result.append(le: entry.size)
            result.append(le: UInt16(entry.name.count))
            result.append(le: UInt16(0))          // Extra field length
            result.append(le: UInt16(0))          // Comment length
            result.append(le: UInt16(0))          // Disk number start
            result.append(le: UInt16(0))          // Internal attributes
            result.append(le: UInt32(0x81A40000)) // External attributes: regular file, mode 0644
            result.append(le: entry.offset)
            result.append(entry.name)
        }
        let directorySize = result.count - directoryOffset
        guard result.count < Int(UInt32.max) else { throw ZipError.archiveTooLarge }

        result.append(le: UInt32(0x06054b50)) // End of central directory signature
        result.append(le: UInt16(0))          // This disk
        result.append(le: UInt16(0))          // Disk with central directory
        result.append(le: UInt16(entries.count))
        result.append(le: UInt16(entries.count))
        result.append(le: UInt32(directorySize))
        result.append(le: UInt32(directoryOffset))
        result.append(le: UInt16(0))          // Comment length
        return result
    }

    // MS-DOS date and time, which is what zip uses. Years before 1980 can't be represented, so they are clamped.
    private static func dosTimestamp(_ date: Date) -> (time: UInt16, date: UInt16) {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = max(c.year ?? 1980, 1980) - 1980
        let dosDate = UInt16(min(year, 127) << 9 | (c.month ?? 1) << 5 | (c.day ?? 1))
        let dosTime = UInt16((c.hour ?? 0) << 11 | (c.minute ?? 0) << 5 | (c.second ?? 0) / 2)
        return (dosTime, dosDate)
    }

    private static let crcTable: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in
            value & 1 == 1 ? 0xEDB88320 ^ (value >> 1) : value >> 1
        }
    }

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return ~crc
    }
}

private extension Data {
    mutating func append<T: FixedWidthInteger>(le value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
