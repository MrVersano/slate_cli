import Foundation

struct WikiCompletion {
    let targets: [String]
    let matches: [String]
    var choice = 0
}

struct WikiLink {
    let target: String
    let range: Range<Int>
    let closed: Bool

    private static let syntax = try! NSRegularExpression(
        pattern: #"\\.|(`+).*?\1|\[\[([^\[\]]*)(\]\]|\]?)"#
    )

    struct Match {
        let target: Range<String.Index>
        let full: Range<String.Index>
        let closed: Bool

        func containsCursor(_ cursor: Int, in line: String) -> Bool {
            let start = line.distance(from: line.startIndex, to: full.lowerBound)
            let end = line.distance(from: line.startIndex, to: full.upperBound)
            return start < cursor && cursor < end
        }
    }

    static func syntaxMatches(in line: String) -> [Match] {
        syntax.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { match in
            guard let target = Range(match.range(at: 2), in: line),
                  let full = Range(match.range, in: line) else { return nil }
            return Match(target: target, full: full, closed: match.range(at: 3).length == 2)
        }
    }

    static func atCursor(in doc: Document) -> WikiLink? {
        guard doc.selection.isEmpty else { return nil }
        let start = doc.text[..<doc.cursor].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        let end = doc.text[doc.cursor...].firstIndex(of: "\n") ?? doc.text.count
        let line = String(doc.text[start..<end])
        for match in syntaxMatches(in: line) {
            let lower = start + line.distance(from: line.startIndex, to: match.target.lowerBound)
            let upper = start + line.distance(from: line.startIndex, to: match.target.upperBound)
            let inside = match.closed ? match.containsCursor(doc.cursor - start, in: line) : (lower...upper).contains(doc.cursor)
            guard inside else { continue }
            let target = match.closed ? line[match.target] : line[match.target].prefix(doc.cursor - lower)
            var fence: String?
            for previous in doc.text[..<start].split(separator: "\n") {
                Markdown.updateFence(&fence, with: String(previous))
            }
            guard fence == nil, !Markdown.updateFence(&fence, with: line) else { return nil }
            let end = match.closed ? start + line.distance(from: line.startIndex, to: match.full.upperBound) : doc.cursor
            return WikiLink(
                target: target.trimmingCharacters(in: .whitespaces),
                range: (lower - 2)..<end,
                closed: match.closed
            )
        }
        return nil
    }

    static func targets(for paths: [String]) -> [String] {
        let stems = Dictionary(grouping: paths) { SwitcherSearch.fold(Editor.noteDisplayPath($0)) }
        return paths.compactMap { path in
            guard !path.contains(where: { $0 == "[" || $0 == "]" || $0.isNewline }),
                  path == path.trimmingCharacters(in: .whitespaces) else { return nil }
            let stem = Editor.noteDisplayPath(path)
            let suffix = (stem as NSString).pathExtension.lowercased()
            return stems[SwitcherSearch.fold(stem)]?.count == 1 && !Editor.noteExtensions.contains(suffix)
                ? stem : path
        }
    }

    static func matches(_ query: String, in targets: [String]) -> [String] {
        guard !query.isEmpty else { return targets }
        let search = SwitcherSearch(query)
        return targets.compactMap { target -> ((Int, Int, Int, String), String)? in
            let folded = SwitcherSearch.fold(target)
            guard let score = search.fuzzyScore(in: folded) else { return nil }
            return ((score.kind, score.span, target.count, folded), target)
        }.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 }.map(\.1)
    }

    func resolve(in paths: [String]) throws -> String? {
        guard !target.isEmpty else { throw SlateError("Enter a note name inside the wikilink") }
        let explicit = Editor.noteExtensions.contains((target as NSString).pathExtension.lowercased())
        let candidates = paths.map { (path: $0, name: explicit ? $0 : Editor.noteDisplayPath($0)) }
        let folded = SwitcherSearch.fold(target)
        let relative = candidates.filter { SwitcherSearch.fold($0.name) == folded }
        if explicit, let exact = relative.first(where: { $0.name == target }) { return exact.path }
        let matches = relative.isEmpty && !target.contains("/")
            ? candidates.filter { SwitcherSearch.fold(($0.name as NSString).lastPathComponent) == folded }
            : relative
        guard matches.count <= 1 else { throw SlateError("Ambiguous wikilink. Use the note’s path and extension.") }
        return matches.first?.path
    }
}
