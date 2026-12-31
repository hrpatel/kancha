# kancha

`vm` runs one Lima VM per set of repos, so a coding agent works in a sandbox. It is POSIX `sh`
(`set -eu`) in one file. See [README.md](README.md) for use and [GLOSSARY.md](GLOSSARY.md) for the
terms to use in code, messages and docs.

## Install

No build or dependencies. On macOS, `brew install lima`, then link `vm` onto your `PATH`
(README, Install). `mise install` adds the pinned shellcheck.

## Check your work

- `mise run check`: what CI runs. shellcheck, then `test/new.sh` and `test/update.sh`. Needs
  `limactl`, `expect` and `nc` on the host. It touches no real VM. Run it before every commit.
- `mise run test`: shellcheck only. Works anywhere, including inside a VM.

## Layout

- `vm`: the whole tool. Subcommands are `cmd_<name>` functions, dispatched at the end of the file.
- `base.yaml`: Lima config every set inherits. A set must not have its own `base:` key.
- `examples/sets/example.yaml`: the template `vm new` fills in. `render_set` depends on its shape,
  and `test/new.sh` fails if it drifts.
- `provision/`: scripts Lima runs once when it creates a VM.
- `test/new.sh`, `test/update.sh`: offline tests with a fake `limactl`.
- `test/smoke.sh`, `claude.sh`, `guard.sh`, `zed.sh <set>`: need a running VM. Run on request.
- `test/forge.sh <set>`: writes to a real remote. Never run it unless asked.
- `docs/`: `DESIGN.md` (why), `PLAN.md`, `QUICKSTART.md`.

## Rules

- Never commit set files, tokens or `.env` files. Sets live in `~/.config/kancha/sets`.
- Change the example set and `render_set` together.
