# kancha

`vm` runs one Lima VM per set of repos, so a coding agent works in a sandbox. It is POSIX `sh` in
one file. Use the terms in [GLOSSARY.md](GLOSSARY.md) in code, messages and docs.

## Check your work

Run `mise run check` before every commit. It is what CI runs: shellcheck, then `test/new.sh` and
`test/update.sh`, which need `limactl`, `expect` and `nc` and touch no real VM. `mise run test`
is shellcheck alone and also works inside a VM.
Run `mise run fmt` after editing shell files; it applies shfmt with `.editorconfig`.

## Gotchas

- `vm new` fills in `examples/sets/example.yaml` through `render_set`. Change both together;
  `test/new.sh` fails when the shape drifts.
- `provision/` runs once, when Lima creates a VM. A param change reaches an existing VM through
  `vm update`, and `sync_params` rewrites the VM's copy on every `vm up`.
- `test/smoke.sh`, `claude.sh`, `guard.sh` and `zed.sh` need a running VM; run them when asked.
  `test/forge.sh` writes to a real remote; run it only when asked.
- Keep set files, tokens and `.env` files out of commits. Sets live in `~/.config/kancha/sets`.

## Read when

- [docs/SETS.md](docs/SETS.md): changing `vm new`, `vm up`, `vm update` or port forwarding.
- [docs/VM.md](docs/VM.md): changing repo setup, Claude config or memory, tokens, or the delete and
  reset guard.
- [docs/DESIGN.md](docs/DESIGN.md): changing the sandbox, credential or network model.
