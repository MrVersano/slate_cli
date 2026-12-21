# Slate

Slate is a Markdown editor for the macOS terminal. It shows highlighted Markdown source on the current line and renders the surrounding lines. Headings use weight and color within the terminal's fixed text size.

<img src="docs/images/screenshot-1.png" width="816" alt="Slate editing a Markdown note">

<img src="docs/images/screenshot-2.png" width="816" alt="Slate with Swift syntax highlighting">

## Download and install

The recommended installation method is [Homebrew](https://brew.sh) on macOS 15 or newer:

```sh
brew install MrVersano/tap/slate
slate --version
```

Prebuilt Homebrew packages support Apple silicon and Intel Macs. Swift is only required when explicitly building from source.

To update, quit Slate, run the following command, then reopen it:

```sh
brew update && brew upgrade slate
```

To uninstall, run `brew uninstall slate`. Your notes and `~/.slate.json` settings remain on disk.

### Switch from a manual installation

If you installed using the commands below, back up the old executable before installing with Homebrew:

```sh
if [ -f "$HOME/.local/bin/slate" ]; then
    mv -i "$HOME/.local/bin/slate" "$HOME/.local/bin/slate.manual-backup"
fi
brew install MrVersano/tap/slate
hash -r
command -v slate
slate --version
```

`command -v slate` should show Homebrew's executable, normally `/opt/homebrew/bin/slate` on Apple silicon or `/usr/local/bin/slate` on Intel. If it shows another copy, check your `PATH` and move that older copy aside. The backup can be restored if you switch back to manual installation.

### Manual installation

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
slate --version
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

Release packaging and Homebrew templates live in `scripts/` and `packaging/`. From the repository root, run `python3 -m unittest discover -s Tests/Packaging` for the packaging tests. After building, run `ruby scripts/smoke_test.rb "$(swift build -c release --show-bin-path)/slate"` to verify that the actual editor can open, edit, save, and quit in a pseudo-terminal with isolated settings. These checks require Python 3 and Ruby; both are available on the GitHub macOS runners.

See [Release and Homebrew maintenance](docs/releases.md) for publishing, tap credentials, retrying a package update, and preparation for Homebrew core.

## License

Slate is distributed under the [MIT license](LICENSE). Release ZIPs and Homebrew packages include license notices for the bundled Tree-sitter parsers.
