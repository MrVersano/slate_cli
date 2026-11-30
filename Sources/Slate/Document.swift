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

    let path: URL
    private var saved: Data?
    private let newline: String
    private var state: Snapshot
    private var undo: [Snapshot] = []
    private var redo: [Snapshot] = []
    var deadline: TimeInterval?
    var top = 0
    var left = 0

    var text: [Character] { state.text }
    var cursor: Int { state.cursor }
    var selection: Range<Int> {
        let anchor = state.anchor ?? cursor
        return min(anchor, cursor)..<max(anchor, cursor)
    }

    init(_ path: URL) throws {
        self.path = path.resolvingSymlinksInPath()
        saved = try Self.read(self.path)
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
            let result = saved == nil ? link(temporary, path.path) : rename(temporary, path.path)
            guard result == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
            saved = data
        }
        deadline = nil
    }
}
