class_name WinterPlaces
extends Node3D
## Streams the winter sites in the same world-meter grid as the city. Keep
## collision and graphics together under one floating-origin root.

const Kit := preload("res://scripts/world/winter_places/kit.gd")
const Rockefeller := preload("res://scripts/world/winter_places/rockefeller.gd")
const Bryant := preload("res://scripts/world/winter_places/bryant.gd")
const Wollman := preload("res://scripts/world/winter_places/wollman.gd")
const UnionSquare := preload("res://scripts/world/winter_places/union_square.gd")
const ColumbusCircle := preload("res://scripts/world/winter_places/columbus_circle.gd")
const ParkTree := preload("res://scripts/world/winter_places/park_tree.gd")

const LOAD_RADIUS := 900.0
const UNLOAD_RADIUS := 1200.0
const CHECK_INTERVAL := 0.21

class Site:
	var id: String
	var map: Vector3
	var builder_script: GDScript
	var yaw: float
	var extent: float
	var radius: float
	var properties: Dictionary

	func _init(place_id: String, position_m: Vector3, builder: GDScript,
			size: float, heading: float, distance: float, options: Dictionary) -> void:
		id = place_id
		map = position_m
		builder_script = builder
		yaw = heading
		extent = size
		radius = distance
		properties = options


var _sites: Array[Site] = []
var _active: Dictionary
var _city: CityStreamer
var _timer := 0.0


func _ready() -> void:
	add_to_group("floating")
	_add("Rockefeller", Vector3(598.0, 22.5, -71.5), Rockefeller, 72.0)
	_add("Bryant", Vector3(165.0, 22.2, 471.5), Bryant, 53.0)
	_add("Wollman", Vector3(929.0, 12.8, -1083.0), Wollman, 46.0, 0.0)
	_add("WashingtonSquare", Vector3(-984.6, 10.2, 2985.0), ParkTree, 4.0,
			Kit.GRID_YAW, LOAD_RADIUS, {"washington": true})
	_add("UnionSquare", Vector3(-432.0, 14.0, 2539.0), UnionSquare, 33.0)
	_add("MadisonSquare", Vector3(-191.0, 14.4, 1710.5), ParkTree, 4.0)
	_add("ColumbusCircle", Vector3(375.0, 24.9, -1160.0), ColumbusCircle, 27.0)


func _add(id: String, at: Vector3, script: GDScript, extent: float,
		yaw := Kit.GRID_YAW, radius := LOAD_RADIUS, properties := {}) -> void:
	_sites.append(Site.new(id, at, script, extent, yaw, radius, properties))


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_INTERVAL
	if not is_instance_valid(_city):
		_city = get_tree().root.find_child("City", true, false) as CityStreamer
	if _city == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var view := WorldOrigin.to_world(camera.global_position)
	var created := false
	for site in _sites:
		var distance := Vector2(view.x - site.map.x, view.z - site.map.z).length()
		var place: Kit = _active.get(site.id)
		if place != null:
			if distance > (UNLOAD_RADIUS if site.radius == LOAD_RADIUS else site.radius + 55.0):
				_active.erase(site.id)
				place.queue_free()
			else:
				place.detail(distance)
		elif not created and distance < site.radius and _ground_loaded(site):
			var ground := _city.ground_height_at(site.map, 0.0)
			if is_nan(ground):
				continue
			place = site.builder_script.new()
			place.name = site.id
			for key: String in site.properties:
				place.set(key, site.properties[key])
			add_child(place)
			place.assemble(_city, Vector3(site.map.x, ground, site.map.z), site.yaw)
			place.detail(distance)
			_active[site.id] = place
			created = true


func _ground_loaded(site: Site) -> bool:
	if not _city.has_collision_at(site.map):
		return false
	for x: float in [-site.extent, site.extent]:
		for z: float in [-site.extent, site.extent]:
			if not _city.has_collision_at(site.map + Vector3(x, 0.0, z)):
				return false
	return true
