# cmux-kit

Personal tooling that turns [cmux](https://cmux.com) into a worktree-per-task workspace manager for running many parallel agent sessions in one codebase:

- **Project = repo** → one collapsible cmux workspace group per repo. The header is a cmux-generated terminal at the main checkout, never one of your workspaces.
- **Workspace = git worktree** → each idea gets its own directory, branch, and cmux workspace running Claude.
- **⌘N** creates one; **closing it** cleans it up.

## Install

Clone the repo anywhere, then run its `install.sh`:

```sh
git clone <this repo> <path>
<path>/install.sh
```

`install.sh` installs the `Brewfile` dependencies with `brew bundle`, symlinks the files below into place (backing up anything already there), reloads cmux, and runs `wt doctor`. Re-run it any time; it's idempotent. On a new machine: install [Homebrew](https://brew.sh) and [cmux](https://cmux.com) first.

| Repo file | Linked to | What it does |
|---|---|---|
| `bin/wt` | `~/.local/bin/wt` | The CLI. Must be on `PATH`. |
| `cmux/cmux.json` | `~/.config/cmux/cmux.json` | ⌘N → new worktree, ⌘T → new Claude tab, plain terminal on ⌃⌥⌘T. Stable sidebar order (no reorder on notification) one-line workspace rows, and links opening in the system browser instead of a cmux tab. |
| `cmux/automations.json` | `~/.cmuxterm/automations.json` | Runs `wt _on-close` on every `workspace.closed` event, and `wt _label` whenever a Claude turn ends (`agent.hook.Stop`). |
| `yazi/yazi.toml` | `~/.config/yazi/yazi.toml` | yazi file browser for a side split: no parent column, to save width; dotfiles (e.g. `.context/`) shown; Markdown previews rendered by `glow`. |
| `yazi/package.toml` | `~/.config/yazi/package.toml` | Pinned yazi plugins (`piper`, which runs `glow` as the `.md` previewer). `install.sh` runs `ya pkg install`; `ya pkg add` writes through the link. |
| `lazygit/config.yml` | `~/Library/Application Support/lazygit/config.yml` | lazygit for a side split: `I` on a branch shows its PR status. |

Claude Code settings are a **snapshot**, not a link, since Claude Code rewrites its own settings file:

| Repo file | Merged into | What it does |
|---|---|---|
| `claude/settings.json` | `~/.claude/settings.json` | Fullscreen renderer with focus view (`Ctrl+O` for the full transcript, `/diff` for diffs). `install.sh` overlays just the keys in the snapshot onto the live file (via `jq`), preserving everything else — safe to run on a machine with lots of existing settings (MCP servers, hooks, …); a timestamped backup is written when a merge changes anything. `wt doctor` notes if a snapshot key drifts from the live file. To keep a new preference: edit `claude/settings.json` in this repo (add the key) and re-run `install.sh`. |

Optional per-machine knob: `git config --global wt.branchPrefix <alias>` picks a shorter prefix for the branches `wt` creates (`<prefix>/<star-name>`). Default is `$USER`.

Requires: cmux, git, zsh, and the `Brewfile`: `jq`, `gh` (detects squash-merged PRs during cleanup; PR status), `lazygit`, and `yazi` with its preview/search helpers (`glow`, `bat`, `fd`, `ripgrep`, `fzf`, `zoxide`). Add new dependencies to the `Brewfile`, not just to this list.

## Daily use

| Do | How |
|---|---|
| New worktree workspace | **⌘N** anywhere in a repo, or `wt` / `wt <name>` |
| New worktree in another repo (incl. one with no group yet) | Right-click `+` → **New Worktree in Project…**, or `wt pick [-q query]` from any terminal |
| New worktree with a task | `wt -p "add PDF export to proposals"` (passed to `claude`) |
| Branch from something else | `wt <name> -b origin/some-branch` |
| New Claude tab in the same worktree | **⌘T** (tabs share the worktree, including gitignored `.context/`) |
| Plain terminal tab | **⌃⌥⌘T**, or the tab bar `+` |
| Give the auto-named branch a real name | `wt rename <name>` inside the worktree (branch + workspace title; directory stays) |
| Done with it | Close the workspace. Cleanup runs automatically. |
| Remove by hand | `wt rm <name>` (`-f` closes the workspace / discards changes) |
| List | `wt ls` |
| Group header is one of your tabs (old groups) | `wt regroup` |
| Browse files beside a session | **⌃⌥⌘Y**: yazi in a split. `s`/`S` search names/contents, `f` filters, `z`/`Z` jump. |
| Branches, stack, and PRs beside a session | **⌃⌥⌘G**: lazygit in a split. Branches show a PR icon colored by state/CI; `I` on a branch pops up its PR status, `G` opens the PR. `q` closes the split. |
| PR status from the shell | `wt pr [branch\|number]`: state, reviews, merge state, failing/pending checks |
| Something's off | `wt doctor`, then `~/.local/state/wt/wt.log` |

⌘N outside a git repo opens a plain workspace, as before. `wt pick` lists repos up to two levels under your project roots — by default, whichever of `~/Projects`, `~/Developer`, `~/Code`, `~/src`, `~/dev` exist (`●` marks ones that already have a group). Add others with `git config --global --add wt.projectRoot <dir>` (setting this overrides the auto-detected defaults). Right-click the `+` button for a plain terminal inside a repo.

## How it works

### Creating (`wt new`)

1. Resolves the repo's main checkout (works from inside any of its worktrees).
2. Picks a free star name if none given, and creates `<home>/<repo>/<name>` on branch `<prefix>/<name>` from `origin/HEAD`, where `<home>` is `git config wt.home` for this repo (fallback `WT_HOME`, default `~/worktrees`). Uses `git worktree add --no-checkout --no-track`: no files are written yet, so this returns in milliseconds even on huge monorepos; `--no-track` means a bare `git pull` won't pull main in. `git fetch origin` is backgrounded with `nohup` so it doesn't block either.
3. Copies gitignored `.env` / `.env.*` from the main checkout. If the repo commits an `.envrc`, it's checked out now (just that one file) and `direnv allow` runs on the worktree, so every pane opens with it approved.
4. Gets or creates the repo's sidebar group (keyed by external id `wt:<repo root>`, so it's idempotent). See [Groups](#groups).
5. Opens a workspace in that group, split in two: on the left a deferred `git checkout HEAD -- .` (with `core.hooksPath=/dev/null` so husky-style post-checkout hooks that assume `node_modules` state don't error on an empty worktree), then `.wt/setup` (if any), then `claude`; on the right three tabs, a plain shell, `yazi`, and `lazygit`, all in the worktree (quitting a tool leaves its tab's shell open). It's placed after the current workspace only when that workspace is in the same group; cmux rejects a placement reference from another group.

The visible "wt: checking out files…" line at the top of the agent pane is a record of what the pane's first ~seconds-to-minutes of git activity was — the cost of materializing the working tree, which `--no-checkout` lets the launcher skip.

cmux selects the last tab a layout creates. When the workspace takes focus, wt fixes that up afterwards so the shell tab shows and the agent pane has focus. Moving focus inside a workspace also brings it to the front, so a background workspace is left as created: same tab order, with lazygit showing.

The new workspace takes focus only if you're looking at the workspace that ran `wt` (⌘N, or `wt` typed yourself). An agent running `wt -p …` in a background workspace doesn't pull you out of the one you're in. `WT_FOCUS=1`/`0` overrides.

If the workspace can't be opened, the new worktree (and its branch, if new) is rolled back. `wt <name>` for a worktree that already exists reattaches to it: it focuses its workspace if one is open, otherwise opens one.

### Groups

In cmux a group's *anchor* workspace has no row of its own: it is drawn as the group header. If wt anchored a group on an existing workspace, that workspace's title would disappear into the header. So wt creates groups without `--from`, and cmux generates the anchor: a terminal at the main checkout, titled with the repo name (`anchor_workspace_is_generated` in `workspace-group list --json`). Clicking the header opens that terminal. Every worktree is a normal named row.

- When the last worktree workspace closes, cmux removes the group and its generated anchor; the next `wt` recreates them.
- Closing the header itself makes cmux promote the next member to header. `wt _on-close` (and the next `wt new`) repairs that: it ungroups, creates a fresh generated anchor under the same external id, and re-adds the members in order.
- Groups from before this change, whose header is one of your own workspaces, are left alone with a warning. `wt regroup` rebuilds them the same way, turning the old header back into a row.

⌘N works through a `command` action that runs `wt new --launcher` in a throwaway tab of the current workspace (so it inherits the right cwd), which closes itself afterwards.

### Per-repo setup: `.wt/setup`

An optional executable, run in the new worktree before Claude starts, with `WT_ROOT_PATH` (main checkout), `WT_NAME`, and `WT_PATH` set. A committed `.wt/setup` in the worktree wins; otherwise the main checkout's copy is used, so you can keep it untracked (add `.wt/` to `.git/info/exclude`) in team repos. Example:

```sh
#!/bin/sh
npm install
```

### Cleaning up (on workspace close)

The automation rule passes the closed workspace's event (which includes its `cwd`) to `wt _on-close`. It first repairs any wt group whose header was promoted (see [Groups](#groups)), then, for a directory under the containing repo's `wt.home` (fallback `WT_HOME`):

| State | Result |
|---|---|
| Still open in another workspace | Nothing. |
| Uncommitted changes | Kept; you get a cmux notification. |
| Clean, branch merged / PR merged / no new commits | Worktree and branch removed. |
| Clean, branch has unmerged commits | Worktree removed, branch kept; notification. |

It waits 2s and does nothing if cmux isn't responding, so quitting cmux never triggers cleanup (verified: quit + relaunch keeps workspaces and sessions). Worktrees outside the repo's configured `wt.home` / `WT_HOME` (e.g. old Conductor ones) are never touched.

### Labels (what each workspace is doing)

The star name stays the workspace's title. Under it, the sidebar shows up to two lines:

```
almach
Bin/dev Docker stack across worktrees     ← topic
#1160 open · ✓ CI · approved              ← PR
```

- **Topic:** the title Claude Code gave the most recently used Claude tab (the last one to finish a turn). A tab without a topic yet ("Terminal", a path) leaves it unchanged. Claude Code titles a tab once, early, so this is the opening topic, not the current step.
- **PR:** from `gh pr view` in the workspace's directory: number, then `open`/`draft`/`merged`/`closed`; for open PRs, CI (`✓` passing, `◌` pending, `✗` failing) and `approved`/`changes requested`. No line when the branch has no PR.

The `wt-label-on-stop` automation runs `wt _label` at the end of every Claude turn, in any cmux workspace. cmux has no timer trigger, so each run also refreshes every workspace's PR line older than 60s (`gh` calls in parallel); a workspace's PR line is as fresh as the last Claude turn anywhere. No model calls.

cmux's built-in PR display (`sidebar.showPullRequests`) needs a cmux account sign-in (`cmux auth login`) rather than `gh`; without one it shows nothing.

A description wt didn't write (set from the context menu, or by an agent with `cmux workspace-action --action set-description`) is left alone until it's cleared. `~/.local/state/wt/labels/<workspace id>` records what wt last wrote, with `.topic` and `.pr` caches beside it; `wt _on-close` deletes them.

## Configuration

| Setting | Default |
|---|---|
| `WT_HOME` | `~/worktrees` |
| `git config wt.home` per-repo override | falls back to `WT_HOME` |
| `WT_STATE_DIR` | `~/.local/state/wt` (log, label caches) |
| `git config wt.branchPrefix` | `$USER` |
| `git config wt.projectRoot` (repeatable) | whichever of `~/Projects`, `~/Developer`, `~/Code`, `~/src`, `~/dev` exist |
| `.wt/setup` per repo | none |

Per-repo `wt.home` is useful when corporate security software restricts which paths tolerate fast development operations. Example: setting `git -C ~/Developer/lattice config wt.home ~/Developer/.worktrees` puts lattice worktrees in a security-approved tree while other repos keep the global `WT_HOME` default.

## Gotchas (learned the hard way)

- **cmux CLI surface**: `close-surface` refuses to close a tab with a running process unless `--force` (the launcher needs this to close itself); without `--workspace` it targets the *selected* workspace, which has already changed to the new one.
- **Group ids**: `workspace-group list/create --json` return refs (`workspace_group:N`), not ids, by default.
- **Workspace refs change across restarts.** Never persist `workspace:N`; resolve by cwd or external id.
- **Shell functions shadow scripts.** An old `wt()` in `.zshrc` will win over `~/.local/bin/wt`.
- **`git branch -d` is useless after squash merges**, hence the `gh pr view` check.
- **Symlinked config**: `cmux config set` writes through the link, so settings changes show up here as a git diff (commit or discard them). If some future cmux write replaces the file instead, the link becomes a plain file and edits stop landing in this repo; `wt doctor` flags it. Diff the file against the repo, merge, and re-run `install.sh`.

## Layout

```
bin/wt                   CLI
cmux/cmux.json           cmux settings (actions, shortcuts, new-workspace button)
cmux/automations.json    cmux event rules
yazi/yazi.toml           yazi file browser config
yazi/package.toml        yazi plugin pins (ya pkg)
lazygit/config.yml       lazygit config (PR status popup)
claude/settings.json     Claude Code settings snapshot (copied, not linked)
Brewfile                 Homebrew dependencies
install.sh               brew bundle + symlink installer (+ seeds the Claude snapshot)
```
