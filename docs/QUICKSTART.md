# Quick start

These steps run a VM with this repo cloned into it. They need no token and no changes to your host.
The first boot downloads an image and installs packages, so allow several minutes.

## Install

Install `vm` as described in the [README](../README.md#install), then check it runs: `vm help`.

## Create a VM

1. Create a set. The name of the file is the name of the VM.

   ```sh
   mkdir -p ~/.config/kancha/sets
   cat > ~/.config/kancha/sets/vm-demo.yaml <<'EOF'
   cpus: 2
   memory: 4GiB
   disk: 40GiB
   param:
     REPOS: "https://github.com/hrpatel/kancha.git"
   EOF
   ```

2. Start the VM: `vm up vm-demo`. When it asks for a GitHub token, press Enter. This repo is
   public, so `vm up` clones it without a token.
3. Check the VM: run `vm ls` and `vm status vm-demo`.

## Work in the VM

1. Open a shell in the VM: `vm ssh vm-demo`. The shell starts in a home directory that is not
   yours. The repo is at `~/kancha`, and mise installed its tools. Run its tests with
   `cd ~/kancha && mise run test`.
2. In `~/kancha`, run `claude` to log in to Claude Code. It prints a URL to approve in your host
   browser. Your host's Claude config (`CLAUDE.md`, settings, skills, plugins) is already in the
   VM, in auto mode.

## Open the repo in Zed (optional)

This section needs Zed with its `zed` CLI.

1. Run `vm zed vm-demo`. The first run prints a connection entry.
2. Paste the entry into Zed's settings.
3. Run `vm zed vm-demo` again to open `~/kancha` from the VM.

## Stop, reset or delete the VM

- Stop the VM: `vm down vm-demo`.
- Build the VM again from scratch: `vm reset vm-demo`.
- Delete the VM: `vm delete vm-demo`.

Before `vm reset` and `vm delete` remove anything, they check `~/kancha` for work that exists only
in the VM. Examples are uncommitted changes, untracked files and commits that are not pushed. If
they find any, they list it and stop. Push or discard that work, or add `--force` to continue.
Then type `vm-demo` to confirm.

## Next steps

To use your own repos, copy [examples/sets/example.yaml](../examples/sets/example.yaml), set `REPOS`,
and read the [README](../README.md#sets). Private repos need a token. See [Tokens](../README.md#tokens).
