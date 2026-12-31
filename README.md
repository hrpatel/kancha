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

`~/.local/bin` must be on `PATH`. `vm` resolves its own symlink to find `base.yaml`. Run `vm help`
for the commands.

## Try it

New here? Follow the [quick start](docs/QUICKSTART.md) to run a VM in a few minutes with no token.

## Sets

A set is a Lima YAML file named after the VM it creates, in `~/.config/kancha/sets/<name>.yaml`
(override the directory with `KANCHA_SETS`). Sets are private: keep them out of this repo and out
of the repos they clone.

Generate one with `vm new <name>`. It asks for the repos, the ports to forward and the Claude memory
to share, builds the file from [examples/sets/example.yaml](examples/sets/example.yaml), and checks
the answers before it writes anything: repo URLs, ports (including clashes with other sets and with
what is listening on the host) and sizes. Each flag skips its prompt (`vm help` lists them), so it
also runs without a terminal: `vm new api --repo https://github.com/<owner>/<repo>.git --port
3001:3000` (host port, then guest port, as in `docker -p`). An answer typed at a prompt is checked at once and asked again if it is wrong; a bad
flag value fails the command. It stops after writing the file; run `vm up <name>` when you are ready. You can also
copy the example by hand.

If the set exists, `vm new` offers to replace it, asking first (or take `--replace`). It re-asks with
the old values as defaults, keeps the old file as `<name>.yaml.<timestamp>.bak`, and drops any key it
does not ask about; the backup keeps them. It never touches the VM, so a replaced set applies only
after `vm delete <name>` and `vm up <name>`.

`vm up` merges the set over this repo's `base.yaml`, so a set must not have its own `base:` key.
`disk` is a ceiling; the disk image is sparse and grows as the VM uses it.

Lima copies the merged config when it creates the VM, so an edit to the set does not reach an
existing VM by itself. `vm up` warns about each change, such as
`portForwards: 8096:8096 -> 6262:6262`.

`vm update <name>` applies `cpus`, `memory`, `disk` (grow only), `portForwards` and the `REPOS` and
`MEMORY` params to the existing VM and keeps its clones, tokens and Claude memory. It checks the new values first, shows the
change, and asks before it stops a running VM (`--force` skips the question), then restarts it. A
disk cannot shrink, so a smaller `disk` is skipped with a warning. Everything else needs
`vm reset <name>`, which `vm update` and `vm up` name in their warnings: other keys in the set,
`base.yaml` and `provision/`. `vm up` saves a copy
of the set in the VM's Lima folder (`kancha-set.yaml`) to tell them apart. A VM made before that
has no copy, so it only gets a warning that the set file changed.

A repo added to `REPOS` is cloned when the VM starts again. A repo removed from it stays in the VM,
untracked; delete its folder yourself. Provisioning runs once, so `vm up` writes the VM's repo list
and memory map from the VM's own copy of the params each time it starts.

List repos in `param: REPOS` as space-separated `https://` URLs. Forward only the ports you need,
bound to `127.0.0.1`, on host ports that don't collide with your own dev stack (guest 3000 to host
3001). Every other guest port is refused on the host. Reach a database from inside the VM, or with
an `ssh -L` tunnel.

To reach a port from other machines, put an IP in front: `--port 0.0.0.0:3001:3000` for every
interface, or one interface's address, such as a Tailscale IP. In the set file that is `hostIP`. `vm new` warns
when it writes one, and replacing a set keeps each port's IP. The VM holds the agent's credentials,
so prefer a tunnel or a single interface to `0.0.0.0` on a network you do not trust.

On macOS the application firewall can also block incoming connections to the `limactl` binary that
listens on the port. The connection opens and then resets, and Lima's log shows nothing. `vm up`
and `vm update` check for this and print the fix:
`sudo /usr/libexec/ApplicationFirewall/socketfilterfw --unblockapp <path>`. The rule is per path
and the path holds the Lima version, so repeat it after `brew upgrade lima`.

## Repos

`vm up` clones each repo to `~/<repo>` in the VM if missing, then runs
`mise trust && mise install && mise run setup`. Each repo provides:

- A `.mise.toml` with tool pins in `[tools]` and an idempotent `[tasks.setup]`. A repo without one
  is cloned but not set up.
- No `.env` loading in that file (`[env] _.file`): Claude Code reads `ANTHROPIC_API_KEY` from its
  environment and would silently use the app's key.
- Its own services, such as a Compose file. The VM only provides Docker Engine.
- App tokens in its `.env` that are separate, read-only, VM-only and blank by default. Never copies
  of the host's tokens.

## Claude Code

Every `vm up` copies `CLAUDE.md`, `settings.json`, `keybindings.json`, `skills/`, `plugins/`,
`hooks/`, `agents/` and `tools/` from the host's `~/.claude` into the VM, replacing the VM's copy.
It warns by name about any file changed in the VM since the last copy. The VM always runs in auto
permission mode with bypass mode disabled. Host hooks that call macOS-only tools may fail in the
VM. Each cloned repo is marked trusted, so `claude` doesn't ask when started in `~/<repo>`. Log in
by running `claude` in the VM; it prints a URL to approve in your host browser.

To share a repo's memory, map it to its host checkout in the set:

```yaml
param:
  MEMORY: "<repo>=~/src/<repo>"
```

The first `vm up` seeds the VM's memory for that repo from the host; after that it grows in the VM.
`vm memory <set>` shows what changed there as diffs and copies it to the host only if you agree.
Point it at the repo's main checkout, not a worktree: Claude keys a repo's memory on its main
checkout. Like `REPOS`, `MEMORY` applies when the VM is created.

## Editors

`vm zed <set>` opens every repo in the set in Zed over SSH; `vm zed <set> <repo>` opens one. It
needs the `zed` CLI on `PATH` (in Zed, run `cli: install`) and a connection entry in Zed's
`settings.json`. The first time, `vm zed` prints the entry to paste and stops; `vm` never edits
Zed's settings or `~/.ssh/config`.

`vm ssh-command <set>` prints an `ssh` command that reaches the VM, for other tools or
`$(vm ssh-command <set>)`.

## Delete and reset

`vm delete <set>` deletes the VM. `vm reset <set>` deletes it and runs `vm up` again, which builds
it from the current set, `base.yaml` and `provision/`, and asks for tokens again. Both first
check each repo in the VM for uncommitted changes, untracked files, stashes, commits on no remote
branch, and Claude memory not yet reviewed with `vm memory`. They fetch first, and start a stopped
VM to look. Git-ignored files don't count. If anything is found, they list it and stop; `--force`
goes ahead after listing it. Either way you type the VM's name to confirm. `vm down` only stops
the VM and has no guard.

## Status

`vm status <set>` shows the VM's state and resources, disk use, forwarded ports, drift, the Zed
connection and the `ssh` command. When the VM runs, it adds each forge login and token expiry, a
git summary per repo with changed lines, and a Claude section: version and login, when the config
was last copied and how many files changed in the VM since, memory waiting for `vm memory`, and
trusted repos.

## Tokens

`vm up` asks once per forge host that the VM is not yet logged in to. Input is hidden, piped into
the VM, and never stored on the host. `vm token <set>` asks again for every host, to rotate.
`vm status` shows each token's expiry.

| Host | CLI | Token |
|---|---|---|
| `github.com` | gh | Fine-grained PAT for the set's repos only: Contents and Pull requests read/write, 90 days or less |
| Any other | glab | Project access token: Developer role, `api` and `write_repository`, 90 days or less. A group access token if the set has several repos on one host |

Protect `main` (a GitHub ruleset or a GitLab protected branch) so only a human merges. Deleting a
VM deletes its only copy of each token; revoke them or let them expire.

## Tests

Run `mise run check` on the host. It is what CI runs: shellcheck, then `test/new.sh` and
`test/update.sh`, which need `limactl`, `expect` and `nc` and touch no real VM. `mise run test`
runs shellcheck alone and works anywhere, including inside a VM. The other scripts need a running
VM, and `test/forge.sh` writes to a remote, so run those on purpose.

- `test/update.sh` runs `vm update` against fake VMs: Lima's own `edit` and `yq` work on a
  `lima.yaml` in a temporary folder, and every other `limactl` call only logs. It needs `limactl`
  and, for the prompts, `expect`. It touches no real VM.
- `test/new.sh` runs `vm new` against a temporary sets directory. It needs `limactl` and, for the
  prompts, `expect`. It touches no VM.
- `test/smoke.sh <set>` checks a running VM. Read-only.
- `test/forge.sh <set>` pushes a throwaway branch, opens and closes a PR, and checks that a push to
  `main` is rejected. It writes to the remote, so run it on purpose.
- `test/zed.sh <set>` checks `vm zed` with a stand-in `zed` and a temporary `HOME`, and
  `vm ssh-command` against the VM.
- `test/guard.sh <set>` makes each kind of at-risk change in the first repo, checks that
  `vm delete` and `vm reset` refuse, and undoes it. It never deletes the VM.
- `test/claude.sh <set>` runs `vm up`, checks the Claude config and memory in the VM, and checks
  that the host's `~/.claude` is unchanged. It edits files in the VM and restores them.

## Design

See [docs/DESIGN.md](docs/DESIGN.md) for why the sandbox is shaped this way.

## Licence

MIT. See [LICENSE](LICENSE).
