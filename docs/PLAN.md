# kancha plan

What is left to build. Shipped parts move to the [README](../README.md) (usage) or [DESIGN](DESIGN.md) (rationale) and leave this file.

This file is the plan of record until the repo has an issue tracker; each layer below then becomes
one issue and this file shrinks away.

This repo is intended to be public, under the MIT licence (`LICENSE` added with the first push,
after checking the employer IP policy covers personal tools). Keep internal hostnames, repo URLs and tokens out of it; they
belong in your private set files.

---

## Goals

- A real Linux box per set: Docker, the app and its database all run inside it.
- The same workflow across every repo, opened in Zed or VS Code over SSH.
- A sandbox: an agent in the VM cannot reach the host's home directory, SSH keys, other repos or
  the host's personal tokens. It gets its own credential and nothing else.

---

## Dropped from the original notes

- **`PROMPT.md` for an AI to generate `lima.yaml` per repo.** Replaced by each repo's `.mise.toml`
  plus the shared `base.yaml`.
- **`bootstrap.sh` copying files into each repo, and the `curl | bash` installer.** Nothing is
  copied into repos any more.
- **Root-level `Makefile` / `Makefile.lima` in each repo.** Replaced by the `vm` script.
- **`Host lima-*` wildcard block** with `StrictHostKeyChecking no`. See Host integration.

---

## Decisions

### Agents
- Claude Code CLI only, logged in **inside the VM** on first use (URL approved in the host
  browser). The tool never handles that credential.
- Default permission mode **auto**. No bypass mode.
- Zed's Agent Panel runs in the host Zed process; using it against the VM works but is not the
  sandboxed path.

### Claude config copy
- On every `vm up`, one-way copy host to VM: `~/.claude/CLAUDE.md`, `settings.json`, `skills/`,
  `plugins/`, `hooks/`, and `projects/*/memory` **for the set's repos only**.
- Never copied: other projects' transcripts and memory, `history.jsonl`, `file-history/`,
  `paste-cache/`, `sessions/`, daemon, auth and policy state.
- VM-side memory writes are overwritten on the next `vm up`; the host is the source.
- Host hooks that call host-only paths may fail in the VM; acceptable for now.

### Host integration
- Host prerequisite: Zed with its `zed` CLI on `PATH`, and/or VS Code with the `code` CLI on
  `PATH` and the Remote - SSH extension (`ms-vscode-remote.remote-ssh`).
- Zed and VS Code reach a VM as SSH host `lima-<name>` via `~/.lima/<name>/ssh.config`.
- `vm up` checks `~/.ssh/config` for `Include ~/.lima/*/ssh.config`. If missing, it shows the line,
  asks, backs up the file, and prepends it. Without consent it stops with instructions.
- No `Host lima-*` wildcard block: Lima's generated config already sets host-key options for its
  own hosts.
- `vm ssh` may switch from `limactl shell` to `ssh lima-<name>` once the `Include` is in place.

### Command interface
- Still to add: `zed`, `code`, `reset`.
- `zed`/`code` open the clone's path, asking the VM for its home directory rather than hardcoding
  it (Lima 2.3 defaults to `/home/<user>.guest`).

### Lifecycle
- `vm reset` is `vm delete` then `vm up`. Both first check every repo in the set for uncommitted or
  untracked changes, stashes, and commits not on any remote branch. They list them and refuse.
  `--force` overrides after you type the VM name.
- `vm down` has no guard.

---

## Layers

Each layer ships on its own with a check that proves it.

| # | Layer | Done when |
|---|---|---|
| 5 | Claude config + set memory copy; auto mode default | Config and set memory present, other projects absent; host `~/.claude` checksums unchanged |
| 6 | `vm zed` / `vm code`; `Include` consent | Both editors open the clone; consent flow tested against a temporary `HOME` |
| 7 | `vm reset`, repo guard on `reset` and `delete`, `--force` | Dirty, stashed and unpushed repos each block reset and delete; `--force` requires the typed name |

(Numbering continues from layers 1 and 2, which are the first consumer repo's own changes. Layers 3
and 4 have shipped.)

Testing: `bats` tests written first for the script logic in layers 6 and 7. Layer 5 adds its checks
to `test/smoke.sh`, run against a real VM; mocking Lima would test nothing.

---

## To confirm during implementation

- Git author identity for the agent's commits inside the VM.
- The GitLab path (glab login, MRs, token expiry, the shared-host warning) is built but has never
  run. Verify it with `test/smoke.sh` and `test/forge.sh` on the first GitLab set.

- The Claude Code `settings.json` key for a default permission mode of auto.
- Whether copied `plugins/` metadata holds absolute host paths (`/Users/<you>/...`) that break
  under the VM's home directory; if so, rewrite paths on copy or reinstall plugins in the VM.
- Copy mechanism for the Claude config (`limactl copy` vs `rsync` over the Lima SSH config).

---

## Deferred

- **Multi-repo sets on one GitLab host.** glab and git's default credential store hold one token
  per host, so per-project tokens collide; `vm up` only warns. Use a group access token when the
  group contains just the set's repos; otherwise per-path git credentials
  (`credential.useHttpPath=true`) with glab acting on one primary repo. Build when a real
  multi-repo set exists.
- **claude.ai connectors in the VM.** Logging in with your account brings its connectors
  (Atlassian, Slack, Google, ...), and they can write. Separate design session.
- **Outbound network allowlist.** Revisit if agents run unattended.
