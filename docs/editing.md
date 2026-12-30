# Editing Markdown

Slate shows highlighted Markdown source on the current line and renders the surrounding lines. Headings use weight and color within the terminal's fixed text size. Word wrap keeps continuation lines at the original indentation and aligns wrapped list text after the marker. Use **Toggle word wrap** in the command palette to change wrapping for the session, or [edit settings](settings.md) to change the saved default.

## Format text and lines

With text selected, type `*`, `_`, `~`, backticks, `=`, quotes, or a bracket (`()`, `[]`, `{}`, `<>`) to surround it with matching markers. The text stays selected, so typing `*` twice makes `**text**` and typing `~` twice makes `~~text~~`. Ordinary text and the clipboard paste command replace the selection as usual.

Press Ctrl+P, type part of a command name, and press Enter to apply it. Inline formatting wraps your selection. With no selection, it inserts markers and places the cursor between them. Line formatting prefixes the current line or each selected line. **Numbered list** numbers the affected lines starting at 1.

| Command | Markdown |
| --- | --- |
| Bold | `**text**` |
| Italic | `*text*` |
| Inline code | `` `text` `` |
| Strikethrough | `~~text~~` |
| Highlight | `==text==` |
| Bullet list | `- item` |
| Numbered list | `1. item` |
| Heading | `# Heading` |
| Block quote | `> quote` |

Press Enter at the end of a list item to continue at the same indentation. Ordered lists advance to the next number, and task lists start each new item unchecked. Press Enter on an empty item to end the list.

## Work with fenced code

Use backticks or tildes for fences. Add a language tag to the opening fence for syntax highlighting.

| Language | Tags |
| --- | --- |
| Swift | `swift` |
| Python | `python`, `py` |
| JavaScript | `javascript`, `js` |
| TypeScript | `typescript`, `ts` |
| JSON | `json` |
| Bash | `bash`, `sh` |
| SQL | `sql` |

Untagged blocks, unknown tags, and blocks over 256 KiB use the standard code style. With the cursor on a code line and no selection, Ctrl+C copies the block contents without the fences. With a selection, Ctrl+C copies the selected text.

## Find and replace in the current note

Press Ctrl+F for **Find** or Ctrl+T for **Find and replace**, or choose either command from the palette. Type a query to select a match. Use Down and Up to move between matches, wrapping at either end of the note. Press Enter in the Find field to close the panel and place the cursor after the selected match. Press Esc to return to editing.

In Find and replace, press Tab to move between the Find and Replace fields. Press Enter in Replace to change the selected match and advance, or press Ctrl+L from either field to replace all matches in one undoable edit. Leave Replace empty to delete matching text.

Search is case-sensitive by default. Press Ctrl+R in either panel to toggle regular expressions. Regex replacements support numbered capture groups such as `$1` and `$2`.

See [keyboard shortcuts](keyboard.md) for movement, selection, indentation, clipboard, and undo controls.
