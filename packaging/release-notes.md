Install Slate with Homebrew:

```sh
brew install MrVersano/tap/slate
```

Update an existing Homebrew installation:

```sh
brew update && brew upgrade slate
```

This release adds note deletion directly from the quick switcher. Select a note and press Ctrl+D, then Enter to move it to macOS Trash. Press Esc to cancel and keep your search and selection. Create and delete shortcut hints now appear at the bottom alongside the other shortcuts.

Redo now supports Command+Shift+Z and Ctrl+Shift+Z when forwarded by the terminal, alongside Ctrl+Y. See the keyboard guide for Ghostty mappings. Automated tests cover redo history and the terminal editing flow.

This patch release also includes the changes from v0.6.0, whose publication was blocked by GitHub-hosted runner capacity before any build steps ran.

Both Apple silicon and Intel Macs running macOS 15 or newer are supported. Homebrew bottles install without compiling Swift.

For manual installation, download `slate-macos-universal.zip`. The ZIP includes license notices and a SHA-256 checksum is provided separately. This build is distributed without Apple notarization.
