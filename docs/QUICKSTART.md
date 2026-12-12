# Quick start

These steps run a VM with this repo cloned into it. They need no token and no changes to your host.
The first boot downloads an image and installs packages, so allow several minutes.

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

3. Start the VM: `vm up vm-demo`. When it asks for a GitHub token, press Enter. This repo is
   public, so `vm up` clones it without a token.
4. Check the VM: run `vm ls` and `vm status vm-demo`.
5. Open a shell in the VM: `vm ssh vm-demo`. The shell starts in a home directory that is not
   yours. The repo is at `~/kancha`, and mise installed its tools. Run its tests with
   `cd ~/kancha && mise run test`.
6. In `~/kancha`, run `claude` to log in to Claude Code. It prints a URL to approve in your host
   browser. Your host's Claude config (`CLAUDE.md`, settings, skills, plugins) is already in the
   VM, in auto mode.
7. Optional: if you use Zed with its `zed` CLI, run `vm zed vm-demo`. The first run prints a
   connection entry. Paste it into Zed's settings, then run `vm zed vm-demo` again to open
   `~/kancha` from the VM.
8. Stop the VM with `vm down vm-demo`, or delete it with `vm delete vm-demo`.

To use your own repos, copy [examples/sets/example.yaml](../examples/sets/example.yaml), set `REPOS`,
and read the [README](../README.md#sets). Private repos need a token. See [Tokens](../README.md#tokens).
