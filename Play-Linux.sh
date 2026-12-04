#!/usr/bin/env bash
# ==============================================================================
# Project: Aegis-Hive — Quick Root Launcher (Linux)
# 1-Click execution for anyone downloading or cloning the repository on Linux.
# ==============================================================================
set -e

ROOT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
cd "$ROOT_DIR"

if [[ -f "$ROOT_DIR/builds/linux/aegis-hive.x86_64" && -f "$ROOT_DIR/builds/linux/aegis-hive.sh" ]]; then
    exec bash "$ROOT_DIR/builds/linux/aegis-hive.sh" "$@"
fi
exec bash "$ROOT_DIR/scripts/linux/aegis-hive.sh" "$@"
