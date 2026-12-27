class_name Breath
extends Node3D
## Cold-air breath vapour puffs exhaled from a character's mouth on a natural
## breathing cycle. Uses one shared 4-quad billboard mesh and one shared
## ShaderMaterial across all characters, with per-instance timing parameters,
## and hides itself past MAX_DISTANCE from the active camera.

const SHADER := preload("res://shaders/npc_breath.gdshader")
const MAX_DISTANCE := 26.0
const CHECK_INTERVAL := 0.25
## Mouth position in mannequin rest space (forward is +Z).
const MOUTH_REST_POS := Vector3(0.0, 1.620, 0.118)

static var _mesh: ArrayMesh
static var _material: ShaderMaterial

var _emitter: MeshInstance3D
var _check_wait := 0.0
var _always_visible := false


## Attaches a breath vapour emitter to the character's head bone under `model`.
## Idempotent: calling twice on the same model leaves a single emitter.
static func attach(model: Node3D) -> void:
	if model == null:
		return
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return
	var head_idx := skeleton.find_bone("DEF-head")
	if head_idx < 0:
		return
	var existing := skeleton.get_node_or_null("BreathAttachment")
	if existing != null:
		return

	var attachment := BoneAttachment3D.new()
	attachment.name = "BreathAttachment"
	attachment.bone_name = "DEF-head"
	skeleton.add_child(attachment)

	var breath := Breath.new()
	breath.name = "Breath"
	var head_inv := skeleton.get_bone_global_rest(head_idx).affine_inverse()
	breath.transform = Transform3D(head_inv.basis, head_inv * MOUTH_REST_POS)
	attachment.add_child(breath)
	breath._setup(randf_range(3.2, 4.7), randf_range(0.0, 20.0), randf_range(0.85, 1.15), randf())


## Sets deterministic breath timing (useful for hero or preview screenshots).
static func set_timing(model: Node3D, period: float, phase_offset: float, strength := 1.0, always_visible := false) -> void:
	if model == null:
		return
	var breath := model.find_child("Breath", true, false) as Breath
	if breath == null or breath._emitter == null:
		return
	breath._always_visible = always_visible
	breath._emitter.set_instance_shader_parameter("breath_params", Vector4(period, phase_offset, strength, 0.37))
	if always_visible:
		breath._emitter.visible = true


func _setup(period: float, offset: float, strength: float, seed_val: float) -> void:
	_emitter = MeshInstance3D.new()
	_emitter.name = "Vapour"
	_emitter.mesh = _shared_mesh()
	_emitter.material_override = _shared_material()
	_emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Wide cull margin so exhaled puffs drifting out from the mouth aren't clipped.
	_emitter.extra_cull_margin = 0.65
	_emitter.set_instance_shader_parameter("breath_params", Vector4(period, offset, strength, seed_val))
	add_child(_emitter)
	_check_wait = randf() * CHECK_INTERVAL


func _process(delta: float) -> void:
	if _always_visible or _emitter == null:
		return
	_check_wait -= delta
	if _check_wait > 0.0:
		return
	_check_wait = CHECK_INTERVAL
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var dist_sq := global_position.distance_squared_to(cam.global_position)
	_emitter.visible = dist_sq <= MAX_DISTANCE * MAX_DISTANCE


static func _shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material


## Four overlapping billboard quads (8 triangles total). Vertex COLOR carries
## (puff_index / 4.0, random_rotation, size_scale, lateral_drift).
static func _shared_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var quad_data := [
		[0.0, 0.12, 0.25, 0.45],
		[0.25, 0.47, 0.55, 0.62],
		[0.50, 0.81, 0.80, 0.36],
		[0.75, 0.29, 0.95, 0.56],
	]
	for q: Array in quad_data:
		var base := verts.size()
		var col := Color(q[0], q[1], q[2], q[3])
		for uv: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			verts.append(Vector3.ZERO)
			norms.append(Vector3.FORWARD)
			uvs.append(uv)
			cols.append(col)
		idx.append(base); idx.append(base + 1); idx.append(base + 2)
		idx.append(base); idx.append(base + 2); idx.append(base + 3)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _mesh
