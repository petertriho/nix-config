# cheatsheet

A Claude Code plugin that shows the key bindings in a sidebar. The look follows
[tmux-cheatsheet](https://github.com/james1236/tmux-cheatsheet).

## What it shows

- `/cheatsheet` or `ctrl+x g` opens the pane and gives it the focus. The same
  command or chord closes it. `Esc` also closes it.
- The everyday keys show by default, grouped by task: Prompt, Session, View,
  Panes, Transcript, Editing, Vim, and Commands.
- Keys in the pane:
  - `m` shows or hides the rare keys. Their descriptions are gray. A gray key
    is a second way to do what the row above it describes. The keys of dialogs,
    lists, and pickers come last.
  - `l` changes between a grid and one column. It shows only when the pane has
    room for two columns, from about 80 columns.
  - The plugin remembers both choices.
- The Vim sections show only when `editorMode` is `vim`.
- The notation is the notation of tmux: `C-` is Ctrl, `M-` is Alt, and `S-` is
  Shift. `C-x C-k` is a chord.
- The last row shows the Claude Code version of the default keys.

The built-in help on `?` does not change.

## How it gets the data

- `hooks/defaults.ts` has a copy of the default keys of Claude Code 2.1.353.
  Claude Code has no API that gives them to a plugin.
- Each open reads `~/.claude/keybindings.json`, or the file in
  `CLAUDE_CONFIG_DIR`. The entries change the defaults as in Claude Code: a
  later entry wins, and `null` removes a key.
  - A `command:<name>` key shows in Commands.
  - Another key shows on the row of its action. If the context of the key has
    no such row, the key is a rare key of that context.
  - An action that the plugin does not know shows its name in italics.
- When the file is broken, the sheet shows the defaults and one red line with
  the error. The debug log has the same error.
- The sheet does not show the hotkeys of other plugins.
- The plugin has no `tool.call` hook. Claude Code turns off code mode in a
  session that loads a plugin with such a hook.

## Files

| File | Purpose |
| --- | --- |
| `hooks/register.tsx` | Hooks: the command, the chord, and the pane. Reads the file and the saved choices. |
| `hooks/defaults.ts` | The default keys of one Claude Code version. |
| `hooks/rows.ts` | The sections, the rows, and the descriptions. |
| `hooks/bindings.ts` | Merges the keys and builds the rows of the sheet. |
| `hooks/layout.ts` | Puts the rows in columns that fit the pane. |
| `hooks/views.tsx` | Draws the pane. |
| `hooks/theme.ts` | Section colors and text width. |
| `types/index.d.ts` | The state contract. |
| `tests/` | Tests for the table, the merge, the layout, and the hooks. |

## Change the chord

1. Change `CHORD` in `hooks/rows.ts`. The sheet shows this value.
2. Change the key of the `ui.key` hook in `hooks/register.tsx` to the same
   value. Claude Code reads this value from the source, so it must be a literal.

If `keybindings.json` binds the same chord, Claude Code uses that entry, and the
sheet hides the row of the chord.

## Refresh the default keys

Do this when a new Claude Code version changes its default keys.

1. Start an interactive session with an empty config folder:
   `CLAUDE_CONFIG_DIR=$(mktemp -d) claude`.
2. Run `/keybindings`. Claude Code writes a `keybindings.json` with all the
   default keys to that folder.
3. Replace `TEMPLATE` in `hooks/defaults.ts` with the `bindings` of that file.
4. Compare the result with the Available Actions table of the
   `keybindings-help` skill. Put the keys that only the table has in `OMITTED`.
5. Change `VERSION` in `hooks/defaults.ts` and the version in this README.
6. Run the tests. They fail for each default key without a row.
7. Add or change the rows in `hooks/rows.ts`, and update the number of default
   keys and the version in the tests.

## Install

Home Manager links this folder to `~/.claude/skills/cheatsheet` (see
`modules/home-manager/programs/claude-code.nix`). Claude Code loads plugins
from `~/.claude/skills/<name>`.

## Check

```sh
claude plugin validate --strict ~/.nix-config/dotfiles/claude/.claude/plugins/cheatsheet
claude plugin test ~/.nix-config/dotfiles/claude/.claude/plugins/cheatsheet
```

The plugin API of Claude Code is early access. A new Claude Code release can
change it.
