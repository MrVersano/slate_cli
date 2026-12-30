import Foundation
import Testing
@testable import Slate

struct BacklinkTests {
    @Test func resolvesLinksAndPreservesCharacterOffsets() {
        let text = "📝 Start [[plan]] and [[Projects/Plan]]\nNext [[Plan.md]]"
        let links = Backlink.find(to: "Plan.md", paths: ["Index.md", "Plan.md", "Projects/Plan.md"], contents: ["Index.md": text])
        #expect(links.count == 2)
        #expect(links.last?.line == 2)
        #expect(links.last?.offset == Array(text).lastIndex(of: "P"))
        #expect(links.last?.snippet == text)
        let ambiguous = Backlink.find(to: "Projects/Plan.md", paths: ["Other/Plan.md", "Projects/Plan.md", "Index.md"], contents: ["Index.md": "[[Plan]]"])
        #expect(ambiguous.isEmpty)
        let qualified = Backlink.find(to: "Projects/Plan.md", paths: ["Index.md", "Plan.md", "Projects/Plan.md"], contents: ["Index.md": text])
        #expect(qualified.count == 1)
    }

    @Test func ignoresCodeEscapesAndIncompleteLinks() {
        let text = "`[[Plan]]` \\[[Plan]] [[Plan\n~~~\n[[Plan]]\n~~~\n[[Plan]] [[Plan]]"
        let links = Backlink.find(to: "Plan.md", paths: ["Index.md", "Plan.md"], contents: ["Index.md": text])
        #expect(links.count == 2)
        #expect(links.map(\.line) == [5, 5])
        #expect(links[0].offset != links[1].offset)
    }

    @Test func includesNestedBulletsAndStopsAtSibling() {
        let block = "- Meeting with [[Nir]]\n    - We talked about this and that\n    - And the other thing\n        1. A deeper detail"
        let text = block + "\n- Another meeting\n    - Unrelated detail"
        let links = Backlink.find(to: "Nir.md", paths: ["Meeting.md", "Nir.md"], contents: ["Meeting.md": text])
        #expect(links.first?.snippet == block)
        #expect(links.first?.offset == 17)
        #expect(links.first?.previewLines(width: 80).count == 4)
    }

    @Test func paragraphsAndBlankLinesBetweenChildren() {
        let text = "Before\nA paragraph about [[Plan]].\nAfter\n\nSeparate paragraph"
        let links = Backlink.find(to: "Plan.md", paths: ["Index.md", "Plan.md"], contents: ["Index.md": text])
        #expect(links.first?.snippet == "Before\nA paragraph about [[Plan]].\nAfter")
        let bullets = ["- [[Plan]]", "", "    - Child", "", "- Sibling"]
        #expect(Backlink.block(in: bullets, at: 0) == "- [[Plan]]\n\n    - Child")
    }

    @Test func wrapsTheEntireBlockWithoutTruncation() {
        let block = "- [[Plan]]\n" + (1...30).map { "    - Detail \($0)" }.joined(separator: "\n")
        let links = Backlink.find(to: "Plan.md", paths: ["Index.md", "Plan.md"], contents: ["Index.md": block])
        let lines = links[0].previewLines(width: 10)
        #expect(lines.joined() == block.replacingOccurrences(of: "\n", with: ""))
        #expect(lines.allSatisfy { Terminal.columns($0) <= 10 })
    }

    @Test func recognizesControlBInLegacyAndExtendedProtocols() {
        #expect(Terminal.controls[2] == "backlinks")
        #expect(Terminal.escapeAction("[98;5u") == "backlinks")
        #expect(Terminal.escapeAction("[27;5;98~") == "backlinks")
    }

    @Test func pickerSearchExpansionAndNavigation() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let target = try Document.create(named: "Plan", in: folder)
        let source = try Document.create(named: "Meeting", in: folder)
        try "- First [[Plan]]\n    - Nested milestone\n- Milestone [[Plan]]".write(to: source.path, atomically: true, encoding: .utf8)
        let editor = try Editor(path: folder, settings: Settings())
        editor.openNote(at: target.path)
        editor.document?.replace("Unsaved [[Plan]]")
        editor.openBacklinks()
        #expect(editor.backlinks.count == 3)
        #expect(editor.results.count == 2)
        editor.handlePicker(.text("Milestone [["))
        #expect(editor.results.count == 1)
        editor.handlePicker(.action("enter"))
        #expect(editor.document?.path == source.path)
        #expect(editor.document?.cursor == 54)
        editor.navigateNotes(forward: false)
        #expect(editor.document?.path == target.path)
        #expect(editor.document.map { String($0.text) } == "Unsaved [[Plan]]")
        editor.openBacklinks()
        editor.handlePicker(.action("tab"))
        #expect(editor.results.count == 3)
        try "Removed".write(to: source.path, atomically: true, encoding: .utf8)
        editor.openBacklinks()
        #expect(editor.backlinks.count == 1)
    }
}
