#!/bin/sh
set -u

[ $# -eq 1 ] || {
  echo "usage: test/smoke.sh <set>" >&2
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

check() {
  if "$vm" ssh "$set" "$2" </dev/null >/dev/null 2>&1; then pass "$1"; else flunk "$1"; fi
}

host_answers() {
  curl -s --max-time 2 "http://127.0.0.1:$1" 2>/dev/null | grep -q nginx
}

wait_for_host() {
  i=0
  while [ $i -lt "$2" ]; do
    host_answers "$1" && return 0
    sleep 1
    i=$((i + 1))
  done
  return 1
}

check "VM reachable" true
[ $fail -eq 0 ] || exit 1
if [ "$("$vm" ssh "$set" 'echo a b' </dev/null 2>/dev/null | tr -d '\r')" = "a b" ]; then
  pass "vm ssh passes the command intact"
else
  flunk "vm ssh passes the command intact"
  exit 1
fi

check "/Users absent" '! test -e /Users'
check "no SSH agent" 'ssh-add -l; test $? -eq 2'
check "docker run hello-world" 'docker run --rm hello-world'
check "mise installed" 'mise --version'
check "glab installed" 'glab --version'
check "gh installed" 'gh --version'
check "node installed" 'node --version'
check "claude installed" 'claude --version'

repos=$("$vm" ssh "$set" 'cat ~/.config/kancha/repos 2>/dev/null' </dev/null | tr -d '\r')
for url in $repos; do
  host=${url#https://}
  host=${host%%/*}
  dir=${url##*/}
  dir=${dir%.git}
  if [ "$host" = github.com ]; then cli=gh; else cli=glab; fi
  check "logged in to $host" "$cli auth status --hostname $host"
  check "$dir cloned" "test -d ~/$dir/.git"
  check "$dir tests pass" "cd ~/$dir && mise run test"
done

lima_yaml=$(limactl list --format '{{.Dir}}' "$set")/lima.yaml
guest=$(limactl template yq "$lima_yaml" '.portForwards[0].guestPort' 2>/dev/null)
hport=$(limactl template yq "$lima_yaml" '.portForwards[0].hostPort' 2>/dev/null)
ignored=$(limactl template yq "$lima_yaml" '.portForwards[0].ignore' 2>/dev/null)

"$vm" ssh "$set" 'docker pull -q nginx:alpine' </dev/null >/dev/null 2>&1

if [ "$ignored" = true ] || [ "$guest" = null ] || [ -z "$guest" ]; then
  echo "skip  forwarded port (set lists none)"
else
  [ "$hport" = null ] && hport=$guest
  "$vm" ssh "$set" "docker run -d --rm --name kancha-smoke-fwd -p $guest:80 nginx:alpine" </dev/null >/dev/null 2>&1
  if wait_for_host "$hport" 20; then
    pass "guest $guest answers on host $hport"
  else
    flunk "guest $guest answers on host $hport"
  fi
  "$vm" ssh "$set" 'docker rm -f kancha-smoke-fwd' </dev/null >/dev/null 2>&1
fi

"$vm" ssh "$set" 'docker run -d --rm --name kancha-smoke-db -p 5432:80 nginx:alpine' </dev/null >/dev/null 2>&1
check "unlisted guest port 5432 listening in the VM" 'sleep 2; curl -s localhost:5432 | grep -q nginx'
if wait_for_host 5432 10; then
  flunk "unlisted guest port 5432 refused on host"
else
  pass "unlisted guest port 5432 refused on host"
fi
"$vm" ssh "$set" 'docker rm -f kancha-smoke-db' </dev/null >/dev/null 2>&1

status=$("$vm" status "$set" 2>&1)
for section in vm git claude; do
  if echo "$status" | grep -q "^$section"; then pass "vm status has a $section section"; else flunk "vm status has a $section section"; fi
done
if echo "$status" | grep -q '^  - ssh: ssh -F '; then pass "vm status shows the ssh command"; else flunk "vm status shows the ssh command"; fi

exit $fail
