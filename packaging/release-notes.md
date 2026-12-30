Install Slate with Homebrew:

```sh
brew install MrVersano/tap/slate
```

Update an existing Homebrew installation:

```sh
brew update && brew upgrade slate
```

The quick switcher now prioritizes note title matches, including fuzzy matches, over matches found only in note contents.

Content searches run in the background so typing stays responsive. Title results appear immediately, followed by content matches. Superseded searches are discarded, and the selected note stays selected when results arrive.

Both Apple silicon and Intel Macs running macOS 15 or newer are supported. Homebrew bottles install without compiling Swift.

For manual installation, download `slate-macos-universal.zip`. The ZIP includes license notices and a SHA-256 checksum is provided separately. This build is distributed without Apple notarization.
