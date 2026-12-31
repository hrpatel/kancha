# Sets

A set is a Lima YAML file named after the VM it creates, in `~/.config/kancha/sets/<name>.yaml`
(override the directory with `KANCHA_SETS`). Sets are private: keep them out of this repo and out
of the repos they clone. `vm new <name>` writes one from
[examples/sets/example.yaml](../examples/sets/example.yaml); `vm help` lists its flags.

- A set must not have its own `base:` key. `vm up` merges the set over `base.yaml`.
- `disk` is a ceiling. The disk image is sparse and grows as the VM uses it.
- Replacing a set with `vm new` never touches its VM. It drops any key it does not ask about, and
  the `.bak` file it leaves keeps them.

## Change a set after the VM exists

Lima copies the merged config when it creates the VM, so editing the set does not reach the VM by
itself. `vm up` warns about each difference.

- `vm update <name>` applies `cpus`, `memory`, `disk`, `portForwards` and the `REPOS` and `MEMORY`
  params. It keeps the VM's clones, tokens and Claude memory, and stops a running VM only after you
  agree.
- Everything else needs `vm reset <name>`: other keys in the set, `base.yaml` and `provision/`.
- A disk cannot shrink, so a smaller `disk` needs `vm reset` too.
- A repo removed from `REPOS` stays in the VM, untracked. Delete its folder yourself.
- A VM made before kancha saved a copy of the set (`kancha-set.yaml` in its Lima folder) gets only
  a warning that the set file changed.

## Ports

Forward only the ports you need. They bind to `127.0.0.1` on host ports that should not collide
with your own dev stack, such as guest 3000 on host 3001. Every other guest port is refused on the
host. Reach a database from inside the VM, or with an `ssh -L` tunnel.

`--port` is `[IP:]HOST:GUEST`, host first, as in `docker -p`.

### Reach a port from other machines

Put an IP in front: `--port 0.0.0.0:3001:3000` for every interface, or one interface's address,
such as a Tailscale IP. In the set file that is `hostIP`. The VM holds the agent's credentials, so
prefer a tunnel or a single interface to `0.0.0.0` on a network you do not trust.

On macOS the application firewall can block incoming connections to the `limactl` binary that
listens on the port. The connection opens and then resets, and Lima's log shows nothing. `vm up`
and `vm update` check for this and print the fix:
`sudo /usr/libexec/ApplicationFirewall/socketfilterfw --unblockapp <path>`. The rule is per path
and the path holds the Lima version, so repeat it after `brew upgrade lima`.
