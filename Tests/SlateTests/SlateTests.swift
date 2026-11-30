import Foundation
import Testing
@testable import Slate

struct SlateTests {
    private func withTemporaryDirectory(_ test: (URL) throws -> Void) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: url) }
        try test(url)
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

    @Test func testMarkdownRendersInactiveLinesAndPreservesActiveSource() {
        let line = "# **bold** and [link](https://example.com)"
        let rendered = Markdown.segments(line, source: false, code: false)
        #expect(rendered.map(\.text).joined() == "bold and link")
        #expect(rendered.contains { $0.style == .strong && $0.text == "bold" })
        #expect(Markdown.segments(line, source: true, code: false).map(\.text).joined() == line)
        #expect(Markdown.fenceParts("~~~swift")?.marker == "~~~")
    }

    @Test func testSettingsCreateDefaultsAndAcceptExistingConfiguration() throws {
        try withTemporaryDirectory { directory in
            let path = directory.appendingPathComponent(".slate.json")
            #expect(try Settings.load(from: path).textWidth == 76)
            try Data(#"{"text_width":88,"minimum_margin":2}"#.utf8).write(to: path)
            let settings = try Settings.load(from: path)
            #expect(settings.textWidth == 88)
            #expect(settings.minimumMargin == 2)
            try Data(#"{"minimum_margin":true}"#.utf8).write(to: path)
            #expect(throws: SlateError.self) { try Settings.load(from: path) }
        }
    }
}
