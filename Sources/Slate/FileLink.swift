import AppKit
import Foundation

/// An unfinished @path becomes a portable Markdown link with an absolute file URL.
struct FileLink {
    let query: String
    let range: Range<Int>

    private static let syntax = try! NSRegularExpression(
        pattern: #"\\.|(`+).*?\1|\[[^\]]*\]\([^)]*\)|(?<!\S)@([^\n@]*)$"#
    )

    static func atCursor(in doc: Document) -> FileLink? {
        guard doc.selection.isEmpty else { return nil }
        let start = doc.text[..<doc.cursor].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        let line = String(doc.text[start..<doc.cursor])
        var fence: String?
        for previous in doc.text[..<start].split(separator: "\n") {
            Markdown.updateFence(&fence, with: String(previous))
        }
        guard fence == nil, !Markdown.updateFence(&fence, with: line) else { return nil }
        // Skip escaped characters, inline code, and existing Markdown links.
        guard let match = syntax.matches(in: line, range: NSRange(line.startIndex..., in: line)).last,
              let queryRange = Range(match.range(at: 2), in: line),
              let full = Range(match.range, in: line) else { return nil }
        let query = String(line[queryRange])
        return FileLink(query: query, range: (start + line.distance(from: line.startIndex, to: full.lowerBound))..<doc.cursor)
    }

    func matches(relativeTo note: URL) -> [String] {
        let base = note.deletingLastPathComponent()
        let expanded = (query as NSString).expandingTildeInPath
        let path = query.isEmpty ? FileManager.default.homeDirectoryForCurrentUser
            : URL(fileURLWithPath: expanded, relativeTo: base).standardizedFileURL
        let directory = query.isEmpty || query.hasSuffix("/") || query == "~"
            ? path : path.deletingLastPathComponent()
        let prefix = query.isEmpty || query.hasSuffix("/") || query == "~" ? "" : path.lastPathComponent
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: []
        ) else { return [] }
        return children.filter {
            $0.lastPathComponent.lowercased().hasPrefix(prefix.lowercased())
                && (prefix.hasPrefix(".") || !$0.lastPathComponent.hasPrefix("."))
                && !$0.path.contains(where: \.isNewline)
        }.map {
            $0.path + ((try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true ? "/" : "")
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Finder publishes file URLs separately from its plain-text clipboard representation.
    static func clipboardText(from pasteboard: NSPasteboard) -> String {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true
        ]) as? [URL] ?? []
        if !urls.isEmpty {
            return urls.map { markdown(for: $0.path) }.joined(separator: "\n")
        }
        // Older file-copying apps use Finder's legacy filename list.
        if let paths = pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String],
           !paths.isEmpty {
            return paths.map { markdown(for: $0) }.joined(separator: "\n")
        }
        return pasteboard.string(forType: .string) ?? ""
    }

    static func markdown(for path: String) -> String {
        let url = URL(fileURLWithPath: path)
        // Encode Markdown delimiters which Foundation allows in URL paths.
        let destination = url.absoluteString.replacingOccurrences(of: "(", with: "%28")
            .replacingOccurrences(of: ")", with: "%29")
        let label = url.lastPathComponent.replacingOccurrences(of: "[", with: "(")
            .replacingOccurrences(of: "]", with: ")")
        let image = ["png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tif", "tiff", "bmp"].contains(url.pathExtension.lowercased())
        return "\(image ? "!" : "")[\(label)](\(destination))"
    }
}
