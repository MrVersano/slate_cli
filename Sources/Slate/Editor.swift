import AppKit
import Curses
import Foundation

struct DocumentLayout {
    let lines: [[Character]]
    let starts: [Int]

    init(_ text: [Character]) {
        lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(Array.init)
        var offset = 0
        starts = lines.map { line in
            defer { offset += line.count + 1 }
            return offset
        }
    }

    func row(at offset: Int) -> Int {
        starts.lastIndex { $0 <= offset } ?? 0
    }
}

enum Formatting: String, CaseIterable {
    case bold = "Bold", italic = "Italic", code = "Inline code", strike = "Strikethrough"
    case highlight = "Highlight"
    case bullet = "Bullet list", numbered = "Numbered list", heading = "Heading", quote = "Block quote"

    func apply(to doc: Document) {
        let selection = doc.selection
        let markers: (String, String)
        switch self {
        case .bold: markers = ("**", "**")
        case .italic: markers = ("*", "*")
        case .code: markers = ("\u{60}", "\u{60}")
        case .strike: markers = ("~~", "~~")
        case .highlight: markers = ("==", "==")
        case .bullet: markers = ("- ", "")
        case .numbered: markers = ("1. ", "")
        case .heading: markers = ("# ", "")
        case .quote: markers = ("> ", "")
        }
        if markers.1.isEmpty {
            let layout = DocumentLayout(doc.text)
            let first = layout.row(at: selection.lowerBound)
            let last = layout.row(at: max(selection.lowerBound, selection.upperBound - 1))
            let range = layout.starts[first]..<(layout.starts[last] + layout.lines[last].count)
            let formatted = layout.lines[first...last].enumerated().map { index, line in
                let marker = self == .numbered ? "\(index + 1). " : markers.0
                return marker + String(line)
            }
            doc.replace(formatted.joined(separator: "\n"), in: range)
        } else {
            doc.replace(markers.0 + String(doc.text[selection]) + markers.1)
        }
        if selection.isEmpty { doc.move(selection.lowerBound + markers.0.count) }
    }
}

final class Editor {
    private enum Picker: String {
        case open = "Open Markdown"
        case commands = "Command palette"
        case backlinks = "Backlinks"
        case new = "New note"
        case rename = "Rename file"
        case delete = "Delete file"

        var acceptsName: Bool { self == .new || self == .rename }
    }

    private var settings: Settings
    private var settingsForm: SettingsForm?
    private static let editSettings = "Edit settings"
    private static let toggleWordWrap = "Toggle word wrap"
    private static let goBack = "Go back to previous note"
    private static let goForward = "Go forward to next note"
    private let root: URL
    private let folderLaunch: Bool
    private let git = GitAutoCommit()
    private var gitDeadline: TimeInterval?
    private var lastGitError: String?
    private var gitCommand: String {
        gitDeadline == nil ? "Enable automatic Git commits" : "Disable automatic Git commits"
    }
    private var gitInterval: TimeInterval { Double(settings.gitAutoCommitMinutes) * 60 }
    private(set) var document: Document?
    private var backHistory: [URL] = []
    private var forwardHistory: [URL] = []
    private var picker: Picker?
    private var deletionTarget: Document?
    private var deletionSearch: (query: String, choice: Int)?
    private var searchPanel: SearchPanel?
    private var wikiCompletion: WikiCompletion?
    private var fileCompletion: WikiCompletion?
    private let imageCache = InlineImageCache()
    private var renderImages = false
    private var query = ""
    private var choice = 0
    private var files: [String] = []
    private var previews: [String: String] = [:]
    private(set) var backlinks: [Backlink] = []
    private var expandedBacklinks: Set<String> = []
    private var backlinkScroll = 0
    private var diskBacklinks: [Backlink] = []
    private var backlinkPaths: [String] = []
    private var backlinkDocument: URL?
    private var backlinkRevision: Int?
    private var contentSearch = SwitcherContentSearch()
    private var contentQuery: String?
    private var contentPreviews: [String: String] = [:]
    private var matchingPreviews: [String: String] = [:]
    private(set) var results: [String] = []
    private var status = ""
    private var goalColumn: Int?
    private var pendingScroll = 0
    private var mouseOffset: Int?
    private var mouseMoved = false
    private var pressedLink: URL?
    private var visibleRows: [Int: (line: DisplayLine, layoutStart: Int, left: Int, scroll: Int)] = [:]
    private static let wheelLines = 3
    private let codeHighlighter = CodeHighlighter()
    private weak var highlightedDocument: Document?
    private var highlightedRevision: Int?
    private var codeBlocks: CodeBlocks?
    private var visibleLinks: [Int: [(columns: Range<Int>, destination: String)]] = [:]

    init(path: URL, settings: Settings) throws {
        self.settings = settings
        var directory: ObjCBool = false
        FileManager.default.fileExists(atPath: path.path, isDirectory: &directory)
        folderLaunch = directory.boolValue
        root = directory.boolValue ? path : path.deletingLastPathComponent()
        if directory.boolValue {
            open(.open)
        } else {
            document = try Document(path)
        }
    }

    func run() throws {
        defer { git.finish() }
        let terminal = try Terminal()
        if folderLaunch, settings.gitAutoCommitFolders.contains(root.path) {
            gitDeadline = ProcessInfo.processInfo.systemUptime + gitInterval
        }
        draw(terminal)
        while true {
            let key = terminal.read()
            if let key {
                if settingsForm != nil {
                    handleSettings(key)
                } else if case .action("quit") = key {
                    if flush() { return }
                } else {
                    handle(key, terminal: terminal)
                }
            }
            let now = ProcessInfo.processInfo.systemUptime
            let saveDue = document?.deadline.map { $0 <= now } ?? false
            let gitNeedsRedraw = updateGit(now: now)
            let searchNeedsRedraw = pollSwitcherSearch()
            if saveDue, let deadline = document?.deadline, deadline <= now {
                _ = flush(retry: true)
            }
            if key == nil, !saveDue, !gitNeedsRedraw, !searchNeedsRedraw { continue }
            draw(terminal)
        }
    }

    @discardableResult
    private func updateGit(now: TimeInterval) -> Bool {
        if let (operation, result) = git.poll() {
            do {
                try result.get()
                if operation == .enable {
                    try settings.setGitAutoCommit(true, for: root)
                    gitDeadline = now + gitInterval
                    status = "Automatic Git commits enabled"
                    if picker == .commands { updateResults() }
                }
                if let lastGitError, status == lastGitError { status = "" }
                lastGitError = nil
            } catch {
                let message = Self.clean(error.localizedDescription)
                if lastGitError != message { status = message }
                lastGitError = message
            }
            return true
        }
        guard let gitDeadline, now >= gitDeadline, !git.busy else { return false }
        self.gitDeadline = now + gitInterval
        if document?.deadline != nil, !flush(retry: true) { return true }
        git.start(.snapshot, repository: GitRepository(root: root))
        return false
    }

    private func toggleGit() {
        if gitDeadline != nil {
            do {
                try settings.setGitAutoCommit(false, for: root)
                gitDeadline = nil
                lastGitError = nil
                status = "Automatic Git commits disabled"
            } catch {
                status = error.localizedDescription
            }
        } else if !git.busy {
            git.start(.enable, repository: GitRepository(root: root))
        }
    }

    private func flush(retry: Bool = false) -> Bool {
        do {
            try document?.save()
            status = ""
            return true
        } catch {
            status = error.localizedDescription
            if retry { document?.scheduleSave(after: 3) }
            return false
        }
    }

    private func open(_ picker: Picker) {
        searchPanel = nil
        self.picker = picker
        deletionTarget = picker == .delete ? document : nil
        deletionSearch = nil
        query = ""
        status = ""
        if picker == .open {
            previews.removeAll()
            contentSearch.start("", files: [], root: root)
            contentSearch = SwitcherContentSearch()
            contentQuery = nil
            contentPreviews.removeAll()
            files = notePaths()
        }
        if picker == .backlinks {
            refreshBacklinks()
            expandedBacklinks.removeAll()
            backlinkScroll = 0
        }
        updateResults()
    }

    func openBacklinks() {
        guard folderLaunch, document != nil else { return }
        open(.backlinks)
    }

    private func refreshBacklinks() {
        backlinkPaths = notePaths()
        let contents = Dictionary(uniqueKeysWithValues: backlinkPaths.compactMap { path in
            (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)).map { (path, $0) }
        })
        if let document {
            let path = relativePath(document.path)
            if !backlinkPaths.contains(path) { backlinkPaths.append(path) }
            diskBacklinks = Backlink.find(to: path, paths: backlinkPaths, contents: contents.filter { $0.key != path })
        }
        updateBacklinks()
    }

    private func updateBacklinks() {
        guard let document else { return }
        let path = relativePath(document.path)
        if !backlinkPaths.contains(path) { backlinkPaths.append(path) }
        backlinks = diskBacklinks + Backlink.find(to: path, paths: backlinkPaths, contents: [path: String(document.text)])
        backlinks.sort { ($0.path, $0.offset) < ($1.path, $1.offset) }
        backlinkDocument = document.path
        backlinkRevision = document.textRevision
    }

    private func notePaths() -> [String] {
        let manager = FileManager.default
        let walker = manager.enumerator(atPath: root.path)
        var entries: [(path: String, folded: String, modified: Date)] = []
        while let relative = walker?.nextObject() as? String {
            let url = root.appendingPathComponent(relative)
            if url.lastPathComponent.hasPrefix(".") {
                walker?.skipDescendants()
            } else if Self.noteExtensions.contains(url.pathExtension.lowercased()) {
                var directory: ObjCBool = false
                if manager.fileExists(atPath: url.path, isDirectory: &directory), !directory.boolValue {
                    let modified: Date
                    if settings.switcherSort == .modified {
                        modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                            .contentModificationDate ?? .distantPast
                    } else {
                        modified = .distantPast
                    }
                    entries.append((relative, SwitcherSearch.fold(relative), modified))
                }
            }
        }
        return entries.sorted {
            if $0.modified != $1.modified { return $0.modified > $1.modified }
            return ($0.folded, $0.path) < ($1.folded, $1.path)
        }.map(\.path)
    }

    static let noteExtensions: Set<String> = ["md", "markdown", "mdown"]

    static func noteDisplayPath(_ path: String) -> String {
        let fileExtension = (path as NSString).pathExtension
        guard noteExtensions.contains(fileExtension.lowercased()) else { return path }
        return String(path.dropLast(fileExtension.count + 1))
    }

    private func relativePath(_ url: URL) -> String {
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return url.path.hasPrefix(prefix) ? String(url.path.dropFirst(prefix.count)) : url.lastPathComponent
    }

    @discardableResult
    func pollSwitcherSearch() -> Bool {
        guard picker == .open, let previews = contentSearch.poll() else { return false }
        contentPreviews = previews
        let selected = results.indices.contains(choice) ? results[choice] : nil
        updateResults()
        if let selected, let index = results.firstIndex(of: selected) { choice = index }
        return true
    }

    private func updateResults() {
        matchingPreviews.removeAll(keepingCapacity: true)
        if picker == .open, contentQuery != query {
            contentQuery = query
            contentPreviews.removeAll()
            contentSearch.start(query, files: files, root: root)
        }
        if picker?.acceptsName == true || picker == .delete {
            results = []
            choice = 0
            return
        }
        if picker == .open, query.isEmpty {
            results = files
            choice = 0
            return
        }
        if picker == .backlinks {
            let search = SwitcherSearch(query)
            var seen: Set<String> = []
            results = backlinks.indices.filter { index in
                let link = backlinks[index]
                let matches = search.fuzzyScore(in: SwitcherSearch.fold(link.path)) != nil ||
                    (!query.isEmpty && link.snippet.range(of: query, options: .caseInsensitive) != nil)
                guard matches else { return false }
                return expandedBacklinks.contains(link.path) || seen.insert(link.path).inserted
            }.map(String.init)
            choice = 0
            return
        }
        let search = SwitcherSearch(query)
        var commands: [String] = []
        if document != nil {
            commands = Formatting.allCases.map(\.rawValue) +
                [Picker.rename.rawValue, Picker.delete.rawValue, "Find", "Find and replace",
                 Self.toggleWordWrap, Self.goBack, Self.goForward]
        }
        if folderLaunch, document != nil { commands.append(Picker.backlinks.rawValue) }
        if settings.settingsPath != nil { commands.append(Self.editSettings) }
        if folderLaunch { commands.append(gitCommand) }
        let labels = picker == .open ? files : commands
        results = labels.compactMap { label -> ((Int, Int, Int, Int, String), String)? in
            let folded = SwitcherSearch.fold(label)
            var score = search.fuzzyScore(in: folded)
            let titleMatch = score != nil
            if picker == .open, !query.isEmpty {
                if let preview = contentPreviews[label] {
                    matchingPreviews[label] = preview
                    if score == nil { score = (0, query.count - 1) }
                }
            }
            guard let score else { return nil }
            return ((titleMatch ? 0 : 1, score.kind, score.span, label.count, folded), label)
        }.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 }.map(\.1)
        choice = 0
    }

    private func handle(_ key: Key, terminal: Terminal) {
        if picker == nil, searchPanel == nil, let document, (handleFileCompletion(key, doc: document) || handleWikiCompletion(key, doc: document)) { return }
        switch key {
        case .mouse(let phase, let row, let column):
            guard picker == nil, searchPanel == nil, let document else { return }
            handleMouse(phase, row: row, column: column, doc: document)
        case .scroll(let delta):
            guard picker == nil, searchPanel == nil, document != nil else { return }
            pendingScroll += delta * Self.wheelLines
        case .action("backlinks"): openBacklinks()
        case .action("open"): open(.open)
        case .action("note-back"): navigateNotes(forward: false)
        case .action("note-forward"): navigateNotes(forward: true)
        case .action("new"):
            if picker == .open, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                createNote()
            } else if picker != .new {
                open(.new)
            }
        case .action("palette"): if document != nil || folderLaunch { open(.commands) }
        case .action("find"): openSearch(replacing: false)
        case .action("replace"): openSearch(replacing: true)
        default:
            if let panel = searchPanel, let document {
                handleSearch(key, panel: panel, doc: document)
            } else if picker != nil {
                handlePicker(key)
            } else if let document {
                edit(key, doc: document, page: max(1, terminal.height - 5), width: bodyWidth(in: terminal))
                switch key {
                case .text, .action("backspace"), .action("delete"):
                    updateFileCompletion(in: document)
                default: break
                }
                if folderLaunch {
                    switch key {
                    case .text, .action("backspace"), .action("delete"):
                        updateWikiCompletion(in: document)
                    default: break
                    }
                }
            }
        }
    }

    private func handleMouse(_ phase: MousePhase, row: Int, column: Int, doc: Document) {
        switch phase {
        case .press:
            pressedLink = visibleLinks[row]?.first(where: { $0.columns.contains(column) })
                .flatMap { doc.linkURL(for: $0.destination) }
            mouseOffset = offset(atRow: row, column: column)
            mouseMoved = false
            guard let offset = mouseOffset else { return }
            goalColumn = nil
            doc.move(offset)
        case .drag:
            guard let start = mouseOffset, let offset = offset(atRow: row, column: column) else { return }
            if offset != start { mouseMoved = true }
            goalColumn = nil
            doc.move(offset, selecting: true)
        case .release:
            defer { mouseOffset = nil; pressedLink = nil }
            if mouseOffset != nil, !mouseMoved, let url = pressedLink { openLink(url) }
        }
    }

    private func offset(atRow row: Int, column: Int) -> Int? {
        guard let hit = visibleRows[row] else { return nil }
        let visual = hit.line.visual
        return hit.layoutStart + visual.offset(at: column - hit.left + hit.scroll, includingEnd: hit.line.lastPart)
    }

    private func updateFileCompletion(in doc: Document) {
        guard let link = FileLink.atCursor(in: doc) else {
            fileCompletion = nil
            return
        }
        fileCompletion = WikiCompletion(targets: [], matches: link.matches(relativeTo: doc.path))
    }

    private func handleFileCompletion(_ key: Key, doc: Document) -> Bool {
        guard var completion = fileCompletion else { return false }
        switch key {
        case .action("up"), .action("down"):
            guard !completion.matches.isEmpty else { fileCompletion = nil; return false }
            let step = if case .action("up") = key { -1 } else { 1 }
            completion.choice = max(0, min(completion.matches.count - 1, completion.choice + step))
            fileCompletion = completion
            return true
        case .action("enter"), .action("tab"):
            fileCompletion = nil
            guard completion.matches.indices.contains(completion.choice),
                  let link = FileLink.atCursor(in: doc) else { return false }
            let path = completion.matches[completion.choice]
            doc.replace(path.hasSuffix("/") ? "@" + path : FileLink.markdown(for: path), in: link.range)
            if path.hasSuffix("/") { updateFileCompletion(in: doc) }
            goalColumn = nil
            return true
        case .action("escape"):
            fileCompletion = nil
            return true
        case .text, .action("backspace"), .action("delete"):
            return false
        default:
            fileCompletion = nil
            return false
        }
    }

    private func handleWikiCompletion(_ key: Key, doc: Document) -> Bool {
        guard var completion = wikiCompletion else { return false }
        switch key {
        case .action("up"), .action("down"):
            guard !completion.matches.isEmpty else {
                wikiCompletion = nil
                return false
            }
            let step = if case .action("up") = key { -1 } else { 1 }
            completion.choice = max(0, min(completion.matches.count - 1, completion.choice + step))
            wikiCompletion = completion
            return true
        case .action("enter"), .action("tab"):
            wikiCompletion = nil
            guard completion.matches.indices.contains(completion.choice),
                  let link = WikiLink.atCursor(in: doc) else { return false }
            doc.replace("[[\(completion.matches[completion.choice])]]", in: link.range)
            goalColumn = nil
            return true
        case .action("escape"):
            wikiCompletion = nil
            return true
        case .text, .action("backspace"), .action("delete"):
            return false
        default:
            wikiCompletion = nil
            return false
        }
    }

    private func updateWikiCompletion(in doc: Document) {
        guard let link = WikiLink.atCursor(in: doc), !link.closed else {
            wikiCompletion = nil
            return
        }
        let targets = wikiCompletion?.targets ?? WikiLink.targets(for: notePaths())
        wikiCompletion = WikiCompletion(targets: targets, matches: WikiLink.matches(link.target, in: targets))
    }

    func followWikiLink(in doc: Document) -> Bool {
        guard folderLaunch, let link = WikiLink.atCursor(in: doc), link.closed else { return false }
        do {
            let paths = notePaths()
            if let target = try link.resolve(in: paths) {
                let path = root.appendingPathComponent(target)
                try validateWikiPath(path)
                if path != doc.path { openNote(at: path) }
            } else {
                let relative = root.appendingPathComponent(link.target)
                let directory = relative.deletingLastPathComponent()
                let components = link.target.split(separator: "/", omittingEmptySubsequences: false)
                guard components.allSatisfy({ !$0.isEmpty && !$0.hasPrefix(".") }) else {
                    throw SlateError("Enter a note name inside the opened folder")
                }
                try validateWikiPath(directory)
                guard flush() else { return true }
                let suffix = relative.pathExtension
                let fileExtension = Self.noteExtensions.contains(suffix.lowercased()) ? suffix : "md"
                recordVisit(to: try Document.create(named: relative.lastPathComponent, in: directory,
                                                    fileExtension: fileExtension))
            }
        } catch {
            status = error.localizedDescription
        }
        return true
    }

    private func validateWikiPath(_ path: URL) throws {
        let rootPath = root.resolvingSymlinksInPath().path
        let resolved = path.resolvingSymlinksInPath().path
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard resolved == rootPath || resolved.hasPrefix(prefix) else {
            throw SlateError("Wikilink points outside the opened folder")
        }
    }

    private func openSearch(replacing: Bool) {
        guard let document else { return }
        picker = nil
        status = ""
        goalColumn = nil
        var panel = searchPanel ?? SearchPanel(replacing: replacing, origin: document.selection.lowerBound)
        panel.replacing = replacing
        panel.editingReplacement = false
        searchPanel = panel
    }

    private func handleSearch(_ key: Key, panel: SearchPanel, doc: Document) {
        var panel = panel
        switch key {
        case .action("escape"):
            searchPanel = nil
            return
        case .action("tab") where panel.replacing:
            panel.editingReplacement.toggle()
        case .action("search-regex"):
            panel.regex.toggle()
            panel.refresh(in: doc, from: panel.origin)
        case .action("up"): panel.step(by: -1, in: doc)
        case .action("down"): panel.step(by: 1, in: doc)
        case .action("enter") where panel.editingReplacement:
            if let search = panel.search, let selected = panel.selected {
                let match = search.matches[selected]
                doc.replace(search.replacement(for: match, with: panel.replacement), in: match.range)
                panel.refresh(in: doc, from: doc.cursor, strictlyAfter: match.range.isEmpty)
            }
        case .action("enter"):
            guard panel.selected != nil else { return }
            doc.move(doc.cursor)
            searchPanel = nil
            return
        case .action("replace-all") where panel.replacing:
            if let search = panel.search, !search.matches.isEmpty {
                doc.replace(search.replacingAll(in: doc.text, with: panel.replacement), in: 0..<doc.text.count)
                panel.refresh(in: doc, from: panel.origin)
                panel.message = "Replaced \(search.matches.count) matches"
            }
        default:
            let field = panel.editingReplacement ? \SearchPanel.replacement : \SearchPanel.query
            switch key {
            case .text(let value): panel[keyPath: field] += Self.clean(value).prefix { $0 != "\n" && $0 != "\t" }
            case .action("paste"):
                let value = Self.clean(NSPasteboard.general.string(forType: .string) ?? "")
                panel[keyPath: field] += value.prefix { $0 != "\n" && $0 != "\t" }
            case .action("backspace"):
                if !panel[keyPath: field].isEmpty { panel[keyPath: field].removeLast() }
            case .action("delete-line"): panel[keyPath: field] = ""
            default: return
            }
            if !panel.editingReplacement { panel.refresh(in: doc, from: panel.origin) }
        }
        searchPanel = panel
    }

    func handlePicker(_ key: Key) {
        guard let picker else { return }
        if picker == .delete {
            handleDeleteConfirmation(key)
            return
        }
        if picker == .backlinks {
            switch key {
            case .action("page-up"): backlinkScroll = max(0, backlinkScroll - 5); return
            case .action("page-down"): backlinkScroll += 5; return
            default: backlinkScroll = 0
            }
        }
        switch key {
        case .action("escape"):
            if document != nil {
                self.picker = nil
                status = ""
            } else if picker == .new || picker == .commands {
                open(.open)
            }
        case .text(let value):
            query += Self.clean(value).prefix { $0 != "\n" && $0 != "\t" }
            if picker.acceptsName { status = "" }
            updateResults()
        case .action("backspace"):
            if !query.isEmpty { query.removeLast() }
            if picker.acceptsName { status = "" }
            updateResults()
        case .action("delete-note") where picker == .open:
            guard results.indices.contains(choice) else { return }
            do {
                let path = root.appendingPathComponent(results[choice]).resolvingSymlinksInPath()
                let target = try document.flatMap { $0.path == path ? $0 : nil } ?? Document(path)
                let search = (query: query, choice: choice)
                open(.delete)
                deletionTarget = target
                deletionSearch = search
            } catch {
                status = error.localizedDescription
            }
        case .action("tab") where picker == .backlinks:
            guard results.indices.contains(choice), let index = Int(results[choice]) else { return }
            let path = backlinks[index].path
            let selected = results[choice]
            if !expandedBacklinks.insert(path).inserted { expandedBacklinks.remove(path) }
            updateResults()
            choice = results.firstIndex(of: selected) ?? 0
        case .action("up"):
            choice = max(0, choice - 1)
        case .action("down"):
            if !results.isEmpty { choice = min(results.count - 1, choice + 1) }
        case .action("enter"):
            if picker == .new {
                createNote()
                return
            }
            if picker == .rename {
                do {
                    if let document {
                        let oldPath = document.path
                        try document.rename(to: query)
                        backHistory = backHistory.map { $0 == oldPath ? document.path : $0 }
                        forwardHistory = forwardHistory.map { $0 == oldPath ? document.path : $0 }
                    }
                    self.picker = nil
                    status = ""
                } catch {
                    status = error.localizedDescription
                }
                return
            }
            guard results.indices.contains(choice) else { return }
            let label = results[choice]
            if picker == .backlinks, let index = Int(label) {
                let link = backlinks[index]
                let path = root.appendingPathComponent(link.path).resolvingSymlinksInPath()
                if document?.path != path { openNote(at: path) }
                guard document?.path == path else { return }
                document?.move(link.offset)
                self.picker = nil
                return
            }
            if picker == .open {
                openNote(at: root.appendingPathComponent(label))
                return
            } else if label == Picker.backlinks.rawValue {
                openBacklinks()
                return
            } else if label == Self.editSettings {
                if let path = settings.settingsPath {
                    do {
                        settingsForm = try SettingsForm(path: path)
                    } catch {
                        status = error.localizedDescription
                        return
                    }
                }
            } else if label == "Find" || label == "Find and replace" {
                openSearch(replacing: label == "Find and replace")
                return
            } else if label == Self.goBack || label == Self.goForward {
                navigateNotes(forward: label == Self.goForward)
                return
            } else if folderLaunch, label == gitCommand {
                toggleGit()
                if document == nil {
                    let message = status
                    open(.open)
                    status = message
                    return
                }
            } else if label == Self.toggleWordWrap {
                settings.wordWrap.toggle()
                document?.topPart = 0
                document?.left = 0
                goalColumn = nil
                status = settings.wordWrap ? "Word wrap on" : "Word wrap off"
            } else if label == Picker.rename.rawValue {
                open(.rename)
                return
            } else if label == Picker.delete.rawValue {
                open(.delete)
                return
            } else if let document {
                Formatting(rawValue: label)?.apply(to: document)
                goalColumn = nil
            }
            self.picker = nil
        default:
            break
        }
    }

    private func handleSettings(_ key: Key) {
        guard var form = settingsForm else { return }
        switch key {
        case .action("escape"):
            closeSettings()
            return
        case .action("enter") where form.saveSelected:
            do {
                let previous = settings
                settings = try form.save(applyingTo: previous)
                if previous.gitAutoCommitMinutes != settings.gitAutoCommitMinutes, gitDeadline != nil {
                    gitDeadline = ProcessInfo.processInfo.systemUptime + gitInterval
                }
                if previous.textWidth != settings.textWidth || previous.minimumMargin != settings.minimumMargin
                    || previous.wordWrap != settings.wordWrap {
                    document?.topPart = 0
                    document?.left = 0
                    goalColumn = nil
                }
                closeSettings()
                status = "Settings saved"
                return
            } catch {
                form.message = Self.clean(error.localizedDescription)
            }
        case .action("quit"):
            form.message = "Save or press Esc to close settings before quitting."
        default:
            form.handle(key)
        }
        settingsForm = form
    }

    private func closeSettings() {
        settingsForm = nil
        if document == nil { open(.open) }
    }

    private func restoreDeletionSearch(_ search: (query: String, choice: Int)) {
        open(.open)
        query = search.query
        updateResults()
        choice = min(search.choice, max(0, results.count - 1))
    }

    private func handleDeleteConfirmation(_ key: Key) {
        switch key {
        case .action("escape"):
            if let search = deletionSearch {
                restoreDeletionSearch(search)
            } else {
                picker = nil
                deletionTarget = nil
                status = ""
            }
        case .action("enter"):
            guard let target = deletionTarget else { return }
            do {
                try target.moveToTrash()
                backHistory.removeAll { $0 == target.path }
                forwardHistory.removeAll { $0 == target.path }
                if document === target {
                    document = nil
                    goalColumn = nil
                }
                if let search = deletionSearch {
                    restoreDeletionSearch(search)
                } else {
                    open(.open)
                }
            } catch {
                status = error.localizedDescription
            }
        default:
            break
        }
    }

    private func createNote() {
        guard flush() else { return }
        do {
            recordVisit(to: try Document.create(named: query, in: root))
        } catch {
            status = error.localizedDescription
        }
    }

    func openNote(at path: URL) {
        guard flush() else { return }
        do {
            recordVisit(to: try Document(path))
        } catch {
            status = error.localizedDescription
        }
    }

    private func recordVisit(to note: Document) {
        if document?.path != note.path {
            if let document { backHistory.append(document.path) }
            forwardHistory.removeAll()
        }
        showNote(note)
    }

    func navigateNotes(forward: Bool) {
        let history = forward ? \Editor.forwardHistory : \Editor.backHistory
        let opposite = forward ? \Editor.backHistory : \Editor.forwardHistory
        let current = document?.path
        guard let index = self[keyPath: history].lastIndex(where: { $0 != current }) else {
            status = forward ? "No next note" : "No previous note"
            return
        }
        guard flush() else { return }
        do {
            let note = try Document(self[keyPath: history][index])
            self[keyPath: history].removeSubrange(index...)
            if let current { self[keyPath: opposite].append(current) }
            showNote(note)
        } catch {
            status = error.localizedDescription
        }
    }

    private func showNote(_ note: Document) {
        wikiCompletion = nil
        fileCompletion = nil
        document = note
        goalColumn = nil
        picker = nil
        searchPanel = nil
    }

    static func clean(_ value: String) -> String {
        let lines = value.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        return String(lines.unicodeScalars.filter {
            $0 == "\n" || $0 == "\t" || $0.properties.generalCategory != .control
        })
    }

    private func openLink(_ url: URL) {
        status = NSWorkspace.shared.open(url) ? "" : "Could not open link"
    }

    private func edit(_ key: Key, doc: Document, page: Int, width: Int) {
        switch key {
        case .mouse, .scroll:
            break
        case .text(let value):
            goalColumn = nil
            let value = Self.clean(value)
            if !value.isEmpty { doc.typeText(value) }
        case .action(let name):
            let selecting = name.hasPrefix("select-") && name != "select-all"
            let action = selecting ? String(name.dropFirst(7)) : name
            let selection = doc.selection
            if !["up", "down", "page-up", "page-down"].contains(action) { goalColumn = nil }
            switch action {
            case "select-all":
                doc.move(0)
                doc.move(doc.text.count, selecting: true)
            case "left", "right":
                let step = action == "left" ? -1 : 1
                let edge = step < 0 ? selection.lowerBound : selection.upperBound
                doc.move(selecting || selection.isEmpty ? doc.cursor + step : edge, selecting: selecting)
            case "home", "end", "up", "down", "page-up", "page-down":
                navigate(action, doc: doc, selecting: selecting, page: page, width: width)
            case "word-left", "word-right":
                doc.moveByWord(forward: action == "word-right", selecting: selecting)
            case "document-start", "document-end":
                doc.move(action == "document-start" ? 0 : doc.text.count, selecting: selecting)
            case "move-line-up", "move-line-down":
                doc.moveLines(up: action == "move-line-up")
            case "delete-word-backward": doc.deleteWordBackward()
            case "delete-line": doc.deleteLine()
            case "enter": doc.insertNewline()
            case "open-link":
                if followWikiLink(in: doc) { return }
                guard let url = doc.linkAtCursor() else {
                    status = "No link at cursor"
                    return
                }
                openLink(url)
            case "tab": doc.indentLine()
            case "unindent": doc.unindentLine()
            case "backspace", "delete":
                let start = selection.lowerBound
                let end = selection.upperBound
                if !selection.isEmpty {
                    doc.replace("")
                } else if action == "backspace", start > 0 {
                    doc.replace("", in: (start - 1)..<start)
                } else if action == "delete", end < doc.text.count {
                    doc.replace("", in: end..<(end + 1))
                }
            case "undo", "redo":
                doc.history(redoing: action == "redo")
            case "copy", "copy-code-or-selection", "cut":
                guard let value = doc.clipboardText(copyCodeBlock: action == "copy-code-or-selection")
                else { return }
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                guard pasteboard.setString(value, forType: .string) else {
                    status = "System clipboard unavailable"
                    return
                }
                status = ""
                if action == "cut" { doc.replace("") }
            case "paste":
                let value = Self.clean(FileLink.clipboardText(from: .general))
                if !value.isEmpty { doc.replace(value) }
            default:
                break
            }
        }
    }

    private func navigate(_ action: String, doc: Document, selecting: Bool, page: Int, width: Int) {
        let layout = DocumentLayout(doc.text)
        let row = layout.row(at: doc.cursor)
        let start = layout.starts[row]
        if action == "home" || action == "end" {
            doc.move(start + (action == "home" ? 0 : layout.lines[row].count), selecting: selecting)
            return
        }
        let step = (action.hasPrefix("page-") ? page : 1) * (action.hasSuffix("up") ? -1 : 1)
        if settings.wordWrap {
            let display = displayLines(layout, doc: doc, width: width, from: max(0, row - abs(step)), through: row + abs(step)).filter { $0.image == nil }
            let active = display.lastIndex { $0.line == row && $0.start <= doc.cursor }!
            let goal = goalColumn ?? min(width - 1, display[active].visual.column(at: doc.cursor - start))
            goalColumn = goal
            let target = active + step
            guard display.indices.contains(target) else {
                doc.move(target < 0 ? 0 : doc.text.count, selecting: selecting)
                return
            }
            let line = display[target]
            var visual = line.visual
            var includingEnd = line.lastPart
            if !line.source {
                // Moving onto a rendered line makes its Markdown source visible.
                let rows = VisualLine.rows(for: [Markdown.Segment(String(layout.lines[line.line]), .text)], width: width,
                                           continuationIndent: line.continuationIndent, showEnd: true)
                let part = min(line.part, rows.count - 1)
                visual = rows[part]
                includingEnd = part == rows.count - 1
            }
            let offset = visual.offset(at: goal, includingEnd: includingEnd)
            doc.move(layout.starts[line.line] + offset, selecting: selecting)
            return
        }
        let goal = goalColumn ?? Terminal.columns(doc.text[start..<doc.cursor])
        goalColumn = goal
        let target = row + step
        guard layout.lines.indices.contains(target) else {
            doc.move(target < 0 ? 0 : doc.text.count, selecting: selecting)
            return
        }
        var offset = layout.starts[target]
        var column = 0
        for character in layout.lines[target] {
            let width = Terminal.glyph(character, at: column).1
            if column + width > goal { break }
            column += width
            offset += 1
        }
        doc.move(offset, selecting: selecting)
    }

    private func bodyWidth(in terminal: Terminal) -> Int {
        let margin = min(settings.minimumMargin, max(0, (terminal.width - 12) / 2))
        return max(1, min(settings.textWidth, terminal.width - 2 * margin))
    }

    private func draw(_ terminal: Terminal) {
        terminal.clear()
        if let settingsForm {
            settingsForm.draw(terminal)
            terminal.present(cursor: nil)
            return
        }
        renderImages = terminal.supportsImages
        visibleLinks.removeAll(keepingCapacity: true)
        visibleRows.removeAll(keepingCapacity: true)
        let body = bodyWidth(in: terminal)
        let left = (terminal.width - body) / 2
        var cursor: (Int, Int)?
        if let doc = document {
            if folderLaunch {
                if backlinkDocument != doc.path { refreshBacklinks() }
                else if backlinkRevision != doc.textRevision { updateBacklinks() }
            }
            let backlinkCount = Set(backlinks.map(\.path)).count
            let indicator = folderLaunch && backlinkCount > 0 ? "  ↩ \(backlinkCount)" : ""
            let title = Self.noteDisplayPath(relativePath(doc.path)) + (doc.deadline == nil ? "" : "  •") + indicator
            terminal.put(0, left, title, limit: body, style: slate_bold())
            cursor = drawDocument(doc, terminal: terminal, left: left, width: body, height: max(1, terminal.height - (searchPanel == nil ? 4 : 7)))
        }
        let footer = status.isEmpty ? "Ctrl+F Find   Ctrl+O Open   Ctrl+P Commands   Ctrl+Q Quit" : status
        if searchPanel == nil {
            if picker == .open {
                terminal.put(terminal.height - 2, left, "Ctrl+N Create note   Ctrl+D Delete",
                             limit: body, style: slate_dim())
            }
            terminal.put(terminal.height - 1, left, footer, limit: body, style: slate_dim())
        }
        if let picker { cursor = drawPicker(picker, terminal: terminal) }
        if let searchPanel { cursor = drawSearch(searchPanel, terminal: terminal) }
        if let fileCompletion, !fileCompletion.matches.isEmpty, let cursor {
            drawWikiCompletion(fileCompletion, terminal: terminal, cursor: cursor)
        }
        if let wikiCompletion, !wikiCompletion.matches.isEmpty, let cursor {
            drawWikiCompletion(wikiCompletion, terminal: terminal, cursor: cursor)
        }
        if picker != nil || searchPanel != nil || fileCompletion != nil || wikiCompletion != nil { terminal.images = [] }
        terminal.present(cursor: cursor)
    }

    private func drawWikiCompletion(_ completion: WikiCompletion, terminal: Terminal, cursor: (Int, Int)) {
        let above = max(0, cursor.0 - 2)
        let below = max(0, terminal.height - cursor.0 - 2)
        let count = min(5, completion.matches.count, max(above, below))
        let width = min(48, terminal.width)
        guard count > 0, width > 2 else { return }
        let top = below >= count ? cursor.0 + 1 : cursor.0 - count
        let left = max(0, min(cursor.1, terminal.width - width))
        let start = max(0, completion.choice - count + 1)
        for (index, match) in completion.matches.dropFirst(start).prefix(count).enumerated() {
            let style = start + index == completion.choice ? slate_reverse() : 0
            terminal.put(top + index, left, String(repeating: " ", count: width), limit: width, style: style)
            terminal.put(top + index, left + 1, match, limit: width - 2, style: style)
        }
    }

    private struct DisplayLine {
        var image: InlineImage? = nil
        var imageRow = 0
        let line: Int
        let part: Int
        let start: Int
        let lastPart: Bool
        let newline: Int?
        let source: Bool
        let continuationIndent: Int
        let visual: VisualLine
    }

    private func displayLines(
        _ layout: DocumentLayout, doc: Document, width: Int, from firstLine: Int, through lastLine: Int
    ) -> [DisplayLine] {
        let active = layout.row(at: doc.cursor)
        let selection = doc.selection
        var display: [DisplayLine] = []
        if highlightedDocument !== doc || highlightedRevision != doc.textRevision {
            highlightedDocument = doc
            highlightedRevision = doc.textRevision
            codeBlocks = CodeBlocks(lines: layout.lines, highlighter: codeHighlighter)
        }
        guard let codeBlocks else { return [] }
        for index in firstLine..<min(lastLine + 1, layout.lines.count) {
            let line = String(layout.lines[index])
            let code = codeBlocks.rows[index]
            let fenceLine = code == .fence
            let start = layout.starts[index]
            let end = start + layout.lines[index].count
            let source = index == active || (!selection.isEmpty && selection.lowerBound <= end && selection.upperBound > start)
            let image: InlineImage? = renderImages && code == .markdown
                ? InlineImage.destination(in: line).flatMap { doc.linkURL(for: $0) }.flatMap { imageCache.image(at: $0) }
                : nil
            let parts = image != nil && index != active ? [Markdown.Segment(line, .text, hidden: true)]
                : fenceLine && !source ? [] : codeBlocks.segments(at: index)
                ?? Markdown.segments(line, source: source, code: code != .markdown, showWikiLinks: folderLaunch,
                                     cursor: index == active ? doc.cursor - start : nil)
            let indent = settings.wordWrap ? Markdown.continuationIndent(line, code: code != .markdown) : 0
            let rows = VisualLine.rows(for: parts, width: settings.wordWrap ? width : nil,
                                       continuationIndent: indent, showEnd: source)
            for (part, visual) in rows.enumerated() {
                let lastPart = part == rows.count - 1
                let newline = lastPart && index + 1 < layout.lines.count ? end : nil
                display.append(DisplayLine(line: index, part: part, start: start + visual.start, lastPart: lastPart,
                                           newline: newline,
                                           source: source, continuationIndent: indent, visual: visual))
            }
            if let image {
                let cells = image.cells(maxColumns: width)
                for imageRow in 0..<cells.rows {
                    display.append(DisplayLine(image: image, imageRow: imageRow, line: index, part: rows.count + imageRow,
                                               start: end, lastPart: true, newline: nil, source: false, continuationIndent: 0,
                                               visual: VisualLine(start: line.count, indent: 0, glyphs: [])))
                }
            }
        }
        return display
    }

    /// Scrolls the viewport by the pending wheel rows, moving the cursor only if it would leave the view.
    private func applyPendingScroll(_ doc: Document, layout: DocumentLayout, width: Int, height: Int) {
        let delta = pendingScroll
        pendingScroll = 0
        let activeLine = layout.row(at: doc.cursor)
        let reach = abs(delta)
        let display = displayLines(layout, doc: doc, width: width, from: max(0, min(activeLine, doc.top) - reach),
                                   through: max(activeLine, doc.top) + height + reach)
        guard !display.isEmpty,
              let active = display.lastIndex(where: { $0.image == nil && $0.line == activeLine && $0.start <= doc.cursor }) else { return }
        let current = display.lastIndex {
            $0.line < doc.top || ($0.line == doc.top && $0.part <= doc.topPart)
        } ?? 0
        let top = max(0, min(current + delta, display.count - 1))
        doc.top = display[top].line
        doc.topPart = display[top].part
        let bottom = min(top + height - 1, display.count - 1)
        guard active < top || active > bottom else { return }
        goalColumn = nil
        doc.move(display[active < top ? top : bottom].start)
    }

    private func drawDocument(_ doc: Document, terminal: Terminal, left: Int, width: Int, height: Int) -> (Int, Int) {
        let layout = DocumentLayout(doc.text)
        if pendingScroll != 0 { applyPendingScroll(doc, layout: layout, width: width, height: height) }
        let activeLine = layout.row(at: doc.cursor)
        let firstLine = max(0, activeLine - height + 1)
        let display = displayLines(layout, doc: doc, width: width, from: firstLine, through: activeLine + height)
        let active = display.lastIndex { $0.image == nil && $0.line == activeLine && $0.start <= doc.cursor }!
        let column = display[active].visual.column(at: doc.cursor - layout.starts[activeLine])
        let previousTop = display.lastIndex {
            $0.line < doc.top || ($0.line == doc.top && $0.part <= doc.topPart)
        } ?? 0
        let top = max(0, min(previousTop, active), active - height + 1)
        doc.top = display[top].line
        doc.topPart = display[top].part
        doc.left = settings.wordWrap ? 0 : max(0, min(doc.left, column), column - width + 1)
        let selection = doc.selection
        for (index, line) in display.dropFirst(top).prefix(height).enumerated() {
            let row = index + 2
            if let image = line.image {
                let cells = image.cells(maxColumns: width)
                if line.imageRow == 0 || index == 0 {
                    let visibleRows = min(cells.rows - line.imageRow, height - index)
                    let cropY = image.height * line.imageRow / cells.rows
                    let cropEnd = image.height * (line.imageRow + visibleRows) / cells.rows
                    terminal.images.append(KittyImagePlacement(png: image.png, row: row, column: left,
                                                               columns: cells.columns, rows: visibleRows,
                                                               cropY: cropY, cropHeight: max(1, cropEnd - cropY)))
                }
                if let placement = terminal.images.last, (placement.row..<(placement.row + placement.rows)).contains(row) {
                    if let destination = InlineImage.destination(in: String(layout.lines[line.line])) {
                        visibleLinks[row] = [(left..<(left + cells.columns), destination)]
                        visibleRows[row] = (line, layout.starts[line.line], left, 0)
                    }
                }
                continue
            }
            let scroll = line.line == activeLine ? doc.left : 0
            visibleRows[row] = (line, layout.starts[line.line], left, scroll)
            for (offset, glyph) in line.visual.glyphs.enumerated() {
                let visible = glyph.column - scroll
                guard visible < width else { break }
                if visible >= 0 && visible + glyph.width <= width {
                    let highlighted = line.source && selection.contains(line.start + offset) ? slate_reverse() : 0
                    let style = terminal.styles[glyph.style, default: 0] | highlighted
                    terminal.put(row, left + visible, glyph.text, limit: width - visible, style: style,
                                 struck: glyph.style == .strike)
                    if let destination = glyph.destination, glyph.width > 0, row < terminal.height - 1 {
                        let column = left + visible
                        visibleLinks[row, default: []].append((column..<(column + glyph.width), destination))
                    }
                }
            }
            if let newline = line.newline, selection.contains(newline) {
                let cursor = line.visual.endColumn - scroll
                if (0..<width).contains(cursor) {
                    terminal.put(row, left + cursor, " ", limit: 1, style: slate_reverse())
                }
            }
        }
        return (active - top + 2, left + min(width - 1, column - doc.left))
    }

    private func drawSearch(_ panel: SearchPanel, terminal: Terminal) -> (Int, Int)? {
        guard terminal.height >= 7, terminal.width >= 12 else { return nil }
        let top = terminal.height - 5
        let width = terminal.width - 2
        let count = panel.search?.matches.count ?? 0
        let match = panel.selected.map { "\($0 + 1) of \(count)" } ?? (panel.query.isEmpty ? "" : "No matches")
        let mode = panel.regex ? "Regex" : "Literal"
        terminal.put(top, 1, "\(mode)   \(panel.message ?? match)", limit: width, style: slate_bold())
        let fields = panel.replacing ? [("Find: ", panel.query), ("Replace: ", panel.replacement)]
            : [("Find: ", panel.query)]
        var cursor: (Int, Int)?
        for (index, field) in fields.enumerated() {
            let row = top + index + 1
            var visible = field.1[...]
            while Terminal.columns(visible) > width - field.0.count - 1 { visible.removeFirst() }
            terminal.put(row, 1, field.0 + visible, limit: width)
            if (index == 1) == panel.editingReplacement {
                cursor = (row, 1 + field.0.count + Terminal.columns(visible))
            }
        }
        let hint = panel.replacing
            ? "Tab Switch   Enter \(panel.editingReplacement ? "Replace" : "Edit")   Ctrl+L Replace all"
            : "Enter Edit   ↑ Previous   ↓ Next"
        terminal.put(top + fields.count + 1, 1, hint, limit: width, style: slate_dim())
        terminal.put(terminal.height - 1, 1, "Ctrl+R Toggle regex   Esc Close", limit: width, style: slate_dim())
        return cursor
    }

    private func drawBacklinks(_ terminal: Terminal) -> (Int, Int)? {
        guard terminal.height >= 8, terminal.width >= 12 else { return nil }
        let box = min(78, terminal.width - 2)
        let left = (terminal.width - box) / 2
        let top = 1
        let bottom = terminal.height - 2
        let width = box - 4
        for row in top...bottom {
            terminal.put(row, left, String(repeating: " ", count: box), limit: box,
                         style: row == top ? slate_reverse() : 0)
        }
        let name = document.map { Self.noteDisplayPath(relativePath($0.path)) } ?? ""
        terminal.put(top, left + 2, "Backlinks to \(name) · \(Set(backlinks.map(\.path)).count) notes",
                     limit: width, style: slate_reverse() | slate_bold())
        var visibleQuery = query[...]
        while Terminal.columns(visibleQuery) > width - 2 { visibleQuery.removeFirst() }
        terminal.put(top + 1, left + 2, "› " + visibleQuery, limit: width)
        if results.isEmpty {
            terminal.put(top + 3, left + 2, backlinks.isEmpty ? "No notes link here yet. Use [[\(name)]]." : "No matching backlinks",
                         limit: width, style: slate_dim())
        } else {
            let count = min(5, max(1, (bottom - top - 5) / 3))
            let start = max(0, choice - count + 1)
            for (index, result) in results.dropFirst(start).prefix(count).enumerated() {
                guard let backlinkIndex = Int(result) else { continue }
                let link = backlinks[backlinkIndex]
                let mentions = backlinks.filter { $0.path == link.path }.count
                let label = expandedBacklinks.contains(link.path) ? "\(link.path):\(link.line)" : "\(link.path)  (\(mentions) links)"
                let style: Int32 = start + index == choice ? slate_reverse() : 0
                terminal.put(top + 3 + index, left + 2, label, limit: width, style: style | slate_bold())
            }
            let previewTop = top + 4 + min(count, results.count)
            let height = max(0, bottom - previewTop - 1)
            if results.indices.contains(choice), let index = Int(results[choice]), height > 0 {
                let link = backlinks[index]
                let lines = link.previewLines(width: width)
                backlinkScroll = min(backlinkScroll, max(0, lines.count - height))
                terminal.put(previewTop - 1, left + 2,
                             "Line \(link.line) · Block preview \(backlinkScroll + 1)–\(min(lines.count, backlinkScroll + height))/\(lines.count)",
                             limit: width, style: slate_dim())
                for (row, line) in lines.dropFirst(backlinkScroll).prefix(height).enumerated() {
                    terminal.put(previewTop + row, left + 2, line, limit: width, style: slate_dim())
                    if let range = line.range(of: link.phrase) {
                        let column = Terminal.columns(line[..<range.lowerBound])
                        terminal.put(previewTop + row, left + 2 + column, link.phrase,
                                     limit: width - column, style: slate_bold())
                    }
                }
            }
        }
        terminal.put(bottom, left + 2, "Enter Open   Tab Expand   PgUp/PgDn Preview   Esc Close", limit: width, style: slate_dim())
        return (top + 1, left + 4 + Terminal.columns(visibleQuery))
    }

    private func drawPicker(_ picker: Picker, terminal: Terminal) -> (Int, Int)? {
        if picker == .backlinks { return drawBacklinks(terminal) }
        guard terminal.height >= 5, terminal.width >= 10 else { return nil }
        let box = min(62, terminal.width - 2)
        let left = (terminal.width - box) / 2
        let top = max(0, (terminal.height - 14) / 3)
        let availableRows = terminal.height - top - 4
        let rowsPerResult = picker == .open && availableRows >= 2 ? 2 : 1
        let count = min(9, availableRows / rowsPerResult)
        let resultRows = count * rowsPerResult
        for row in top..<(top + resultRows + 4) {
            terminal.put(row, left, String(repeating: " ", count: box), limit: box,
                         style: row == top ? slate_reverse() : 0)
        }
        terminal.put(top, left + 2, picker.rawValue, limit: box - 4, style: slate_reverse() | slate_bold())
        if picker == .delete, let deletionTarget {
            terminal.put(top + 1, left + 2, relativePath(deletionTarget.path), limit: box - 4)
            terminal.put(top + 2, left + 2, "Enter Move to Trash   Esc Cancel", limit: box - 4, style: slate_dim())
            terminal.put(top + 3, left + 2, status, limit: box - 4, style: slate_dim())
            return nil
        }
        var visibleQuery = query[...]
        while Terminal.columns(visibleQuery) > box - 7 { visibleQuery.removeFirst() }
        terminal.put(top + 1, left + 2, "› " + visibleQuery, limit: box - 4)
        let start = max(0, choice - count + 1)
        for (index, result) in results.dropFirst(start).prefix(count).enumerated() {
            let row = top + 3 + index * rowsPerResult
            let style: Int32 = start + index == choice ? slate_reverse() : 0
            let label = picker == .open ? Self.noteDisplayPath(result) : result
            terminal.put(row, left + 2, label, limit: box - 4, style: style)
            if rowsPerResult == 2 {
                if matchingPreviews[result] == nil, previews[result] == nil {
                    previews[result] = Document.preview(at: root.appendingPathComponent(result))
                }
                terminal.put(row + 1, left + 2, matchingPreviews[result] ?? previews[result] ?? "", limit: box - 4,
                             style: style | slate_dim())
            }
        }
        if !status.isEmpty || results.isEmpty {
            let row = results.isEmpty ? top + 3 : top + 3 + resultRows
            let hint = switch picker {
            case .new: "Enter Create   Esc Cancel"
            case .rename: "Enter Rename   Esc Cancel"
            case .backlinks: backlinks.isEmpty ? "No notes link here yet. Use [[note name]]." : "No matching backlinks"
            default: "No matching files or commands"
            }
            terminal.put(row, left + 2, status.isEmpty ? hint : status,
                         limit: box - 4, style: slate_dim())
        }
        return (top + 1, left + 4 + Terminal.columns(visibleQuery))
    }
}
