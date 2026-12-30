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

## Backlinks

In folder mode, press Ctrl+B or choose **Backlinks** from Ctrl+P to see notes linking to the current note. The title’s `↩` count shows the number of linking notes, including the current note if it links to itself.

Results show the source path and mention count. The selected result previews the entire paragraph, or a bullet with all its nested items, preserving indentation and highlighting the link. Long lines wrap; Page Up/Down scrolls long blocks. Type to search source names or full block text. Use Up/Down to select, Tab to expand or collapse a note’s individual mentions, and Enter to jump to the selected mention. Esc closes the picker. Use note history to return.

Backlinks use the same resolution rules as wikilinks. Incomplete links, escaped links, code, ambiguous targets, and unlinked prose do not count. Opening the picker refreshes links from disk and includes the open note’s unsaved content. The title count refreshes when changing notes or editing; reopen the picker to pick up external file changes.

## Revisit notes

Alt+[ and Alt+] move back and forward through notes visited in the current session. Command+Shift+[ and Command+Shift+] also work with [terminal forwarding](keyboard.md#terminal-key-mappings). In the command palette, choose **Go back to previous note** or **Go forward to next note**. After going back, opening a different note or creating a note clears forward history.

Type `@` to browse local files, starting in your home directory. Keep typing an absolute path (`@/Users/…`), a home path (`@~/…`), or a path relative to the current note (`@./…`). Suggestions update as you type; use Up/Down to select and Tab or Enter to accept. Selecting a directory continues browsing, and selecting a file inserts a Markdown link with an absolute `file://` URL. Escape dismisses suggestions. Paths with spaces are supported.

Click the resulting link or place the cursor inside it and press Ctrl+Enter to open the file in its default macOS app. Local file links work in both folder and single-file mode. The linked file must be available at the stored path on the machine opening the note.

You can also copy files or folders in Finder and press Ctrl+V in Slate to insert full Markdown file links. Copying several items inserts one link per line. Ordinary text still pastes as text. The links point to the original files; pasting does not copy them into the note folder.

### Image previews

In Ghostty and Kitty, Slate displays local Markdown images on their own line (`![description](path)`) with a preview below the link. Selecting an image with `@` or pasting an image file copied in Finder inserts this image syntax. Add a newline after an inserted image to put following text below its preview. Relative image paths resolve from the note’s directory; absolute `file://` URLs also work. Click the preview or link, or press Ctrl+Enter inside the link, to open the original in its default app.

Previews fill the configured note width and preserve the image’s proportions, scrolling with the note. The filename and Markdown link text are hidden until the keyboard cursor is on the image line. Slate uses macOS image decoding for PNG, JPEG, GIF, WebP, HEIC, TIFF, and BMP; animated images show their first frame. Files larger than 20 MB, missing or unsupported images, remote URLs, images within prose, and images in code blocks retain their link display. Other terminals and tmux sessions also show links without previews.
