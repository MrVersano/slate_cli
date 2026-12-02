import Foundation
import Testing
@testable import Slate

struct WikiLinkTests {
    @Test func completionPreservesTextAfterTheCursor() throws {
        let doc = try Document(URL(fileURLWithPath: "/unused.md"))
        doc.replace("📝 [[pn and more")
        doc.move(6)
        let link = try #require(WikiLink.atCursor(in: doc))
        #expect(!link.closed)
        #expect(link.target == "pn")

        let targets = WikiLink.targets(for: ["Projects/Plan.md", "Notes.markdown", "Plan.md", "Plan.mdown"])
        #expect(WikiLink.matches("pn", in: targets) == ["Plan.md", "Plan.mdown", "Projects/Plan"])
        doc.replace("[[Projects/Plan]]", in: link.range)
        #expect(String(doc.text) == "📝 [[Projects/Plan]] and more")
    }

    @Test func revealsOnlyTheWikilinkAtTheCursor() {
        let line = "**[[First]]** and [[Second]]"
        func render(cursor: Int?, source: Bool = true) -> [VisualLine.Glyph] {
            let parts = Markdown.segments(line, source: source, code: false, showWikiLinks: true, cursor: cursor)
            return VisualLine.rows(for: parts, width: nil, continuationIndent: 0, showEnd: source).flatMap(\.glyphs)
        }

        let outside = render(cursor: 0)
        #expect(outside.count == line.count)
        #expect(outside.map(\.text).joined() == "**First** and Second")
        #expect(outside.filter { $0.style == .link }.map(\.text).joined() == "FirstSecond")
        #expect(render(cursor: 4).map(\.text).joined() == "**[[First]]** and Second")
        #expect(render(cursor: 20).map(\.text).joined() == "**First** and [[Second]]")
        #expect(render(cursor: nil, source: false).map(\.text).joined() == "First and Second")
    }

    @Test func hiddenBracketsPreserveCursorOffsets() {
        let line = "A [[📝 Note]] Z"
        let parts = Markdown.segments(line, source: true, code: false, showWikiLinks: true, cursor: 13)
        let row = VisualLine.rows(for: parts, width: nil, continuationIndent: 0, showEnd: true)[0]
        #expect(parts.filter { !$0.hidden }.map(\.text).joined() == "A 📝 Note Z")
        #expect(row.glyphs.count == line.count)
        #expect(row.column(at: 4) == 2)
        #expect(row.column(at: 11) == row.column(at: 12))
        #expect(row.offset(at: 2, includingEnd: true) == 4)
    }

    @Test func hiddenBracketsDoNotTakeUpWrapWidth() {
        let parts = Markdown.segments("[[Note]]", source: true, code: false, showWikiLinks: true, cursor: 8)
        let rows = VisualLine.rows(for: parts, width: 4, continuationIndent: 0, showEnd: true)
        #expect(rows.map { $0.glyphs.map(\.text).joined() } == ["Note", ""])
        #expect(rows.map(\.start) == [0, 8])
    }

    @Test func keepsBracketsInCodeAndSingleFileMode() {
        let source = "Escaped \\[[note]], `[[code]]`, and [[unfinished"
        let escaped = Markdown.segments(source, source: true, code: false, showWikiLinks: true)
        #expect(escaped.filter { !$0.hidden }.map(\.text).joined() == source)
        #expect(Markdown.segments("[[Note]]", source: false, code: true, showWikiLinks: true).map(\.text) == ["[[Note]]"])
        #expect(Markdown.segments("[[Note]]", source: false, code: false).map(\.text) == ["[[Note]]"])
    }

    @Test(arguments: ["`[[Draft]]`", "\\[[Draft]]", "```text\n[[Draft]]\n```"])
    func ignoresCodeAndEscapedBrackets(text: String) throws {
        let doc = try Document(URL(fileURLWithPath: "/unused.md"))
        doc.replace(text)
        doc.move(Array(text).firstIndex(of: "D")!)
        #expect(WikiLink.atCursor(in: doc) == nil)
    }

    @Test func followsExistingNotesAndCreatesMissingNotesInFolderMode() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let subfolder = folder.appendingPathComponent("Projects")
        try FileManager.default.createDirectory(at: subfolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let index = try Document.create(named: "Index", in: folder)
        let plan = try Document.create(named: "Plan", in: subfolder, fileExtension: "markdown")
        let editor = try Editor(path: folder, settings: Settings())
        editor.openNote(at: index.path)

        let source = try #require(editor.document)
        source.replace("[[plan]]")
        source.move(source.cursor - 1)
        #expect(editor.followWikiLink(in: source))
        #expect(editor.document?.path == plan.path)
        #expect(try String(contentsOf: index.path, encoding: .utf8) == "[[plan]]")

        editor.navigateNotes(forward: false)
        let returned = try #require(editor.document)
        returned.replace("[[Projects/New note]]", in: 0..<returned.text.count)
        returned.move(5)

        let fileEditor = try Editor(path: index.path, settings: Settings())
        let singleFile = try #require(fileEditor.document)
        singleFile.replace("[[Missing]]", in: 0..<singleFile.text.count)
        singleFile.move(3)
        #expect(!fileEditor.followWikiLink(in: singleFile))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("Missing.md").path))

        #expect(editor.followWikiLink(in: returned))
        let created = subfolder.appendingPathComponent("New note.md")
        #expect(editor.document?.path == created)
        #expect(try Data(contentsOf: created).isEmpty)
        editor.navigateNotes(forward: false)
        #expect(editor.document?.path == index.path)
        #expect(editor.document.map { String($0.text) } == "[[Projects/New note]]")
    }
}
