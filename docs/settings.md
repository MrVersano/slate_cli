# Settings and automatic Git commits

## Edit settings

Press Ctrl+P and choose **Edit settings**. Use Up, Down, or Tab to move between fields, Left and Right to adjust values, or digits and Backspace to edit numbers. Select **Save** and press Enter to apply changes immediately. Press Esc to discard the draft. To reset the form values, select **Restore defaults**, press Enter, then select **Save**.

Slate creates `~/.slate.json` on first launch. You can edit the JSON directly and restart Slate to apply the changes. Omitted settings use their defaults.

| Setting | JSON key | Default | Accepted values |
| --- | --- | --- | --- |
| Text width | `text_width` | `76` | 20–240 terminal columns |
| Minimum margin | `minimum_margin` | `4` | 0–24 columns per side when the terminal is wide enough |
| Word wrap | `word_wrap` | `true` | `true` or `false` |
| Switcher sort | `switcher_sort` | `"modified"` | `"modified"` or `"alphabetical"` |
| Git commit interval (minutes) | `git_auto_commit_minutes` | `5` | Positive whole minutes |

The switcher sort applies before you type a query. **Recently modified** shows the newest changes first and breaks ties by relative path. **Alphabetical** sorts by relative path, ignoring case.

## Automatic Git commits

Launch Slate with a folder, then press Ctrl+P and choose **Enable automatic Git commits**. Slate remembers the choice for that folder in `git_auto_commit_folders` in `~/.slate.json`. It uses Git from your PATH and initializes a repository if needed. For an existing repository, launch Slate at its root. Git uses your configured commit identity.

Slate checks for changes every five minutes by default while it is running. If there are changes to commit, it creates a local commit on the current branch with the message `Slate: automatic snapshot`. The first snapshot can include files already present when you enabled the feature. Snapshots include changes made outside Slate, deletions, and non-Markdown files. Git ignore rules apply to untracked files.

Slate pauses automatic commits while files are staged, a Git operation is in progress, or HEAD is detached. It checks again at the next interval. Change **Git commit interval (minutes)** in **Edit settings** to apply a new interval immediately. Choose **Disable automatic Git commits** in the palette to stop future checks for the folder.
