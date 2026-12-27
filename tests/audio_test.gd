extends Node
## Headless check of the game's sound (with the dummy audio driver nothing is
## heard, but everything still plays): checks the bank loads and the city
## traffic bus is muffled, drives the hero walking and running on roads and in
## the park, jumping, riding the bike (pedalling, coasting, braking, the bell,
## dismounting), visits spots whose ambience differs (Times Square, Central
## Park by day, the avenue at night, high above Midtown), turns snowfall down
## and up for the snow hush, feeds fake traffic to GameAudio.set_traffic
## (Traffic paused meanwhile), switches the sound off and on, and prints what
## played. Ends with a list of checks.
## Run: godot --headless --path . res://tests/audio_test.tscn

const AVENUE := Vector3(0.485, 0.0, -0.875)
const OPEN_AVENUE := Vector3(420.0, 3.0, -220.0)
const TIMES_SQUARE := Vector3(0.0, 15.0, 0.0)
## The Great Lawn in Central Park.
const CENTRAL_PARK := Vector3(1800.0, 40.0, -2700.0)

var _world: Game
var _hero: Hero
var _city: CityStreamer
var _audio: GameAudio
var _traffic: Node
var _steps: Array[Dictionary] = []
var _index := -1
var _time := 0.0
var _checks: Array[String] = []
var _failed := 0
var _counts_before := {}
## Ticks the passing cars weren't all given engines (once they had been).
var _engine_gaps := 0


func _ready() -> void:
	_world = load("res://scenes/world.tscn").instantiate()
	add_child(_world)
	_world.get_node("PlayerInput").process_mode = Node.PROCESS_MODE_DISABLED
	_hero = _world.get_node("Hero")
	_city = _world.get_node("City")
	_audio = _world.get_node("Audio")
	_traffic = _world.get_node("Traffic")
	_check_loop_transitions()
	_check_bank()
	_check_buses()
	process_physics_priority = -20
	_steps = [
		_step("wait for the city to load", 30.0, Callable(), func() -> bool:
			return not _hero.frozen and _city.pending_count() == 0),
		_step("Times Square by day", 3.0, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				_teleport(TIMES_SQUARE)),
		_step("run along the avenue", 2.5, func(i: HeroInput, t: float) -> void:
			if t == 0.0:
				_teleport(OPEN_AVENUE)
				var hs := _hero.get_node("Sounds")
				var at := _hero.world_position()
				print("SURF ", at, " sample ", Soundscape.shared().sample(at), " surf ", hs._surface_at(at),
					" lanes ", _city.lanes_near(at, 2.5))
			_move(i)
			i.sprint_held = true),
		_step("run, then jump", 2.5, func(i: HeroInput, t: float) -> void:
			_move(i)
			i.sprint_held = true
			i.jump_held = t > 1.2 and t < 1.3),
		_step("pedal the bike", 3.5, func(i: HeroInput, t: float) -> void:
			if t == 0.0:
				_teleport(OPEN_AVENUE)
				_hero.set_mode(&"Bike")
			i.stick = Vector2(0.0, -1.0)),
		_step("coast on the bike", 1.5, func(i: HeroInput, _t: float) -> void:
			i.stick = Vector2.ZERO),
		_step("brake the bike", 1.2, func(i: HeroInput, _t: float) -> void:
			i.stick = Vector2(0.0, 1.0)),
		_step("ring the bike bell", 1.0, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				_ring_bell()),
		_step("dismount the bike", 0.6, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				_hero.set_mode(&"OnFoot")),
		_step("Central Park by day, walking", 4.0, func(i: HeroInput, t: float) -> void:
			if t == 0.0:
				_teleport(CENTRAL_PARK)
			if t > 1.0:
				_move(i)),
		_step("the avenue at night", 3.0, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				_teleport(OPEN_AVENUE)
				_world.time_of_day.set_clock(23.0)),
		_step("snowfall stops", 2.5, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				Winter.snowfall_now = 0.0),
		_step("snowfall picks up", 2.5, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				Winter.snowfall_now = 0.7),
		_step("hovering 600 m over Midtown", 4.0, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				_world.time_of_day.set_clock(15.5)
				_hero.frozen = true
				_hero.global_position = WorldOrigin.to_local(Vector3(0.0, 600.0, 0.0))
				_hero.velocity = Vector3.ZERO),
		_step("cars driving past", 3.0, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				_hero.frozen = false
				_teleport(OPEN_AVENUE)
				# Only these cars: Traffic's own reports (of the real cars, ten
				# times a second) would take the engines off them.
				_traffic.process_mode = Node.PROCESS_MODE_DISABLED
			_report_traffic(t)),
		_step("sound off", 1.5, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				_audio.set_muted(true)),
		_step("sound back on", 2.0, func(_i: HeroInput, t: float) -> void:
			if t == 0.0:
				_audio.set_muted(false)),
	]


func _physics_process(delta: float) -> void:
	if _index < 0:
		_index = 0
		_counts_before = _audio.play_counts.duplicate()
	var step := _steps[_index]
	_hero.input.clear()
	if step.apply.is_valid():
		step.apply.call(_hero.input, _time)
	_time += delta
	var finished: bool = _time >= step.seconds or (step.until.is_valid() and step.until.call())
	if not finished:
		return
	_report(step.name)
	_index += 1
	_time = 0.0
	if _index >= _steps.size():
		print("\nChecks:")
		for line in _checks:
			print("  " + line)
		print("%d of %d checks passed" % [_checks.size() - _failed, _checks.size()])
		get_tree().quit(1 if _failed > 0 else 0)


## Abrupt speed changes must glide in pitch, then settle on target; fading
## and lingering must still release the player and allow a restart.
func _check_loop_transitions() -> void:
	var player := AudioStreamPlayer.new()
	player.stream = SoundBank.streams(&"bike_freewheel")[0]
	add_child(player)
	var voice := LoopVoice.new(player, -10.0, 0.2)
	voice.target = 1.0
	voice.update(1.0 / 60.0, 6.0)
	_check("a loop fades in below its full gain", voice.on and voice.gain > 0.0 and voice.gain < 0.15)
	voice.pitch = 1.5
	voice.update(1.0 / 60.0, 6.0)
	_check("a pitch change glides instead of jumping", player.pitch_scale > 1.0 and player.pitch_scale < 1.1)
	for i in 120:
		voice.update(1.0 / 60.0, 6.0)
	_check("pitch settles on the requested speed", absf(player.pitch_scale - 1.5) < 0.01)
	voice.target = 0.0
	for i in 60:
		voice.update(1.0 / 60.0, 6.0)
	_check("a quiet loop lingers before stopping", voice.on and voice.gain < LoopVoice.SILENT)
	for i in 30:
		voice.update(1.0 / 60.0, 6.0)
	_check("a faded loop releases its player", not voice.on)
	voice.target = 1.0
	voice.pitch = 0.9
	voice.update(1.0 / 60.0, 6.0)
	_check("a restarted loop uses its new pitch", voice.on and is_equal_approx(player.pitch_scale, 0.9))
	voice.silence()
	_check("muting stops a loop immediately", not voice.on and voice.gain == 0.0)
	player.queue_free()


## Every sound in the bank has its files, loops loop, and the retired
## superhero and old city sounds are gone.
func _check_bank() -> void:
	SoundBank.load_all()
	var most := 2 if Quality.level() == Quality.Level.LOW else 99
	var missing := PackedStringArray()
	var not_looping := PackedStringArray()
	for sound: StringName in SoundBank.SOUNDS:
		var entry: Dictionary = SoundBank.SOUNDS[sound]
		var files := SoundBank.streams(sound)
		if files.size() != mini(int(entry.count), most):
			missing.append(str(sound))
			continue
		if entry.get("loop", false):
			for stream in files:
				if stream is AudioStreamOggVorbis and not (stream as AudioStreamOggVorbis).loop:
					not_looping.append(str(sound))
	_check("every bank sound loads all its files" + (": missing " + ", ".join(missing) if not missing.is_empty() else ""),
		missing.is_empty())
	_check("every loop in the bank loops" + (": " + ", ".join(not_looping) if not not_looping.is_empty() else ""),
		not_looping.is_empty())
	var retired := [&"thug_hurt", &"punch", &"slam", &"air_low", &"step_concrete", &"amb_birds", &"amb_crickets",
		&"web_release", &"takeoff", &"dive"]
	var present := PackedStringArray()
	for sound: StringName in retired:
		if SoundBank.SOUNDS.has(sound):
			present.append(str(sound))
	_check("the superhero and old sounds are out of the bank", present.is_empty())
	var winter := [&"step_snow", &"step_slush", &"bike_freewheel", &"bike_chain", &"bike_tire_snow",
		&"bike_brake", &"bike_bell", &"bike_kickstand", &"bike_dock", &"amb_winter_wind",
		&"amb_snow_hush", &"snow_plow", &"rink_skates"]
	var absent := PackedStringArray()
	for sound: StringName in winter:
		if not SoundBank.SOUNDS.has(sound) or SoundBank.streams(sound).is_empty():
			absent.append(str(sound))
	_check("the winter sounds are in the bank" + (": missing " + ", ".join(absent) if not absent.is_empty() else ""),
		absent.is_empty())


## The city traffic beds and engines go through a muffled bus under Ambience.
func _check_buses() -> void:
	var index := AudioServer.get_bus_index(GameAudio.MUFFLED_BUS)
	var filter: AudioEffect = AudioServer.get_bus_effect(index, 0) if index >= 0 and AudioServer.get_bus_effect_count(index) > 0 else null
	_check("the city's traffic bus is low-passed and 3 dB down",
		index >= 0 and filter is AudioEffectLowPassFilter
		and is_equal_approx(AudioServer.get_bus_volume_db(index), GameAudio.MUFFLED_DB)
		and AudioServer.get_bus_send(index) == &"Ambience")


func _report(step_name: String) -> void:
	var played := PackedStringArray()
	for sound: StringName in _audio.play_counts:
		var count: int = _audio.play_counts[sound] - int(_counts_before.get(sound, 0))
		if count > 0:
			played.append("%s x%d" % [sound, count])
	var new_counts := _audio.play_counts.duplicate()
	print("%-32s %4.1fs  played: %s\n%38s%s" % [step_name, _time, ", ".join(played) if not played.is_empty() else "-",
		"", _audio.status_text()])
	var beds := _audio.ambience.status_text()
	match step_name:
		"Times Square by day":
			_check("Times Square's traffic bed plays there", beds.contains("times_square"))
			_check("the day's street plays by day", beds.contains("traffic_day"))
			_check("winter wind blows in the street", beds.contains("winter_wind"))
			_check("falling snow hushes the street", beds.contains("snow_hush"))
			_check("no birds in winter", not beds.contains("birds"))
		"run along the avenue":
			_check("slush underfoot on the road", _played("step_slush", new_counts))
			_check("snow underfoot on the sidewalk", _played("step_snow", new_counts))
		"run, then jump":
			_check("a jump", _played("jump", new_counts))
		"pedal the bike":
			_check("the chain turns while pedalling", _loop_playing(HeroSounds.Loop.CHAIN))
			_check("the freewheel is quiet while pedalling", not _loop_playing(HeroSounds.Loop.FREEWHEEL))
			_check("tyres roll on the snow", _loop_playing(HeroSounds.Loop.TIRE))
			_check("the kickstand folds when mounting", _played("bike_kickstand", new_counts))
		"coast on the bike":
			_check("the freewheel ticks while coasting", _loop_playing(HeroSounds.Loop.FREEWHEEL))
			_check("the chain is quiet while coasting", not _loop_playing(HeroSounds.Loop.CHAIN))
			_check("tyres keep rolling on the snow", _loop_playing(HeroSounds.Loop.TIRE))
		"brake the bike":
			_check("the brake squeals", _played("bike_brake", new_counts))
		"ring the bike bell":
			_check("R rings the bike bell", _played("bike_bell", new_counts))
		"dismount the bike":
			_check("the kickstand comes down when dismounting", _played("bike_kickstand", new_counts))
			_check("the bike's loops stop on dismount", not _loop_playing(HeroSounds.Loop.TIRE))
		"Central Park by day, walking":
			_check("snow underfoot in the park", _played("step_snow", new_counts))
			_check("winter wind in the park", beds.contains("winter_wind"))
			_check("falling snow hushes the park", beds.contains("snow_hush"))
		"the avenue at night":
			_check("the night's street at night", beds.contains("traffic_night"))
			_check("no day street at night", not beds.contains("traffic_day"))
		"snowfall stops":
			_check("the snow hush fades when the snow stops", not beds.contains("snow_hush"))
		"snowfall picks up":
			_check("the snow hush comes back with the snow", beds.contains("snow_hush"))
		"hovering 600 m over Midtown":
			_check("wind up high", beds.contains(", wind "))
			_check("the city's far-off hum up high", beds.contains("city_far"))
			_check("no street up high", not beds.contains("traffic_day"))
		"cars driving past":
			_check("engines on passing cars", _audio.traffic.status_text().contains("4 engines") and _engine_gaps == 0)
		"sound off":
			_check("nothing plays with the sound off", beds.contains("none"))
		"sound back on":
			_check("beds come back with the sound on", not beds.contains("none"))
	_counts_before = new_counts


func _played(sound: String, counts: Dictionary) -> bool:
	return int(counts.get(StringName(sound), 0)) > int(_counts_before.get(StringName(sound), 0))


func _loop_playing(loop: HeroSounds.Loop) -> bool:
	var sounds := _hero.get_node("Sounds") as HeroSounds
	return sounds.loop_on(loop)


func _check(what: String, ok: bool) -> void:
	_checks.append(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_failed += 1


## Five cars on the avenue around the hero, driving along it at 12 m/s (and
## a free slot, which doesn't count); the nearest four keep an engine each
## all along (after the first half second).
func _report_traffic(t: float) -> void:
	var positions := PackedVector3Array([_hero.world_position()])
	var speeds := PackedFloat32Array([-1.0])
	for k in 5:
		var along := -40.0 + 20.0 * k + 12.0 * t
		positions.append(_hero.world_position() + AVENUE * along + Vector3(AVENUE.z, 0.0, -AVENUE.x) * 4.0)
		speeds.append(12.0)
	GameAudio.set_traffic(positions, speeds)
	if t > 0.5 and not _audio.traffic.status_text().contains("4 engines"):
		_engine_gaps += 1


func _move(input: HeroInput) -> void:
	input.move = AVENUE
	input.stick = Vector2(0.0, -1.0)


## Rings the bell the way the player's R key does.
func _ring_bell() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_R
	event.pressed = true
	var sounds := _hero.get_node("Sounds")
	sounds._unhandled_input(event)


## Moves the hero to a world position, standing on the ground there if there is any.
func _teleport(world_position: Vector3) -> void:
	var ground := _city.ground_height_at(world_position)
	if not is_nan(ground) and ground > 0.5:
		world_position.y = ground + 0.05
	_hero.global_position = WorldOrigin.to_local(world_position)
	_hero.velocity = Vector3.ZERO


func _step(step_name: String, seconds: float, apply := Callable(), until := Callable()) -> Dictionary:
	return {name = step_name, seconds = seconds, apply = apply, until = until}
