#!/bin/sh
set -u

[ $# -eq 1 ] || {
  echo "usage: test/forge.sh <set>" >&2
  exit 2
}
vm=$(cd "$(dirname "$0")/.." && pwd)/vm
set=$1
fail=0
who='-c user.name=kancha-forge-test -c user.email=kancha@invalid'

pass() { echo "pass  $1"; }
flunk() {
  echo "FAIL  $1"
  fail=1
}

run() {
  "$vm" ssh "$set" "$1" </dev/null 2>/dev/null | tr -d '\r'
}

check() {
  if "$vm" ssh "$set" "$2" </dev/null >/dev/null 2>&1; then pass "$1"; else flunk "$1"; fi
}

push_to_main_rejected() {
  out=$(run "cd ~/$1 && git fetch -q origin main && git switch -q --detach origin/main &&
    git $who commit -q --allow-empty -m 'kancha forge test: must be rejected' &&
    if git push -q origin HEAD:main; then echo PUSHED; fi; git switch -q -")
  case $out in
    *PUSHED*)
      flunk "push to main rejected (it was ACCEPTED: revert the empty commit on main)"
      ;;
    *) pass "push to main rejected" ;;
  esac
}

repos=$(run 'cat ~/.config/kancha/repos 2>/dev/null')
[ -n "$repos" ] || {
  echo "no repos in $set" >&2
  exit 1
}

for url in $repos; do
  host=${url#https://}
  host=${host%%/*}
  path=${url#https://"$host"/}
  path=${path%.git}
  dir=${path##*/}
  branch=kancha-forge-$(date +%s)
  echo "== $path"

  check "$dir: push a branch" "cd ~/$dir && git switch -q -c $branch &&
    git $who commit -q --allow-empty -m 'kancha forge test' && git push -q -u origin $branch"

  if [ "$host" = github.com ]; then
    pr=$(run "cd ~/$dir && gh pr create --repo $path --base main --head $branch \
      --title 'kancha forge test' --body 'Opened and closed by test/forge.sh.'" | tail -1)
    case $pr in
      https://*) pass "$dir: open a PR" ;;
      *) flunk "$dir: open a PR" ;;
    esac
    check "$dir: close the PR and delete the branch" "gh pr close $branch --repo $path --delete-branch"
    rules=$(run "gh api repos/$path/rules/branches/main --jq '.[].type'")
  else
    check "$dir: open an MR" "cd ~/$dir && glab mr create --source-branch $branch --target-branch main \
      --title 'kancha forge test' --description 'Opened and closed by test/forge.sh.' --yes"
    check "$dir: close the MR and delete the branch" "cd ~/$dir && glab mr close $branch && git push -q origin --delete $branch"
    rules=$(run "cd ~/$dir && glab api projects/:id/protected_branches/main | jq -r .name")
  fi
  run "cd ~/$dir && git switch -q main && git branch -q -D $branch" >/dev/null

  if [ -z "$rules" ]; then
    flunk "$dir: push to main rejected (main has no protection; not attempting a push)"
  else
    push_to_main_rejected "$dir"
  fi
done

exit $fail
