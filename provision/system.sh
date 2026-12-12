#!/bin/bash
set -eu -o pipefail
export DEBIAN_FRONTEND=noninteractive
install -d -m 0755 /etc/apt/keyrings
if [ ! -f /etc/apt/sources.list.d/docker.list ]; then
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(sed -n 's/^VERSION_CODENAME=//p' /etc/os-release) stable" \
    > /etc/apt/sources.list.d/docker.list
fi
if [ ! -f /etc/apt/sources.list.d/mise.list ]; then
  curl -fsSL https://mise.jdx.dev/gpg-key.pub | gpg --dearmor -o /etc/apt/keyrings/mise-archive-keyring.gpg
  echo "deb [signed-by=/etc/apt/keyrings/mise-archive-keyring.gpg] https://mise.jdx.dev/deb stable main" \
    > /etc/apt/sources.list.d/mise.list
fi
packages=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin mise git curl build-essential ripgrep fd-find jq rsync ca-certificates)
upgraded=/var/lib/kancha/upgraded
if [ ! -f "$upgraded" ] || ! dpkg -s "${packages[@]}" >/dev/null 2>&1; then
  apt-get update
  apt-get install -y --no-upgrade "${packages[@]}"
fi
if [ ! -f "$upgraded" ]; then
  apt-get upgrade -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
  install -d /var/lib/kancha
  touch "$upgraded"
fi
usermod -aG docker "{{.User}}"
cat > /etc/profile.d/kancha.sh <<'PROFILE'
PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$PATH"
PROFILE
