extends Node3D
## Visual test lineup for winter Manhattan people: 12 diverse pedestrians plus
## the player outfit, standing and walking (plus cycling pose, close-up, rear
## view, dusk and night lighting checks via --view=lineup|closeup|behind|bike|dusk|night).
##
## Run via:
##   STABLE=1 USER_TAG=people SCENE=res://tests/people_lineup.tscn \
##     tools/winter/shot.sh lineup - 0,0,0,0 --view=lineup

const MANNEQUIN_SCENE := preload("res://assets/characters/mannequin/mannequin.glb")
const SKY_SHADER := preload("res://shaders/sky.gdshader")

var _view := "lineup"
var _screenshot := ""
var _people: Array[Node3D] = []


func _ready() -> void:
	_view = LaunchOptions.get_string("view", "lineup")
	_screenshot = LaunchOptions.get_string("screenshot", "")
	_setup_environment()
	_setup_ground()
	_spawn_lineup()
	_setup_camera()

	# Advance animations & let Forward+ settle SSAO/shadows before capture.
	await get_tree().process_frame
	await get_tree().process_frame
	for i in 4:
		await get_tree().process_frame
	if _view == "bike":
		_apply_cycling_poses()
		await get_tree().process_frame
		await get_tree().process_frame

	if _screenshot != "":
		RenderingServer.force_draw(false)
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(_screenshot)
		print("[screenshot] saved %s (view=%s, err=%d, people=%d)" % [_screenshot, _view, err, _people.size()])
		get_tree().quit()


func _setup_environment() -> void:
	var is_night := _view == "night"
	var is_dusk := _view == "dusk"
	RenderingServer.global_shader_parameter_set("snow_cover", 0.85)
	RenderingServer.global_shader_parameter_set("snowfall", 0.55)
	RenderingServer.global_shader_parameter_set("world_offset", Vector3.ZERO)
	RenderingServer.global_shader_parameter_set("night", 1.0 if is_night else 0.0)
	RenderingServer.global_shader_parameter_set("dusk", 0.85 if is_dusk else 0.0)
	RenderingServer.global_shader_parameter_set("city_lights", 1.0 if is_night else (0.5 if is_dusk else 0.0))

	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	if is_night:
		sky_mat.set_shader_parameter("zenith_color", Color(0.015, 0.03, 0.085))
		sky_mat.set_shader_parameter("horizon_color", Color(0.10, 0.12, 0.22))
		sky_mat.set_shader_parameter("below_color", Color(0.10, 0.11, 0.17))
	elif is_dusk:
		sky_mat.set_shader_parameter("zenith_color", Color(0.24, 0.56, 1.06))
		sky_mat.set_shader_parameter("horizon_color", Color(0.86, 0.78, 0.68))
		sky_mat.set_shader_parameter("below_color", Color(0.78, 0.76, 0.75))

	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_agx_contrast = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 0.5
	env.ssao_intensity = 1.4
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.58, 0.85) if is_night else Color(0.70, 0.74, 0.84)
	env.ambient_light_energy = 0.35 if is_night else 0.55

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	if is_night:
		sun.rotation_degrees = Vector3(-38.0, 25.0, 0.0)
		sun.light_color = Color(0.55, 0.66, 1.0)
		sun.light_energy = 0.28
	elif is_dusk:
		sun.rotation_degrees = Vector3(-14.0, 48.0, 0.0)
		sun.light_color = Color(1.0, 0.68, 0.36)
		sun.light_energy = 1.25
	else:
		sun.rotation_degrees = Vector3(-34.0, 32.0, 0.0)
		sun.light_color = Color(1.0, 0.95, 0.88)
		sun.light_energy = 1.55
	add_child(sun)


func _setup_ground() -> void:
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	floor_mi.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.44, 0.47) if _view != "night" else Color(0.18, 0.20, 0.24)
	mat.roughness = 0.92
	floor_mi.material_override = mat
	add_child(floor_mi)

	# Snowy curb strip behind the lineup for winter color contrast
	var snow_bank := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(24.0, 0.22, 1.8)
	snow_bank.mesh = box
	snow_bank.position = Vector3(0.0, 0.11, -3.2)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.82, 0.86, 0.92) if _view != "night" else Color(0.32, 0.36, 0.44)
	smat.roughness = 0.9
	snow_bank.material_override = smat
	add_child(snow_bank)


func _spawn_lineup() -> void:
	# Row of 13 people: Player (center-left showcase) + 12 diverse pedestrians
	# covering every coat, hat/hair, scarf, bag, body build, child, hi-vis, delivery.
	var specs := _lineup_specs()
	var spacing := 1.08
	var start_x := -0.5 * float(specs.size() - 1) * spacing

	for i in specs.size():
		var entry: Dictionary = specs[i]
		var holder := Node3D.new()
		holder.name = "Person_%02d" % i
		var x := start_x + float(i) * spacing
		var z := -0.55 if (i % 2 == 1 and _view == "lineup") else 0.15
		if _view == "closeup":
			# Tight showcase cluster of 5 key characters
			if i > 4:
				continue
			x = (float(i) - 2.0) * 0.92
			z = 0.0
		elif _view == "behind":
			if i > 5:
				continue
			x = (float(i) - 2.5) * 0.98
			z = 0.0
		elif _view == "bike":
			if i > 3:
				continue
			x = (float(i) - 1.5) * 1.15
			z = 0.0

		holder.position = Vector3(x, 0.0, z)
		var yaw: float = float(entry.get("yaw", 0.0))
		if _view == "behind":
			yaw = PI + (0.28 if i == 0 else (0.18 if i % 2 == 0 else -0.18))
		elif _view == "bike":
			yaw = 0.65 if i % 2 == 0 else -0.85
		holder.rotation.y = yaw
		add_child(holder)

		var char_inst := MANNEQUIN_SCENE.instantiate() as Node3D
		char_inst.name = "Character"
		# Character faces +Z naturally toward camera at +Z.
		holder.add_child(char_inst)

		if entry.get("player_seed", -1) >= 0:
			NpcLook.paint_player(holder, int(entry.player_seed))
		else:
			NpcLook.apply_spec(holder, entry.spec)

		# Deterministic breath timing so exhaled vapour puffs are clearly visible in shots.
		Breath.set_timing(holder, 4.0, 0.72 + float(i % 3) * 0.16, 1.05, true)

		var ap := char_inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var anim_name: String = entry.get("anim", "Idle")
		var seek_t: float = float(entry.get("seek", 0.0))
		if _view == "bike":
			anim_name = "Sitting_Idle" if i < 2 else ("Sprint" if i == 2 else "Walk")
			seek_t = 0.25
		ap.play(anim_name, 0.0)
		ap.seek(seek_t, true)
		ap.speed_scale = 0.0  # freeze crisp mid-stride / standing poses for inspection

		if i == 0 or i == 1 or i == 2 or i == 4:
			_log_mesh_stats(holder, entry.get("label", "person"))
		_people.append(holder)


## Applies a realistic forward-leaning bicycle riding pose to the first two
## characters (player teal + player mustard) to verify zero clipping in bike pose.
func _apply_cycling_poses() -> void:
	for idx in mini(2, _people.size()):
		var skel := _people[idx].find_child("Skeleton3D", true, false) as Skeleton3D
		if skel == null:
			continue
		# Lean torso forward ~24 deg, flex thighs forward ~72 deg, bend knees ~78 deg,
		# reach arms forward toward handlebars!
		_rot_bone(skel, "DEF-spine.001", Vector3(deg_to_rad(10.0), 0.0, 0.0))
		_rot_bone(skel, "DEF-spine.002", Vector3(deg_to_rad(10.0), 0.0, 0.0))
		_rot_bone(skel, "DEF-spine.003", Vector3(deg_to_rad(8.0), 0.0, 0.0))
		_rot_bone(skel, "DEF-neck", Vector3(deg_to_rad(-14.0), 0.0, 0.0))
		_rot_bone(skel, "DEF-thigh.L", Vector3(deg_to_rad(-72.0), 0.0, deg_to_rad(4.0)))
		_rot_bone(skel, "DEF-shin.L", Vector3(deg_to_rad(82.0), 0.0, 0.0))
		_rot_bone(skel, "DEF-thigh.R", Vector3(deg_to_rad(-44.0), 0.0, deg_to_rad(-4.0)))
		_rot_bone(skel, "DEF-shin.R", Vector3(deg_to_rad(52.0), 0.0, 0.0))
		_rot_bone(skel, "DEF-upper_arm.L", Vector3(deg_to_rad(-38.0), deg_to_rad(-32.0), deg_to_rad(-35.0)))
		_rot_bone(skel, "DEF-forearm.L", Vector3(deg_to_rad(-18.0), deg_to_rad(-14.0), 0.0))
		_rot_bone(skel, "DEF-upper_arm.R", Vector3(deg_to_rad(-38.0), deg_to_rad(32.0), deg_to_rad(35.0)))
		_rot_bone(skel, "DEF-forearm.R", Vector3(deg_to_rad(-18.0), deg_to_rad(14.0), 0.0))


func _rot_bone(skel: Skeleton3D, bname: String, euler: Vector3) -> void:
	var bi := skel.find_bone(bname)
	if bi >= 0:
		skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi) * Quaternion.from_euler(euler))


func _setup_camera() -> void:
	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.current = true
	add_child(cam)
	match _view:
		"closeup":
			cam.position = Vector3(0.0, 1.24, 4.35)
			cam.look_at(Vector3(0.0, 1.10, 0.0), Vector3.UP)
		"behind":
			cam.position = Vector3(0.0, 1.38, 5.2)
			cam.look_at(Vector3(0.0, 1.05, 0.0), Vector3.UP)
		"bike":
			cam.position = Vector3(0.0, 1.28, 4.6)
			cam.look_at(Vector3(0.0, 0.96, 0.0), Vector3.UP)
		_:
			cam.position = Vector3(0.0, 1.48, 13.8)
			cam.look_at(Vector3(0.0, 0.96, -0.2), Vector3.UP)


func _log_mesh_stats(holder: Node3D, label: String) -> void:
	var meshes := holder.find_children("*", "MeshInstance3D", true, false)
	var tris := 0
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var idx: PackedInt32Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
				tris += idx.size() / 3
	print("[lineup] %-18s: %d meshes (draw calls), %d tris" % [label, meshes.size(), tris])


func _lineup_specs() -> Array[Dictionary]:
	# Ordered so the first 5 (closeup) and first 6 (behind) showcase our hero & richest archetypes!
	var list: Array[Dictionary] = [
		# 0: Player (default dark teal puffer, jeans, boots, beanie, scarf, gloves)
		{"label": "player_teal", "player_seed": 7, "anim": "Idle", "seek": 0.4, "yaw": 0.12},
		# 1: Parka hood UP with fur trim (walking mid-stride to test long skirt weights!)
		{"label": "parka_up", "anim": "Walk", "seek": 0.35, "yaw": -0.15, "spec": {
			"body": WinterGarments.BodyStyle.PARKA_UP,
			"head": WinterGarments.HeadStyle.NONE,
			"scarf": WinterGarments.ScarfStyle.NONE,
			"bag": WinterGarments.BagStyle.BACKPACK,
			"height": 1.72, "build_x": 0.98, "build_z": 1.0,
			"params": {
				"skin_color": Color(0.62, 0.44, 0.31),
				"coat_color": Color(0.22, 0.26, 0.16),
				"inner_color": Color(0.14, 0.15, 0.16),
				"pant_color": Color(0.09, 0.09, 0.10),
				"boot_color": Color(0.54, 0.37, 0.19),
				"sole_color": Color(0.06, 0.06, 0.07),
				"glove_color": Color(0.10, 0.10, 0.12),
				"trim_color": Color(0.58, 0.46, 0.33),
				"hat_color": Color(0.16, 0.17, 0.19),
				"scarf_color": Color(0.48, 0.14, 0.15),
				"hair_color": Color(0.06, 0.05, 0.04),
				"bag_color": Color(0.10, 0.12, 0.15),
				"accent_color": Color(0.75, 0.72, 0.65),
				"coat_flags": Vector4(0.3, 0.0, 0.0, 1.0),
			},
		}},
		# 2: Camel tailored wool overcoat with lapels, scarf, bob hair + earmuffs, tote bag
		{"label": "overcoat_camel", "anim": "Walk", "seek": 0.98, "yaw": 0.18, "spec": {
			"body": WinterGarments.BodyStyle.OVERCOAT_F,
			"head": WinterGarments.HeadStyle.EARMUFFS_BOB,
			"scarf": WinterGarments.ScarfStyle.LOOSE,
			"bag": WinterGarments.BagStyle.TOTE,
			"height": 1.66, "build_x": 0.95, "build_z": 0.96,
			"params": {
				"skin_color": Color(0.88, 0.71, 0.58),
				"coat_color": Color(0.58, 0.44, 0.27),
				"inner_color": Color(0.12, 0.12, 0.14),
				"pant_color": Color(0.10, 0.10, 0.12),
				"boot_color": Color(0.22, 0.13, 0.09),
				"sole_color": Color(0.06, 0.06, 0.07),
				"glove_color": Color(0.20, 0.12, 0.09),
				"trim_color": Color(0.20, 0.14, 0.10),
				"hat_color": Color(0.76, 0.72, 0.65),
				"scarf_color": Color(0.46, 0.13, 0.15),
				"hair_color": Color(0.24, 0.15, 0.09),
				"bag_color": Color(0.24, 0.15, 0.10),
				"accent_color": Color(0.78, 0.72, 0.62),
				"coat_flags": Vector4(0.65, 1.0, 0.0, 1.0),
			},
		}},
		# 3: Player alternate mustard puffer (also tested in bike pose!)
		{"label": "player_mustard", "player_seed": 8, "anim": "Walk", "seek": 0.18, "yaw": -0.10},
		# 4: Delivery rider with insulated thermal backpack + dark puffer + beanie
		{"label": "delivery_rider", "anim": "Walk", "seek": 0.65, "yaw": 0.20, "spec": {
			"body": WinterGarments.BodyStyle.PUFFER_M,
			"head": WinterGarments.HeadStyle.BEANIE,
			"scarf": WinterGarments.ScarfStyle.WRAP,
			"bag": WinterGarments.BagStyle.DELIVERY_PACK,
			"height": 1.80, "build_x": 1.03, "build_z": 1.02,
			"params": {
				"skin_color": Color(0.74, 0.54, 0.39),
				"coat_color": Color(0.08, 0.09, 0.11),
				"inner_color": Color(0.22, 0.23, 0.25),
				"pant_color": Color(0.13, 0.17, 0.26),
				"boot_color": Color(0.08, 0.08, 0.09),
				"sole_color": Color(0.05, 0.05, 0.06),
				"glove_color": Color(0.08, 0.08, 0.09),
				"trim_color": Color(0.14, 0.14, 0.16),
				"hat_color": Color(0.18, 0.19, 0.22),
				"scarf_color": Color(0.24, 0.25, 0.28),
				"hair_color": Color(0.06, 0.05, 0.04),
				"bag_color": Color(0.09, 0.28, 0.16),
				"accent_color": Color(0.84, 0.86, 0.84),
				"coat_flags": Vector4(0.2, 0.0, 0.0, 1.0),
			},
		}},
		# 5: Parka hood DOWN with fur trim + long hair + scarf
		{"label": "parka_down_long", "anim": "Idle", "seek": 1.1, "yaw": -0.12, "spec": {
			"body": WinterGarments.BodyStyle.PARKA_DOWN,
			"head": WinterGarments.HeadStyle.HAIR_LONG,
			"scarf": WinterGarments.ScarfStyle.WRAP,
			"bag": WinterGarments.BagStyle.NONE,
			"height": 1.64, "build_x": 0.94, "build_z": 0.96,
			"params": {
				"skin_color": Color(0.82, 0.63, 0.49),
				"coat_color": Color(0.10, 0.14, 0.24),
				"inner_color": Color(0.68, 0.65, 0.60),
				"pant_color": Color(0.20, 0.28, 0.42),
				"boot_color": Color(0.28, 0.18, 0.12),
				"sole_color": Color(0.06, 0.06, 0.07),
				"glove_color": Color(0.14, 0.15, 0.18),
				"trim_color": Color(0.62, 0.56, 0.48),
				"hat_color": Color(0.14, 0.16, 0.22),
				"scarf_color": Color(0.72, 0.68, 0.60),
				"hair_color": Color(0.10, 0.07, 0.05),
				"bag_color": Color(0.12, 0.12, 0.14),
				"accent_color": Color(0.50, 0.18, 0.18),
				"coat_flags": Vector4(0.3, 1.0, 0.0, 1.0),
			},
		}},
		# 6: Tall man in charcoal wool overcoat, short hair, scarf, walking
		{"label": "overcoat_tall", "anim": "Walk", "seek": 0.52, "yaw": 0.08, "spec": {
			"body": WinterGarments.BodyStyle.OVERCOAT_M,
			"head": WinterGarments.HeadStyle.HAIR_SHORT,
			"scarf": WinterGarments.ScarfStyle.LOOSE,
			"bag": WinterGarments.BagStyle.NONE,
			"height": 1.90, "build_x": 1.06, "build_z": 1.04,
			"params": {
				"skin_color": Color(0.46, 0.30, 0.20),
				"coat_color": Color(0.18, 0.19, 0.21),
				"inner_color": Color(0.72, 0.69, 0.64),
				"pant_color": Color(0.12, 0.13, 0.15),
				"boot_color": Color(0.08, 0.08, 0.09),
				"sole_color": Color(0.05, 0.05, 0.06),
				"glove_color": Color(0.08, 0.08, 0.09),
				"trim_color": Color(0.16, 0.17, 0.19),
				"hat_color": Color(0.14, 0.15, 0.17),
				"scarf_color": Color(0.14, 0.22, 0.34),
				"hair_color": Color(0.05, 0.04, 0.04),
				"bag_color": Color(0.10, 0.10, 0.12),
				"accent_color": Color(0.68, 0.66, 0.62),
				"coat_flags": Vector4(0.7, 0.0, 0.0, 1.0),
			},
		}},
		# 7: Hoodie under jacket + jeans + backpack + beanie
		{"label": "hoodie_jacket", "anim": "Walk", "seek": 0.15, "yaw": -0.10, "spec": {
			"body": WinterGarments.BodyStyle.HOODIE_JACKET,
			"head": WinterGarments.HeadStyle.BEANIE,
			"scarf": WinterGarments.ScarfStyle.NONE,
			"bag": WinterGarments.BagStyle.BACKPACK,
			"height": 1.77, "build_x": 1.00, "build_z": 1.00,
			"params": {
				"skin_color": Color(0.86, 0.68, 0.55),
				"coat_color": Color(0.12, 0.16, 0.26),
				"inner_color": Color(0.56, 0.57, 0.59),
				"pant_color": Color(0.10, 0.11, 0.12),
				"boot_color": Color(0.56, 0.39, 0.20),
				"sole_color": Color(0.08, 0.07, 0.06),
				"glove_color": Color(0.12, 0.12, 0.14),
				"trim_color": Color(0.10, 0.12, 0.18),
				"hat_color": Color(0.52, 0.14, 0.15),
				"scarf_color": Color(0.20, 0.20, 0.22),
				"hair_color": Color(0.28, 0.18, 0.10),
				"bag_color": Color(0.18, 0.19, 0.21),
				"accent_color": Color(0.70, 0.68, 0.64),
				"coat_flags": Vector4(0.35, 0.0, 0.0, 1.0),
			},
		}},
		# 8: Bundled-up child in bright crimson puffer + pom-pom beanie + backpack!
		{"label": "child_puffer", "anim": "Walk", "seek": 0.42, "yaw": 0.14, "spec": {
			"body": WinterGarments.BodyStyle.CHILD_PUFFER,
			"head": WinterGarments.HeadStyle.BEANIE_POM,
			"scarf": WinterGarments.ScarfStyle.WRAP,
			"bag": WinterGarments.BagStyle.BACKPACK,
			"height": 1.30, "build_x": 1.02, "build_z": 1.02,
			"params": {
				"skin_color": Color(0.90, 0.74, 0.62),
				"coat_color": Color(0.66, 0.13, 0.15),
				"inner_color": Color(0.16, 0.22, 0.34),
				"pant_color": Color(0.12, 0.17, 0.28),
				"boot_color": Color(0.14, 0.15, 0.18),
				"sole_color": Color(0.06, 0.06, 0.07),
				"glove_color": Color(0.12, 0.18, 0.32),
				"trim_color": Color(0.14, 0.14, 0.16),
				"hat_color": Color(0.14, 0.22, 0.38),
				"scarf_color": Color(0.78, 0.74, 0.64),
				"hair_color": Color(0.45, 0.34, 0.20),
				"bag_color": Color(0.72, 0.52, 0.14),
				"accent_color": Color(0.84, 0.82, 0.78),
				"coat_flags": Vector4(0.25, 1.0, 0.0, 1.1),
			},
		}},
		# 9: Hi-vis work crew winter jacket with reflective stripes
		{"label": "work_hivis", "anim": "Idle", "seek": 0.8, "yaw": -0.06, "spec": {
			"body": WinterGarments.BodyStyle.WORK_HIVIS,
			"head": WinterGarments.HeadStyle.BEANIE,
			"scarf": WinterGarments.ScarfStyle.NONE,
			"bag": WinterGarments.BagStyle.NONE,
			"height": 1.84, "build_x": 1.09, "build_z": 1.08,
			"params": {
				"skin_color": Color(0.78, 0.59, 0.46),
				"coat_color": Color(0.78, 0.86, 0.14),
				"inner_color": Color(0.10, 0.11, 0.12),
				"pant_color": Color(0.15, 0.21, 0.33),
				"boot_color": Color(0.52, 0.36, 0.19),
				"sole_color": Color(0.07, 0.06, 0.06),
				"glove_color": Color(0.12, 0.12, 0.13),
				"trim_color": Color(0.82, 0.86, 0.84),
				"hat_color": Color(0.09, 0.09, 0.10),
				"scarf_color": Color(0.14, 0.14, 0.16),
				"hair_color": Color(0.16, 0.11, 0.07),
				"bag_color": Color(0.12, 0.12, 0.14),
				"accent_color": Color(0.82, 0.86, 0.84),
				"coat_flags": Vector4(0.2, 0.0, 1.0, 1.0),
			},
		}},
		# 10: Woman in bright cobalt puffer + hair bun + scarf
		{"label": "puffer_cobalt", "anim": "Walk", "seek": 0.78, "yaw": 0.12, "spec": {
			"body": WinterGarments.BodyStyle.PUFFER_F,
			"head": WinterGarments.HeadStyle.HAIR_BUN,
			"scarf": WinterGarments.ScarfStyle.WRAP,
			"bag": WinterGarments.BagStyle.NONE,
			"height": 1.60, "build_x": 0.94, "build_z": 0.95,
			"params": {
				"skin_color": Color(0.38, 0.24, 0.16),
				"coat_color": Color(0.14, 0.30, 0.62),
				"inner_color": Color(0.12, 0.12, 0.14),
				"pant_color": Color(0.08, 0.08, 0.09),
				"boot_color": Color(0.10, 0.10, 0.11),
				"sole_color": Color(0.05, 0.05, 0.06),
				"glove_color": Color(0.10, 0.10, 0.12),
				"trim_color": Color(0.10, 0.16, 0.30),
				"hat_color": Color(0.18, 0.19, 0.22),
				"scarf_color": Color(0.74, 0.70, 0.62),
				"hair_color": Color(0.05, 0.04, 0.04),
				"bag_color": Color(0.14, 0.14, 0.16),
				"accent_color": Color(0.50, 0.50, 0.52),
				"coat_flags": Vector4(0.25, 0.0, 0.0, 1.1),
			},
		}},
		# 11: Woman in black puffer + pom-pom beanie + tote
		{"label": "puffer_black_pom", "anim": "Idle", "seek": 0.2, "yaw": -0.14, "spec": {
			"body": WinterGarments.BodyStyle.PUFFER_F,
			"head": WinterGarments.HeadStyle.BEANIE_POM,
			"scarf": WinterGarments.ScarfStyle.WRAP,
			"bag": WinterGarments.BagStyle.TOTE,
			"height": 1.68, "build_x": 0.98, "build_z": 0.98,
			"params": {
				"skin_color": Color(0.84, 0.65, 0.52),
				"coat_color": Color(0.07, 0.07, 0.08),
				"inner_color": Color(0.20, 0.20, 0.22),
				"pant_color": Color(0.22, 0.30, 0.44),
				"boot_color": Color(0.28, 0.18, 0.11),
				"sole_color": Color(0.06, 0.06, 0.07),
				"glove_color": Color(0.12, 0.12, 0.14),
				"trim_color": Color(0.08, 0.08, 0.09),
				"hat_color": Color(0.70, 0.64, 0.55),
				"scarf_color": Color(0.58, 0.28, 0.16),
				"hair_color": Color(0.56, 0.44, 0.26),
				"bag_color": Color(0.42, 0.34, 0.25),
				"accent_color": Color(0.76, 0.72, 0.64),
				"coat_flags": Vector4(0.3, 1.0, 0.0, 1.05),
			},
		}},
		# 12: Man in black parka hood down + knit beanie, broad build
		{"label": "parka_black_broad", "anim": "Walk", "seek": 0.85, "yaw": 0.05, "spec": {
			"body": WinterGarments.BodyStyle.PARKA_DOWN,
			"head": WinterGarments.HeadStyle.BEANIE,
			"scarf": WinterGarments.ScarfStyle.NONE,
			"bag": WinterGarments.BagStyle.NONE,
			"height": 1.86, "build_x": 1.10, "build_z": 1.08,
			"params": {
				"skin_color": Color(0.68, 0.49, 0.35),
				"coat_color": Color(0.08, 0.08, 0.09),
				"inner_color": Color(0.18, 0.19, 0.20),
				"pant_color": Color(0.26, 0.27, 0.29),
				"boot_color": Color(0.20, 0.13, 0.08),
				"sole_color": Color(0.06, 0.06, 0.07),
				"glove_color": Color(0.08, 0.08, 0.09),
				"trim_color": Color(0.40, 0.36, 0.32),
				"hat_color": Color(0.18, 0.26, 0.20),
				"scarf_color": Color(0.20, 0.20, 0.22),
				"hair_color": Color(0.08, 0.06, 0.05),
				"bag_color": Color(0.10, 0.10, 0.12),
				"accent_color": Color(0.60, 0.58, 0.55),
				"coat_flags": Vector4(0.35, 0.0, 0.0, 1.0),
			},
		}},
	]
	return list
