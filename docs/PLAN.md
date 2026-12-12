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
- The same workflow across every repo, opened in Zed over SSH.
- A sandbox: an agent in the VM cannot reach the host's home directory, SSH keys, other repos or
  the host's personal tokens. It gets its own credential and nothing else.

---

## Dropped from the original notes

- **`PROMPT.md` for an AI to generate `lima.yaml` per repo.** Replaced by each repo's `.mise.toml`
  plus the shared `base.yaml`.
- **`bootstrap.sh` copying files into each repo, and the `curl | bash` installer.** Nothing is
  copied into repos any more.
- **Root-level `Makefile` / `Makefile.lima` in each repo.** Replaced by the `vm` script.
- **`Host lima-*` wildcard block** with `StrictHostKeyChecking no`. `vm` never edits `~/.ssh/config`.
- **VS Code.** Zed only.

---

## To confirm during implementation

- Git author identity for the agent's commits inside the VM.
- The GitLab path (glab login, MRs, token expiry, the shared-host warning) is built but has never
  run. Verify it with `test/smoke.sh` and `test/forge.sh` on the first GitLab set.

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
