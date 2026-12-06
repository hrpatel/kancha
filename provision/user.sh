#!/bin/bash
set -eu -o pipefail
mise use -g glab@1.135.0
if ! command -v claude >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/claude" ]; then
  curl -fsSL https://claude.ai/install.sh | bash
fi
