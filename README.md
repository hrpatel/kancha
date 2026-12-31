# kancha

One Lima VM per **set** of repos, so coding agents run inside a VM with their own narrowly scoped
credentials while the host stays clean.

*kancha* is Quechua for a walled enclosure or corral, and gave Spanish *cancha* (playing field). A
fenced place to play, from Peru, home of Lima.

Status: early. See [docs/PLAN.md](docs/PLAN.md) for what is not built yet.

## Requirements

- macOS with [Lima](https://lima-vm.io) (`brew install lima`).
- Nothing else on the host: no Docker, Node, glab or language runtimes.

## Install

```sh
git clone https://github.com/hrpatel/kancha.git
ln -s "$PWD/kancha/vm" ~/.local/bin/vm
```

`~/.local/bin` must be on `PATH`. `vm` resolves its own symlink to find `base.yaml`.

## Use it

New here? Follow the [quick start](docs/QUICKSTART.md) to run a VM in a few minutes with no token.
`vm help` lists every command and flag.

A set is a Lima YAML file that names a group of repos and the VM that runs them. `vm new <name>`
writes one and `vm up <name>` builds its VM. Three things catch people out:

- Editing a set does not change an existing VM. `vm update` applies some changes and `vm reset`
  applies the rest.
- Forwarded ports bind to `127.0.0.1`. Opening one to other machines is a choice with a cost.
- Deleting a VM deletes the only copy of its forge tokens.

## Read more

- [docs/SETS.md](docs/SETS.md): writing a set, changing it after its VM exists, and forwarding
  ports, including to other machines.
- [docs/VM.md](docs/VM.md): what a repo must provide, how Claude Code and its memory reach the VM,
  forge tokens, and the delete and reset guard.
- [docs/DESIGN.md](docs/DESIGN.md): why the sandbox is shaped this way.

## Tests

`mise run check` is what CI runs: shellcheck, `shfmt -d`, then `test/new.sh` and `test/update.sh`, which need
`limactl`, `expect` and `nc` and touch no real VM. `mise run test` runs shellcheck alone and works
anywhere, including inside a VM. The other scripts need a running VM, and `test/forge.sh` writes to
a remote, so run those on purpose.

## Licence

MIT. See [LICENSE](LICENSE).
