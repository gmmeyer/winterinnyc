# Winter Manhattan: contract for everyone working on it

A walkable, bikeable, faithful winter Manhattan, built from the NYC Heroes
engine (this repo is a clone; the original at ../nycheroes must NEVER be
touched). Desktop only (macOS, Apple Silicon), Godot 4.7.2, **Forward+**. Web,
co-op, superpowers, thugs and combat are gone: the player is a normal person
who walks, jogs/runs and rides a bike. Realism first: a believable real city
the week after a snowstorm in January, not a cartoon.

## Running and seeing your work

    tools/winter/shot.sh NAME CAM SPAWN [--opt=value ...]   # PNG to .tools/shots/NAME.png

CAM is `x,y,z,yaw,pitch` (free camera; yaw 0 looks north, positive turns left)
or `-` for the player's own view. SPAWN is `x,y,z,yaw`. Env: TIME=HH:MM,
DATE=MM-DD, SIZE=WxH, DELAY=s. x is meters east and z meters south of
40.758,-73.9855 (Times Square); y meters above sea level (streets ~10-35).
Handy views: Times Square `13,16.1,-67,159.5,10 27,17,-105`; Central Park
`600,90,-1200,-30,-15 600,20,-1200`; Flatiron `-291,13.8,1711,167.1,13 -282,14,1672`.
More in tools/reference/views.json. LOOK at every screenshot you take (open
the PNG) and iterate until it looks right. Check the .log for SHADER ERROR
and SCRIPT ERROR. Godot is `.tools/Godot.app/Contents/MacOS/Godot`; always run
it with `</dev/null` and a time limit, and never leave one running.
`rm`/`cp`/`mv` are interactive aliases in zsh: use `command rm -f`.

After adding a `class_name` script or an asset, run
`Godot --headless --path . --import </dev/null` so the class/asset is known.

## Shared winter state

- Shader globals `snow_cover` (0..1), `snowfall` (0..1), `world_offset`
  (vec3). `shaders/winter.gdshaderinc` (included by toon.gdshaderinc) has
  `snow_amount(n, world_pos, exposure)` and `snow_color(world_pos)`.
  Don't edit winter.gdshaderinc, toon.gdshaderinc or night.gdshaderinc; ask
  for changes in your final report.
- `Winter` node (scripts/world/winter.gd) sets them and the weather.

## Player contract

- Class stays `Hero` (scripts/hero/hero.gd). Modes: `&"OnFoot"` (walk, run),
  `&"Bike"` (riding). `hero.horizontal_speed()`, `hero.grounded()`,
  `hero.facing`, `hero.velocity`, `hero.mode.name` are what others read.
- Clothes for player and pedestrians come from `NpcLook`
  (`NpcLook.paint_player(model)` for the player, `paint_pedestrian(model)`).

## Rules

- Work ONLY in the files your task names; others are editing the rest at the
  same time in this same checkout. No git commands that change anything
  (no commit, stash, checkout, reset): the lead commits.
- Follow the code's style (tabs, typed GDScript, comments that say why).
- No placeholder or stub code. Verify by running, and say what you verified.
- Final report: what changed, how to use it, known gaps. Under 25 lines.
