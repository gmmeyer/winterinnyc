class_name WinterGarments
## Generates and caches skinned winter clothing meshes and bone-attached
## accessories in code ONCE from the shared mannequin skeleton, so all ~70
## pedestrians and the player share the same few compact ArrayMeshes.
##
## Every vertex packs garment metadata into COLOR and UV2:
##   COLOR.r = region_id / 15.0   (skin, coat, inner, pants, boot, sole, glove, trim, hat, scarf, hair, bag, accent)
##   COLOR.g = fabric_id / 7.0    (skin, puffer, wool, parka, denim, knit, fur, leather_hi_vis)
##   COLOR.b = baked_ao           (0.35..1.0 ambient occlusion at collars, hems, seams, inner legs)
##   COLOR.a = detail_param       (baffle crease, zipper/placket, hi-vis stripe, button/seam hint)
##   UV2.x   = rest_y             (rest-pose height in meters)
##   UV2.y   = snow_catch         (0..1 how much falling snow dusts this spot: high on shoulders/hats/hoods)

enum BodyStyle {
	PLAYER_PUFFER,
	PUFFER_M,
	PUFFER_F,
	PARKA_DOWN,
	PARKA_UP,
	OVERCOAT_M,
	OVERCOAT_F,
	HOODIE_JACKET,
	WORK_HIVIS,
	CHILD_PUFFER,
}

enum HeadStyle {
	NONE,
	BEANIE,
	BEANIE_POM,
	HAIR_SHORT,
	HAIR_BOB,
	HAIR_LONG,
	HAIR_BUN,
	EARMUFFS_SHORT,
	EARMUFFS_BOB,
	EARMUFFS_BUN,
}

enum ScarfStyle {
	NONE,
	WRAP,
	LOOSE,
}

enum BagStyle {
	NONE,
	BACKPACK,
	DELIVERY_PACK,
	TOTE,
}

# Region IDs (encoded in COLOR.r * 15.0, decoded in shaders/npc.gdshader).
const REG_SKIN := 0
const REG_COAT := 1
const REG_INNER := 2
const REG_PANTS := 3
const REG_BOOT := 4
const REG_SOLE := 5
const REG_GLOVE := 6
const REG_TRIM := 7
const REG_HAT := 8
const REG_SCARF := 9
const REG_HAIR := 10
const REG_BAG := 11
const REG_ACCENT := 12

# Fabric types (encoded in COLOR.g * 7.0, decoded in shaders/npc.gdshader).
const FAB_SKIN := 0
const FAB_PUFFER := 1
const FAB_WOOL := 2
const FAB_PARKA := 3
const FAB_DENIM := 4
const FAB_KNIT := 5
const FAB_FUR := 6
const FAB_LEATHER := 7

static var _bones: Dictionary = {}
static var _bone_inv: Dictionary = {}
static var _bodies: Dictionary = {}
static var _heads: Dictionary = {}
static var _scarves: Dictionary = {}
static var _bags: Dictionary = {}


static func _pack(region: int, fabric: int, ao := 1.0, detail := 0.0) -> Color:
	return Color(float(region) / 15.0, float(fabric) / 7.0, clampf(ao, 0.25, 1.0), clampf(detail, 0.0, 1.0))


## Caches bone indices and inverse rest transforms once from the mannequin's Skeleton3D.
static func _ensure_skeleton(skeleton: Skeleton3D) -> void:
	if not _bones.is_empty():
		return
	for i in skeleton.get_bone_count():
		var bname := skeleton.get_bone_name(i)
		_bones[bname] = i
		_bone_inv[bname] = skeleton.get_bone_global_rest(i).affine_inverse()


static func _b(name: String) -> int:
	return _bones.get(name, 0) as int


static func _inv(name: String) -> Transform3D:
	return _bone_inv.get(name, Transform3D.IDENTITY) as Transform3D


## Returns the cached skinned full-body winter outfit mesh for `style`.
static func body_mesh(style: BodyStyle, skeleton: Skeleton3D) -> ArrayMesh:
	_ensure_skeleton(skeleton)
	if _bodies.has(style):
		return _bodies[style] as ArrayMesh
	var mesh := _build_body(style)
	_bodies[style] = mesh
	return mesh


## Returns the cached headpiece mesh (rigid in DEF-head space, except HAIR_LONG
## which is lightly skinned in skeleton space).
static func head_mesh(style: HeadStyle, skeleton: Skeleton3D) -> ArrayMesh:
	_ensure_skeleton(skeleton)
	if style == HeadStyle.NONE:
		return null
	if _heads.has(style):
		return _heads[style] as ArrayMesh
	var mesh := _build_headpiece(style)
	_heads[style] = mesh
	return mesh


static func is_head_skinned(style: HeadStyle) -> bool:
	return style == HeadStyle.HAIR_LONG


static func head_scale_for(style: BodyStyle) -> float:
	if style == BodyStyle.CHILD_PUFFER:
		return 1.15
	if style == BodyStyle.PUFFER_F or style == BodyStyle.OVERCOAT_F:
		return 0.96
	return 1.0


## Returns the cached scarf mesh (rigid in DEF-spine.003 local space).
static func scarf_mesh(style: ScarfStyle, skeleton: Skeleton3D) -> ArrayMesh:
	_ensure_skeleton(skeleton)
	if style == ScarfStyle.NONE:
		return null
	if _scarves.has(style):
		return _scarves[style] as ArrayMesh
	var mesh := _build_scarf(style)
	_scarves[style] = mesh
	return mesh


## Returns the cached bag mesh (rigid in DEF-spine.003 local space).
static func bag_mesh(style: BagStyle, skeleton: Skeleton3D) -> ArrayMesh:
	_ensure_skeleton(skeleton)
	if style == BagStyle.NONE:
		return null
	if _bags.has(style):
		return _bags[style] as ArrayMesh
	var mesh := _build_bag(style)
	_bags[style] = mesh
	return mesh


# ---------------------------------------------------------------------------
# Skinning weight helpers (rest-pose coordinates match mannequin.glb exactly)
# ---------------------------------------------------------------------------

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Smooth torso & coat skirt weights. Below y=0.92, long coats blend from hips
## smoothly onto the left and right thighs so walking/running moves the skirt
## naturally without splitting or clipping. Short jackets optionally blend a
## small thigh share on the bottom front hem so cycling poses stay clip-free.
static func _weight_torso(p: Vector3, is_long_coat: bool, bike_hem_lift := false) -> Array:
	var b_hips := _b("DEF-hips")
	var b_s1 := _b("DEF-spine.001")
	var b_s2 := _b("DEF-spine.002")
	var b_s3 := _b("DEF-spine.003")
	var b_neck := _b("DEF-neck")
	var b_tl := _b("DEF-thigh.L")
	var b_tr := _b("DEF-thigh.R")
	var b_shl := _b("DEF-shoulder.L")
	var b_shr := _b("DEF-shoulder.R")

	var y := p.y
	if is_long_coat and y < 0.94:
		var thigh_share := _smoothstep(0.94, 0.68, y) * 0.80
		var hips_w := 1.0 - thigh_share
		var side_l := _smoothstep(-0.075, 0.075, p.x)
		var tl_w := thigh_share * side_l
		var tr_w := thigh_share * (1.0 - side_l)
		return WinterMeshBuilder.make_weights(b_hips, hips_w, b_tl, tl_w, b_tr, tr_w)
	if bike_hem_lift and y < 0.88 and p.z > 0.0:
		var lift := _smoothstep(0.88, 0.80, y) * _smoothstep(0.0, 0.12, p.z) * 0.24
		var side_l := _smoothstep(-0.06, 0.06, p.x)
		return WinterMeshBuilder.make_weights(b_hips, 1.0 - lift, b_tl, lift * side_l, b_tr, lift * (1.0 - side_l))
	if y < 1.04:
		var t := _smoothstep(0.92, 1.05, y)
		return WinterMeshBuilder.make_weights(b_hips, 1.0 - t, b_s1, t)
	if y < 1.18:
		var t := _smoothstep(1.04, 1.18, y)
		return WinterMeshBuilder.make_weights(b_s1, 1.0 - t, b_s2, t)
	if y < 1.33:
		var t := _smoothstep(1.18, 1.33, y)
		return WinterMeshBuilder.make_weights(b_s2, 1.0 - t, b_s3, t)
	if y < 1.48:
		# Outer shoulder ridge picks up a gentle shoulder bone blend so the coat
		# drops cleanly when the arms lower from T-pose.
		var sh_w := _smoothstep(0.10, 0.21, absf(p.x)) * _smoothstep(1.33, 1.46, y) * 0.35
		var neck_w := _smoothstep(1.44, 1.52, y) * (1.0 - _smoothstep(0.06, 0.12, absf(p.x))) * 0.4
		var b_sh := b_shl if p.x >= 0.0 else b_shr
		return WinterMeshBuilder.make_weights(b_s3, maxf(0.1, 1.0 - sh_w - neck_w), b_sh, sh_w, b_neck, neck_w)
	# Collar / upper neck zone
	var sh_w := _smoothstep(0.10, 0.20, absf(p.x)) * 0.35
	var neck_t := _smoothstep(1.47, 1.56, y) * (1.0 - sh_w)
	var b_sh := b_shl if p.x >= 0.0 else b_shr
	return WinterMeshBuilder.make_weights(b_s3, maxf(0.05, 1.0 - neck_t - sh_w), b_neck, neck_t, b_sh, sh_w)


static func _weight_head(p: Vector3) -> Array:
	var b_s3 := _b("DEF-spine.003")
	var b_neck := _b("DEF-neck")
	var b_head := _b("DEF-head")
	if p.y < 1.50:
		var t := _smoothstep(1.44, 1.51, p.y)
		return WinterMeshBuilder.make_weights(b_s3, 1.0 - t, b_neck, t)
	if p.y < 1.58:
		var t := _smoothstep(1.51, 1.58, p.y)
		return WinterMeshBuilder.make_weights(b_neck, 1.0 - t, b_head, t)
	return WinterMeshBuilder.make_weights(b_head, 1.0)


static func _weight_hood_up(p: Vector3) -> Array:
	var b_s3 := _b("DEF-spine.003")
	var b_neck := _b("DEF-neck")
	var b_head := _b("DEF-head")
	if p.y < 1.54:
		var t := _smoothstep(1.45, 1.55, p.y)
		return WinterMeshBuilder.make_weights(b_s3, 1.0 - t, b_neck, t)
	if p.y < 1.65:
		var t := _smoothstep(1.54, 1.65, p.y)
		return WinterMeshBuilder.make_weights(b_neck, 1.0 - t, b_head, t)
	return WinterMeshBuilder.make_weights(b_head, 1.0)


static func _weight_arm(p: Vector3, side: float) -> Array:
	var suf := ".L" if side > 0.0 else ".R"
	var b_s3 := _b("DEF-spine.003")
	var b_sh := _b("DEF-shoulder" + suf)
	var b_ua := _b("DEF-upper_arm" + suf)
	var b_fa := _b("DEF-forearm" + suf)
	var b_ha := _b("DEF-hand" + suf)
	var b_fm1 := _b("DEF-f_middle.01" + suf)
	var b_fm2 := _b("DEF-f_middle.02" + suf)
	var ax := absf(p.x)
	if ax < 0.19:
		var t := _smoothstep(0.12, 0.19, ax)
		return WinterMeshBuilder.make_weights(b_s3, 1.0 - t * 0.6, b_sh, t * 0.6)
	if ax < 0.27:
		var t := _smoothstep(0.19, 0.27, ax)
		var s3_w := (1.0 - t) * 0.25
		var sh_w := (1.0 - t) * 0.55 + 0.10
		var ua_w := 1.0 - s3_w - sh_w
		return WinterMeshBuilder.make_weights(b_s3, s3_w, b_sh, sh_w, b_ua, ua_w)
	if ax < 0.42:
		return WinterMeshBuilder.make_weights(b_ua, 1.0)
	if ax < 0.52:
		var t := _smoothstep(0.42, 0.52, ax)
		return WinterMeshBuilder.make_weights(b_ua, 1.0 - t, b_fa, t)
	if ax < 0.69:
		return WinterMeshBuilder.make_weights(b_fa, 1.0)
	if ax < 0.77:
		var t := _smoothstep(0.69, 0.77, ax)
		return WinterMeshBuilder.make_weights(b_fa, 1.0 - t, b_ha, t)
	if ax < 0.85:
		return WinterMeshBuilder.make_weights(b_ha, 1.0)
	if ax < 0.90:
		var t := _smoothstep(0.84, 0.90, ax)
		return WinterMeshBuilder.make_weights(b_ha, 1.0 - t, b_fm1, t)
	var tf := _smoothstep(0.89, 0.94, ax)
	return WinterMeshBuilder.make_weights(b_fm1, 1.0 - tf, b_fm2, tf)


static func _weight_thumb(p: Vector3, side: float) -> Array:
	var suf := ".L" if side > 0.0 else ".R"
	var b_ha := _b("DEF-hand" + suf)
	var b_t1 := _b("DEF-thumb.01" + suf)
	var b_t2 := _b("DEF-thumb.02" + suf)
	var ax := absf(p.x)
	if ax < 0.79:
		var t := _smoothstep(0.75, 0.79, ax)
		return WinterMeshBuilder.make_weights(b_ha, 1.0 - t, b_t1, t)
	var t2 := _smoothstep(0.79, 0.85, ax)
	return WinterMeshBuilder.make_weights(b_t1, 1.0 - t2, b_t2, t2)


static func _weight_leg(p: Vector3, side: float) -> Array:
	var suf := ".L" if side > 0.0 else ".R"
	var b_hips := _b("DEF-hips")
	var b_th := _b("DEF-thigh" + suf)
	var b_sh := _b("DEF-shin" + suf)
	var b_ft := _b("DEF-foot" + suf)
	var b_to := _b("DEF-toe" + suf)
	var y := p.y
	if y > 0.82:
		var t := _smoothstep(0.96, 0.80, y)
		return WinterMeshBuilder.make_weights(b_hips, 1.0 - t, b_th, t)
	if y > 0.59:
		return WinterMeshBuilder.make_weights(b_th, 1.0)
	if y > 0.47:
		var t := _smoothstep(0.59, 0.47, y)
		return WinterMeshBuilder.make_weights(b_th, 1.0 - t, b_sh, t)
	if y > 0.16:
		return WinterMeshBuilder.make_weights(b_sh, 1.0)
	if y > 0.105:
		var t := _smoothstep(0.16, 0.105, y)
		return WinterMeshBuilder.make_weights(b_sh, 1.0 - t, b_ft, t)
	var toe_t := _smoothstep(0.06, 0.135, p.z)
	return WinterMeshBuilder.make_weights(b_ft, 1.0 - toe_t, b_to, toe_t)


static func _weight_pelvis(p: Vector3) -> Array:
	var b_hips := _b("DEF-hips")
	var b_tl := _b("DEF-thigh.L")
	var b_tr := _b("DEF-thigh.R")
	var t_low := _smoothstep(0.93, 0.79, p.y) * 0.55
	var side_l := _smoothstep(-0.06, 0.06, p.x)
	return WinterMeshBuilder.make_weights(b_hips, 1.0 - t_low, b_tl, t_low * side_l, b_tr, t_low * (1.0 - side_l))


# ---------------------------------------------------------------------------
# Full-body winter outfit builders
# ---------------------------------------------------------------------------

static func _build_body(style: BodyStyle) -> ArrayMesh:
	var mb := WinterMeshBuilder.new(true)
	var hi_res := (style == BodyStyle.PLAYER_PUFFER)
	var is_female := (style == BodyStyle.PUFFER_F or style == BodyStyle.OVERCOAT_F)
	var is_child := (style == BodyStyle.CHILD_PUFFER)
	var head_scale := 1.15 if is_child else (0.96 if is_female else 1.0)

	# 1. Human head + neck (smooth organic cranium, jaw, subtle nose, brow & ears)
	_add_human_head(mb, head_scale, hi_res)

	# 2. Pelvis + relaxed winter trousers (zero muscular thigh/calf bulge)
	var pant_fab := FAB_DENIM if style in [BodyStyle.PLAYER_PUFFER, BodyStyle.PUFFER_M, BodyStyle.PUFFER_F, BodyStyle.HOODIE_JACKET, BodyStyle.WORK_HIVIS] else FAB_PARKA
	var slim_pants := is_female
	_add_trousers(mb, pant_fab, slim_pants, hi_res)

	# 3. Chunky winter boots (lugged dark sole + rounded boot upper + padded cuff)
	var sleek_boot := (style == BodyStyle.OVERCOAT_M or style == BodyStyle.OVERCOAT_F)
	_add_boots(mb, sleek_boot, hi_res)

	# 4. Outerwear coat / jacket + sleeves + winter gloves/mittens
	match style:
		BodyStyle.PLAYER_PUFFER:
			_add_puffer_torso(mb, 16, 0.81, 1.0, false, true)
			_add_puffer_sleeves(mb, 12, 1.0)
			_add_gloves(mb, false)
		BodyStyle.PUFFER_M:
			_add_puffer_torso(mb, 12, 0.82, 1.0, false, false)
			_add_puffer_sleeves(mb, 10, 1.0)
			_add_gloves(mb, false)
		BodyStyle.PUFFER_F:
			_add_puffer_torso(mb, 12, 0.75, 0.92, true, false)
			_add_puffer_sleeves(mb, 10, 0.90)
			_add_gloves(mb, false)
		BodyStyle.CHILD_PUFFER:
			_add_puffer_torso(mb, 12, 0.82, 1.06, false, false)
			_add_puffer_sleeves(mb, 10, 1.05)
			_add_gloves(mb, true)
		BodyStyle.PARKA_DOWN:
			_add_parka_torso(mb, 12, false)
			_add_tailored_sleeves(mb, 10, FAB_PARKA, 0.078, false)
			_add_gloves(mb, true)
		BodyStyle.PARKA_UP:
			_add_parka_torso(mb, 12, true)
			_add_tailored_sleeves(mb, 10, FAB_PARKA, 0.078, false)
			_add_gloves(mb, true)
		BodyStyle.OVERCOAT_M:
			_add_overcoat_torso(mb, 12, false)
			_add_tailored_sleeves(mb, 10, FAB_WOOL, 0.071, false)
			_add_gloves(mb, false)
		BodyStyle.OVERCOAT_F:
			_add_overcoat_torso(mb, 12, true)
			_add_tailored_sleeves(mb, 10, FAB_WOOL, 0.066, false)
			_add_gloves(mb, false)
		BodyStyle.HOODIE_JACKET:
			_add_hoodie_jacket_torso(mb, 12)
			_add_tailored_sleeves(mb, 10, FAB_PARKA, 0.074, false)
			_add_gloves(mb, false)
		BodyStyle.WORK_HIVIS:
			_add_hivis_torso(mb, 12)
			_add_tailored_sleeves(mb, 10, FAB_PARKA, 0.077, true)
			_add_gloves(mb, false)

	mb.recompute_smooth_normals()
	return mb.commit()


## Smooth human head + neck with subtle sculpted jawline, chin, brow, nose bridge
## and ears. UV encodes normalized face coordinates so shaders/npc.gdshader can
## place brow shadow, eye sockets, nose shadow and winter cheek flush cleanly.
static func _add_human_head(mb: WinterMeshBuilder, head_scale: float, hi_res: bool) -> void:
	var pivot := Vector3(0.0, 1.56, 0.0)
	var scale_pt := func(p: Vector3) -> Vector3:
		return pivot + (p - pivot) * head_scale

	# Neck cylinder (y = 1.45..1.59, tucked inside coat collar & into jaw)
	var n_segs := 12 if hi_res else 10
	var neck_rings: Array = []
	var neck_centers := PackedVector3Array()
	var neck_ys := [1.45, 1.50, 1.55, 1.60]
	var neck_rs := [0.060, 0.056, 0.055, 0.058]
	for ri in neck_ys.size():
		var y: float = neck_ys[ri]
		var r: float = neck_rs[ri]
		var cz := lerpf(-0.012, -0.002, float(ri) / 3.0)
		var ring := PackedInt32Array()
		neck_centers.append(scale_pt.call(Vector3(0.0, y, cz)))
		for s in n_segs + 1:
			var tu := float(s) / float(n_segs)
			var ang := tu * TAU
			var lp := scale_pt.call(Vector3(cos(ang) * r, y, cz + sin(ang) * r * 1.04))
			var ao := lerpf(0.72, 0.92, float(ri) / 3.0)
			if sin(ang) > 0.3 and y > 1.54:
				ao *= 0.84  # subtle shadow right under the chin
			var bw := _weight_head(lp)
			ring.append(mb.add_vertex(lp, Vector3(cos(ang), 0.0, sin(ang)), Vector2(0.0, 0.0), Vector2(y, 0.0), _pack(REG_SKIN, FAB_SKIN, ao, 0.0), bw[0], bw[1]))
		neck_rings.append(ring)
	mb.stitch_rings(neck_rings, false, Vector3.ZERO, neck_centers)

	# Sculpted human head (cranium + tapered jaw + chin + nose bridge + brow)
	var segs_u := 18 if hi_res else 14
	var segs_v := 14 if hi_res else 11
	var head_center := Vector3(0.0, 1.702, -0.004)
	var head_radii := Vector3(0.084, 0.122, 0.104)
	var deform := func(u: Vector3, p: Vector3) -> Vector3:
		var q := p
		# Taper lower half into a natural human jaw and chin (not a bowling ball).
		if u.y < 0.0:
			var jaw_t := clampf(-u.y, 0.0, 1.0)
			var front := clampf(u.z, 0.0, 1.0)
			q.x *= 1.0 - 0.30 * jaw_t * (0.55 + 0.45 * front)
			# Subtle chin projection forward/down
			q.z += 0.012 * pow(front, 2.0) * smoothstep_f(0.15, 0.75, jaw_t) * (1.0 - smoothstep_f(0.75, 1.0, jaw_t))
			# Flatten back of jaw toward neck
			if u.z < -0.1:
				q.z += 0.022 * clampf(-u.z, 0.0, 1.0) * jaw_t
		# Slight cranium fullness at back-top of skull
		if u.y > 0.15 and u.z < 0.0:
			q.z -= 0.008 * clampf(-u.z, 0.0, 1.0) * smoothstep_f(0.15, 0.7, u.y)
		# Gentle brow ridge & slight eye-socket recess
		if u.z > 0.45:
			var brow := exp(-pow((u.y - 0.17) / 0.11, 2.0)) * exp(-pow(u.x / 0.65, 2.0))
			q.z += 0.0045 * brow
			var eye_x := absf(u.x) - 0.34
			var eye_socket := exp(-pow(eye_x / 0.16, 2.0)) * exp(-pow((u.y - 0.04) / 0.10, 2.0))
			q.z -= 0.004 * eye_socket
			# Sculpted nose bridge and tip
			var nose_w := exp(-pow(u.x / 0.14, 2.0))
			var nose_h := smoothstep_f(-0.30, -0.14, u.y) * (1.0 - smoothstep_f(-0.08, 0.15, u.y))
			var nose_tip := exp(-pow((u.y + 0.16) / 0.10, 2.0))
			q.z += (0.013 * nose_h + 0.007 * nose_tip) * nose_w
		return scale_pt.call(q)

	var col_fn := func(lp: Vector3, u: Vector3) -> Color:
		var ao := 1.0
		if u.y < -0.5:
			ao = lerpf(1.0, 0.82, clampf((-u.y - 0.5) * 2.0, 0.0, 1.0))
		# Pack face front flag in detail_param (1.0 on front of face for shader features)
		var front_mask := _smoothstep(0.25, 0.72, u.z)
		return _pack(REG_SKIN, FAB_SKIN, ao, front_mask)

	var uv2_fn := func(lp: Vector3, u: Vector3) -> Vector2:
		# Encode normalized face coordinates for skin/face shading in UV2? No, keep
		# UV2 = (rest_y, snow_catch) and pass face (x, y) in UV via a post-pass or
		# compute from UV! Even simpler: in add_ellipsoid, UV = (tu, tv) where
		# theta = tu * TAU (front +Z is tu = 0.25), phi = tv * PI (top=0, bottom=1).
		return Vector2(lp.y, 0.0)

	var skin_fn := func(lp: Vector3) -> Array:
		return _weight_head(lp)

	mb.add_ellipsoid(head_center, head_radii, segs_u, segs_v, col_fn, uv2_fn, skin_fn, deform)

	# Subtle sculpted ears on left and right
	for side in [-1.0, 1.0]:
		var ear_c: Vector3 = scale_pt.call(Vector3(side * 0.084, 1.690, -0.008))
		var ear_r := Vector3(0.014, 0.028, 0.018) * head_scale
		mb.add_ellipsoid(
			ear_c, ear_r, 6, 5,
			func(_lp: Vector3, _u: Vector3) -> Color: return _pack(REG_SKIN, FAB_SKIN, 0.88, 0.0),
			func(lp: Vector3, _u: Vector3) -> Vector2: return Vector2(lp.y, 0.0),
			skin_fn
		)


static func smoothstep_f(e0: float, e1: float, x: float) -> float:
	return _smoothstep(e0, e1, x)


## Relaxed winter trousers / jeans: closed pelvis + two generous tapered pant legs
## with subtle fabric stacking just above the winter boot cuff.
static func _add_trousers(mb: WinterMeshBuilder, fabric: int, slim: bool, hi_res: bool) -> void:
	var segs := 14 if hi_res else 10
	var width_mul := 0.94 if slim else 1.02

	# Pelvis / hips shorts block (y = 0.78..1.03) so crotch never gaps in any stride
	var pelv_ys := [0.78, 0.84, 0.91, 0.97, 1.03]
	var pelv_rx := [0.165, 0.180, 0.184, 0.175, 0.162]
	var pelv_rz := [0.115, 0.132, 0.138, 0.132, 0.122]
	var pelv_cz := [-0.005, -0.008, -0.008, -0.002, 0.004]
	var p_rings: Array = []
	var p_centers := PackedVector3Array()
	for ri in pelv_ys.size():
		var y: float = pelv_ys[ri]
		var rx: float = pelv_rx[ri] * (1.03 if slim else 1.0)
		var rz: float = pelv_rz[ri]
		var cz: float = pelv_cz[ri]
		p_centers.append(Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		for s in segs + 1:
			var tu := float(s) / float(segs)
			var ang := tu * TAU
			var px := cos(ang) * rx
			var pz := cz + sin(ang) * rz
			var lp := Vector3(px, y, pz)
			var ao := 0.76 if ri == 0 else (0.86 if ri == 4 else 0.94)
			var bw := _weight_pelvis(lp)
			ring.append(mb.add_vertex(lp, Vector3(cos(ang), 0.0, sin(ang)), Vector2(tu * 0.95, y), Vector2(y, 0.0), _pack(REG_PANTS, fabric, ao, 0.0), bw[0], bw[1]))
		p_rings.append(ring)
	mb.stitch_rings(p_rings, false, Vector3.ZERO, p_centers)
	# Cap pelvis underside so looking up from low camera never sees a hole
	var bw_bot := WinterMeshBuilder.make_weights(_b("DEF-hips"), 1.0)
	mb.cap_ring(p_rings[0], Vector3(0.0, 0.79, -0.005), Vector3.DOWN, Vector2(0.5, 0.78), Vector2(0.78, 0.0), _pack(REG_PANTS, fabric, 0.65, 0.0), bw_bot[0], bw_bot[1])

	# Left & Right pant legs (y = 0.13..0.95) — smooth straight/relaxed taper, NO muscle contours
	var leg_ys := [0.13, 0.17, 0.21, 0.30, 0.42, 0.53, 0.65, 0.78, 0.88, 0.95]
	var leg_rx := [0.068, 0.075, 0.071, 0.072, 0.074, 0.077, 0.085, 0.094, 0.098, 0.094]
	var leg_rz := [0.070, 0.078, 0.073, 0.074, 0.076, 0.080, 0.090, 0.098, 0.102, 0.096]
	var leg_cz := [-0.012, -0.016, -0.022, -0.028, -0.026, -0.010, 0.004, 0.006, 0.002, -0.002]
	var l_segs := 12 if hi_res else 10
	for side in [-1.0, 1.0]:
		var cx := side * 0.092
		var rings: Array = []
		var centers := PackedVector3Array()
		for ri in leg_ys.size():
			var y: float = leg_ys[ri]
			var rx: float = leg_rx[ri] * width_mul
			var rz: float = leg_rz[ri] * width_mul
			var cz: float = leg_cz[ri]
			centers.append(Vector3(cx, y, cz))
			var ring := PackedInt32Array()
			for s in l_segs + 1:
				var tu := float(s) / float(l_segs)
				var ang := tu * TAU
				var dx := cos(ang) * rx
				var dz := sin(ang) * rz
				var lp := Vector3(cx + dx, y, cz + dz)
				# Subtle AO on inner leg (facing center) and right at boot cuff hem
				var inner_face := clampf(-dx * side / maxf(rx, 0.01), 0.0, 1.0)
				var ao := 1.0 - 0.16 * inner_face
				if ri == 0:
					ao *= 0.78
				elif ri == 1:
					ao *= 0.96  # subtle cuff fold stacking above boot
				var detail := 1.0 if ri == 1 else 0.0
				var bw := _weight_leg(lp, side)
				ring.append(mb.add_vertex(lp, Vector3(cos(ang), 0.0, sin(ang)), Vector2(tu * 0.48, y), Vector2(y, 0.0), _pack(REG_PANTS, fabric, ao, detail), bw[0], bw[1]))
			rings.append(ring)
		mb.stitch_rings(rings, false, Vector3.ZERO, centers)


## Winter boots: chunky treaded dark sole + rounded boot upper + padded collar cuff.
static func _add_boots(mb: WinterMeshBuilder, sleek: bool, hi_res: bool) -> void:
	var segs := 12 if hi_res else 10
	for side in [-1.0, 1.0]:
		var cx := side * 0.092
		var skin_fn := func(lp: Vector3) -> Array:
			return _weight_leg(lp, side)

		# 1. Lugged dark rubber outsole (y = 0.002..0.034)
		var sole_w := 0.056 if sleek else 0.064
		var sole_len := 0.162 if sleek else 0.170
		mb.add_superbox(
			Vector3(cx, 0.018, 0.062), Vector3(sole_w, 0.017, sole_len),
			0.35, segs, 6,
			func(lp: Vector3, _u: Vector3) -> Color:
				var ao := 0.72 if lp.y < 0.012 else 0.88
				return _pack(REG_SOLE, FAB_LEATHER, ao, 0.0),
			func(lp: Vector3, _u: Vector3) -> Vector2: return Vector2(lp.y, 0.0),
			skin_fn
		)

		# 2. Boot vamp / rounded toe box & heel (y = 0.025..0.112)
		var vamp_c := Vector3(cx, 0.068, 0.058)
		var vamp_r := Vector3(0.054 if sleek else 0.061, 0.045, 0.155 if sleek else 0.162)
		var vamp_deform := func(u: Vector3, p: Vector3) -> Vector3:
			var q := p
			# Flatten bottom cleanly onto sole
			if u.y < -0.2:
				q.y = maxf(q.y, 0.028)
			# Slope upper front down smoothly toward toe box
			if u.z > 0.15 and u.y > 0.0:
				var tz := clampf((u.z - 0.15) / 0.85, 0.0, 1.0)
				q.y -= 0.020 * tz * u.y
				q.x = cx + (q.x - cx) * (1.0 - 0.14 * tz)
			return q
		mb.add_ellipsoid(
			vamp_c, vamp_r, segs, 7,
			func(lp: Vector3, u: Vector3) -> Color:
				var ao := 0.86 if lp.y < 0.042 else 0.98
				# Subtle lace/tongue detail along upper front
				var lace := 0.7 if (u.y > 0.35 and u.z > -0.05 and u.z < 0.55 and absf(u.x) < 0.32) else 0.0
				return _pack(REG_BOOT, FAB_LEATHER, ao, lace),
			func(lp: Vector3, _u: Vector3) -> Vector2: return Vector2(lp.y, 0.0),
			skin_fn, vamp_deform
		)

		# 3. Boot ankle shaft (y = 0.08..0.185) + padded collar ring
		var sh_ys := [0.08, 0.125, 0.165, 0.188]
		var sh_rx := [0.056, 0.057, 0.060, 0.057]
		var sh_rz := [0.068, 0.062, 0.064, 0.060]
		if not sleek:
			sh_rx = [0.061, 0.063, 0.067, 0.063]
			sh_rz = [0.072, 0.067, 0.070, 0.065]
		var sh_rings: Array = []
		var sh_centers := PackedVector3Array()
		for ri in sh_ys.size():
			var y: float = sh_ys[ri]
			var cz := lerpf(-0.015, -0.016, float(ri) / 3.0)
			sh_centers.append(Vector3(cx, y, cz))
			var ring := PackedInt32Array()
			for s in segs + 1:
				var tu := float(s) / float(segs)
				var ang := tu * TAU
				var lp := Vector3(cx + cos(ang) * sh_rx[ri], y, cz + sin(ang) * sh_rz[ri])
				var reg := REG_TRIM if (not sleek and ri >= 2) else REG_BOOT
				var fab := FAB_FUR if (not sleek and ri >= 2) else FAB_LEATHER
				var ao := 0.82 if ri == 3 else 0.95
				var bw := _weight_leg(lp, side)
				ring.append(mb.add_vertex(lp, Vector3(cos(ang), 0.0, sin(ang)), Vector2(tu * 0.4, y), Vector2(y, 0.0), _pack(reg, fab, ao, 0.0), bw[0], bw[1]))
			sh_rings.append(ring)
		mb.stitch_rings(sh_rings, false, Vector3.ZERO, sh_centers)


## Quilted puffer jacket torso: real 3D horizontal down-filled baffles, standing
## insulated collar, front zipper placket, slight hem cinch.
static func _add_puffer_torso(mb: WinterMeshBuilder, segs: int, hem_y: float, fullness: float, female: bool, bike_hem_lift: bool) -> void:
	# 6 horizontal baffles from hem_y up to shoulders (1.47), then standing collar (1.49..1.575).
	# Each baffle has a seam pinch ring and a puffy mid-baffle bulge ring so
	# silhouettes read unmistakably as quilted down from 2m to 30m!
	var n_baffles := 6
	var top_y := 1.46
	var profile: Array = []  # [y, rx, rz, cz, is_seam, is_collar, snow_catch]
	# Closed inner bottom rim so looking up never reveals hollow inside
	profile.append([hem_y + 0.01, 0.155, 0.115, 0.002, true, false, 0.0])
	profile.append([hem_y, 0.192, 0.148, 0.004, true, false, 0.0])
	for b in n_baffles:
		var t0 := float(b) / float(n_baffles)
		var t1 := float(b + 1) / float(n_baffles)
		var tm := 0.5 * (t0 + t1)
		var ym := lerpf(hem_y, top_y, tm)
		var y1 := lerpf(hem_y, top_y, t1)
		for step in [[ym, tm, false], [y1, t1, true]]:
			var y: float = step[0]
			var t: float = step[1]
			var is_seam: bool = step[2]
			var base_rx := lerpf(0.200, 0.228, _smoothstep(0.15, 0.85, t))
			var base_rz := lerpf(0.152, 0.168, sin(t * PI))
			if female:
				# Gentle tailored waist contour and fuller hip hem
				var waist_dip := exp(-pow((t - 0.42) / 0.22, 2.0))
				base_rx = lerpf(0.212, 0.208, t) - 0.016 * waist_dip
				base_rz -= 0.008 * waist_dip
			var puff := 0.0 if is_seam else 0.015 * fullness
			var cz := lerpf(0.004, -0.022, _smoothstep(0.4, 1.0, t))
			var snow := _smoothstep(0.68, 0.96, t)
			profile.append([y, (base_rx + puff) * fullness, (base_rz + puff) * fullness, cz, is_seam, false, snow])
	# Shoulder top sloping into standing insulated collar
	profile.append([1.505, 0.180 * fullness, 0.130 * fullness, -0.024, true, false, 1.0])
	profile.append([1.520, 0.095, 0.092, -0.010, true, true, 0.85])
	profile.append([1.555, 0.094, 0.095, -0.008, false, true, 0.55])
	profile.append([1.572, 0.084, 0.086, -0.008, true, true, 0.45])
	profile.append([1.555, 0.068, 0.070, -0.008, true, true, 0.0])  # tucked collar inner rim

	var rings: Array = []
	var centers := PackedVector3Array()
	for pi in profile.size():
		var row: Array = profile[pi]
		var y: float = row[0]
		var rx: float = row[1]
		var rz: float = row[2]
		var cz: float = row[3]
		var is_seam: bool = row[4]
		var is_collar: bool = row[5]
		var snow: float = row[6]
		centers.append(Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		for s in segs + 1:
			var tu := float(s) / float(segs)
			var ang := tu * TAU
			var ca := cos(ang)
			var sa := sin(ang)
			# Flatten chest/back slightly into a realistic torso oval (not a cylinder)
			var sq_x := signf(ca) * pow(absf(ca), 0.86)
			var sq_z := signf(sa) * pow(absf(sa), 0.92)
			var px := sq_x * rx
			var pz := cz + sq_z * rz
			# Front vertical zipper channel at +Z (ang ≈ PI/2, sa > 0.92)
			var front_zip := _smoothstep(0.93, 0.995, sa)
			if not is_collar and pi > 0 and pi < profile.size() - 4:
				pz -= 0.006 * front_zip
			var lp := Vector3(px, y, pz)
			var ao := 0.82 if is_seam else 1.0
			if pi == 0 or pi == profile.size() - 1:
				ao = 0.55
			if front_zip > 0.5:
				ao *= 0.84
			var reg := REG_COAT
			if is_collar and pi == profile.size() - 1:
				reg = REG_INNER
			var detail := 0.95 if front_zip > 0.65 else (0.5 if is_seam else 0.0)
			var bw := _weight_torso(lp, false, bike_hem_lift)
			ring.append(mb.add_vertex(lp, Vector3(ca, 0.0, sa), Vector2(tu * 1.15, y), Vector2(y, snow), _pack(reg, FAB_PUFFER, ao, detail), bw[0], bw[1]))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)


## Puffer sleeves with 5 sculpted circumferential down baffles + snug ribbed cuffs.
static func _add_puffer_sleeves(mb: WinterMeshBuilder, segs: int, fullness: float) -> void:
	# X stations from inside torso shoulder (0.12) out to wrist (0.735)
	var xs := [0.12, 0.18, 0.24, 0.30, 0.36, 0.42, 0.47, 0.53, 0.59, 0.65, 0.70, 0.725, 0.745]
	var rs := [0.068, 0.088, 0.080, 0.088, 0.077, 0.084, 0.074, 0.082, 0.071, 0.077, 0.062, 0.052, 0.048]
	var seam := [true, false, true, false, true, false, true, false, true, false, true, true, true]
	for side in [-1.0, 1.0]:
		var rings: Array = []
		var centers := PackedVector3Array()
		for ri in xs.size():
			var ax: float = xs[ri]
			var x := side * ax
			var r: float = rs[ri] * fullness
			var is_cuff := ri >= xs.size() - 2
			var cy := lerpf(1.448, 1.430, clampf((ax - 0.18) / 0.55, 0.0, 1.0))
			var cz := lerpf(-0.056, -0.064, clampf((ax - 0.18) / 0.55, 0.0, 1.0))
			centers.append(Vector3(x, cy, cz))
			var ring := PackedInt32Array()
			var snow_shoulder := 1.0 - _smoothstep(0.24, 0.44, ax)
			for s in segs + 1:
				var tu := float(s) / float(segs)
				var ang := tu * TAU
				var dy := sin(ang) * r
				var dz := cos(ang) * r
				var lp := Vector3(x, cy + dy, cz + dz)
				var ao := 0.84 if seam[ri] else 1.0
				if dy < -0.3 * r:
					ao *= 0.88  # underarm shadow
				var snow := snow_shoulder * clampf(sin(ang), 0.0, 1.0)
				var reg := REG_TRIM if is_cuff else REG_COAT
				var fab := FAB_KNIT if is_cuff else FAB_PUFFER
				var bw := _weight_arm(lp, side)
				ring.append(mb.add_vertex(lp, Vector3(0.0, sin(ang), cos(ang)), Vector2(tu * 0.45, ax), Vector2(cy + dy, snow), _pack(reg, fab, ao, 0.45 if seam[ri] else 0.0), bw[0], bw[1]))
			rings.append(ring)
		mb.stitch_rings(rings, false, Vector3.ZERO, centers)


## Smooth tailored winter coat sleeves (for parka, wool overcoat, hoodie-jacket, hi-vis).
static func _add_tailored_sleeves(mb: WinterMeshBuilder, segs: int, fabric: int, base_r: float, hi_vis_bands: bool) -> void:
	var xs := [0.12, 0.19, 0.28, 0.38, 0.47, 0.56, 0.65, 0.71, 0.74]
	var r_mul := [0.88, 1.10, 1.02, 0.96, 0.92, 0.89, 0.84, 0.72, 0.66]
	for side in [-1.0, 1.0]:
		var rings: Array = []
		var centers := PackedVector3Array()
		for ri in xs.size():
			var ax: float = xs[ri]
			var x := side * ax
			var r: float = base_r * r_mul[ri]
			var cy := lerpf(1.448, 1.430, clampf((ax - 0.18) / 0.55, 0.0, 1.0))
			var cz := lerpf(-0.056, -0.064, clampf((ax - 0.18) / 0.55, 0.0, 1.0))
			centers.append(Vector3(x, cy, cz))
			var ring := PackedInt32Array()
			var snow_shoulder := 1.0 - _smoothstep(0.24, 0.46, ax)
			var is_band := hi_vis_bands and (ri == 5 or ri == 6)
			var is_cuff := ri == xs.size() - 1
			for s in segs + 1:
				var tu := float(s) / float(segs)
				var ang := tu * TAU
				var dy := sin(ang) * r
				var dz := cos(ang) * r
				var lp := Vector3(x, cy + dy, cz + dz)
				var ao := 0.85 if is_cuff else (0.90 if dy < -0.3 * r else 1.0)
				var snow := snow_shoulder * clampf(sin(ang), 0.0, 1.0)
				var reg := REG_TRIM if (is_band or is_cuff) else REG_COAT
				var fab := FAB_LEATHER if is_band else (FAB_KNIT if is_cuff else fabric)
				var det := 1.0 if is_band else 0.0
				var bw := _weight_arm(lp, side)
				ring.append(mb.add_vertex(lp, Vector3(0.0, sin(ang), cos(ang)), Vector2(tu * 0.42, ax), Vector2(cy + dy, snow), _pack(reg, fab, ao, det), bw[0], bw[1]))
			rings.append(ring)
		mb.stitch_rings(rings, false, Vector3.ZERO, centers)


## Clean winter gloves or mittens replacing the mannequin's 8,000-tri bare fingers.
static func _add_gloves(mb: WinterMeshBuilder, mitten: bool) -> void:
	for side in [-1.0, 1.0]:
		var skin_arm := func(lp: Vector3) -> Array:
			return _weight_arm(lp, side)
		var skin_thumb := func(lp: Vector3) -> Array:
			return _weight_thumb(lp, side)
		var fab := FAB_KNIT if mitten else FAB_LEATHER
		# Palm + wrist cuff + softly curved finger block
		var xs := [0.715, 0.755, 0.815, 0.875, 0.925, 0.950]
		var ry := [0.036, 0.030, 0.028, 0.025, 0.020, 0.011]
		var rz := [0.042, 0.045, 0.048, 0.044, 0.034, 0.018]
		if mitten:
			ry = [0.040, 0.034, 0.033, 0.031, 0.025, 0.014]
			rz = [0.045, 0.050, 0.054, 0.050, 0.039, 0.022]
		var rings: Array = []
		var centers := PackedVector3Array()
		var segs := 8
		for ri in xs.size():
			var ax: float = xs[ri]
			var x := side * ax
			var cy := 1.432 - 0.008 * clampf((ax - 0.82) / 0.13, 0.0, 1.0)
			var cz := -0.062 + 0.004 * clampf((ax - 0.76) / 0.16, 0.0, 1.0)
			centers.append(Vector3(x, cy, cz))
			var ring := PackedInt32Array()
			for s in segs + 1:
				var tu := float(s) / float(segs)
				var ang := tu * TAU
				var lp := Vector3(x, cy + sin(ang) * ry[ri], cz + cos(ang) * rz[ri])
				var ao := 0.82 if ri == 0 else 0.96
				var bw := _weight_arm(lp, side)
				ring.append(mb.add_vertex(lp, Vector3(0.0, sin(ang), cos(ang)), Vector2(tu * 0.25, ax), Vector2(cy, 0.0), _pack(REG_GLOVE, fab, ao, 0.0), bw[0], bw[1]))
			rings.append(ring)
		mb.stitch_rings(rings, false, Vector3.ZERO, centers)
		var tip_p := Vector3(side * 0.958, 1.424, -0.058)
		var bw_tip := _weight_arm(tip_p, side)
		mb.cap_ring(rings[rings.size() - 1], tip_p, Vector3(side, 0.0, 0.0), Vector2(0.5, 0.96), Vector2(1.424, 0.0), _pack(REG_GLOVE, fab, 0.95, 0.0), bw_tip[0], bw_tip[1])

		# Articulated thumb
		var thumb_c := Vector3(side * 0.815, 1.398, -0.004)
		mb.add_ellipsoid(
			thumb_c, Vector3(0.044, 0.017, 0.019), 7, 5,
			func(_lp: Vector3, _u: Vector3) -> Color: return _pack(REG_GLOVE, fab, 0.94, 0.0),
			func(lp: Vector3, _u: Vector3) -> Vector2: return Vector2(lp.y, 0.0),
			skin_thumb
		)


## Knee-length winter parka with A-line walking skirt weighted to hips + thighs,
## front storm placket, patch pockets, and fur-trimmed hood (down on back OR up
## framing the head).
static func _add_parka_torso(mb: WinterMeshBuilder, segs: int, hood_up: bool) -> void:
	# Profile from hem (0.56) up to shoulder/collar (1.53).
	var ys := [0.57, 0.56, 0.66, 0.78, 0.90, 1.02, 1.15, 1.28, 1.40, 1.47, 1.515, 1.555, 1.540]
	var rxs := [0.210, 0.242, 0.232, 0.220, 0.210, 0.204, 0.206, 0.214, 0.222, 0.214, 0.145, 0.098, 0.072]
	var rzs := [0.165, 0.194, 0.184, 0.172, 0.160, 0.154, 0.156, 0.162, 0.164, 0.154, 0.118, 0.098, 0.074]
	var czs := [-0.004, -0.004, -0.004, -0.004, -0.004, 0.002, 0.006, 0.002, -0.010, -0.022, -0.018, -0.010, -0.010]

	var rings: Array = []
	var centers := PackedVector3Array()
	for ri in ys.size():
		var y: float = ys[ri]
		var rx: float = rxs[ri]
		var rz: float = rzs[ri]
		var cz: float = czs[ri]
		centers.append(Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		var snow := _smoothstep(1.36, 1.50, y) if ri < ys.size() - 2 else 0.0
		for s in segs + 1:
			var tu := float(s) / float(segs)
			var ang := tu * TAU
			var ca := cos(ang)
			var sa := sin(ang)
			var px := signf(ca) * pow(absf(ca), 0.88) * rx
			var pz := cz + signf(sa) * pow(absf(sa), 0.90) * rz
			# Front center storm placket flap ridge
			var placket := _smoothstep(0.92, 0.99, sa)
			if ri >= 1 and ri <= 10:
				pz += 0.008 * placket
			var lp := Vector3(px, y, pz)
			var ao := 0.58 if (ri == 0 or ri == ys.size() - 1) else (0.86 if ri == 1 else 1.0)
			if y < 0.72 and sa < -0.6:
				ao *= 0.92
			var det := 0.85 if placket > 0.6 else 0.0
			var reg := REG_INNER if ri == ys.size() - 1 else REG_COAT
			var bw := _weight_torso(lp, true, false)
			ring.append(mb.add_vertex(lp, Vector3(ca, 0.0, sa), Vector2(tu * 1.25, y), Vector2(y, snow), _pack(reg, FAB_PARKA, ao, det), bw[0], bw[1]))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)

	# Two subtle angled front patch pockets (at upper hips)
	for side in [-1.0, 1.0]:
		var pc := Vector3(side * 0.115, 0.89, 0.148)
		var rot := Basis(Vector3.UP, side * 0.42)
		mb.add_superbox(
			pc, Vector3(0.058, 0.068, 0.016), 0.45, 8, 5,
			func(_lp: Vector3, _u: Vector3) -> Color: return _pack(REG_COAT, FAB_PARKA, 0.90, 0.35),
			func(lp: Vector3, _u: Vector3) -> Vector2: return Vector2(lp.y, 0.0),
			func(lp: Vector3) -> Array: return _weight_torso(lp, true, false),
			Transform3D.IDENTITY, rot
		)

	if hood_up:
		_add_parka_hood_up(mb)
	else:
		_add_parka_hood_down(mb)


## Folded fur-trimmed parka hood resting naturally across upper back / collar.
static func _add_parka_hood_down(mb: WinterMeshBuilder) -> void:
	var skin_fn := func(lp: Vector3) -> Array:
		return _weight_torso(lp, false, false)
	# Hood pouch resting behind shoulders/neck
	mb.add_ellipsoid(
		Vector3(0.0, 1.465, -0.155), Vector3(0.145, 0.088, 0.082), 10, 7,
		func(_lp: Vector3, u: Vector3) -> Color:
			var ao := 0.82 if u.y < -0.3 else 0.98
			return _pack(REG_COAT, FAB_PARKA, ao, 0.0),
		func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y + 0.3, 0.0, 1.0)),
		skin_fn
	)
	# Fluffy faux-fur trim horseshoe arching around the folded hood rim
	var fur_pts := PackedVector3Array()
	var ra := PackedFloat32Array()
	var rb := PackedFloat32Array()
	var steps := 11
	for i in steps:
		var t := float(i) / float(steps - 1)
		var ang := lerpf(-0.15, PI + 0.15, t)
		var px := cos(ang) * 0.148
		var pz := -0.055 - sin(ang) * 0.155
		var py := 1.515 - sin(ang) * 0.052
		fur_pts.append(Vector3(px, py, pz))
		var r := 0.030 + 0.008 * sin(t * PI)
		ra.append(r)
		rb.append(r * 0.92)
	mb.add_tube(
		fur_pts, ra, rb, 8, false,
		func(_lp: Vector3, u: Vector3, _i: int) -> Color:
			var ao := 0.84 + 0.16 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0)
			return _pack(REG_TRIM, FAB_FUR, ao, 0.0),
		func(lp: Vector3, u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, clampf(u.y + 0.4, 0.0, 1.0)),
		skin_fn
	)


## Parka hood pulled UP over the head with thick fluffy faux-fur face trim.
static func _add_parka_hood_up(mb: WinterMeshBuilder) -> void:
	var skin_fn := func(lp: Vector3) -> Array:
		return _weight_hood_up(lp)
	# Rounded dome enclosing back/sides/top of head, open in front (+Z) for the face.
	var segs_u := 12
	var segs_v := 9
	var rings: Array = []
	var centers := PackedVector3Array()
	for iv in segs_v + 1:
		var tv := float(iv) / float(segs_v)
		# Sweep from collar base (y=1.49) up around crown (y=1.875)
		var y := lerpf(1.49, 1.875, tv)
		var arch := sin(tv * PI * 0.92 + 0.12)
		var rx := lerpf(0.148, 0.125, tv) * (0.72 + 0.34 * arch)
		var rz_back := lerpf(0.145, 0.135, tv) * (0.75 + 0.30 * arch)
		var cz := lerpf(-0.025, -0.012, tv)
		centers.append(Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		# Angle sweeps around the back/sides from right cheek (+0.32 rad) over back (-Z) to left cheek (PI - 0.32 rad)
		# Wait: cos(a) = X, sin(a) = Z -> front is +PI/2, back is -PI/2!
		# So sweep from front-right (PI/2 - open) around -Z back to front-left (PI/2 + open)!
		var open_half := lerpf(0.58, 0.12, _smoothstep(0.65, 1.0, tv))
		var a_start := PI * 0.5 + open_half
		var a_end := PI * 2.5 - open_half
		for iu in segs_u + 1:
			var tu := float(iu) / float(segs_u)
			var ang := lerpf(a_start, a_end, tu)
			var ca := cos(ang)
			var sa := sin(ang)
			var r_scale := 1.0 - 0.42 * _smoothstep(0.84, 1.0, tv)
			var px := ca * rx * r_scale
			var pz := cz + sa * rz_back * r_scale
			if sa > 0.0:
				# Front rim projects nicely forward to frame the face
				pz = cz + sa * lerpf(0.118, 0.105, tv)
			var lp := Vector3(px, y, pz)
			var snow := _smoothstep(0.58, 0.95, tv)
			var ao := 0.85 if (iu == 0 or iu == segs_u or iv == 0) else 1.0
			var bw := _weight_hood_up(lp)
			ring.append(mb.add_vertex(lp, Vector3(ca, tv * 0.5, sa).normalized(), Vector2(tu * 0.8, tv * 0.5), Vector2(y, snow), _pack(REG_COAT, FAB_PARKA, ao, 0.0), bw[0], bw[1]))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)
	# Cap crown top cleanly
	var top_c := Vector3(0.0, 1.882, -0.015)
	var bw_top := _weight_hood_up(top_c)
	mb.cap_ring(rings[rings.size() - 1], top_c, Vector3.UP, Vector2(0.5, 0.5), Vector2(1.882, 1.0), _pack(REG_COAT, FAB_PARKA, 1.0, 0.0), bw_top[0], bw_top[1])

	# Thick faux-fur trim arch framing the face opening
	var fur_pts := PackedVector3Array()
	var ra := PackedFloat32Array()
	var rb := PackedFloat32Array()
	var steps := 13
	for i in steps:
		var t := float(i) / float(steps - 1)
		var ang := lerpf(-0.18, PI + 0.18, t)  # arch from right chin over forehead to left chin
		var px := cos(ang) * 0.118
		var py := 1.665 + sin(ang) * 0.185
		var pz := 0.088 + sin(ang) * 0.025
		fur_pts.append(Vector3(px, py, pz))
		var r := 0.030 + 0.008 * sin(t * PI)
		ra.append(r)
		rb.append(r * 0.90)
	mb.add_tube(
		fur_pts, ra, rb, 8, false,
		func(_lp: Vector3, u: Vector3, _i: int) -> Color:
			var ao := 0.85 + 0.15 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0)
			return _pack(REG_TRIM, FAB_FUR, ao, 0.0),
		func(lp: Vector3, u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, _smoothstep(1.74, 1.86, lp.y) * clampf(u.y + 0.4, 0.0, 1.0)),
		skin_fn, Transform3D.IDENTITY, Vector3.FORWARD
	)


## Tailored NYC wool overcoat: structured shoulders, knee-length straight or
## A-line skirt weighted to hips + thighs, sculpted 3D notched lapels framing an
## open V-front inner knit sweater/turtleneck!
static func _add_overcoat_torso(mb: WinterMeshBuilder, segs: int, female: bool) -> void:
	var hem_y := 0.50 if female else 0.53
	var ys := [hem_y + 0.01, hem_y, 0.64, 0.78, 0.92, 1.05, 1.18, 1.32, 1.44, 1.495, 1.535]
	var rxs := [0.195, 0.232, 0.222, 0.208, 0.198, 0.186, 0.194, 0.206, 0.214, 0.188, 0.088]
	var rzs := [0.155, 0.186, 0.174, 0.162, 0.152, 0.144, 0.150, 0.156, 0.150, 0.125, 0.082]
	if female:
		rxs = [0.210, 0.252, 0.234, 0.214, 0.198, 0.172, 0.182, 0.192, 0.196, 0.170, 0.084]
		rzs = [0.165, 0.196, 0.182, 0.165, 0.152, 0.136, 0.144, 0.148, 0.142, 0.118, 0.080]
	var czs := [-0.004, -0.004, -0.004, -0.004, -0.004, 0.004, 0.008, 0.002, -0.014, -0.022, -0.012]

	var rings: Array = []
	var centers := PackedVector3Array()
	for ri in ys.size():
		var y: float = ys[ri]
		var rx: float = rxs[ri]
		var rz: float = rzs[ri]
		var cz: float = czs[ri]
		centers.append(Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		var snow := _smoothstep(1.38, 1.49, y) if ri < ys.size() - 1 else 0.0
		for s in segs + 1:
			var tu := float(s) / float(segs)
			var ang := tu * TAU
			var ca := cos(ang)
			var sa := sin(ang)
			var px := signf(ca) * pow(absf(ca), 0.85) * rx
			var pz := cz + signf(sa) * pow(absf(sa), 0.90) * rz
			# Open V-front on upper chest (y > 1.18, front facing) reveals inner sweater!
			var v_half := lerpf(0.015, 0.078, clampf((y - 1.18) / 0.30, 0.0, 1.0))
			var in_v := (y >= 1.18 and sa > 0.45 and absf(px) < v_half)
			if in_v:
				pz -= 0.012  # recessed inner sweater beneath the coat front
			var lp := Vector3(px, y, pz)
			var reg := REG_INNER if (in_v or ri == ys.size() - 1) else REG_COAT
			var fab := FAB_KNIT if reg == REG_INNER else FAB_WOOL
			var ao := 0.58 if ri == 0 else (0.85 if in_v else 1.0)
			if ri == 1:
				ao *= 0.86
			# Front center overlap seam below the V opening (y < 1.20)
			var front_seam := _smoothstep(0.93, 0.995, sa)
			var det := 0.9 if (not in_v and y > hem_y + 0.05 and y < 1.22 and front_seam > 0.65) else 0.0
			var bw := _weight_torso(lp, true, false)
			ring.append(mb.add_vertex(lp, Vector3(ca, 0.0, sa), Vector2(tu * 1.2, y), Vector2(y, snow), _pack(reg, fab, ao, det), bw[0], bw[1]))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)

	# High knit turtleneck / inner collar visible inside the V-opening
	var tn_ys := [1.47, 1.52, 1.56]
	var tn_rs := [0.072, 0.068, 0.064]
	var tn_rings: Array = []
	var tn_c := PackedVector3Array()
	for ri in tn_ys.size():
		var y: float = tn_ys[ri]
		tn_c.append(Vector3(0.0, y, -0.008))
		var ring := PackedInt32Array()
		for s in 11:
			var tu := float(s) / 10.0
			var ang := tu * TAU
			var lp := Vector3(cos(ang) * tn_rs[ri], y, -0.008 + sin(ang) * tn_rs[ri])
			var bw := _weight_head(lp)
			ring.append(mb.add_vertex(lp, Vector3(cos(ang), 0.0, sin(ang)), Vector2(tu * 0.4, y), Vector2(y, 0.0), _pack(REG_INNER, FAB_KNIT, 0.90, 0.0), bw[0], bw[1]))
		tn_rings.append(ring)
	mb.stitch_rings(tn_rings, false, Vector3.ZERO, tn_c)

	# 3D sculpted notched wool lapels folded outward along both sides of the V-front
	# plus upturned wool coat collar around back of neck
	var skin_t := func(lp: Vector3) -> Array:
		return _weight_torso(lp, false, false)
	for side in [-1.0, 1.0]:
		var pts := PackedVector3Array([
			Vector3(side * 0.022, 1.185, 0.155),
			Vector3(side * 0.058, 1.295, 0.154),
			Vector3(side * 0.088, 1.405, 0.130),
			Vector3(side * 0.090, 1.488, 0.056),
			Vector3(side * 0.078, 1.522, -0.025),
		])
		var ra := PackedFloat32Array([0.022, 0.036, 0.042, 0.030, 0.022])
		var rb := PackedFloat32Array([0.011, 0.013, 0.014, 0.015, 0.016])
		mb.add_tube(
			pts, ra, rb, 7, false,
			func(_lp: Vector3, u: Vector3, _i: int) -> Color:
				var ao := 0.88 + 0.12 * clampf(u.z * 0.5 + 0.5, 0.0, 1.0)
				return _pack(REG_COAT, FAB_WOOL, ao, 0.4),
			func(lp: Vector3, _u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, _smoothstep(1.42, 1.52, lp.y)),
			skin_t, Transform3D.IDENTITY, Vector3.FORWARD
		)
	# Back collar connecting left and right lapels
	var col_pts := PackedVector3Array()
	var col_ra := PackedFloat32Array()
	var col_rb := PackedFloat32Array()
	for i in 7:
		var t := float(i) / 6.0
		var ang := lerpf(0.25, PI - 0.25, t)
		col_pts.append(Vector3(cos(ang) * 0.092, 1.528, -0.015 - sin(ang) * 0.088))
		col_ra.append(0.022)
		col_rb.append(0.028)
	mb.add_tube(
		col_pts, col_ra, col_rb, 7, false,
		func(_lp: Vector3, _u: Vector3, _i: int) -> Color: return _pack(REG_COAT, FAB_WOOL, 0.94, 0.0),
		func(lp: Vector3, _u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, 0.85),
		skin_t
	)


## Layered urban winter look: hip-length bomber/denim/chore jacket worn slightly
## open over a hoodie whose lower hem peeks out at the hips and whose hood rests
## outside the jacket collar in back!
static func _add_hoodie_jacket_torso(mb: WinterMeshBuilder, segs: int) -> void:
	# Inner hoodie hem peeking out (y = 0.80..0.90) + jacket shell (y = 0.88..1.50)
	var ys := [0.81, 0.80, 0.88, 0.89, 0.98, 1.12, 1.26, 1.39, 1.47, 1.515, 1.50]
	var rxs := [0.160, 0.188, 0.190, 0.205, 0.202, 0.204, 0.212, 0.220, 0.210, 0.130, 0.075]
	var rzs := [0.120, 0.145, 0.146, 0.158, 0.155, 0.156, 0.162, 0.162, 0.148, 0.105, 0.072]
	var czs := [0.002, 0.002, 0.002, 0.002, 0.004, 0.008, 0.004, -0.008, -0.020, -0.016, -0.010]

	var rings: Array = []
	var centers := PackedVector3Array()
	for ri in ys.size():
		var y: float = ys[ri]
		var rx: float = rxs[ri]
		var rz: float = rzs[ri]
		var cz: float = czs[ri]
		centers.append(Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		var is_hoodie_hem := ri <= 2
		var snow := _smoothstep(1.36, 1.49, y) if ri < ys.size() - 1 else 0.0
		for s in segs + 1:
			var tu := float(s) / float(segs)
			var ang := tu * TAU
			var ca := cos(ang)
			var sa := sin(ang)
			var px := signf(ca) * pow(absf(ca), 0.86) * rx
			var pz := cz + signf(sa) * pow(absf(sa), 0.90) * rz
			# Open center strip on jacket front reveals the contrasting hoodie underneath!
			var open_front := (not is_hoodie_hem and ri < ys.size() - 1 and sa > 0.65 and absf(px) < 0.068)
			if open_front:
				pz -= 0.011
			var lp := Vector3(px, y, pz)
			var reg := REG_INNER if (is_hoodie_hem or open_front or ri == ys.size() - 1) else REG_COAT
			var fab := FAB_KNIT if reg == REG_INNER else FAB_PARKA
			var ao := 0.60 if ri == 0 else (0.84 if (open_front or ri == 2) else 1.0)
			var det := 0.8 if (not open_front and not is_hoodie_hem and sa > 0.55 and absf(px) < 0.088) else 0.0
			var bw := _weight_torso(lp, false, true)
			ring.append(mb.add_vertex(lp, Vector3(ca, 0.0, sa), Vector2(tu * 1.15, y), Vector2(y, snow), _pack(reg, fab, ao, det), bw[0], bw[1]))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)

	# Hoodie hood resting casually outside the jacket collar at back of neck/shoulders
	var skin_t := func(lp: Vector3) -> Array:
		return _weight_torso(lp, false, false)
	mb.add_ellipsoid(
		Vector3(0.0, 1.468, -0.148), Vector3(0.135, 0.078, 0.075), 10, 6,
		func(_lp: Vector3, u: Vector3) -> Color:
			return _pack(REG_INNER, FAB_KNIT, 0.84 + 0.14 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), 0.0),
		func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y + 0.3, 0.0, 1.0)),
		skin_t
	)
	# Hoodie collar wrap around sides of neck
	var h_pts := PackedVector3Array()
	var h_ra := PackedFloat32Array()
	var h_rb := PackedFloat32Array()
	for i in 9:
		var t := float(i) / 8.0
		var ang := lerpf(-0.1, PI + 0.1, t)
		h_pts.append(Vector3(cos(ang) * 0.095, 1.520 - sin(ang) * 0.025, 0.025 - sin(ang) * 0.125))
		h_ra.append(0.024)
		h_rb.append(0.026)
	mb.add_tube(
		h_pts, h_ra, h_rb, 7, false,
		func(_lp: Vector3, _u: Vector3, _i: int) -> Color: return _pack(REG_INNER, FAB_KNIT, 0.92, 0.0),
		func(lp: Vector3, _u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, 0.5),
		skin_t
	)


## Hi-vis utility / work crew & delivery rider insulated winter jacket with crisp
## retro-reflective horizontal waist/chest stripes.
static func _add_hivis_torso(mb: WinterMeshBuilder, segs: int) -> void:
	var ys := [0.82, 0.81, 0.90, 0.96, 1.03, 1.15, 1.23, 1.30, 1.41, 1.48, 1.52, 1.56, 1.545]
	var rxs := [0.165, 0.204, 0.208, 0.210, 0.210, 0.212, 0.216, 0.220, 0.224, 0.215, 0.130, 0.094, 0.072]
	var rzs := [0.125, 0.158, 0.160, 0.161, 0.160, 0.162, 0.165, 0.166, 0.164, 0.152, 0.105, 0.092, 0.072]
	var czs := [0.002, 0.002, 0.002, 0.004, 0.006, 0.008, 0.006, 0.002, -0.010, -0.022, -0.014, -0.010, -0.010]

	var rings: Array = []
	var centers := PackedVector3Array()
	for ri in ys.size():
		var y: float = ys[ri]
		var rx: float = rxs[ri]
		var rz: float = rzs[ri]
		var cz: float = czs[ri]
		centers.append(Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		var is_stripe := (ri == 3 or ri == 6)
		var snow := _smoothstep(1.38, 1.50, y) if ri < ys.size() - 2 else 0.0
		for s in segs + 1:
			var tu := float(s) / float(segs)
			var ang := tu * TAU
			var ca := cos(ang)
			var sa := sin(ang)
			var px := signf(ca) * pow(absf(ca), 0.85) * rx
			var pz := cz + signf(sa) * pow(absf(sa), 0.90) * rz
			var lp := Vector3(px, y, pz)
			var reg := REG_TRIM if is_stripe else (REG_INNER if ri >= ys.size() - 2 else REG_COAT)
			var fab := FAB_LEATHER if is_stripe else FAB_PARKA
			var ao := 0.58 if (ri == 0 or ri == ys.size() - 1) else 0.98
			var det := 1.0 if is_stripe else (0.85 if _smoothstep(0.94, 0.995, sa) > 0.6 else 0.0)
			var bw := _weight_torso(lp, false, true)
			ring.append(mb.add_vertex(lp, Vector3(ca, 0.0, sa), Vector2(tu * 1.2, y), Vector2(y, snow), _pack(reg, fab, ao, det), bw[0], bw[1]))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)


# ---------------------------------------------------------------------------
# Headpieces (beanies, hair shapes, earmuffs)
# ---------------------------------------------------------------------------

static func _build_headpiece(style: HeadStyle) -> ArrayMesh:
	var skinned := is_head_skinned(style)
	var mb := WinterMeshBuilder.new(skinned)
	var xform := Transform3D.IDENTITY if skinned else _inv("DEF-head")

	match style:
		HeadStyle.BEANIE:
			_add_beanie(mb, false, xform)
		HeadStyle.BEANIE_POM:
			_add_beanie(mb, true, xform)
		HeadStyle.HAIR_SHORT:
			_add_hair_short(mb, xform)
		HeadStyle.HAIR_BOB:
			_add_hair_bob(mb, xform)
		HeadStyle.HAIR_LONG:
			_add_hair_long(mb)
		HeadStyle.HAIR_BUN:
			_add_hair_bun(mb, xform)
		HeadStyle.EARMUFFS_SHORT:
			_add_hair_short(mb, xform)
			_add_earmuffs(mb, xform)
		HeadStyle.EARMUFFS_BOB:
			_add_hair_bob(mb, xform)
			_add_earmuffs(mb, xform)
		HeadStyle.EARMUFFS_BUN:
			_add_hair_bun(mb, xform)
			_add_earmuffs(mb, xform)

	mb.recompute_smooth_normals()
	return mb.commit()


## Ribbed knit beanie with thick folded cuff, cozy dome, optional fluffy pom-pom,
## and natural hair peeking neatly at the nape and temples.
static func _add_beanie(mb: WinterMeshBuilder, with_pom: bool, xform: Transform3D) -> void:
	# Hair peek at nape/sides under beanie cuff
	mb.add_ellipsoid(
		Vector3(0.0, 1.718, -0.028), Vector3(0.089, 0.072, 0.095), 12, 6,
		func(_lp: Vector3, _u: Vector3) -> Color: return _pack(REG_HAIR, FAB_LEATHER, 0.80, 0.0),
		func(lp: Vector3, _u: Vector3) -> Vector2: return Vector2(lp.y, 0.0),
		Callable(), Callable(), xform, 0.35, PI * 0.78
	)

	# Folded knit cuff ring (tilted slightly back so forehead stays clean and nape is covered!)
	var segs := 16
	var cuff_ys := [1.738, 1.758, 1.784, 1.792]
	var cuff_rx := [0.091, 0.100, 0.100, 0.092]
	var cuff_rz := [0.110, 0.120, 0.119, 0.110]
	var rings: Array = []
	var centers := PackedVector3Array()
	for ri in cuff_ys.size():
		var base_y: float = cuff_ys[ri]
		var rx: float = cuff_rx[ri]
		var rz: float = cuff_rz[ri]
		centers.append(xform * Vector3(0.0, base_y, -0.008))
		var ring := PackedInt32Array()
		for s in segs + 1:
			var tu := float(s) / float(segs)
			var ang := tu * TAU
			var ca := cos(ang)
			var sa := sin(ang)
			# Tilt cuff slightly lower in back (-Z) and higher on forehead (+Z)
			var tilt := sa * 0.022
			var lp := Vector3(ca * rx, base_y + tilt, -0.008 + sa * rz)
			var ao := 0.80 if (ri == 0 or ri == 3) else 0.98
			var snow := 0.35 if ri >= 2 else 0.0
			ring.append(mb.add_vertex(xform * lp, (xform.basis * Vector3(ca, 0.0, sa)).normalized(), Vector2(tu * 0.65, float(ri) * 0.03), Vector2(lp.y, snow), _pack(REG_HAT, FAB_KNIT, ao, 0.5)))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)

	# Domed knit crown rising smoothly above cuff
	var dome_deform := func(u: Vector3, p: Vector3) -> Vector3:
		var q := p
		# Subtle knit slouch toward back
		q.z -= 0.012 * clampf(u.y, 0.0, 1.0)
		return q
	mb.add_ellipsoid(
		Vector3(0.0, 1.775, -0.012), Vector3(0.094, 0.092, 0.110), 16, 8,
		func(_lp: Vector3, u: Vector3) -> Color:
			var ao := 0.88 + 0.12 * clampf(u.y, 0.0, 1.0)
			return _pack(REG_HAT, FAB_KNIT, ao, 0.4),
		func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 1.15, 0.0, 1.0)),
		Callable(), dome_deform, xform, 0.0, PI * 0.56
	)

	if with_pom:
		mb.add_ellipsoid(
			Vector3(0.0, 1.882, -0.026), Vector3(0.044, 0.042, 0.044), 10, 7,
			func(_lp: Vector3, u: Vector3) -> Color:
				return _pack(REG_ACCENT, FAB_FUR, 0.85 + 0.15 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), 0.0),
			func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y + 0.4, 0.0, 1.0)),
			Callable(), Callable(), xform
		)


static func _add_hair_short(mb: WinterMeshBuilder, xform: Transform3D) -> void:
	# Natural short hair cap covering top, sides (above ears), and tapered back nape.
	var deform := func(u: Vector3, p: Vector3) -> Vector3:
		var q := p
		# Sweep forehead hairline up cleanly while letting nape go lower in back
		if u.z > 0.25 and u.y < 0.32:
			q.y += 0.026 * clampf(u.z, 0.0, 1.0) * (1.0 - clampf(u.y / 0.32, 0.0, 1.0))
			q.z -= 0.014 * clampf(u.z, 0.0, 1.0)
		elif u.z < -0.1 and u.y < 0.0:
			q.y -= 0.032 * clampf(-u.z, 0.0, 1.0)
		return q
	mb.add_ellipsoid(
		Vector3(0.0, 1.724, -0.012), Vector3(0.092, 0.114, 0.112), 14, 8,
		func(_lp: Vector3, u: Vector3) -> Color:
			return _pack(REG_HAIR, FAB_LEATHER, 0.82 + 0.18 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), 0.2),
		func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 0.85, 0.0, 1.0)),
		Callable(), deform, xform, 0.0, PI * 0.68
	)


static func _add_hair_bob(mb: WinterMeshBuilder, xform: Transform3D) -> void:
	# Top crown cap
	_add_hair_short(mb, xform)
	# Chin-length bob curtain sweeping around back and both cheeks, open in front for the face
	var segs_u := 12
	var segs_v := 6
	var rings: Array = []
	var centers := PackedVector3Array()
	for iv in segs_v + 1:
		var tv := float(iv) / float(segs_v)
		var y := lerpf(1.78, 1.595, tv)
		# Gentle outward fullness at mid-bob, slight inward curve at chin
		var flare := 1.0 + 0.14 * sin(tv * PI) - 0.06 * tv
		var rx := 0.095 * flare
		var rz := 0.114 * flare
		var cz := -0.014 - 0.010 * tv
		centers.append(xform * Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		var open_half := lerpf(0.68, 0.82, tv)
		var a_start := PI * 0.5 + open_half
		var a_end := PI * 2.5 - open_half
		for iu in segs_u + 1:
			var tu := float(iu) / float(segs_u)
			var ang := lerpf(a_start, a_end, tu)
			var ca := cos(ang)
			var sa := sin(ang)
			var lp := Vector3(ca * rx, y, cz + sa * rz)
			var ao := lerpf(0.98, 0.80, tv)
			var snow := (1.0 - tv) * 0.55
			ring.append(mb.add_vertex(xform * lp, (xform.basis * Vector3(ca, 0.0, sa)).normalized(), Vector2(tu * 0.6, tv * 0.3), Vector2(y, snow), _pack(REG_HAIR, FAB_LEATHER, ao, 0.25)))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)


static func _add_hair_long(mb: WinterMeshBuilder) -> void:
	var b_head := _b("DEF-head")
	var b_neck := _b("DEF-neck")
	var b_s3 := _b("DEF-spine.003")
	var skin_hair := func(lp: Vector3) -> Array:
		if lp.y > 1.62:
			return WinterMeshBuilder.make_weights(b_head, 1.0)
		if lp.y > 1.50:
			var t := _smoothstep(1.62, 1.50, lp.y)
			return WinterMeshBuilder.make_weights(b_head, 1.0 - t * 0.5, b_neck, t * 0.5)
		var t2 := _smoothstep(1.50, 1.34, lp.y)
		return WinterMeshBuilder.make_weights(b_head, (1.0 - t2) * 0.35, b_neck, (1.0 - t2) * 0.25, b_s3, 0.40 + t2 * 0.60)

	# Crown
	mb.add_ellipsoid(
		Vector3(0.0, 1.728, -0.012), Vector3(0.094, 0.114, 0.114), 14, 7,
		func(_lp: Vector3, u: Vector3) -> Color: return _pack(REG_HAIR, FAB_LEATHER, 0.84 + 0.16 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), 0.2),
		func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 0.9, 0.0, 1.0)),
		skin_hair, Callable(), Transform3D.IDENTITY, 0.0, PI * 0.58
	)

	# Long flowing back/side hair drape clearing the coat collar cleanly
	var segs_u := 12
	var segs_v := 8
	var rings: Array = []
	var centers := PackedVector3Array()
	for iv in segs_v + 1:
		var tv := float(iv) / float(segs_v)
		var y := lerpf(1.78, 1.34, tv)
		# Sweep backward cleanly outside the collar and upper back
		var back_push := _smoothstep(0.25, 0.85, tv) * 0.075
		var rx := lerpf(0.098, 0.135, _smoothstep(0.2, 0.8, tv)) * (1.0 - 0.12 * _smoothstep(0.8, 1.0, tv))
		var rz := lerpf(0.112, 0.125, tv)
		var cz := -0.016 - back_push
		centers.append(Vector3(0.0, y, cz))
		var ring := PackedInt32Array()
		var open_half := lerpf(0.70, 1.25, _smoothstep(0.2, 0.8, tv))
		var a_start := PI * 0.5 + open_half
		var a_end := PI * 2.5 - open_half
		for iu in segs_u + 1:
			var tu := float(iu) / float(segs_u)
			var ang := lerpf(a_start, a_end, tu)
			var ca := cos(ang)
			var sa := sin(ang)
			var lp := Vector3(ca * rx, y, cz + sa * rz)
			var ao := lerpf(0.98, 0.78, tv)
			var snow := (1.0 - tv) * 0.5
			var bw := skin_hair.call(lp)
			ring.append(mb.add_vertex(lp, Vector3(ca, 0.0, sa), Vector2(tu * 0.7, tv * 0.5), Vector2(y, snow), _pack(REG_HAIR, FAB_LEATHER, ao, 0.25), bw[0], bw[1]))
		rings.append(ring)
	mb.stitch_rings(rings, false, Vector3.ZERO, centers)


static func _add_hair_bun(mb: WinterMeshBuilder, xform: Transform3D) -> void:
	_add_hair_short(mb, xform)
	# Plump rounded bun at back-upper skull
	mb.add_ellipsoid(
		Vector3(0.0, 1.785, -0.138), Vector3(0.056, 0.052, 0.050), 10, 7,
		func(_lp: Vector3, u: Vector3) -> Color: return _pack(REG_HAIR, FAB_LEATHER, 0.84 + 0.16 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), 0.25),
		func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 0.8, 0.0, 1.0)),
		Callable(), Callable(), xform
	)


static func _add_earmuffs(mb: WinterMeshBuilder, xform: Transform3D) -> void:
	# Arched band over crown
	var band := PackedVector3Array()
	var ra := PackedFloat32Array()
	var rb := PackedFloat32Array()
	for i in 11:
		var t := float(i) / 10.0
		var ang := lerpf(0.05, PI - 0.05, t)
		band.append(Vector3(cos(ang) * 0.104, 1.692 + sin(ang) * 0.162, -0.008))
		ra.append(0.009)
		rb.append(0.012)
	mb.add_tube(
		band, ra, rb, 6, false,
		func(_lp: Vector3, _u: Vector3, _i: int) -> Color: return _pack(REG_HAT, FAB_PARKA, 0.92, 0.0),
		func(lp: Vector3, _u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, 0.5),
		Callable(), xform, Vector3.FORWARD
	)
	# Two fluffy ear muff cups
	for side in [-1.0, 1.0]:
		mb.add_ellipsoid(
			Vector3(side * 0.104, 1.690, -0.008), Vector3(0.028, 0.044, 0.044), 10, 7,
			func(_lp: Vector3, u: Vector3) -> Color: return _pack(REG_HAT, FAB_FUR, 0.86 + 0.14 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), 0.0),
			func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 0.6, 0.0, 1.0)),
			Callable(), Callable(), xform
		)


# ---------------------------------------------------------------------------
# Scarves (rigid in DEF-spine.003 local space)
# ---------------------------------------------------------------------------

static func _build_scarf(style: ScarfStyle) -> ArrayMesh:
	var mb := WinterMeshBuilder.new(false)
	var xform := _inv("DEF-spine.003")

	# Cozy double-layered folded neck wrap (organic slight waves so it looks knit, not robotic)
	for layer in 2:
		var pts := PackedVector3Array()
		var ra := PackedFloat32Array()
		var rb := PackedFloat32Array()
		var n := 18
		for i in n:
			var ang := float(i) / float(n) * TAU
			var wave := sin(ang * 3.0 + float(layer) * 1.4) * 0.009
			var rx := 0.102 + float(layer) * 0.011 + 0.004 * cos(ang * 2.0)
			var rz := 0.108 + float(layer) * 0.010
			var py := (1.538 if layer == 0 else 1.500) + wave - 0.010 * sin(ang)
			pts.append(Vector3(cos(ang) * rx, py, -0.006 + sin(ang) * rz))
			ra.append(0.030 + 0.004 * sin(ang * 2.0 + layer))
			rb.append(0.025 + 0.003 * cos(ang * 3.0))
		mb.add_tube(
			pts, ra, rb, 8, true,
			func(_lp: Vector3, u: Vector3, _i: int) -> Color:
				var ao := 0.84 + 0.16 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0)
				return _pack(REG_SCARF, FAB_KNIT, ao, 0.6),
			func(lp: Vector3, u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, clampf(u.y * 0.9, 0.0, 1.0)),
			Callable(), xform
		)

	# Draped front scarf tail(s)
	if style == ScarfStyle.WRAP:
		# One neat folded tail hanging slightly off-center down the front chest
		var tail := PackedVector3Array([
			Vector3(0.032, 1.495, 0.116),
			Vector3(0.044, 1.425, 0.168),
			Vector3(0.048, 1.345, 0.184),
			Vector3(0.045, 1.255, 0.180),
		])
		var ra := PackedFloat32Array([0.042, 0.048, 0.052, 0.050])
		var rb := PackedFloat32Array([0.016, 0.016, 0.015, 0.013])
		mb.add_tube(
			tail, ra, rb, 8, false,
			func(_lp: Vector3, u: Vector3, idx: int) -> Color:
				var ao := 0.86 if idx == 0 else 0.98
				return _pack(REG_SCARF, FAB_KNIT, ao, 0.7),
			func(lp: Vector3, _u: Vector3, _idx: int) -> Vector2: return Vector2(lp.y, 0.2),
			Callable(), xform, Vector3.FORWARD
		)
	elif style == ScarfStyle.LOOSE:
		# Two draped ends hanging down left/right front chest (great with overcoats)
		for side in [-1.0, 1.0]:
			var len_mul := 1.0 if side > 0.0 else 0.78
			var tail := PackedVector3Array([
				Vector3(side * 0.040, 1.492, 0.114),
				Vector3(side * 0.052, 1.410, 0.162),
				Vector3(side * 0.056, lerpf(1.410, 1.240, len_mul), 0.172),
			])
			var ra := PackedFloat32Array([0.036, 0.042, 0.044])
			var rb := PackedFloat32Array([0.013, 0.013, 0.012])
			mb.add_tube(
				tail, ra, rb, 7, false,
				func(_lp: Vector3, _u: Vector3, idx: int) -> Color: return _pack(REG_SCARF, FAB_KNIT, 0.88 if idx == 0 else 0.98, 0.7),
				func(lp: Vector3, _u: Vector3, _idx: int) -> Vector2: return Vector2(lp.y, 0.15),
				Callable(), xform, Vector3.FORWARD
			)

	mb.recompute_smooth_normals()
	return mb.commit()


# ---------------------------------------------------------------------------
# Bags (rigid in DEF-spine.003 local space)
# ---------------------------------------------------------------------------

static func _build_bag(style: BagStyle) -> ArrayMesh:
	var mb := WinterMeshBuilder.new(false)
	var xform := _inv("DEF-spine.003")

	match style:
		BagStyle.BACKPACK:
			# Main rounded urban daypack resting cleanly against the coat back
			mb.add_superbox(
				Vector3(0.0, 1.255, -0.255), Vector3(0.145, 0.185, 0.075),
				0.52, 12, 8,
				func(_lp: Vector3, u: Vector3) -> Color:
					return _pack(REG_BAG, FAB_PARKA, 0.86 + 0.14 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), 0.0),
				func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 1.1, 0.0, 1.0)),
				Callable(), xform
			)
			# Lower front zipped pocket bulge
			mb.add_superbox(
				Vector3(0.0, 1.185, -0.325), Vector3(0.118, 0.088, 0.032),
				0.45, 10, 6,
				func(_lp: Vector3, _u: Vector3) -> Color: return _pack(REG_BAG, FAB_PARKA, 0.90, 0.4),
				func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 0.8, 0.0, 1.0)),
				Callable(), xform
			)
			_add_pack_straps(mb, xform, 0.125, -0.22)

		BagStyle.DELIVERY_PACK:
			# Iconic NYC insulated thermal delivery backpack (boxy thermal cube + reflective trim)
			mb.add_superbox(
				Vector3(0.0, 1.285, -0.325), Vector3(0.185, 0.215, 0.142),
				0.22, 12, 8,
				func(lp: Vector3, u: Vector3) -> Color:
					var stripe := absf(lp.y - 1.25) < 0.032 or absf(lp.y - 1.43) < 0.020
					var reg := REG_ACCENT if stripe else REG_BAG
					var fab := FAB_LEATHER if stripe else FAB_PARKA
					var det := 1.0 if stripe else 0.0
					return _pack(reg, fab, 0.86 + 0.14 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), det),
				func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 1.2, 0.0, 1.0)),
				Callable(), xform
			)
			_add_pack_straps(mb, xform, 0.145, -0.21)

		BagStyle.TOTE:
			# Structured shoulder tote hanging at right side-back clear of swinging arm
			var rot := Basis(Vector3.UP, -0.35)
			mb.add_superbox(
				Vector3(-0.245, 0.99, -0.075), Vector3(0.048, 0.155, 0.140),
				0.35, 10, 7,
				func(_lp: Vector3, u: Vector3) -> Color:
					return _pack(REG_BAG, FAB_PARKA, 0.84 + 0.16 * clampf(u.y * 0.5 + 0.5, 0.0, 1.0), 0.0),
				func(lp: Vector3, u: Vector3) -> Vector2: return Vector2(lp.y, clampf(u.y * 0.4, 0.0, 1.0)),
				Callable(), xform, rot
			)
			# Twin tote straps up over right shoulder
			for dz in [-0.045, 0.045]:
				var s_pts := PackedVector3Array([
					Vector3(-0.235, 1.13, -0.075 + dz),
					Vector3(-0.235, 1.32, -0.050 + dz * 0.6),
					Vector3(-0.185, 1.505, -0.015 + dz * 0.3),
					Vector3(-0.150, 1.480, 0.030 + dz * 0.2),
				])
				var ra := PackedFloat32Array([0.010, 0.010, 0.011, 0.010])
				var rb := PackedFloat32Array([0.005, 0.005, 0.005, 0.005])
				mb.add_tube(
					s_pts, ra, rb, 5, false,
					func(_lp: Vector3, _u: Vector3, _i: int) -> Color: return _pack(REG_SOLE, FAB_LEATHER, 0.88, 0.0),
					func(lp: Vector3, _u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, 0.0),
					Callable(), xform
				)

	mb.recompute_smooth_normals()
	return mb.commit()


static func _add_pack_straps(mb: WinterMeshBuilder, xform: Transform3D, half_x: float, back_z: float) -> void:
	for side in [-1.0, 1.0]:
		var pts := PackedVector3Array([
			Vector3(side * half_x, 1.42, back_z),
			Vector3(side * (half_x + 0.030), 1.515, -0.035),
			Vector3(side * (half_x + 0.042), 1.41, 0.145),
			Vector3(side * (half_x + 0.055), 1.22, 0.142),
			Vector3(side * (half_x + 0.040), 1.11, -0.18),
		])
		var ra := PackedFloat32Array([0.022, 0.026, 0.025, 0.022, 0.018])
		var rb := PackedFloat32Array([0.008, 0.009, 0.009, 0.008, 0.007])
		mb.add_tube(
			pts, ra, rb, 6, false,
			func(_lp: Vector3, _u: Vector3, _i: int) -> Color: return _pack(REG_SOLE, FAB_PARKA, 0.85, 0.0),
			func(lp: Vector3, _u: Vector3, _i: int) -> Vector2: return Vector2(lp.y, 0.35),
			Callable(), xform
		)
