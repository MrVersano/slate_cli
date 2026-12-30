# Repository Guidelines

## Project Structure and Module Organization

This directory currently contains only this guide. As you add the first modules, group files by feature or responsibility and document where to find source code, tests, and assets. Follow the chosen framework's directory layout when it provides one. Keep generated build output and local dependencies out of version control.

## Build, Test, and Development Commands

When you introduce a build system, document the commands for installing dependencies, running locally, building, and testing. State which directory to run each command from and list any required tools or environment variables. Use the project's dependency manifest or task runner as the source of truth for command names.

## Release

When the user says “release,” run `swift build -c release` from the repository root, install the resulting `slate` executable to `~/.local/bin/slate` using the install command in README.md, and verify that the global `slate` command resolves to the updated executable. Commit the changes included in the release. Check the latest GitHub release tag. For small features and bug fixes, increment its patch version (for example, `v0.7.0` becomes `v0.7.1`). For larger features, increment its minor version and reset the patch version to zero (for example, `v0.7.1` becomes `v0.8.0`). Push the release commit and tag to GitHub. The tag triggers the Release workflow. Verify that GitHub publishes the release with `slate-macos-universal.zip` attached.

## Coding Style and Naming

Use the formatter and linter configured for the language you introduce. Document indentation and naming conventions when the first source files establish them. Choose names that describe each module's responsibility and keep formatting changes focused on the files you edit.

## Testing Guidelines

Add tests for new behavior and regression tests for bug fixes. Follow the selected framework's file naming and discovery conventions. Once a test suite exists, document how to run a single test and the full suite. Record a coverage threshold if the project adopts one.

## Commits and Pull Requests

Use a short, imperative commit subject and group related changes together. In pull requests, describe what changed, why, and how you verified it. Link related issues when available and include screenshots for visible interface changes. Call out setup or configuration changes that reviewers need to reproduce your results.
