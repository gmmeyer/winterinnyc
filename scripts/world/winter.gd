class_name Winter
extends Node3D
## The season: lying snow, falling snow and the weather that goes with it.
##
## Sets the shader globals snow_cover and snowfall (shaders/winter.gdshaderinc),
## draws falling snow round the camera, thickens the air and grays the sky with
## it (TimeOfDay's overcast), and keeps the plowed snowbanks (SnowBanks) near.
## K steps through the weather. Launch options: ?snow=clear|flurries|snow|storm
## and ?snow_cover=0..1.

## name, snowfall, how overcast, extra fog density, wind (m/s, world x/z)
const WEATHERS: Array[Dictionary] = [
	{"id": "clear", "name": "Clear and cold", "fall": 0.0, "overcast": 0.0, "haze": 0.0, "wind": Vector2(1.0, 0.6)},
	{"id": "flurries", "name": "Flurries", "fall": 0.22, "overcast": 0.35, "haze": 0.0002, "wind": Vector2(1.2, 0.9)},
	{"id": "snow", "name": "Snow", "fall": 0.6, "overcast": 1.0, "haze": 0.0016, "wind": Vector2(1.6, 1.2)},
	{"id": "storm", "name": "Snowstorm", "fall": 1.0, "overcast": 1.0, "haze": 0.006, "wind": Vector2(5.5, 3.5)},
]
## Boxes of flakes round the camera: size (m), flakes, a flake's size (m).
const LAYERS: Array[Vector3] = [Vector3(9.0, 5000, 0.011), Vector3(28.0, 14000, 0.015), Vector3(80.0, 22000, 0.03)]
const FALL_SPEED := 1.35
## How long the weather takes to change (s).
const CHANGE_TIME := 6.0

## How hard it's snowing now (0..1), for sound and people.
static var snowfall_now := 0.0

@export var time_of_day: TimeOfDay
## How much snow lies on the city (0..1).
@export var cover := 0.85

var weather := 1
var _fall := 0.0
var _overcast := 0.0
var _haze := 0.0
var _wind := Vector2.ZERO
var _drift := Vector3.ZERO
var _materials: Array[ShaderMaterial] = []
var _layers: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	var asked := LaunchOptions.get_string("snow")
	for n in WEATHERS.size():
		if WEATHERS[n].id == asked:
			weather = n
	if LaunchOptions.has("snow_cover"):
		cover = clampf(LaunchOptions.get_string("snow_cover").to_float(), 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("snow_cover", cover)
	for layer in LAYERS:
		_add_layer(layer)
	var banks := SnowBanks.new()
	banks.name = "SnowBanks"
	add_child(banks)
	var now: Dictionary = WEATHERS[weather]
	_fall = now.fall
	_overcast = now.overcast
	_haze = now.haze
	_wind = now.wind
	# After TimeOfDay has captured its day.
	_apply.call_deferred()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_K:
		set_weather((weather + 1) % WEATHERS.size())


func set_weather(index: int) -> void:
	weather = clampi(index, 0, WEATHERS.size() - 1)


func weather_name() -> String:
	return WEATHERS[weather].name


func _process(delta: float) -> void:
	var now: Dictionary = WEATHERS[weather]
	if not (is_equal_approx(_fall, now.fall) and is_equal_approx(_overcast, now.overcast) and is_equal_approx(_haze, now.haze)):
		var step := delta / CHANGE_TIME
		_fall = move_toward(_fall, now.fall, step)
		_overcast = move_toward(_overcast, now.overcast, step)
		_haze = move_toward(_haze, now.haze, step * 0.006)
		_apply()
	_wind = _wind.lerp(now.wind, 1.0 - exp(-delta / CHANGE_TIME))
	var gust := 1.0 + 0.45 * sin(Time.get_ticks_msec() * 0.00037) + 0.25 * sin(Time.get_ticks_msec() * 0.0011)
	_drift += Vector3(_wind.x * gust, -FALL_SPEED, _wind.y * gust) * delta
	var light := _flake_light()
	for n in _materials.size():
		_materials[n].set_shader_parameter("drift", _drift)
		_materials[n].set_shader_parameter("flake_light", light)
	var camera := get_viewport().get_camera_3d()
	if camera:
		for layer in _layers:
			layer.global_position = camera.global_position
			layer.visible = _fall > 0.0


func _apply() -> void:
	snowfall_now = _fall
	RenderingServer.global_shader_parameter_set("snowfall", _fall)
	if time_of_day:
		time_of_day.set_weather(_overcast, _haze)


## Flakes catch the sky's light: bright against buildings by day, dim at night.
func _flake_light() -> Vector3:
	if time_of_day == null:
		return Vector3.ONE * 0.8
	var day := Vector3(0.86, 0.89, 0.94)
	var dusk := Vector3(0.62, 0.58, 0.60)
	var night := Vector3(0.13, 0.14, 0.17)
	return day.lerp(dusk, time_of_day.dusk).lerp(night, time_of_day.night)


func _add_layer(layer: Vector3) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var flakes := MultiMesh.new()
	flakes.transform_format = MultiMesh.TRANSFORM_3D
	flakes.use_custom_data = true
	flakes.mesh = quad
	flakes.instance_count = int(layer.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(layer.x)
	for n in flakes.instance_count:
		flakes.set_instance_transform(n, Transform3D.IDENTITY)
		flakes.set_instance_custom_data(n, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/snowfall.gdshader")
	material.set_shader_parameter("box", layer.x)
	material.set_shader_parameter("flake_size", layer.z)
	material.set_shader_parameter("near_fade", layer.x * 0.07)
	_materials.append(material)
	var node := MultiMeshInstance3D.new()
	node.multimesh = flakes
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(-Vector3.ONE * layer.x, Vector3.ONE * layer.x * 2.0)
	add_child(node)
	_layers.append(node)
