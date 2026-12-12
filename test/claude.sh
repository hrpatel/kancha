#!/bin/sh
set -u

[ $# -eq 1 ] || {
  echo "usage: test/claude.sh <set>" >&2
  exit 2
}
vm=$(cd "$(dirname "$0")/.." && pwd)/vm
set=$1
fail=0
items="CLAUDE.md settings.json keybindings.json skills plugins hooks agents tools"

pass() { echo "pass  $1"; }
flunk() {
  echo "FAIL  $1"
  fail=1
}

check() {
  if "$vm" ssh "$set" "$2" </dev/null >/dev/null 2>&1; then pass "$1"; else flunk "$1"; fi
}

run() {
  "$vm" ssh "$set" "$1" </dev/null 2>/dev/null | tr -d '\r'
}

key() {
  printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'
}

lima_yaml=$(limactl list --format '{{.Dir}}' "$set")/lima.yaml
memory=$(limactl template yq "$lima_yaml" '.param.MEMORY // ""' 2>/dev/null)
home=$(limactl list --format '{{.Config.User.Home}}' "$set")

host_memory_dirs() {
  for entry in $memory; do
    path=${entry#*=}
    case $path in
      \~/*) path=$HOME/${path#\~/} ;;
    esac
    echo "projects/$(key "$path")/memory"
  done
}

host_hash() {
  (cd "$HOME/.claude" && for p in $items $(host_memory_dirs); do
    [ -e "$p" ] && find "$p" -type f -exec shasum -a 256 {} +
  done | sort | shasum -a 256)
}

before=$(host_hash)

if "$vm" up "$set" </dev/null >/dev/null 2>&1; then pass "vm up"; else
  flunk "vm up"
  exit 1
fi

check "auto is the default permission mode" "jq -e '.permissions.defaultMode == \"auto\"' ~/.claude/settings.json"
check "bypass mode is disabled" "jq -e '.permissions.disableBypassPermissionsMode == \"disable\"' ~/.claude/settings.json"
for item in $items; do
  [ -e "$HOME/.claude/$item" ] && check "$item copied" "test -e ~/.claude/$item"
done
check "no host paths in the copied JSON" "! grep -lF '$HOME/' ~/.claude/settings.json ~/.claude/plugins/*.json"
check "every plugin install path exists" "jq -r '.plugins[][].installPath' ~/.claude/plugins/installed_plugins.json |
  while read -r p; do test -d \"\$p\" || exit 1; done"
check "no host projects copied" "! ls ~/.claude/projects 2>/dev/null | grep -q '^-Users-'"
for f in history.jsonl .claude.json stats-cache.json; do
  [ -f "$HOME/.claude/$f" ] || continue
  if [ "$(run "sha256sum ~/.claude/$f 2>/dev/null | cut -d' ' -f1")" = "$(shasum -a 256 "$HOME/.claude/$f" | cut -d' ' -f1)" ]; then
    flunk "$f not copied"
  else
    pass "$f not copied"
  fi
done
check "claude runs" "claude --version"
for url in $(run 'cat ~/.config/kancha/repos 2>/dev/null'); do
  dir=${url##*/}
  dir=${dir%.git}
  check "$dir trusted" "jq -e --arg p \"\$HOME/$dir\" '.projects[\$p].hasTrustDialogAccepted == true' ~/.claude.json"
done

for entry in $memory; do
  repo=${entry%%=*}
  check "$repo memory seeded" "test -d ~/.claude/projects/$(key "$home/$repo")/memory"
done

for target in keybindings.json CLAUDE.md; do
  [ -f "$HOME/.claude/$target" ] && break
done
if [ -f "$HOME/.claude/$target" ]; then
  run "echo kancha-test >>~/.claude/$target" >/dev/null
  out=$("$vm" up "$set" </dev/null 2>&1)
  case $out in
    *"$target changed in $set"*) pass "vm up warns that $target changed in the VM" ;;
    *) flunk "vm up warns that $target changed in the VM" ;;
  esac
  if [ "$(run "sha256sum ~/.claude/$target | cut -d' ' -f1")" = "$(shasum -a 256 "$HOME/.claude/$target" | cut -d' ' -f1)" ]; then
    pass "$target restored from the host"
  else
    flunk "$target restored from the host"
  fi
fi

for entry in $memory; do
  repo=${entry%%=*}
  note=.claude/projects/$(key "$home/$repo")/memory/kancha-test-$(date +%s).md
  run "echo 'written in the VM' >~/$note" >/dev/null
  out=$(expect -c "set timeout 120; spawn $vm memory $set; expect {\[y/N\] } { send n\r }; expect eof" 2>&1 | tr -d '\r')
  case $out in
    *"new       ${note##*/}"*) pass "vm memory offers the new $repo note" ;;
    *) flunk "vm memory offers the new $repo note" ;;
  esac
  case $out in
    *"not copied"*) pass "vm memory copies nothing when declined" ;;
    *) flunk "vm memory copies nothing when declined" ;;
  esac
  run "rm -f ~/$note" >/dev/null
  break
done

if [ "$(host_hash)" = "$before" ]; then
  pass "host ~/.claude unchanged"
else
  flunk "host ~/.claude unchanged"
fi

exit $fail
