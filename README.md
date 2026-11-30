# Slate

Slate is a Markdown editor for the macOS terminal. It shows highlighted Markdown source on the current line and renders the surrounding lines. Headings use weight and color within the terminal's fixed text size.

## Build and install

Build from the repository root on macOS using Swift 6.0 or newer from Xcode or the Xcode Command Line Tools. There are no package dependencies or required environment variables. The resulting `slate` executable runs on macOS 15 or newer using system libraries.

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

A folder opens a fuzzy search for Markdown files, including files in subfolders. A new file path is saved after the first edit. Edits autosave after a brief pause and flush when switching files or quitting.

## Keyboard

| Shortcut | Action |
| --- | --- |
| Ctrl+O | Open the file switcher |
| Ctrl+P | Open the formatting palette |
| Ctrl+Q | Quit |
| Shift+arrows | Select text |
| Ctrl+A | Select all |
| Ctrl+C / Ctrl+X / Ctrl+V | Copy / cut / paste with the macOS clipboard |
| Ctrl+Z / Ctrl+Y | Undo / redo |
| Up / Down, Return, Escape | Navigate, choose, or close a picker |

To use ⌘O and ⌘P, configure your terminal to send hex `0f` and `10` for those shortcuts. The exact mapping controls vary by terminal. Terminal paste also works when the terminal sends bracketed paste.

## Settings

Slate creates `~/.slate.json` on first launch. Set `text_width` to change the document column width (default 76) and `minimum_margin` to change the minimum padding on each side (default 4). Restart Slate to apply changes.

## Development

`Sources/Slate` contains the Swift CLI and editor. `Sources/Curses` contains the bridge to macOS ncurses. Swift Testing cases live in `Tests/SlateTests`. Use four-space indentation, `UpperCamelCase` for Swift types, and `lowerCamelCase` for functions and properties.

From the repository root, run `swift test --disable-xctest` for the full suite or `swift test --disable-xctest --filter testUndoRedoAndMultilineFormatting` for a single test.

If the Command Line Tools report that `TestingMacros` cannot be found, load the toolchain's copy explicitly. The same command accepts `--filter testUndoRedoAndMultilineFormatting`.

```sh
swift_bin=$(xcrun --find swift)
testing_macro="$(dirname "$swift_bin")/../lib/swift/host/plugins/testing/libTestingMacros.dylib"
swift test --disable-xctest -Xswiftc -load-plugin-library -Xswiftc "$testing_macro"
```
