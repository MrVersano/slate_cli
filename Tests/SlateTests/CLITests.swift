import Foundation
import Testing
@testable import Slate

struct CLITests {
    @Test(arguments: ["--version", "-v"])
    func versionCanBeReadWithoutStartingTheEditor(option: String) {
        #expect(SlateCLI.informationalOutput(for: [option]) == "slate \(SlateCLI.version)")
        #expect(SlateCLI.version.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil)
    }

    @Test func informationalOptionsRespectThePathSeparator() {
        #expect(SlateCLI.informationalOutput(for: ["--", "--version"]) == nil)
        #expect(SlateCLI.informationalOutput(for: ["notes.md"]) == nil)
        #expect(SlateCLI.informationalOutput(for: []) == nil)
        #expect(SlateCLI.informationalOutput(for: ["--help"])?.contains("--version") == true)
    }
}
