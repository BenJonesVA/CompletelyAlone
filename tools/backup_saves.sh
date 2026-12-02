#!/usr/bin/env bash
# Copies the game's user data folder (the real save included) to a
# timestamped backup before any manual or tool run:
#   tools/backup_saves.sh            -> ~/CompletelyAlone-save-backups/<YYYYmmdd-HHMMSS>/
# Read-only on the source; never deletes anything.
set -euo pipefail
SRC="${HOME}/.local/share/godot/app_userdata/Completely Alone"
DEST_ROOT="${CA_BACKUP_ROOT:-${HOME}/CompletelyAlone-save-backups}"
STAMP="$(date +%Y%m%d-%H%M%S)"
DEST="${DEST_ROOT}/${STAMP}"
if [ ! -d "$SRC" ]; then
	echo "backup_saves: no user data folder at $SRC (nothing to back up)" >&2
	exit 0
fi
mkdir -p "$DEST"
# Skip the rebuildable caches; keep saves, settings, logs and dev/ data.
rsync -a --exclude 'shader_cache/' --exclude 'vulkan/' "$SRC/" "$DEST/"
echo "$DEST"
