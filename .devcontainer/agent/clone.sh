#!/usr/bin/env bash
# Clones the repository into the workspace volume and restores its dependencies once per container
set -euo pipefail

cd '/workspaces/az-platform-kite-agent'

if [ ! -d .git ]; then
    git clone 'https://github.com/msckite/az-platform-kite-agent.git' .
fi

# The marker is in the container, not in a volume: a new container has empty package caches
restored="$HOME/.kite-agent-restored"
if [ ! -f "$restored" ]; then
    # Nothing to restore
    touch "$restored"
fi
