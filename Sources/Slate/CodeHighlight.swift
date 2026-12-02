import TreeSitter
import TreeSitterBash
import TreeSitterJavaScript
import TreeSitterJSON
import TreeSitterPython
import TreeSitterSql
import TreeSitterSwift
import TreeSitterTypeScript

enum CodeLanguage: Hashable {
    case swift, python, javascript, typescript, json, bash, sql

    init?(info: String) {
        switch info.split(whereSeparator: \.isWhitespace).first?.lowercased() {
        case "swift": self = .swift
        case "python", "py": self = .python
        case "javascript", "js": self = .javascript
        case "typescript", "ts": self = .typescript
        case "json": self = .json
        case "bash", "sh": self = .bash
        case "sql": self = .sql
        default: return nil
        }
    }

    fileprivate var grammar: OpaquePointer {
        switch self {
        case .swift: return tree_sitter_swift()
        case .python: return tree_sitter_python()
        case .javascript: return tree_sitter_javascript()
        case .typescript: return tree_sitter_typescript()
        case .json: return tree_sitter_json()
        case .bash: return tree_sitter_bash()
        case .sql: return tree_sitter_sql()
        }
    }

    private static let javascriptQuery = #"""
        ["as" "async" "await" "break" "case" "catch" "class" "const" "continue" "debugger"
         "default" "delete" "do" "else" "export" "extends" "finally" "for" "from" "function"
         "get" "if" "import" "in" "instanceof" "let" "new" "of" "return" "set" "static"
         "switch" "throw" "try" "typeof" "var" "void" "while" "with" "yield"] @keyword
        [(true) (false) (null) (undefined) (number)] @literal
        [(string) (template_string) (regex)] @string
        (template_substitution) @plain
        (comment) @comment
        (function_declaration name: (identifier) @function)
        (method_definition name: (property_identifier) @function)
        (class_declaration name: (_) @type)
        (call_expression function: (identifier) @function)
        (call_expression function: (member_expression property: (property_identifier) @function))
        """#

    private static let sqlQuery: String = {
        let grammar = tree_sitter_sql()
        // SQL exposes its case-insensitive keywords as named nodes with a common prefix.
        let keywords = Set((0..<ts_language_symbol_count(grammar)).compactMap { index -> String? in
            let symbol = UInt16(index)
            guard ts_language_symbol_type(grammar, symbol) == TSSymbolTypeRegular,
                  let name = ts_language_symbol_name(grammar, symbol) else { return nil }
            let keyword = String(cString: name)
            return keyword.hasPrefix("keyword_") ? "(\(keyword))" : nil
        })
        return """
            [\(keywords.sorted().joined(separator: " "))] @keyword
            [(comment) (marginalia)] @comment
            (literal) @sqlLiteral
            [(keyword_true) (keyword_false) (keyword_null)] @literal
            (invocation (object_reference name: (identifier) @function))
            """
    }()

    fileprivate var query: String {
        switch self {
        case .swift:
            return #"""
                ["func" "deinit" "init" "protocol" "extension" "let" "var" "enum" "struct" "class"
                 "typealias" "async" "await" "import" "for" "in" "while" "repeat" "continue"
                 "break" "guard" "if" "switch" "case" "return" "do" (else) (throws)
                 (try_operator) (throw_keyword) (catch_keyword) (visibility_modifier)] @keyword
                [(comment) (multiline_comment)] @comment
                [(integer_literal) (hex_literal) (oct_literal) (bin_literal) (real_literal)
                 (boolean_literal) (nil_literal)] @literal
                [(line_str_text) (multi_line_str_text) (raw_str_part) (raw_str_end_part)
                 (str_escaped_char) (regex_literal) "\"" "\"\"\""] @string
                (type_identifier) @type
                (function_declaration (simple_identifier) @function)
                (call_expression (simple_identifier) @function)
                """#
        case .python:
            return #"""
                ["and" "or" "not" "is" "in" "as" "assert" "async" "await" "break" "class"
                 "continue" "def" "del" "elif" "else" "except" "finally" "for" "from" "global"
                 "if" "import" "lambda" "nonlocal" "pass" "raise" "return" "try" "while"
                 "with" "yield" "match" "case"] @keyword
                [(none) (true) (false) (integer) (float)] @literal
                (string) @string
                (interpolation) @plain
                (comment) @comment
                (function_definition name: (identifier) @function)
                (call function: (identifier) @function)
                (call function: (attribute attribute: (identifier) @function))
                (class_definition name: (identifier) @type)
                (type (identifier) @type)
                """#
        case .javascript:
            return Self.javascriptQuery
        case .typescript:
            return Self.javascriptQuery + "\n" + #"""
                [(type_identifier) (predefined_type)] @type
                ["abstract" "declare" "enum" "implements" "interface" "keyof" "namespace"
                 "private" "protected" "public" "type" "readonly" "override" "satisfies"] @keyword
                """#
        case .json:
            return #"""
                (string) @string
                (pair key: (string) @type)
                [(number) (null) (true) (false)] @literal
                (comment) @comment
                """#
        case .sql:
            return Self.sqlQuery
        case .bash:
            return #"""
                [(string) (raw_string) (heredoc_body) (heredoc_start) (heredoc_end)] @string
                [(command_substitution) (process_substitution)] @plain
                (variable_name) @type
                (command_name) @function
                (function_definition name: (word) @function)
                ["case" "do" "done" "elif" "else" "esac" "export" "fi" "for" "function" "if"
                 "in" "select" "then" "unset" "until" "while"] @keyword
                (comment) @comment
                (file_descriptor) @literal
                """#
        }
    }
}

final class CodeHighlighter {
    private struct Capture {
        let range: Range<Int>
        let style: Markdown.Style
        let pattern: UInt16
    }

    private var queries: [CodeLanguage: OpaquePointer] = [:]

    deinit {
        for query in queries.values { ts_query_delete(query) }
    }

    private func query(for language: CodeLanguage) -> OpaquePointer? {
        if let query = queries[language] { return query }
        var offset: UInt32 = 0
        var error = TSQueryErrorNone
        let source = language.query
        let query = source.withCString {
            ts_query_new(language.grammar, $0, UInt32(source.utf8.count), &offset, &error)
        }
        queries[language] = query
        return query
    }

    // Bound the work done synchronously while editing very large pasted blocks.
    static let byteLimit = 256 * 1024

    func highlight(_ lines: ArraySlice<[Character]>, language: CodeLanguage, indent: Int) -> [[Markdown.Segment]]? {
        var indents: [Int] = []
        var source = ""
        var count = 0
        for (index, line) in lines.enumerated() {
            let removed = min(indent, line.prefix { $0 == " " }.count)
            let body = line.dropFirst(removed)
            let separator = index > 0
            guard body.count <= Self.byteLimit - count else { return nil }
            let text = String(body)
            count += text.utf8.count + (separator ? 1 : 0)
            guard count <= Self.byteLimit else { return nil }
            if separator { source.append("\n") }
            source.append(text)
            indents.append(removed)
        }
        guard count > 0, let query = query(for: language),
              let parser = ts_parser_new() else { return nil }
        defer { ts_parser_delete(parser) }
        guard ts_parser_set_language(parser, language.grammar),
              let tree = source.withCString({ ts_parser_parse_string(parser, nil, $0, UInt32(count)) })
        else { return nil }
        defer { ts_tree_delete(tree) }
        guard let cursor = ts_query_cursor_new() else { return nil }
        defer { ts_query_cursor_delete(cursor) }
        ts_query_cursor_exec(cursor, query, ts_tree_root_node(tree))

        let sqlBytes = language == .sql ? Array(source.utf8) : []
        var captures: [Capture] = []
        var match = TSQueryMatch()
        while ts_query_cursor_next_match(cursor, &match) {
            for capture in UnsafeBufferPointer(start: match.captures, count: Int(match.capture_count)) {
                var length: UInt32 = 0
                guard let name = ts_query_capture_name_for_id(query, capture.index, &length) else { continue }
                let bytes = UnsafeRawBufferPointer(start: name, count: Int(length))
                let range = Int(ts_node_start_byte(capture.node))..<Int(ts_node_end_byte(capture.node))
                let style: Markdown.Style
                switch String(decoding: bytes, as: UTF8.self) {
                case "keyword": style = .codeKeyword
                case "literal": style = .codeLiteral
                case "sqlLiteral":
                    guard !range.isEmpty else { continue }
                    // The SQL grammar groups quoted strings and numbers under the same node.
                    switch sqlBytes[range.lowerBound] {
                    case 43, 45, 46, 48...57: style = .codeLiteral // +, -, ., 0–9
                    default: style = .codeString
                    }
                case "string": style = .codeString
                case "comment": style = .codeComment
                case "type": style = .codeType
                case "function": style = .codeFunction
                default: style = .text
                }
                captures.append(Capture(range: range, style: style, pattern: match.pattern_index))
            }
        }

        // Specific captures override enclosing spans. Later patterns break ties.
        captures.sort {
            if $0.range.count == $1.range.count { return $0.pattern < $1.pattern }
            return $0.range.count > $1.range.count
        }
        var styles = Array(repeating: Markdown.Style.text, count: count)
        for capture in captures {
            for offset in capture.range { styles[offset] = capture.style }
        }

        var byte = 0
        return zip(lines, indents).map { line, indent in
            var segments: [Markdown.Segment] = []
            var run = String(line.prefix(indent))
            var runStyle = Markdown.Style.text
            for character in line.dropFirst(indent) {
                let style = styles[byte]
                if style != runStyle {
                    if !run.isEmpty { segments.append(.init(run, runStyle)) }
                    run = ""
                    runStyle = style
                }
                run.append(character)
                byte += String(character).utf8.count
            }
            if !run.isEmpty { segments.append(.init(run, runStyle)) }
            byte += 1
            return segments
        }
    }
}

final class CodeBlocks {
    enum Row: Equatable {
        case markdown, fence, code, highlighted(Int)
    }

    private struct Block {
        let rows: Range<Int>
        let language: CodeLanguage
        let indent: Int
    }

    let rows: [Row]
    private let lines: [[Character]]
    private let highlighter: CodeHighlighter
    private let blocks: [Block]
    private var highlights: [Int: [[Markdown.Segment]]] = [:]

    init(lines: [[Character]], highlighter: CodeHighlighter) {
        self.lines = lines
        self.highlighter = highlighter
        var rows = Array(repeating: Row.markdown, count: lines.count)
        var blocks: [Block] = []
        var fence: String?
        var opening: (row: Int, language: CodeLanguage, indent: Int)?
        for (index, characters) in lines.enumerated() {
            let first = characters.prefix(4).first { $0 != " " }
            let candidate = first == "`" || first == "~" ? String(characters) : nil
            if let line = candidate, Markdown.updateFence(&fence, with: line) {
                rows[index] = .fence
                if let opened = opening {
                    blocks.append(Block(rows: (opened.row + 1)..<index, language: opened.language, indent: opened.indent))
                }
                opening = nil
                if fence != nil, let parts = Markdown.fenceParts(line), let language = CodeLanguage(info: parts.trailing) {
                    opening = (index, language, characters.prefix { $0 == " " }.count)
                }
            } else if fence != nil {
                rows[index] = opening == nil ? .code : .highlighted(blocks.count)
            }
        }
        if let opened = opening {
            blocks.append(Block(rows: (opened.row + 1)..<lines.count, language: opened.language, indent: opened.indent))
        }
        self.rows = rows
        self.blocks = blocks
    }

    func segments(at row: Int) -> [Markdown.Segment]? {
        guard case let .highlighted(index) = rows[row] else { return nil }
        let block = blocks[index]
        if highlights[index] == nil {
            highlights[index] = highlighter.highlight(lines[block.rows], language: block.language, indent: block.indent) ?? []
        }
        guard let segments = highlights[index], !segments.isEmpty else { return nil }
        return segments[row - block.rows.lowerBound]
    }
}
