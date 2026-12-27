class_name SnowBanks
extends Node3D
## The plowed snowbanks along Manhattan's curbs near the camera
## (tools/winter/make_banks.py builds them, one file per near city tile;
## shaders/snow_bank.gdshader draws them). Files are read and unpacked on
## worker threads; tiles leave a little farther out than they come in.

const TILE := 500.0
const LOAD_DISTANCE := 420.0
const UNLOAD_DISTANCE := 560.0
const UPDATE_INTERVAL := 0.4
const DIRECTORY := "tiles/banks/"

var material: ShaderMaterial
var _nodes := {}  # Vector2i -> MeshInstance3D (null while loading, or with no banks)
var _tasks := {}  # Vector2i -> task id
var _done := {}   # Vector2i -> surface arrays (guarded by _mutex)
var _mutex := Mutex.new()
var _cooldown := 0.0


func _ready() -> void:
	add_to_group("floating")
	material = ShaderMaterial.new()
	material.shader = preload("res://shaders/snow_bank.gdshader")


func _exit_tree() -> void:
	for tile: Vector2i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[tile])
	_tasks.clear()


func _process(delta: float) -> void:
	_take_finished()
	_cooldown -= delta
	var camera := get_viewport().get_camera_3d()
	if _cooldown > 0.0 or camera == null:
		return
	_cooldown = UPDATE_INTERVAL
	var at := WorldOrigin.to_world(camera.global_position)
	var home := Vector2i(floori(at.x / TILE), floori(at.z / TILE))
	for j in range(home.y - 1, home.y + 2):
		for i in range(home.x - 1, home.x + 2):
			var tile := Vector2i(i, j)
			if not _nodes.has(tile) and _distance(tile, at) < LOAD_DISTANCE and at.y < 400.0:
				_nodes[tile] = null
				_tasks[tile] = WorkerThreadPool.add_task(_read.bind(tile), false, "snowbanks")
	for tile: Vector2i in _nodes.keys():
		if not _tasks.has(tile) and _distance(tile, at) > UNLOAD_DISTANCE:
			if _nodes[tile]:
				(_nodes[tile] as Node).queue_free()
			_nodes.erase(tile)


static func _distance(tile: Vector2i, at: Vector3) -> float:
	var dx := maxf(maxf(tile.x * TILE - at.x, 0.0), at.x - (tile.x + 1) * TILE)
	var dz := maxf(maxf(tile.y * TILE - at.z, 0.0), at.z - (tile.y + 1) * TILE)
	return Vector2(dx, dz).length()


static func folder() -> String:
	if OS.has_feature("editor"):
		return "res://data/" + DIRECTORY
	return OS.get_executable_path().get_base_dir().path_join(DIRECTORY)


func _read(tile: Vector2i) -> void:
	var arrays := []
	var packed := FileAccess.get_file_as_bytes(folder() + "%d_%d.bank" % [tile.x, tile.y])
	if packed.size() > 4:
		var raw := packed.slice(4).decompress(packed.decode_u32(0), FileAccess.COMPRESSION_ZSTD)
		var vertices := raw.decode_u32(0)
		var at := 8
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = raw.slice(at, at + vertices * 12).to_vector3_array()
		at += vertices * 12
		arrays[Mesh.ARRAY_NORMAL] = raw.slice(at, at + vertices * 12).to_vector3_array()
		at += vertices * 12
		arrays[Mesh.ARRAY_TEX_UV] = raw.slice(at, at + vertices * 8).to_vector2_array()
		at += vertices * 8
		arrays[Mesh.ARRAY_INDEX] = raw.slice(at).to_int32_array()
	_mutex.lock()
	_done[tile] = arrays
	_mutex.unlock()


func _take_finished() -> void:
	if _tasks.is_empty():
		return
	_mutex.lock()
	var done := _done
	_done = {}
	_mutex.unlock()
	for tile: Vector2i in done:
		WorkerThreadPool.wait_for_task_completion(_tasks[tile])
		_tasks.erase(tile)
		if done[tile].is_empty():
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, done[tile])
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		add_child(node)
		node.global_position = WorldOrigin.to_local(Vector3(tile.x * TILE, 0.0, tile.y * TILE))
		_nodes[tile] = node
