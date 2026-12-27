class_name Game
extends Node3D
## Times Square, facing north up Broadway (world meters; dropped onto the ground).
const DEFAULT_SPAWN := Vector3(0.0, 15.0, 0.0)
## Physics ticks to wait for new collision to show up before giving up on
## finding the ground (over open water there is none).
const DROP_TRIES := 30
## travel_to holds the hero this high over the address while the streets
## there load (m), and looks this far around it for a sidewalk.
const ARRIVAL_HEIGHT := 60.0
const STREET_SEARCH := 80.0
## --screenshot waits this long after the city has loaded (s).
const SCREENSHOT_DELAY := 5.0

@export var hero: Hero
@export var hero_camera: ThirdPersonCamera
@export var free_camera: FreeFlyCamera
@export var player_input: PlayerInput
@export var city: CityStreamer
@export var hud: CanvasLayer
@export var time_of_day: TimeOfDay

var _free_camera_on := false
var _drop_to_ground := false
var _start_riding := LaunchOptions.has("ride")
var _drop_tries := 0
## travel_to's address, until the hero has stepped onto the street by it.
var _arrival := Vector3.INF
var _options: OptionsPanel
var _loading: LoadingScreen


func _enter_tree() -> void:
	# Before the city and crowd start and read their launch options.
	Quality.set_launch_defaults()


func _ready() -> void:
	hero.city = city
	hero.traffic = get_node_or_null("Traffic") as Traffic
	var spawn := LaunchOptions.get_floats("spawn")
	var facing := deg_to_rad(spawn[3]) if spawn.size() >= 4 else hero.facing
	if spawn.size() >= 3:
		place_hero(Vector3(spawn[0], spawn[1], spawn[2]), facing)
	else:
		place_hero(DEFAULT_SPAWN, facing, true)
	_set_free_camera(LaunchOptions.has("cam"))
	var quality := Quality.new()
	quality.name = "Quality"
	add_child(quality)
	quality.apply(time_of_day.sun, get_world_3d().environment, city, get_node("Crowd") as CrowdManager,
		get_node_or_null("Traffic") as Traffic, get_node_or_null("Trains") as Trains, time_of_day)
	_add_options(quality)
	_add_loading_screen()
	if not Device.is_web() and bool(Settings.get_value("fullscreen", false)) and not LaunchOptions.has("screenshot"):
		Device.set_fullscreen(true)
	if LaunchOptions.has("screenshot") and not Device.is_web():
		_take_screenshot(LaunchOptions.get_string("screenshot"))


func _physics_process(_delta: float) -> void:
	if not hero.frozen or not city.has_collision_at(hero.world_position()):
		return
	if _arrival != Vector3.INF:
		_step_onto_street(_arrival)
		_arrival = Vector3.INF
	if _drop_to_ground:
		var ground := city.ground_height_at(hero.world_position())
		_drop_tries += 1
		if is_nan(ground) and _drop_tries < DROP_TRIES:
			return  # the tile's collision is still being set up
		if not is_nan(ground):
			hero.global_position.y = ground + 0.05
		_drop_to_ground = false
	hero.frozen = false
	if _start_riding:
		hero.set_mode(&"Bike")
		_start_riding = false


## Moves the player to a world position and
## holds it there until the ground has loaded. With `drop`, the height isn't
## known: the hero then lands on whatever is below.
func place_hero(world_position: Vector3, facing: float, drop := false) -> void:
	hero.set_mode(&"OnFoot")
	hero.global_position = WorldOrigin.to_local(world_position)
	hero.reset_ground()
	hero.velocity = Vector3.ZERO
	hero.facing = facing
	hero.frozen = true
	hero_camera.yaw = facing
	_drop_to_ground = drop
	_drop_tries = 0
	_arrival = Vector3.INF


## Takes our hero to an address (a world position on the map, any height):
## held over it until the streets there have loaded, then onto the nearest
## sidewalk, facing it (addresses mostly lie inside their buildings), or
## dropped onto whatever is there if no sidewalk is near.
func travel_to(world_position: Vector3) -> void:
	place_hero(Vector3(world_position.x, ARRIVAL_HEIGHT, world_position.z), hero.facing, true)
	_arrival = world_position


func _step_onto_street(address: Vector3) -> void:
	var spot := Vector2(address.x, address.z)
	var best := INF
	var street := Vector3.INF
	for lane in city.lanes_near(address, STREET_SEARCH):
		for n in lane.size() - 1:
			var a := Vector2(lane[n].x, lane[n].z)
			var b := Vector2(lane[n + 1].x, lane[n + 1].z)
			var point := Geometry2D.get_closest_point_to_segment(spot, a, b)
			var distance := point.distance_squared_to(spot)
			if distance < best:
				best = distance
				var along := 0.0 if a.is_equal_approx(b) else (point - a).length() / (b - a).length()
				street = Vector3(point.x, lerpf(lane[n].y, lane[n + 1].y, along), point.y)
	if street == Vector3.INF:
		return  # (dropped from the sky instead)
	# From just above the sidewalk, not the sky: under scaffolding or an el.
	var ground := city.ground_height_at(street, 1.5)
	hero.global_position = WorldOrigin.to_local(Vector3(street.x, (street.y if is_nan(ground) else ground) + 0.05, street.z))
	_drop_to_ground = false
	var toward := Vector2(address.x - street.x, address.z - street.z)
	if toward.length() > 0.5:
		hero.facing = atan2(-toward.x, -toward.y)
		hero_camera.yaw = hero.facing


func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_loading) or _options.is_typing():
		return
	if event.is_action_pressed("options_menu"):
		_options.toggle(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("time_of_day"):
		time_of_day.step_forward()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_free_camera"):
		if not _free_camera_on:
			free_camera.global_transform = hero_camera.camera.global_transform
			free_camera.sync_rotation()
		_set_free_camera(not _free_camera_on)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11 \
			and not Device.is_web():
		var on := not Device.is_fullscreen()
		Device.set_fullscreen(on)
		Settings.set_value("fullscreen", on)
		get_viewport().set_input_as_handled()


func _take_screenshot(path: String) -> void:
	var load_seconds: float = await city.initial_load_finished
	var frames := PackedFloat64Array()
	var delay := LaunchOptions.get_string("screenshot_delay", str(SCREENSHOT_DELAY)).to_float()
	var until := Time.get_ticks_msec() + int(delay * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		frames.append(get_process_delta_time() * 1000.0)
	await RenderingServer.frame_post_draw
	var saved := get_viewport().get_texture().get_image().save_png(path)
	var total := 0.0
	var worst := 0.0
	for msec in frames:
		total += msec
		worst = maxf(worst, msec)
	print("[screenshot] %s %s: the city loaded in %.1f s; then %d frames, %.2f ms on average, %.1f ms at worst, %d draw calls" % [
		"saved" if saved == OK else "couldn't save", path, load_seconds, frames.size(), total / maxf(frames.size(), 1),
		worst, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	get_tree().quit()


## Switches between the hero's camera and the free-fly camera.
func use_free_camera(on: bool) -> void:
	_set_free_camera(on)


func _set_free_camera(on: bool) -> void:
	_free_camera_on = on
	free_camera.current = on
	hero_camera.camera.current = not on
	free_camera.set_process(on)
	free_camera.set_process_unhandled_input(on)
	hero_camera.set_process_unhandled_input(not on)
	WorldOrigin.focus = free_camera if on else hero
	_update_controls()


func _update_controls() -> void:
	player_input.enabled = not _free_camera_on and not (_options and _options.visible)


func _add_loading_screen() -> void:
	if LaunchOptions.has("cam") or LaunchOptions.has("screenshot") or DisplayServer.get_name() == "headless":
		return
	_loading = LoadingScreen.new()
	_loading.name = "LoadingScreen"
	_loading.city = city
	_loading.hero = hero
	hud.add_child(_loading)


func _add_options(quality: Quality) -> void:
	OptionsPanel.add_action()
	_options = OptionsPanel.new()
	_options.name = "OptionsPanel"
	_options.quality = quality
	_options.time_of_day = time_of_day
	_options.city = city
	hud.add_child(_options)
	_options.toggled.connect(func(_open: bool) -> void: _update_controls())
	_options.place_chosen.connect(travel_to)
