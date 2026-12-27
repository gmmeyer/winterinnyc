class_name SoundBank
## Every sound the game plays and how: its files, loudness, pitch spread, bus,
## how far it carries and how many may play at once. The files are Ogg
## Vorbis in assets/audio/ (mono positional effects, stereo recorded beds):
## the winter sounds (steps, bikes, wind, snow) are synthesized by
## tools/winter/make_sounds.py; the rest are made by
## tools/audio/build_sounds.py (some synthesized there, the rest cut from CC0
## recordings; CREDITS.md lists them). A sound with several files plays a random one, never the same one
## twice in a row; phones (Quality's low preset) load two at most, since
## browsers keep every sound decoded (at the web audio mix rate, stereo).
##
## Per sound:
##   count   files: <name>.ogg for one, <name>_1.ogg .. <name>_<count>.ogg
##   db      loudness (files are normalized, so these set the mix)
##   pitch   random pitch spread, +- this fraction
##   unit    distance (m) out to which it plays at full loudness; it then
##           falls off 6 dB per doubling (inverse distance)
##   reach   distance (m) past which it isn't played at all (it fades to
##           nothing there)
##   voices  how many may play at once (the oldest is cut off for a new one)
##   gap     seconds before it may start again (anywhere)
##   bus     "SFX" (default), "Ambience" or "UI"
##   loop    loops (beds and engines, played by their own players)

const DIR := "res://assets/audio/"

const SOUNDS := {
	# The hero on foot (HeroSounds): packed snow underfoot, road slush.
	&"step_snow": {count = 6, db = -15.0, pitch = 0.08, unit = 3.0, reach = 35.0, voices = 4},
	&"step_slush": {count = 4, db = -14.0, pitch = 0.08, unit = 3.0, reach = 35.0, voices = 4},
	&"jump": {count = 3, db = -13.0, pitch = 0.1, unit = 4.0, reach = 50.0, voices = 2},
	&"land": {count = 3, db = -9.0, pitch = 0.08, unit = 5.0, reach = 80.0, voices = 2},
	&"splash": {count = 2, db = -7.0, pitch = 0.08, unit = 6.0, reach = 100.0, voices = 2},
	&"swim": {count = 3, db = -15.0, pitch = 0.1, unit = 4.0, reach = 40.0, voices = 2},

	# The bike (HeroSounds plays its loops; the bell is R).
	&"bike_freewheel": {count = 1, db = -10.0, unit = 4.0, reach = 45.0, loop = true},
	&"bike_chain": {count = 1, db = -10.0, unit = 3.0, reach = 35.0, loop = true},
	&"bike_tire_snow": {count = 1, db = -13.0, unit = 3.5, reach = 50.0, loop = true},
	&"bike_brake": {count = 1, db = -9.0, pitch = 0.05, unit = 4.0, reach = 55.0, voices = 2},
	&"bike_bell": {count = 2, db = -8.0, pitch = 0.03, unit = 10.0, reach = 150.0, voices = 2, gap = 0.08},
	&"bike_kickstand": {count = 1, db = -9.0, pitch = 0.05, unit = 5.0, reach = 60.0, voices = 2},
	&"bike_dock": {count = 1, db = -8.0, pitch = 0.02, unit = 8.0, reach = 100.0, voices = 2},

	# The city (CityAmbience, TrafficSounds).
	&"horn": {count = 5, db = -9.0, pitch = 0.04, unit = 25.0, reach = 500.0, voices = 2, gap = 1.2, bus = &"Ambience"},
	&"siren": {count = 2, db = -12.0, pitch = 0.03, unit = 80.0, reach = 1500.0, voices = 1, bus = &"Ambience"},
	&"dog": {count = 2, db = -17.0, pitch = 0.06, unit = 30.0, reach = 600.0, voices = 1, gap = 6.0, bus = &"Ambience"},
	&"engine": {count = 1, db = -17.0, unit = 6.0, reach = 70.0, loop = true, bus = &"Ambience"},
	&"amb_traffic_day": {count = 1, db = -12.0, loop = true, bus = &"Ambience"},
	&"amb_traffic_night": {count = 1, db = -13.0, loop = true, bus = &"Ambience"},
	&"amb_city_far": {count = 1, db = -16.0, loop = true, bus = &"Ambience"},
	&"amb_times_square": {count = 1, db = -13.0, loop = true, bus = &"Ambience"},
	&"amb_water": {count = 1, db = -13.0, loop = true, bus = &"Ambience"},
	&"amb_winter_wind": {count = 1, db = -14.0, loop = true, bus = &"Ambience"},
	&"amb_snow_hush": {count = 1, db = -12.0, loop = true, bus = &"Ambience"},
	&"amb_wind": {count = 1, db = -16.0, loop = true, bus = &"Ambience"},
	&"snow_plow": {count = 1, db = -15.0, unit = 12.0, reach = 140.0, loop = true, bus = &"Ambience"},
	&"rink_skates": {count = 1, db = -16.0, unit = 8.0, reach = 60.0, loop = true, bus = &"Ambience"},

	# The trains on the els (TrainSounds).
	&"train_rumble": {count = 1, db = -9.0, unit = 18.0, reach = 260.0, loop = true, bus = &"Ambience"},
	&"train_squeal": {count = 1, db = -19.0, unit = 12.0, reach = 220.0, loop = true, bus = &"Ambience"},

	# The interface.
	&"ui_toggle": {count = 1, db = -8.0, bus = &"UI"},
}

static var _streams := {}  # name -> Array[AudioStream]


## Loads every sound's files (once). Loops are set to loop.
static func load_all() -> void:
	if not _streams.is_empty():
		return
	var most := 2 if Quality.level() == Quality.Level.LOW else 99
	for sound: StringName in SOUNDS:
		var entry: Dictionary = SOUNDS[sound]
		var count: int = entry.count
		var files: Array[AudioStream] = []
		for i in mini(count, most):
			var path := DIR + (str(sound) if count == 1 else "%s_%d" % [sound, i + 1]) + ".ogg"
			var stream := load(path) as AudioStream
			if stream == null:
				push_warning("Missing sound %s" % path)
				continue
			if entry.get("loop", false) and stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			files.append(stream)
		_streams[sound] = files


## A sound's files (empty if it has none).
static func streams(sound: StringName) -> Array:
	return _streams.get(sound, [])


## Every loaded file, e.g. to get them ready to play ahead of time.
static func all_streams() -> Array[AudioStream]:
	var all: Array[AudioStream] = []
	for files: Array in _streams.values():
		all.append_array(files)
	return all


static func entry(sound: StringName) -> Dictionary:
	return SOUNDS.get(sound, {})
