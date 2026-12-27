#!/bin/bash
# Screenshot helper: tools/winter/shot.sh NAME CAM SPAWN [extra "--opt" ...]
# CAM is x,y,z,yaw,pitch (free camera) or - for the player's own view.
# Env: TIME (14:00), DATE (01-15), SIZE, DELAY, SCENE (a scene to run).
# STABLE=1 runs a private mirror (.tools/stable-$USER_TAG): gameplay
# code from before the refactoring with the live shaders, world code, clothes and
# assets over it, so other people's half-done gameplay code can't break your
# picture. Give USER_TAG=yourname so mirrors don't collide.
cd "$(dirname "$0")/../.." || exit 1
root=$PWD; G=$root/.tools/Godot.app/Contents/MacOS/Godot; name=$1 cam=$2 spawn=$3; shift 3
mkdir -p .tools/shots; out="$root/.tools/shots/$name.png"; log="$root/.tools/shots/$name.log"; command rm -f "$out"
project=$root
[ -n "$STABLE" ] && project=$root/.tools/stable-${USER_TAG:-lead}
if [ -n "$STABLE" ] && [ -z "$NOSYNC" ]; then
  mkdir -p "$project"
  # The gameplay code from before the refactoring, everything else live.
  git archive 0004ac9 | tar -x -C "$project"; cp .tools/world_stable.tscn "$project/scenes/world.tscn"; python3 tools/winter/merge_globals.py "$project/project.godot"
  rsync -a --delete shaders/ "$project/shaders/"; rsync -a assets/ "$project/assets/"; rsync -a tests/ "$project/tests/"
  rsync -a --exclude traffic.gd --exclude trains.gd scripts/world/ "$project/scripts/world/"
  rsync -a --include 'npc_look.gd*' --include 'breath.gd*' --include 'winter_*' --exclude '*' scripts/npc/ "$project/scripts/npc/"
  git show 0004ac9:scripts/world/city_streamer.gd > "$project/scripts/world/city_streamer.gd"
  mkdir -p "$project/data"; [ -e "$project/data/tiles" ] || ln -s "$root/data/tiles" "$project/data/tiles"
  [ -d "$project/.godot" ] || rsync -a "$root/.godot/" "$project/.godot/"
  perl -e 'alarm 60; exec @ARGV' "$G" --headless --path "$project" --import </dev/null >"$log.import" 2>&1
fi
args=(--solo=1 "--spawn=$spawn" "--screenshot=$out" "--screenshot_delay=${DELAY:-3}" "--date=${DATE:-01-15}" "--time=${TIME:-14:00}")
[ "$cam" != - ] && args+=("--cam=$cam")
perl -e 'alarm 60; exec @ARGV' "$G" --path "$project" --resolution "${SIZE:-1600x900}" $SCENE -- "${args[@]}" "$@" </dev/null >"$log" 2>&1
grep -E "screenshot\]|ERROR|SCRIPT|at: |rror" "$log" | sort | uniq -c | head -20
