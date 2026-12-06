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

### Repo contract
- Each repo provides a **`.mise.toml`**: tool pins in `[tools]`, an idempotent `[tasks.setup]`.
- After cloning, the tool runs `mise trust && mise install && mise run setup` in each repo.
- A repo's `.mise.toml` must **not** load `.env` into the environment (`[env] _.file`): Claude Code
  reads `ANTHROPIC_API_KEY` from its environment and would silently use the app's key.
- Repos own their services (e.g. their own Compose file). The tool only provides Docker Engine.

### Sets and base.yaml
- Sets list repos as a space-separated `param: REPOS` of `https://` URLs and add `portForwards`.
  Provisioning writes `REPOS` to `~/.config/kancha/repos` in the VM (Lima rejects unused params).
- `vm up`, after the VM starts, logs in to each host (below), clones each repo to `~/<repo>` if
  missing, then runs `mise trust && mise install && mise run setup`. Provisioning cannot clone: it
  runs before `vm up` can pass a token. `vm up` refuses when two repos share a name.
- `base.yaml` ends with a catch-all `portForwards` rule (`guestIP: 0.0.0.0`, `proto: any`,
  `ignore: true`). Lima puts a set's rules before the base's and uses the first match, so only
  ports a set lists are forwarded.

```yaml
param:
  REPOS: "https://<gitlab-host>/<group>/<repo>.git"
portForwards:
  - guestPort: 3000
    hostPort: 3001
    hostIP: 127.0.0.1
```

### Ports
- Each set lists its forwards explicitly, bound to `127.0.0.1`, on host ports that don't collide
  with the host's own dev stack (e.g. guest 3000 to host 3001).
- Databases are never forwarded; use them from inside the VM. For a temporary need, add a forward
  and `vm reset`, or use an `ssh -L` tunnel.

### Credentials
- **Forge by host:** `github.com` repos use gh; every other host uses glab. GitHub tokens are
  fine-grained PATs limited to the set's repos (Contents and Pull requests read/write, 90-day expiry
  or less), with a ruleset blocking direct pushes to `main`.
- **Login:** one hidden prompt per host not yet logged in, piped into
  `gh auth login --with-token` + `gh auth setup-git`, or
  `glab auth login --stdin --git-protocol https --setup-git-credential-helper`. Empty input skips
  the host. Tokens are never stored on the host.
- **GitLab:** a GitLab project access token per repo (Developer role, `api` + `write_repository`,
  90-day expiry or less). Pushes branches and opens MRs as a bot; protected `main` means only a
  human merges. Personal token only where you lack Maintainer, and note the wider scope.
- Created by you in the GitLab UI. `vm up` reads it with `read -s` and pipes it over stdin to
  `glab auth login` **inside the VM**. Never in argv, never written on the host, never in a set
  file. The host needs no glab and its config is untouched.
- **Rotation:** `vm token <set>` reruns the prompt for every host. `vm status` shows each token's
  expiry (`glab api personal_access_tokens/self`, or GitHub's token-expiration response header).
- **Multi-repo sets on one GitLab host.** glab and git's default credential store hold one token
  per host, so per-project tokens collide; `vm up` warns. Use a group access token (same role and scopes) only when
  the group contains just the set's repos; otherwise per-path git credentials
  (`credential.useHttpPath=true`) with glab acting on one primary repo. Build this only when a real
  multi-repo set exists; one-repo sets use a project token.
- **App tokens** in each repo's `.env` are separate, read-only, VM-only tokens, blank by default and
  filled in per task. Never copies of the host's tokens.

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
- Still to add: `zed`, `code`, `reset`, `token`.
- `zed`/`code` open the clone's path, asking the VM for its home directory rather than hardcoding
  it (Lima 2.3 defaults to `/home/<user>.guest`).

### Lifecycle
- Deleting a VM deletes the only copy of its Git token; `vm delete` reminds you to revoke it in
  GitLab, or let it expire.
- `vm reset` is `vm delete` then `vm up`. Both first check every repo in the set for uncommitted or
  untracked changes, stashes, and commits not on any remote branch. They list them and refuse.
  `--force` overrides after you type the VM name.
- `vm down` has no guard.

---

## Layers

Each layer ships on its own with a check that proves it. Layer 4 needs the first consumer repo's
`.mise.toml` to exist.

| # | Layer | Done when |
|---|---|---|
| 4 | Port forwards + catch-all ignore, credential prompt + `vm token`, clone, `mise run setup` | Tested on a set of kancha itself. `test/smoke.sh`: a forwarded guest port answers on its host port, guest 5432 is refused on the host, login, clone and `mise run test` pass. `test/forge.sh`: the bot pushes a branch, opens and closes a PR, and a push to `main` is rejected. `vm token` replaces the token and `vm status` shows its expiry. The GitLab path is built but unverified until a GitLab set exists |
| 5 | Claude config + set memory copy; auto mode default | Config and set memory present, other projects absent; host `~/.claude` checksums unchanged |
| 6 | `vm zed` / `vm code`; `Include` consent | Both editors open the clone; consent flow tested against a temporary `HOME` |
| 7 | `vm reset`, repo guard on `reset` and `delete`, `--force` | Dirty, stashed and unpushed repos each block reset and delete; `--force` requires the typed name |

(Numbering continues from layers 1 and 2, which are the first consumer repo's own changes. Layer 3,
the base VM and `vm up/down/restart/delete/ssh/status/ls`, has shipped.)

Testing: `bats` tests written first for the script logic in layers 6 and 7. Layers 4 and 5 add
their checks to `test/smoke.sh`, run against a real VM; mocking Lima would test nothing.

---

## To confirm during implementation

- Git author identity for the agent's commits inside the VM.

- The Claude Code `settings.json` key for a default permission mode of auto.
- Whether copied `plugins/` metadata holds absolute host paths (`/Users/<you>/...`) that break
  under the VM's home directory; if so, rewrite paths on copy or reinstall plugins in the VM.
- Copy mechanism for the Claude config (`limactl copy` vs `rsync` over the Lima SSH config).

---

## Deferred

- **claude.ai connectors in the VM.** Logging in with your account brings its connectors
  (Atlassian, Slack, Google, ...), and they can write. Separate design session.
- **Outbound network allowlist.** Revisit if agents run unattended.
