# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Slate is a macOS-only terminal Markdown editor written in Swift (SwiftPM, Swift 6 tools in Swift 5 language mode, macOS 15+). It renders Markdown inline, showing highlighted source only on the current line. It uses ncurses through a system-library bridge and Tree-sitter for code-block highlighting. User docs are in `docs/` and `README.md`; read them for feature behavior.

## Commands

Run from the repository root.

- Build: `swift build` (release: `swift build -c release`)
- Run during development: `swift run slate notes.md` (needs an interactive TTY; it exits with an error otherwise)
- Full tests: `swift test --disable-xctest`
- Single test: `swift test --disable-xctest --filter testUndoRedoAndMultilineFormatting`
- If the Command Line Tools can't find `TestingMacros`, add the plugin explicitly:
  ```sh
  swift_bin=$(xcrun --find swift)
  testing_macro="$(dirname "$swift_bin")/../lib/swift/host/plugins/testing/libTestingMacros.dylib"
  swift test --disable-xctest -Xswiftc -load-plugin-library -Xswiftc "$testing_macro"
  ```

Tests use Swift Testing (not XCTest), hence `--disable-xctest`. No linter is configured. Use four-space indentation, `UpperCamelCase` types, and `lowerCamelCase` members.

## Architecture

- `Sources/Curses` is a `systemLibrary` target exposing macOS ncurses to Swift. `Sources/Slate` is the single executable target (`@main enum SlateCLI` in `CLI.swift`).
- `CLI.swift` also holds `Settings`, which loads and validates `~/.slate.json`. On first launch it writes defaults, and it rejects out-of-range or wrongly typed values with a `SlateError`. Git auto-commit folder choices are written back to the same file.
- `Editor.swift` (the largest file) is the main UI loop. It handles key dispatch, the command palette, the note switcher, find and replace, undo/redo, and rendering. `Terminal.swift` wraps curses and defines the `Key` enum.
- `Document.swift` is the text buffer and file I/O model. `VisualLine.swift` and `DocumentLayout` handle word wrap and the mapping from buffer to screen lines. `DocumentSearch.swift` and `SwitcherSearch.swift` implement in-note search and fuzzy file search.
- `Markdown.swift` handles styling and parsing of Markdown lines. `CodeHighlight.swift` maps fenced-code languages (`CodeLanguage`) to the Tree-sitter grammars: Swift, Python, JavaScript, TypeScript, JSON, Bash, SQL. `WikiLink.swift` handles `[[wikilink]]` parsing and completion, including folder links.
- `GitAutoCommit.swift` wraps the system `git` for the periodic snapshot feature (details in `docs/settings.md`). `SettingsForm.swift` backs the in-app "Edit settings" form.
- Tests are in `Tests/SlateTests`, split by area (`WikiLinkTests`, `GitAutoCommitTests`, `CodeHighlightTests`, `SlateTests`).

## Dependencies

Tree-sitter and its grammars are pinned in `Package.swift`, some to exact revisions chosen because they ship the generated C parser or declare their scanners for SwiftPM. Keep these pins unless you've verified that the replacement builds.

## Release

When the user says "release", follow `AGENTS.md`:

1. Run `swift build -c release`.
2. Install the binary to `~/.local/bin/slate` using the command in `README.md`, and verify that `slate` on PATH resolves to it.
3. Commit the changes.
4. Take the latest GitHub release tag and bump the minor version, resetting the patch to 0 (`v0.1.1` becomes `v0.2.0`).
5. Push the commit and the tag.
6. The tag triggers `.github/workflows/release.yml`, which builds a universal arm64+x86_64 binary. Verify that the release publishes with `slate-macos-universal.zip` attached.

Never commit or push unless the user asks (a "release" request counts).
