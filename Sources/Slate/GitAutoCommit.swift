import Foundation

struct GitRepository {
    let root: URL

    @discardableResult
    func git(_ arguments: [String], input: Data = Data(), allowed: Set<Int32> = [0]) throws -> Data {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: scratch) }
        let stdin = scratch.appendingPathComponent("input")
        let stdout = scratch.appendingPathComponent("output")
        let stderr = scratch.appendingPathComponent("error")
        try input.write(to: stdin)
        try Data().write(to: stdout)
        try Data().write(to: stderr)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "--literal-pathspecs"] + arguments
        process.currentDirectoryURL = root
        var environment = ProcessInfo.processInfo.environment
        for key in ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR",
                    "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_PREFIX"] {
            environment.removeValue(forKey: key)
        }
        environment["GIT_TERMINAL_PROMPT"] = "0"
        environment["LC_ALL"] = "C"
        process.environment = environment
        process.standardInput = try FileHandle(forReadingFrom: stdin)
        process.standardOutput = try FileHandle(forWritingTo: stdout)
        process.standardError = try FileHandle(forWritingTo: stderr)
        try process.run()
        process.waitUntilExit()
        guard process.terminationReason == .exit, allowed.contains(process.terminationStatus) else {
            let message = String(decoding: try Data(contentsOf: stderr), as: UTF8.self)
                .split(whereSeparator: \.isNewline).first.map(String.init)
            throw SlateError("Git: \(message ?? "command failed (\(process.terminationStatus))")")
        }
        return try Data(contentsOf: stdout)
    }

    private func topLevel() throws -> URL? {
        let output = try git(["rev-parse", "--show-toplevel"], allowed: [0, 128])
        guard !output.isEmpty else { return nil }
        return URL(fileURLWithPath: String(decoding: output.dropLast(), as: UTF8.self))
            .resolvingSymlinksInPath()
    }

    func prepare() throws {
        if let top = try topLevel() {
            guard top.path == root.path else { throw SlateError("Open the Git repository root: \(top.path)") }
        } else {
            let metadata = root.appendingPathComponent(".git")
            let isBare = try git(["rev-parse", "--is-bare-repository"], allowed: [0, 128])
            guard !FileManager.default.fileExists(atPath: metadata.path), isBare != Data("true\n".utf8) else {
                throw SlateError("Git: could not open the existing repository")
            }
            try git(["init"])
            try requireRoot()
        }
    }

    private func requireRoot() throws {
        guard try topLevel()?.path == root.path else {
            throw SlateError("Git: the opened folder is no longer a repository root")
        }
    }

    private struct Change {
        let index: UInt8
        let worktree: UInt8
        let path: Data
        var untracked: Bool { index == 63 }
        var intent: Bool { index == 32 && worktree == 65 }
        var staged: Bool { index != 32 && !untracked }
    }

    private func changes() throws -> [Change] {
        let output = try git(["status", "--porcelain=v1", "-z", "--untracked-files=all", "--no-renames"])
        return output.split(separator: 0).map { entry in
            Change(index: entry[entry.startIndex], worktree: entry[entry.startIndex + 1],
                   path: Data(entry.dropFirst(3)))
        }
    }

    private func pathList(_ paths: [Data]) -> Data {
        var input = Data()
        for path in paths {
            input.append(path)
            input.append(0)
        }
        return input
    }

    func snapshot() throws {
        try requireRoot()
        let branch = try git(["symbolic-ref", "-q", "HEAD"], allowed: [0, 1])
        guard !branch.isEmpty else { throw SlateError("Git auto-commit paused while HEAD is detached") }
        let markers = ["MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-merge",
                       "rebase-apply", "sequencer", "BISECT_START"]
        let gitDir = try git(["rev-parse", "--absolute-git-dir"])
        let metadata = URL(fileURLWithPath: String(decoding: gitDir.dropLast(), as: UTF8.self),
                           isDirectory: true)
        if markers.contains(where: {
            FileManager.default.fileExists(atPath: metadata.appendingPathComponent($0).path)
        }) {
            throw SlateError("Git auto-commit paused while a Git operation is in progress")
        }

        let before = try changes()
        guard !before.isEmpty else { return }
        guard !before.contains(where: { $0.staged || $0.intent }) else {
            throw SlateError("Git auto-commit paused while files are staged")
        }

        let pathOptions = ["--pathspec-from-file=-", "--pathspec-file-nul"]
        let newPaths = before.filter(\.untracked).map(\.path)
        do {
            if !newPaths.isEmpty {
                try git(["add", "--intent-to-add"] + pathOptions, input: pathList(newPaths))
            }
            let current = try changes()
            let owned = Set(newPaths)
            guard !current.contains(where: { $0.staged || ($0.intent && !owned.contains($0.path)) }) else {
                throw SlateError("Git auto-commit paused while files are staged")
            }
            let candidates = Set(before.map(\.path))
            let selected = current.filter { !$0.untracked && candidates.contains($0.path) }.map(\.path)
            guard !selected.isEmpty else { return }
            try git(["commit", "--only", "-m", "Slate: automatic snapshot"] + pathOptions,
                    input: pathList(selected))
        } catch {
            if !newPaths.isEmpty {
                let owned = Set(newPaths)
                let cleanup = try changes().filter { $0.intent && owned.contains($0.path) }.map(\.path)
                if !cleanup.isEmpty {
                    try git(["reset", "-q"] + pathOptions, input: pathList(cleanup))
                }
            }
            throw error
        }
    }


}

final class GitAutoCommit {
    enum Operation { case enable, snapshot }

    private let worker = DispatchQueue(label: "slate.git")
    private let lock = NSLock()
    private var result: (Operation, Result<Void, Error>)?
    private(set) var busy = false

    func start(_ operation: Operation, repository: GitRepository) {
        busy = true
        worker.async {
            let outcome = Result {
                switch operation {
                case .enable: try repository.prepare()
                case .snapshot: try repository.snapshot()
                }
            }
            self.lock.withLock { self.result = (operation, outcome) }
        }
    }

    func poll() -> (Operation, Result<Void, Error>)? {
        lock.withLock {
            guard let result else { return nil }
            self.result = nil
            busy = false
            return result
        }
    }

    func finish() {
        worker.sync {}
    }
}
