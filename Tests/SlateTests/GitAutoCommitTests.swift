import Foundation
import Testing
@testable import Slate

struct GitAutoCommitTests {
    private func withRepository(_ test: (GitRepository) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = GitRepository(root: root)
        try repo.prepare()
        try repo.git(["config", "user.name", "Slate Test"])
        try repo.git(["config", "user.email", "slate@example.test"])
        try repo.git(["config", "commit.gpgsign", "false"])
        try test(repo)
    }

    @Test func snapshotsAllEligibleChanges() throws {
        try withRepository { repo in
            try repo.prepare()
            let unusual = repo.root.appendingPathComponent("-a[1]\n.txt")
            try Data("initial".utf8).write(to: unusual)
            try Data("private\n".utf8).write(to: repo.root.appendingPathComponent(".gitignore"))
            try Data("ignored".utf8).write(to: repo.root.appendingPathComponent("private"))
            try repo.snapshot()
            let names = try repo.git(["ls-tree", "-rz", "--name-only", "HEAD"])
            #expect(Set(names.split(separator: 0).map { String(decoding: $0, as: UTF8.self) })
                    == [".gitignore", unusual.lastPathComponent])
            let first = try repo.git(["rev-parse", "HEAD"])
            try repo.snapshot()
            #expect(try repo.git(["rev-parse", "HEAD"]) == first)
            let renamed = repo.root.appendingPathComponent("renamed.txt")
            try FileManager.default.moveItem(at: unusual, to: renamed)
            try repo.snapshot()
            #expect(try repo.git(["status", "--porcelain"]).isEmpty)
            #expect(try repo.git(["rev-parse", "HEAD"]) != first)
        }
    }

    @Test func preservesStagingAndCleansUpRejectedSnapshot() throws {
        try withRepository { repo in
            let note = repo.root.appendingPathComponent("note.md")
            try Data("first".utf8).write(to: note)
            try repo.git(["add", "--", "note.md"])
            #expect(throws: SlateError.self) { try repo.snapshot() }
            #expect(try repo.git(["status", "--porcelain"]) == Data("A  note.md\n".utf8))
            try repo.git(["commit", "-m", "Manual"])
            let changes = repo.root.appendingPathComponent("new.txt")
            try Data("new".utf8).write(to: changes)
            let hooks = repo.root.appendingPathComponent("hooks")
            try FileManager.default.createDirectory(at: hooks, withIntermediateDirectories: false)
            let hook = hooks.appendingPathComponent("pre-commit")
            try Data("#!/bin/sh\nexit 1\n".utf8).write(to: hook)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path)
            try repo.git(["config", "core.hooksPath", hooks.path])
            #expect(throws: SlateError.self) { try repo.snapshot() }
            #expect(try repo.git(["status", "--porcelain", "--", "new.txt"]) == Data("?? new.txt\n".utf8))
            #expect(try Data(contentsOf: changes) == Data("new".utf8))
        }
    }

    @Test func defersDuringGitOperationsAndRejectsNestedFolders() throws {
        try withRepository { repo in
            let nested = repo.root.appendingPathComponent("notes", isDirectory: true)
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
            #expect(throws: SlateError.self) { try GitRepository(root: nested).prepare() }
            #expect(!FileManager.default.fileExists(atPath: nested.appendingPathComponent(".git").path))

            let file = nested.appendingPathComponent("note.md")
            try Data("first".utf8).write(to: file)
            try repo.snapshot()
            let head = try repo.git(["rev-parse", "HEAD"])
            let marker = repo.root.appendingPathComponent(".git/MERGE_HEAD")
            try head.write(to: marker)
            try Data("second".utf8).write(to: file)
            #expect(throws: SlateError.self) { try repo.snapshot() }
            try FileManager.default.removeItem(at: marker)
            try repo.git(["checkout", "--detach"])
            #expect(throws: SlateError.self) { try repo.snapshot() }
            #expect(try repo.git(["rev-parse", "HEAD"]) == head)
        }
    }

    @Test func remembersOptInWithoutOverwritingOtherSettings() throws {
        try withRepository { repo in
            let path = repo.root.appendingPathComponent("settings.json")
            try Data(#"{"git_auto_commit_minutes":2,"custom":"keep"}"#.utf8).write(to: path)
            var settings = try Settings.load(from: path)
            #expect(settings.gitAutoCommitFolders.isEmpty)
            #expect(settings.gitAutoCommitMinutes == 2)
            try settings.setGitAutoCommit(true, for: repo.root)
            #expect(try Settings.load(from: path).gitAutoCommitFolders == [repo.root.path])
            try settings.setGitAutoCommit(false, for: repo.root)
            #expect(try Settings.load(from: path).gitAutoCommitFolders.isEmpty)
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: path)) as? [String: Any]
            #expect(json?["custom"] as? String == "keep")
        }
    }
}
