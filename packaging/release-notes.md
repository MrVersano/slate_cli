Install Slate with Homebrew:

```sh
brew install MrVersano/tap/slate
```

Update an existing Homebrew installation:

```sh
brew update && brew upgrade slate
```

This release adds `slate --version`, the MIT license, and automatic Homebrew packaging. Both Apple silicon and Intel Macs running macOS 15 or newer are supported. Homebrew bottles install without compiling Swift.

For manual installation, download `slate-macos-universal.zip`. The ZIP includes license notices and a SHA-256 checksum is provided separately. This build is distributed without Apple notarization.

If you previously installed to `~/.local/bin/slate`, follow the migration instructions in the README so the old executable does not shadow Homebrew's version. Quit and reopen Slate after updating.
