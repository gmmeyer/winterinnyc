#!/bin/bash
# Screenshot helper: tools/winter/shot.sh NAME CAM SPAWN [extra "--opt" ...]
# CAM is x,y,z,yaw,pitch (free camera) or - for the player's own view.
# Env: TIME (14:00), DATE (01-15), RENDERER (project default), SIZE, DELAY.
cd "$(dirname "$0")/../.." || exit 1
G=.tools/Godot.app/Contents/MacOS/Godot; name=$1 cam=$2 spawn=$3; shift 3
out="$PWD/.tools/shots/$name.png"; rm -f "$out"
args=(--solo=1 "--spawn=$spawn" "--screenshot=$out" "--screenshot_delay=${DELAY:-3}" "--date=${DATE:-01-15}" "--time=${TIME:-14:00}")
[ "$cam" != - ] && args+=("--cam=$cam")
perl -e 'alarm 100; exec @ARGV' $G --path . --resolution "${SIZE:-1600x900}" ${RENDERER:+--rendering-method $RENDERER} -- "${args[@]}" "$@" </dev/null >".tools/shots/$name.log" 2>&1
grep -E "screenshot\]|ERROR|SCRIPT|at: |rror" ".tools/shots/$name.log" | sort | uniq -c | head -20
