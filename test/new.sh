#!/bin/sh
set -u

[ $# -eq 0 ] || {
  echo "usage: test/new.sh" >&2
  exit 2
}
root=$(cd "$(dirname "$0")/.." && pwd)
vm=$root/vm
work=$(mktemp -d)
trap 'rm -rf "$work"; [ -z "${nc_pid:-}" ] || kill "$nc_pid" 2>/dev/null' EXIT INT TERM
KANCHA_SETS=$work/sets
export KANCHA_SETS
fail=0
repo=https://github.com/acme/app.git

pass() { echo "pass  $1"; }
flunk() {
  echo "FAIL  $1"
  fail=1
}

# ok DESC CMD...: the command succeeds.
ok() {
  desc=$1
  shift
  if "$@" </dev/null >"$work/out" 2>&1; then pass "$desc"; else
    flunk "$desc"
    sed 's/^/      /' "$work/out"
  fi
}

# bad DESC PATTERN CMD...: the command fails and says PATTERN.
bad() {
  desc=$1
  pat=$2
  shift 2
  if "$@" </dev/null >"$work/out" 2>&1; then
    flunk "$desc (succeeded)"
  elif grep -q -- "$pat" "$work/out"; then
    pass "$desc"
  else
    flunk "$desc"
    sed 's/^/      /' "$work/out"
  fi
}

has() {
  if grep -qF -- "$2" "$KANCHA_SETS/$1.yaml"; then pass "$3"; else flunk "$3"; fi
}

valid() {
  {
    printf 'base: %s/base.yaml\n' "$root"
    cat "$KANCHA_SETS/$1.yaml"
  } >"$work/set.yaml"
  if limactl template copy --embed-all "$work/set.yaml" "$work/merged.yaml" >"$work/out" 2>&1 &&
    limactl template validate "$work/merged.yaml" >>"$work/out" 2>&1; then
    pass "$2"
  else
    flunk "$2"
    sed 's/^/      /' "$work/out"
  fi
}

ok "example.yaml shape is what vm new expects" "$vm" new shape --repo "$repo"
valid shape "default set merges and validates"
ok "a port on all interfaces" "$vm" new pub --repo "$repo" --port 0.0.0.0:3901:3000 --port 3902:4000 --port 127.0.0.1:3903:5000
if grep -q "listen beyond 127.0.0.1" "$work/out"; then pass "a public port is called out"; else flunk "a public port is called out"; fi
valid pub "set with a public port merges and validates"
has pub "  hostIP: 0.0.0.0" "the IP is written"
loopback=$(grep -c '^  hostIP: 127.0.0.1' "$KANCHA_SETS/pub.yaml")
if [ "$loopback" = 2 ]; then pass "the other ports stay on 127.0.0.1"; else flunk "the other ports stay on 127.0.0.1 (got $loopback)"; fi
bad "a hostname is not a host IP" "host IP must be" "$vm" new pubx --repo "$repo" --port localhost:3904:3000
bad "an octet over 255" "host IP must be" "$vm" new pubx --repo "$repo" --port 999.1.1.1:3904:3000
bad "a short address" "host IP must be" "$vm" new pubx --repo "$repo" --port 1.2.3:3904:3000
bad "an empty IP" "host IP must be" "$vm" new pubx --repo "$repo" --port :3904:3000
bad "too many fields" "must be \[IP:\]HOST:GUEST" "$vm" new pubx --repo "$repo" --port 0.0.0.0:3904:3000:1
ok "replace keeps each port's IP" "$vm" new pub --replace --repo "$repo"
has pub "  hostIP: 0.0.0.0" "the old IP is the default on replace"
ok "ports, memory, resources by flag" "$vm" new full --repo "$repo" --repo https://gitlab.example.com/g/lib.git \
  --port 3101:3000 --port 5174:5173 --memory app="$HOME/src/app" --cpus 4 --memory-size 8GiB --disk 80GiB
valid full "set with ports and memory merges and validates"
has full 'REPOS: "https://github.com/acme/app.git https://gitlab.example.com/g/lib.git"' "both repos written"
has full '  MEMORY: "app=' "memory written"
has full "  hostPort: 5174" "second port written"
has full "cpus: 4" "cpus written"
has full "memory: 8GiB" "memory size written"
has full "  hostIP: 127.0.0.1" "forward binds 127.0.0.1"
if grep -q '^# *- guestPort: 5353' "$KANCHA_SETS/full.yaml"; then pass "commented hints kept"; else flunk "commented hints kept"; fi

bad "name with a slash" "invalid set name" "$vm" new a/b --repo "$repo"
bad "no repo and no terminal" "repo URL is required" "$vm" new norepo
bad "http repo URL" "https://host/path" "$vm" new x1 --repo http://github.com/a/b.git
bad "odd characters in repo URL" "unexpected characters" "$vm" new x2 --repo 'https://github.com/a/b;rm'
bad "two repos with one name" "would clone to the same folder" "$vm" new x3 --repo https://github.com/a/app.git --repo https://github.com/b/app.git
bad "port not HOST:GUEST" "HOST:GUEST" "$vm" new x4 --repo "$repo" --port 3000
bad "port not a number" "must be a number" "$vm" new x5 --repo "$repo" --port 3000:abc
bad "port out of range" "out of range" "$vm" new x6 --repo "$repo" --port 70000:3000
bad "host port listed twice" "listed twice" "$vm" new x7 --repo "$repo" --port 3300:3000 --port 3300:4000
bad "host port used by another set" "already forwarded by another set" "$vm" new x8 --repo "$repo" --port 3101:3000
bad "memory entry without a path" "REPO=PATH" "$vm" new x9 --repo "$repo" --memory app
bad "memory repo not in the set" "not in the set" "$vm" new x10 --repo "$repo" --memory other=/tmp/x
bad "memory path relative" "absolute or start with" "$vm" new x11 --repo "$repo" --memory app=src/app
bad "cpus not a number" "cpus must be a whole number" "$vm" new x12 --repo "$repo" --cpus two
bad "disk not a size" "disk must be a size" "$vm" new x13 --repo "$repo" --disk lots
bad "unknown option" "unknown option" "$vm" new x14 --repo "$repo" --nope
bad "flag without a value" "needs a value" "$vm" new x15 --repo
if ls "$KANCHA_SETS"/x*.yaml >/dev/null 2>&1; then flunk "no file written on failure"; else pass "no file written on failure"; fi

if command -v nc >/dev/null 2>&1; then
  port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])' 2>/dev/null || echo 48123)
  nc -l 127.0.0.1 "$port" >/dev/null 2>&1 &
  nc_pid=$!
  sleep 1
  bad "host port already listening" "already in use" "$vm" new busy --repo "$repo" --port "$port:3000"
  kill "$nc_pid" 2>/dev/null
  nc_pid=
fi

bad "existing set without a terminal" "pass --replace" "$vm" new full --repo "$repo"
ok "replace by flag" "$vm" new full --replace --repo https://github.com/acme/other.git
has full 'REPOS: "https://github.com/acme/other.git"' "replacement has the new repo"
has full "cpus: 4" "replace keeps the old cpus by default"
if grep -q '^  MEMORY:' "$KANCHA_SETS/full.yaml"; then flunk "stale memory entry dropped"; else pass "stale memory entry dropped"; fi
has full "  hostPort: 3101" "replace keeps the old ports by default"
n=$(find "$KANCHA_SETS" -name 'full.yaml.*.bak' | wc -l | tr -d ' ')
if [ "$n" = 1 ]; then pass "one backup written"; else flunk "one backup written ($n)"; fi
if grep -q 'gitlab.example.com' "$KANCHA_SETS"/full.yaml.*.bak 2>/dev/null; then pass "backup holds the old repos"; else flunk "backup holds the old repos"; fi
ok "replace can keep own ports" "$vm" new full --replace --repo "$repo" --port 3101:3000
valid full "replaced set merges and validates"
ok "ls ignores backups" sh -c "'$vm' ls | grep -c '\\.bak' | grep -qx 0"

# Prompts, driven through a pty.
if command -v expect >/dev/null 2>&1; then
  expect >"$work/out" 2>&1 <<EOT
set timeout 20
spawn $vm new talk
expect "Repo URLs" { send "$repo\r" } timeout { exit 1 }
expect "Ports to forward" { send "8081:8080\r" } timeout { exit 1 }
expect "Claude memory" { send "\r" } timeout { exit 1 }
expect "wrote" { } timeout { exit 1 }
expect eof
EOT
  rc=$?
  if [ "$rc" = 0 ] && grep -q 'hostPort: 8081' "$KANCHA_SETS/talk.yaml" && grep -q 'REPOS: "https://github.com/acme/app.git"' "$KANCHA_SETS/talk.yaml"; then
    pass "prompts write the set"
  else
    flunk "prompts write the set"
    sed 's/^/      /' "$work/out"
  fi

  expect >"$work/out" 2>&1 <<EOT
set timeout 20
spawn $vm new talk
expect "Replace" { send "\r" } timeout { exit 1 }
expect eof
EOT
  if grep -q 'not replaced' "$work/out" && ! ls "$KANCHA_SETS"/talk.yaml.*.bak >/dev/null 2>&1; then
    pass "replace defaults to no"
  else
    flunk "replace defaults to no"
    sed 's/^/      /' "$work/out"
  fi

  expect >"$work/out" 2>&1 <<EOT
set timeout 20
spawn $vm new talk
expect "Replace" { send "y\r" } timeout { exit 1 }
expect "Repo URLs" { send "\r" } timeout { exit 1 }
expect "Ports to forward" { send "none\r" } timeout { exit 1 }
expect "Claude memory" { send "\r" } timeout { exit 1 }
expect "wrote" { } timeout { exit 1 }
expect eof
EOT
  rc=$?
  if [ "$rc" = 0 ] && grep -q 'portForwards: \[\]' "$KANCHA_SETS/talk.yaml" && grep -q 'REPOS: "https://github.com/acme/app.git"' "$KANCHA_SETS/talk.yaml" &&
    ls "$KANCHA_SETS"/talk.yaml.*.bak >/dev/null 2>&1; then
    pass "replace by prompt keeps defaults, clears ports, backs up"
  else
    flunk "replace by prompt keeps defaults, clears ports, backs up"
    sed 's/^/      /' "$work/out"
  fi
  valid talk "prompted set with no ports merges and validates"

  # Retries: a bad answer prints the reason and asks the same question again.
  expect >"$work/out" 2>&1 <<EOT
set timeout 20
spawn $vm new again
expect "Repo URLs" { send "http://github.com/a/b.git\r" } timeout { exit 1 }
expect "https://host/path" { } timeout { exit 2 }
expect "Repo URLs" { send "$repo\r" } timeout { exit 3 }
expect "Ports to forward" { send "3000\r" } timeout { exit 4 }
expect "HOST:GUEST" { } timeout { exit 5 }
expect "Ports to forward" { send "3401:3000\r" } timeout { exit 6 }
expect "Claude memory" { send "other=/tmp/x\r" } timeout { exit 7 }
expect "not in the set" { } timeout { exit 8 }
expect "Claude memory" { send "app=/tmp/app\r" } timeout { exit 9 }
expect "wrote" { } timeout { exit 10 }
expect eof
EOT
  rc=$?
  if [ "$rc" = 0 ] && grep -q 'REPOS: "https://github.com/acme/app.git"' "$KANCHA_SETS/again.yaml" &&
    grep -q 'hostPort: 3401' "$KANCHA_SETS/again.yaml" && grep -q 'MEMORY: "app=/tmp/app"' "$KANCHA_SETS/again.yaml"; then
    pass "bad repo, port and memory answers are asked again"
  else
    flunk "bad repo, port and memory answers are asked again (expect exit $rc)"
    sed 's/^/      /' "$work/out"
  fi

  expect >"$work/out" 2>&1 <<EOT
set timeout 20
spawn $vm new again
expect "Replace" { send "y\r" } timeout { exit 1 }
expect "Repo URLs" { send "nope\r" } timeout { exit 2 }
expect "https://host/path" { } timeout { exit 3 }
expect "Repo URLs" { send "\r" } timeout { exit 4 }
expect "Ports to forward" { send "\r" } timeout { exit 5 }
expect "Claude memory" { send "\r" } timeout { exit 6 }
expect "wrote" { } timeout { exit 7 }
expect eof
EOT
  rc=$?
  if [ "$rc" = 0 ] && grep -q 'REPOS: "https://github.com/acme/app.git"' "$KANCHA_SETS/again.yaml" &&
    grep -q 'hostPort: 3401' "$KANCHA_SETS/again.yaml" && grep -q 'MEMORY: "app=/tmp/app"' "$KANCHA_SETS/again.yaml"; then
    pass "Enter after a rejection takes the default"
  else
    flunk "Enter after a rejection takes the default (expect exit $rc)"
    sed 's/^/      /' "$work/out"
  fi

  expect >"$work/out" 2>&1 <<EOT
set timeout 20
spawn $vm new eof
expect "Repo URLs" { send "nope\r" } timeout { exit 1 }
expect "https://host/path" { } timeout { exit 2 }
expect "Repo URLs" { send "\004" } timeout { exit 3 }
expect "no input" { } timeout { exit 4 }
expect eof
EOT
  rc=$?
  if [ "$rc" = 0 ] && [ ! -e "$KANCHA_SETS/eof.yaml" ]; then
    pass "end of input at a retry aborts without writing"
  else
    flunk "end of input at a retry aborts without writing (expect exit $rc)"
    sed 's/^/      /' "$work/out"
  fi

  # A carried-over memory entry for a repo that left the set must not trap the Enter key.
  expect >"$work/out" 2>&1 <<EOT
set timeout 20
spawn $vm new again
expect "Replace" { send "y\r" } timeout { exit 1 }
expect "Repo URLs" { send "https://github.com/acme/other.git\r" } timeout { exit 2 }
expect "Ports to forward" { send "\r" } timeout { exit 3 }
expect "Claude memory" { send "\r" } timeout { exit 4 }
expect "wrote" { } timeout { exit 5 }
expect eof
EOT
  rc=$?
  if [ "$rc" = 0 ] && ! grep -q '^  MEMORY:' "$KANCHA_SETS/again.yaml"; then
    pass "a stale memory default is dropped before the prompt"
  else
    flunk "a stale memory default is dropped before the prompt (expect exit $rc)"
    sed 's/^/      /' "$work/out"
  fi
else
  echo "skip  prompts (expect not installed)"
fi

exit "$fail"
