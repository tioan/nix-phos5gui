# Rules for contributors and coding agents

These rules apply to every change to this repository, by people and by agents (Claude Code reads them via `CLAUDE.md`, Kiro, Codex and others read `AGENTS.md` directly).

## XDG Base Directory Specification (mandatory, macOS too)

Everything this repository writes, packages or configures follows the [XDG Base Directory Specification](https://specifications.freedesktop.org/basedir-spec/latest/), on Linux and on macOS alike:

| Kind | Variable | Default |
|---|---|---|
| Configuration | `$XDG_CONFIG_HOME` | `~/.config` |
| Data | `$XDG_DATA_HOME` | `~/.local/share` |
| State and logs (history, recent files, logs) | `$XDG_STATE_HOME` | `~/.local/state` |
| Cache | `$XDG_CACHE_HOME` | `~/.cache` |
| Runtime (sockets, locks, PIDs) | `$XDG_RUNTIME_DIR` | none: if unset (as on macOS), a directory of the user's own with mode 0700, e.g. under `$TMPDIR`, with a warning |

- A variable that is unset, empty or holds a relative path counts as unset: the default applies. `${XDG_STATE_HOME:-$HOME/.local/state}` alone is not enough, since it accepts a relative value; use e.g. `case $XDG_STATE_HOME in /*) state=$XDG_STATE_HOME ;; *) state=$HOME/.local/state ;; esac`.
- Never `~/Library/Application Support`, `~/Library/Preferences` or `~/Library/Caches`, and no new dotfiles or dot-directories directly in `$HOME`.
- Upstream code that does not follow the spec gets an environment variable, flag or wrapper that redirects it, else a patch. Only where neither is possible does it keep its own place, as a documented exception: a comment with the reason and date, a link from the XDG place to the real one (`~/.config/ssh → ~/.ssh`), and ideally an upstream issue.
