#!/bin/bash
# Installs the agent CLIs, Claude Code and opencode, as single root-owned
# binaries in /usr/local/bin. Runs as root at image build time.
#
# Both upstream installers write into $HOME; they are pointed at a scratch
# home and the resolved binaries copied out, so the agent's own home (a
# volume that outlives the image) holds logins and state only, and the agent
# cannot replace the CLI it runs in. The images set DISABLE_AUTOUPDATER=1:
# rebuild the image to update.
#
#   CLAUDE_VERSION    a Claude Code version, "stable" or "latest" (default)
#   OPENCODE_VERSION  an opencode version; empty for the latest
set -euo pipefail

scratch="$(mktemp -d)"
trap 'rm -rf "${scratch}"' EXIT

HOME="${scratch}" bash -c 'curl -fsSL https://claude.ai/install.sh | bash -s -- "$1"' \
    _ "${CLAUDE_VERSION:-latest}"
install -m 0755 "$(readlink -f "${scratch}/.local/bin/claude")" /usr/local/bin/claude

if [ -n "${OPENCODE_VERSION:-}" ]; then
    HOME="${scratch}" bash -c 'curl -fsSL https://opencode.ai/install | bash -s -- --version "$1" --no-modify-path' \
        _ "${OPENCODE_VERSION}"
else
    HOME="${scratch}" bash -c 'curl -fsSL https://opencode.ai/install | bash -s -- --no-modify-path'
fi
install -m 0755 "$(readlink -f "${scratch}/.opencode/bin/opencode")" /usr/local/bin/opencode

claude --version
opencode --version
