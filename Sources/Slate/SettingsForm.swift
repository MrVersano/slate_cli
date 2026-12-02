import Curses
import Foundation

struct SettingsForm {
    enum Field: String, CaseIterable {
        case textWidth = "text_width"
        case minimumMargin = "minimum_margin"
        case wordWrap = "word_wrap"
        case switcherSort = "switcher_sort"
        case gitInterval = "git_auto_commit_minutes"

        var label: String {
            switch self {
            case .textWidth: "Text width"
            case .minimumMargin: "Minimum margin"
            case .wordWrap: "Word wrap"
            case .switcherSort: "Switcher sort"
            case .gitInterval: "Git commit interval (minutes)"
            }
        }

        var numberRange: ClosedRange<Int>? {
            switch self {
            case .textWidth: 20...240
            case .minimumMargin: 0...24
            case .gitInterval: 1...Int.max
            default: nil
            }
        }

        var help: String {
            switch self {
            case .textWidth: "Maximum note column width in terminal columns (20–240)."
            case .minimumMargin: "Minimum space on each side when the terminal is wide enough (0–24)."
            case .wordWrap: "Wrap long lines to fit the note column."
            case .switcherSort: "Order of files before you type a search."
            case .gitInterval: "Minutes between checks in folders with automatic commits enabled."
            }
        }

        var choices: [String] {
            switch self {
            case .wordWrap: ["Off", "On"]
            case .switcherSort: ["Recently modified", "Alphabetical"]
            default: []
            }
        }

        func displayValue(in settings: Settings) -> String {
            switch self {
            case .textWidth: String(settings.textWidth)
            case .minimumMargin: String(settings.minimumMargin)
            case .wordWrap: choices[settings.wordWrap ? 1 : 0]
            case .switcherSort: choices[settings.switcherSort == .modified ? 0 : 1]
            case .gitInterval: String(settings.gitAutoCommitMinutes)
            }
        }

        func jsonValue(_ value: String) throws -> Any {
            switch self {
            case .wordWrap: return value == choices[1]
            case .switcherSort: return value == choices[1] ? "alphabetical" : "modified"
            default:
                guard let number = Int(value) else { throw SlateError("\(label) requires a whole number") }
                return number
            }
        }
    }

    private let path: URL
    private let original: [String: Any]
    private let initial: [String]
    var values: [String]
    var selection = 0
    var message = ""

    private static let fields = Field.allCases

    init(path: URL) throws {
        self.path = path
        original = try Settings.readObject(Data(contentsOf: path))
        let settings = try Settings.decode(original, from: path)
        initial = Self.fields.map { $0.displayValue(in: settings) }
        values = initial
    }

    var saveSelected: Bool { selection == Self.fields.count + 1 }
    private var restoreSelected: Bool { selection == Self.fields.count }

    func save(applyingTo active: Settings) throws -> Settings {
        let edits = zip(Self.fields, values.indices).filter { _, index in values[index] != initial[index] }
        guard !edits.isEmpty else { return active }
        let data = try Data(contentsOf: path)
        var latest = try Settings.readObject(data)
        for (field, index) in edits {
            let oldValue = original[field.rawValue] as? NSObject
            let currentValue = latest[field.rawValue] as? NSObject
            guard oldValue == currentValue else {
                throw SlateError("\(field.label) changed on disk. Reopen settings.")
            }
            latest[field.rawValue] = try field.jsonValue(values[index])
        }
        let saved = try Settings.decode(latest, from: path)
        let encoded = try JSONSerialization.data(withJSONObject: latest, options: [.prettyPrinted, .sortedKeys])
        guard try Data(contentsOf: path) == data else {
            throw SlateError("Settings changed on disk. Try saving again.")
        }
        try (encoded + Data([10])).write(to: path, options: .atomic)
        var updated = active
        for (field, _) in edits {
            switch field {
            case .textWidth: updated.textWidth = saved.textWidth
            case .minimumMargin: updated.minimumMargin = saved.minimumMargin
            case .wordWrap: updated.wordWrap = saved.wordWrap
            case .switcherSort: updated.switcherSort = saved.switcherSort
            case .gitInterval: updated.gitAutoCommitMinutes = saved.gitAutoCommitMinutes
            }
        }
        return updated
    }

    mutating func handle(_ key: Key) {
        switch key {
        case .action("up"): selection = max(0, selection - 1)
        case .action("down"): selection = min(Self.fields.count + 1, selection + 1)
        case .action("tab"): selection = (selection + 1) % (Self.fields.count + 2)
        case .action("enter") where restoreSelected:
            values = Self.fields.map { $0.displayValue(in: Settings()) }
            message = "Defaults restored. Select Save to apply."
        default:
            guard selection < Self.fields.count else { return }
            let field = Self.fields[selection]
            let choices = field.choices
            switch key {
            case .action(let direction) where direction == "left" || direction == "right":
                if let range = field.numberRange {
                    let current = Int(values[selection]) ?? range.lowerBound
                    let bounded = min(max(current, range.lowerBound), range.upperBound)
                    if direction == "left", bounded > range.lowerBound {
                        values[selection] = String(bounded - 1)
                    } else if direction == "right", bounded < range.upperBound {
                        values[selection] = String(bounded + 1)
                    } else {
                        values[selection] = String(bounded)
                    }
                } else if let current = choices.firstIndex(of: values[selection]) {
                    values[selection] = choices[(current + 1) % choices.count]
                }
            case .action("backspace") where choices.isEmpty:
                if !values[selection].isEmpty { values[selection].removeLast() }
            case .text(let input) where choices.isEmpty:
                values[selection] += input.filter { "0123456789".contains($0) }
            default: return
            }
            message = ""
        }
    }

    func draw(_ terminal: Terminal) {
        let width = terminal.width
        let height = terminal.height
        guard height >= 1, width >= 2 else { return }
        let rows = Self.fields.enumerated().map { index, field in
            "\(field.label): \(values[index])"
        } + ["Restore defaults", "Save"]
        let top = height >= 2 ? 1 : 0
        let footerRows = min(2, max(0, height - top - 1))
        let count = min(rows.count, height - top - footerRows)
        let start = min(max(0, selection - count + 1), rows.count - count)
        if top > 0 { terminal.put(0, 0, "Edit settings", limit: width, style: slate_bold()) }
        for index in start..<(start + count) {
            terminal.put(top + index - start, 0, rows[index], limit: width,
                         style: index == selection ? slate_reverse() : 0)
        }
        if footerRows >= 1 {
            let controls = "↑↓/Tab Move   ←→ Adjust   Enter Select   Esc Cancel"
            let help = selection < Self.fields.count ? Self.fields[selection].help : controls
            if footerRows == 2 {
                terminal.put(height - 2, 0, controls, limit: width, style: slate_dim())
            }
            terminal.put(height - 1, 0, message.isEmpty ? help : message, limit: width, style: slate_dim())
        }
    }
}
