extends Node
## Deterministic riding on a level street, then a dock in the streamed city.
## Run with godot --headless --path . res://tests/bike_test.tscn

var failed := 0


func _ready() -> void:
	var road := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = WorldBoundaryShape3D.new()
	road.add_child(collider)
	add_child(road)
	var hero: Hero = preload("res://scenes/hero/hero.tscn").instantiate()
	add_child(hero)
	hero.frozen = false
	await _ticks(12)
	hero.input.summon = true
	await _ticks(2)
	var bike := hero.bike
	_check(bike.near_bike() and bike.parked.distance_to(hero.world_position()) > 0.5, "summoned beside walker")
	hero.input.use_bike = true
	await _ticks(2)
	_check(hero.mode == bike and bike.parked == Vector3.INF, "mounted")
	hero.input.stick = Vector2.UP
	await _ticks(205)
	_check(absf(bike.speed - 6.0) < 0.05 and bike.pedalling and bike.cadence > 0.9, "cruise")
	hero.input.sprint_held = true
	await _ticks(160)
	_check(absf(bike.speed - 9.0) < 0.05, "push")
	hero.input.stick = Vector2.RIGHT
	await _ticks(35)
	_check(bike.lean < -0.2 and hero.facing < 0.0 and hero.forward().x > 0.0, "right turn leans right")
	_check(not bike.pedalling and bike.speed > 7.0, "freewheel")
	hero.input.stick = Vector2.DOWN
	await _ticks(8)
	_check(bike.braking > 0.0 and bike.skid > 0.0, "hard braking")
	await _ticks(113)
	_check(absf(bike.speed) < 0.2, "stopped")
	await _ticks(45)
	_check(bike.speed < -0.5 and bike.speed >= -1.0, "walking backwards")
	hero.input.clear()
	hero.input.use_bike = true
	await _ticks(2)
	var parked := bike.parked
	_check(hero.mode.name == &"OnFoot" and bike.near_bike(), "dismounted")
	hero.input.move = Vector3.FORWARD
	await _ticks(150)
	WorldOrigin.shift(Vector3(500, 0, 0))
	await _ticks(2)
	_check(not bike.near_bike() and WorldOrigin.to_world(bike.model.global_position).distance_to(parked) < 0.01, "parked across shift")
	WorldOrigin.shift(Vector3(-500, 0, 0))
	hero.input.clear()
	hero.position = Vector3.ZERO
	hero.facing = 0.0
	hero.set_mode(&"Bike")
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 3, 0.2)
	wall_shape.shape = box
	wall.add_child(wall_shape)
	wall.position = Vector3(0, 1.5, -4)
	add_child(wall)
	hero.input.stick = Vector2.UP
	await _ticks(180)
	_check(hero.position.z > -3.1 and hero.position.z < -2.8 and bike.speed == 0.0, "front wheel stops at wall")
	wall.queue_free()
	hero.queue_free()
	road.queue_free()
	await _ticks(2)
	var game: Game = preload("res://scenes/world.tscn").instantiate()
	add_child(game)
	game.player_input.process_mode = Node.PROCESS_MODE_DISABLED
	await game.city.initial_load_finished
	await _ticks(25)
	var shore := game.hero.world_position()
	game.hero.global_position.y = -1.0
	await _ticks(4)
	_check(game.hero.world_position().distance_to(shore) < 0.15, "recover to dry ground below water")
	var docks := game.city.props_near(CityTileDecoder.PROP_BIKE_DOCK, Vector3.ZERO, 500.0)
	_check(not docks.is_empty(), "Times Square docks")
	if not docks.is_empty():
		var at: Vector3 = docks[0].at
		game.place_hero(at + Vector3.UP * 0.1, 0.0)
		await _ticks(40)
		game.hero.input.use_bike = true
		await _ticks(2)
		_check(game.hero.mode == game.hero.bike, "took a bike at a dock")
	get_tree().quit(1 if failed else 0)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(ok: bool, what: String) -> void:
	print("ok " if ok else "FAILED ", what)
	if not ok:
		failed += 1
