Install Slate with Homebrew:

```sh
brew install MrVersano/tap/slate
```

Update an existing Homebrew installation:

```sh
brew update && brew upgrade slate
```

This release adds backlinks in folder mode. Press Ctrl+B or choose Backlinks from the command palette to see which notes link to the current note. Search source paths and block text, expand individual mentions with Tab, and press Enter to jump to a mention. The note title shows the number of linking notes.

Backlink previews include the entire paragraph or bullet with its nested items. Long lines wrap, and Page Up/Down scrolls longer blocks. Links use the existing wikilink resolution rules, include unsaved content, and ignore code, incomplete links, and ambiguous targets.

Typing Markdown markers, quotes, or brackets around selected text preserves the selection and supports undo and redo.

Both Apple silicon and Intel Macs running macOS 15 or newer are supported. Homebrew bottles install without compiling Swift.

For manual installation, download `slate-macos-universal.zip`. The ZIP includes license notices and a SHA-256 checksum is provided separately. This build is distributed without Apple notarization.
