# Slate

Slate is a Markdown editor for the macOS terminal. It shows highlighted Markdown source on the current line and renders the surrounding lines. Headings use weight and color within the terminal's fixed text size.

<img src="docs/images/screenshot-1.png" width="816" alt="Slate editing a Markdown note">

<img src="docs/images/screenshot-2.png" width="816" alt="Slate with Swift syntax highlighting">

## Download and install

On macOS 15 or newer, download `slate-macos-universal.zip` from
[GitHub Releases](https://github.com/MrVersano/slate_cli/releases/latest).
The executable supports Apple silicon and Intel Macs. Extract the ZIP, then
run these commands from the directory containing the extracted `slate` file.

```sh
mkdir -p "$HOME/.local/bin"
install -m 755 slate "$HOME/.local/bin/slate"
```

The download is distributed without Apple notarization.

## Build from source

Build from the repository root on macOS using Swift 6.0 or newer from Xcode or the Xcode Command Line Tools. Run `swift package resolve` to fetch Tree-sitter and its language grammars, or let the build resolve them automatically. No environment variables are required. The resulting `slate` executable runs on macOS 15 or newer with the parsers linked in.

```sh
swift build -c release
mkdir -p "$HOME/.local/bin"
install -m 755 "$(swift build -c release --show-bin-path)/slate" "$HOME/.local/bin/slate"
```

## Run

With `~/.local/bin` on your `PATH`, run `slate` in an interactive terminal.

```sh
slate notes.md
slate ~/Documents/notes
slate --help
```

Run `swift run slate notes.md` from the repository root during development. With no path, Slate opens the current folder.

Press Ctrl+O to switch notes, Ctrl+N to create a note, Ctrl+P to open the command palette, and Ctrl+Q to quit. Slate saves edits automatically.

## User guide

- [Notes and navigation](docs/notes.md) covers file search, creating and managing notes, history, and links.
- [Editing Markdown](docs/editing.md) covers formatting, code blocks, list continuation, and find and replace.
- [Keyboard shortcuts](docs/keyboard.md) includes terminal key mappings and Ghostty examples.
- [Settings and automatic Git commits](docs/settings.md) explains configuration and what Git snapshots include.

## Development

`Sources/Slate` contains the Swift CLI and editor. `Sources/Curses` contains the bridge to macOS ncurses. Swift Testing cases live in `Tests/SlateTests`. Use four-space indentation, `UpperCamelCase` for Swift types, and `lowerCamelCase` for functions and properties.

From the repository root, run `swift test --disable-xctest` for the full suite or `swift test --disable-xctest --filter testUndoRedoAndMultilineFormatting` for a single test.

If the Command Line Tools report that `TestingMacros` cannot be found, load the toolchain's copy explicitly. The same command accepts `--filter testUndoRedoAndMultilineFormatting`.

```sh
swift_bin=$(xcrun --find swift)
testing_macro="$(dirname "$swift_bin")/../lib/swift/host/plugins/testing/libTestingMacros.dylib"
swift test --disable-xctest -Xswiftc -load-plugin-library -Xswiftc "$testing_macro"
```
