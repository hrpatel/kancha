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
  what is already installed.
