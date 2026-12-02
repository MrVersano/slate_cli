import Testing
@testable import Slate

struct CodeHighlightTests {
    @Test(arguments: [
        ("swift", "let answer = 42", "let", Markdown.Style.codeKeyword),
        ("PY", "def answer(): return 42", "answer", .codeFunction),
        ("js", "const answer = `value ${42}`", "42", .codeLiteral),
        ("ts", "type Answer = number", "number", .codeType),
        ("json", #"{"answer": 42}"#, #""answer""#, .codeType),
        ("sh", "if true; then echo 'answer'; fi", "'answer'", .codeString),
    ])
    func highlightsTaggedLanguages(tag: String, line: String, token: String, style: Markdown.Style) throws {
        let blocks = CodeBlocks(lines: [Array("```\(tag) title"), Array(line), Array("```")],
                                highlighter: CodeHighlighter())
        let parts = try #require(blocks.segments(at: 1))
        #expect(parts.map(\.text).joined() == line)
        #expect(parts.contains { $0.style == style && $0.text.contains(token) })
    }

    @Test func highlightsSQLAcrossLines() throws {
        let lines = ["```SQL", "/* query", "SELECT here is a comment */",
                     "sElEcT count(*), 'it''s café', -12.5, NULL -- result", "FROM items;", "```"]
        let blocks = CodeBlocks(lines: lines.map(Array.init), highlighter: CodeHighlighter())
        let comment = try #require(blocks.segments(at: 2))
        let query = try #require(blocks.segments(at: 3))
        let from = try #require(blocks.segments(at: 4))
        #expect(comment.first?.style == .codeComment)
        #expect(query.map(\.text).joined().utf8.elementsEqual(lines[3].utf8))
        #expect(query.contains { $0.text == "sElEcT" && $0.style == .codeKeyword })
        #expect(query.contains { $0.text == "count" && $0.style == .codeFunction })
        #expect(query.contains { $0.text == "'it''s café'" && $0.style == .codeString })
        #expect(query.contains { $0.text == "-12.5" && $0.style == .codeLiteral })
        #expect(query.contains { $0.text == "NULL" && $0.style == .codeLiteral })
        #expect(query.contains { $0.text == "-- result" && $0.style == .codeComment })
        #expect(from.first?.text == "FROM")
        #expect(from.first?.style == .codeKeyword)
    }

    @Test func highlightsMultilineStringWhenFirstVisibleLineIsInsideIt() throws {
        let lines = ["  ~~~~py", "  value = \"\"\"🐈", "  if café", "  \"\"\"; count = 42", "  ~~~~~"]
        let blocks = CodeBlocks(lines: lines.map(Array.init), highlighter: CodeHighlighter())
        let middle = try #require(blocks.segments(at: 2))
        let end = try #require(blocks.segments(at: 3))
        #expect(middle.map(\.text).joined() == lines[2])
        #expect(middle.contains { $0.style == .codeString && $0.text == "if café" })
        #expect(end.contains { $0.style == .codeLiteral && $0.text == "42" })
        #expect(blocks.rows[4] == .fence)
    }

    @Test func preservesGraphemesAndWrapOffsets() throws {
        let line = "let café = \"👩🏽‍💻 e\u{301}\"; let n = 42"
        let blocks = CodeBlocks(lines: ["```swift", line].map(Array.init), highlighter: CodeHighlighter())
        let parts = try #require(blocks.segments(at: 1))
        #expect(parts.map(\.text).joined().utf8.elementsEqual(line.utf8))
        #expect(parts.contains { $0.style == .codeString && $0.text == "\"👩🏽‍💻 e\u{301}\"" })
        #expect(parts.contains { $0.style == .codeLiteral && $0.text == "42" })
        let rows = VisualLine.rows(for: parts, width: 12, continuationIndent: 0, showEnd: true)
        #expect(rows.last?.end == line.count)
    }

    @Test func largeBlocksFallBackToPlainCode() {
        let line = Array(repeating: Character("a"), count: CodeHighlighter.byteLimit + 1)
        let blocks = CodeBlocks(lines: [Array("```json"), line], highlighter: CodeHighlighter())
        #expect(blocks.segments(at: 1) == nil)
        #expect(Markdown.segments(String(line), source: true, code: true).first?.style == .code)
    }

    @Test func tracksClosingFencesAndPlainCode() {
        let lines = ["````js", "/*", "```", "if", "*/", "~~~~", "````", "```unknown", "let x = 42", "```",
                     "```text", "let x = 42", "```", "~~~", "**literal**", "~~~", "outside"]
        let blocks = CodeBlocks(lines: lines.map(Array.init), highlighter: CodeHighlighter())
        #expect(blocks.segments(at: 3)?.first?.style == .codeComment)
        #expect(blocks.rows[5] == .highlighted(0))
        #expect(blocks.rows[6] == .fence)
        for row in [8, 11, 14] {
            #expect(blocks.rows[row] == .code)
            #expect(blocks.segments(at: row) == nil)
        }
        #expect(blocks.rows[16] == .markdown)
    }
}
