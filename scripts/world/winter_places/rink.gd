extends "res://scripts/world/winter_places/kit.gd"
## Shared ice construction and skaters. There is no physics body per skater;
## grouped ellipse lanes provide predictable spacing and directional gliding.

const SKATER_RANGE := 120.0
var _skaters: Array[Node3D] = []
var _skate_y := 0.0
var _lap_time := 33.0
var _radii := Vector2.ZERO
var _lap_center := Vector2.ZERO
var _clock := 0.0
var _pace := 0.0


static func rounded_rect(width: float, depth: float, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for corner in 4:
		var start := corner * PI * 0.5
		var direction := Vector2.from_angle(start + PI * 0.25).sign()
		var center := (Vector2(width, depth) * 0.5 - Vector2.ONE * radius) * direction
		for i in 5:
			points.append(center + Vector2.from_angle(start + i * PI / 8.0) * radius)
	return points


func ice_surface(outline: PackedVector2Array, height: float, gate: Vector2,
		fascia: Color = Color("#e4e6e4")) -> void:
	deck(outline, height, Color("#96b2c4"), Finish.ICE)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if a.is_equal_approx(b):
			continue
		var mid := (a + b) * 0.5
		var direction := a.direction_to(b)
		var width := a.distance_to(b)
		var yaw := -direction.angle()
		var openings := [Vector2(0.0, width)]
		var gate_along := (gate - a).dot(direction)
		if absf((gate - a).cross(direction)) < 0.5 and gate_along >= 0.0 and gate_along <= width:
			openings = [Vector2(0.0, gate_along - 1.3), Vector2(gate_along + 1.3, width)]
		for span: Vector2 in openings:
			if span.y - span.x < 0.08:
				continue
			var length := span.y - span.x
			var pos := a + direction * (span.x + span.y) * 0.5
			var origin := Vector3(pos.x, height, pos.y)
			var wall := Vector3(length + 0.035, 1.03, 0.13)
			box(origin + Vector3.UP * 0.51, wall, fascia, Finish.PLAIN, yaw)
			box(origin + Vector3.UP * 1.03, Vector3(length + 0.04, 0.075, 0.18),
					Color("#4d6268"), Finish.SNOW, yaw)
			box(origin + Vector3.UP * 0.06, Vector3(length + 0.04, 0.12, 0.15),
					Color("#c9ab62"), Finish.PLAIN, yaw)
			solid(origin + Vector3.UP * 0.51, wall, yaw)
		if not openings.is_empty():
			var floor_at := grade(Vector3(mid.x, 0.0, mid.y))
			if height > floor_at + 0.13:
				box(Vector3(mid.x, (height + floor_at) * 0.5 - 0.02, mid.y),
						Vector3(width + 0.08, height - floor_at + 0.06, 0.22),
						STONE, Finish.PLAIN, yaw)


func rink_ramp(gate: Vector2, away: Vector2, height: float) -> void:
	var end := gate + away * 4.0
	var ground_y := grade(Vector3(end.x, 0.0, end.y))
	var a := Vector3(gate.x, height, gate.y)
	var b := Vector3(end.x, ground_y + 0.01, end.y)
	var heading := a.direction_to(b)
	var sideways := heading.cross(Vector3.UP).normalized()
	var up := sideways.cross(heading)
	var basis := Basis(sideways, up, -heading)
	var center := (a + b) * 0.5 - up * 0.09
	var size := Vector3(2.48, 0.18, a.distance_to(b) + 0.18)
	add_shape(Form.BOX, center, size, Color("#73787c"), Finish.SNOW, basis)
	var shape := BoxShape3D.new()
	shape.size = size
	_collision(shape, Transform3D(basis, center))


func skating(at: Vector2, radius: Vector2, y: float) -> void:
	_lap_center = at
	_radii = radius
	_skate_y = y
	_lap_time = TAU * sqrt((radius.x * radius.x + radius.y * radius.y) * 0.5) / 2.9
	set_process(false)


func detail(distance: float) -> void:
	super.detail(distance)
	var active := distance < SKATER_RANGE
	if _radii != Vector2.ZERO and active and _skaters.is_empty():
		for i in 20:
			var skater := person(Vector3.ZERO, rng.randf_range(0.76, 1.04), &"Crouch_Idle_Loop",
					rng.randf_range(0.0, 0.8))
			_skaters.append(skater)
		_move_skaters()
	for skater in _skaters:
		skater.visible = active
	set_process(active and not _skaters.is_empty())


func _process(delta: float) -> void:
	_clock += delta
	_pace += delta
	if _pace >= 1.0 / 40.0:
		_pace = fmod(_pace, 1.0 / 40.0)
		_move_skaters()


func _move_skaters() -> void:
	for i in _skaters.size():
		var inner := i % 3
		var angle := TAU * (_clock / (_lap_time * (1.0 - 0.09 * inner)) + float(i) / 20.0)
		var wave := sin(angle * 3.0 + i) * 0.35
		var radius := _radii - Vector2.ONE * (inner * 1.35 + wave)
		var point := _lap_center + Vector2(cos(angle), sin(angle)) * radius
		var tangent := Vector2(-sin(angle) * radius.x, cos(angle) * radius.y)
		var stride := sin(_clock * 3.4 + i)
		_skaters[i].position = Vector3(point.x, _skate_y + 0.055 + absf(stride) * 0.019, point.y)
		_skaters[i].rotation = Vector3(0.06, atan2(tangent.x, tangent.y), 0.10 + stride * 0.075)
