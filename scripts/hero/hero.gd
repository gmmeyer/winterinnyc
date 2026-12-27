class_name Hero
extends CharacterBody3D
## A pedestrian or cyclist. The capsule, curb handling and shore recovery are shared.

signal mode_changed(mode_name: StringName)
signal landed(impact_speed: float)

const GRAVITY := 9.81
var city: CityStreamer
var traffic: Traffic
var input := HeroInput.new()
var facing := 0.0
var mode: HeroMode
var frozen := true
var jump_pressed := false
var _prev_jump := false
var _prev_position := Vector3.ZERO
var _step_offset := 0.0
## Always stored in world coordinates so a shift can't move the shore.
var _safe := Vector3.INF

@onready var bike: BikeMode = $Bike


func _ready() -> void:
	add_to_group("floating")
	add_to_group("player")
	WorldOrigin.shifted.connect(func(shift: Vector3) -> void: _prev_position -= shift)
	for child in get_children():
		if child is HeroMode:
			child.hero = self
	set_mode(&"OnFoot")
	reset_ground()


func reset_ground() -> void:
	_safe = Vector3.INF
	_prev_position = global_position
	_step_offset = 0.0


func _physics_process(delta: float) -> void:
	_prev_position = global_position
	_step_offset = move_toward(_step_offset, 0.0, 1.6 * delta)
	if frozen:
		return
	if city and not city.has_collision_at(world_position()):
		# The debug camera may have streamed our ground out. When a walk
		# reaches the edge of local coverage, step back onto the loaded side.
		if _safe != Vector3.INF and city.has_collision_at(_safe):
			global_position = WorldOrigin.to_local(_safe)
			velocity = Vector3.ZERO
			bike.speed = 0.0
		return
	jump_pressed = input.jump_held and not _prev_jump
	_prev_jump = input.jump_held
	var floor_before := grounded()
	if floor_before:
		if input.use_bike:
			bike.interact()
		elif input.summon and mode != bike:
			bike.summon()
	input.use_bike = false
	input.summon = false
	velocity.y = -0.1 if floor_before else maxf(-50.0, velocity.y - GRAVITY * delta)
	mode.physics_update(delta)
	var intended := velocity
	var before := global_position.y
	move_and_slide()
	if floor_before and intended.y <= 0.0 and is_on_wall():
		_step_up(intended, delta)
	if floor_before and grounded() and absf(global_position.y - before) > 0.04:
		var rise := global_position.y - before
		_prev_position.y += rise
		_step_offset += rise
	if mode == bike:
		bike.after_move()
	if not floor_before and grounded():
		landed.emit(-intended.y)
	_check_shore()


## A walking tick advances only 24 mm. At that distance a capsule's
## underside still hits the curb edge with a wall normal, so test the top
## at its leading edge, then move only this tick's horizontal distance.
func _step_up(intended: Vector3, delta: float) -> void:
	var step := Vector3(intended.x, 0, intended.z) * delta
	if step.is_zero_approx():
		return
	var ahead := global_position + step + step.normalized() * 0.35
	var ray := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 0.26, ahead, collision_mask)
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not floor_hit or floor_hit.normal.y < 0.8:
		return
	var lift := Vector3.UP * (float(floor_hit.position.y) - global_position.y + 0.002)
	if test_move(global_transform, lift) or test_move(global_transform.translated(lift), step):
		return
	global_position += lift + step
	velocity = intended


func _check_shore() -> void:
	if not city:
		return
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 2.0,
		global_position + Vector3.DOWN * 2.0, CityStreamer.WATER_LAYER)
	var lake := get_world_3d().direct_space_state.intersect_ray(query)
	var water := float(lake.position.y) if lake else 0.0
	var fell := _safe != Vector3.INF and not grounded() and global_position.y < _safe.y - 5.0
	if global_position.y < water - 0.08 or fell:
		if _safe == Vector3.INF:
			# An explicit spawn in open water has no last dry spot.
			var game := get_parent() as Game
			if game:
				game.place_hero(Game.DEFAULT_SPAWN, facing, true)
			return
		global_position = WorldOrigin.to_local(_safe) + Vector3.UP * 0.04
		_prev_position = global_position
		velocity = Vector3.ZERO
		bike.speed = 0.0
	elif grounded() and global_position.y >= water:
		_safe = world_position()


func set_mode(mode_name: StringName) -> void:
	var next := get_node(NodePath(mode_name)) as HeroMode
	if mode == next:
		return
	if mode == bike:
		bike.park()
	mode = next
	if mode == bike:
		bike.mount()
	mode_changed.emit(mode_name)


func get_visual_position() -> Vector3:
	return _prev_position.lerp(global_position, Engine.get_physics_interpolation_fraction()) + Vector3.DOWN * _step_offset


func world_position() -> Vector3:
	return WorldOrigin.to_world(global_position)


func grounded() -> bool:
	return is_on_floor()


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func forward() -> Vector3:
	return Vector3(-sin(facing), 0.0, -cos(facing))
