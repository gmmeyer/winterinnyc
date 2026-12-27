extends Node3D
## Geometry shared by the seasonal places. Each shape/material pair is batched;
## the collision compound is kept separate from the render meshes.

const SURFACE := preload("res://shaders/winter_places.gdshader")
const GLAZING := preload("res://shaders/winter_places_glass.gdshader")
const STEAM := preload("res://shaders/steam.gdshader")
const MANNEQUIN := preload("res://assets/characters/mannequin/mannequin.glb")
const GRID_YAW := -29.0 * PI / 180.0
const STONE := Color("#aba197")
const TIMBER := Color("#574139")
const BRASS := Color("#bc883b")
const WHITE := Color("#eeece5")
const PINE := Color("#23382b")
const BULB := Color("#ffd598")
const RED := Color("#ad3036")

enum Finish { PLAIN, SNOW, GLOW, SHINY, ICE, WINDOW, GLASS }
enum Form { BOX, BALL, CYLINDER, CONE, OCTAHEDRON }

class Batch:
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []

static var _meshes: Dictionary
static var _materials: Dictionary
var city: CityStreamer
var rng := RandomNumberGenerator.new()
var _batches: Dictionary
var _solids := StaticBody3D.new()
var _has_solids := false
var _steam: Array[Vector3] = []
var _steam_size: Array[Vector3] = []
var _vapor: MultiMeshInstance3D


func build() -> void:
	pass


func assemble(streamer: CityStreamer, location: Vector3, yaw: float) -> void:
	city = streamer
	global_position = WorldOrigin.to_local(location)
	rotation.y = yaw
	rng.seed = hash(Vector2(location.x, location.z))
	build()
	for key: Vector2i in _batches:
		var batch: Batch = _batches[key]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = primitive(key.x)
		multi.instance_count = batch.transforms.size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, batch.transforms[i])
			multi.set_instance_color(i, batch.colors[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.material_override = material(key.y)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	_batches.clear()
	if _has_solids:
		_solids.collision_layer = 1
		_solids.collision_mask = 0
		add_child(_solids)
	else:
		_solids.free()
	_build_vapor()


func detail(distance: float) -> void:
	if _vapor != null:
		_vapor.visible = distance < 165.0


## Probe from above a plausible local grade, beneath roofs and overpasses.
func grade(at: Vector3, above := 3.5) -> float:
	var point := WorldOrigin.to_world(to_global(at))
	var height := city.ground_height_at(point, above)
	return at.y if is_nan(height) else height - global_position.y


func grounded(x: float, z: float) -> Vector3:
	var point := Vector3(x, 0.0, z)
	point.y = grade(point)
	return point


func add_shape(form: Form, at: Vector3, size: Vector3, color: Color,
		finish: Finish = Finish.PLAIN, orientation := Basis.IDENTITY) -> void:
	var key := Vector2i(form, finish)
	var batch: Batch = _batches.get(key)
	if batch == null:
		batch = Batch.new()
		_batches[key] = batch
	batch.transforms.append(Transform3D(orientation * Basis.from_scale(size), at))
	batch.colors.append(color)


func box(at: Vector3, size: Vector3, color: Color, finish: Finish = Finish.PLAIN,
		yaw := 0.0) -> void:
	add_shape(Form.BOX, at, size, color, finish, Basis(Vector3.UP, yaw))


func ball(at: Vector3, size: Vector3, color: Color, finish: Finish = Finish.PLAIN) -> void:
	add_shape(Form.BALL, at, size, color, finish)


func rod(from: Vector3, to: Vector3, diameter: float, color: Color,
		finish: Finish = Finish.PLAIN, form: Form = Form.CYLINDER) -> void:
	var up := from.direction_to(to)
	var left := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(left, up, left.cross(up))
	add_shape(form, (from + to) * 0.5, Vector3(diameter, from.distance_to(to), diameter),
			color, finish, basis)


func solid(at: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_collision(shape, Transform3D(Basis(Vector3.UP, yaw), at))


func _collision(shape: Shape3D, at: Transform3D) -> void:
	_has_solids = true
	var child := CollisionShape3D.new()
	child.shape = shape
	child.transform = at
	_solids.add_child(child)


func deck(points: PackedVector2Array, height: float, color: Color, finish: Finish) -> void:
	var triangles := Geometry2D.triangulate_polygon(points)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material(finish))
	var faces := PackedVector3Array()
	for i in range(0, triangles.size(), 3):
		var a := points[triangles[i]]
		var b := points[triangles[i + 1]]
		var c := points[triangles[i + 2]]
		if (b - a).cross(c - a) < 0.0:
			var swap := b
			b = c
			c = swap
		for p: Vector2 in [a, b, c]:
			var vertex := Vector3(p.x, height, p.y)
			surface.set_color(color)
			surface.set_normal(Vector3.UP)
			surface.add_vertex(vertex)
			faces.append(vertex)
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_collision(shape, Transform3D.IDENTITY)


func light(at: Vector3, color: Color, radius: float, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.omni_range = radius
	lamp.light_energy = energy
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 72.0
	lamp.distance_fade_length = 35.0
	lamp.light_bake_mode = Light3D.BAKE_DISABLED
	add_child(lamp)


func label(at: Vector3, words: String, height: float, yaw := 0.0, color := WHITE) -> void:
	var sign := Label3D.new()
	sign.position = at
	sign.rotation.y = yaw
	sign.text = words
	sign.font_size = 44
	sign.pixel_size = height / 44.0
	sign.outline_size = 0
	sign.modulate = color
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign.shaded = true
	add_child(sign)


func vapor(at: Vector3, height: float, width: float, particles: int) -> void:
	for i in particles:
		_steam.append(at)
		_steam_size.append(Vector3(float(i) / particles, height / 15.0, width / 7.0))


func _build_vapor() -> void:
	if _steam.is_empty():
		return
	var quad := QuadMesh.new()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = quad
	multi.instance_count = _steam.size()
	var bounds := AABB(_steam[0], Vector3.ZERO)
	for i in _steam.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, _steam[i]))
		var sizes := _steam_size[i]
		multi.set_instance_custom_data(i, Color(sizes.x, rng.randf(), sizes.y, sizes.z))
		bounds = bounds.expand(_steam[i])
	multi.custom_aabb = bounds.grow(16.0)
	_vapor = MultiMeshInstance3D.new()
	_vapor.multimesh = multi
	var shader := ShaderMaterial.new()
	shader.shader = STEAM
	_vapor.material_override = shader
	_vapor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_vapor)
	_steam.clear()
	_steam_size.clear()


static func material(finish: Finish) -> ShaderMaterial:
	if _materials.has(finish):
		return _materials[finish]
	var shader := ShaderMaterial.new()
	shader.shader = GLAZING if finish == Finish.GLASS else SURFACE
	if finish == Finish.GLASS:
		_materials[finish] = shader
		return shader
	shader.set_shader_parameter("snow_exposure", 1.0 if finish == Finish.SNOW else 0.0)
	shader.set_shader_parameter("glow", 2.8 if finish == Finish.GLOW else (0.70 if finish == Finish.WINDOW else 0.0))
	shader.set_shader_parameter("gloss", 0.8 if finish in [Finish.SHINY, Finish.WINDOW, Finish.ICE] else 0.0)
	shader.set_shader_parameter("ice", float(finish == Finish.ICE))
	_materials[finish] = shader
	return shader


static func primitive(form: Form) -> Mesh:
	if _meshes.has(form):
		return _meshes[form]
	var result: Mesh
	match form:
		Form.BOX:
			result = BoxMesh.new()
		Form.BALL:
			var sphere := SphereMesh.new()
			sphere.height = 1.0
			sphere.radius = 0.5
			sphere.radial_segments = 12
			sphere.rings = 6
			result = sphere
		Form.CYLINDER, Form.CONE:
			var tube := CylinderMesh.new()
			tube.height = 1.0
			tube.top_radius = 0.0 if form == Form.CONE else 0.5
			tube.bottom_radius = 0.5
			tube.radial_segments = 12
			tube.rings = 0
			result = tube
		Form.OCTAHEDRON:
			var jewel := SphereMesh.new()
			jewel.radius = 0.5
			jewel.height = 1.0
			jewel.radial_segments = 4
			jewel.rings = 1
			result = jewel
	_meshes[form] = result
	return result


## Fir boughs follow staggered whorls with drooping tips and irregular gaps.
## Bulbs use the same branch coordinates so they sit in the needles.
func spruce(at: Vector3, height: float, radius: float, bulbs: int,
		multicolor := false, lean := Vector3.ZERO) -> void:
	const COLORS := [Color("#ff3731"), Color("#55c14c"), Color("#3280ff"),
			Color("#f6b647"), Color("#ba5ed8"), Color("#70ddff")]
	var layers := clampi(roundi(height * 1.65), 8, 34)
	var branches := 11 if height > 6.0 else 6
	var bulb_scale := clampf(height * 0.0032, 0.027, 0.078)
	rod(at, at + Vector3.UP * height + lean, height * 0.035, TIMBER, Finish.PLAIN, Form.CONE)
	var light_count := 0
	for i in layers:
		var t := (float(i) + 0.4) / layers
		var h := height * lerpf(0.095, 0.98, t)
		var shape := pow(1.0 - t, 0.82) * smoothstep(0.0, 0.12, t + 0.075)
		for j in branches:
			var angle := TAU * (float(j) / branches + i * 0.38197) + rng.randf_range(-0.17, 0.17)
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			var length := radius * shape * rng.randf_range(0.76, 1.14)
			var start := at + Vector3.UP * h + lean * t
			var end := start + radial * length + Vector3.UP * height * rng.randf_range(-0.047, 0.012)
			var branch_color := PINE.lerp(Color("#40583c"), rng.randf_range(0.0, 0.86))
			rod(start, end, length * 0.46, branch_color, Finish.SNOW, Form.CONE)
			for k in 4 if height > 6.0 else 2:
				var twing := lerpf(0.44, 0.9, float(k) / 4.0)
				var center := start.lerp(end, twing)
				var side := radial.rotated(Vector3.UP, (1.0 if k % 2 == 0 else -1.0) * 0.8)
				var tip := center + (side + Vector3.UP * rng.randf_range(-0.3, 0.1)) * length * (1.0 - twing) * 0.75
				rod(center, tip, length * (1.0 - twing) * 0.42, branch_color.lightened(0.035), Finish.SNOW, Form.CONE)
			var next_count := roundi(float(i * branches + j + 1) * bulbs / (layers * branches))
			for k in range(light_count, next_count):
				var u := rng.randf_range(0.57, 1.02)
				var span := (1.0 - u) * length * 0.59
				var twig := start.lerp(end, u)
				twig += radial.cross(Vector3.UP) * rng.randf_range(-span, span)
				twig.y += rng.randf_range(-0.09, 0.16) * length * (1.0 - u)
				var color: Color = COLORS[k % COLORS.size()] if multicolor else BULB
				add_shape(Form.OCTAHEDRON, twig, Vector3.ONE * bulb_scale, color, Finish.GLOW)
			light_count = next_count
	if bulbs > 0:
		solid(at + Vector3.UP * height * 0.11, Vector3(radius * 0.65, height * 0.22, radius * 0.65))


func star(center: Vector3, diameter: float, rays: int, spherical := false) -> void:
	var tint := Color("#e0efff")
	add_shape(Form.OCTAHEDRON, center, Vector3.ONE * diameter * 0.38, tint, Finish.GLOW)
	for i in rays:
		var angle := TAU * float(i) / rays
		var y := 1.0 - 2.0 * (i + 0.5) / rays
		var radial := sqrt(1.0 - y * y)
		var direction := Vector3(radial * cos(i * 2.399963), y, radial * sin(i * 2.399963)) \
				if spherical else Vector3(0.0, cos(angle), sin(angle))
		rod(center + direction * diameter * 0.09, center + direction * diameter * 0.5,
				diameter * 0.11, tint, Finish.GLOW, Form.CONE)


func garland(from: Vector3, to: Vector3, sag: float, lit: bool, thickness := 0.18) -> void:
	var steps := maxi(2, ceili(from.distance_to(to) / (thickness * 0.72)))
	for i in range(steps + 1):
		var t := float(i) / steps
		var pt := from.lerp(to, t) + Vector3.DOWN * sin(t * PI) * sag
		ball(pt, Vector3.ONE * thickness * rng.randf_range(0.8, 1.3), PINE, Finish.SNOW)
		if lit and i % 2 == 0:
			add_shape(Form.OCTAHEDRON, pt + Vector3.UP * thickness * 0.31,
					Vector3.ONE * thickness * 0.25, BULB, Finish.GLOW)


## Wreath faces local +X, perpendicular to the long axis of the lion.
func wreath(center: Vector3, radius: float) -> void:
	for i in 30:
		var angle := i * TAU / 30.0
		var point := center + Vector3(0.0, cos(angle), sin(angle)) * radius
		ball(point, Vector3.ONE * radius * 0.42, PINE, Finish.SNOW)
		if i % 3 == 0:
			ball(point + Vector3.RIGHT * radius * 0.17, Vector3.ONE * radius * 0.14, RED, Finish.SHINY)
	var bow := center + Vector3.DOWN * radius * 0.78 + Vector3.RIGHT * radius * 0.22
	for side: float in [-1.0, 1.0]:
		rod(bow + Vector3(0.0, 0.18, side * 0.25) * radius, bow,
				radius * 0.38, RED, Finish.PLAIN, Form.CONE)
		rod(bow, bow + Vector3(0.0, -0.66, side * 0.28) * radius,
				radius * 0.13, RED)


func person(at: Vector3, size: float, animation: StringName, phase: float) -> Node3D:
	var person_node := MANNEQUIN.instantiate() as Node3D
	add_child(person_node)
	person_node.position = at
	person_node.scale = Vector3.ONE * size
	NpcLook.paint_pedestrian(person_node)
	var player := person_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null and player.has_animation(animation):
		player.play(animation)
		player.advance(0.0)
		player.seek(phase, true)
		player.pause()
	for mesh: MeshInstance3D in person_node.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return person_node


## The market booths share footprints and display fittings. Bryant Park's
## dark-painted jewel boxes have glass and shallow flat roofs; the other
## markets use canvas-striped wooden cabins.
func booth(at: Vector3, yaw: float, index: int, glass: bool) -> void:
	const GOODS := [Color("#b86e4d"), Color("#8d7151"), Color("#80918a"), Color("#bdb79a"),
			Color("#8c3b42"), Color("#c38740"), Color("#496787")]
	var frame := Color("#384e48") if glass else Color("#573832")
	var width := 2.72
	var depth := 2.05
	var rotation_basis := Basis(Vector3.UP, yaw)
	var p := func(x: float, y: float, z: float) -> Vector3:
		return at + rotation_basis * Vector3(x, y, z)
	var roof := 2.59 if glass else 2.40
	box(p.call(0.0, 0.09, 0.0), Vector3(width, 0.21, depth), TIMBER, Finish.PLAIN, yaw)
	box(p.call(0.0, 1.25, -0.97), Vector3(width, 2.5, 0.12), frame, Finish.PLAIN, yaw)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.98, 0.02, 0.98]:
			box(p.call(side * 1.32, roof * 0.5, z), Vector3(0.105, roof, 0.11), frame, Finish.PLAIN, yaw)
		box(p.call(side * 1.32, 0.47, 0.0), Vector3(0.105, 0.94, depth), frame, Finish.PLAIN, yaw)
		box(p.call(side * 1.32, 1.61, 0.0), Vector3(0.058, 1.34, depth),
				WHITE if glass else TIMBER, Finish.GLASS if glass else Finish.PLAIN, yaw)
	box(p.call(0.0, 0.51, 0.93), Vector3(width, 0.94, 0.14), frame, Finish.PLAIN, yaw)
	box(p.call(0.0, 1.00, 0.84), Vector3(width - 0.19, 0.095, 0.46), TIMBER, Finish.SNOW, yaw)
	box(p.call(0.0, 2.33, 0.93), Vector3(width, 0.20, 0.14), frame, Finish.PLAIN, yaw)

	if glass:
		box(p.call(0.0, 1.44, 0.94), Vector3(1.33, 0.78, 0.035), WHITE, Finish.GLASS, yaw)
		box(p.call(0.0, roof, 0.0), Vector3(2.95, 0.24, 2.29), frame, Finish.SNOW, yaw)
	else:
		for panel in 9:
			var x := -1.4 + panel * 0.35
			var cloth := RED if panel % 2 == 0 else WHITE
			for side: float in [-1.0, 1.0]:
				var slope := rotation_basis * Basis(Vector3.RIGHT, side * 0.40)
				add_shape(Form.BOX, p.call(x, 2.68, side * 0.58), Vector3(0.35, 0.10, 1.32),
						cloth, Finish.SNOW, slope)
			box(p.call(x, 2.32, 1.18), Vector3(0.35, 0.24, 0.062), cloth, Finish.PLAIN, yaw)
	for i in 9:
		var x := -1.17 + i * 0.29
		ball(p.call(x, 2.20, 0.89 if glass else 1.19), Vector3.ONE * 0.059, BULB, Finish.GLOW)
	box(p.call(0.0, 2.25, -0.58), Vector3(2.21, 0.06, 0.07), BULB, Finish.WINDOW, yaw)
	for tier in 2:
		var y := 1.04 + tier * 0.57
		box(p.call(0.0, y, -0.70), Vector3(2.46, 0.07, 0.47), Color("#b29264"), Finish.PLAIN, yaw)
		for j in 7:
			var h := rng.randf_range(0.12, 0.29)
			var tone: Color = GOODS[(index + j * 3 + tier * 4) % GOODS.size()]
			box(p.call(-1.11 + j * 0.36, y + h * 0.5, -0.63), Vector3(0.22, h, 0.25),
					tone.lightened(0.22), Finish.WINDOW, yaw)
	for j in 6:
		var h := rng.randf_range(0.12, 0.23)
		var tone: Color = GOODS[(index * 2 + j) % GOODS.size()]
		add_shape(Form.CYLINDER, p.call(-1.04 + j * 0.38, 1.06 + h * 0.5, 0.75),
				Vector3(0.15, h, 0.15), tone)
	solid(at + Vector3.UP * 0.88, Vector3(width, 1.76, depth), yaw)
