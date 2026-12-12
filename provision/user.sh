#!/bin/bash
set -eu -o pipefail
mise use -g glab@1.135.0 gh@2.106.1 node@26.14.0
if ! command -v claude >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/claude" ]; then
  curl -fsSL https://claude.ai/install.sh | bash
fi
mkdir -p "$HOME/.config/kancha"
repos="{{.Param.REPOS}}"
for repo in $repos; do
  echo "$repo"
done > "$HOME/.config/kancha/repos"
memory="{{.Param.MEMORY}}"
for entry in $memory; do
  echo "$entry"
done > "$HOME/.config/kancha/memory-map"
