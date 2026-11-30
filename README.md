# Slate

Slate is a Markdown editor for the macOS terminal. It shows highlighted Markdown source on the current line and renders the surrounding lines. Headings use weight and color within the terminal's fixed text size.

## Run

Use Python 3.10 or newer in an interactive terminal.

```sh
python3 -m slate notes.md
python3 -m slate ~/Documents/notes
```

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
