import Foundation

struct Backlink {
    let path: String
    let offset: Int
    let line: Int
    let snippet: String
    let phrase: String

    static func find(to target: String, paths: [String], contents: [String: String]) -> [Backlink] {
        var results: [Backlink] = []
        for path in paths.sorted() {
            guard let text = contents[path] else { continue }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            var fence: String?
            var offset = 0
            for (row, line) in lines.enumerated() {
                let source = String(line)
                defer { offset += source.count + 1 }
                let wasFenced = fence != nil
                let delimiter = Markdown.updateFence(&fence, with: source)
                guard !wasFenced, !delimiter else { continue }
                for match in WikiLink.syntaxMatches(in: source) where match.closed {
                    let link = WikiLink(target: source[match.target].trimmingCharacters(in: .whitespaces), range: 0..<0, closed: true)
                    guard (try? link.resolve(in: paths)) == target else { continue }
                    let before = source[..<match.full.lowerBound]
                    let phrase = String(source[match.full])
                    let snippet = block(in: lines, at: row)
                    results.append(Backlink(path: path, offset: offset + before.count + 2, line: row + 1,
                                            snippet: Editor.clean(snippet).replacingOccurrences(of: "\t", with: "    "), phrase: phrase))
                }
            }
        }
        return results
    }

    /// A list item owns its indented descendants; prose owns its paragraph.
    static func block(in lines: [String], at row: Int) -> String {
        func indentation(_ line: String) -> Int {
            line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        }
        func isBullet(_ line: String) -> Bool {
            line.range(of: #"^\s*(?:[-+*]\s|[0-9]+[.)]\s)"#, options: .regularExpression) != nil
        }
        func isBoundary(_ line: String) -> Bool {
            line.trimmingCharacters(in: .whitespaces).isEmpty || isBullet(line) ||
                line.range(of: #"^\s*(?:#{1,6}\s|`{3,}|~{3,})"#, options: .regularExpression) != nil
        }
        var start = row
        var end = row + 1
        if isBullet(lines[row]) {
            let indent = indentation(lines[row])
            while end < lines.count {
                if lines[end].trimmingCharacters(in: .whitespaces).isEmpty {
                    var next = end + 1
                    while next < lines.count, lines[next].trimmingCharacters(in: .whitespaces).isEmpty { next += 1 }
                    guard next < lines.count, indentation(lines[next]) > indent else { break }
                    end = next
                }
                guard indentation(lines[end]) > indent else { break }
                end += 1
            }
        } else if !isBoundary(lines[row]) {
            while start > 0, !isBoundary(lines[start - 1]) { start -= 1 }
            while end < lines.count, !isBoundary(lines[end]) { end += 1 }
        }
        return lines[start..<end].joined(separator: "\n")
    }

    func previewLines(width: Int) -> [String] {
        let width = max(1, width)
        return snippet.split(separator: "\n", omittingEmptySubsequences: false).flatMap { line -> [String] in
            var rows: [String] = []
            var current = ""
            for character in line {
                if !current.isEmpty, Terminal.columns(current + String(character)) > width {
                    rows.append(current)
                    current = ""
                }
                current.append(character)
            }
            rows.append(current)
            return rows
        }
    }

}
