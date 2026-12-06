#!/bin/bash
# Task 5: is res/village_camp.png run-to-run noise?  Old code (22c6687) twice,
# this tree twice, all four compared afterwards (tools not needed: sha256sum).
# usage: bash task5_shots.sh
set -u
ROOT="C:/Users/jamie/Documents/Projects for Deepseek/ck_portrait"
G="C:/Users/jamie/Documents/Projects for Deepseek/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
export APPDATA="C:\Users\jamie\Documents\Projects for Deepseek\ck_portrait_appdata"
cd "$ROOT"
if [ ! -d .head2 ]; then
  git worktree add .head2 22c6687 >/dev/null 2>&1
  cp -r .godot .head2/ 2>/dev/null
fi

run_tree () {   # $1 = tree dir, $2 = out prefix
  local tree=$1 out=$2 D n
  cd "$tree" || return 1
  rm -rf "$out" "$out/post"
  mkdir -p "$out/res"
  D="$tree/$out"
  for n in grow_shot people_shot village_shot trees_shot yard_shot carriers_shot; do
    timeout 240 "$G" --path . --rendering-driver opengl3 -s res://tests/$n.gd > "$out/$n.log" 2>&1
  done
  cp screenshots/*.png "$out/res/" 2>/dev/null
  git checkout -- screenshots 2>/dev/null
  git clean -fdq screenshots 2>/dev/null
  for n in hud_shot menu_shot rts_shot; do
    mkdir -p "$out/$n"
    timeout 240 "$G" --path . --rendering-driver opengl3 -s res://tests/$n.gd -- --out="$D/$n/$( [ $n = hud_shot ] && echo "" || echo s)" > "$out/$n.log" 2>&1
  done
  echo "$out done"
}

run_tree "$ROOT/.head2" shots_oldA
run_tree "$ROOT/.head2" shots_oldB
run_tree "$ROOT" shots_newA
run_tree "$ROOT" shots_newB
echo ALLDONE
