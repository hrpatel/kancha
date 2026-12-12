#!/bin/sh
set -u

[ $# -eq 1 ] || {
  echo "usage: test/guard.sh <set>" >&2
  exit 2
}
vm=$(cd "$(dirname "$0")/.." && pwd)/vm
set=$1
fail=0

pass() { echo "pass  $1"; }
flunk() {
  echo "FAIL  $1"
  fail=1
}

run() {
  "$vm" ssh "$set" "$1" </dev/null 2>/dev/null | tr -d '\r'
}

guard() {
  "$vm" "$1" "$set" </dev/null 2>&1 | grep '^  - '
}

key() {
  printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'
}

repo=$(run 'head -1 ~/.config/kancha/repos' | sed 's|.*/||; s|\.git$||')
[ -n "$repo" ] || {
  echo "no repos in $set" >&2
  exit 1
}
home=$(limactl list --format '{{.Config.User.Home}}' "$set")
base_delete=$(guard delete)
base_reset=$(guard reset)

refuses() {
  label=$1
  word=$2
  for action in delete reset; do
    out=$(guard "$action")
    if [ "$action" = delete ]; then base=$base_delete; else base=$base_reset; fi
    if [ "$out" != "$base" ] && echo "$out" | grep -q "$repo: .*$word"; then
      pass "$action refuses with $label"
    else
      flunk "$action refuses with $label"
    fi
  done
}

back_to_base() {
  if [ "$(guard delete)" = "$base_delete" ]; then pass "$1 undone"; else flunk "$1 undone"; fi
}

if [ -n "$(run "cd ~/$repo && git status --porcelain --untracked-files=no")" ]; then
  echo "skip  uncommitted change and stash ($repo already has uncommitted changes)"
else
  run "cd ~/$repo && echo kancha-guard-test >>README.md" >/dev/null
  refuses "an uncommitted change" "uncommitted"
  run "cd ~/$repo && git stash push -q -m kancha-guard-test README.md" >/dev/null
  refuses "a stash" "stashes"
  ref=$(run "cd ~/$repo && git stash list | grep -m1 'kancha-guard-test' | cut -d: -f1")
  [ -n "$ref" ] && run "cd ~/$repo && git stash drop -q $ref" >/dev/null
  back_to_base "uncommitted change and stash"
fi

run "cd ~/$repo && touch kancha-guard-untracked" >/dev/null
refuses "an untracked file" "untracked"
run "cd ~/$repo && rm -f kancha-guard-untracked" >/dev/null
back_to_base "untracked file"

run "cd ~/$repo && cur=\$(git branch --show-current) && git switch -q -c kancha-guard-test &&
  git -c user.name=kancha-guard-test -c user.email=kancha@invalid commit -q --allow-empty -m 'kancha guard test' &&
  git switch -q \$cur" >/dev/null
refuses "an unpushed commit" "on no remote branch"
run "cd ~/$repo && git branch -q -D kancha-guard-test" >/dev/null
back_to_base "unpushed commit"

memory=.claude/projects/$(key "$home/$repo")/memory
if run "test -f ~/.config/kancha/memory/$repo.sha256 && echo yes" | grep -q yes; then
  run "echo 'written in the VM' >~/$memory/kancha-guard-test.md" >/dev/null
  refuses "unreviewed memory" "Claude memory not reviewed"
  run "rm -f ~/$memory/kancha-guard-test.md" >/dev/null
  back_to_base "unreviewed memory"
else
  echo "skip  unreviewed memory ($repo has no MEMORY entry)"
fi

run "cd ~/$repo && mkdir -p .git/info && cp .git/info/exclude .git/info/exclude.kancha 2>/dev/null; echo kancha-guard-ignored >>.git/info/exclude && touch kancha-guard-ignored" >/dev/null
if [ "$(guard delete)" = "$base_delete" ]; then pass "an ignored file does not count"; else flunk "an ignored file does not count"; fi
run "cd ~/$repo && rm -f kancha-guard-ignored && if [ -f .git/info/exclude.kancha ]; then mv .git/info/exclude.kancha .git/info/exclude; else rm -f .git/info/exclude; fi" >/dev/null

for action in delete reset; do
  expect -c "set timeout 120; spawn $vm $action $set --force; expect {Type '} { send wrong-name\r }; expect eof" >/dev/null 2>&1
  if [ -n "$(limactl list --format '{{.Status}}' "$set" 2>/dev/null)" ]; then
    pass "$action --force with the wrong name keeps the VM"
  else
    flunk "$action --force with the wrong name keeps the VM"
    exit 1
  fi
done

exit $fail
