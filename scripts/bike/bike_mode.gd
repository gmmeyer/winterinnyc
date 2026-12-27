class_name BikeMode
extends HeroMode
## Single-track bicycle with a freewheel. Positive steering and roll turn left.

const WHEELBASE := 1.10
const GRIP := 3.4
const REACH := 2.2
var speed := 0.0
var steer := 0.0
var lean := 0.0
var grade := 0.0
## Revolutions per second, zero when coasting.
var cadence := 0.0
var pedalling := false
var braking := 0.0
var skid := 0.0
var crank := 0.0
var roll := 0.0
var parked := Vector3.INF
var parked_yaw := 0.0
var model: CitiBikeModel
var _brake_time := 0.0
var _sway := 0.0


func _ready() -> void:
	model = CitiBikeModel.new()
	model.top_level = true
	model.visible = false
	add_child(model)


func near_bike() -> bool:
	return hero.world_position().distance_squared_to(parked) < REACH * REACH


func near_dock() -> bool:
	return hero.city != null and not hero.city.props_near(CityTileDecoder.PROP_BIKE_DOCK, hero.world_position(), 3.5).is_empty()


func interact() -> void:
	if hero.mode == self:
		hero.set_mode(&"OnFoot")
	elif near_bike():
		hero.global_position = WorldOrigin.to_local(parked)
		hero.facing = parked_yaw
		hero.set_mode(&"Bike")
	elif near_dock():
		hero.set_mode(&"Bike")


## Keep a dismount beside the bike, on solid ground with room for the capsule.
func _beside() -> Vector3:
	for side: float in [-0.70, 0.70]:
		var motion := hero.forward().cross(Vector3.UP) * side
		if hero.test_move(hero.global_transform, motion):
			continue
		var at := hero.world_position() + motion
		if hero.city:
			var y := hero.city.ground_height_at(at, 0.3)
			if is_nan(y) or absf(y - at.y) > 0.3:
				continue
			at.y = y + 0.01
		return at
	return hero.world_position()


func summon() -> void:
	grade = 0.0
	parked = _beside()
	parked_yaw = hero.facing


func mount() -> void:
	parked = Vector3.INF
	speed = clampf(hero.velocity.dot(hero.forward()), 0.0, 3.0)


func park() -> void:
	parked = hero.world_position()
	parked_yaw = hero.facing
	hero.global_position = WorldOrigin.to_local(_beside())
	hero.velocity = Vector3.ZERO
	speed = 0.0
	steer = 0.0
	lean = 0.0
	pedalling = false
	braking = 0.0
	skid = 0.0
	cadence = 0.0
	_brake_time = 0.0


func physics_update(delta: float) -> void:
	var stick := hero.input.stick
	var limit := 9.0 if hero.input.sprint_held else 6.0
	pedalling = stick.y < -0.05 and speed <= limit + 0.2 and hero.grounded()
	braking = maxf(0.0, stick.y) if speed > 0.0 else 0.0
	if hero.grounded():
		var slope := clampf(hero.get_floor_normal().dot(hero.forward()), -0.32, 0.32)
		grade = lerpf(grade, -asin(slope), 1.0 - exp(-5.0 * delta))
		speed += slope * Hero.GRAVITY * delta
		if stick.y > 0.05:
			speed = move_toward(speed, -1.0 if _brake_time > 0.32 else 0.0, 4.3 * stick.y * delta)
		elif pedalling:
			speed = move_toward(speed, limit * -stick.y, (2.5 - absf(speed) * 0.16) * delta)
		else:
			speed = move_toward(speed, 0.0, (0.32 + speed * speed * 0.012) * delta)
	_brake_time = _brake_time + delta if stick.y > 0.05 and speed <= 0.01 else 0.0
	var sliding := braking * smoothstep(3.0, 7.0, speed)
	skid = move_toward(skid, sliding, 4.0 * delta)
	_sway += delta * 8.0
	var max_angle := minf(0.61, atan(GRIP * WHEELBASE / maxf(speed * speed, 0.1)))
	steer = move_toward(steer, -stick.x * max_angle, 1.9 * delta)
	var curvature := clampf(tan(steer) / WHEELBASE, -GRIP / maxf(speed * speed, 0.1), GRIP / maxf(speed * speed, 0.1))
	hero.facing += speed * curvature * delta
	lean = lerpf(lean, atan(speed * speed * curvature / Hero.GRAVITY), 1.0 - exp(-6.5 * delta))
	speed = clampf(speed, -2.0, 13.0)
	var direction := hero.forward().rotated(Vector3.UP, skid * sin(_sway) * 0.12)
	if absf(speed) > 0.01 and _blocked(direction * signf(speed), absf(speed) * delta):
		speed = 0.0
	hero.velocity.x = direction.x * speed
	hero.velocity.z = direction.z * speed
	cadence = clampf(speed / 5.4, 0.42, 1.65) if pedalling and speed > 0.0 else 0.0
	crank = fposmod(crank + cadence * TAU * delta, TAU)
	roll = fposmod(roll - speed * delta / CitiBikeModel.RADIUS, TAU)


func _blocked(direction: Vector3, travel: float) -> bool:
	var nose := direction * (0.86 + travel)
	var start := hero.global_position + Vector3.UP * 0.44
	var ray := PhysicsRayQueryParameters3D.create(start, start + nose, hero.collision_mask)
	if not hero.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return true
	var point := hero.world_position() + nose
	if hero.traffic and hero.traffic.blocks_bike(point):
		return true
	if hero.city:
		for car in hero.city.props_near(CityTileDecoder.PROP_PARKED_CAR, point, 5.0):
			if Traffic.inside_car(point - car.at, car.dimensions.z, PropMeshes.CAR_SIZES[roundi(car.uv.x)]):
				return true
	return false


func after_move() -> void:
	if hero.is_on_wall() and hero.horizontal_speed() < absf(speed) * 0.75:
		speed = 0.0
		hero.velocity.x = 0.0
		hero.velocity.z = 0.0


func _process(_delta: float) -> void:
	var riding := hero.mode == self
	model.visible = riding or parked != Vector3.INF
	if not model.visible:
		return
	var yaw := hero.facing if riding else parked_yaw
	var at := hero.get_visual_position() if riding else WorldOrigin.to_local(parked)
	model.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, grade) * Basis(Vector3.BACK, lean if riding else 0.09), at)
	model.update_parts(roll, crank, steer, riding, hero.city != null and hero.city.city_lights > 0.05)
