import Darwin
import Foundation

struct SlateError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

final class Document {
    private struct Snapshot {
        var text: [Character]
        var cursor: Int
        var anchor: Int?
    }

    private(set) var path: URL
    private var saved: Data?
    private let newline: String
    private var state: Snapshot
    private var undo: [Snapshot] = []
    private var redo: [Snapshot] = []
    var deadline: TimeInterval?
    var top = 0
    var topPart = 0
    var left = 0

    private(set) var textRevision = 0
    var text: [Character] { state.text }
    var cursor: Int { state.cursor }
    var selection: Range<Int> {
        let anchor = state.anchor ?? cursor
        return min(anchor, cursor)..<max(anchor, cursor)
    }

    convenience init(_ path: URL) throws {
        let resolved = path.resolvingSymlinksInPath()
        try self.init(resolved, saved: Self.read(resolved))
    }

    static func preview(at path: URL) -> String {
        lines(at: path, byteLimit: 4096).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
    }

    static func lines(at path: URL, byteLimit: Int? = nil) -> [Substring] {
        let resolved = path.resolvingSymlinksInPath()
        guard (try? resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
              let file = try? FileHandle(forReadingFrom: resolved) else { return [] }
        defer { try? file.close() }
        do {
            let data = try byteLimit.map { try file.read(upToCount: $0) ?? Data() } ?? file.readToEnd() ?? Data()
            return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline)
        } catch {
            return []
        }
    }

    static func create(named name: String, in directory: URL, fileExtension: String = "md") throws -> Document {
        let path = try notePath(named: name, in: directory, extension: fileExtension)
        let descriptor = open(path.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        if descriptor < 0, errno == EEXIST {
            throw SlateError("\(path.lastPathComponent) already exists")
        }
        guard descriptor >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        _ = close(descriptor)
        return try Document(path, saved: Data())
    }

    func rename(to name: String) throws {
        let destination = try Self.notePath(named: name, in: path.deletingLastPathComponent(),
                                            extension: path.pathExtension)
        guard destination != path else { return }
        try save()
        guard let saved else { throw SlateError("Enter text to save this note before renaming it") }
        guard try Self.read(path) == saved else {
            throw SlateError("\(path.lastPathComponent) changed on disk")
        }
        guard renamex_np(path.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            let code = errno
            if code == EEXIST { throw SlateError("\(destination.lastPathComponent) already exists") }
            throw POSIXError(.init(rawValue: code) ?? .EIO)
        }
        path = destination
    }

    @discardableResult
    func moveToTrash() throws -> URL? {
        try save()
        guard let saved else { return nil }
        guard try Self.read(path) == saved else {
            throw SlateError("\(path.lastPathComponent) changed on disk")
        }
        var trashedPath: NSURL?
        try FileManager.default.trashItem(at: path, resultingItemURL: &trashedPath)
        return trashedPath as URL?
    }

    private static func notePath(named name: String, in directory: URL, extension suffix: String) throws -> URL {
        var stem = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let ending = suffix.isEmpty ? "" : "." + suffix
        if !ending.isEmpty, stem.lowercased().hasSuffix(ending.lowercased()) { stem.removeLast(ending.count) }
        guard !stem.isEmpty, !stem.hasPrefix("."), !stem.contains("/"),
              !stem.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else {
            throw SlateError("Enter a note name without a folder")
        }
        return directory.appendingPathComponent(stem + ending)
    }

    private init(_ path: URL, saved: Data?) throws {
        self.path = path
        self.saved = saved
        guard let contents = String(data: saved ?? Data(), encoding: .utf8) else {
            throw SlateError("\(path.lastPathComponent) contains invalid UTF-8")
        }
        newline = contents.contains("\r\n") ? "\r\n" : "\n"
        state = Snapshot(text: Array(contents.replacingOccurrences(of: "\r\n", with: "\n")),
                         cursor: 0, anchor: nil)
    }

    private static func read(_ path: URL) throws -> Data? {
        do {
            return try Data(contentsOf: path)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    func move(_ position: Int, selecting: Bool = false) {
        state.anchor = selecting ? state.anchor ?? cursor : nil
        state.cursor = min(max(0, position), text.count)
    }

    func moveByWord(forward: Bool, selecting: Bool) {
        move(wordBoundary(forward: forward), selecting: selecting)
    }

    private func wordBoundary(forward: Bool) -> Int {
        let contents = String(text)
        let position = contents.index(contents.startIndex, offsetBy: cursor)
        let range = forward ? position..<contents.endIndex : contents.startIndex..<position
        let options: String.EnumerationOptions = forward
            ? [.byWords, .substringNotRequired]
            : [.byWords, .substringNotRequired, .reverse]
        var target = forward ? contents.endIndex : contents.startIndex
        contents.enumerateSubstrings(in: range, options: options) { _, word, _, stop in
            target = forward ? word.upperBound : word.lowerBound
            stop = true
        }
        return contents.distance(from: contents.startIndex, to: target)
    }

    func deleteWordBackward() {
        let range = selection.isEmpty ? wordBoundary(forward: false)..<cursor : selection
        replace("", in: range)
    }

    func clipboardText(copyCodeBlock: Bool) -> String? {
        if !selection.isEmpty { return String(text[selection]) }
        guard copyCodeBlock else { return nil }

        let layout = DocumentLayout(text)
        let row = layout.row(at: cursor)
        var fence: String?
        var firstCodeRow = 0
        for index in 0...row {
            if Markdown.updateFence(&fence, with: String(layout.lines[index])) {
                firstCodeRow = index + 1
            }
        }
        guard fence != nil, firstCodeRow <= row else { return nil }

        let closingRow = layout.lines.indices.dropFirst(row + 1).first {
            Markdown.updateFence(&fence, with: String(layout.lines[$0]))
        } ?? layout.lines.count
        return layout.lines[firstCodeRow..<closingRow].map { String($0) }.joined(separator: "\n")
    }

    func linkAtCursor() -> URL? {
        let layout = DocumentLayout(text)
        let row = layout.row(at: cursor)
        var fence: String?
        for line in layout.lines[..<row] {
            Markdown.updateFence(&fence, with: String(line))
        }
        let line = String(layout.lines[row])
        guard fence == nil, !Markdown.updateFence(&fence, with: line),
              let destination = Markdown.linkDestination(in: line, at: cursor - layout.starts[row])
        else { return nil }
        return linkURL(for: destination)
    }

    func linkURL(for destination: String) -> URL? {
        let destination = destination.trimmingCharacters(in: .whitespaces)
        guard !destination.isEmpty else { return nil }
        return URL(string: destination, relativeTo: path)?.absoluteURL
    }

    func insertNewline() {
        if selection.isEmpty {
            let start = text[..<cursor].lastIndex(of: "\n").map { $0 + 1 } ?? 0
            let end = text[cursor...].firstIndex(of: "\n") ?? text.count
            let line = String(text[start..<end])
            if let prefix = Markdown.quotePrefix(line), cursor - start >= prefix.count {
                var fence: String?
                for line in text[..<start].split(separator: "\n") {
                    Markdown.updateFence(&fence, with: String(line))
                }
                if fence == nil {
                    if cursor == end, line.count == prefix.count {
                        replace("", in: start..<cursor)
                    } else {
                        replace("\n" + prefix)
                    }
                    return
                }
            }
        }
        guard selection.isEmpty, cursor == text.count || text[cursor] == "\n" else {
            replace("\n")
            return
        }
        let start = text[..<cursor].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        guard let prefix = Markdown.nextListPrefix(String(text[start..<cursor])) else {
            replace("\n")
            return
        }

        var fence: String?
        for line in text[..<start].split(separator: "\n") {
            Markdown.updateFence(&fence, with: String(line))
        }
        if fence != nil {
            replace("\n")
        } else if prefix.isEmpty {
            replace("", in: start..<cursor)
        } else {
            replace("\n" + prefix)
        }
    }

    func indentLine() {
        let start = text[..<cursor].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        changeIndentation(in: start..<start, to: String(repeating: " ", count: Self.indentWidth))
    }

    func unindentLine() {
        let start = text[..<cursor].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        let count = text[start...].first == "\t"
            ? 1
            : text[start...].prefix(Self.indentWidth).prefix(while: { $0 == " " }).count
        guard count > 0 else { return }
        changeIndentation(in: start..<(start + count), to: "")
    }

    private static let indentWidth = 4

    private func changeIndentation(in range: Range<Int>, to indentation: String) {
        func adjusted(_ position: Int) -> Int {
            guard position >= range.lowerBound else { return position }
            return max(position, range.upperBound) - range.count + indentation.count
        }
        let newCursor = adjusted(cursor)
        let newAnchor = state.anchor.map(adjusted)
        replace(indentation, in: range)
        if let newAnchor { move(newAnchor) }
        move(newCursor, selecting: newAnchor != nil)
    }

    func deleteLine() {
        let layout = DocumentLayout(text)
        let row = layout.row(at: cursor)
        let start = layout.starts[row]
        if row + 1 < layout.lines.count {
            replace("", in: start..<layout.starts[row + 1])
        } else {
            replace("", in: max(0, start - 1)..<text.count)
        }
    }

    func moveLines(up: Bool) {
        let layout = DocumentLayout(text)
        let first = layout.row(at: selection.lowerBound)
        let last = layout.row(at: max(selection.lowerBound, selection.upperBound - 1))
        let neighbor = up ? first - 1 : last + 1
        // Keep the empty row after a final newline at the end of the file.
        let lineCount = layout.lines.count - (text.last == "\n" ? 1 : 0)
        guard last < lineCount, (0..<lineCount).contains(neighbor) else { return }

        let startRow = min(first, neighbor)
        let endRow = max(last, neighbor)
        let range = layout.starts[startRow]..<(layout.starts[endRow] + layout.lines[endRow].count)
        let block = layout.lines[first...last].map { String($0) }.joined(separator: "\n")
        let adjacent = String(layout.lines[neighbor])
        let replacement = up ? block + "\n" + adjacent : adjacent + "\n" + block
        let delta = up ? -(adjacent.count + 1) : adjacent.count + 1
        let newCursor = cursor + delta
        let newAnchor = state.anchor.map { $0 + delta }
        replace(replacement, in: range)
        if let newAnchor { move(newAnchor) }
        move(newCursor, selecting: newAnchor != nil)
    }

    func typeText(_ value: String) {
        let range = selection
        let pairs: [Character: Character] = [
            "*": "*", "_": "_", "~": "~", "`": "`", "=": "=",
            "(": ")", ")": "(", "[": "]", "]": "[",
            "{": "}", "}": "{", "<": ">", ">": "<",
            "\"": "\"", "'": "'"
        ]
        guard !range.isEmpty, let marker = value.first, let partner = pairs[marker],
              value.allSatisfy({ $0 == marker }) else {
            replace(value)
            return
        }
        let backwards = cursor == range.lowerBound
        let closing = ")]}>".contains(marker)
        let matching = String(repeating: String(partner), count: value.count)
        let opening = closing ? matching : value
        let ending = closing ? value : matching
        replace(opening + String(text[range]) + ending)
        let inner = (range.lowerBound + opening.count)..<(range.upperBound + opening.count)
        move(backwards ? inner.upperBound : inner.lowerBound)
        move(backwards ? inner.lowerBound : inner.upperBound, selecting: true)
    }

    func replace(_ value: String, in span: Range<Int>? = nil) {
        let range = span ?? selection
        let replacement = Array(value)
        guard !text[range].elementsEqual(replacement, by: { String($0).utf8.elementsEqual(String($1).utf8) }) else {
            return
        }
        undo.append(state)
        if undo.count > 200 { undo.removeFirst() }
        redo.removeAll()
        // Rebuild grapheme boundaries when an insertion joins an adjacent character.
        let prefix = String(text[..<range.lowerBound]) + value
        state.text = Array(prefix + String(text[range.upperBound...]))
        textRevision += 1
        move(prefix.count)
        scheduleSave()
    }

    func history(redoing: Bool) {
        if redoing {
            guard let snapshot = redo.popLast() else { return }
            undo.append(state)
            state = snapshot
        } else {
            guard let snapshot = undo.popLast() else { return }
            redo.append(state)
            state = snapshot
        }
        textRevision += 1
        scheduleSave()
    }

    func scheduleSave(after delay: TimeInterval = 0.45) {
        deadline = ProcessInfo.processInfo.systemUptime + delay
    }

    func save() throws {
        guard deadline != nil else { return }
        let data = Data(String(text).replacingOccurrences(of: "\n", with: newline).utf8)
        if data != saved {
            guard try Self.read(path) == saved else {
                throw SlateError("\(path.lastPathComponent) changed on disk")
            }
            let directory = path.deletingLastPathComponent()
            var template = Array(directory.appendingPathComponent(".slate-XXXXXX").path.utf8CString)
            let descriptor = mkstemp(&template)
            guard descriptor >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
            let temporary = String(cString: template)
            let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            defer { _ = unlink(temporary) }

            if saved != nil {
                var metadata = stat()
                guard stat(path.path, &metadata) == 0,
                      fchmod(descriptor, metadata.st_mode & 0o7777) == 0 else {
                    throw POSIXError(.init(rawValue: errno) ?? .EIO)
                }
            }
            try file.write(contentsOf: data)
            try file.synchronize()
            try file.close()
            guard try Self.read(path) == saved else {
                throw SlateError("\(path.lastPathComponent) changed on disk")
            }
            // A hard link creates a new file only if the destination is still absent.
            let result = saved == nil ? link(temporary, path.path) : Darwin.rename(temporary, path.path)
            guard result == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
            saved = data
        }
        deadline = nil
    }
}
