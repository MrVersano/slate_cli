# Slate

Slate is a Markdown editor for the macOS terminal. It shows highlighted Markdown source on the current line and renders the surrounding lines. Headings use weight and color within the terminal's fixed text size.

Wrap text in `==` on both sides to highlight it, as in `==important==`. Use **Highlight** in the Ctrl+P command palette to add the markers.

Fenced code blocks use syntax highlighting when the opening fence names Swift (`swift`), Python (`python` or `py`), JavaScript (`javascript` or `js`), TypeScript (`typescript` or `ts`), JSON (`json`), Bash (`bash` or `sh`), or SQL (`sql`). Untagged blocks, unknown tags, and blocks over 256 KiB use the standard code style.

## Build and install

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

A folder opens the quick switcher, which fuzzy-searches Markdown filenames and finds case-insensitive literal phrases in their contents, including files in subfolders. Content matches show the first matching line beneath the filename. A new file path is saved after the first edit. Edits autosave after a brief pause and flush when switching files or quitting.

Press Ctrl+N, enter a name without an extension, and press Enter to create and open a blank `.md` note. Slate saves it in the folder you launched with, or beside the file you launched with. Press Esc to cancel.

In the file switcher, type a name and press Ctrl+N to create the note directly. Enter opens the selected search result.

Alt+[ and Alt+] move back and forward through notes visited in the current session when your terminal forwards those shortcuts. Command+Shift+[ and Command+Shift+] also work with terminal forwarding. You can also press Ctrl+P and choose **Go back to previous note** or **Go forward to next note**. Opening a different note from the switcher or creating a note clears forward history.

When Slate opens a folder, type `[[` to start a wikilink. Continue typing to fuzzy-search note names, use Up or Down to select a match, and press Enter or Tab to insert the link. Esc dismisses suggestions. You can also type a link directly, such as `[[Meeting notes]]` or `[[Projects/Plan]]`. Use a path relative to the opened folder and include the extension when needed to distinguish notes with the same name.

Slate shows wikilinks as link text and reveals the double brackets while the cursor is inside the link. Press Ctrl+Enter with the cursor inside a wikilink to open its target in Slate. If the target is missing, Slate creates and opens a blank note. Slate uses `.md` by default and can create notes in existing subfolders.

To rename the current file, press Ctrl+P and choose **Rename file**. Type the new name without its extension and press Enter. The file keeps its folder and extension.

To delete the current file, press Ctrl+P and choose **Delete file**. Press Enter again to move it to the macOS Trash and return to the file switcher, or press Esc to cancel.

## Automatic Git commits

When Slate opens a folder, press Ctrl+P and choose **Enable automatic Git commits**. Slate remembers this choice for that folder. It uses the Git executable on your PATH and initializes a repository if needed. If the folder belongs to an existing repository, open the repository root. Git uses your configured commit identity.

While Slate is running, it checks for changes every five minutes. The first commit can include files already in the folder. Later commits also include changes made outside Slate and changes to non-Markdown files. Git ignore rules apply to untracked files. Commits stay on the current local branch. Slate pauses automatic commits while there are staged changes, a Git operation is in progress, or HEAD is detached.

Set `"git_auto_commit_minutes"` in `~/.slate.json` to a positive whole number to change the interval, or change **Git commit interval** under **Edit settings** to apply it immediately. Choose **Disable automatic Git commits** in the palette to stop future checks.

## Find and replace

Press Ctrl+F to find text in the current note or Ctrl+T to find and replace. Both commands are also available in the command palette. Type a query to select a match. Use Down for the next match and Up for the previous one. Navigation wraps at either end of the note. Press Enter in the Find field to close the panel and place the cursor after the selected match.

In Find and replace, press Tab to move between the Find and Replace fields. Press Enter in the Replace field to replace the selected match and advance, or Ctrl+L from either field to replace all matches in one undoable edit. Leave the replacement empty to delete matching text.

Press Enter at the end of a Markdown list item to continue the list at the same indentation. Ordered lists advance to the next number, and task lists start each new item unchecked. Press Enter on an empty item to end the list.

Search is case-sensitive. Press Ctrl+R in either panel to toggle regular expressions. Regex replacements support numbered capture groups such as `$1` and `$2`. Press Esc to close the panel and return to the note.

## Keyboard

| Shortcut | Action |
| --- | --- |
| Ctrl+F | Find in the current note |
| Ctrl+T | Find and replace in the current note |
| Ctrl+O | Open the file switcher |
| Ctrl+Enter | Open the link under the cursor or create a missing wikilink target |
| Left click on a link | Open the link in a terminal with mouse reporting |
| Alt+[ | Go back to the previous note |
| Alt+] | Go forward to the next note |
| Command+Shift+[ / Command+Shift+] | Go back / forward when forwarded by the terminal |
| Ctrl+N | Create a Markdown note |
| Ctrl+P | Open the command palette |
| Ctrl+Q | Quit |
| Shift+arrows | Select text |
| Tab | Indent the current line by four spaces |
| Shift+Tab | Unindent the current line by up to four spaces or one leading tab |
| Option+Left / Right | Jump by word. Add Shift to extend the selection |
| Command+Left / Right | Jump to the start or end of the line. Add Shift to extend the selection |
| Command+Up / Down | Jump to the start or end of the document. Add Shift to extend the selection |
| Option+Up / Down | Move the current line or selected lines up or down |
| Command+Backspace / Ctrl+U | Delete the current line |
| Option+Backspace / Ctrl+W | Delete the previous word or the selection |
| Ctrl+A / Ctrl+E | Jump to the start or end of the line |
| Ctrl+G | Select all |
| Command+C / Command+X / Command+V | Copy / cut / paste with the macOS clipboard when forwarded by the terminal |
| Ctrl+C / Ctrl+X / Ctrl+V | Copy / cut / paste with the macOS clipboard. Ctrl+C with no selection inside a fenced code block copies all its code. |
| Command+Z / Ctrl+Z | Undo (Command+Z requires terminal forwarding) |
| Ctrl+Y | Redo |
| Up / Down, Return, Escape | Navigate, choose, or close a picker |

Your terminal's normal Command+V paste also works when it sends bracketed paste. Terminals that handle Command+C or Command+X themselves need a key mapping to forward those shortcuts to Slate. Use Ctrl+C and Ctrl+X for the Slate selection with the stock Terminal profile.

Ghostty's default Command+Left and Command+Right send the same bytes as Ctrl+A and Ctrl+E. Slate uses those bytes for line jumps and binds Select All to Ctrl+G.

If your terminal provides custom key mappings, use these sequences for shortcuts it does not forward by default. In the table, `Esc` means byte `1b`. The remaining characters are literal.

| Keys | Send |
| --- | --- |
| Command+C / X / V | Hex `03` / `18` / `16` |
| Command+Z | Hex `1a` or Esc `[122;9u` |
| Command+O / P | Hex `0f` / `10` |
| Ctrl+Enter | Esc `[13;5u` |
| Alt+[ / Alt+] | Esc `[` / Esc `]` |
| Command+Shift+[ / Command+Shift+] | Esc `[91;10u` / Esc `[93;10u` |
| Command+Backspace | Hex `15` |
| Option+Backspace | Hex `17` |
| Option+Left / Right | Esc `[1;3D` / Esc `[1;3C` |
| Shift+Option+Left / Right | Esc `[1;4D` / Esc `[1;4C` |
| Option+Up / Down | Esc `[1;3A` / Esc `[1;3B` |
| Command+Left / Right | Esc `[1;9D` / Esc `[1;9C` |
| Shift+Command+Left / Right | Esc `[1;10D` / Esc `[1;10C` |
| Command+Up / Down | Esc `[1;9A` / Esc `[1;9B` |
| Shift+Command+Up / Down | Esc `[1;10A` / Esc `[1;10B` |

On macOS, Option+[ may type a curly quotation mark. To use Command+Shift+[ and Command+Shift+] in Ghostty, add these lines to your Ghostty configuration and reload it. These bindings override any Ghostty tab shortcuts assigned to the same keys.

```ini
keybind = cmd+shift+bracket_left=csi:91;10u
keybind = cmd+shift+bracket_right=csi:93;10u
```

[Ghostty keybindings documentation](https://ghostty.org/docs/config/keybind)

If Ghostty sends plain Enter for Ctrl+Enter, add `keybind = ctrl+enter=csi:13;5u` to your Ghostty configuration and reload it.

## Settings

Press Ctrl+P and choose **Edit settings**. Use Up, Down, or Tab to move, Left and Right to adjust values, or digits and Backspace to edit numbers. Select **Save** and press Enter to apply changes immediately, or press Esc to discard the draft. Select **Restore defaults** and press Enter to reset the form values, then select **Save** to apply them.

Slate creates `~/.slate.json` on first launch. Set `text_width` to change the document column width (default 76) and `minimum_margin` to change the minimum padding on each side (default 4). Set `word_wrap` to `false` to disable the default word wrapping. Restart Slate to apply changes made directly in the file.

With an empty query, the quick switcher shows the most recently modified files first (`"switcher_sort": "modified"`). Set `"switcher_sort": "alphabetical"` to sort by relative path, ignoring case. Files with the same modification time also sort alphabetically.

Press Ctrl+P and choose **Toggle word wrap** to change wrapping for the current session. Wrapped lines continue at their original indentation. List items continue beneath the text after the bullet or number. Wrapping leaves the Markdown file unchanged.

## Development

`Sources/Slate` contains the Swift CLI and editor. `Sources/Curses` contains the bridge to macOS ncurses. Swift Testing cases live in `Tests/SlateTests`. Use four-space indentation, `UpperCamelCase` for Swift types, and `lowerCamelCase` for functions and properties.

From the repository root, run `swift test --disable-xctest` for the full suite or `swift test --disable-xctest --filter testUndoRedoAndMultilineFormatting` for a single test.

If the Command Line Tools report that `TestingMacros` cannot be found, load the toolchain's copy explicitly. The same command accepts `--filter testUndoRedoAndMultilineFormatting`.

```sh
swift_bin=$(xcrun --find swift)
testing_macro="$(dirname "$swift_bin")/../lib/swift/host/plugins/testing/libTestingMacros.dylib"
swift test --disable-xctest -Xswiftc -load-plugin-library -Xswiftc "$testing_macro"
```
