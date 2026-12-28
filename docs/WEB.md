# Winter in Manhattan, the web game

An ordinary person walks, runs and bikes around a faithful Manhattan in winter, in a browser: a nice setting for
good computers, a light one for phones. No superpowers. Everything here is under `web/`; the Godot project around it
is only a reference to port from (never edit it), and its shaders and scripts know a lot about how the city's data is meant.

- `web/blood/` the engine and game, in **Blood** (pre-alpha language, compiled to WebAssembly). `gpu.blood` what the
  host lends us and the command recorder; `render.blood` the renderer; `sets.blood` instanced models with levels of
  detail; `mesh.blood` building meshes; `world.blood` tiles; `solid.blood` collision; `daylight.blood` sun and
  weather; `figure.blood` people's skeleton, moves, poses, reaching and skinning; `lamps.blood` a small example module; `root.blood` the game: exports, and the calls to every module.
- `web/shaders/` WGSL. `common.wgsl` (frame uniform `F`, noise, scanned materials, snow, `Surface`), `city.wgsl` and
  `model.wgsl` (the vertex stages your material file sits beside; read their headers), `lit.wgsl` (for see-through
  things). `ground.wgsl`, `bank.wgsl` and `snowfall.wgsl` are good examples.
- `web/host/` the thin TypeScript side: GPU, tiles, input, sound, page.
- `web/tools/shot.mjs` pictures from real Chrome.

## Work on it

    cd web && npm install            # once per checkout
    export WINTER_CITY=/Users/greg/work/winter/data/web    # the packed city (needed in a git worktree)
    ./build.sh                       # Blood -> public/winter.wasm (seconds)
    node tools/shot.mjs /tmp/mine view="at=-127,14.2,1445,3.8,4&time=13.5&weather=clear&still"
    PERF=1 ... | PHONE=1 ... | DO='winter.input(1, 87)' ...   # see the file's header
    ../.tools/blood/bin/blood check --all-errors       (main checkout's .tools; build.sh finds it itself)
    blood guide language | ownership | effects | traps | std | list      # read the first four before writing Blood
    blood map 'math.*' --sig                                             # a package's API

`at` is x, y, z, yaw, pitch (degrees; yaw 0 looks north, positive turns left). `still` freezes the clock; `&walk`
puts you there on foot (the engine finds the ground) instead of flying, `&bike` on the bike, and with `&fly` F leaves
the body where it is to look about, and lands there again.

    node tools/move.mjs [part ...]    # walks, runs and rides by the keys and stick at 20, 30 and 144 fps, and checks (about a minute)
    # (`cars`, `people`, `amid*` and `jams` have the traffic and the crowd in the way; the rest don't, and go the same every
    # time. `pockets` rides into tight spots from all round: add a place there when something wedges)
    TRY='{"at":"-133,14,1445,-29,0&walk","run":[{"seconds":4,"keys":["W",16]}]}' node tools/move.mjs    # plays that, prints where one is
**Look at your pictures**, compare them with real photos of winter New York in your mind, and keep going until they hold
up: at eye level, close and far, noon, dusk (time=16.8), night (time=19), clear and snowing. Zero errors printed.

The browser tile packer puts hand-modeled building materials in kind 14. Repack older browser tiles to use
`landmark_parts.wgsl`. Set `NYC_DATA_DIR` to the source data directory and `OUT` to the test pack's output directory
when running `tools/winter/pack_web.py` in a worktree, then point `WINTER_CITY` to that output.

### Bike docks, racks and snowbanks

The built tiles have each bike share station as one straight line of sections, across corners and curbs. Three steps, in this
order, put them right and pack the city (`NYC_DATA_DIR` is the data, `DOCKS` and `BANKS` the first two's folders, by
default `data/tiles/docks` and `data/tiles/banks`, `OUT` the pack; `pack_web.py` refuses to run without the docks):

    uv run --with numpy --with shapely --with zstandard python tools/winter/make_docks.py    # a minute
    uv run --with numpy --with zstandard python tools/winter/make_banks.py                   # no snow at docks, little at racks
    uv run --with numpy --with zstandard python tools/winter/pack_web.py
    REPORT=/tmp/found.json uv run --with numpy --with shapely python tools/winter/check_docks.py $OUT    # exits 1 if any stands wrong
    cd web && node tools/docks.mjs OUTDIR $DOCKS/docks.json /tmp/found.json                  # every station and 240 racks on sheets
    uv run --with numpy --with scipy --with shapely python tools/winter/mend_tunnels.py --city $OUT --out NEW    # 40 s
    uv run --with numpy --with scipy --with shapely python tools/winter/mend_walls.py --city NEW --out NEWER     # 30 s
    uv run --with numpy --with scipy --with shapely python tools/winter/seat_lanes.py --city NEWER --out LAST    # 30 s; use LAST

- `make_docks.py` finds the stations in the tiles and lays each on one straight stretch of real curb near where it was: in the
  parking lane, tails to the street, or on a wide sidewalk with 2.2 m left to walk; on two stretches, or shorter, only where
  nothing else fits. `RULES` says how far it keeps from everything: elevated railways' columns and walls (and 2 m behind the
  tails to back a bike out), stop lines, conifers' lowest boughs as well as their trunks. It takes out the parked cars in the way, leads people's
  lines round rows on sidewalks and sets every rack along the curb. `KEEP` and `CARTS` list the places the game itself puts
  things: **add yours there** when a quest or a scene uses a new street spot, and lay the docks again. A test compares
  it with `where.ts`, the carolers' corners and the decks' doors.
- `check_docks.py` measures the packed result with shapes of its own; `test_docks.py` tests both on a made-up block
  (`python -m unittest discover -s tools/winter -p 'test_*.py'`).
- A dock section's (type 20) and a rack's (type 12) numbers: `normal.x` is how the ground slopes to its right, `uv.y` to its
  front (m per m), and the point is on the ground at the posts' line. A section's front is where the bikes' tails point.

### Tunnels that stood out of the ground

The tiles' road tunnels are boxes with a ceiling 2 m over the road, and where the ground over one is lower than that, the box came
up through it: a bump in West Drive, a slab beside East Drive, walls across lawns. `mend_tunnels.py` goes over a finished pack and
writes another (never the same folder): it finds every such box, sinks its road (no steeper than one in ten, and never under the
rivers' level), brings lid and walls below the ground, and closes the mouth with a front and wing walls. Where there's no room
for a tunnel it leaves the road alone. `PITS` are holes in a street over a tunnel, filled by hand. **A pack without this step has the bumps back**: the game
no longer hides them itself. Only the near tiles hold the walls one meets; the far ones are changed to match.

### Walls of sunken roads, and cars in the asphalt

Two more steps, in this order, each from a finished pack to a new one; `test_lanes_walls.py` tests both.

- `mend_walls.py`: the walls along open cuts end a parapet (1 m) over the ground beside them, by the river over the road, and never
  under the ground's edge. `LEVELS` lists the places where the elevation data heaps a slope over an open highway (the FDR by E 38th St).
- `seat_lanes.py`: the lanes' heights are the road network's, the ground's the elevation model's, so cars drove waist-deep in the FDR
  and West Street. A lane just under the ground goes up onto it; one in a tunnel goes down, out of sight, until a bus fits.
  `--check` counts what's too low and exits 1 over 1000 m (12 km before, 0.7 km after: the last meters into tunnels).
- A lane's points but its first have in their last number how far the ground is over them, as a negative number. `traffic.blood`
  keeps what's too tall off such a lane where there's another way (`fits`), and a car whose roof would stick out of the
  street is `hidden`: not drawn, no lamps, nothing to bump into. A pack without these numbers works as before.

Handy views: Fifth Ave/29th `-127,14.2,1445,3.8,4`; Times Square `13,16.1,-67,159.5,10`; Flatiron
`-291,13.8,1711,167.1,8`; Broadway/72nd `350,27,-2333,118,0`; Central Park from the air `600,120,-1200,-30,-15`.

`PERF=1` reports `frame`, the GPU's time for the whole frame: trust that one. Passes overlap on Apple GPUs, so theirs are
only good for comparing with themselves.

    node tools/perf.mjs before=http://localhost:5301/ after=http://localhost:5302/    # two builds, turn about, and their ratio

A Mac's GPU clock wanders and other work slows it, so never compare two timings taken apart: `perf.mjs` alternates two running
builds at the four budget views (`ONLY=mall`, `PHONE=1`, `TURNS=`; its header has the rest). `CENSUS=1 node tools/shot.mjs ...`
counts the triangles of one frame by pipeline (with `&levels` in the view, by mesh too). How long a visitor looks at the opening sign:
`node tools/load.mjs before=URL after=URL` (a fresh browser each time, turn about; `MBPS=50` for a visitor's line, `PHONE=1`, `TURNS=`).

## December on the buildings

Round the doors and in the offices: the `holiday_*` block of `shaders/building.wgsl`, and the swag on stoop railings in
`fronts.wgsl`. All of it is picked per building by `picked(seed, salt)` (the seed rounded, so both shaders agree): wreaths
and lit garlands on house doors, lights along stoops and a few fire escapes, a tree or wreaths in big lobbies, a tree or a
string in a few office windows, and red and green top floors on very few tall office towers. Landmarks have none. Phones
keep wreaths, garlands and towers. The stoop's door is called from `facade()`, not `stoop()`: from there Metal lost the seed.

## The page, phones and sound

- `web/host/`: `ui.ts` the opening sign, corner line, settings sheet, keys and mouse; `touch.ts` the walk stick, look
  drag and buttons; `where.ts` corners, temperature and the Go to list; `prefs.ts` saved settings and the device's tier.
- Input kinds (`blood/input.blood`): 1/2 key down/up, 3 look, 4 stick, 5 wheel, 6 button, 7 pointer lock, 8 set
  (code 1 hour, 2 weather, 3 go to x z, 4 yaw in degrees, 5 look sensitivity, 6 leave quest x). Keys the player answers:
  Shift run, Space hop or bell, E bike, V first or third person, M the map; and see Quests for E, Q, X and L.
- `blood/player.blood` is one's own person: on foot, on the bike (`bike.blood` rides, `bike_model.blood` draws any number of
  bikes with `Bikes.add`), the camera, tracks and slush (`marks.blood`). `Player.facts` says what one does each frame. What
  moves and should stop a player goes into `things` in `game_frame` (`player.Obstacle`: cars and people do); `player.body` draws
  the body, in the crowd's clothes, and is the one place to swap it. S brakes.
- A bike is had only by unlocking one at the docks (`player_unlock.blood`: E, B or the Bike button within `UNLOCK_REACH` of a docked one;
  a tap, the green light, the clunk, it rolls back and round, 1.3 s). From then on it's one's own (`Player.owned`, `ride`): it stands
  wherever it's left, also across town, underground, through a reload (kept as `bike:`) and a change of quality, until another is unlocked;
  going somewhere from the list while riding, one arrives on it. By an empty dock it may be put back (Q), never must. With none at hand the key has
  the page say where the nearest is (`bikes=` from `root.blood`, put into words by `whereBikes` in `ui.ts`; docks count within the near
  tiles). `game_bike` gives a map its x, z, yaw and whether it's ridden.
- Ask the ground through `solid.blood`: `floor_under`, `footing` (over hairline gaps), `push_out`, `ray`, `bank_over` (plowed snow).
- The engine tells the page `state=hour,x,z,yaw,mode,weather,tiles awaited` four times a second (`root.blood`), and last two
  flags: below ground, and what the bike key does on foot (0 says where there's one, 1 one's own is at hand, 2 one to unlock).
  `mode` is `walk`, `seat` (in a quest's room: no walking buttons), `bike` (the Hop button reads Bell) or `fly`.
- Sound is `blood/audio.blood`: each frame it takes `audio.Facts` (where, how fast, grounded, on the bike, pedalling,
  braking, bell, hour, weather). `root.blood` fills it from `Player.facts`, which also
  has the surface underfoot, footfalls, skids, jolts and landings for finer sounds.
- In pictures from tools the page is left out; add `hud` to the query to see it, `cover` to see the opening.
  `node tools/page.mjs OUTDIR` drives the page on a desktop and a phone and checks it.
- Made offline: `tools/winter/make_corners.py` (`public/corners.json`, again when the tiles' street signs change) and
  `tools/winter/web_sounds.py` (`public/audio`).

## The map

M, the button under the settings', or the settings unfold it (not on the first morning, over the album or a letter, or while one is on the
way somewhere). `host/map.ts` is the small part that's always there: opening and closing, and the red arrow of the way one chose. The sheet
(`host/map/sheet.ts` and `.css`, its pictures in `pictures.ts`, and `map.bin`, 163 KB and gzip already) is fetched the first time it opens;
all of it has hashed names of the page's own, nothing to do with the city pack. Folded up it draws nothing.

It is turned 29 degrees, so uptown is up: in `sheet.ts` u runs across the island and v downtown, in meters. Two canvases: `ink` is the
printed sheet, drawn again when the view changes, `marks` what's pinned on it and oneself. What's in `marks` gives way by rank: names move
aside, then go. Stations are dots, and far off only the three nearest. Quests come from `quests.known()`, the rule of the settings' list, so a
small one isn't there before it's met; the running one's ring is at the place its goal line names (`sentTo`), or else where it began. "Take me there" is
the settings' own `go`. A place in `where.ts` is where one stands to look at a thing: `ITSELF` in `sheet.ts` has where the thing is, so a new place
needs a line there and a picture. The engine sends `bike=x,z` with every `state=`, or `bike=` when there's none standing anywhere. In the
subway the map shows the street above.

`tools/winter/make_map.py` draws `map.bin` from the built tiles (land, water, blocks, parks, bridges), `corners.json` (names), `subway*.blood` (stops)
and `docks.json` (stations); names of parks, rivers and neighborhoods are written in it. Run it again when any of those change; `--check` only says
whether the stops and stations still agree. `node tools/map.mjs OUTDIR [keys] [touch] [places]` checks all this and takes pictures;
`winter.map()` in the console tells the state.

## Quests

Small things to do, found by walking up to them or under "Things to do" in the settings ("Take me there"). Never forced: no
markers, one quiet line for the goal, X (or the × by it) to stop at any time, progress kept. `blood/quests.blood` is the stage they
share and `blood/market.blood` (Nora's list, Bryant Park) the example; `docs/QUESTS.md` is the plan.

**Adding one**: a file `blood/<name>.blood` with a struct that has `card()`, `load(stage, numbers)`, `update(stage, me, ...)`,
`draw(stage, renderer, crowd, ...)`, `leave(stage, me)` and `progress()` (what each is for: the head of `quests.blood`), then its
line at every place in `quests.blood` marked `a line per quest`. `root.blood` needs nothing. Only the active quest may set a goal or
take the camera or body; `update` and `draw` also run while it isn't active, so return early when the player is far.

What a quest calls, all of it on the `Stage` it's given (`s`) or the player (`me`):

| For | Call |
| --- | --- |
| Is the player there, looking at it | `quests.at(me, x, z, reach)`, `quests.away(me, x, z)` |
| Offer something (E, Enter, a touch button) | `if s.prompt("Rent skates") { ... }`, every frame it can be done |
| Use what's in the hand (Q, a click, a touch button) | `if s.can_use("Throw") { ... }`; `s.using` while it's held |
| Hold to aim, let go to throw | `s.can_use("Throw")`, then `s.aim` 0..1 draws the ring; on touch, dragging the held button turns the view |
| Let the player duck (C, a touch button) | `s.can_duck = true` every frame it's of use; `s.ducking` toggles, `me.stoop` 0..1 lowers body, camera and pace |
| Start, finish, the goal line | `s.begin(quests.MARKET)`, `s.end()`, `s.goal("...")` |
| Someone speaks, one line after another | `s.say("Nora", "...")` (who `""`: nobody), `s.quiet()`, `s.hush()` |
| A handwritten note (L) | `s.note(lines, struck_bits, sign, seconds_open)`, `s.no_note()` |
| Progress in the browser | `s.keep("market", [1, step, ...])` whole numbers, a version first; they come back in `load` |
| Something in a hand, in both persons | `me.hands.right.carry = .Cup` (`.Bag`, `.Palm`, `.None`), `.lift` 0..1; after `Player.draw`, if `.holds()`, put the model at `.grip()` |
| Move the body (skating) or seat it (a show) | `me.lead(player.Lead { x, y, z, yaw, vx, vz, eye, look }, pose)` every frame, `me.let_go()` |
| Take the camera | `s.film(quests.Shot { x, y, z, yaw, pitch, fov })` every frame; it eases there and back. `s.moving`: they want to walk |
| Sound | `let id = s.sound("market_coins")` once when near, `s.play(id, gain, x, z)`, `s.play_here(id, gain, rate)` |
| A room of its own, away from the city | `s.room = .Some(quests.Room { light, weather })` every frame: only sets with `SetSpec.indoors` are drawn, the city is neither drawn, moved nor heard. Move the player there and back yourself, behind `s.dark` (0..1, a fade) |
| The time of day | `s.evening()` moves the clock on to dusk, `s.hour = .Some(hour)` to any hour |
| Things in step with music | `h.sound_at(voice)`: seconds into the file as it's heard now, -1 when it's over |
| A model here and there | `quests.Thing.new(...)`, `.put(at, turn, scale, color)`, `.send(r)` once a frame |
| A sound that stays in a place, louder as one nears | a `quests.Heard` per source: `.keep(s, id, gain, x, z, reach, true)` every frame, or `.once(...)`, and `.stop(fade)` |
| Dusk, and snow | `s.clock(17.0)` once runs the day on to that hour; `s.snow(0.5)` every frame it should fall at least so hard |
| The big tree's lights | `lighting.blood` only: `places.Show` (dark, how high they're lit, the star) goes to `places.show` each frame |
| More people than have poses of their own | `crowd.act_as(r, at, yaw, look, k, walk)`: in the pose of the k-th who acted, or walking |
| People of its own | `crowd.act(r, cam, at, yaw, outfit, pose)` in the same order every frame, a pose only when `crowd.due(...)` (`people_cast.blood`; at most `cast_room`) |

E means the prompt while one is up, and the bike otherwise; riding, prompts only say to get off. The touch Bike button is always the
bike, and says what it would do (Find a bike, Unlock, Get on, Get off). The body being led, the player still looks round (`look` limits how far), and E, B and Space do nothing: read the
keys you want from `s` or add a field to `Stage` where `Quests.update` reads the input. Quests' people share `people.CAST` (56; phone 20)
places a frame: draw yours only when near. New sounds: `tools/winter/quest_sounds.py`; the tree's: `lighting_sounds.py`; recorded carols: `carol_sounds.py` (licenses: CREDITS.md).

Skating (`skating.blood` the quest, `skating_ice.blood` how one skates, `skating_pose.blood` how it looks, `skating_stage.blood`
drawing and sounds, `shaders/skating_cuts.wgsl` marks and shavings) leads the player with `me.lead`. It steps at 120 a second
whatever the frame rate, from the rink's middle; the boards are half planes from `RinkPlan`, and have the last word. Easy pushes
settle at 3.7 m/s, with Shift at 5.9; a hit of more than 4 m/s into the boards, or 3.3 into somebody, sits one down. `Lead` has
`roll` (the head leans), `far` (the view from behind stands back) and `skates` (no shoes; whoever leads draws what's there
instead). Places at a rink are told from its gate, so all three work alike. `People.on_ice` is whom the rinks' own skaters go
round and never into; `People.skates` is how near the camera they get skates. Sounds: `tools/winter/skating_sounds.py`.
`blood test --engine vm` holds the ice's unit tests, `node tools/move.mjs skating` plays all three rinks at 30 and 144 frames a second.

Bringing home a tree (`home.blood` the rules, the parlor's and what's saved; `home_folk.blood` Luc at the stand, the guests and Christmas
Eve; `home_stage.blood` drawing; `home_things.blood` firs and ornaments; `home_room.blood` the parlor and the apartment's solid; `home_back.blood` the rooms behind it;
`shaders/home_fir.wgsl` needles by procedure, `home_room.wgsl`) starts at the stand on Broadway at W 78th Street and ends behind a red door
on W 78th. The parlor is built the first time one goes in, drawn only with the camera in it, and is solid through a `Solid` of its
own (`room_solid`). It has these, for any quest:

| For | Call |
| --- | --- |
| A carried load on the shoulder, or tied to the bike | `me.hands.load` (0..1: slower, and the bike sways), `.carry = .Shoulder`; `people.berth` (m) makes people give way |
| Closing one's eyes, the clock | `s.dark` 0..1 (below 0 they make more of the light), `s.hour = .Some(19.6)` |
| Christmas Eve's weather, traffic and hush | `s.eve` 0..1 |
| Only the hush (few cars, no horns) | `s.calm` 0..1, every frame |
| Whether all of the city that was asked for has come | `s.city` |
| A room in a house of the city, its windows on the street (a hall out of the city's sight is `s.room`) | `s.indoors`; `Renderer.wall` (the outer wall's plane) and `Renderer.room` (its light), set every frame in it: past that plane no sun, sky, street lamps or snow, and `in_room(rel)` in WGSL says so |
| Floors, walls | `Quests.build` (a `Solid` pushed to `world.solids`); `Quests.near` for things that stand about |

**The rooms behind the parlor** (`home_back.blood`, plan at its top): a hall in line with the red door, off it the kitchen and the bathroom (its
frosted window on a light shaft), and the bedroom across the back with two windows on the yard, all within the real house's footprint. Whether the
parlor, the back or both are drawn is decided by where one stands and what the one way between them shows (`sees_through`). They have the parlor's two
looks. `INNER` and `OVER` are the walls, `BACK_FIXED` and `BACK_SETTLED` what stands in them; a `blood test` walks a body through every room, and
`node tools/move.mjs rooms` does it by the keys at 30 and 144 frames, in both views. In there `me.near_by` keeps the third-person camera close.
`Renderer.wall` is a slab: what's within it is indoors, so the yard is outdoors too. Setting 3 (`go`) given a place in the apartment while one is in it
moves one there. A thing's `Thing.new` radius is measured from where it's put, for these the red door: the bed is 14 m from it.

**Ornaments**: `keepsake` and `earned` in `home.blood` are the one table: a quest's saved id, its ornament, and which of its saved numbers
means it's been finished once. A quest that isn't there earns nothing. **When a quest changes what it saves, change `earned`.** `&eve` in
the address gives a trimmed tree with everything on it, for the chair by the tree (nothing is saved). Sounds: `tools/winter/home_sounds.py`.

**How the game begins** (`home_story.blood`; the page's `host/letter.ts`, `letter.css`): somebody new wakes in the bedroom on the first morning,
finds Lorraine's letter by the album in the parlor, puts a coat on and goes out onto the stoop. The parlor has two states, `Home.lived_in` (a tree,
an ornament earned or a paper snowflake: `at_home`), decided as one comes in: `settled_mesh` and `dressing_mesh` with `SETTLED`, or
`moving_mesh` (cartons, a mattress) with `MOVED`; what's in both is `furniture_mesh` and `FIXED`. The engine tells the page `story=room` (there's
something to wake up to: the button comes then, the rest of the city streams in behind the room), `up`, `out` (the title) and nothing; the page sets
`body[data-story]` (`bed`, `up`, `out`), by which `letter.css` hides what isn't of use, and sends settings 8 (from the beginning), 9 (awake) and
10 (all of the city has come). The door sticks until then (`street_there`). X and the touch Skip put one on the stoop at any point (Esc
frees the mouse and opens the settings, as everywhere). It saves `story:1,1` on going out or skipping, not before: a reload in the middle begins again.
It's shown once to everybody, unless the address has `at`, `eve`, `go`, `time`, `weather`, `bike`, `still`, `fly`, `walk` or `fov`, or a tool looks (no
`?cover`); `?story` shows it, and so does "Start from the beginning" in the settings, which loses nothing. **Every other plain visit starts in the
parlor**, up, dressed and facing the door (`begin_home`, setting 8 with 1; the page's button says "Click to come in"), with everything free at once; a tree
on its way home waits by the stoop. So does a change of quality made in there (`atHome` in `where.ts`). With any of those words in the address, and for
tools, it's Fifth Avenue. The letter and the card that comes after Christmas Eve lie on the table for good (Q). Sounds: `tools/winter/story_sounds.py`.
`quests.mjs` parts: `story-keys`, `story-touch`, `story-home`, `story-leave` (`quests_story.mjs`).

The choir (`carols.blood`, `carols_stage.blood`) has a recording for each corner, sung again and again to whoever comes near (`Heard.once`).
At the arch `choir_few` (the middle of a recording) and `choir_room` (its sides, with echo) start in the same frame, or not yet: how
loud the second is makes the choir small or full. `Outfit.sings` opens someone's mouth.

The page's side is `host/quests.ts`, `quests.css` and `handwriting.ts` (the note's letters). The engine sends it `prompt=`, `use=`,
`goal=`, `say=who|text`, `note=`, `keep=` and `quest=` lines; saved progress comes back as file 700 before the first frame.
`winter.quests()` in the console says what's shown. `node tools/quests.mjs OUTDIR` plays every quest from start to end by keys and by touch, and stops
halfway, reloads and goes on; name parts for less (`keys`, `skate-touch`, `lights-leave`, `carols-keys`, `tree`, `eve`, `windows-keys`, `photo-touch`, `album-old`, `decks-empire`, ...; `FULL=1` walks the tree all the way home); add a part for yours. `show_keys`, `show_touch` and
`show_leave` do the same for the show, and `show_whole` sits through all of it.

**The album** (`album.blood` what earns a stamp, `album_street.blood` the street's part of it, `people_wave.blood` waving back,
`home_album.blood` the book on the parlor table; the page's `host/album.ts`, `album.css`, and `stamps.ts`, which draws every stamp)
watches what the player does and what quests keep. A quest is finished once its third saved number (its own rule for the first eight:
`finished`) is 1 or more. Where one is gets looked at a few times a second, one-frame things (a bell, a hit) every frame. It saves
`album:1,day,day,...` (days since 1970 by stamp number, 1: before there was an album) and `strolls:` (parts of the long walks). To add a
stamp: a number at the end of `album.blood`'s list and `COUNT`, its title, line, hint and picture at the same place in `stamps.ts`, its
number on a page in `album.ts`; never renumber. Numbers a later version saved are kept. `winter.album()` in the console tells the state.
New stamps wait until nobody is speaking; a save from before the album gives its stamps in one line. Finished small quests hang paper
snowflakes in the parlor window (`album.small_done`).

**The windows** (`windows.blood` rules, `windows_front.blood` the row of invented stores, `windows_scenes.blood` what stands still behind
the glass, `windows_works.blood` what moves, `windows_stage.blood` the cart, onlookers and light) are put before real shops on Fifth at
49th; `windows.covers` keeps those shops' signs and awnings from poking through (`props.blood`).

**The photograph** (`photo.blood`, `photo_stage.blood`, `host/photo.ts`) narrows or widens the view so that an upright frame, two by
three, takes in the same on any screen; `HIGH` and `WIDE` are in `photo.blood`, `photo.ts` and `photo.css` alike. The engine sends
`photo=take|how good`; the page cuts the picture from the canvas right after that frame is drawn (`ui.drawn` in `main.ts`: a WebGPU canvas
is empty later) and keeps the best on `photo=keep`, as a small JPEG in `localStorage` (`winter.photos`, the newest three). It's never sent
anywhere; keep it so.

**The show** (`show.blood` and `show_*.blood`): the hall is built when one goes in and is 200 m under its own door. Everything on
stage follows from the time in the music: `show_steps.blood` says where each dancer is on which beat (with a test that nobody bumps
into anybody), `show_pose.blood` turns that into planted feet, kicks and linked arms, `show_stage.blood` has lights, curtain and
audience, `show_hall.blood` the building, `show_front.blood` the street side. The phone gets 18 dancers, medium 24, high 36. After changing
a dance, look: `node tools/show.mjs OUTDIR finale.60@0 ...` takes pictures at any beat from any view (setting 20, `winter.input(8,
20, seconds, view + 100)`, does it in the page; without the 100 the show plays on from there). Made offline: `tools/show_dancer.py`
(`public/show/dancers.bin`) and `tools/winter/show_music.py` (`public/audio/show_music.m4a`, whose beats and `show_steps.blood`'s are one table).

**The snowball fight** (`snowballs*.blood`, Sheep Meadow) is also what lets anyone scoop a ball wherever there's snow underfoot and they
look down at it. `snowballs.blood` has the rules and the player's hands, `_fly` the flight (steps of its own, so an arc is the same at any
frame rate; `blood test --engine vm` runs its tests) and what a ball meets, `_team` how the others play, `_pose` their bodies, `_stage` what's drawn. Powder, splats, dents and the snow
at the view's edges are one buffer of marks in `shaders/snowballs.wgsl`. Snow on a coat is `Outfit.snow` (two bits a place; `person.wgsl`),
for anybody in the crowd; `Citizen.hit` makes a passer-by brush it off (`people_snow.blood`). The export `game_snow` tells the tools the state
of the game and every ball. `quests.mjs` parts: `snow-keys`, `snow-touch`, `snow-leave`, and `snow-throws` (the same arc at 30, 60 and 144
frames a second; no ball through a wall, a tree or a person).

**The small ones** (`errands*.blood`, `snowplay*.blood`) are met by chance: `Quests.met` keeps one out of the page's list until it has saved something, which it does when
first noticed; then it's under "Small things". Each saves `<id>:1,step,times,active,...`. `errands.blood` has what they share and the lost
mitten, `_parcels` the three parcels (its `DOORS` are real doors of W 75th, 76th and 78th from the tiles, and get gold numbers), `_push` the cab in the snow
(`Traffic.also` is where cars stop for it), `_stoop` Mr. Booker's steps, `_favor` those of the neighbor on W 78th (Sam: `Home.neighbor` in
`home_story.blood`, out there while `Home.owed`), `_shovel` what both stoops share (a `Site` says where the steps are and where the snow goes), `_things` the models,
`_tracks` marks that stay on the ground (`shaders/prints.wgsl`: footprints, unshovelled snow, salt, a snowball's groove, a sled's runners). To
look at one, start beside it: `?walk&at=x,0,z,yaw,pitch`. Their sounds: `tools/winter/small_sounds.py`. `quests.mjs` parts (`quests_small.mjs`):
`mitten-keys`, `mitten-touch`, `mitten-leave`, `parcels-keys`, `push-keys`, `push-touch`, `stoop-keys`, `stoop-touch`, `stoop-leave`,
`favor-keys`, `favor-touch`, `favor-leave`.

`snowplay.blood` is Gerald, the snowman of Cedar Hill (`_stage` his looks and Wren's and Pop's): what's saved after `active` is where he
stands from the lawn's middle (x, z, each + 50 m, in cm), the way he looks (thousandths of a radian) and what he has on, so he's still there
the next time. `_sled` is Pilgrim Hill: `Ride.step` moves the sled 120 times a second in the hill's own space (s down the run, o to the right
of it) and has tests; `_hill` draws it, with the children on saucers. If trees move there, `POSTS` (what one can run into) has to follow. Parts:
`snowman-keys`, `snowman-touch`, `snowman-leave`, `snowman-dress`, `snowman-dress_touch` (from three balls on), `sled-keys`, `sled-touch`, `sled-leave`.
The tests run with `blood test --engine vm -k snowplay`.

## Faces

Everybody is one mesh and one shader, and everybody has a face of their own.

- `tools/heads.py` sculpts the head everyone shares (sockets, lids, nose, lips, ears, short hair, long hair, glasses) for
  `tools/tailor.py` (`public/people/wardrobe.bin`) and `tools/show_dancer.py`. Run both after changing it.
- `shaders/face.wgsl` makes it somebody's: `features` moves the vertices (jaw, nose, brow, age, a beard's thickness, a smile, an open
  mouth), `paint_face` draws brows, eyes, lids, lips, lines, beards and what the cold does to cheeks. It knows in millimeters where
  heads.py put things: change both. `person.wgsl` does the hair, and the hat over it.
- `blood/people_faces.blood` says whose is whose. `Face` is 16 bits (age, woman, hair, glasses, style, nose, jaw, beard, light
  eyes), which travel in an instance's `data.x` above the 8 bits of the bones' slot. Passers-by get theirs from the outfit's seed.
- **Someone with a name**: add a constant and a line in `known_face`, and give the outfit `who: people.THEM` wherever they appear.
  The face is then the same in every scene. The name in a caption finds the same constant (`called`), and that's whose mouth moves.
- Mouth, smile and attention (0..1 each) ride in the unused fourth number of the first three bones. `Quests` tells
  `crowd.hear` what's being said and `People.express` does the rest; there's nothing to call for an ordinary line. Blinking and
  small eye movements are the shader's; heads sway a little in `People.alive`.
- Only the two near levels (to 17 m) have modeled features, the finest to 6.5 m (2.4 m on a phone); the far ones are about as light as
  the old ones were. `deform` shapes a vertex once for this frame and the last, and `paint_face` asks for noise only where something
  uses it: keep both so. Time changes with `perf.mjs` against a third, unchanged build, which shows what is only the machine.

To look: `node tools/faces.mjs OUTDIR [page ...]` takes rows of five, pages 0 to 7 the people with names, 100 and up passers-by (`TIME`,
`TURN`, `TALK=1`, `PHONE=1`; its header has the rest). In the page: `winter.input(8, 22, page, meters)` and `winter.input(8, 23, degrees, talk)`.

## The subway

Two lines: the red 2 with eleven stops from Wall Street to 125th Street, and the yellow Q with nine, from Canal Street up Broadway and under Second
Avenue to 96th Street; eleven more stations they only pass. Stops of both have one numbering (`subway_ride.blood`: the red line's from 0, the
yellow's from `Q`; in the shader from 64). At Times Square one changes through a passage with two corners: at its middle `Subway.change` shifts the player
sideways into the other station, whose end of the passage is the same mesh, so nobody sees it happen. One goes down any of the stairs in
the tiles (props type 9) that `STAIRS` in `subway.blood` lists; the first of each stop is where one comes up. `BURIED` are stairs the data has
in a wall or the road: `Subway.on_the_street` drops them from a tile's props, with whatever stands in the others' way, and adds the one at
72nd Street the data lacks. `DUG` in `shaders/bank.wgsl` keeps snowbanks out of those that need it. The bike waits at the top, where it was left.

Below, everything is at (-5000, 40, 0), uptown to the north (-z): one platform of 128 m between two tracks, the same kit for every
station with its own colors, names and columns. The station moves, not the train: whoever rides stands still, and `Subway.slide` says
where the platform is, so nothing shakes them off their feet at any frame rate. Halfway through a ride (32 or 39 s) the player's
place above is moved to the next stop, whose tiles then have the rest of the ride to load. `subway_ride.blood` has the timetable and
the motion (numbers only, with tests), `_mesh` the shapes, `_solid` what one bumps
into, `_stage` drawing, `_folk` the people, `_quest` Winnie, `_busker`
the drummer (Times Square, 14th Street on both lines and 125th, 7:30 to 23:12), `_noise` the sounds. Materials: `shaders/subway.wgsl` and
`subway_glass.wgsl`. Everything it needs (0.9 MB in `public/subway/`) is loaded when one goes down. Signs and posters:
`tools/winter/subway_signs.py`; sounds: `tools/winter/subway_sounds.py`.

The doors wait for whoever stands in them, and the edge holds unless a train's doors are open there. Saved: `subway:1,step,times,from,to,rides,ends,nights`
(rides, whole lines and rides after midnight count for the album). A reload begins at home, as every
visit does, with the errand off; a change of quality down there puts one by the stairs of the stop above. Passers-by
go round every stair in the tiles (`people_stairs.blood`), whether one can go down it or not.
To look: `winter.input(8, 21, x, y)`, x the stop (the Q's from 19) plus hundredths for the moment (0.05: 5 s), y 0 the platform, 1 riding, 2 a train
coming in, 3 the mezzanine. `quests.mjs` parts (`quests_subway.mjs`, which runs the page's clock faster while it waits): `subway-keys`,
`subway-touch`, `subway-leave`, `subway-home`, `subway-end`, `subway-change`, `subway-30`, `subway-144`.

## A landmark of our own

`places_arch.blood` is Washington Square Arch, which the city's data has as a brick house. `CUTS` in `unpack.blood` takes such a building
out of its tiles, near and far, as they're unpacked (drawing and collision both); add a line there for another. `places.by_arch(x, y, z)`
is a point beside it.

### Small buildings

The city's records know a kiosk, a park's toilets or a fountain only as an outline, and the tiles fill each with plain brick (10 m tall
where the record has no height). `places_small.blood` has one table, `SMALLS`, of those that were wrong, found by going through every
small building on the island: where it is, what it really is, how high. `mend` in `unpack.blood` takes the brick away in every tile, or
scales it down to its height (`LOWER`); `off_the_ice` drops the trees and air conditioners that stood in it, and before an octagon's doors.

- A kind is one model, built at a usual size and stretched to each outline: `places_small_models.blood` (kiosk, granite and brick
  comfort stations, glass pavilion, gazebo, canopy, and Bryant Park's fountain and carousel), `places_monuments.blood` (Bennett
  Monument, Soldiers' and Sailors' Monument, Harlem's fire watchtower, Blackwell Island Light, the Naumburg Bandshell, the street
  elevator), `places_houses.blood` (72nd Street's two subway houses, Bowling Green's, Stuyvesant Square's octagons, the Fireboat House).
  `small_size` says the size it's built at, `small_dimensions` how far it's seen, `Small.stage` what one bumps into and its lamps.
- The kinds of `places_houses.blood` are drawn from outside only (`closed` in `places.blood`), so every face must be wound outward.
- The houses' brick is finish 10 of `places_material.wgsl`: running bond, laid along whichever way a wall faces. Signs' letters have no
  digits: `seventy_two` draws its own. `node tools/move.mjs houses` walks round each and up against every side (and over two mended tunnels).
- Another kiosk is one more line in the table. A new kind needs a number (its set is `FIRST_SMALL` on), a model and its size.
- `y` is the ground there; feet go 1 to 5 m below it, so slopes need no care. `yaw` is the front's (+z), as everywhere.
- A model's mesh is made when one of its places first comes into reach, two in a turn. Lamps and walls are laid out only near the camera.

`broad.blood` is the Stock Exchange at Broad and Wall Streets, modeled from code in its own space (x north along Broad Street, z out into it;
`broad.at`): `broad_exchange.blood` the building, `broad_street.blood` what stands before it, `broad_shapes.blood` the walls, moldings, columns
and the reader for the carvings, `broad_stone.wgsl` the one material (its first lines list what a corner's `data` means), `places_exchange.blood` the
spruce and wreaths. The figures of the pediment, the capitals and the like are sculpted by `tools/winter/make_broad_street.py` (with `sdf.py`; `--look DIR`
makes pictures of them) into `public/broad/carved_near.bin` and `carved_far.bin`, loaded as one comes near (a phone only gets the second). Its walls share
the block with others', so its `CUTS` go by the building's number too. `CLOSED` are the streets closed to cars: `unpack.blood` puts lane lines and
plowed banks there under the ground, `places.off_the_ice` leaves parked cars out, `traffic.blood` drives none in, and `ground.wgsl` (`by_exchange`, the
same numbers) lays them in stone.

`broad_hall.blood` is Federal Hall across Wall Street, in the same sets with a space of its own (`HALL_AT`; z out to Wall Street): the temple, the
steps and porch one can walk up, what's solid of them, and the people sitting and taking pictures there (`GUESTS`). Its bronze Washington is
`tools/winter/washington.py`, carved with the rest; run it with a file name's start for pictures of him alone.

`places_gracie*.blood` are Gracie Mansion in Carl Schurz Park: the house, its parts (`Face`, `board`, `window`, `rail`), and its grounds with the
`Solid` one walks on (`World.add_solid`). All are laid out on the house's own plan (`by_gracie`, `on_gracie`). `gracie.wgsl` paints by the tag in a
vertex's data. `CUTS` takes out the city's block there and a second one before the wing's door; `in_gracies_way` keeps the tiles' trees and lamps off
the house, the drive and the view of the front.

### Bethesda Terrace

The fountain, the terrace, the arcade and the stairs to the Mall, at 1236.75, -1813.25 (`/?at=1239.6,18.7,-1797.5,24,7&walk&time=12`).

- Space: x along the terrace's front (east), z from the Lake to the Mall, y from the plaza's bricks, turned 16.5 degrees from the city's; the
  fountain is the origin. `bethesda_terrace.blood` has every height and distance (`COURT`, `UPPER`, `MALL`, `FOOT`, `FRONT`, ...).
- `bethesda_ground.blood` cuts the snowfield, the false brick block, kerbs and snowbanks out of the city's one tile there as it's unpacked
  (`BETHESDA_CUTS`; `unpack.blood` calls it). New corners and indices go to the end of the tile's. `lanes` and `furnish` in `bethesda.blood` do the
  same for the traffic's paths, the lamps and the benches.
- `bethesda_build.blood` is the stonework's `Build`: `sweep`, `lathe`, `arcade`, `steps`, `floor`, `drift`, and `hit` for what one bumps into. Give
  whatever one can touch both a face and a `hit`.
- `bethesda_fountain.blood` is the stone basin and its snow, `bethesda_pieces.blood` balustrades and piers, `bethesda_people.blood` who's there.
- `shaders/bethesda.wgsl` paints all of it, by the tag in `data.x` (`T_*` in `bethesda_build.blood` are its `case`s). `trodden()` says where
  people walk, and is in Blood too (for footsteps): change both.
- The bronze is sculpted by code: `tools/bethesda/make.py` (its header has the command) writes `public/bethesda/near.bin` and `far.bin`,
  loaded within 650 m. Phones do without `near.bin`.
- `node tools/move.mjs bethesda` walks and rides all over it.
- `bethesda_washington.blood` is Washington Square's fountain, on the arch's line, of the same `Build` and paint (`node tools/move.mjs washington`).

## Street furniture

- `props.blood` places what stands on sidewalks and roofs (prop types 3 to 26 but trees), a set per kind; `props_shapes.blood` is the
  `Kit` it's built with, `props_models.blood` and `props_signs.blood` the models, `shaders/props*.wgsl` their paint.
- `signals.blood` is the traffic lights' clock. Drivers and walkers ask `signals.light(offset, renderer.time)`, `walk` and
  `time_to_change`; `props.wgsl` has the same numbers for the lamps, so change both.
- See-through parts of a set: a part whose material is `renderer.glass_material(name, o)` (see `model_glass.wgsl`).
- Sets and levels with no instance in reach are neither culled nor drawn (`Set.reaches`).
- Shadows cost as much as the picture: `SetSpec.cast` is the finest level shadows ever get, `coarse` the view from which they
  take one level cheaper still. `cull.wgsl` skips what a nearer cascade already covers whole (`covered`).
- Every level of a set needs as many parts as the first; fill in with an empty mesh (`NO_MESH` in `places.blood`).
- `props_shops.blood` is a table on the GPU of the shop signs around one: `signed_shop()` in `building.wgsl` gives a shopfront the
  kind and width of the sign over it. A new sign name needs its line in `SELLS`.
- `holiday_shops.wgsl` puts December in about every other shop window (`holiday_shop()`, called by `shopfront`; added to the
  building material in `render.blood`): lights, garland, wreaths, snowflakes, painted snow, a menorah, and displays by what the
  shop sells. Which shop and what it gets follow from its number, so it stays put. `SELLS` 10 (flowers) and 11 (books) exist
  for it alone.
- `props_docks.blood` keeps which dock slots have a bike, on phones too (drawn to 70 m); `Player.docking` says when one is taken or brought back. What one bumps
  into is the posts' line (`posts` in `player.blood`) and the bikes that are really there (`Props.near`).
- `Rink.plan` keeps furniture and trees off the ice (`off_the_ice` in `places_rinks.blood`, before anything sees the tile's points).
- Decorated firs have a third level for standing beside them (`fir_core`, `fir_boughs` in `places_trees.blood`, needles cut out by
  `places_fir.wgsl`), not on phones. Phones have firs of their own (`places_trees_phone.blood`, `places_fir_phone.wgsl`; the sellers' bound ones too):
  one opaque draw with no holes in it, a triangle to a twig, lights and balls as disks that turn to the eye. Each bough has a rank: walking away, the
  high ones fold up and the rest grow (`thinned`), so the levels change unseen. Change `RANKS` and the levels' distances together with it.

## Rules

- Space: x east, y up, z south, meters, from Times Square (40.758, -73.9855). World positions are f64 in Blood; f32
  is fine in instances. Yaw as the tiles' props say it: a front faces (sin yaw, 0, cos yaw), which `Inst.standing` does.
- Colors are linear in WGSL (`srgb()` converts). Physically plausible: snow albedo about 0.85, asphalt 0.1, brick 0.2 to
  0.3; `glow` near 1 looks like daylit white paint by day and blinding at night (the night exposure is ~10x).
  Night is `F.sun_color.w` (0..1). Ordinary materials never glow.
- Budget at the high tier, 1080p: the whole frame under 8 ms GPU on a good laptop, 60 fps. Draw things many times with one set, not
  many sets; 2-3 levels of detail; the last level tiny. The phone tier (`renderer.tier.level == 0`) gets a fraction:
  fewer kinds, shorter distances (`tier.detail` already halves sets' distances).
  WGSL: read textures outside `if`s (or with `textureSampleGrad`); fade patterns with `visible()` before they shimmer.
- New art: made by code, or CC0 only (add it to `CREDITS.md`). Downloads per visitor matter: keep a module's files under
  a couple of MB, smaller for phones.
- A module: one namespace, its own `web/blood/<name>.blood` and `web/shaders/<name>*.wgsl`, a struct held by `Game`, and a few lines
  in `root.blood` in the spirit of `lamps`: `tile(id, info, data)`, `gone(id)`, `update/draw(...)`. Give its functions
  that make GPU things `needs { engine.Host }`. Touch only your files, those lines, and the smallest additions to the engine you
  need (say which in your report).
- The tiles wind triangles clockwise (Godot's way); `Mesh` and glTF counter-clockwise. Files asked for with `Host.file_load`
  come through `file_ready` by number: each module has a hundred of its own (people 100, player 200, trees 300, props 400, cars 500, places 600, saved quests 700, quests' own files 800).
- Your last level of polish is snow: `snow_amount(normal, world, exposure)` and `snow_color(world)` put it on what faces the sky.
- Commit in your worktree's branch as you go (plain-English subject, no push). End with a short report: what works, how you checked
  it, picture paths, what's left, engine changes.

## Holiday windows of homes

`shaders/holiday_homes.wgsl` (in the buildings' material only) puts December in about a third of the homes above the
street: more in houses and brownstones, fewer in big towers. One choice per flat (the same flats the night lighting
uses), fixed by the building's seed: wreaths, warm or colored strings of lights (some twinkle), a tree behind the glass,
electric candles, a paper star or snowflakes, a menorah or a kinara. They glow while the flat is lit, and in most homes on
an evening timer. Phones draw only the wreaths and strings. To look at one kind, set `sort` in `holiday_flat` by hand
for a moment.

## On the web

`web/deploy.sh` builds and uploads the page, the packed city and the credits to https://www.winterinnyc.com (Cloudflare, only
files; `web/wrangler.jsonc`); `--dry-run` uploads nothing. It's apart from nycheroes.party's own Worker. Only when asked.

The list of places to go (`web/host/where.ts`): each puts one in sight of the thing itself. After changing it, `URL=... node tools/places.mjs OUTDIR` goes to every
one by its button and takes a picture; look at them.

**The observation decks** (`decks.blood` what they share: doors, elevator, viewers, looking closer; `decks_empire.blood`,
`decks_trade.blood`, `decks_edge.blood` a story each; `decks_build.blood` every mesh, solid, lamp and visitor; `shaders/decks_*.wgsl`)
stand on the city's own towers, drawn over them only when one is up there. `decks.top(k)`: a deck's middle and turn, +x toward Fifth, +z
downtown; `walkable` says where one may stand. The elevator is a set of its own under the streets (y -50; below -60 the player counts as
lost). Sounds: `tools/winter/deck_sounds.py`. For pictures, `winter.input(8, 20, 860 + k, n)` puts one on deck k (0 Empire State, 1
World Trade, 2 sky deck): n 0 by the elevator, 1 riding up, 2 down, or 10 + 1000 (10 x + 500) + 10 z + 500; in `perf.mjs` add `&cue=860,n`
to a view. Tests: `quests.mjs` `decks-empire`, `decks-trade`, `decks-edge` (keys), `decks-touch`, `decks-leave`, `decks-look` (only the view).

**From high up** `Renderer.aloft` goes from 0 to 1 between 140 and 240 m: wider shadow cascades, thinner haze, lit windows and street
light in the far tiles, and the far shores (`shore.blood`). On the street it is 0, and none of it is drawn. `Renderer.lens` thins the haze
for a long lens.
