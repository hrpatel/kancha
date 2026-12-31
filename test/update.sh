#!/bin/sh
set -u

[ $# -eq 0 ] || {
  echo "usage: test/update.sh" >&2
  exit 2
}
root=$(cd "$(dirname "$0")/.." && pwd)
vm=$root/vm
REAL_LIMACTL=$(command -v limactl) || {
  echo "limactl not found" >&2
  exit 1
}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
KANCHA_SETS=$work/sets
FAKE_LIMA=$work/lima
export KANCHA_SETS FAKE_LIMA REAL_LIMACTL
mkdir -p "$work/bin" "$FAKE_LIMA"
fail=0
repo=https://github.com/acme/app.git

# A stand-in for limactl that keeps each VM as a directory: its lima.yaml and a status file. Lima's
# own yq and edit still do the work on that lima.yaml. Every other command only logs.
cat >"$work/bin/limactl" <<'EOF'
#!/bin/sh
d=$FAKE_LIMA
case $1 in
  list)
    name=$4
    [ -d "$d/$name" ] || exit 0
    case $3 in
      '{{.Status}}') cat "$d/$name/status" ;;
      '{{.Dir}}') echo "$d/$name" ;;
      '{{.Config.User.Home}}') echo /home/test.guest ;;
    esac
    ;;
  template) exec "$REAL_LIMACTL" "$@" ;;
  stop)
    echo Stopped >"$d/$2/status"
    echo "stop $2" >>"$d/.calls"
    ;;
  start)
    for name; do :; done
    echo Running >"$d/$name/status"
    echo "start $name" >>"$d/.calls"
    ;;
  edit)
    shift
    for name; do :; done
    n=$#
    i=0
    for a; do
      i=$((i + 1))
      [ "$i" -lt "$n" ] || break
      set -- "$@" "$a"
    done
    shift "$n"
    echo "edit $*" >>"$d/.calls"
    "$REAL_LIMACTL" edit "$@" "$d/$name/lima.yaml"
    ;;
  *) echo "$*" >>"$d/.other" ;;
esac
EOF
printf '#!/bin/sh\nexit 0\n' >"$work/bin/rsync"
chmod +x "$work/bin/limactl" "$work/bin/rsync"
# A stand-in for the macOS application firewall tool.
cat >"$work/bin/fw" <<'FWEOF'
#!/bin/sh
case $1 in
  --getglobalstate) echo "Firewall is ${FAKE_FW_GLOBAL:-enabled}. (State = 1)" ;;
  --getappblocked) echo "Incoming connection to $2 is ${FAKE_FW_STATE:-blocked}." ;;
esac
FWEOF
chmod +x "$work/bin/fw"
KANCHA_FIREWALL_TOOL=$work/bin/fw
export KANCHA_FIREWALL_TOOL
PATH=$work/bin:$PATH
export PATH

pass() { echo "pass  $1"; }
flunk() {
  echo "FAIL  $1"
  fail=1
}

# mkvm NAME STATUS [vm new options]: a set, and a fake VM created from it.
mkvm() {
  name=$1
  status=$2
  shift 2
  "$vm" new "$name" --repo "$repo" "$@" </dev/null >/dev/null 2>&1 || {
    flunk "could not write the set $name"
    return 1
  }
  dir=$FAKE_LIMA/$name
  mkdir -p "$dir"
  {
    printf 'base: %s/base.yaml\n' "$root"
    cat "$KANCHA_SETS/$name.yaml"
  } >"$work/merged.yaml"
  "$REAL_LIMACTL" template copy --embed-all "$work/merged.yaml" "$dir/lima.yaml" >/dev/null 2>&1
  cp "$KANCHA_SETS/$name.yaml" "$dir/kancha-set.yaml"
  echo "$status" >"$dir/status"
  : >"$FAKE_LIMA/.calls"
}

# edit_set NAME [vm new options]: change the set file the way a person would.
edit_set() {
  name=$1
  shift
  "$vm" new "$name" --replace --repo "$repo" "$@" </dev/null >/dev/null 2>&1
}

calls() { cat "$FAKE_LIMA/.calls" 2>/dev/null; }

vmval() {
  "$REAL_LIMACTL" template yq "$FAKE_LIMA/$1/lima.yaml" "$2" 2>/dev/null
}

# upd NAME [options]: run vm update with no terminal; output in $work/out, status in $rc.
upd() {
  : >"$FAKE_LIMA/.calls"
  "$vm" update "$@" </dev/null >"$work/out" 2>&1
  rc=$?
}

says() {
  if grep -qF -- "$1" "$work/out"; then pass "$2"; else
    flunk "$2"
    sed 's/^/      /' "$work/out"
  fi
}

no_calls() {
  if [ -z "$(calls)" ]; then pass "$1"; else
    flunk "$1"
    calls | sed 's/^/      /'
  fi
}

check() {
  if [ "$1" = "$2" ]; then pass "$3"; else flunk "$3 (got '$1', want '$2')"; fi
}

# In sync.
mkvm sync Running --port 3401:3000
upd sync
check "$rc" 0 "in sync exits 0"
says "already has the cpus, memory, disk, ports and params" "in sync says so"
no_calls "in sync touches nothing"

# No VM.
"$vm" new novm --repo "$repo" </dev/null >/dev/null 2>&1
upd novm
check "$rc" 1 "no VM fails"
says "has no VM" "no VM says so"

# A running VM, no terminal, no --force.
mkvm run Running --port 3402:3000
edit_set run --port 3403:3000
upd run
check "$rc" 1 "running VM without a terminal or --force fails"
says "portForwards: 3402:3000 -> 3403:3000" "the plan shows the old and new ports"
says "pass --force" "it says how to proceed"
no_calls "nothing is stopped without consent"

# --force: stop, edit, start.
upd run --force
check "$rc" 0 "update --force succeeds"
check "$(calls | sed 's/ .*//' | tr '\n' ' ')" "stop edit start " "stops, edits, then starts"
check "$(vmval run '.portForwards[0].hostPort')" 3403 "the VM has the new port"
upd run
says "already has the cpus, memory, disk, ports and params" "drift is cleared after the update"
if grep -q "changed in keys" "$work/out"; then flunk "no residual drift after the update"; else pass "no residual drift after the update"; fi

# Forwards that only changed order are not a change, unless order can matter.
mkvm order Running --port 3601:3000 --port 3602:4000
edit_set order --port 3602:4000 --port 3601:3000
upd order
check "$rc" 0 "a reordered port list exits 0"
says "already has the cpus, memory, disk, ports and params" "a reordered port list is not a change"
no_calls "a reordered port list touches nothing"
edit_set order --port 3602:4000 --port 3603:3000
upd order
says "portForwards: 3601:3000 3602:4000 -> 3602:4000 3603:3000" "a reorder with a real change is reported"
mkvm same Running --port 3611:3000 --port 3612:3000
edit_set same --port 3612:3000 --port 3611:3000
upd same
says "portForwards" "reordering rules for one guest port is a change"

# A change of hostIP alone shows in the plan and is applied.
mkvm hip Running --port 3701:3000
sed 's/hostIP: 127.0.0.1/hostIP: 0.0.0.0/' "$KANCHA_SETS/hip.yaml" >"$work/h.yaml" && mv "$work/h.yaml" "$KANCHA_SETS/hip.yaml"
upd hip --force
check "$rc" 0 "a hostIP change updates"
says "portForwards: 3701:3000 -> 0.0.0.0:3701:3000" "the plan shows the new hostIP"
check "$(vmval hip '.portForwards[0].hostIP')" 0.0.0.0 "the VM has the new hostIP"
upd hip
says "already has the cpus, memory, disk, ports and params" "hostIP drift is cleared after the update"

# Resources, with a stopped VM: no prompt, no stop, no start.
mkvm res Stopped
edit_set res --cpus 3 --memory-size 6GiB --disk 60GiB
upd res
check "$rc" 0 "stopped VM updates without asking"
check "$(vmval res '.cpus')" 3 "cpus applied"
check "$(vmval res '.memory')" 6GiB "memory applied"
check "$(vmval res '.disk')" 60GiB "disk grown"
check "$(calls | sed 's/ .*//' | tr '\n' ' ')" "edit " "only edit runs on a stopped VM"
says "vm up res" "it says to run vm up"

# A smaller disk is skipped; the rest is applied.
edit_set res --cpus 4 --disk 20GiB
upd res
check "$rc" 0 "shrink with another change exits 0"
says "cannot shrink" "shrink is skipped with a warning"
check "$(vmval res '.cpus')" 4 "the rest is applied"
check "$(vmval res '.disk')" 60GiB "disk stays"
upd res
says "a disk cannot shrink, so only 'vm reset res' applies it" "the shrink stays reported as drift"

# Validation happens before anything is stopped.
mkvm neighbor Stopped --port 3501:3000
mkvm clash Running --port 3502:3000
sed 's/hostPort: 3502/hostPort: 3501/' "$KANCHA_SETS/clash.yaml" >"$work/c.yaml" && mv "$work/c.yaml" "$KANCHA_SETS/clash.yaml"
upd clash --force
check "$rc" 1 "a port used by another set fails"
says "already forwarded by another set" "it says why"
no_calls "nothing is stopped when validation fails"
edit_set clash --port 3502:3000
sed 's/^cpus: .*/cpus: -1/' "$KANCHA_SETS/clash.yaml" >"$work/c.yaml" && mv "$work/c.yaml" "$KANCHA_SETS/clash.yaml"
upd clash --force
says "cpus must be a whole number" "bad cpus fails"
no_calls "nothing is stopped for bad cpus"
printf 'cpus: [\n' >"$KANCHA_SETS/clash.yaml"
upd clash --force
check "$rc" 1 "an unreadable set fails"
says "cannot read" "an unreadable set says so"
no_calls "nothing is stopped for an unreadable set"
edit_set clash --port 3502:3000 --disk 20GiB
upd clash --force
no_calls "a skipped shrink alone changes nothing"

# Keys that update does not apply.
mkvm rest Stopped
printf 'timezone: Europe/Paris\n' >>"$KANCHA_SETS/rest.yaml"
upd rest
check "$rc" 0 "other keys changing exits 0"
says "changed in keys 'vm update' does not apply" "other keys are reported"
says "vm reset rest" "reset is named"
says "timezone" "the diff names the key"
if [ "$(calls | wc -l | tr -d ' ')" = 0 ]; then pass "other keys alone edit nothing"; else flunk "other keys alone edit nothing"; fi

# base.yaml and provision/ are compared with the snapshot, which an edit does not touch.
mkvm prov Stopped
touch -t 202001010000 "$FAKE_LIMA/prov/kancha-set.yaml"
upd prov
says "base.yaml changed since prov was created; 'vm reset prov' applies it" "base.yaml drift is reported"
says "user.sh changed since prov was created" "provision drift is reported"
edit_set prov --cpus 3
before=$(cksum <"$FAKE_LIMA/prov/kancha-set.yaml")
upd prov
check "$rc" 0 "update with base drift succeeds"
check "$(cksum <"$FAKE_LIMA/prov/kancha-set.yaml")" "$before" "the snapshot is not touched by an update"
upd prov
says "base.yaml changed since prov was created" "an update does not hide base.yaml drift"

# A VM from before snapshots keeps the mtime warning, and update still works.
mkvm old Stopped
rm "$FAKE_LIMA/old/kancha-set.yaml"
sleep 1
edit_set old --cpus 5
upd old
check "$rc" 0 "update works without a snapshot"
check "$(vmval old '.cpus')" 5 "cpus applied without a snapshot"
upd old
says "already has the cpus, memory, disk, ports and params" "no snapshot: nothing left to update"
mkvm legacy Stopped
rm "$FAKE_LIMA/legacy/kancha-set.yaml"
sleep 1
touch "$KANCHA_SETS/legacy.yaml"
upd legacy
says "has no snapshot to compare" "no snapshot: a newer set file is reported without a promise"
says "only 'vm reset legacy' applies them" "no snapshot: reset is named"

# Params: repos and the memory map reach a VM that already exists.
lib=https://github.com/acme/lib.git
mkvm par Running
edit_set par --repo "$lib"
: >"$FAKE_LIMA/.other"
upd par --force
check "$rc" 0 "adding a repo updates"
says "param.REPOS: $repo -> $repo $lib" "the plan shows the old and new repos"
check "$(vmval par '.param.REPOS')" "$repo $lib" "the VM has the new repos"
check "$(calls | sed 's/ .*//' | tr '\n' ' ')" "stop edit start " "a param change stops, edits, starts"
if grep -qF "echo '$lib'" "$FAKE_LIMA/.other"; then pass "the repo list is written into the VM"; else flunk "the repo list is written into the VM"; fi
upd par
says "already has the cpus, memory, disk, ports and params" "param drift is cleared after the update"
if grep -q "changed in keys" "$work/out"; then flunk "a param change is not residual drift"; else pass "a param change is not residual drift"; fi
edit_set par
upd par --force
says "lib leaves the set" "a removed repo is named"
says "stays in par" "it says the checkout stays"
check "$(vmval par '.param.REPOS')" "$repo" "the removed repo is gone from the VM's list"
edit_set par --memory app=/tmp/app
upd par --force
check "$(vmval par '.param.MEMORY')" "app=/tmp/app" "the memory map is applied"
mkvm badp Running
sed 's#^  REPOS: .*#  REPOS: "http://evil.example/x.git"#' "$KANCHA_SETS/badp.yaml" >"$work/b.yaml" && mv "$work/b.yaml" "$KANCHA_SETS/badp.yaml"
upd badp --force
check "$rc" 1 "a bad repo URL fails"
says "repo URL must be https" "it says why"
no_calls "nothing is stopped for a bad repo URL"
edit_set badp
sed 's/^  # MEMORY: .*/  MEMORY: "nope=\/tmp\/nope"/' "$KANCHA_SETS/badp.yaml" >"$work/b.yaml" && mv "$work/b.yaml" "$KANCHA_SETS/badp.yaml"
upd badp --force
check "$rc" 1 "a memory entry for a repo outside the set fails"
no_calls "nothing is stopped for a bad memory map"

# A port open to other machines: the firewall warning comes from vm up.
mkvm fwt Running --port 0.0.0.0:3801:3000
"$vm" up fwt </dev/null >"$work/out" 2>&1
says "blocks incoming connections" "a blocked firewall is reported"
says "--unblockapp" "the command to allow it is printed"
FAKE_FW_STATE=permitted "$vm" up fwt </dev/null >"$work/out" 2>&1
if grep -q "blocks incoming" "$work/out"; then flunk "no warning when the firewall permits it"; else pass "no warning when the firewall permits it"; fi
FAKE_FW_GLOBAL=disabled "$vm" up fwt </dev/null >"$work/out" 2>&1
if grep -q "blocks incoming" "$work/out"; then flunk "no warning when the firewall is off"; else pass "no warning when the firewall is off"; fi
"$vm" up sync </dev/null >"$work/out" 2>&1
if grep -q "blocks incoming" "$work/out"; then flunk "no warning for a loopback port"; else pass "no warning for a loopback port"; fi

# Prompts.
if command -v expect >/dev/null 2>&1; then
  mkvm ask Running
  edit_set ask --cpus 3
  : >"$FAKE_LIMA/.calls"
  expect >"$work/out" 2>&1 <<EOT
set timeout 30
spawn $vm update ask
expect "Stop ask to apply" { send "\r" } timeout { exit 1 }
expect eof
EOT
  if grep -q "not updated" "$work/out" && [ -z "$(calls)" ]; then pass "the stop prompt defaults to no"; else
    flunk "the stop prompt defaults to no"
    sed 's/^/      /' "$work/out"
  fi
  : >"$FAKE_LIMA/.calls"
  expect >"$work/out" 2>&1 <<EOT
set timeout 60
spawn $vm update ask
expect "Stop ask to apply" { send "y\r" } timeout { exit 1 }
expect "updated ask" { } timeout { exit 2 }
expect eof
EOT
  rc=$?
  check "$rc" 0 "answering y updates"
  check "$(vmval ask '.cpus')" 3 "answering y applies the change"
  check "$(calls | sed 's/ .*//' | tr '\n' ' ')" "stop edit start " "answering y stops, edits, starts"
else
  echo "skip  prompts (expect not installed)"
fi

exit "$fail"
