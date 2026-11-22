# kancha plan

A host-side tool that creates one Lima VM per **set** of repos, so coding agents run inside a VM
with their own narrowly scoped credentials while the host stays clean.

**The name:** *kancha* is Quechua for a walled enclosure or corral, and gave Spanish *cancha*
(playing field). A fenced place to play, from Peru, home of Lima.

This file is the plan of record until the repo has an issue tracker; each layer below then becomes
one issue and this file shrinks to a README.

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

## Host prerequisites

- Lima (`brew install lima`).
- Zed with its `zed` CLI on `PATH`, and/or VS Code with the `code` CLI on `PATH` and the
  Remote - SSH extension (`ms-vscode-remote.remote-ssh`).
- Nothing else: no Node, glab, Docker or language runtimes on the host.
- Install `vm` once by hand: `ln -s <path to kancha>/vm ~/.local/bin/vm` (`~/.local/bin` on
  `PATH`). `vm` never installs itself. It resolves its own symlink to find `base.yaml`.

## Dropped from the original notes

- **`PROMPT.md` for an AI to generate `lima.yaml` per repo.** Replaced by each repo's `.mise.toml`
  plus the shared `base.yaml`.
- **`bootstrap.sh` copying files into each repo, and the `curl | bash` installer.** Nothing is
  copied into repos any more.
- **Root-level `Makefile` / `Makefile.lima` in each repo.** Replaced by the `vm` script.
- **`Host lima-*` wildcard block** with `StrictHostKeyChecking no`. See Host integration.

---

## Decisions

### Isolation model
- **One VM equals one credential scope.** A set is the repos you would trust the same agent with.
  A set of one is the default. Different trust levels mean separate VMs.
- **Clone inside the VM; never mount.** `mounts: []` explicitly (Lima mounts `~` read-only by
  default). A writable mount lets the agent write `.git/hooks/*` or `node_modules/.bin/*` that the
  host later executes, exposes the host's `.env`, and mixes macOS and Linux native binaries.
- **`sshAgent: false`.** Host SSH keys never reach the VM. Clone over HTTPS.
- **The VM is a separate kernel**, unlike a devcontainer, so the agent can run Docker inside it
  without that being the host's Docker socket.

### Repo contract
- Each repo provides a **`.mise.toml`**: tool pins in `[tools]`, an idempotent `[tasks.setup]`.
- After cloning, the tool runs `mise trust && mise install && mise run setup` in each repo.
- A repo's `.mise.toml` must **not** load `.env` into the environment (`[env] _.file`): Claude Code
  reads `ANTHROPIC_API_KEY` from its environment and would silently use the app's key.
- Repos own their services (e.g. their own Compose file). The tool only provides Docker Engine.

### Set definitions
- A set **is** a Lima YAML file that `base:`es this repo's generic `base.yaml` and adds `param:`
  (repo URLs), `portForwards` and resources. `limactl` does the merging; there is no generator.
- Sets are **private**: they live in `~/.config/kancha/sets/<name>.yaml` (override with
  `KANCHA_SETS`), never in this repo or in the repos they clone. This repo ships
  `examples/sets/example.yaml` with placeholders.
- The VM is named after the set file.

```yaml
# ~/.config/kancha/sets/<name>.yaml
base: <path to kancha>/base.yaml
cpus: 4
memory: 8GiB
disk: 40GiB
param:
  REPOS: "https://<gitlab-host>/<group>/<repo>.git"
portForwards:
  - guestPort: 3000
    hostPort: 3001
    hostIP: 127.0.0.1
```

### base.yaml
- Ubuntu LTS image; `mounts: []`; `sshAgent: false`.
- System provisioning: Docker Engine, git, curl, build tools, ripgrep, fd, jq, ca-certificates.
- User provisioning: mise, glab, Claude Code CLI (native installer); clone each repo in `REPOS`
  if missing; run each repo's setup task.
- Lima runs provisioning on **every boot**, so every step is idempotent.
- A final catch-all `portForwards` rule with `ignore: true`, so only ports a set lists are
  forwarded. Lima otherwise forwards every listening guest port, including Docker-published ones.

### Ports
- Each set lists its forwards explicitly, bound to `127.0.0.1`, on host ports that don't collide
  with the host's own dev stack (e.g. guest 3000 to host 3001).
- Databases are never forwarded; use them from inside the VM. For a temporary need, add a forward
  and `vm reset`, or use an `ssh -L` tunnel.

### Credentials
- **Git:** a GitLab project access token per repo (Developer role, `api` + `write_repository`,
  90-day expiry or less). Pushes branches and opens MRs as a bot; protected `main` means only a
  human merges. Personal token only where you lack Maintainer, and note the wider scope.
- Created by you in the GitLab UI. `vm up` reads it with `read -s` and pipes it over stdin to
  `glab auth login` **inside the VM**. Never in argv, never written on the host, never in a set
  file. The host needs no glab and its config is untouched.
- **Rotation:** `vm token <set>` reruns the same prompt and overwrites the stored token without
  touching the VM otherwise; `vm up`'s first-run prompt and `vm token` share one function.
  `vm status` shows the token's expiry (`glab api personal_access_tokens/self`).
- **Multi-repo sets on one GitLab host.** glab and git's default credential store hold one token
  per host, so per-project tokens collide. Use a group access token (same role and scopes) only when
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
- Zed and VS Code reach a VM as SSH host `lima-<name>` via `~/.lima/<name>/ssh.config`.
- `vm up` checks `~/.ssh/config` for `Include ~/.lima/*/ssh.config`. If missing, it shows the line,
  asks, backs up the file, and prepends it. Without consent it stops with instructions.
- No `Host lima-*` wildcard block: Lima's generated config already sets host-key options for its
  own hosts.

### Command interface
- One POSIX `sh` script on `PATH`: `vm <command> <set>`.
- Commands: `up`, `down`, `ssh`, `zed`, `code`, `status`, `reset`, `ls`, `token`.
- `zed`/`code` open the clone's path, asking the VM for its home directory rather than hardcoding
  `/home/<user>.linux`.

### Lifecycle
- Lima copies the set YAML at creation, so set edits **and `base.yaml` edits** apply only through
  `vm reset`.
- Deleting a VM deletes the only copy of its Git token; also revoke it in GitLab, or let it expire.
- `vm reset` first checks every repo in the set for uncommitted or untracked changes, stashes, and
  commits not on any remote branch. It lists them and refuses. `--force` overrides after you type
  the VM name.
- `vm down` has no guard.

---

## Layers

Each layer ships on its own with a check that proves it. Layer 4 needs the first consumer repo's
`.mise.toml` to exist.

| # | Layer | Done when |
|---|---|---|
| 3 | `base.yaml` + `vm up/down/ssh/status/ls`: no mounts, no SSH agent, Docker, mise, glab, Claude Code | In the VM: `/Users` absent, `ssh-add -l` fails, `docker run hello-world` works |
| 4 | Port forwards + catch-all ignore, credential prompt + `vm token`, clone, `mise run setup` | App reachable on its host port; host DB port refuses; repo tests pass in the VM; the bot pushes a branch and opens an MR; a push to `main` is rejected; `vm token` replaces the token and `vm status` shows its expiry |
| 5 | Claude config + set memory copy; auto mode default | Config and set memory present, other projects absent; host `~/.claude` checksums unchanged |
| 6 | `vm zed` / `vm code`; `Include` consent | Both editors open the clone; consent flow tested against a temporary `HOME` |
| 7 | `vm reset` guard + `--force` | Dirty, stashed and unpushed repos each block reset; `--force` requires the typed name |

(Numbering continues from layers 1 and 2, which are the first consumer repo's own changes.)

Testing: `bats` tests written first for the script logic in layers 6 and 7. Layers 3 to 5 are
verified against a real VM; mocking Lima would test nothing.

---

## To confirm during implementation

- `glab auth login` non-interactive flags (`--stdin`, hostname, git protocol) and wiring glab as
  git's credential helper.
- The Claude Code `settings.json` key for a default permission mode of auto.
- How Lima resolves a relative `base:` path from a set file outside this repo; fall back to an
  absolute path.
- `portForwards` merge order between a set and `base.yaml`; the catch-all ignore must come last.
  If it cannot, it moves into each set file.
- Whether copied `plugins/` metadata holds absolute host paths (`/Users/<you>/...`) that break
  under the VM's `/home/<you>.linux`; if so, rewrite paths on copy or reinstall plugins in the VM.
- Copy mechanism for the Claude config (`limactl copy` vs `rsync` over the Lima SSH config).

---

## Deferred

- **claude.ai connectors in the VM.** Logging in with your account brings its connectors
  (Atlassian, Slack, Google, ...), and they can write. Separate design session.
- **Outbound network allowlist.** Revisit if agents run unattended.
