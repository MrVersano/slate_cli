import Foundation

enum Markdown {
    enum Style: Hashable {
        case text, heading, subheading, quote, marker, code, strong, emphasis, strike, link
    }

    typealias Segment = (text: String, style: Style)

    static let fence = try! NSRegularExpression(pattern: #"^ {0,3}(`{3,}|~{3,})(.*)$"#)
    private static let prefix = try! NSRegularExpression(pattern: #"^( {0,3})(#{1,6} +|> ?)"#)
    private static let listPrefix = try! NSRegularExpression(pattern: #"^([ \t]*)(([-*+]|[0-9]+[.)])([ \t]+))"#)
    private static let taskPrefix = try! NSRegularExpression(pattern: #"^\[[ xX]\](?:[ \t]+|$)"#)
    private static let inline = try! NSRegularExpression(
        pattern: #"(`+)(.+?)\1|(?<!\w)(\*\*|__|\*|_|~~)(?=\S)(.+?)(?<=\S)\3|\[([^\]]+)\]\(([^)]+)\)"#
    )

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

    static func segments(_ line: String, source: Bool, code: Bool) -> [Segment] {
        if code || fenceParts(line) != nil { return [(line, .code)] }
        let string = line as NSString
        let full = NSRange(location: 0, length: string.length)
        var parts: [Segment] = []
        var base = Style.text
        var start = 0
        if let match = prefix.firstMatch(in: line, range: full) ?? listPrefix.firstMatch(in: line, range: full) {
            parts.append((string.substring(with: match.range(at: 1)), base))
            let marker = string.substring(with: match.range(at: 2))
            start = match.range.length
            if marker.hasPrefix("#") {
                base = marker.hasPrefix("###") ? .subheading : .heading
                if source { parts.append((marker, .marker)) }
            } else if marker.hasPrefix(">") {
                parts.append((source ? marker : "│ ", .marker))
                base = .quote
            } else {
                parts.append((source || marker.first?.isNumber == true ? marker : "•" + marker.dropFirst(), .marker))
            }
        }
        for match in inline.matches(in: line, range: NSRange(location: start, length: full.length - start)) {
            parts.append((string.substring(with: NSRange(location: start, length: match.range.location - start)), base))
            if match.range(at: 5).location != NSNotFound {
                parts.append((string.substring(with: source ? match.range : match.range(at: 5)), .link))
            } else {
                let code = match.range(at: 1).location != NSNotFound
                let marker = string.substring(with: match.range(at: code ? 1 : 3))
                let style: Style
                switch marker {
                case "**", "__": style = .strong
                case "~~": style = .strike
                default: style = code ? .code : .emphasis
                }
                if source { parts.append((marker, .marker)) }
                parts.append((string.substring(with: match.range(at: code ? 2 : 4)), style))
                if source { parts.append((marker, .marker)) }
            }
            start = NSMaxRange(match.range)
        }
        parts.append((string.substring(from: start), base))
        return parts
    }
}
