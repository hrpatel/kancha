# kancha

One Lima VM per **set** of repos, so coding agents run inside a VM with their own narrowly scoped
credentials while the host stays clean.

*kancha* is Quechua for a walled enclosure or corral, and gave Spanish *cancha* (playing field). A
fenced place to play, from Peru, home of Lima.

Status: early. See [docs/PLAN.md](docs/PLAN.md) for what is not built yet.

## Requirements

- macOS with [Lima](https://lima-vm.io) 2.0 or later (`brew install lima`).
- Nothing else on the host: no Docker, Node, glab or language runtimes.

## Install

```sh
git clone https://github.com/hrpatel/kancha.git
ln -s "$PWD/kancha/vm" ~/.local/bin/vm
```

`~/.local/bin` must be on `PATH`. `vm` resolves its own symlink to find `base.yaml`.

## Sets

A set is a Lima YAML file named after the VM it creates, in `~/.config/kancha/sets/<name>.yaml`
(override the directory with `KANCHA_SETS`). Sets are private: keep them out of this repo and out
of the repos they clone.

```yaml
cpus: 4
memory: 8GiB
disk: 40GiB
```

`vm up` merges the set over this repo's `base.yaml`, so a set must not have its own `base:` key.
`disk` is a ceiling; the disk image is sparse and grows as the VM uses it.

Lima copies the merged config when it creates the VM. Later edits to the set or to `base.yaml`
apply only to a new VM; `vm up` warns when they have drifted.

## Commands

| Command | Does |
|---|---|
| `vm up <set>` | Create the VM if missing, otherwise start it |
| `vm down <set>` | Stop the VM |
| `vm restart <set>` | Stop the VM, then start it |
| `vm delete <set>` | Delete the VM and its disk, after you type the set name |
| `vm ssh <set> [command]` | Open a shell in the VM's home, or run a command there |
| `vm status <set>` | Show the VM's state and resources |
| `vm ls` | List sets and their VM state |

Check a VM with `test/smoke.sh <set>`.

## What the VM has

Ubuntu 26.04 with Docker Engine and Compose, git, build tools, ripgrep, fd, jq, mise, glab, gh and
the Claude Code CLI. Provisioning runs on every boot and skips what is already installed.

## Design

- **One VM per credential scope.** A set is the repos you would trust the same agent with.
- **No mounts.** Lima mounts `~` by default. A writable mount would let the agent plant
  `.git/hooks` or `node_modules/.bin` files the host later runs, and would expose host `.env`
  files. Repos are cloned inside the VM instead.
- **No SSH agent forwarding.** Host SSH keys never reach the VM; repos are cloned over HTTPS.
- **A separate kernel.** Unlike a devcontainer, the agent runs Docker inside the VM without
  touching the host's Docker socket.
- **Rootful Docker, user in the `docker` group.** That is root inside the VM, which is the
  sandbox boundary. Lima's own containerd is disabled so it does not run beside Docker.
- **Pinned image.** `base.yaml` uses Lima's image-only `ubuntu-26.04` fragment, not the full
  template, which would bring back default mounts, and not `ubuntu-lts`, which moves with Lima
  upgrades.

## Licence

MIT. See [LICENSE](LICENSE).
