class_name CitiBikeModel
extends Node3D
## Dimensions in metres, facing -Z. Batch each rigid assembly into one mesh.

const RADIUS := 0.345
const BLUE := Color("0065b4")
const NAVY := Color("104784")
const BLACK := Color("20232a")
const SILVER := Color("b6c3cb")
const ALLOY := Color("64727d")
const WHITE := Color("edfafc")
const RED := Color("e3212e")
const AMBER := Color("ffad32")
const REAR := Vector3(0, RADIUS, 0.55)
const FRONT := Vector3(0, RADIUS, -0.55)
const HUB := Vector3(0, 0.307, 0.075)
const SEAT := Vector3(0, 0.895, 0.207)
const PIVOT := Vector3(0, 0.91, -0.428)
const GRIP := Vector3(0.285, 1.087, -0.302)

var fork := Node3D.new()
var crankset := Node3D.new()
var stand := Node3D.new()
var wheels: Array[Node3D] = []
var pedals: Array[Node3D] = []
var headlight := SpotLight3D.new()
var tail := OmniLight3D.new()
var _surface: SurfaceTool
var _part: Node3D
var _paint := StandardMaterial3D.new()


func _ready() -> void:
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.roughness = 0.42
	_paint.metallic = 0.17
	_frame()
	_fork()
	_wheel(self, REAR)
	_wheel(fork, FRONT - PIVOT)
	_drive()
	_lamps()


func _begin(parent: Node3D, part: Node3D, offset: Vector3) -> void:
	if parent:
		parent.add_child(part)
	part.position = offset
	_part = part
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish() -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _surface.commit()
	mesh.material_override = _paint
	_part.add_child(mesh)


func _add(mesh: PrimitiveMesh, at: Vector3, basis: Basis, color: Color) -> void:
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normal_basis := basis.inverse().transposed()
	_surface.set_color(color)
	for index in indices:
		_surface.set_normal((normal_basis * normals[index]).normalized())
		_surface.add_vertex(at + basis * vertices[index])


func _rod(a: Vector3, b: Vector3, radius: float, color: Color, sides := 10) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = sides
	cylinder.rings = 0
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = a.distance_to(b)
	_add(cylinder, (a + b) * 0.5, Basis(Quaternion(Vector3.UP, (b - a).normalized())), color)


func _box(at: Vector3, size: Vector3, color: Color, angle := 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	_add(box, at, Basis(Vector3.RIGHT, angle), color)


func _oval(at: Vector3, radii: Vector3, color: Color) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 20
	ball.rings = 8
	_add(ball, at, Basis.from_scale(radii), color)


func _frame() -> void:
	_begin(null, self, Vector3.ZERO)
	var neck := Vector3(0, 0.69, -0.475)
	var bend := Vector3(0, 0.415, -0.095)
	_rod(HUB, SEAT, 0.017, SILVER)
	_rod(HUB, HUB.lerp(SEAT, 0.74), 0.033, BLUE)
	_rod(SEAT - Vector3.UP * 0.165, SEAT - Vector3.UP * 0.14, 0.034, BLACK)
	_rod(neck, PIVOT, 0.045, BLUE)
	_rod(neck, bend, 0.054, BLUE)
	_rod(bend, HUB, 0.054, BLUE)
	_rod(bend, HUB.lerp(SEAT, 0.26), 0.044, BLUE)
	_rod(neck + Vector3.UP * 0.126, bend + Vector3.UP * 0.062, 0.033, BLUE)
	_oval(SEAT, Vector3(0.113, 0.046, 0.126), BLACK)
	_oval(SEAT + Vector3(0, 0.002, -0.096), Vector3(0.05, 0.032, 0.095), BLACK)
	_fender(REAR, -1.39, 1.61, BLUE)
	for side: float in [-1, 1]:
		var dropout := REAR + Vector3.RIGHT * side * 0.065
		_rod(dropout, HUB + Vector3.RIGHT * side * 0.05, 0.017, NAVY)
		_rod(dropout, HUB.lerp(SEAT, 0.71), 0.015, BLUE)
		_rod(dropout, Vector3(side * 0.036, 0.485, 0.898), 0.006, SILVER)
		_oval(Vector3(side * 0.056, 0.577, 0.541), Vector3(0.012, 0.127, 0.262), BLUE)
		var nameplate := Label3D.new()
		nameplate.text = "citi bike"
		nameplate.font_size = 64
		nameplate.pixel_size = 0.0011
		nameplate.outline_size = 0
		nameplate.position = Vector3(side * 0.069, 0.575, 0.54)
		nameplate.rotation.y = side * PI / 2.0
		add_child(nameplate)
	_box(Vector3(0, 0.554, 0.873), Vector3(0.094, 0.06, 0.044), BLACK)
	_box(Vector3(0, 0.556, 0.897), Vector3(0.077, 0.035, 0.014), RED)
	_finish()
	_begin(self, stand, Vector3(-0.05, 0.32, 0.29))
	_rod(Vector3.ZERO, Vector3(-0.196, -0.29, 0.063), 0.012, ALLOY)
	_box(Vector3(-0.196, -0.29, 0.063), Vector3(0.046, 0.02, 0.052), BLACK)
	_finish()


func _fork() -> void:
	_begin(self, fork, PIVOT)
	var axle := FRONT - PIVOT
	var stem := Vector3(0, 0.122, 0.019)
	_rod(Vector3.ZERO, stem, 0.021, ALLOY)
	_fender(axle, -0.84, 1.45, SILVER)
	for side: float in [-1, 1]:
		var end := axle + Vector3.RIGHT * side * 0.062
		_rod(end, Vector3(side * 0.043, -0.173, -0.039), 0.019, BLUE)
		_rod(end, axle + Vector3(side * 0.03, 0.106, 0.361), 0.005, ALLOY)
		var elbow := Vector3(side * 0.148, 0.15, 0.041)
		var grip := Vector3(side * GRIP.x, GRIP.y, GRIP.z) - PIVOT
		_rod(stem, elbow, 0.014, SILVER)
		_rod(elbow, grip, 0.014, SILVER)
		_rod(elbow.lerp(grip, 0.55), grip + Vector3.RIGHT * side * 0.049, 0.022, BLACK)
		_rod(elbow.lerp(grip, 0.45), grip + Vector3.FORWARD * 0.055, 0.007, ALLOY)
		var loop := Vector3(side * 0.155, 0.056, -0.11)
		_rod(elbow, loop, 0.004, BLACK)
		_rod(loop, Vector3(0, -0.095, -0.045), 0.004, BLACK)
	# Front cargo tray with guard rails and a retaining strap.
	_box(Vector3(0, -0.123, -0.216), Vector3(0.403, 0.025, 0.3), BLACK)
	for h in [-0.073, -0.013, 0.043]:
		for side: float in [-1, 1]:
			_rod(Vector3(side * 0.2, h, -0.065), Vector3(side * 0.2, h, -0.365), 0.007, ALLOY)
		_rod(Vector3(-0.2, h, -0.365), Vector3(0.2, h, -0.365), 0.007, ALLOY)
	for x in [-0.2, -0.1, 0.0, 0.1, 0.2]:
		for z in [-0.065, -0.365]:
			_rod(Vector3(x, -0.13, z), Vector3(x, 0.046, z), 0.007, BLACK)
	_box(Vector3(0, 0.045, -0.215), Vector3(0.045, 0.006, 0.31), NAVY)
	_box(Vector3(0, -0.058, -0.378), Vector3(0.119, 0.064, 0.037), BLACK)
	_box(Vector3(0, -0.058, -0.399), Vector3(0.096, 0.042, 0.013), WHITE)
	_finish()


func _fender(center: Vector3, start: float, end: float, color: Color) -> void:
	var step := (end - start) / 36.0
	for i in 36:
		var angle := start + (i + 0.5) * step
		_box(center + Vector3.UP.rotated(Vector3.RIGHT, angle) * 0.372,
			Vector3(0.076, 0.016, step * 0.39), color, angle)


func _wheel(parent: Node3D, at: Vector3) -> void:
	var wheel := Node3D.new()
	wheels.append(wheel)
	_begin(parent, wheel, at)
	for ring in [[RADIUS - 0.05, RADIUS, BLACK], [0.278, 0.301, SILVER], [0.268, 0.282, ALLOY]]:
		var tire := TorusMesh.new()
		tire.inner_radius = ring[0]
		tire.outer_radius = ring[1]
		tire.rings = 56
		tire.ring_segments = 12
		_add(tire, Vector3.ZERO, Basis(Vector3.BACK, PI / 2.0), ring[2])
	_rod(Vector3.LEFT * 0.073, Vector3.RIGHT * 0.073, 0.042, ALLOY, 20)
	for i in 32:
		var angle := i * TAU / 32.0
		var side := 1 if i % 2 else -1
		var outer := Vector3.UP.rotated(Vector3.RIGHT, angle)
		var inner := outer.rotated(Vector3.RIGHT, side * 0.55)
		_rod(inner * 0.036 + Vector3.RIGHT * side * 0.036, outer * 0.28, 0.00165, SILVER, 4)
		if i % 16 == 0:
			_box(outer * 0.212, Vector3(0.012, 0.026, 0.073), AMBER, angle)
	_finish()


func _drive() -> void:
	_begin(self, crankset, HUB)
	_rod(Vector3.LEFT * 0.06, Vector3.RIGHT * 0.06, 0.035, ALLOY)
	_rod(Vector3.RIGHT * 0.057, Vector3.RIGHT * 0.082, 0.106, NAVY, 36)
	for side: float in [-1, 1]:
		_rod(Vector3.RIGHT * side * 0.089, Vector3(side * 0.089, side * 0.17, 0), 0.014, SILVER)
	_finish()
	for side: float in [-1, 1]:
		var pedal := Node3D.new()
		pedals.append(pedal)
		_begin(crankset, pedal, Vector3(side * 0.133, side * 0.17, 0))
		_box(Vector3.ZERO, Vector3(0.108, 0.027, 0.088), BLACK)
		_box(Vector3(0, 0, 0.045), Vector3(0.078, 0.014, 0.003), AMBER)
		_finish()
	_begin(self, Node3D.new(), HUB)
	_box(Vector3(0.066, 0.02, 0.235), Vector3(0.033, 0.127, 0.487), NAVY, -0.08)
	_box(Vector3(0.084, 0.038, 0.235), Vector3(0.004, 0.017, 0.421), SILVER, -0.08)
	_finish()


func _lamps() -> void:
	fork.add_child(headlight)
	headlight.position = Vector3(0, -0.058, -0.42)
	headlight.rotation.x = -0.19
	headlight.spot_range = 13.0
	headlight.spot_angle = 26.0
	headlight.light_energy = 6.0
	headlight.light_color = WHITE
	add_child(tail)
	tail.position = Vector3(0, 0.556, 0.95)
	tail.light_color = RED
	tail.light_energy = 0.55
	tail.omni_range = 1.1


func update_parts(roll: float, phase: float, steering: float, riding: bool, lights: bool) -> void:
	fork.rotation.y = steering
	for wheel in wheels:
		wheel.rotation.x = roll
	crankset.rotation.x = -phase
	for pedal in pedals:
		pedal.rotation.x = phase
	stand.rotation = Vector3(-1.49, -0.56, 0.0) if riding else Vector3.ZERO
	headlight.visible = lights
	tail.visible = lights
