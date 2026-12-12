# Quick start

This runs a VM with this repo cloned into it. It needs no token and no changes to your host. The
first boot downloads an image and installs packages, so allow several minutes.

1. Install `vm` as described in the [README](../README.md#install), then check it runs: `vm help`.
2. Create a set. The name of the file is the name of the VM.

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

3. Start it: `vm up vm-demo`. When it asks for a GitHub token, press Enter. The repo is public,
   so it clones without one.
4. Look around: `vm ls` and `vm status vm-demo`.
5. Go in: `vm ssh vm-demo`. You are in the VM, in a home directory that is not yours. The repo is at
   `~/kancha`, with its tools installed by mise (`cd ~/kancha && mise run test`). Run `claude` in
   `~/kancha` to log in to Claude Code; it prints a URL to approve in your host browser. Your
   host's Claude config (`CLAUDE.md`, settings, skills, plugins) is already there, in auto mode.
6. Optional, with Zed and its `zed` CLI: `vm zed vm-demo`. The first time, it prints a connection
   entry to paste into Zed's settings; run it again to open `~/kancha` from the VM.
7. Stop it with `vm down vm-demo`, or remove it with `vm delete vm-demo`.

To use your own repos, copy [examples/sets/example.yaml](../examples/sets/example.yaml), set `REPOS`,
and read the [README](../README.md#sets). Private repos need a token, covered under [Tokens](../README.md#tokens).
