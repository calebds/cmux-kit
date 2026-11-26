# cmux-kit

Personal tooling that turns [cmux](https://cmux.com) into a worktree-per-task workspace manager for running many parallel agent sessions in one codebase:

- **Project = repo** → one collapsible cmux workspace group per repo, anchored on the main checkout.
- **Workspace = git worktree** → each idea gets its own directory, branch, and cmux workspace running Claude.
- **⌘N** creates one; **closing it** cleans it up.

## Install

```sh
git clone <this repo> ~/Projects/cmux-kit
~/Projects/cmux-kit/install.sh
git config --global wt.branchPrefix <you>
```

`install.sh` symlinks the files below into place (backing up anything already there), reloads cmux, and runs `wt doctor`. Re-run it any time; it's idempotent.

| Repo file | Linked to | What it does |
|---|---|---|
| `bin/wt` | `~/.local/bin/wt` | The CLI. Must be on `PATH`. |
| `cmux/cmux.json` | `~/.config/cmux/cmux.json` | ⌘N → new worktree, ⌘T → new Claude tab, plain terminal on ⌃⌥⌘T. |
| `cmux/automations.json` | `~/.cmuxterm/automations.json` | Runs `wt _on-close` on every `workspace.closed` event. |

Requires: cmux, git, `jq`, zsh. Optional: `gh` (detects squash-merged PRs during cleanup).

## Daily use

| Do | How |
|---|---|
| New worktree workspace | **⌘N** anywhere in a repo, or `wt` / `wt <name>` |
| New worktree with a task | `wt -p "add PDF export to proposals"` (passed to `claude`) |
| Branch from something else | `wt <name> -b origin/some-branch` |
| New Claude tab in the same worktree | **⌘T** (tabs share the worktree, including gitignored `.context/`) |
| Plain terminal tab | **⌃⌥⌘T**, or the tab bar `+` |
| Give the auto-named branch a real name | `wt rename <name>` inside the worktree (branch + workspace title; directory stays) |
| Done with it | Close the workspace. Cleanup runs automatically. |
| Remove by hand | `wt rm <name>` (`-f` closes the workspace / discards changes) |
| List | `wt ls` |
| Something's off | `wt doctor`, then `~/.local/state/wt/wt.log` |

⌘N outside a git repo opens a plain workspace, as before. Right-click the `+` button for a plain terminal inside a repo.

## How it works

### Creating (`wt new`)

1. Resolves the repo's main checkout (works from inside any of its worktrees).
2. Picks a free city name if none given, and creates `~/worktrees/<repo>/<name>` on branch `<prefix>/<name>` from `origin/HEAD` (`--no-track`, so a bare `git pull` doesn't pull main into it).
3. Copies gitignored `.env` / `.env.*` from the main checkout.
4. Gets or creates the repo's sidebar group (keyed by external id `wt:<repo root>`, so it's idempotent), anchoring a new group on a workspace already open at the main checkout.
5. Opens a workspace in that group running `.wt/setup` (if any) then `claude`.

⌘N works through a `command` action that runs `wt new --launcher` in a throwaway tab of the current workspace (so it inherits the right cwd), which closes itself afterwards.

### Per-repo setup: `.wt/setup`

An optional executable, run in the new worktree before Claude starts, with `WT_ROOT_PATH` (main checkout), `WT_NAME`, and `WT_PATH` set. A committed `.wt/setup` in the worktree wins; otherwise the main checkout's copy is used, so you can keep it untracked (add `.wt/` to `.git/info/exclude`) in team repos. Example:

```sh
#!/bin/sh
npm install
```

### Cleaning up (on workspace close)

The automation rule passes the closed workspace's event (which includes its `cwd`) to `wt _on-close`. For a directory under `~/worktrees`:

| State | Result |
|---|---|
| Still open in another workspace | Nothing. |
| Uncommitted changes | Kept; you get a cmux notification. |
| Clean, branch merged / PR merged / no new commits | Worktree and branch removed. |
| Clean, branch has unmerged commits | Worktree removed, branch kept; notification. |

It waits 2s and does nothing if cmux isn't responding, so quitting cmux never triggers cleanup (verified: quit + relaunch keeps workspaces and sessions). Worktrees outside `~/worktrees` (e.g. old Conductor ones) are never touched.

## Configuration

| Setting | Default |
|---|---|
| `WT_HOME` | `~/worktrees` |
| `git config wt.branchPrefix` | `$USER` |
| `.wt/setup` per repo | none |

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
install.sh               symlink installer
```
