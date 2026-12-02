struct VisualLine {
    struct Glyph {
        let text: String
        let column: Int
        let width: Int
        let style: Markdown.Style
        let destination: String?
    }

    let start: Int
    let indent: Int
    let glyphs: [Glyph]

    var end: Int { start + glyphs.count }
    var endColumn: Int { glyphs.last.map { $0.column + $0.width } ?? indent }

    func column(at offset: Int) -> Int {
        offset < end ? glyphs[offset - start].column : endColumn
    }

    func offset(at column: Int, includingEnd: Bool) -> Int {
        let offset = glyphs.prefix { $0.column + $0.width <= column }.count
        return start + min(offset, includingEnd ? glyphs.count : max(0, glyphs.count - 1))
    }

    static func rows(
        for segments: [Markdown.Segment], width: Int?, continuationIndent: Int, showEnd: Bool
    ) -> [Self] {
        let characters = segments.flatMap { part in part.text.map { ($0, part.style, part.destination, part.hidden) } }
        let limit = width ?? Int.max
        let hanging = min(continuationIndent, max(0, limit - 2))
        var rows: [Self] = []
        var start = 0
        repeat {
            let indent = rows.isEmpty ? 0 : hanging
            var glyphs: [Glyph] = []
            var column = indent
            var wordBreak = 0
            var hasWord = false
            for (character, style, destination, hidden) in characters.dropFirst(start) {
                if hidden {
                    glyphs.append(Glyph(text: "", column: column, width: 0, style: style, destination: nil))
                    continue
                }
                let (text, size) = Terminal.glyph(character, at: column)
                if column + size > limit, column > indent {
                    if character.isWhitespace, hasWord {
                        // Keep a separator at the wrap boundary without drawing it outside the row.
                        glyphs.append(Glyph(text: "", column: column, width: 0, style: style, destination: destination))
                    } else if wordBreak > 0 {
                        glyphs.removeLast(glyphs.count - wordBreak)
                    }
                    break
                }
                let fits = column + size <= limit
                let glyphWidth = fits ? size : limit - column
                glyphs.append(Glyph(text: fits ? text : "�", column: column, width: glyphWidth,
                                    style: style, destination: destination))
                if character.isWhitespace, hasWord { wordBreak = glyphs.count }
                if !character.isWhitespace, column >= continuationIndent || !rows.isEmpty {
                    hasWord = true
                }
                column += glyphWidth
            }
            rows.append(Self(start: start, indent: indent, glyphs: glyphs))
            start += glyphs.count
        } while start < characters.count
        if showEnd, let width, let last = rows.last, last.endColumn >= width {
            rows.append(Self(start: start, indent: hanging, glyphs: []))
        }
        return rows
    }
}
