# cmux-kit

Personal tooling that turns cmux into a worktree-per-task workspace manager (`bin/wt`, cmux config, automations). See README.md for how it works and the cmux gotchas list.

## What sessions here are for

The user comes here with tooling concerns or ideas for cmux integrations (often noticed while working in another repo) and wants them realized quickly. Bias to action: understand the problem, check how cmux actually behaves, build it, test it, land it. Ask only when a decision is genuinely the user's. When a change affects destructive behavior (worktree/branch removal, closing workspaces), describe the plan briefly before editing.

## The code is live from the main checkout

`install.sh` symlinks the repo into place, so whichever directory this repo is cloned into **is** the deployed copy. Resolve the kit path from the installed symlink:

```sh
kit=$(dirname "$(dirname "$(readlink ~/.local/bin/wt)")")
```

| Repo file | Live at |
|---|---|
| `bin/wt` | `~/.local/bin/wt` |
| `cmux/cmux.json` | `~/.config/cmux/cmux.json` |
| `cmux/automations.json` | `~/.cmuxterm/automations.json` (runs `wt _on-close` on every workspace close) |
| `yazi/yazi.toml` | `~/.config/yazi/yazi.toml` |

The goal is a reproducible setup: a new machine should need only Homebrew, cmux, a clone, and `install.sh`. New tool dependencies go in `Brewfile`; new config files get a `link` line in `install.sh` and a check in `wt doctor`.

Consequences:
- Keep the kit checkout clean and on `main`. `cmux config set` writes through the symlink into it; commit those diffs promptly.
- In a worktree, the installed `wt` and the close automation still run **main's** code. Test with the worktree's own `bin/wt`.
- After landing, run `wt doctor` to confirm links, automation, and config.

## Testing

- Learn cmux behavior from `cmux <cmd> --help` and by trying it, not from assumptions.
- Never experiment on the user's real groups or workspaces. Use a scratch git repo in the session scratchpad, `WT_HOME=<scratch>/wth`, and a `.wt/setup` that does `exec sleep 3600` so no Claude sessions start. Simulate failures by pointing `CMUX_BUNDLED_CLI_PATH` at a wrapper script; simulate close events with `CMUX_AUTOMATION_EVENT_JSON='{"payload":{"cwd":"..."}}' bin/wt _on-close`.
- Close every test workspace and remove scratch dirs afterwards; verify nothing is left in `cmux workspace list` / `workspace-group list`.
- `zsh -n bin/wt` before landing.

## Landing changes

Commit locally when a change is ready; let the human push. Keep `README.md` in step with behavior changes in the same commit. If the change lands by fast-forward (the maintainer's workflow) the branch stays an ancestor of `main`, so closing the worktree's workspace cleans up both the worktree and the branch automatically — a PR-based merge does the same once the PR merges.

The maintainer's fast-forward recipe, for reference:

```sh
git fetch origin && git rebase origin/main
git push origin HEAD:main                   # rejected if someone landed first: rebase and push again
git -C "$(dirname "$(dirname "$(readlink ~/.local/bin/wt)")")" pull --ff-only   # deploy
wt doctor
```
