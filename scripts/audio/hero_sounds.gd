class_name HeroSounds
extends Node3D
## A hero's sounds (a child of every hero): footsteps timed to walking and
## running over packed snow or road slush, jumps and landings, and while
## riding the bicycle its freewheel ratchet, chain, tyres on snow, brake
## squeal, kickstand and dock clunk, and the bell on R. All of it is worked
## out from the hero's state, what other players see too, at the hero's
## position (3-D, fading with distance). One-off sounds go through GameAudio;
## the loops (the bicycle's) are this node's own players.

## Distance walked (m) before the next step, roughly a stride: walking strides
## are shorter than running ones.
const WALK_STRIDE := 0.55
const RUN_STRIDE_PER_SPEED := 0.22
## Below this speed (m/s) the hero isn't taking steps.
const STEP_SPEED := 0.45
## Where in the stride the step sound plays and how often the surface under
## the hero is checked (s).
const SURFACE_INTERVAL := 0.3
## A half-width (m) around the sidewalk walking lanes counts as sidewalk.
const SIDEWALK_RADIUS := 2.5
## Heroes further from the listener than this (m) keep their loops quiet.
const LOOP_RANGE := 120.0
## A loop that fades out keeps playing silently this long (s), so stopping
## and starting doesn't restart it.
const LOOP_LINGER := 3.0
## Impact (m/s) at which a landing thuds, and speed (m/s) at which the brake
## squeal can be heard.
const LAND_THUD := 6.0
const BRAKE_SPEED := 1.0
## Key that rings the bicycle bell (no project.godot action: handled here).
const BELL_KEY := KEY_R

enum Loop { FREEWHEEL, CHAIN, TIRE }
const BIKE_LOOPS: Array[StringName] = [&"bike_freewheel", &"bike_chain", &"bike_tire_snow"]

var hero: Hero

var _loops: Array[LoopVoice] = []
var _mode := &""
var _grounded := true
var _surface := &"step_snow"
var _surface_cooldown := 0.0
var _stride_distance := 0.0
var _braking := false
var _bike_brake_cooldown := 0.0


func _ready() -> void:
	hero = get_parent() as Hero
	if GameAudio.off():
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	SoundBank.load_all()
	# After the hero's own physics and anything that copies remote state.
	process_physics_priority = 20
	if hero.has_signal(&"landed"):
		hero.connect(&"landed", _on_landed)
	for sound in BIKE_LOOPS:
		var player := AudioStreamPlayer3D.new()
		var entry := SoundBank.entry(sound)
		var files := SoundBank.streams(sound)
		player.stream = files[0] if not files.is_empty() else null
		player.bus = &"SFX"
		player.unit_size = entry.get("unit", 6.0)
		player.max_distance = entry.get("reach", LOOP_RANGE)
		player.max_db = entry.get("db", 0.0)
		player.attenuation_filter_db = 0.0
		player.panning_strength = 0.8
		add_child(player)
		_loops.append(LoopVoice.new(player, entry.get("db", 0.0), LOOP_LINGER))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).physical_keycode == BELL_KEY:
		if not _is_local() or hero.frozen or not GameAudio.can_play():
			return
		if hero.mode == null or hero.mode.name != &"Bike":
			return
		GameAudio.play(&"bike_bell", hero.global_position + Vector3.UP * 1.15)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	var start := Time.get_ticks_usec()
	_update(delta)
	GameAudio.cost_usec += Time.get_ticks_usec() - start


func _process(delta: float) -> void:
	var start := Time.get_ticks_usec()
	_update_loops(delta)
	GameAudio.cost_usec += Time.get_ticks_usec() - start


func _update(delta: float) -> void:
	var mode: StringName = hero.mode.name if hero.mode else &""
	var grounded := hero.grounded()
	if hero.frozen or not GameAudio.can_play():
		# Nothing happens while frozen (or silent); catch up without sounds.
		_mode = mode
		_grounded = grounded
		for loop in _loops:
			loop.target = 0.0
		_stride_distance = 0.0
		return
	var at := hero.global_position
	if mode != _mode:
		_mode_changed(_mode, mode)
		_mode = mode
	# A jump: the soft thump of pushing off.
	if _grounded and not grounded and mode == &"OnFoot" and hero.velocity.y > 1.2:
		GameAudio.play(&"jump", at)
	_grounded = grounded
	_footsteps(delta, mode, grounded)
	_bike_state(mode)


func _update_loops(delta: float) -> void:
	var near := hero.global_position.distance_squared_to(GameAudio.listener()) < LOOP_RANGE * LOOP_RANGE
	for loop in _loops:
		if near and not hero.frozen and GameAudio.can_play():
			loop.update(delta, 6.0)
		else:
			loop.silence()


## Footsteps timed to distance covered on foot: a step every stride, shorter
## strides for walking, longer for running, so the rate rises with speed.
func _footsteps(delta: float, mode: StringName, grounded: bool) -> void:
	_surface_cooldown -= delta
	var speed := hero.horizontal_speed()
	if mode != &"OnFoot" or not grounded or speed < STEP_SPEED:
		_stride_distance = 0.0
		return
	var stride := WALK_STRIDE + RUN_STRIDE_PER_SPEED * minf(speed, 8.0)
	_stride_distance += speed * delta
	if _stride_distance < stride:
		return
	_stride_distance = fmod(_stride_distance, stride)
	if _surface_cooldown <= 0.0:
		_surface_cooldown = SURFACE_INTERVAL
		_surface = _surface_at(hero.world_position())
	# Walking quieter than jogging and running, and slightly pitched by pace.
	var walking := speed < 2.5
	var db := -5.0 if walking else 0.0
	var pitch := lerpf(0.92, 1.08, clampf((speed - 1.4) / 5.0, 0.0, 1.0))
	GameAudio.play(_surface, hero.global_position, db, pitch)


## Packed snow on parks, sidewalk lanes, roofs and bridges; slush on roads.
func _surface_at(world_position: Vector3) -> StringName:
	var spot := Soundscape.shared().sample(world_position)
	if world_position.y - spot.a > 4.0:
		return &"step_snow"  # roof or bridge, off the road
	if spot.r > 0.55:
		return &"step_snow"  # park
	if _near_sidewalk(world_position):
		return &"step_snow"
	return &"step_slush"


## Whether the spot is within SIDEWALK_RADIUS of a sidewalk walking lane.
func _near_sidewalk(world_position: Vector3) -> bool:
	var city := hero.get(&"city") as CityStreamer
	if city == null:
		return false
	var lanes := city.lanes_near(world_position, SIDEWALK_RADIUS)
	if lanes.is_empty():
		return false
	var point := Vector2(world_position.x, world_position.z)
	var limit := SIDEWALK_RADIUS * SIDEWALK_RADIUS
	for lane in lanes:
		if lane.is_empty():
			continue
		var previous := Vector2(lane[0].x, lane[0].z)
		if previous.distance_squared_to(point) < limit:
			return true
		for i in range(1, lane.size()):
			var next := Vector2(lane[i].x, lane[i].z)
			if _segment_distance_squared(point, previous, next) < limit:
				return true
			previous = next
	return false


static func _segment_distance_squared(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var length := ab.length_squared()
	var t := clampf((point - a).dot(ab) / length, 0.0, 1.0) if length > 1e-8 else 0.0
	return point.distance_squared_to(a + ab * t)


## The bicycle's loops: freewheel ratchet when coasting, chain while pedalling,
## tyres rolling on snow, and a brake squeal on braking or skidding. Speed sets
## their pitch and loudness; the Bike mode's optional pedalling, braking and
## skid properties (read with get) decide which are heard.
func _bike_state(mode: StringName) -> void:
	var speed := hero.horizontal_speed()
	if mode != &"Bike":
		for loop in _loops:
			loop.target = 0.0
		_braking = false
		return
	var bike := hero.get_node_or_null("Bike")
	var pedalling := bool(bike.get(&"pedalling")) if bike else false
	var braking := float(bike.get(&"braking")) if bike else 0.0
	var skid := float(bike.get(&"skid")) if bike else 0.0
	var rolling := smoothstep(0.15, 1.2, speed)
	# Coasting: the pawls tick; faster wheels tick quicker and louder.
	var coasting := 0.0 if pedalling else rolling
	_loops[Loop.FREEWHEEL].target = coasting
	_loops[Loop.FREEWHEEL].pitch = clampf(0.45 + 0.28 * speed, 0.4, 2.8)
	# Pedalling: the chain and sprockets turn softly.
	_loops[Loop.CHAIN].target = rolling if pedalling else 0.0
	_loops[Loop.CHAIN].pitch = clampf(0.65 + 0.11 * speed, 0.65, 1.55)
	# Tyres on packed snow: always there, swelling as the bike picks up speed.
	_loops[Loop.TIRE].target = 0.12 + 0.88 * smoothstep(0.6, 7.5, speed)
	_loops[Loop.TIRE].pitch = clampf(0.68 + 0.055 * speed, 0.65, 1.35)
	# The brake squeal is a short one-shot, not a loop: on braking or skid.
	_bike_brake_cooldown -= get_physics_process_delta_time()
	var holding := braking > 0.15 and speed > BRAKE_SPEED
	if (holding or skid > 0.2) and not _braking and _bike_brake_cooldown <= 0.0 and speed > BRAKE_SPEED:
		_bike_brake_cooldown = 0.35
		var amount := clampf(maxf(braking, skid), 0.0, 1.0)
		GameAudio.play(&"bike_brake", hero.global_position + Vector3.DOWN * 0.3,
			lerpf(-7.0, -1.0, amount), lerpf(0.92, 1.12, clampf(speed / 8.0, 0.0, 1.0)))
	_braking = holding or skid > 0.2


func _mode_changed(from: StringName, to: StringName) -> void:
	var at := hero.global_position + Vector3.DOWN * 0.8
	if to == &"Bike":
		var bike := hero.get_node_or_null("Bike")
		if bike and bike.has_method(&"near_dock") and bike.call(&"near_dock"):
			GameAudio.play(&"bike_dock", at)
		else:
			GameAudio.play(&"bike_kickstand", at)
	elif from == &"Bike":
		GameAudio.play(&"bike_kickstand", at)


func _on_landed(impact_speed: float) -> void:
	if hero.frozen or not GameAudio.can_play():
		return
	if impact_speed >= LAND_THUD:
		GameAudio.play(&"land", hero.global_position, 0.0, clampf(0.9 + 0.03 * impact_speed, 0.9, 1.2))


func _is_local() -> bool:
	# Only our hero (in the "player" group) rings its bell.
	return hero.is_in_group(&"player")


## Whether a loop (Loop) can be heard (for tests).
func loop_on(loop: Loop) -> bool:
	return _loops[loop].on and _loops[loop].gain >= LoopVoice.SILENT
