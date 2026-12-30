# Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| Ctrl+F | Find in the current note |
| Ctrl+T | Find and replace in the current note |
| Ctrl+O | Open the file switcher |
| Ctrl+D in the file switcher | Delete the selected note after confirmation |
| Ctrl+Enter | Open the link under the cursor or create a missing wikilink target |
| Click | Place the cursor; clicking a Markdown link also opens it |
| Click and drag | Select text |
| Mouse wheel | Scroll the note three lines at a time; the cursor moves only if it would leave the view |
| Alt+[ | Go back to the previous note |
| Alt+] | Go forward to the next note |
| Command+Shift+[ / Command+Shift+] | Go back / forward when forwarded by the terminal |
| Ctrl+N | Create a Markdown note |
| Ctrl+B | Open backlinks to the current note (folder mode) |
| Ctrl+P | Open the command palette |
| Ctrl+Q | Quit |
| Home / End | Jump to the start or end of the line |
| Page Up / Page Down | Move by one screen |
| Shift+Home / End | Extend the selection to the start or end of the line |
| Shift+arrows | Select text |
| Tab | Indent the current line by four spaces |
| Shift+Tab | Unindent the current line by up to four spaces or one leading tab |
| Option+Left / Right | Jump by word. Add Shift to extend the selection |
| Command+Left / Right | Jump to the start or end of the line. Add Shift to extend the selection |
| Command+Up / Down | Jump to the start or end of the document. Add Shift to extend the selection |
| Option+Up / Down | Move the current line or selected lines up or down |
| Command+Backspace / Ctrl+U | Delete the current line |
| Option+Backspace / Ctrl+W | Delete the previous word or the selection |
| Home / Ctrl+A / Ctrl+E | Jump to the start or end of the line |
| Ctrl+G | Select all text in the note |
| Command+C / Command+X / Command+V | Copy / cut / paste with the macOS clipboard when forwarded by the terminal |
| Ctrl+C / Ctrl+X / Ctrl+V | Copy / cut / paste with the macOS clipboard; pasting Finder files inserts file links. Ctrl+C with no selection inside a fenced code block copies all its code. |
| Command+Z / Ctrl+Z | Undo (Command+Z requires terminal forwarding) |
| Command+Shift+Z / Ctrl+Shift+Z / Ctrl+Y | Redo (shifted shortcuts require terminal forwarding) |
| Up / Down, Return, Escape | Navigate, choose, or close a picker |
| Ctrl+R in Find or Find and replace | Toggle regular expressions |
| Tab in Find and replace | Switch between Find and Replace |
| Ctrl+L in Find and replace | Replace all matches |

Your terminal's normal Command+V paste also works when it sends bracketed paste. Terminals that handle Command+C or Command+X themselves need a key mapping to forward those shortcuts to Slate. Use Ctrl+C and Ctrl+X for the Slate selection with the stock Terminal profile.

Ghostty's default Command+Left and Command+Right send the same bytes as Ctrl+A and Ctrl+E. Slate uses those bytes for line jumps, so Ctrl+A moves to the start of the line and Select All is bound to Ctrl+G.

## Terminal key mappings

If your terminal provides custom key mappings, use these sequences for shortcuts it does not forward by default. In the table, `Esc` means byte `1b`. The remaining characters are literal.

| Keys | Send |
| --- | --- |
| Command+C / X / V | Hex `03` / `18` / `16` |
| Command+Z | Hex `1a` or Esc `[122;9u` |
| Command+Shift+Z | Hex `19` or Esc `[122;10u` |
| Ctrl+Shift+Z | Hex `19` or Esc `[122;6u` |
| Command+O / P | Hex `0f` / `10` |
| Ctrl+Enter | Esc `[13;5u` |
| Alt+[ / Alt+] | Esc `[` / Esc `]` |
| Command+Shift+[ / Command+Shift+] | Esc `[91;10u` / Esc `[93;10u` |
| Command+Backspace | Hex `15` |
| Option+Backspace | Hex `17` |
| Option+Left / Right | Esc `[1;3D` / Esc `[1;3C` |
| Shift+Option+Left / Right | Esc `[1;4D` / Esc `[1;4C` |
| Option+Up / Down | Esc `[1;3A` / Esc `[1;3B` |
| Command+Left / Right | Esc `[1;9D` / Esc `[1;9C` |
| Shift+Command+Left / Right | Esc `[1;10D` / Esc `[1;10C` |
| Command+Up / Down | Esc `[1;9A` / Esc `[1;9B` |
| Shift+Command+Up / Down | Esc `[1;10A` / Esc `[1;10B` |

On macOS, Option+[ may type a curly quotation mark. To use Command+Shift+[ and Command+Shift+] in Ghostty, add these lines to your Ghostty configuration and reload it. These bindings override any Ghostty tab shortcuts assigned to the same keys.

```ini
keybind = cmd+shift+bracket_left=csi:91;10u
keybind = cmd+shift+bracket_right=csi:93;10u
```

If Ghostty sends plain Enter for Ctrl+Enter, add `keybind = ctrl+enter=csi:13;5u` to your Ghostty configuration and reload it.

To forward Command+Shift+Z for redo in Ghostty, add `keybind = cmd+shift+z=csi:122;10u` and reload the configuration. Ctrl+Y also works without a custom mapping.

[Ghostty keybindings documentation](https://ghostty.org/docs/config/keybind)
