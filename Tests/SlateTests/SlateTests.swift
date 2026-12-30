import Foundation
import Testing
@testable import Slate

struct SlateTests {
    @Test(arguments: ["*", "**", "_", "__", "~", "~~", "`", "``", "=", "==", "\"", "'",
                      "(", ")", "[", "]", "[[", "{", "}", "<", ">"])
    func testTypingWrapsSelection(marker: String) throws {
        try withTemporaryDirectory { directory in
            for backwards in [false, true] {
                let doc = try Document(directory.appendingPathComponent("notes.md"))
                doc.replace("before café 👩‍💻 after")
                let start = 7
                let end = start + "café 👩‍💻".count
                doc.move(backwards ? end : start)
                doc.move(backwards ? start : end, selecting: true)
                doc.typeText(marker)
                let pairs = ["(": ")", ")": "(", "[": "]", "]": "[", "{": "}", "}": "{", "<": ">", ">": "<"]
                let first = String(marker.first!)
                let partner = String(repeating: pairs[first] ?? first, count: marker.count)
                let closing = [")", "]", "}", ">"].contains(first)
                let expected = "before " + (closing ? partner : marker) + "café 👩‍💻" + (closing ? marker : partner) + " after"
                #expect(String(doc.text) == expected)
                #expect(String(doc.text[doc.selection]) == "café 👩‍💻")
                #expect(doc.cursor == (backwards ? start : end) + marker.count)
                doc.history(redoing: false)
                #expect(String(doc.text) == "before café 👩‍💻 after")
                #expect(doc.selection == start..<end)
                doc.history(redoing: true)
                #expect(String(doc.text) == expected)
                #expect(String(doc.text[doc.selection]) == "café 👩‍💻")
            }
        }
    }

    @Test func testTypingRepeatedMarkersAndOrdinaryText() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("text")
            doc.move(0)
            doc.move(4, selecting: true)
            doc.typeText("*")
            doc.typeText("*")
            #expect(String(doc.text) == "**text**")
            doc.typeText("replacement")
            #expect(String(doc.text) == "**replacement**")
            doc.typeText("(")
            #expect(String(doc.text) == "**replacement(**")
            doc.move(2)
            doc.move(13, selecting: true)
            doc.replace("**") // Pasting still replaces the selection.
            #expect(String(doc.text) == "****(**")
        }
    }

    @Test func strikethroughOverlaysVisibleGlyphs() {
        let struck = Terminal.renderGlyph("D", width: 1, struck: true)
        #expect(struck == "D\u{0336}")
        #expect(Terminal.renderGlyph("\u{0301}", width: 0, struck: true) == "\u{0301}")
        #expect(Terminal.renderGlyph("D", width: 1, struck: false) == "D")
        #expect(Terminal.renderGlyph("    ", width: 4, struck: true) == "    ")
    }

    @Test(arguments: [
        ("before\n```swift\n  first\n\nsecond\n```\nafter", 3, "  first\n\nsecond"),
        ("~~~~\n~~~\ncode\n~~~~~", 2, "~~~\ncode"),
        ("~~~\ncode\n", 2, "code\n"),
        ("```\n\n```", 1, ""),
        ("```\ncode\n```", 0, nil),
        ("```\ncode\n```", 2, nil),
        ("```\ncode\n```\nplain", 3, nil)
    ] as [(String, Int, String?)])
    func testCopyCodeBlock(original: String, row: Int, expected: String?) throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace(original)
            let offset = DocumentLayout(doc.text).starts[row]
            doc.move(offset)
            #expect(doc.clipboardText(copyCodeBlock: true) == expected)
            #expect(doc.clipboardText(copyCodeBlock: false) == nil)
            #expect(doc.cursor == offset)
            #expect(doc.selection.isEmpty)
            #expect(String(doc.text) == original)
        }
    }

    @Test func testCopyPrefersSelectedTextInsideCodeBlock() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("```\nfirst\nsecond\n```")
            doc.move(4)
            doc.move(9, selecting: true)
            #expect(doc.clipboardText(copyCodeBlock: true) == "first")
            #expect(doc.clipboardText(copyCodeBlock: false) == "first")
            #expect(doc.selection == 4..<9)
        }
    }

    private func withTemporaryDirectory(_ test: (URL) throws -> Void) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: url) }
        try test(url)
    }

    @Test(arguments: [
        ("- first", "- first\n- "),
        ("  * first", "  * first\n  * "),
        ("\t+ first", "\t+ first\n\t+ "),
        ("9. first", "9. first\n10. "),
        ("2) first", "2) first\n3) "),
        ("- [x] done", "- [x] done\n- [ ] "),
        ("first\n  - [ ] ", "first\n"),
        ("first\n3. ", "first\n"),
        ("```md\n- code", "```md\n- code\n"),
        ("~~~\n~~~\n- item", "~~~\n~~~\n- item\n- "),
        ("plain", "plain\n")
    ])
    func testEnterAtEndOfLine(original: String, expected: String) throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace(original)
            doc.insertNewline()
            #expect(String(doc.text) == expected)
            #expect(doc.cursor == expected.count)
            doc.history(redoing: false)
            #expect(String(doc.text) == original)
            #expect(doc.cursor == original.count)
        }
    }

    @Test func testEnterInQuote() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("> hello world")
            doc.insertNewline()
            #expect(String(doc.text) == "> hello world\n> ")
            doc.insertNewline()
            #expect(String(doc.text) == "> hello world\n")
            let other = try Document(directory.appendingPathComponent("other.md"))
            other.replace("> a\n> bc")
            other.move(7)
            other.insertNewline()
            #expect(String(other.text) == "> a\n> b\n> c")
        }
    }

    @Test func testEnterWithinListAndWithSelection() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("- first\n- second")
            doc.move(7)
            doc.insertNewline()
            #expect(String(doc.text) == "- first\n- \n- second")
            doc.history(redoing: false)
            doc.move(4)
            doc.insertNewline()
            #expect(String(doc.text) == "- fi\nrst\n- second")
            doc.history(redoing: false)
            doc.move(2)
            doc.move(7, selecting: true)
            doc.insertNewline()
            #expect(String(doc.text) == "- \n\n- second")
        }
    }

    @Test func testIndentLineFromMiddlePreservesCursorAndUndo() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("first\n  second\nthird")
            doc.move(10)

            doc.indentLine()
            #expect(String(doc.text) == "first\n      second\nthird")
            #expect(doc.cursor == 14)

            doc.history(redoing: false)
            #expect(String(doc.text) == "first\n  second\nthird")
            #expect(doc.cursor == 10)
        }
    }

    @Test(arguments: ["      ", "  ", "\t", ""])
    func testUnindentLinePreservesCursorAndUndo(indentation: String) throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            let original = "first\n" + indentation + "second\nthird"
            let remaining = String(indentation.dropFirst(indentation == "\t" ? 1 : 4))
            doc.replace(original)
            doc.move(8 + indentation.count)

            doc.unindentLine()
            #expect(String(doc.text) == "first\n" + remaining + "second\nthird")
            #expect(doc.cursor == 8 + remaining.count)

            doc.history(redoing: false)
            #expect(String(doc.text) == (indentation.isEmpty ? "" : original))
            #expect(doc.cursor == (indentation.isEmpty ? 0 : 8 + indentation.count))
        }
    }

    @Test func testFilePreviewUsesFirstNonblankLine() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent("preview.md")
            #expect(Document.preview(at: path).isEmpty)
            try Data(" \t\r\n\r\n  café 👋  \r\nLater text".utf8).write(to: path)
            #expect(Document.preview(at: path) == "café 👋")
            try Data().write(to: path)
            #expect(Document.preview(at: path).isEmpty)
        }
    }

    @Test func testSwitcherSearchUsesLiteralContentAndFuzzyFilenames() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent("notes.md")
            let contents = String(repeating: "x", count: 5000) + "\nBetter build\nRelease checklist"
            try Data(contents.utf8).write(to: path)
            let lines = Document.lines(at: path)
            #expect(SwitcherSearch("btb").firstMatchingLine(in: lines) == nil)
            #expect(SwitcherSearch("btb").fuzzyScore(in: "better build.md") != nil)
            #expect(SwitcherSearch("RELEASE CHECKLIST").firstMatchingLine(in: lines)?.preview == "Release checklist")
            #expect(SwitcherSearch("release list").firstMatchingLine(in: lines) == nil)
            #expect(SwitcherSearch("absent").firstMatchingLine(in: lines) == nil)
            #expect(SwitcherSearch("abc").firstMatchingLine(in: ["a b c", "ABC"])?.preview == "ABC")
            #expect(SwitcherSearch("match").firstMatchingLine(in: ["A long line with a MATCH here"])?.preview
                == "…h a MATCH here")
        }
    }

    @Test func testSwitcherPrioritizesTitleMatchesOverContentMatches() throws {
        try withTemporaryDirectory { directory in
            for (name, contents) in [
                ("a.md", "Release checklist"),
                ("Release checklist.md", "Unrelated content"),
                ("Really excellent list.md", "Release checklist"),
                ("z.md", "release checklist")
            ] {
                try Data(contents.utf8).write(to: directory.appendingPathComponent(name))
            }
            let editor = try Editor(path: directory, settings: Settings())
            editor.handlePicker(.text("rel"))
            #expect(editor.results == ["Release checklist.md", "Really excellent list.md"])
            let deadline = Date().addingTimeInterval(5)
            while !editor.pollSwitcherSearch(), Date() < deadline {
                Thread.sleep(forTimeInterval: 0.001)
            }
            #expect(editor.results == ["Release checklist.md", "Really excellent list.md", "a.md", "z.md"])
        }
    }

    @Test func testSwitcherContentSearchDiscardsSupersededQueries() throws {
        try withTemporaryDirectory { directory in
            try Data("first\nsecond".utf8).write(to: directory.appendingPathComponent("note.md"))
            let search = SwitcherContentSearch()
            search.start("first", files: ["note.md"], root: directory)
            search.start("missing", files: ["note.md"], root: directory)
            let deadline = Date().addingTimeInterval(5)
            var result: [String: String]?
            repeat {
                result = search.poll()
                if result == nil { Thread.sleep(forTimeInterval: 0.001) }
            } while result == nil && Date() < deadline
            #expect(result == [:])
            search.start("", files: [], root: directory)
            #expect(search.poll() == nil)
        }
    }

    @Test func testLiteralSearchAndReplacementAcrossUnicodeText() throws {
        let text = Array("👩‍💻 a.b A.B a.b")
        let search = try DocumentSearch("a.b", in: text, regex: false)
        #expect(search.matches.map(\.range) == [2..<5, 10..<13])
        #expect(search.replacingAll(in: text, with: "$1") == "👩‍💻 $1 A.B $1")
    }

    @Test func testRegexCapturesAndInvalidPatterns() throws {
        let text = Array("👋 id=12\nid=34")
        let search = try DocumentSearch(#"(id)=(\d+)"#, in: text, regex: true)
        #expect(search.matches.map(\.range) == [2..<7, 8..<13])
        #expect(search.replacingAll(in: text, with: "$2:$1") == "👋 12:id\n34:id")
        #expect(throws: SlateError.self) { try DocumentSearch("(", in: text, regex: true) }
        #expect(try DocumentSearch("", in: text, regex: true).matches.isEmpty)
    }

    @Test func testZeroWidthRegexNavigationAndUndoableReplacement() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("aba")
            var panel = SearchPanel(replacing: true, origin: 1)
            panel.query = "(?=a)"
            panel.regex = true
            panel.refresh(in: doc, from: panel.origin)
            #expect(doc.cursor == 2)
            panel.step(by: 1, in: doc)
            #expect(doc.cursor == 0)
            panel.step(by: -1, in: doc)
            #expect(doc.cursor == 2)
            let search = try #require(panel.search)
            doc.replace(search.replacingAll(in: doc.text, with: "!"), in: 0..<doc.text.count)
            #expect(String(doc.text) == "!ab!a")
            doc.history(redoing: false)
            #expect(String(doc.text) == "aba")
        }
    }

    @Test func testNewFileIsCreatedOnlyAfterEditAndSave() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent("notes.md")
            let doc = try Document(path)
            try doc.save()
            #expect(!FileManager.default.fileExists(atPath: path.path))
            Formatting.bold.apply(to: doc)
            doc.replace("café 👋")
            try doc.save()
            #expect(try String(contentsOf: path, encoding: .utf8) == "**café 👋**")
        }
    }

    @Test func testCreateNoteWritesBlankMarkdownAndRejectsDuplicates() throws {
        try withTemporaryDirectory { directory in
            let note = try Document.create(named: "Project notes", in: directory)
            #expect(note.path == directory.appendingPathComponent("Project notes.md"))
            #expect(try Data(contentsOf: note.path).isEmpty)
            note.replace("# Project")
            try note.save()
            #expect(throws: SlateError.self) {
                try Document.create(named: "Project notes.md", in: directory)
            }
            #expect(try String(contentsOf: note.path, encoding: .utf8) == "# Project")
        }
    }

    @Test(arguments: ["", "   ", "../outside", "nested/note", ".md"])
    func testCreateNoteRejectsInvalidNames(name: String) throws {
        try withTemporaryDirectory { directory in
            #expect(throws: SlateError.self) { try Document.create(named: name, in: directory) }
            let entries = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            #expect(entries.isEmpty)
        }
    }

    @Test func testRenameFlushesEditsAndKeepsDocumentHistory() throws {
        try withTemporaryDirectory { directory in
            let original = directory.appendingPathComponent("original.markdown")
            let renamed = directory.appendingPathComponent("new name.markdown")
            try Data("before".utf8).write(to: original)
            let doc = try Document(original)
            doc.replace("after", in: 0..<doc.text.count)
            try doc.rename(to: "new name")
            #expect(doc.path == renamed.resolvingSymlinksInPath())
            #expect(!FileManager.default.fileExists(atPath: original.path))
            #expect(try String(contentsOf: renamed, encoding: .utf8) == "after")
            doc.history(redoing: false)
            try doc.save()
            #expect(try String(contentsOf: renamed, encoding: .utf8) == "before")
        }
    }

    @Test func testRenameRejectsExistingDestinationAndFolderPaths() throws {
        try withTemporaryDirectory { directory in
            let original = try Document.create(named: "original", in: directory)
            let existing = try Document.create(named: "existing", in: directory)
            existing.replace("keep this")
            try existing.save()
            #expect(throws: SlateError.self) { try original.rename(to: "existing") }
            #expect(throws: SlateError.self) { try original.rename(to: "../outside") }
            #expect(FileManager.default.fileExists(atPath: original.path.path))
            #expect(try String(contentsOf: existing.path, encoding: .utf8) == "keep this")
        }
    }

    @Test func testMoveToTrashPreservesPendingEdits() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document.create(named: directory.lastPathComponent, in: directory)
            doc.replace("pending edit")
            let trashed = try #require(try doc.moveToTrash())
            defer { try? FileManager.default.removeItem(at: trashed) }
            #expect(!FileManager.default.fileExists(atPath: doc.path.path))
            #expect(try String(contentsOf: trashed, encoding: .utf8) == "pending edit")
        }
    }

    @Test func testSwitcherDeleteRequiresConfirmationAndPreservesOtherNotes() throws {
        try withTemporaryDirectory { directory in
            let active = try Document.create(named: "active", in: directory)
            let name = "delete-\(UUID().uuidString)"
            let target = try Document.create(named: name, in: directory)
            let switcher = try Editor(path: directory, settings: Settings())
            switcher.handlePicker(.text(name))
            switcher.handlePicker(.action("delete-note"))
            #expect(FileManager.default.fileExists(atPath: target.path.path))
            switcher.handlePicker(.action("escape"))
            #expect(switcher.results == [target.path.lastPathComponent])
            switcher.handlePicker(.action("delete-note"))
            switcher.handlePicker(.action("enter"))
            defer {
                try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent(".Trash").appendingPathComponent(target.path.lastPathComponent))
            }
            #expect(!FileManager.default.fileExists(atPath: target.path.path))
            #expect(switcher.results.isEmpty)
            #expect(FileManager.default.fileExists(atPath: active.path.path))
        }
    }

    @Test func testSwitcherDeleteCancelPreservesSelection() throws {
        try withTemporaryDirectory { directory in
            _ = try Document.create(named: "first", in: directory)
            let second = try Document.create(named: "second", in: directory)
            let editor = try Editor(path: directory, settings: Settings(switcherSort: .alphabetical))
            editor.handlePicker(.action("down"))
            editor.handlePicker(.action("delete-note"))
            editor.handlePicker(.action("escape"))
            editor.handlePicker(.action("enter"))
            #expect(editor.document?.path == second.path)
            #expect(FileManager.default.fileExists(atPath: second.path.path))
        }
    }

    @Test func testSwitcherDeleteWithNoMatchesDoesNothing() throws {
        try withTemporaryDirectory { directory in
            let editor = try Editor(path: directory, settings: Settings())
            editor.handlePicker(.text("missing"))
            editor.handlePicker(.action("delete-note"))
            editor.handlePicker(.action("enter"))
            #expect(editor.results.isEmpty)
            #expect(editor.document == nil)
            #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
        }
    }

    @Test func testSwitcherDeleteProtectsChangesAfterConfirmationOpens() throws {
        try withTemporaryDirectory { directory in
            let target = try Document.create(named: "target", in: directory)
            let editor = try Editor(path: directory, settings: Settings())
            editor.handlePicker(.action("delete-note"))
            try Data("external edit".utf8).write(to: target.path)
            editor.handlePicker(.action("enter"))
            #expect(try String(contentsOf: target.path, encoding: .utf8) == "external edit")
            editor.handlePicker(.action("escape"))
            #expect(editor.results == ["target.md"])
        }
    }

    @Test func testMoveToTrashRejectsExternalChanges() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document.create(named: "original", in: directory)
            try Data("external edit".utf8).write(to: doc.path)
            #expect(throws: SlateError.self) { try doc.moveToTrash() }
            #expect(try String(contentsOf: doc.path, encoding: .utf8) == "external edit")
        }
    }

    @Test func testSavePreservesCRLFAndFilePermissions() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent("notes.md")
            try Data("first\r\nsecond\r\n".utf8).write(to: path)
            try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: path.path)
            let doc = try Document(path)
            doc.move(doc.text.count)
            doc.replace("third\n")
            try doc.save()
            #expect(try String(contentsOf: path, encoding: .utf8) == "first\r\nsecond\r\nthird\r\n")
            let attributes = try FileManager.default.attributesOfItem(atPath: path.path)
            #expect(attributes[.posixPermissions] as? Int == 0o640)
        }
    }

    @Test func testSaveRejectsExternalChanges() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent("notes.md")
            try Data("original".utf8).write(to: path)
            let doc = try Document(path)
            doc.replace("edit")
            try Data("external".utf8).write(to: path)
            #expect(throws: SlateError.self) { try doc.save() }
            #expect(try String(contentsOf: path, encoding: .utf8) == "external")
            #expect(doc.deadline != nil)
        }
    }

    @Test func testUndoRedoAndMultilineFormatting() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("one\ntwo\nthree")
            doc.move(0)
            doc.move(8, selecting: true)
            Formatting.numbered.apply(to: doc)
            #expect(String(doc.text) == "1. one\n2. two\nthree")
            doc.history(redoing: false)
            #expect(String(doc.text) == "one\ntwo\nthree")
            #expect(doc.selection == 0..<8)
            doc.history(redoing: true)
            #expect(String(doc.text) == "1. one\n2. two\nthree")
        }
    }

    @Test func testRedoRestoresMultipleEditsAndSaves() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent("notes.md")
            let doc = try Document(path)
            doc.replace("one")
            doc.replace("\ntwo")
            doc.history(redoing: false)
            doc.history(redoing: false)
            #expect(doc.text.isEmpty)
            doc.history(redoing: true)
            #expect(String(doc.text) == "one")
            #expect(doc.cursor == 3)
            doc.history(redoing: true)
            #expect(String(doc.text) == "one\ntwo")
            #expect(doc.cursor == 7)
            let revision = doc.textRevision
            doc.history(redoing: true)
            #expect(doc.textRevision == revision)
            try doc.save()
            #expect(try String(contentsOf: path, encoding: .utf8) == "one\ntwo")
        }
    }

    @Test func testNewEditAfterUndoClearsRedo() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("one")
            doc.replace(" two")
            doc.history(redoing: false)
            doc.replace(" three")
            doc.history(redoing: true)
            #expect(String(doc.text) == "one three")
            doc.history(redoing: false)
            #expect(String(doc.text) == "one")
            doc.history(redoing: true)
            #expect(String(doc.text) == "one three")
        }
    }

    @Test func testWordMovementExtendsSelectionAcrossPunctuation() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.moveByWord(forward: true, selecting: true)
            #expect(doc.cursor == 0)
            doc.replace("café, 世界\nnext")
            doc.move(2)
            doc.moveByWord(forward: true, selecting: true)
            #expect(String(doc.text[doc.selection]) == "fé")
            doc.moveByWord(forward: true, selecting: true)
            #expect(String(doc.text[doc.selection]) == "fé, 世界")
            doc.moveByWord(forward: false, selecting: true)
            #expect(String(doc.text[doc.selection]) == "fé, ")
            doc.moveByWord(forward: false, selecting: true)
            #expect(String(doc.text[doc.selection]) == "ca")
        }
    }

    @Test func testMoveLinesPreservesSelectionAndUndo() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("one\ntwo\nthree\nfour\n")
            doc.move(13)
            doc.move(4, selecting: true)
            doc.moveLines(up: true)
            #expect(String(doc.text) == "two\nthree\none\nfour\n")
            #expect(doc.cursor == 0)
            #expect(doc.selection == 0..<9)
            doc.moveLines(up: true)
            #expect(doc.cursor == 0)
            doc.history(redoing: false)
            #expect(String(doc.text) == "one\ntwo\nthree\nfour\n")
            #expect(doc.selection == 4..<13)
            doc.history(redoing: true)
            #expect(doc.selection == 0..<9)
            doc.move(16)
            doc.moveLines(up: false)
            #expect(String(doc.text) == "two\nthree\none\nfour\n")
            doc.moveLines(up: true)
            #expect(String(doc.text) == "two\nthree\nfour\none\n")
            #expect(doc.cursor == 12)
        }
    }

    @Test func testDeleteWordAndLineCanBeUndone() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.deleteLine()
            doc.deleteWordBackward()
            doc.replace("first\ncafé world  \nlast")
            doc.move(18)
            doc.deleteWordBackward()
            #expect(String(doc.text) == "first\ncafé \nlast")
            doc.deleteLine()
            #expect(String(doc.text) == "first\nlast")
            doc.history(redoing: false)
            #expect(String(doc.text) == "first\ncafé \nlast")
            doc.history(redoing: false)
            #expect(doc.cursor == 18)
            #expect(String(doc.text) == "first\ncafé world  \nlast")
            doc.move(doc.text.count)
            doc.deleteLine()
            #expect(String(doc.text) == "first\ncafé world  ")
        }
    }

    @Test func testNoteNavigationSavesEditsAndBranches() throws {
        try withTemporaryDirectory { root in
            let first = root.appendingPathComponent("first.md")
            let second = root.appendingPathComponent("second.md")
            let third = root.appendingPathComponent("third.md")
            for path in [first, second, third] {
                try Data().write(to: path)
            }
            let editor = try Editor(path: first, settings: Settings())
            editor.navigateNotes(forward: false)
            #expect(editor.document?.path == first)
            editor.openNote(at: second)
            editor.document?.replace("saved on navigation")
            editor.navigateNotes(forward: false)
            #expect(editor.document?.path == first)
            #expect(try String(contentsOf: second, encoding: .utf8) == "saved on navigation")
            editor.openNote(at: first)
            editor.navigateNotes(forward: true)
            #expect(editor.document?.path == second)
            editor.navigateNotes(forward: false)
            editor.openNote(at: third)
            editor.navigateNotes(forward: true)
            #expect(editor.document?.path == third)
            editor.navigateNotes(forward: false)
            #expect(editor.document?.path == first)
        }
    }

    @Test func testGhosttyCommandArrowsAndSelectAllControlKeys() {
        // Ghostty sends 0x01 and 0x05 for Command+Left and Command+Right.
        #expect(Terminal.controls[1] == "home")
        #expect(Terminal.controls[5] == "end")
        #expect(Terminal.controls[7] == "select-all")
        #expect(Terminal.controls[25] == "redo")
    }

    @Test(arguments: [
        ("[", "note-back"), ("]", "note-forward"),
        ("[91;3u", "note-back"), ("[93;3u", "note-forward"),
        ("[27;3;91~", "note-back"), ("[27;3;93~", "note-forward"),
        ("[91;10u", "note-back"), ("[93;10u", "note-forward"),
        ("[91:123;10u", "note-back"), ("[93:125;10u", "note-forward"),
        ("b", "word-left"), ("[1;4C", "select-word-right"), ("[1;10D", "select-home"),
        ("[1;9C", "end"), ("[1;9D", "home"), ("[1;3A", "move-line-up"), ("[1;3B", "move-line-down"),
        ("[97;9u", "select-all"), ("[97;5u", "select-all"), ("[27;5;97~", "select-all"),
        ("\u{7f}", "delete-word-backward"), ("\u{8}", "delete-word-backward"),
        ("[127;3u", "delete-word-backward"), ("[127;9u", "delete-line"),
        ("[99;9u", "copy"), ("[120;9u", "cut"), ("[118;9u", "paste"),
        ("[99;5u", "copy-code-or-selection"), ("[27;5;99~", "copy-code-or-selection"),
        ("[122;9u", "undo"), ("[122;5u", "undo"),
        ("[122;10u", "redo"), ("[122;6u", "redo"),
        ("[122:90;10u", "redo"), ("[122:90;6u", "redo"),
        ("[90;10u", "redo"), ("[90;6u", "redo"),
        ("[27;6;122~", "redo"), ("[27;6;90~", "redo"),
        ("[121;5u", "redo"), ("[27;5;121~", "redo"),
        ("[Z", "unindent"), ("[9;2u", "unindent"),
        ("[13;5u", "open-link"), ("[27;5;13~", "open-link"),
    ])
    func testModifiedTerminalKeys(sequence: String, action: String) {
        #expect(Terminal.escapeAction(sequence) == action)
    }

    @Test func testTerminalMouseCoordinates() {
        let press = Terminal.mouseEvent("[<0;32;4M")
        #expect(press?.row == 3)
        #expect(press?.column == 31)
        #expect(press?.pressed == true)
        #expect(Terminal.mouseEvent("[<0;32;4m")?.pressed == false)
        #expect(Terminal.mouseEvent("[<1;32;4m") == nil)
        #expect(Terminal.mouseEvent("[<0;0;4m") == nil)
    }

    @Test func testMouseDragReports() {
        let drag = Terminal.dragEvent("[<32;12;6M")
        #expect(drag?.row == 5)
        #expect(drag?.column == 11)
        #expect(Terminal.dragEvent("[<32;12;6m") == nil)
        #expect(Terminal.dragEvent("[<0;12;6M") == nil)
    }

    @Test func testMouseWheelReports() {
        #expect(Terminal.wheelDelta("[<64;10;5M") == -1)
        #expect(Terminal.wheelDelta("[<65;10;5M") == 1)
        #expect(Terminal.wheelDelta("[<0;10;5M") == nil)
        #expect(Terminal.wheelDelta("[<64;10;5m") == nil)
    }

    @Test(arguments: [false, true])
    func testWrappedLinkGlyphsKeepTheirDestinations(source: Bool) {
        let line = "- **see** [wrapped label](first.md) and [second](second.md)"
        let parts = Markdown.segments(line, source: source, code: false)
        let rows = VisualLine.rows(for: parts, width: 8, continuationIndent: 2, showEnd: source)
        let glyphs = rows.flatMap(\.glyphs)
        let first = glyphs.filter { $0.destination == "first.md" }.map(\.text).joined()
        let second = glyphs.filter { $0.destination == "second.md" }.map(\.text).joined()
        #expect(first.filter { !$0.isWhitespace } == (source ? "[wrappedlabel](first.md)" : "wrappedlabel"))
        #expect(second == (source ? "[second](second.md)" : "second"))
        #expect(rows.filter { $0.glyphs.contains { $0.destination == "first.md" } }.count > 1)
        #expect(glyphs.filter { $0.style == .strong }.allSatisfy { $0.destination == nil })
    }

    @Test func testLinkAtCursor() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            #expect(doc.linkAtCursor() == nil)
            let first = "[site](https://example.com)"
            let second = "[note](other%20note.md)"
            doc.replace("👋 \(first) and \(second)\n")

            doc.move("👋 [si".count)
            #expect(doc.linkAtCursor()?.absoluteString == "https://example.com")
            doc.move("👋 [site](https://".count)
            #expect(doc.linkAtCursor()?.absoluteString == "https://example.com")
            doc.move("👋 \(first)".count)
            #expect(doc.linkAtCursor() == nil)
            doc.move("👋 \(first) and [n".count)
            #expect(doc.linkAtCursor()?.path == directory.appendingPathComponent("other note.md").path)
        }
    }

    @Test func testLinkAtCursorIgnoresCode() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            doc.replace("`[site](https://example.com)`\n~~~md\n[site](https://example.com)\n~~~\n[site](https://example.com)")
            doc.move(3)
            #expect(doc.linkAtCursor() == nil)
            doc.move("`[site](https://example.com)`\n~~~md\n[si".count)
            #expect(doc.linkAtCursor() == nil)
            doc.move(doc.text.count - 1)
            #expect(doc.linkAtCursor()?.absoluteString == "https://example.com")
        }
    }

    @Test func testMarkdownRendersInactiveLinesAndPreservesActiveSource() {
        let line = "# **bold** and [link](https://example.com)"
        let rendered = Markdown.segments(line, source: false, code: false)
        #expect(rendered.map(\.text).joined() == "bold and link")
        #expect(rendered.contains { $0.style == .strong && $0.text == "bold" })
        #expect(Markdown.segments(line, source: true, code: false).map(\.text).joined() == line)
        #expect(Markdown.fenceParts("~~~swift")?.marker == "~~~")
    }

    @Test func testMarkdownHighlightsTextAndPreservesSourceMarkers() {
        let line = "a==café 👋==b and ==more=="
        let rendered = Markdown.segments(line, source: false, code: false)
        #expect(rendered.map(\.text).joined() == "acafé 👋b and more")
        #expect(rendered.filter { $0.style == .highlight }.map(\.text) == ["café 👋", "more"])

        let source = Markdown.segments(line, source: true, code: false)
        #expect(source.map(\.text).joined() == line)
        #expect(source.filter { $0.style == .marker }.map(\.text) == ["==", "==", "==", "=="])
        #expect(source.filter { $0.style == .highlight }.map(\.text) == ["café 👋", "more"])
        #expect(Markdown.segments(line, source: false, code: true).first?.style == .code)
    }

    @Test(arguments: ["==unclosed", "====", "===extra===", "==extra===", "== padded ==", "`==code==`"])
    func testMarkdownIgnoresInvalidHighlightDelimiters(line: String) {
        let rendered = Markdown.segments(line, source: false, code: false)
        #expect(!rendered.contains { $0.style == .highlight })
    }

    @Test func testHighlightFormattingWrapsSelectionOrInsertsMarkers() throws {
        try withTemporaryDirectory { directory in
            let doc = try Document(directory.appendingPathComponent("notes.md"))
            Formatting.highlight.apply(to: doc)
            #expect(doc.cursor == 2)
            doc.replace("important")
            #expect(String(doc.text) == "==important==")

            doc.replace("selected", in: 0..<doc.text.count)
            doc.move(0)
            doc.move(doc.text.count, selecting: true)
            Formatting.highlight.apply(to: doc)
            #expect(String(doc.text) == "==selected==")
        }
    }

    @Test(arguments: ["    one two three", "  - one two three", "12. one two three", "\tone two three"])
    func testWrappedLinesAlignWithContent(line: String) {
        for source in [false, true] {
            let parts = Markdown.segments(line, source: source, code: false)
            let indent = Markdown.continuationIndent(line, code: false)
            let rows = VisualLine.rows(for: parts, width: 13, continuationIndent: indent, showEnd: source)
            #expect(indent == 4)
            #expect(rows.count == 2)
            #expect(rows.last?.glyphs.first?.column == 4)
            #expect(rows.last?.glyphs.map(\.text).joined() == "three")
        }
    }

    @Test func testWrappingKeepsSourceOffsetsAndSplitsLongWords() {
        let rows = VisualLine.rows(for: [Markdown.Segment("hello abcdef", .strong)], width: 5,
                                   continuationIndent: 0, showEnd: true)
        #expect(rows.map(\.start) == [0, 6, 11])
        #expect(rows.map { $0.glyphs.map(\.text).joined() } == ["hello", "abcde", "f"])
        #expect(rows[1].column(at: 8) == 2)
        #expect(rows[1].offset(at: 5, includingEnd: false) == 10)
        #expect(rows[2].offset(at: 5, includingEnd: true) == 12)
        #expect(rows[2].glyphs.first?.style == .strong)

        let exact = VisualLine.rows(for: [Markdown.Segment("hello", .text)], width: 5, continuationIndent: 0, showEnd: true)
        #expect(exact.map(\.start) == [0, 5])
        let unwrapped = VisualLine.rows(for: [Markdown.Segment("hello abcdef", .text)], width: nil,
                                       continuationIndent: 0, showEnd: true)
        #expect(unwrapped.map(\.endColumn) == [12])
    }

    @Test func testNoteDisplayPathHidesOnlyTheFinalMarkdownExtension() {
        #expect(Editor.noteDisplayPath("Meeting.md") == "Meeting")
        #expect(Editor.noteDisplayPath("archive.md/Meeting.v2.MD") == "archive.md/Meeting.v2")
        #expect(Editor.noteDisplayPath("Meeting.markdown") == "Meeting")
        #expect(Editor.noteDisplayPath("Meeting.mdown") == "Meeting")
        #expect(Editor.noteDisplayPath("Meeting.txt") == "Meeting.txt")
        #expect(Editor.noteDisplayPath("archive.md/Meeting") == "archive.md/Meeting")
    }

    @Test func testEmptySwitcherSortsByModificationDateOrAlphabetically() throws {
        try withTemporaryDirectory { directory in
            for (name, timestamp) in [("B.md", 100), ("apple.md", 200), ("Z.md", 200)] {
                let file = directory.appendingPathComponent(name)
                try Data().write(to: file)
                try FileManager.default.setAttributes(
                    [.modificationDate: Date(timeIntervalSince1970: Double(timestamp))],
                    ofItemAtPath: file.path
                )
            }
            let defaultEditor = try Editor(path: directory, settings: Settings())
            #expect(defaultEditor.results == ["apple.md", "Z.md", "B.md"])
            let alphabeticalEditor = try Editor(path: directory, settings: Settings(switcherSort: .alphabetical))
            #expect(alphabeticalEditor.results == ["apple.md", "B.md", "Z.md"])
        }
    }

    @Test func testSettingsFormAdjustsNumbersWithArrowKeys() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent(".slate.json")
            let active = try Settings.load(from: path)
            var form = try SettingsForm(path: path)
            form.handle(.action("right"))
            form.handle(.action("down"))
            form.handle(.action("left"))
            let updated = try form.save(applyingTo: active)
            #expect(updated.textWidth == 77)
            #expect(updated.minimumMargin == 3)
            form.values[1] = "0"
            form.handle(.action("left"))
            #expect(form.values[1] == "0")
        }
    }

    @Test func testSettingsFormRestoresDefaultsOnSave() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent(".slate.json")
            let original = Data(#"{"text_width":100,"minimum_margin":8,"word_wrap":false,"switcher_sort":"alphabetical","git_auto_commit_minutes":12,"git_auto_commit_folders":["/notes"]}"#.utf8)
            try original.write(to: path)
            let active = try Settings.load(from: path)
            var form = try SettingsForm(path: path)
            for _ in SettingsForm.Field.allCases { form.handle(.action("tab")) }
            #expect(!form.saveSelected)
            form.handle(.action("enter"))
            #expect(try Data(contentsOf: path) == original)
            form.handle(.action("down"))
            #expect(form.saveSelected)
            _ = try form.save(applyingTo: active)
            let saved = try Settings.load(from: path)
            let defaults = Settings()
            #expect(saved.textWidth == defaults.textWidth)
            #expect(saved.minimumMargin == defaults.minimumMargin)
            #expect(saved.wordWrap == defaults.wordWrap)
            #expect(saved.switcherSort == defaults.switcherSort)
            #expect(saved.gitAutoCommitMinutes == defaults.gitAutoCommitMinutes)
            #expect(saved.gitAutoCommitFolders == ["/notes"])
        }
    }

    @Test func testSettingsFormMergesEditsAndPreservesSessionWrap() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent(".slate.json")
            var active = try Settings.load(from: path)
            active.wordWrap = false
            var form = try SettingsForm(path: path)
            form.values[0] = "240"
            try Data(#"{"text_width":76,"future":true,"git_auto_commit_folders":["/notes"]}"#.utf8)
                .write(to: path)
            let updated = try form.save(applyingTo: active)
            #expect(updated.textWidth == 240)
            #expect(!updated.wordWrap)
            let saved = try Settings.load(from: path)
            #expect(saved.textWidth == 240)
            #expect(saved.wordWrap)
            #expect(saved.gitAutoCommitFolders == ["/notes"])
            #expect(try Settings.readObject(Data(contentsOf: path))["future"] as? Bool == true)
        }
    }

    @Test func testSettingsFormRejectsInvalidAndConflictingEdits() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent(".slate.json")
            let active = try Settings.load(from: path)
            let original = try Data(contentsOf: path)
            var form = try SettingsForm(path: path)
            for invalid in ["", "19", "241", String(Int.max) + "0"] {
                form.values[0] = invalid
                #expect(throws: SlateError.self) { try form.save(applyingTo: active) }
                #expect(try Data(contentsOf: path) == original)
            }
            form.values[0] = "20"
            let external = Data(#"{"text_width":90}"#.utf8)
            try external.write(to: path)
            #expect(throws: SlateError.self) { try form.save(applyingTo: active) }
            #expect(try Data(contentsOf: path) == external)
            #expect(active.textWidth == 76)
        }
    }

    @Test func testSettingsCreateDefaultsAndAcceptExistingConfiguration() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent(".slate.json")
            let defaults = try Settings.load(from: path)
            #expect(defaults.textWidth == 76)
            #expect(defaults.wordWrap)
            #expect(defaults.switcherSort == .modified)
            try Data(#"{"text_width":88,"minimum_margin":2}"#.utf8).write(to: path)
            let settings = try Settings.load(from: path)
            #expect(settings.textWidth == 88)
            #expect(settings.minimumMargin == 2)
            #expect(settings.wordWrap)
            #expect(settings.switcherSort == .modified)
            try Data(#"{"switcher_sort":"alphabetical"}"#.utf8).write(to: path)
            #expect(try Settings.load(from: path).switcherSort == .alphabetical)
            try Data(#"{"switcher_sort":"unknown"}"#.utf8).write(to: path)
            #expect(throws: SlateError.self) { try Settings.load(from: path) }
            try Data(#"{"word_wrap":false}"#.utf8).write(to: path)
            #expect(try !Settings.load(from: path).wordWrap)
            try Data(#"{"word_wrap":0}"#.utf8).write(to: path)
            #expect(throws: SlateError.self) { try Settings.load(from: path) }
            try Data(#"{"minimum_margin":true}"#.utf8).write(to: path)
            #expect(throws: SlateError.self) { try Settings.load(from: path) }
        }
    }
}
