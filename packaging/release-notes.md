Install Slate with Homebrew:

```sh
brew install MrVersano/tap/slate
```

Update an existing Homebrew installation:

```sh
brew update && brew upgrade slate
```

This release adds local file links. Type `@` to browse paths anywhere on your Mac, or copy files and folders in Finder and paste them with Ctrl+V. Click a link or press Ctrl+Enter to open it in its default macOS app.

Ghostty and Kitty now display previews for local Markdown images on their own line. Image selection and Finder paste insert image Markdown automatically. Previews fill the note width and scroll with the document; link text is hidden until the keyboard cursor is on the image line. Other terminals retain the normal link display.

Both Apple silicon and Intel Macs running macOS 15 or newer are supported. Homebrew bottles install without compiling Swift.

For manual installation, download `slate-macos-universal.zip`. The ZIP includes license notices and a SHA-256 checksum is provided separately. This build is distributed without Apple notarization.
