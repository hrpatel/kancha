#!/bin/sh
set -u

[ $# -eq 1 ] || {
  echo "usage: test/zed.sh <set>" >&2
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

expect_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else
    flunk "$1"
    echo "      want: $3"
    echo "      got:  $2"
  fi
}

export LIMA_HOME="${LIMA_HOME:-$HOME/.lima}"
export KANCHA_SETS="${KANCHA_SETS:-$HOME/.config/kancha/sets}"
real_home=$HOME
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home/.config/zed" "$tmp/bin"
cat >"$tmp/bin/zed" <<EOF
#!/bin/sh
printf '%s\n' "\$@" >"$tmp/zed-args"
EOF
chmod +x "$tmp/bin/zed"

zed_vm() {
  rm -f "$tmp/zed-args"
  HOME=$tmp/home PATH=$tmp/bin:$PATH "$vm" zed "$@" </dev/null 2>"$tmp/err"
}

cmd=$("$vm" ssh-command "$set")
expect_eq "ssh-command names the Lima ssh config" "$cmd" "ssh -F $LIMA_HOME/$set/ssh.config lima-$set"
if [ "$($cmd 'echo reached' </dev/null 2>/dev/null)" = reached ]; then pass "ssh-command reaches the VM"; else flunk "ssh-command reaches the VM"; fi

if zed_vm "$set"; then flunk "zed without a Zed connection fails"; else pass "zed without a Zed connection fails"; fi
if grep -q "\"host\": \"lima-$set\", \"args\": \[\"-F\", \"$LIMA_HOME/$set/ssh.config\"\]" "$tmp/err"; then
  pass "zed prints the ssh_connections entry"
else
  flunk "zed prints the ssh_connections entry"
fi
if [ -e "$tmp/zed-args" ]; then flunk "zed not launched without a connection"; else pass "zed not launched without a connection"; fi
if [ -e "$tmp/home/.config/zed/settings.json" ]; then flunk "Zed settings left alone"; else pass "Zed settings left alone"; fi

cat >"$tmp/home/.config/zed/settings.json" <<EOF
// a comment, as Zed writes
{
  "ssh_connections": [
    { "host": "lima-$set", "args": ["-F", "$LIMA_HOME/$set/ssh.config"] }
  ]
}
EOF
before=$(shasum "$tmp/home/.config/zed/settings.json")

home=$(limactl list --format '{{.Config.User.Home}}' "$set")
dirs=$("$vm" ssh "$set" 'cat ~/.config/kancha/repos' </dev/null 2>/dev/null | tr -d '\r' | sed 's|.*/||; s|\.git$||')
want=$(for d in $dirs; do echo "ssh://lima-$set$home/$d"; done)
first=$(echo "$dirs" | head -1)

zed_vm "$set"
expect_eq "zed opens every repo" "$(cat "$tmp/zed-args" 2>/dev/null)" "$want"
zed_vm "$set" "$first"
expect_eq "zed opens one named repo" "$(cat "$tmp/zed-args" 2>/dev/null)" "ssh://lima-$set$home/$first"
if zed_vm "$set" no-such-repo; then flunk "zed rejects an unknown repo"; else pass "zed rejects an unknown repo"; fi
expect_eq "Zed settings unchanged" "$(shasum "$tmp/home/.config/zed/settings.json")" "$before"

nozed=$tmp/nozed
mkdir -p "$nozed"
ln -s "$(command -v limactl)" "$nozed/limactl"
if HOME=$real_home PATH=$nozed:/usr/bin:/bin "$vm" zed "$set" </dev/null >/dev/null 2>"$tmp/err"; then
  flunk "zed missing from PATH fails"
elif grep -q "zed not found" "$tmp/err"; then
  pass "zed missing from PATH fails"
else
  flunk "zed missing from PATH fails"
fi

exit $fail
