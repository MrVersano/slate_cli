import CoreFoundation
import Darwin
import Foundation

struct Settings {
    enum SwitcherSort: String {
        case modified
        case alphabetical
    }

    var textWidth = 76
    var minimumMargin = 4
    var wordWrap = true
    var switcherSort: SwitcherSort = .modified

    var gitAutoCommitMinutes = 5
    var gitAutoCommitFolders: Set<String> = []
    var settingsPath: URL?

    mutating func setGitAutoCommit(_ enabled: Bool, for folder: URL) throws {
        guard let settingsPath else { return }
        guard var values = try JSONSerialization.jsonObject(with: Data(contentsOf: settingsPath))
            as? [String: Any] else {
            throw SlateError("~/.slate.json must contain a JSON object")
        }
        var folders = Set(values["git_auto_commit_folders"] as? [String] ?? [])
        if enabled { folders.insert(folder.path) } else { folders.remove(folder.path) }
        values["git_auto_commit_folders"] = folders.sorted()
        try JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted, .sortedKeys])
            .write(to: settingsPath, options: .atomic)
        gitAutoCommitFolders = folders
    }

    static func load(from path: URL) throws -> Settings {
        let defaults = Data("""
        {
          "text_width": 76,
          "minimum_margin": 4,
          "word_wrap": true,
          "switcher_sort": "modified",
          "git_auto_commit_minutes": 5
        }

        """.utf8)
        do {
            try defaults.write(to: path, options: .withoutOverwriting)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {}

        return try decode(readObject(Data(contentsOf: path)), from: path)
    }

    static func readObject(_ data: Data) throws -> [String: Any] {
        guard let values = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
            as? [String: Any] else {
            throw SlateError("~/.slate.json must contain a JSON object")
        }
        return values
    }

    static func decode(_ values: [String: Any], from path: URL) throws -> Settings {
        func integer(_ key: String, default defaultValue: Int, range: ClosedRange<Int>) throws -> Int {
            guard let value = values[key] else { return defaultValue }
            if let number = value as? NSNumber,
               CFGetTypeID(number) != CFBooleanGetTypeID(),
               !["f", "d"].contains(String(cString: number.objCType)),
               range.contains(number.intValue) {
                return number.intValue
            }
            throw SlateError("\(key) must be an integer from \(range.lowerBound) to \(range.upperBound)")
        }
        let wordWrap: Bool
        if let value = values["word_wrap"] {
            guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
                throw SlateError("word_wrap must be a boolean")
            }
            wordWrap = number.boolValue
        } else {
            wordWrap = true
        }
        var switcherSort: SwitcherSort = .modified
        if let value = values["switcher_sort"] {
            guard let name = value as? String, let sort = SwitcherSort(rawValue: name) else {
                throw SlateError("switcher_sort must be modified or alphabetical")
            }
            switcherSort = sort
        }
        return try Settings(textWidth: integer("text_width", default: 76, range: 20...240),
                            minimumMargin: integer("minimum_margin", default: 4, range: 0...24),
                            wordWrap: wordWrap, switcherSort: switcherSort,
                            gitAutoCommitMinutes: integer("git_auto_commit_minutes", default: 5, range: 1...Int.max),
                            gitAutoCommitFolders: Set(values["git_auto_commit_folders"] as? [String] ?? []),
                            settingsPath: path)
    }
}


@main
enum SlateCLI {
    static let version = "0.5.0"

    static func informationalOutput(for arguments: [String]) -> String? {
        switch arguments.first {
        case "--version", "-v":
            return "slate \(version)"
        case "--help", "-h":
            return "Usage: slate [path]\n       slate --version\n\nEdit Markdown in your terminal. Path may be a file or folder (default: .)."
        default:
            return nil
        }
    }

    static func main() {
        do {
            var arguments = Array(CommandLine.arguments.dropFirst())
            if let output = informationalOutput(for: arguments) {
                print(output)
                return
            }
            if arguments.first == "--" {
                arguments.removeFirst()
            } else if let argument = arguments.first, argument.hasPrefix("-"), argument != "-" {
                throw SlateError("unknown option \(argument) (see slate --help)")
            }
            guard arguments.count <= 1 else { throw SlateError("expected one path (see slate --help)") }
            guard isatty(STDIN_FILENO) != 0, isatty(STDOUT_FILENO) != 0 else {
                throw SlateError("Slate needs an interactive terminal")
            }
            let home = FileManager.default.homeDirectoryForCurrentUser
            let settings = try Settings.load(from: home.appendingPathComponent(".slate.json"))
            let path = URL(fileURLWithPath: ((arguments.first ?? ".") as NSString).expandingTildeInPath)
                .standardizedFileURL.resolvingSymlinksInPath()
            try Editor(path: path, settings: settings).run()
        } catch {
            fputs("slate: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
