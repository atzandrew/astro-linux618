#!/usr/bin/env bash
# Run on LivingWall: copy the Mesa tree (edited here) and these scripts to
# Hydra's ~/Build/panvk-v9, where build.sh runs. One-way; Hydra's copy is
# disposable. HYDRA=user@host to override.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
HYDRA=${HYDRA:-atzero@192.168.0.218}
MESA=${MESA:-$HOME/Build/panvk-v9/mesa-fourfectvk}

ssh "$HYDRA" mkdir -p Build/panvk-v9/scripts
rsync -a --delete "$MESA/" "$HYDRA:Build/panvk-v9/mesa-fourfectvk/"
rsync -a --delete --exclude README.md "$HERE/" "$HYDRA:Build/panvk-v9/scripts/"
echo "synced $(git -C "$MESA" log --oneline -1) to $HYDRA"
