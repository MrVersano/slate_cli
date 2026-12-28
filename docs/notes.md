# Notes and navigation

## Open and save notes

Run `slate path/to/note.md` to open a UTF-8 file, or `slate path/to/folder` to start in the file switcher. Running `slate` without a path opens the current folder. Use `slate -- -notes.md` if your path starts with a dash.

The folder you launch with is the root for the switcher and new notes. If you launch Slate with a file, its containing folder is the root.

Slate saves edits after a brief pause and flushes pending edits before switching notes or quitting. If you open a path that doesn't exist, Slate writes the file after the first edit. If a file changes on disk while you are editing it, Slate reports that it changed and protects the version on disk.

## Find and switch notes

Press Ctrl+O to open the file switcher. It scans the root and its subfolders for `.md`, `.markdown`, and `.mdown` files, skipping names that begin with a dot. With an empty query, files are listed by most recently modified by default. You can change the order in [settings](settings.md).

Type part of a relative path or its filename to fuzzy-search. You can also type a phrase from the note. Content search matches a literal phrase within a single line, ignoring case, and shows a preview of the first matching line. Use Up and Down to select a result and Enter to open it. Press Esc to return to an open note.

## Create, rename, and delete notes

| Task | Steps |
| --- | --- |
| Create | Press Ctrl+N, enter a name, and press Enter to create a blank `.md` file in the root. From the switcher, type the name and press Ctrl+N to create it directly. |
| Rename | Press Ctrl+P and choose **Rename file**. Enter a new name without the extension and press Enter. The file keeps its folder and extension. |
| Delete | In the switcher, select a note and press Ctrl+D, then Enter to move it to the macOS Trash. Or press Ctrl+P and choose **Delete file**, then press Enter to move the file to the macOS Trash and return to the switcher. |

Press Esc to cancel a prompt. Create and rename reject names that would overwrite an existing file.

## Follow links

For a Markdown link such as `[Reference](https://example.com)`, place the cursor inside it and press Ctrl+Enter. You can also click it in a terminal with mouse reporting. macOS opens the destination in the associated app. Relative destinations are resolved from the current file.

When you launch Slate with a **folder**, type `[[` to start a wikilink. Type part of a note name to narrow the suggestions, use Up or Down to select one, and press Enter or Tab to insert it. Press Esc to dismiss suggestions and keep typing. You can also enter a link directly, for example `[[Meeting notes]]` or `[[Projects/Plan]]`.

Place the cursor inside a completed wikilink and press Ctrl+Enter to open it in Slate. Use a path relative to the launch folder and include the extension if the name is ambiguous. Following a link to a missing note creates a blank file, with `.md` as the default extension. For a target in a subfolder, that folder must already exist. Wikilink brackets are visible while the cursor is inside the link.

## Revisit notes

Alt+[ and Alt+] move back and forward through notes visited in the current session. Command+Shift+[ and Command+Shift+] also work with [terminal forwarding](keyboard.md#terminal-key-mappings). In the command palette, choose **Go back to previous note** or **Go forward to next note**. After going back, opening a different note or creating a note clears forward history.
