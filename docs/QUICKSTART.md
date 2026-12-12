# Quick start

This runs a VM with this repo cloned into it. It needs no token and no changes to your host. The
first boot downloads an image and installs packages, so allow several minutes.

1. Install `vm` as described in the [README](../README.md#install), then check it runs: `vm help`.
2. Create a set. The name of the file is the name of the VM.

   ```sh
   mkdir -p ~/.config/kancha/sets
   cat > ~/.config/kancha/sets/try.yaml <<'EOF'
   cpus: 2
   memory: 4GiB
   disk: 40GiB
   param:
     REPOS: "https://github.com/hrpatel/kancha.git"
   EOF
   ```

3. Start it: `vm up try`. When it asks for a GitHub token, press Enter. The repo is public, so
   it clones without one.
4. Look around: `vm ls` and `vm status try`.
5. Go in: `vm ssh try`. You are in the VM, in a home directory that is not yours. The repo is at
   `~/kancha`, with its tools installed by mise (`cd ~/kancha && mise run test`). Run `claude` to
   log in to Claude Code; it prints a URL to approve in your host browser.
6. Stop it with `vm down try`, or remove it with `vm delete try`.

To use your own repos, copy [examples/sets/example.yaml](../examples/sets/example.yaml), set `REPOS`,
and read the [README](../README.md#sets). Private repos need a token, covered under [Tokens](../README.md#tokens).
