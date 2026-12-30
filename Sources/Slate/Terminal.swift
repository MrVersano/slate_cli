import Curses
import Darwin
import Foundation

enum MousePhase { case press, drag, release }

enum Key {
    case text(String)
    case action(String)
    case mouse(MousePhase, row: Int, column: Int)
    case scroll(Int)
}

final class Terminal {
    let supportsImages = KittyImagePlacement.supported(environment: ProcessInfo.processInfo.environment)
    var images: [KittyImagePlacement] = []
    private var displayedImages: [KittyImagePlacement] = []
    private let firstImageID = 7_300_000
    private var imageScreenSize = (rows: 0, columns: 0)

    private func deleteImages() {
        for index in displayedImages.indices { fputs(KittyImagePlacement.delete(id: firstImageID + index), stdout) }
        displayedImages = []
    }

    var height: Int { Int(slate_rows()) }
    var width: Int { Int(slate_cols()) }
    private(set) var styles: [Markdown.Style: Int32] = [
        .heading: slate_bold(), .subheading: slate_bold(), .marker: slate_dim(), .strong: slate_bold(),
        .emphasis: slate_underline(), .link: slate_underline(), .quote: slate_dim(), .code: slate_bold(),
        .highlight: slate_bold() | slate_underline(),
        .codeKeyword: slate_bold(), .codeComment: slate_dim(),
        .codeType: slate_bold(), .codeFunction: slate_underline(),
    ]

    init() throws {
        guard slate_start() != nil else {
            throw SlateError("could not initialize terminal")
        }
        raw()
        set_escdelay(35)
        noecho()
        keypad(stdscr, true)
        // Read complete SGR reports ourselves, including the prefix in Ghostty's terminfo.
        keyok(KEY_MOUSE, false)
        wtimeout(stdscr, 75)
        if has_colors() {
            start_color()
            if use_default_colors() == OK {
                let colors: [(Markdown.Style, Int32)] = [
                    (.heading, COLOR_CYAN), (.subheading, COLOR_BLUE), (.marker, COLOR_CYAN),
                    (.code, COLOR_YELLOW), (.link, COLOR_CYAN),
                    (.codeKeyword, COLOR_MAGENTA), (.codeLiteral, COLOR_YELLOW),
                    (.codeString, COLOR_GREEN), (.codeType, COLOR_CYAN), (.codeFunction, COLOR_BLUE),
                ]
                for (index, entry) in colors.enumerated() {
                    let number = Int16(index + 1)
                    if init_pair(number, Int16(entry.1), -1) == OK {
                        styles[entry.0, default: 0] |= slate_color(Int32(number))
                    }
                }
                let highlightPair = Int16(colors.count + 1)
                if init_pair(highlightPair, Int16(COLOR_BLACK), Int16(COLOR_YELLOW)) == OK {
                    styles[.highlight] = slate_color(Int32(highlightPair))
                }
            }
        }
        fputs("\u{1b}[?2004h\u{1b}[?1006h\u{1b}[?1002h", stdout)
        fflush(stdout)
    }


    deinit {
        deleteImages()
        fputs("\u{1b}[?1002l\u{1b}[?1006l\u{1b}[?2004l", stdout)
        fflush(stdout)
        endwin()
    }

    func read() -> Key? {
        var value: wint_t = 0
        let result = slate_read(&value)
        if result == ERR { return nil }
        if result == KEY_CODE_YES {
            let code = Int32(value)
            if let action = Self.specialKeys[code] { return .action(action) }
            return keyname(code).flatMap { Self.modifiedKeys[String(cString: $0)] }.map(Key.action)
        }
        if value == 27 { return readEscape() }
        if let action = Self.controls[UInt32(value)] { return .action(action) }
        guard let scalar = Unicode.Scalar(Int(value)), scalar.value >= 32,
              scalar.properties.generalCategory != .control else { return nil }
        return .text(String(scalar))
    }

    private static let specialKeys: [Int32: String] = [
        KEY_LEFT: "left", KEY_RIGHT: "right", KEY_UP: "up", KEY_DOWN: "down",
        KEY_HOME: "home", KEY_END: "end", KEY_PPAGE: "page-up", KEY_NPAGE: "page-down",
        KEY_DC: "delete", KEY_BACKSPACE: "backspace", KEY_ENTER: "enter", KEY_BTAB: "unindent",
        KEY_RESIZE: "resize",
        KEY_SLEFT: "select-left", KEY_SRIGHT: "select-right", KEY_SR: "select-up",
        KEY_SF: "select-down", KEY_SHOME: "select-home", KEY_SEND: "select-end",
    ]

    static let controls: [UInt32: String] = [
        9: "tab", 8: "backspace", 127: "backspace", 10: "enter", 13: "enter",
        // Ghostty sends Ctrl+A and Ctrl+E for Command+Left and Command+Right.
        1: "home", 5: "end", 7: "select-all",
        21: "delete-line", 23: "delete-word-backward",
        4: "delete-note", 14: "new", 15: "open", 16: "palette", 17: "quit", 3: "copy-code-or-selection",
        2: "backlinks", 6: "find", 20: "replace", 18: "search-regex", 12: "replace-all",
        24: "cut", 22: "paste", 26: "undo", 25: "redo",
    ]

    // ncurses can consume modified arrows using the terminal's extended key capabilities.
    private static let modifiedKeys = [
        "kUP": "select-up", "kDN": "select-down",
        "kLFT3": "word-left", "kRIT3": "word-right",
        "kLFT4": "select-word-left", "kRIT4": "select-word-right",
        "kLFT5": "word-left", "kRIT5": "word-right",
        "kLFT6": "select-word-left", "kRIT6": "select-word-right",
        "kUP3": "move-line-up", "kDN3": "move-line-down",
    ]

    private static let escapes = [
        "[1;2D": "select-left", "[1;2C": "select-right",
        "[1;2A": "select-up", "[1;2B": "select-down",
        "[1;2H": "select-home", "[1;2F": "select-end",
        "[A": "up", "[B": "down", "[C": "right", "[D": "left",
        "[3~": "delete", "[H": "home", "[F": "end", "[5~": "page-up", "[6~": "page-down",
        "o": "open", "p": "palette", "": "escape",
    ]

    private func readEscape() -> Key? {
        wtimeout(stdscr, 35)
        var sequence = ""
        for _ in 0..<32 {
            var value: wint_t = 0
            let result = slate_read(&value)
            if result == KEY_CODE_YES {
                if sequence.isEmpty, value == KEY_BACKSPACE {
                    sequence = "\u{7f}"
                    break
                }
                ungetch(Int32(value))
                break
            }
            guard result != ERR, let scalar = Unicode.Scalar(Int(value)) else { break }
            if value == 27 {
                ungetch(27)
                break
            }
            sequence.unicodeScalars.append(scalar)
            if sequence == "]" { break }
            if sequence == "O" { continue }
            if (65...90).contains(value) || (97...122).contains(value) ||
                value == 126 || value == 8 || value == 127 { break }
        }
        wtimeout(stdscr, 75)
        if sequence == "[200~" { return .text(readPaste()) }
        if sequence.hasPrefix("[<") {
            if let delta = Self.wheelDelta(sequence) { return .scroll(delta) }
            if let drag = Self.dragEvent(sequence) { return .mouse(.drag, row: drag.row, column: drag.column) }
            guard let event = Self.mouseEvent(sequence) else { return nil }
            return .mouse(event.pressed ? .press : .release, row: event.row, column: event.column)
        }
        return Self.escapeAction(sequence).map(Key.action)
    }

    /// Returns -1 for a wheel-up report and 1 for wheel-down in SGR mouse mode.
    static func wheelDelta(_ sequence: String) -> Int? {
        guard sequence.hasPrefix("[<"), sequence.last == "M" else { return nil }
        switch sequence.dropFirst(2).split(separator: ";", omittingEmptySubsequences: false).first {
        case "64": return -1
        case "65": return 1
        default: return nil
        }
    }

    private static func sgrMouse(_ sequence: String) -> (button: Int, row: Int, column: Int, pressed: Bool)? {
        guard sequence.hasPrefix("[<"), let end = sequence.last, end == "M" || end == "m" else { return nil }
        let fields = sequence.dropFirst(2).dropLast().split(separator: ";", omittingEmptySubsequences: false)
        guard fields.count == 3, let button = Int(fields[0]),
              let column = Int(fields[1]), let row = Int(fields[2]), column > 0, row > 0 else { return nil }
        return (button, row - 1, column - 1, end == "M")
    }

    static func mouseEvent(_ sequence: String) -> (row: Int, column: Int, pressed: Bool)? {
        guard let event = sgrMouse(sequence), event.button == 0 else { return nil }
        return (event.row, event.column, event.pressed)
    }

    /// Motion with the left button held (SGR button 32).
    static func dragEvent(_ sequence: String) -> (row: Int, column: Int)? {
        guard let event = sgrMouse(sequence), event.button == 32, event.pressed else { return nil }
        return (event.row, event.column)
    }

    static func escapeAction(_ sequence: String) -> String? {
        switch sequence {
        case "[", "[91;3u", "[27;3;91~", "[91;10u", "[91:123;10u": return "note-back"
        case "]", "[93;3u", "[27;3;93~", "[93;10u", "[93:125;10u": return "note-forward"
        case "[Z", "[9;2u": return "unindent"
        case "[98;5u", "[27;5;98~": return "backlinks"
        case "[13;5u", "[27;5;13~": return "open-link"
        case "\u{8}", "\u{7f}", "[127;3u": return "delete-word-backward"
        case "[127;9u": return "delete-line"
        case "b", "[1;3D", "[1;5D": return "word-left"
        case "f", "[1;3C", "[1;5C": return "word-right"
        case "B", "[1;4D", "[1;6D": return "select-word-left"
        case "F", "[1;4C", "[1;6C": return "select-word-right"
        case "[1;9D": return "home"
        case "[1;9C": return "end"
        case "[1;10D": return "select-home"
        case "[1;10C": return "select-end"
        case "[1;9A": return "document-start"
        case "[1;9B": return "document-end"
        case "[1;10A": return "select-document-start"
        case "[1;10B": return "select-document-end"
        case "[97;9u", "[97;5u", "[27;5;97~": return "select-all"
        case "[1;3A": return "move-line-up"
        case "[1;3B": return "move-line-down"
        case "[99;9u": return "copy"
        case "[99;5u", "[27;5;99~": return "copy-code-or-selection"
        case "[120;9u": return "cut"
        case "[118;9u": return "paste"
        case "[122;9u", "[122;5u": return "undo"
        case "[122;10u", "[122;6u", "[122:90;10u", "[122:90;6u",
             "[90;10u", "[90;6u", "[27;6;122~", "[27;6;90~",
             "[121;5u", "[27;5;121~": return "redo"
        default:
            let normalized = sequence.hasPrefix("O") ? "[" + sequence.dropFirst() : sequence
            return escapes[normalized]
        }
    }

    private func readPaste() -> String {
        var paste = String.UnicodeScalarView()
        let end = Array("\u{1b}[201~".unicodeScalars)
        keypad(stdscr, false)
        defer { keypad(stdscr, true) }
        while true {
            var value: wint_t = 0
            guard slate_read(&value) == OK, let scalar = Unicode.Scalar(Int(value)) else { break }
            paste.append(scalar)
            if scalar == "~", paste.suffix(end.count).elementsEqual(end) {
                paste.removeLast(end.count)
                break
            }
        }
        return String(paste)
    }

    static func glyph(_ character: Character, at column: Int) -> (String, Int) {
        if character == "\t" {
            let width = 4 - column % 4
            return (String(repeating: " ", count: width), width)
        }
        let widths = character.unicodeScalars.map { slate_width(Int32($0.value)) }
        if widths.contains(where: { $0 < 0 }) { return ("�", 1) }
        return (String(character), widths.reduce(0) { $0 + Int($1) })
    }

    static func columns<S: Sequence>(_ text: S) -> Int where S.Element == Character {
        text.reduce(0) { $0 + glyph($1, at: $0).1 }
    }

    static func renderGlyph(_ glyph: String, width: Int, struck: Bool) -> String {
        // Apple's curses has no strikethrough attribute. This overlay adds no columns.
        guard struck, width > 0, !glyph.allSatisfy(\.isWhitespace) else { return glyph }
        return glyph + "\u{0336}"
    }

    func put(_ row: Int, _ column: Int, _ value: String, limit: Int, style: Int32 = 0, struck: Bool = false) {
        guard row >= 0, row < height, column >= 0, column < width else { return }
        let available = min(limit, width - column - (row == height - 1 ? 1 : 0))
        var display = ""
        var used = 0
        for character in value {
            let (glyph, size) = Self.glyph(character, at: used)
            if used + size > available { break }
            display += Self.renderGlyph(glyph, width: size, struck: struck)
            used += size
        }
        guard !display.isEmpty else { return }
        wattrset(stdscr, style)
        wmove(stdscr, Int32(row), Int32(column))
        waddstr(stdscr, display)
    }

    func clear() { images.removeAll(keepingCapacity: true); werase(stdscr) }

    func present(cursor: (row: Int, column: Int)?) {
        if let cursor, cursor.row < height, cursor.column < width {
            curs_set(1)
            wmove(stdscr, Int32(cursor.row), Int32(cursor.column))
        } else {
            curs_set(0)
        }
        let changed = images != displayedImages || imageScreenSize.rows != height || imageScreenSize.columns != width
        imageScreenSize = (height, width)
        if changed { deleteImages() }
        wrefresh(stdscr)
        if changed, supportsImages {
            fputs("\u{1b}7", stdout)
            for (index, image) in images.enumerated() { fputs(image.sequence(id: firstImageID + index), stdout) }
            fputs("\u{1b}8", stdout)
            displayedImages = images
        }
        fflush(stdout)
    }
}
