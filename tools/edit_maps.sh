#!/usr/bin/env sh
# Opens the Corner Kingdoms map editor (docs/MAP_EDITOR_PLAN.md).
#   tools/edit_maps.sh                     the editor window
#   tools/edit_maps.sh --quit-after 120    anything after the script's name goes
#                                          straight to Godot (a headless smoke run)
# Godot 4.7.2 is looked for beside this repo (../tools/godot/) unless GODOT says
# otherwise:  GODOT=/path/to/Godot tools/edit_maps.sh
# This script writes nothing; the editor only writes when you press Save.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
# Godot is a native program: in git-bash / MSYS it wants a Windows-style path.
if command -v cygpath >/dev/null 2>&1; then
	REPO=$(cygpath -m "$REPO")
fi
GODOT_BIN=${GODOT:-"$REPO/../tools/godot/Godot_v4.7.2-stable_win64.exe"}
if [ ! -f "$GODOT_BIN" ]; then
	echo "edit_maps: Godot 4.7.2 was not found at:" >&2
	echo "  $GODOT_BIN" >&2
	echo "Set GODOT to the Godot executable and run it again, e.g." >&2
	echo "  GODOT=/path/to/Godot_v4.7.2-stable_win64.exe tools/edit_maps.sh" >&2
	exit 1
fi
exec "$GODOT_BIN" --path "$REPO" res://scenes/map_editor.tscn "$@"
