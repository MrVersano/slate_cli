import Foundation

final class SwitcherContentSearch {
    private let worker = DispatchQueue(label: "slate.switcher", qos: .userInitiated)
    private let lock = NSLock()
    private var generation = 0
    private var result: [String: String]?
    // Only accessed by the serial worker.
    private var lines: [String: [Substring]] = [:]

    func start(_ query: String, files: [String], root: URL) {
        let token = lock.withLock { () -> Int in
            generation += 1
            result = nil
            return generation
        }
        guard !query.isEmpty else { return }
        worker.async {
            let search = SwitcherSearch(query)
            var previews: [String: String] = [:]
            for file in files {
                guard self.lock.withLock({ self.generation == token }) else { return }
                if self.lines[file] == nil {
                    self.lines[file] = Document.lines(at: root.appendingPathComponent(file))
                }
                if let match = search.firstMatchingLine(in: self.lines[file] ?? [], cancelled: {
                    self.lock.withLock { self.generation != token }
                }) {
                    previews[file] = match.preview
                }
            }
            self.lock.withLock {
                if self.generation == token { self.result = previews }
            }
        }
    }

    func poll() -> [String: String]? {
        lock.withLock {
            defer { result = nil }
            return result
        }
    }
}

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

    func firstMatchingLine(in lines: [Substring], cancelled: () -> Bool = { false }) -> (score: Score, preview: String)? {
        guard !query.isEmpty else { return nil }
        for line in lines {
            if cancelled() { return nil }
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
