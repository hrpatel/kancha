# Inside the VM

## Repos

Each repo in a set provides:

- A `.mise.toml` with tool pins in `[tools]` and an idempotent `[tasks.setup]`. A repo without one
  is cloned but not set up.
- No `.env` loading in that file (`[env] _.file`): Claude Code reads `ANTHROPIC_API_KEY` from its
  environment and would silently use the app's key.
- Its own services, such as a Compose file. The VM only provides Docker Engine.
- App tokens in its `.env` that are separate, read-only, VM-only and blank by default. Never copies
  of the host's tokens.

## Claude Code

Every `vm up` copies your host's Claude Code setup from `~/.claude` (the items in `claude_items`
in `vm`) into the VM, replacing the VM's copy, and warns by name about any file changed in the VM
since the last copy. The VM always runs in auto permission mode with bypass mode disabled. Host
hooks that call macOS-only tools may fail in the VM. Log in by running `claude` in the VM; it
prints a URL to approve in your host browser.

### Share a repo's memory

Map the repo to its host checkout in the set:

```yaml
param:
  MEMORY: "<repo>=~/src/<repo>"
```

The first `vm up` seeds the VM's memory for that repo from the host; after that it grows in the VM.
`vm memory <set>` shows what changed there as diffs and copies it to the host only if you agree.
Point it at the repo's main checkout, not a worktree: Claude keys a repo's memory on its main
checkout.

## Tokens

`vm up` asks once per forge host that the VM is not yet logged in to. Input is hidden, piped into
the VM, and never stored on the host.

| Host | CLI | Token |
|---|---|---|
| `github.com` | gh | Fine-grained PAT for the set's repos only: Contents and Pull requests read/write, 90 days or less |
| Any other | glab | Project access token: Developer role, `api` and `write_repository`, 90 days or less. A group access token if the set has several repos on one host |

Protect `main` (a GitHub ruleset or a GitLab protected branch) so only a human merges. Deleting a
VM deletes its only copy of each token; revoke them or let them expire.

## Delete and reset

`vm delete` and `vm reset` refuse while a repo in the VM holds work that exists nowhere else, or
Claude memory you have not reviewed with `vm memory`. They list it and stop; `--force` goes ahead
after listing. `vm down` only stops the VM and has no guard.

## Editors

`vm` never edits Zed's `settings.json` or `~/.ssh/config`. The first `vm zed <set>` prints the
connection entry to paste and stops.
