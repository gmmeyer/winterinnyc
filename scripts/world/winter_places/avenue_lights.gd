extends "res://scripts/world/winter_places/kit.gd"
## The 57th Street chandelier, and small holiday sprays fixed to the city's
## existing light posts. Use the streamed prop transforms to avoid duplicate
## or floating posts.

var snowflake := false


func build() -> void:
	if snowflake:
		_hanging_flake()
	var chosen: Array[Vector3] = []
	for group: MultiMeshInstance3D in city.find_children("StreetLights", "MultiMeshInstance3D", true, false):
		for i in group.multimesh.instance_count:
			var bolt := group.multimesh.get_instance_transform(i)
			var point := to_local(group.to_global(bolt.origin))
			if absf(point.x) > 26.0 or absf(point.z) > 69.0:
				continue
			if chosen.any(func(other: Vector3) -> bool: return other.distance_squared_to(point) < 13.0):
				continue
			chosen.append(point)
			var post_height := 2.55 if group.multimesh.get_instance_custom_data(i).g > 0.5 else 4.1
			_post(point + Vector3.UP * post_height)


func _hanging_flake() -> void:
	# The fixture is 23 feet across and over 28 feet overall.
	var center := Vector3.UP * 17.7
	const TINT := Color("#d9edff")
	rod(center + Vector3(-22.5, 5.3, -10.0), center + Vector3(22.5, 5.3, 10.0),
			0.022, Color("#515c61"))
	rod(center + Vector3(0.0, 4.25, 0.0), center + Vector3(0.0, 5.5, 0.0),
			0.03, Color("#515c61"))
	for plane: float in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		var horizontal := Vector3(cos(plane), 0.0, sin(plane))
		for j in 6:
			var angle := j * TAU / 6.0
			var direction := horizontal * sin(angle) + Vector3.UP * cos(angle)
			var perpendicular := horizontal * cos(angle) - Vector3.UP * sin(angle)
			_crystal_arm(center, center + direction * 3.49, TINT)
			for s: float in [-1.0, 1.0]:
				for u: float in [0.39, 0.64, 0.82]:
					var root := center + direction * 3.49 * u
					var tip := root + (perpendicular * s + direction * 0.62) * (1.05 - u)
					_crystal_arm(root, tip, TINT)
	for side: float in [-1.0, 1.0]:
		_crystal_arm(center + Vector3.UP * side * 3.43, center + Vector3.UP * side * 4.22, TINT)


func _crystal_arm(from: Vector3, to: Vector3, tint: Color) -> void:
	rod(from, to, 0.075, Color("#94b1c4"), Finish.SHINY)
	var steps := maxi(2, ceili(from.distance_to(to) / 0.10))
	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / steps)
		add_shape(Form.OCTAHEDRON, point, Vector3.ONE * 0.10, tint, Finish.GLOW)


func _post(center: Vector3) -> void:
	for i in 29:
		var t := i / 28.0
		var angle := t * TAU * 2.6
		var point := center + Vector3(cos(angle) * 0.16, t * 1.20, sin(angle) * 0.16)
		ball(point, Vector3.ONE * 0.24, PINE, Finish.SNOW)
		if i % 2 == 0:
			ball(point + Vector3(cos(angle), 0.0, sin(angle)) * 0.085,
					Vector3.ONE * 0.057, BULB, Finish.GLOW)
