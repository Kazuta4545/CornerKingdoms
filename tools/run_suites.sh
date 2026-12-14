#!/usr/bin/env bash
# usage: [CK_DIR=<worktree>] [APPDATA=<folder>] tools/run_suites.sh [logdir]
# Every tests/test_*.gd except test_base, one Godot process at a time.
# Prints one line per suite: name  "N passed, M failed"  SCRIPT_ERROR=n
# exit 0 only if every suite printed "0 failed" and no SCRIPT ERROR.
#
# The import pass first is not optional: a clone or a fresh asset leaves
# .godot/imported/ incomplete and Godot then silently falls back to its own
# font/atlas, which turns ~12 UI-fit suites red with no code change. The
# first import after adding PNGs once crashed on exit; a second run is clean.
set -u
# CK_DIR: the worktree to test (default: the main checkout).
cd "${CK_DIR:-C:/Users/jamie/Documents/Projects for Deepseek/CornerKingdoms}" || exit 9
GODOT="${GODOT:-C:/Users/jamie/Documents/Projects for Deepseek/tools/godot/Godot_v4.7.2-stable_win64_console.exe}"
LOG="${1:-C:/Users/jamie/Documents/Projects for Deepseek/ck-qa/logs/run}"
mkdir -p "$LOG"
: > "$LOG/summary.txt"
timeout 300 "$GODOT" --headless --path . --import > "$LOG/import.log" 2>&1
rc=$?
if [ "$rc" -ne 0 ]; then
	timeout 300 "$GODOT" --headless --path . --import > "$LOG/import.log" 2>&1
	echo "import retried (first exited $rc)"
fi
fail=0
for f in tests/test_*.gd; do
	name=$(basename "$f" .gd)
	[ "$name" = "test_base" ] && continue
	out=$(timeout 300 "$GODOT" --headless --path . -s "res://$f" 2>&1)
	printf '%s\n' "$out" > "$LOG/$name.log"
	line=$(printf '%s\n' "$out" | grep -E '[0-9]+ passed, [0-9]+ failed' | tail -1)
	errs=$(printf '%s\n' "$out" | grep -c 'SCRIPT ERROR')
	echo "$name|${line:-NO RESULT}|SCRIPT_ERROR=$errs" >> "$LOG/summary.txt"
	printf '%-28s %-24s SCRIPT_ERROR=%s\n' "$name" "${line:-NO RESULT}" "$errs"
	if [ -z "$line" ] || [ "$errs" -gt 0 ]; then fail=1; fi
	case "$line" in *" 0 failed") ;; *) fail=1;; esac
done
echo "---"
echo "suites=$(grep -c '|' "$LOG/summary.txt") failing=$(grep -vc ' 0 failed|' "$LOG/summary.txt")"
exit $fail
