extends "res://scripts/world/winter_places/kit.gd"
## Pilgrim and Cedar Hill. Sample the actual slope before building a trail;
## the children and the two runners stay on that profile while they slide.

var cedar := false
var _lanes: Array[Curve3D] = []
var _sleds: Array[Node3D] = []
var _clock := 0.0


func build() -> void:
	set_process(false)
	var downhill := Vector2(0.45, 0.89) if cedar else Vector2(0.22, -0.98)
	var across := downhill.orthogonal()
	for i in 4:
		var lane := Curve3D.new()
		lane.bake_interval = 0.25
		var start := Vector2(-8.0, -15.0) if cedar else Vector2(-6.0, 26.5)
		start += across * (i - 1.5) * 3.6
		for j in 33:
			var t := j / 32.0
			var point := start + downhill * (42.0 if cedar else 47.0) * t
			point += across * sin(t * 2.85) * (1.5 if i % 2 == 0 else -1.2)
			var at := grounded(point.x, point.y)
			lane.add_point(at)
			if j > 0:
				var prior := lane.get_point_position(j - 1)
				for runner: float in [-0.29, 0.29]:
					var shift := Vector3(across.x * runner, 0.035, across.y * runner)
					rod(prior + shift, at + shift, 0.063, Color("#a9b6c1"))
		_lanes.append(lane)
		var sled := Node3D.new()
		add_child(sled)
		var child := person(Vector3.ZERO, 0.66 + i * 0.032, &"Sitting_Idle_Loop", i * 0.26)
		child.reparent(sled, false)
		child.position = Vector3(0.0, -0.15, 0.05)
		var deck := MeshInstance3D.new()
		deck.mesh = primitive(Form.BOX)
		deck.scale = Vector3(0.54, 0.10, 1.05)
		deck.position.y = 0.095
		var finish := StandardMaterial3D.new()
		finish.albedo_color = [RED, Color("#245c78"), Color("#2b6f4c"), Color("#b06720")][i]
		deck.material_override = finish
		sled.add_child(deck)
		for side: float in [-1.0, 1.0]:
			var runner := MeshInstance3D.new()
			runner.mesh = primitive(Form.BOX)
			runner.scale = Vector3(0.035, 0.07, 1.22)
			runner.position = Vector3(side * 0.20, 0.06, 0.0)
			var metal := StandardMaterial3D.new()
			metal.albedo_color = Color("#67727b")
			metal.roughness = 0.34
			runner.material_override = metal
			sled.add_child(runner)
		_sleds.append(sled)
	for i in 3:
		var pt := across * (10.5 + i * 4.5) + downhill * (7.0 + i * 6.0)
		snowman(grounded(pt.x, pt.y), 0.95 + i * 0.17)


func detail(distance: float) -> void:
	super.detail(distance)
	for sled in _sleds:
		sled.visible = distance < 125.0
	set_process(distance < 125.0)


func _process(delta: float) -> void:
	_clock += delta
	for i in _sleds.size():
		var lane := _lanes[i]
		var progress := fposmod(_clock * 0.085 + i * 0.23, 1.0)
		var traveled := smoothstep(0.01, 0.89, progress) * (lane.get_baked_length() - 0.3)
		var pose := lane.sample_baked_with_rotation(traveled)
		_sleds[i].transform = pose
		_sleds[i].position += Vector3.UP * 0.025
		_sleds[i].visible = progress < 0.94


func snowman(at: Vector3, size: float) -> void:
	var scarf := Color("#96464d")
	for form: Vector2 in [Vector2(0.32, 0.74), Vector2(0.83, 0.58), Vector2(1.24, 0.44)]:
		ball(at + Vector3.UP * form.x * size, Vector3.ONE * form.y * size, Color("#e5edf3"), Finish.SNOW)
	for side: float in [-1.0, 1.0]:
		ball(at + Vector3(side * 0.073, 1.28, 0.20) * size, Vector3.ONE * 0.053 * size, TIMBER)
		var branch := at + Vector3(side * 0.50, 1.07, 0.045) * size
		var start := at + Vector3(side * 0.23, 0.84, 0.0) * size
		rod(start, branch, 0.035, TIMBER)
		rod(start.lerp(branch, 0.69), branch + Vector3.UP * 0.10, 0.025, TIMBER)
	rod(at + Vector3(0.0, 1.23, 0.19) * size, at + Vector3(0.0, 1.20, 0.37) * size,
			0.105 * size, Color("#db703a"), Finish.PLAIN, Form.CONE)
	add_shape(Form.CYLINDER, at + Vector3.UP * size * 1.43, Vector3(0.46, 0.065, 0.46) * size, TIMBER)
	add_shape(Form.CYLINDER, at + Vector3.UP * size * 1.55, Vector3(0.31, 0.23, 0.31) * size, TIMBER, Finish.SNOW)
	add_shape(Form.CYLINDER, at + Vector3.UP * size * 1.03, Vector3(0.43, 0.10, 0.43) * size, scarf)
	box(at + Vector3(0.07, 0.92, 0.24) * size, Vector3(0.15, 0.26, 0.038) * size, scarf)
	solid(at + Vector3.UP * 0.36 * size, Vector3.ONE * 0.60 * size)
