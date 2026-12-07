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
- **Tool updates wait a week.** Renovate proposes a new glab, gh or shellcheck only once the
  release is 7 days old. These binaries handle the VM's tokens, so a pulled or compromised release
  should surface first.
