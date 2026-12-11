#!/bin/bash
# Full gate: every tests/test_*.gd except test_base.gd. Usage: gate.sh <name>
cd "C:/Users/jamie/Documents/Projects for Deepseek/ck_build2" || exit 1
NAME="${1:-gate}"
G="C:/Users/jamie/Documents/Projects for Deepseek/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
OUT="C:/Users/jamie/Documents/Projects for Deepseek/ck-qa/logs/$NAME"; mkdir -p "$OUT"; : > "$OUT/summary.txt"
for f in tests/test_*.gd; do n=$(basename "$f" .gd); [ "$n" = "test_base" ] && continue
  log="$OUT/$n.log"; timeout 300 "$G" --headless --path . -s "res://tests/$n.gd" > "$log" 2>&1; rc=$?
  line=$(grep -E '[0-9]+ passed, [0-9]+ failed' "$log" | tail -1); se=$(grep -c 'SCRIPT ERROR' "$log")
  echo "$n|$rc|$line|SCRIPT_ERROR=$se" >> "$OUT/summary.txt"; done
echo GATEDONE
