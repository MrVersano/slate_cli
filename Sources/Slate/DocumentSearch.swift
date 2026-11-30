import Foundation

struct DocumentSearch {
    struct Match {
        let range: Range<Int>
        fileprivate let result: NSTextCheckingResult
    }

    let matches: [Match]
    private let source: String
    private let expression: NSRegularExpression?
    private let regex: Bool

    init(_ query: String, in text: [Character], regex: Bool) throws {
        source = String(text)
        self.regex = regex
        guard !query.isEmpty else {
            expression = nil
            matches = []
            return
        }
        let pattern = regex ? query : NSRegularExpression.escapedPattern(for: query)
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            throw SlateError("Invalid regular expression")
        }
        self.expression = expression
        // The editor can only place selections at grapheme boundaries.
        var offsets = [0: 0]
        var utf16Offset = 0
        for (index, character) in text.enumerated() {
            utf16Offset += String(character).utf16.count
            offsets[utf16Offset] = index + 1
        }
        matches = expression.matches(in: source, range: NSRange(location: 0, length: utf16Offset))
            .compactMap { result in
                guard let start = offsets[result.range.location],
                      let end = offsets[NSMaxRange(result.range)] else { return nil }
                return Match(range: start..<end, result: result)
            }
    }

    func replacement(for match: Match, with value: String) -> String {
        guard regex, let expression else { return value }
        return expression.replacementString(for: match.result, in: source, offset: 0, template: value)
    }

    func replacingAll(in text: [Character], with value: String) -> String {
        var output = ""
        var start = 0
        for match in matches {
            output += String(text[start..<match.range.lowerBound])
            output += replacement(for: match, with: value)
            start = match.range.upperBound
        }
        output += String(text[start...])
        return output
    }
}

struct SearchPanel {
    var replacing: Bool
    let origin: Int
    var query = ""
    var replacement = ""
    var editingReplacement = false
    var regex = false
    var search: DocumentSearch?
    var selected: Int?
    var message: String?

    mutating func refresh(in doc: Document, from offset: Int, strictlyAfter: Bool = false) {
        do {
            search = try DocumentSearch(query, in: doc.text, regex: regex)
            message = nil
        } catch {
            search = nil
            message = error.localizedDescription
        }
        selected = nil
        guard let matches = search?.matches, !matches.isEmpty else {
            doc.move(offset)
            return
        }
        select(matches.firstIndex {
            strictlyAfter ? $0.range.lowerBound > offset : $0.range.lowerBound >= offset
        } ?? 0, in: doc)
    }

    mutating func step(by step: Int, in doc: Document) {
        guard let selected, let count = search?.matches.count, count > 0 else { return }
        select((selected + step + count) % count, in: doc)
        message = nil
    }

    private mutating func select(_ index: Int, in doc: Document) {
        guard let match = search?.matches[index] else { return }
        selected = index
        doc.move(match.range.lowerBound)
        doc.move(match.range.upperBound, selecting: true)
    }
}
