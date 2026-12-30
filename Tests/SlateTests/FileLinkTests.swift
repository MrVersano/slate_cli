import AppKit
import Foundation
import Testing
@testable import Slate

struct FileLinkTests {
    @Test func pastesFinderFilesAsLinksInOneUndoableEdit() throws {
        let pasteboard = NSPasteboard(name: .init(UUID().uuidString))
        defer { pasteboard.releaseGlobally() }
        let urls = [URL(fileURLWithPath: "/tmp/My file (📝).pdf"), URL(fileURLWithPath: "/tmp/Folder", isDirectory: true)]
        #expect(pasteboard.writeObjects(urls as [NSURL]))
        // Finder may also supply text; file URLs must take precedence.
        #expect(pasteboard.setString("My file (📝).pdf", forType: .string))
        let value = FileLink.clipboardText(from: pasteboard)
        #expect(value == urls.map { FileLink.markdown(for: $0.path) }.joined(separator: "\n"))
        let doc = try Document(URL(fileURLWithPath: "/unused.md"))
        doc.replace("Replace me")
        doc.move(0)
        doc.move(doc.text.count, selecting: true)
        doc.replace(value)
        #expect(String(doc.text) == value)
        doc.move(2)
        #expect(doc.linkAtCursor()?.isFileURL == true)
        #expect(doc.linkAtCursor()?.path == urls[0].path)
        doc.history(redoing: false)
        #expect(String(doc.text) == "Replace me")
    }

    @Test func pastesLegacyFileListsAndPreservesPlainText() {
        let pasteboard = NSPasteboard(name: .init(UUID().uuidString))
        defer { pasteboard.releaseGlobally() }
        #expect(FileLink.clipboardText(from: pasteboard).isEmpty)
        let paths = ["/tmp/First.pdf", "/tmp/Second.png"]
        #expect(pasteboard.setPropertyList(paths, forType: .init("NSFilenamesPboardType")))
        #expect(FileLink.clipboardText(from: pasteboard) == paths.map { FileLink.markdown(for: $0) }.joined(separator: "\n"))
        pasteboard.clearContents()
        let text = "Ordinary text\n/tmp/a file.txt\nhttps://example.com"
        #expect(pasteboard.setString(text, forType: .string))
        #expect(FileLink.clipboardText(from: pasteboard) == text)
    }

    @Test func completesFilesAndDirectoriesRelativeToNote() throws {
        var root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Projects"), withIntermediateDirectories: true)
        root = root.resolvingSymlinksInPath()
        defer { try? FileManager.default.removeItem(at: root) }
        try Data().write(to: root.appendingPathComponent("Plan (📝).pdf"))
        try Data().write(to: root.appendingPathComponent(".hidden"))
        let doc = try Document(root.appendingPathComponent("note.md"))
        doc.replace("See @./P")
        let link = try #require(FileLink.atCursor(in: doc))
        #expect(link.query == "./P")
        let matches = link.matches(relativeTo: doc.path)
        #expect(matches.map { URL(fileURLWithPath: $0).lastPathComponent } == ["Plan (📝).pdf", "Projects"])
        #expect(matches.allSatisfy { $0.contains(root.lastPathComponent + "/") })
        #expect(matches.last?.hasSuffix("/") == true)
        doc.replace(FileLink.markdown(for: root.path + "/Plan (📝).pdf"), in: link.range)
        doc.move(6)
        #expect(doc.linkAtCursor()?.path == root.path + "/Plan (📝).pdf")
        let parts = Markdown.segments(String(doc.text), source: false, code: false)
        let destination = try #require(parts.first(where: { $0.destination != nil })?.destination)
        #expect(doc.linkURL(for: destination)?.path == root.path + "/Plan (📝).pdf")
    }

    @Test func preservesTextAfterCursorAndSupportsSpaces() throws {
        let doc = try Document(URL(fileURLWithPath: "/unused.md"))
        doc.replace("📝 @/tmp/My Files after")
        doc.move(16)
        let link = try #require(FileLink.atCursor(in: doc))
        #expect(link.query == "/tmp/My Files")
        doc.replace("[file](file:///tmp/file)", in: link.range)
        #expect(String(doc.text) == "📝 [file](file:///tmp/file) after")
    }

    @Test(arguments: ["name@example.com", "\\@/tmp/file", "`@/tmp/file`", "```\n@/tmp/file", "[label](file:///@/tmp/file)"])
    func ignoresOtherUsesOfAt(text: String) throws {
        let doc = try Document(URL(fileURLWithPath: "/unused.md"))
        doc.replace(text)
        #expect(FileLink.atCursor(in: doc) == nil)
    }

    @Test func bareAtBrowsesHomeAndTildeExpands() throws {
        let doc = try Document(URL(fileURLWithPath: "/unused.md"))
        doc.replace("@")
        let bare = try #require(FileLink.atCursor(in: doc))
        doc.replace("~/", in: doc.cursor..<doc.cursor)
        let tilde = try #require(FileLink.atCursor(in: doc))
        #expect(bare.matches(relativeTo: doc.path) == tilde.matches(relativeTo: doc.path))
    }
}
