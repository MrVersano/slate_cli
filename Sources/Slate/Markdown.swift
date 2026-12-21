import Foundation

enum Markdown {
    enum Style: Hashable {
        case text, heading, subheading, quote, marker, code, strong, emphasis, strike, highlight, link
        case codeKeyword, codeLiteral, codeString, codeComment, codeType, codeFunction
    }

    struct Segment {
        let text: String
        let style: Style
        let destination: String?
        let hidden: Bool

        init(_ text: String, _ style: Style, destination: String? = nil, hidden: Bool = false) {
            self.text = text
            self.style = style
            self.destination = destination
            self.hidden = hidden
        }
    }

    static let fence = try! NSRegularExpression(pattern: #"^ {0,3}(`{3,}|~{3,})(.*)$"#)
    private static let prefix = try! NSRegularExpression(pattern: #"^( {0,3})(#{1,6} +|> ?)"#)
    private static let listPrefix = try! NSRegularExpression(pattern: #"^([ \t]*)(([-*+]|[0-9]+[.)])([ \t]+))"#)
    private static let taskPrefix = try! NSRegularExpression(pattern: #"^\[[ xX]\](?:[ \t]+|$)"#)
    private static let inline = try! NSRegularExpression(
        pattern: #"(`+)(.+?)\1|(?<!\w)(\*\*|__|\*|_|~~)(?=\S)(.+?)(?<=\S)\3|\[([^\]]+)\]\(([^)]+)\)|(?<!=)(==)(?!=)(?=\S)(.+?)(?<=\S)(?<!=)==(?!=)"#
    )

    static func linkDestination(in line: String, at column: Int) -> String? {
        let string = line as NSString
        let location = line.prefix(column).utf16.count
        let full = NSRange(location: 0, length: string.length)
        guard let match = inline.matches(in: line, range: full).first(where: {
            $0.range(at: 6).location != NSNotFound && NSLocationInRange(location, $0.range)
        }) else { return nil }
        return string.substring(with: match.range(at: 6))
    }

    static func fenceParts(_ line: String) -> (marker: String, trailing: String)? {
        let source = line as NSString
        guard let match = fence.firstMatch(in: line, range: NSRange(location: 0, length: source.length))
        else { return nil }
        return (source.substring(with: match.range(at: 1)), source.substring(with: match.range(at: 2)))
    }

    @discardableResult
    static func updateFence(_ fence: inout String?, with line: String) -> Bool {
        guard let parts = fenceParts(line) else { return false }
        if let opened = fence {
            guard parts.marker.first == opened.first, parts.marker.count >= opened.count,
                  parts.trailing.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
            fence = nil
        } else {
            guard parts.marker.first != "`" || !parts.trailing.contains("`") else { return false }
            fence = parts.marker
        }
        return true
    }

    // An empty continuation ends the list by clearing the current item.
    private static let quoteLine = try! NSRegularExpression(pattern: #"^ {0,3}(?:> ?)+"#)

    /// The leading blockquote markers of a line (including nesting), or nil if it isn't a quote.
    static func quotePrefix(_ line: String) -> String? {
        guard let match = quoteLine.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
        else { return nil }
        return (line as NSString).substring(with: match.range)
    }

    static func nextListPrefix(_ line: String) -> String? {
        let source = line as NSString
        let full = NSRange(location: 0, length: source.length)
        guard let match = listPrefix.firstMatch(in: line, range: full) else { return nil }
        let marker = source.substring(with: match.range(at: 3))
        let contentStart = NSMaxRange(match.range)
        let content = NSRange(location: contentStart, length: full.length - contentStart)
        let task = marker.count == 1 ? taskPrefix.firstMatch(in: line, range: content) : nil
        let itemStart = task.map { NSMaxRange($0.range) } ?? contentStart
        guard !source.substring(from: itemStart).trimmingCharacters(in: .whitespaces).isEmpty else { return "" }

        var nextMarker = marker
        if marker.count > 1 {
            guard let number = Int(marker.dropLast()), number < Int.max else { return nil }
            nextMarker = String(number + 1) + marker.suffix(1)
        }
        let indent = source.substring(with: match.range(at: 1))
        let spacing = source.substring(with: match.range(at: 4))
        return indent + nextMarker + spacing + (task == nil ? "" : "[ ] ")
    }

    static func continuationIndent(_ line: String, code: Bool) -> Int {
        if !code, let match = listPrefix.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
           let range = Range(match.range, in: line) {
            return Terminal.columns(line[range])
        }
        return Terminal.columns(line.prefix { $0 == " " || $0 == "\t" })
    }

    static func segments(
        _ line: String, source: Bool, code: Bool, showWikiLinks: Bool = false, cursor: Int? = nil
    ) -> [Segment] {
        if code || fenceParts(line) != nil { return [Segment(line, .code)] }
        let string = line as NSString
        let full = NSRange(location: 0, length: string.length)
        var parts: [Segment] = []
        var base = Style.text
        var start = 0
        if let match = prefix.firstMatch(in: line, range: full) ?? listPrefix.firstMatch(in: line, range: full) {
            parts.append(Segment(string.substring(with: match.range(at: 1)), base))
            let marker = string.substring(with: match.range(at: 2))
            start = match.range.length
            if marker.hasPrefix("#") {
                base = marker.hasPrefix("###") ? .subheading : .heading
                if source { parts.append(Segment(marker, .marker)) }
            } else if marker.hasPrefix(">") {
                parts.append(Segment(source ? marker : "│ ", .marker))
                base = .quote
            } else {
                parts.append(Segment(source || marker.first?.isNumber == true ? marker : "•" + marker.dropFirst(), .marker))
            }
        }
        let wikiLinks = showWikiLinks && line.contains("[[")
            ? WikiLink.syntaxMatches(in: line).filter { $0.closed && !$0.target.isEmpty }
            : []
        var wikiIndex = 0
        var inlineSource = line
        if !wikiLinks.isEmpty {
            // Keep UTF-16 ranges stable while shielding wikilink names from inline Markdown parsing.
            let masked = NSMutableString(string: line)
            for link in wikiLinks {
                let range = NSRange(link.full, in: line)
                masked.replaceCharacters(in: range, with: String(repeating: "!", count: range.length))
            }
            inlineSource = masked as String
        }

        func appendText(_ range: NSRange, style: Style) {
            var position = range.location
            let end = NSMaxRange(range)
            while wikiIndex < wikiLinks.count {
                let link = wikiLinks[wikiIndex]
                let fullRange = NSRange(link.full, in: line)
                guard NSMaxRange(fullRange) <= end else { break }
                wikiIndex += 1
                guard fullRange.location >= position else { continue }
                parts.append(Segment(string.substring(with: NSRange(location: position,
                                                                    length: fullRange.location - position)), style))
                let revealed = cursor.map { link.containsCursor($0, in: line) } ?? false
                parts.append(Segment("[[", .marker, hidden: !revealed))
                parts.append(Segment(String(line[link.target]), .link))
                parts.append(Segment("]]", .marker, hidden: !revealed))
                position = NSMaxRange(fullRange)
            }
            parts.append(Segment(string.substring(with: NSRange(location: position, length: end - position)), style))
        }

        for match in inline.matches(in: inlineSource, range: NSRange(location: start, length: full.length - start)) {
            appendText(NSRange(location: start, length: match.range.location - start), style: base)
            if match.range(at: 5).location != NSNotFound {
                parts.append(Segment(string.substring(with: source ? match.range : match.range(at: 5)), .link,
                                     destination: string.substring(with: match.range(at: 6))))
            } else {
                let code = match.range(at: 1).location != NSNotFound
                let markerGroup = code ? 1 : (match.range(at: 7).location != NSNotFound ? 7 : 3)
                let marker = string.substring(with: match.range(at: markerGroup))
                let style: Style
                switch marker {
                case "**", "__": style = .strong
                case "~~": style = .strike
                case "==": style = .highlight
                default: style = code ? .code : .emphasis
                }
                if source { parts.append(Segment(marker, .marker)) }
                appendText(match.range(at: markerGroup + 1), style: style)
                if source { parts.append(Segment(marker, .marker)) }
            }
            start = NSMaxRange(match.range)
        }
        appendText(NSRange(location: start, length: full.length - start), style: base)
        return parts
    }
}
