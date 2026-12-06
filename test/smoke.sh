#!/bin/sh
set -u

[ $# -eq 1 ] || {
  echo "usage: test/smoke.sh <set>" >&2
  exit 2
}
vm=$(cd "$(dirname "$0")/.." && pwd)/vm
set=$1
fail=0

check() {
  if "$vm" ssh "$set" "$2" >/dev/null 2>&1; then
    echo "pass  $1"
  else
    echo "FAIL  $1"
    fail=1
  fi
}

check "VM reachable" true
[ $fail -eq 0 ] || exit 1

check "/Users absent" '! test -e /Users'
check "no SSH agent" 'ssh-add -l; test $? -eq 2'
check "docker run hello-world" 'docker run --rm hello-world'
check "mise installed" 'mise --version'
check "glab installed" 'glab --version'
check "gh installed" 'gh --version'
check "claude installed" 'claude --version'

exit $fail
