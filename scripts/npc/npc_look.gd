class_name NpcLook
## Dresses the shared mannequin skeleton in real skinned winter clothing
## (WinterGarments) with fabric/face/snow shading (shaders/npc.gdshader) and
## cold-air breath vapour (Breath). All garment meshes are generated once and
## shared; each person uses one ShaderMaterial across body and accessories
## (2-4 draw calls total).

const SHADER := preload("res://shaders/npc.gdshader")
const MANNEQUIN_HEIGHT := 1.83

# Realistic January NYC palettes (sRGB).
const COATS_NEUTRAL := [
	Color(0.07, 0.07, 0.08), Color(0.07, 0.07, 0.08), Color(0.09, 0.09, 0.10),
	Color(0.10, 0.14, 0.24), Color(0.10, 0.14, 0.24),
	Color(0.18, 0.19, 0.21), Color(0.28, 0.29, 0.32),
	Color(0.22, 0.25, 0.16), Color(0.12, 0.20, 0.15),
	Color(0.56, 0.43, 0.28), Color(0.24, 0.16, 0.11),
	Color(0.32, 0.10, 0.12), Color(0.46, 0.44, 0.40),
]
const COATS_OVERCOAT := [
	Color(0.08, 0.08, 0.09), Color(0.08, 0.08, 0.09),
	Color(0.10, 0.13, 0.22), Color(0.20, 0.21, 0.23),
	Color(0.32, 0.32, 0.34), Color(0.58, 0.44, 0.27),
	Color(0.54, 0.40, 0.25), Color(0.24, 0.17, 0.12),
	Color(0.30, 0.10, 0.12), Color(0.13, 0.20, 0.16),
]
const PUFFERS_BRIGHT := [
	Color(0.64, 0.12, 0.14), Color(0.74, 0.53, 0.14),
	Color(0.13, 0.30, 0.60), Color(0.70, 0.30, 0.12),
	Color(0.10, 0.36, 0.40), Color(0.44, 0.15, 0.30),
	Color(0.14, 0.40, 0.25),
]
const INNERS := [
	Color(0.76, 0.73, 0.67), Color(0.22, 0.23, 0.25), Color(0.10, 0.10, 0.12),
	Color(0.14, 0.18, 0.28), Color(0.44, 0.14, 0.15), Color(0.36, 0.38, 0.34),
	Color(0.58, 0.48, 0.36), Color(0.46, 0.47, 0.50),
]
const JEANS := [
	Color(0.11, 0.15, 0.25), Color(0.18, 0.25, 0.38),
	Color(0.28, 0.36, 0.50), Color(0.08, 0.08, 0.09),
]
const TROUSERS := [
	Color(0.08, 0.08, 0.09), Color(0.17, 0.18, 0.20),
	Color(0.28, 0.29, 0.31), Color(0.12, 0.15, 0.24),
	Color(0.42, 0.36, 0.28), Color(0.22, 0.24, 0.18),
]
const BOOTS := [
	Color(0.07, 0.07, 0.08), Color(0.07, 0.07, 0.08),
	Color(0.22, 0.14, 0.09), Color(0.36, 0.23, 0.13),
	Color(0.56, 0.39, 0.20), Color(0.28, 0.11, 0.11),
]
const GLOVES := [
	Color(0.07, 0.07, 0.08), Color(0.14, 0.14, 0.16),
	Color(0.22, 0.15, 0.11), Color(0.11, 0.15, 0.24),
	Color(0.34, 0.12, 0.13),
]
const FUR_TRIMS := [
	Color(0.54, 0.43, 0.31), Color(0.45, 0.42, 0.39),
	Color(0.26, 0.20, 0.15), Color(0.68, 0.62, 0.53),
]
const HATS := [
	Color(0.09, 0.09, 0.10), Color(0.19, 0.20, 0.22),
	Color(0.12, 0.16, 0.26), Color(0.48, 0.14, 0.15),
	Color(0.72, 0.67, 0.58), Color(0.16, 0.28, 0.20),
	Color(0.68, 0.48, 0.16), Color(0.56, 0.26, 0.16),
	Color(0.48, 0.32, 0.36),
]
const SCARVES := [
	Color(0.66, 0.56, 0.42), Color(0.48, 0.13, 0.15),
	Color(0.76, 0.72, 0.64), Color(0.18, 0.19, 0.22),
	Color(0.12, 0.18, 0.30), Color(0.18, 0.30, 0.22),
	Color(0.60, 0.28, 0.15), Color(0.42, 0.43, 0.45),
]
const BAGS := [
	Color(0.08, 0.08, 0.09), Color(0.16, 0.17, 0.19),
	Color(0.12, 0.16, 0.24), Color(0.26, 0.18, 0.12),
	Color(0.24, 0.26, 0.19), Color(0.58, 0.50, 0.38),
]
const DELIVERY_BAGS := [
	Color(0.08, 0.08, 0.09), Color(0.09, 0.26, 0.16),
	Color(0.64, 0.14, 0.12), Color(0.76, 0.34, 0.10),
	Color(0.12, 0.22, 0.46),
]
const HI_VIS := [Color(0.76, 0.86, 0.14), Color(0.90, 0.38, 0.08)]
const SKIN_TONES := [
	Color(0.90, 0.74, 0.62), Color(0.86, 0.68, 0.54), Color(0.80, 0.60, 0.47),
	Color(0.72, 0.52, 0.38), Color(0.60, 0.42, 0.29), Color(0.48, 0.32, 0.21),
	Color(0.35, 0.22, 0.15),
]
const HAIR_COLORS := [
	Color(0.05, 0.04, 0.04), Color(0.06, 0.05, 0.04), Color(0.12, 0.08, 0.05),
	Color(0.18, 0.12, 0.07), Color(0.28, 0.18, 0.11), Color(0.48, 0.36, 0.22),
	Color(0.68, 0.56, 0.36), Color(0.38, 0.16, 0.09), Color(0.52, 0.52, 0.52),
	Color(0.76, 0.75, 0.73),
]


## Dresses a pedestrian with a random January New York outfit, height/build,
## winter accessories and cold-air breath vapour.
static func paint_pedestrian(model: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_apply_outfit(model, _random_pedestrian_spec(rng))


## Deterministic pedestrian outfit from a seed (useful for tests/previews).
static func paint_pedestrian_seeded(model: Node, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	_apply_outfit(model, _random_pedestrian_spec(rng))


## Dresses the player in a tailored, high-detail winter outfit designed to look
## crisp from behind, up close, and in a seated cycling pose: dark teal or
## mustard quilted puffer, indigo jeans, brown winter boots, charcoal beanie,
## warm knit scarf, dark gloves and breath vapour.
static func paint_player(model: Node, seed := 7) -> void:
	var teal := (seed % 2) != 0
	var spec := {
		"body": WinterGarments.BodyStyle.PLAYER_PUFFER,
		"head": WinterGarments.HeadStyle.BEANIE,
		"scarf": WinterGarments.ScarfStyle.WRAP,
		"bag": WinterGarments.BagStyle.NONE,
		"height": 1.78,
		"build_x": 1.0,
		"build_z": 1.0,
		"is_player": true,
		"params": {
			"skin_color": Color(0.84, 0.66, 0.54),
			"coat_color": Color(0.10, 0.33, 0.38) if teal else Color(0.72, 0.51, 0.14),
			"inner_color": Color(0.15, 0.16, 0.18),
			"pant_color": Color(0.12, 0.17, 0.29),
			"boot_color": Color(0.36, 0.23, 0.13) if teal else Color(0.20, 0.13, 0.09),
			"sole_color": Color(0.06, 0.06, 0.07),
			"glove_color": Color(0.09, 0.09, 0.10),
			"trim_color": Color(0.09, 0.12, 0.14) if teal else Color(0.14, 0.12, 0.10),
			"hat_color": Color(0.17, 0.18, 0.20) if teal else Color(0.10, 0.14, 0.22),
			"scarf_color": Color(0.75, 0.69, 0.58) if teal else Color(0.16, 0.18, 0.22),
			"hair_color": Color(0.13, 0.09, 0.06),
			"bag_color": Color(0.12, 0.13, 0.15),
			"accent_color": Color(0.48, 0.20, 0.16) if teal else Color(0.68, 0.62, 0.52),
			"coat_flags": Vector4(0.25, 0.75, 0.0, 1.0),
		},
	}
	_apply_outfit(model, spec)
	if model is Node3D:
		Breath.attach(model as Node3D)


## Compatibility shim only while older pre-refactor thug.gd exists in STABLE=1
## mirrors; thug gang clothes are removed.
static func paint_thug(model: Node, _gang := 0, _net_id := 0) -> void:
	paint_pedestrian(model)


## Applies a specific outfit dictionary (also callable by lineup tests to show
## every archetype side by side).
static func apply_spec(model: Node, spec: Dictionary) -> void:
	_apply_outfit(model, spec)


static func _random_pedestrian_spec(rng: RandomNumberGenerator) -> Dictionary:
	var roll := rng.randf()
	var body: WinterGarments.BodyStyle
	var female := rng.randf() < 0.48
	var is_child := false
	var is_hivis := false
	var is_delivery := false

	if roll < 0.06:
		is_child = true
		body = WinterGarments.BodyStyle.CHILD_PUFFER
	elif roll < 0.36:
		body = WinterGarments.BodyStyle.PUFFER_F if female else WinterGarments.BodyStyle.PUFFER_M
	elif roll < 0.60:
		body = WinterGarments.BodyStyle.PARKA_UP if rng.randf() < 0.48 else WinterGarments.BodyStyle.PARKA_DOWN
	elif roll < 0.84:
		body = WinterGarments.BodyStyle.OVERCOAT_F if female else WinterGarments.BodyStyle.OVERCOAT_M
	elif roll < 0.94:
		body = WinterGarments.BodyStyle.HOODIE_JACKET
	elif roll < 0.975:
		is_hivis = true
		female = rng.randf() < 0.2
		body = WinterGarments.BodyStyle.WORK_HIVIS
	else:
		is_delivery = true
		female = rng.randf() < 0.15
		body = WinterGarments.BodyStyle.WORK_HIVIS if rng.randf() < 0.5 else WinterGarments.BodyStyle.PUFFER_M

	# Height & build variety
	var height: float
	var build_x: float
	var build_z: float
	if is_child:
		height = rng.randf_range(1.18, 1.42)
		build_x = rng.randf_range(0.96, 1.06)
		build_z = rng.randf_range(0.96, 1.06)
	elif female:
		height = rng.randf_range(1.55, 1.75)
		build_x = rng.randf_range(0.90, 1.03)
		build_z = rng.randf_range(0.92, 1.04)
	else:
		height = rng.randf_range(1.68, 1.92)
		build_x = rng.randf_range(0.95, 1.12)
		build_z = rng.randf_range(0.95, 1.10)

	# Colors
	var coat: Color
	if is_hivis:
		coat = _pick(rng, HI_VIS)
	elif is_delivery:
		coat = _pick(rng, [Color(0.08, 0.08, 0.09), Color(0.10, 0.14, 0.22), Color(0.18, 0.19, 0.21)])
	elif is_child:
		coat = _pick(rng, PUFFERS_BRIGHT) if rng.randf() < 0.72 else _pick(rng, COATS_NEUTRAL)
	elif body in [WinterGarments.BodyStyle.PUFFER_M, WinterGarments.BodyStyle.PUFFER_F]:
		coat = _pick(rng, PUFFERS_BRIGHT) if rng.randf() < 0.24 else _pick(rng, COATS_NEUTRAL)
	elif body in [WinterGarments.BodyStyle.OVERCOAT_M, WinterGarments.BodyStyle.OVERCOAT_F]:
		coat = _pick(rng, COATS_OVERCOAT)
	else:
		coat = _pick(rng, COATS_NEUTRAL)

	var pants: Color
	if is_hivis or is_delivery:
		pants = _pick(rng, [JEANS[0], JEANS[1], TROUSERS[0], TROUSERS[1]])
	elif body in [WinterGarments.BodyStyle.OVERCOAT_M, WinterGarments.BodyStyle.OVERCOAT_F]:
		pants = _pick(rng, TROUSERS)
	else:
		pants = _pick(rng, JEANS) if rng.randf() < 0.58 else _pick(rng, TROUSERS)

	var boots := _pick(rng, BOOTS)
	var gloves := _pick(rng, GLOVES)
	var inner := _pick(rng, INNERS)
	var trim := Color(0.80, 0.84, 0.82) if (body == WinterGarments.BodyStyle.WORK_HIVIS) else _pick(rng, FUR_TRIMS)
	var hat := _pick(rng, HATS)
	var scarf := _pick(rng, SCARVES)
	var hair := _pick(rng, HAIR_COLORS)
	var skin := _pick(rng, SKIN_TONES)
	var bag_col := _pick(rng, DELIVERY_BAGS) if is_delivery else _pick(rng, BAGS)
	var accent := Color(0.84, 0.86, 0.84) if is_delivery else _pick(rng, [Color(0.80, 0.76, 0.68), Color(0.22, 0.23, 0.25), Color(0.56, 0.18, 0.18), hat])

	# Headpiece choice
	var head: WinterGarments.HeadStyle = WinterGarments.HeadStyle.NONE
	if body == WinterGarments.BodyStyle.PARKA_UP:
		head = WinterGarments.HeadStyle.NONE
	elif is_child:
		head = WinterGarments.HeadStyle.BEANIE_POM if rng.randf() < 0.65 else WinterGarments.HeadStyle.BEANIE
	elif is_hivis or is_delivery:
		head = WinterGarments.HeadStyle.BEANIE
	else:
		var hr := rng.randf()
		if hr < 0.42:
			head = WinterGarments.HeadStyle.BEANIE_POM if (female and rng.randf() < 0.45) else WinterGarments.HeadStyle.BEANIE
		elif hr < 0.52:
			head = WinterGarments.HeadStyle.EARMUFFS_BOB if female else WinterGarments.HeadStyle.EARMUFFS_SHORT
			if female and rng.randf() < 0.4:
				head = WinterGarments.HeadStyle.EARMUFFS_BUN
		elif female:
			var fhr := rng.randf()
			if fhr < 0.34:
				head = WinterGarments.HeadStyle.HAIR_LONG
			elif fhr < 0.66:
				head = WinterGarments.HeadStyle.HAIR_BOB
			elif fhr < 0.88:
				head = WinterGarments.HeadStyle.HAIR_BUN
			else:
				head = WinterGarments.HeadStyle.HAIR_SHORT
		else:
			head = WinterGarments.HeadStyle.NONE if rng.randf() < 0.12 else WinterGarments.HeadStyle.HAIR_SHORT

	# Scarf choice
	var scarf_style: WinterGarments.ScarfStyle = WinterGarments.ScarfStyle.NONE
	if body in [WinterGarments.BodyStyle.OVERCOAT_M, WinterGarments.BodyStyle.OVERCOAT_F]:
		if rng.randf() < 0.65:
			scarf_style = WinterGarments.ScarfStyle.LOOSE if rng.randf() < 0.55 else WinterGarments.ScarfStyle.WRAP
	elif body != WinterGarments.BodyStyle.PARKA_UP and body != WinterGarments.BodyStyle.WORK_HIVIS:
		if rng.randf() < 0.48:
			scarf_style = WinterGarments.ScarfStyle.WRAP

	# Bag choice
	var bag_style: WinterGarments.BagStyle = WinterGarments.BagStyle.NONE
	if is_delivery:
		bag_style = WinterGarments.BagStyle.DELIVERY_PACK
	elif is_child:
		if rng.randf() < 0.45:
			bag_style = WinterGarments.BagStyle.BACKPACK
	elif not is_hivis:
		var br := rng.randf()
		if br < 0.24:
			bag_style = WinterGarments.BagStyle.BACKPACK
		elif br < 0.38 and female:
			bag_style = WinterGarments.BagStyle.TOTE

	var flags := Vector4(
		rng.randf_range(0.25, 0.85),
		1.0 if rng.randf() < 0.45 else 0.0,
		1.0 if (is_hivis or body == WinterGarments.BodyStyle.WORK_HIVIS) else 0.0,
		rng.randf_range(0.85, 1.15)
	)
	return {
		"body": body,
		"head": head,
		"scarf": scarf_style,
		"bag": bag_style,
		"height": height,
		"build_x": build_x,
		"build_z": build_z,
		"is_player": false,
		"params": {
			"skin_color": skin,
			"coat_color": _vary(rng, coat),
			"inner_color": _vary(rng, inner),
			"pant_color": _vary(rng, pants),
			"boot_color": _vary(rng, boots),
			"sole_color": Color(0.06, 0.06, 0.07),
			"glove_color": _vary(rng, gloves),
			"trim_color": _vary(rng, trim),
			"hat_color": _vary(rng, hat),
			"scarf_color": _vary(rng, scarf),
			"hair_color": _vary(rng, hair),
			"bag_color": _vary(rng, bag_col),
			"accent_color": _vary(rng, accent),
			"coat_flags": flags,
		},
	}


static func _apply_outfit(model: Node, spec: Dictionary) -> void:
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return
	var body_mi := _find_body_mesh(skeleton)
	if body_mi == null:
		return

	# Clean any previous winter accessories (and hide legacy HeroOutfit if present).
	var old_outfit := skeleton.get_node_or_null("Outfit")
	if old_outfit != null:
		old_outfit.visible = false
	for child in skeleton.get_children():
		if child.name.begins_with("Winter"):
			skeleton.remove_child(child)
			child.queue_free()

	# Build shared ShaderMaterial for this character (reused across all 1-4 meshes).
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	# Soft wrap diffuse matching toon.gdshaderinc while keeping clothing soft and real.
	mat.set_shader_parameter("toon_softness", 0.38)
	mat.set_shader_parameter("toon_lambert", 0.78)
	mat.set_shader_parameter("glint_power", 44.0)
	mat.set_shader_parameter("glint_strength", 1.5)
	var params: Dictionary = spec.get("params", {})
	for key: String in params:
		mat.set_shader_parameter(key, params[key])

	var cast_shadow := body_mi.cast_shadow
	var body_style: WinterGarments.BodyStyle = spec.get("body", WinterGarments.BodyStyle.PUFFER_M)
	body_mi.mesh = WinterGarments.body_mesh(body_style, skeleton)
	body_mi.material_override = mat

	# Headpiece (beanie, hair, or hair + earmuffs)
	var head_style: WinterGarments.HeadStyle = spec.get("head", WinterGarments.HeadStyle.NONE)
	var h_mesh := WinterGarments.head_mesh(head_style, skeleton)
	if h_mesh != null:
		if WinterGarments.is_head_skinned(head_style):
			_add_skinned_part(skeleton, "WinterHead", h_mesh, mat, cast_shadow)
		else:
			var hs := WinterGarments.head_scale_for(body_style)
			var head_xform := Transform3D.IDENTITY
			if not is_equal_approx(hs, 1.0):
				var head_idx := skeleton.find_bone("DEF-head")
				var p_pivot := skeleton.get_bone_global_rest(head_idx).affine_inverse() * Vector3(0.0, 1.56, 0.0)
				head_xform = Transform3D(Basis.IDENTITY, p_pivot) * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * hs), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -p_pivot)
			_add_bone_part(skeleton, "WinterHeadAttach", "DEF-head", h_mesh, mat, cast_shadow, head_xform)

	# Scarf (attached to DEF-spine.003)
	var scarf_style: WinterGarments.ScarfStyle = spec.get("scarf", WinterGarments.ScarfStyle.NONE)
	var s_mesh := WinterGarments.scarf_mesh(scarf_style, skeleton)
	if s_mesh != null:
		_add_bone_part(skeleton, "WinterScarfAttach", "DEF-spine.003", s_mesh, mat, cast_shadow)

	# Bag (backpack, delivery pack, or tote attached to DEF-spine.003)
	var bag_style: WinterGarments.BagStyle = spec.get("bag", WinterGarments.BagStyle.NONE)
	var b_mesh := WinterGarments.bag_mesh(bag_style, skeleton)
	if b_mesh != null:
		_add_bone_part(skeleton, "WinterBagAttach", "DEF-spine.003", b_mesh, mat, cast_shadow)

	# Apply height & build scaling cleanly on the Rig node (animations have 0 scale tracks).
	var rig := skeleton.get_parent() as Node3D
	if rig != null:
		var sy: float = float(spec.get("height", MANNEQUIN_HEIGHT)) / MANNEQUIN_HEIGHT
		var sx: float = sy * float(spec.get("build_x", 1.0))
		var sz: float = sy * float(spec.get("build_z", 1.0))
		rig.scale = Vector3(sx, sy, sz)

	# Attach cold-air breath (idempotent; also called by Pedestrian.setup).
	if model is Node3D:
		Breath.attach(model as Node3D)


static func _find_body_mesh(skeleton: Skeleton3D) -> MeshInstance3D:
	var direct := skeleton.get_node_or_null("Mannequin") as MeshInstance3D
	if direct != null:
		return direct
	for child in skeleton.get_children():
		if child is MeshInstance3D and not child.name.begins_with("Winter"):
			return child as MeshInstance3D
	return null


static func _add_skinned_part(skeleton: Skeleton3D, node_name: String, mesh: ArrayMesh, mat: Material, cast_shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = cast_shadow
	skeleton.add_child(mi)
	mi.skeleton = NodePath("..")


static func _add_bone_part(skeleton: Skeleton3D, attach_name: String, bone_name: String, mesh: ArrayMesh, mat: Material, cast_shadow: GeometryInstance3D.ShadowCastingSetting, local_xform := Transform3D.IDENTITY) -> void:
	var attach := BoneAttachment3D.new()
	attach.name = attach_name
	attach.bone_name = bone_name
	skeleton.add_child(attach)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.transform = local_xform
	mi.material_override = mat
	mi.cast_shadow = cast_shadow
	attach.add_child(mi)


static func _vary(rng: RandomNumberGenerator, color: Color) -> Color:
	var f := rng.randf_range(0.90, 1.10)
	return Color(clampf(color.r * f, 0.0, 1.0), clampf(color.g * f, 0.0, 1.0), clampf(color.b * f, 0.0, 1.0), 1.0)


static func _pick(rng: RandomNumberGenerator, items: Array) -> Color:
	return items[rng.randi() % items.size()] as Color
