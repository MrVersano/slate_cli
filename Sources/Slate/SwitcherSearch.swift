import Foundation

struct SwitcherSearch {
    typealias Score = (kind: Int, span: Int)

    private let query: String
    private let foldedQuery: String

    init(_ query: String) {
        self.query = query
        foldedQuery = Self.fold(query)
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive], locale: nil)
    }

    func fuzzyScore(in folded: String) -> Score? {
        guard !foldedQuery.isEmpty else { return (0, 0) }
        if folded.contains(foldedQuery) { return (0, foldedQuery.count - 1) }
        var pending = foldedQuery[...]
        var start: Int?
        for (index, character) in folded.enumerated() where character == pending.first {
            start = start ?? index
            pending.removeFirst()
            if pending.isEmpty, let start { return (1, index - start) }
        }
        return nil
    }

    func firstMatchingLine(in lines: [Substring]) -> (score: Score, preview: String)? {
        guard !query.isEmpty else { return nil }
        for line in lines {
            guard let match = line.range(of: query, options: .caseInsensitive) else { continue }
            let leadingText = line[..<match.lowerBound]
            let preview: String
            if leadingText.count <= 8 {
                preview = line.trimmingCharacters(in: .whitespaces)
            } else {
                preview = "…" + leadingText.suffix(4) + line[match.lowerBound...]
            }
            return ((0, foldedQuery.count - 1), preview)
        }
        return nil
    }
}
