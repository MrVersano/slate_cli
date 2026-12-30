# Release and Homebrew maintenance

The public tap is [MrVersano/homebrew-tap](https://github.com/MrVersano/homebrew-tap). The formula template in `packaging/homebrew/slate.rb.in` builds from a versioned source archive using the committed `Package.resolved`; it fails rather than resolving a different dependency set. The generated formula includes macOS 15 bottles for both Apple silicon and Intel. Homebrew uses those bottles on compatible newer macOS versions as well.

## Publish a release

From the repository root:

1. Check the latest GitHub release. Increment the patch version for small features and fixes, or the minor version for larger features, as specified in `AGENTS.md`.
2. Update `SlateCLI.version` in `Sources/Slate/CLI.swift` to match the new version. Update `packaging/release-notes.md` for the changes being shipped.
3. Run `swift test --disable-xctest`, `python3 -m unittest discover -s Tests/Packaging`, and `swift build -c release`. Run `ruby scripts/smoke_test.rb "$(swift build -c release --show-bin-path)/slate" VERSION` with the numeric version.
4. Install locally using the README's source installation command and verify `command -v slate` and `slate --version`.
5. Commit the changes, push the release commit, then push its matching `vVERSION` tag. Do not move a published tag or replace release archives.
6. Watch the Release workflow. It tests the app, verifies the universal executable, builds and tests native Homebrew bottles on macOS 15 Apple silicon and Intel, and publishes the release only after both pass. The published `slate.rb` contains verified checksums for the source archive and both bottles.
7. Confirm the tap update and its CI pass. Confirm the release has `slate-macos-universal.zip`, its checksum, `slate.rb`, and both bottle archives.

The release's tag must match the executable's `--version` output. Dependencies remain pinned by `Package.resolved`. ZIPs and Homebrew packages include third-party license notices. The source formula remains available for `brew install --build-from-source MrVersano/tap/slate`.

## Tap access and recovery

The `HOMEBREW_TAP_DEPLOY_KEY` Actions secret in `slate_cli` contains an SSH private key. Its public key is a write-enabled deploy key on `homebrew-tap`, so it cannot write to other repositories. The checkout action configures GitHub's SSH host key. Keep the private key out of Git and logs.

To rotate it, generate a dedicated Ed25519 key, add the public key under the tap repository's Deploy keys with write access, and replace the source repository's Actions secret with the private key. Remove the old public key after verifying the new credential works.

If publishing succeeds but updating the tap fails, fix the credential or Git problem and run:

```sh
gh workflow run homebrew.yml --repo MrVersano/slate_cli -f tag=vVERSION
```

This downloads the already-published formula instead of rebuilding or replacing artifacts. Updating the same version twice is harmless, and retrying an older version cannot downgrade a newer formula. Tap updates are serialized. A failed tap job marks the release workflow as failed and is visible in GitHub Actions.

If a pre-publication build fails, fix the issue and create a fresh release commit and tag; do not retarget an existing tag. Choose the next version according to the size of the changes, as specified in `AGENTS.md`.

## Homebrew core preparation

The tap already uses a source-building formula, prebuilt bottles, a functional terminal editing test, an explicit MIT license, and locked dependencies. A future submission should also audit dependency vendoring and run Homebrew's current `brew audit --new` checks against its supported CI matrix. Slate is macOS-only, so the formula declares that restriction.

The official acceptance policy additionally requires public interest and project age. At the initial tap launch, Slate is below those thresholds. Track the [current acceptance policy](https://docs.brew.sh/Package-Acceptance-Policy) before submitting. Homebrew maintainers decide acceptance; a working third-party tap remains available independently.
