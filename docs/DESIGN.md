# kancha design

Why the sandbox is shaped the way it is.

- **One VM per credential scope.** A set is the repos you would trust the same agent with.
- **No mounts.** Lima mounts `~` by default. A writable mount would let the agent plant
  `.git/hooks` or `node_modules/.bin` files the host later runs, and would expose host `.env`
  files. Repos are cloned inside the VM instead.
- **No SSH agent forwarding.** Host SSH keys never reach the VM; repos are cloned over HTTPS.
- **A separate kernel.** Unlike a devcontainer, the agent runs Docker inside the VM without
  touching the host's Docker socket.
- **Rootful Docker, user in the `docker` group.** That is root inside the VM, which is the
  sandbox boundary. Lima's own containerd is disabled so it does not run beside Docker.
- **Pinned image.** `base.yaml` uses Lima's image-only Ubuntu fragment for one release, not the
  full template, which would bring back default mounts, and not `ubuntu-lts`, which moves with
  Lima upgrades.
- **Idempotent provisioning.** Lima reruns the provision scripts on every boot, so each step skips
  what is already installed. The first boot also upgrades all OS packages, so a new VM starts
  patched whatever the image's build date; later boots stay fast.
- **Tokens only inside the VM.** Each is read with hidden input and piped over stdin to gh or glab
  in the VM: never in argv, a set file, shell history or the host's disk. The host needs no gh or
  glab login of its own.
- **Clone after boot, not during provisioning.** Provisioning runs before `vm up` can pass a token,
  so private repos could not clone there.
- **Explicit port forwards.** Lima forwards every listening guest port by default, including
  Docker-published databases. `base.yaml` ends with a catch-all ignore; Lima checks a set's rules
  first and uses the first match.
- **Bot tokens and a protected `main`.** The agent pushes branches and opens PRs or MRs with a
  narrowly scoped token; only a human merges.
- **Tool updates wait a week.** Renovate proposes a new glab, gh, node or shellcheck only once the
  release is 7 days old. These binaries handle the VM's tokens, so a pulled or compromised release
  should surface first.
- **Claude config is pushed, never mounted.** `vm up` copies an allowlist of `~/.claude` into the
  VM with rsync, so the host is the source and nothing in the VM can write back. Everything else
  (history, sessions, other projects, account and daemon state) stays on the host. Plugin
  metadata holds absolute paths, so the copy is rewritten to the VM's home rather than reinstalled
  from the network, which would drift from the host's versions.
- **Auto mode, no bypass.** The VM's `settings.json` always gets `defaultMode: auto` and bypass
  mode disabled, whatever the host sets: the VM is the sandbox, but its tokens can still push.
- **Memory comes home only through review.** Memory is seeded once so it can grow in the VM.
  `vm memory` shows every new or changed file as a diff, with control characters made visible, and
  writes nothing until you agree. Text the agent read can then reach your host Claude only past
  you. Conflicts are skipped, not merged, and deletions are never applied.
- **Editors connect with Lima's own SSH config.** `vm zed` points Zed at `~/.lima/<set>/ssh.config`
  through a Zed connection entry with `-F`, instead of including Lima's config in
  `~/.ssh/config`, which every host `ssh` and `git` reads. `vm` prints the entry rather than writing
  it, because Zed's settings file is JSON with comments that a script would mangle.
- **Deleting a VM checks what only the VM holds.** The VM is the only copy of its clones' local
  work and its Claude memory, so `vm delete` and `vm reset` look for anything not yet pushed or
  reviewed and refuse. `--force` still lists it, so you never lose work you did not see.
- **Agents run in the VM, not the editor.** Zed's Agent Panel runs in the host Zed process. It can
  work against the VM over SSH, but with the host's access, so it is not the sandboxed path.
