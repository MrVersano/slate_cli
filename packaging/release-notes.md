Install Slate with Homebrew:

```sh
brew install MrVersano/tap/slate
```

Update an existing Homebrew installation:

```sh
brew update && brew upgrade slate
```

This release preserves selected text when you type Markdown markers, quotes, or brackets. Type `*` twice to make `**text**`, `~` twice to make `~~text~~`, or a bracket to surround the selection with its matching pair. The inner text stays selected so you can add more markers. Wrapping supports undo and redo.

Both Apple silicon and Intel Macs running macOS 15 or newer are supported. Homebrew bottles install without compiling Swift.

For manual installation, download `slate-macos-universal.zip`. The ZIP includes license notices and a SHA-256 checksum is provided separately. This build is distributed without Apple notarization.
