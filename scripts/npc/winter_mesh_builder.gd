class_name WinterMeshBuilder
## Procedural mesh builder for skinned and rigid winter clothing meshes.
## Accumulates rings, ellipsoids, tubes and rounded boxes with per-vertex
## garment region tags, fabric IDs, baked ambient occlusion and 4-bone skin
## weights, then computes area-weighted smooth normals and commits an ArrayMesh.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var colors := PackedColorArray()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var indices := PackedInt32Array()
var _skinned := true


func _init(skinned := true) -> void:
	_skinned = skinned


func add_vertex(
		pos: Vector3,
		normal: Vector3,
		uv: Vector2,
		uv2: Vector2,
		color: Color,
		b: PackedInt32Array = PackedInt32Array(),
		w: PackedFloat32Array = PackedFloat32Array()
) -> int:
	var idx := vertices.size()
	vertices.append(pos)
	normals.append(normal)
	uvs.append(uv)
	uv2s.append(uv2)
	colors.append(color)
	if _skinned:
		if b.size() == 4 and w.size() == 4:
			bones.append(b[0]); bones.append(b[1]); bones.append(b[2]); bones.append(b[3])
			weights.append(w[0]); weights.append(w[1]); weights.append(w[2]); weights.append(w[3])
		else:
			bones.append(0); bones.append(0); bones.append(0); bones.append(0)
			weights.append(1.0); weights.append(0.0); weights.append(0.0); weights.append(0.0)
	return idx


## Adds a front-facing triangle (Godot clockwise front winding:
## cross(p2 - p0, p1 - p0) points outward).
func add_tri(a: int, b: int, c: int) -> void:
	indices.append(a)
	indices.append(b)
	indices.append(c)


## Adds a triangle oriented to agree with `outward` so faces never turn inside out.
func add_tri_oriented(a: int, b: int, c: int, outward: Vector3) -> void:
	var n := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
	if n.dot(outward) >= 0.0:
		indices.append(a); indices.append(b); indices.append(c)
	else:
		indices.append(a); indices.append(c); indices.append(b)


## Connects a grid of rings (`rings[r][s]` are vertex indices). Each ring must
## have the same length `segs`. If `wrap_u` is true, connects last segment to
## first (the caller may either repeat the seam vertex or rely on wrapping).
func stitch_rings(rings: Array, wrap_u := true, outward_hint := Vector3.ZERO, center_line: PackedVector3Array = PackedVector3Array()) -> void:
	if rings.size() < 2:
		return
	var segs: int = (rings[0] as PackedInt32Array).size()
	var u_count := segs if wrap_u else segs - 1
	for r in range(rings.size() - 1):
		var r0: PackedInt32Array = rings[r]
		var r1: PackedInt32Array = rings[r + 1]
		var c0 := center_line[r] if r < center_line.size() else Vector3.ZERO
		var c1 := center_line[r + 1] if (r + 1) < center_line.size() else c0
		var c_mid := (c0 + c1) * 0.5
		for s in u_count:
			var sn := (s + 1) % segs
			var a := r0[s]
			var b := r0[sn]
			var c := r1[sn]
			var d := r1[s]
			var quad_center := (vertices[a] + vertices[b] + vertices[c] + vertices[d]) * 0.25
			var out := outward_hint
			if out.length_squared() < 0.0001:
				out = quad_center - c_mid
			add_tri_oriented(a, b, c, out)
			add_tri_oriented(a, c, d, out)


## Caps an open ring with a center fan vertex pointing toward `cap_normal`.
func cap_ring(ring: PackedInt32Array, center_pos: Vector3, cap_normal: Vector3, uv: Vector2, uv2: Vector2, color: Color, b: PackedInt32Array, w: PackedFloat32Array) -> void:
	var c_idx := add_vertex(center_pos, cap_normal, uv, uv2, color, b, w)
	var segs := ring.size()
	for s in segs:
		var sn := (s + 1) % segs
		add_tri_oriented(c_idx, ring[s], ring[sn], cap_normal)


## Adds a deformed ellipsoid (optionally transformed by `xform` for rigid bone
## space). `skin_fn(world_pos)` returns [PackedInt32Array, PackedFloat32Array];
## `deform_fn(unit_dir, pos)` optionally alters vertex position.
func add_ellipsoid(
		center: Vector3,
		radii: Vector3,
		segs_u: int,
		segs_v: int,
		color_fn: Callable,
		uv2_fn: Callable,
		skin_fn: Callable = Callable(),
		deform_fn: Callable = Callable(),
		xform: Transform3D = Transform3D.IDENTITY,
		v_min: float = 0.0,
		v_max: float = PI
) -> void:
	var rings: Array = []
	var centers := PackedVector3Array()
	for iv in segs_v + 1:
		var tv := float(iv) / float(segs_v)
		var phi := lerpf(v_min, v_max, tv)
		var sp := sin(phi)
		var cp := cos(phi)
		var ring := PackedInt32Array()
		var ring_center := xform * (center + Vector3(0.0, radii.y * cp, 0.0))
		centers.append(ring_center)
		for iu in segs_u + 1:
			var tu := float(iu) / float(segs_u)
			var theta := tu * TAU
			var unit := Vector3(sp * cos(theta), cp, sp * sin(theta))
			var local_p := center + Vector3(unit.x * radii.x, unit.y * radii.y, unit.z * radii.z)
			if deform_fn.is_valid():
				local_p = deform_fn.call(unit, local_p)
			var p := xform * local_p
			var n := (xform.basis * Vector3(unit.x / maxf(radii.x, 0.001), unit.y / maxf(radii.y, 0.001), unit.z / maxf(radii.z, 0.001))).normalized()
			var uv := Vector2(tu, tv)
			var uv2: Vector2 = uv2_fn.call(local_p, unit)
			var col: Color = color_fn.call(local_p, unit)
			var bw := [PackedInt32Array(), PackedFloat32Array()]
			if _skinned and skin_fn.is_valid():
				bw = skin_fn.call(local_p)
			ring.append(add_vertex(p, n, uv, uv2, col, bw[0], bw[1]))
		rings.append(ring)
	for iv in segs_v:
		var r0: PackedInt32Array = rings[iv]
		var r1: PackedInt32Array = rings[iv + 1]
		var c_mid := (centers[iv] + centers[iv + 1]) * 0.5
		for iu in segs_u:
			var a := r0[iu]
			var b := r0[iu + 1]
			var c := r1[iu + 1]
			var d := r1[iu]
			var q_mid := (vertices[a] + vertices[b] + vertices[c] + vertices[d]) * 0.25
			var out := q_mid - c_mid
			if out.length_squared() < 1e-6:
				out = normals[a] + normals[b] + normals[c] + normals[d]
			if (vertices[a] - vertices[b]).length_squared() > 1e-8:
				add_tri_oriented(a, b, c, out)
			if (vertices[c] - vertices[d]).length_squared() > 1e-8:
				add_tri_oriented(a, c, d, out)


## Adds a tube sweeping along 3D curve `pts` with cross-section radii `(rx, ry)`
## oriented relative to `up_hint`. Great for scarves, hood rims, straps, handles.
func add_tube(
		pts: PackedVector3Array,
		radii_a: PackedFloat32Array,
		radii_b: PackedFloat32Array,
		segs: int,
		closed_loop: bool,
		color_fn: Callable,
		uv2_fn: Callable,
		skin_fn: Callable = Callable(),
		xform: Transform3D = Transform3D.IDENTITY,
		up_hint: Vector3 = Vector3.UP,
		cap_ends: bool = true
) -> void:
	var n_pts := pts.size()
	if n_pts < 2:
		return
	var rings: Array = []
	var centers := PackedVector3Array()
	var total_len := 0.0
	var cum_len := PackedFloat32Array([0.0])
	for i in range(1, n_pts):
		total_len += pts[i].distance_to(pts[i - 1])
		cum_len.append(total_len)
	for i in n_pts:
		var tangent: Vector3
		if closed_loop:
			var prev := pts[(i - 1 + n_pts) % n_pts]
			var next := pts[(i + 1) % n_pts]
			tangent = (next - prev).normalized()
		elif i == 0:
			tangent = (pts[1] - pts[0]).normalized()
		elif i == n_pts - 1:
			tangent = (pts[n_pts - 1] - pts[n_pts - 2]).normalized()
		else:
			tangent = (pts[i + 1] - pts[i - 1]).normalized()
		var side := tangent.cross(up_hint)
		if side.length_squared() < 0.001:
			side = tangent.cross(Vector3.FORWARD)
		side = side.normalized()
		var binorm := side.cross(tangent).normalized()
		var ra := radii_a[i]
		var rb := radii_b[i]
		var ring := PackedInt32Array()
		var p_center := xform * pts[i]
		centers.append(p_center)
		var v_coord := cum_len[i]
		for s in segs + 1:
			var tu := float(s) / float(segs)
			var ang := tu * TAU
			var dir_local := side * cos(ang) + binorm * sin(ang)
			var local_p := pts[i] + side * (cos(ang) * ra) + binorm * (sin(ang) * rb)
			var p := xform * local_p
			var n := (xform.basis * dir_local).normalized()
			var uv := Vector2(tu * TAU * 0.5 * (ra + rb), v_coord)
			var uv2: Vector2 = uv2_fn.call(local_p, dir_local, i)
			var col: Color = color_fn.call(local_p, dir_local, i)
			var bw := [PackedInt32Array(), PackedFloat32Array()]
			if _skinned and skin_fn.is_valid():
				bw = skin_fn.call(local_p)
			ring.append(add_vertex(p, n, uv, uv2, col, bw[0], bw[1]))
		rings.append(ring)
	var ring_count := n_pts if closed_loop else n_pts - 1
	for r in ring_count:
		var rn := (r + 1) % n_pts
		var r0: PackedInt32Array = rings[r]
		var r1: PackedInt32Array = rings[rn]
		var c_mid := (centers[r] + centers[rn]) * 0.5
		for s in segs:
			var a := r0[s]
			var b := r0[s + 1]
			var c := r1[s + 1]
			var d := r1[s]
			var q_mid := (vertices[a] + vertices[b] + vertices[c] + vertices[d]) * 0.25
			add_tri_oriented(a, b, c, q_mid - c_mid)
			add_tri_oriented(a, c, d, q_mid - c_mid)
	if not closed_loop and cap_ends:
		var t0 := (pts[0] - pts[1]).normalized()
		var tn := (pts[n_pts - 1] - pts[n_pts - 2]).normalized()
		var bw0 := skin_fn.call(pts[0]) if (_skinned and skin_fn.is_valid()) else [PackedInt32Array(), PackedFloat32Array()]
		var bwn := skin_fn.call(pts[n_pts - 1]) if (_skinned and skin_fn.is_valid()) else [PackedInt32Array(), PackedFloat32Array()]
		cap_ring(rings[0], xform * pts[0], (xform.basis * t0).normalized(), Vector2(0.5, 0.0), uv2_fn.call(pts[0], t0, 0), color_fn.call(pts[0], t0, 0), bw0[0], bw0[1])
		cap_ring(rings[n_pts - 1], xform * pts[n_pts - 1], (xform.basis * tn).normalized(), Vector2(0.5, total_len), uv2_fn.call(pts[n_pts - 1], tn, n_pts - 1), color_fn.call(pts[n_pts - 1], tn, n_pts - 1), bwn[0], bwn[1])


## Adds a softly beveled box (superellipsoid) great for backpacks, delivery bags,
## boot soles, lapels and pockets. `roundness` in 0.15..1.0 (0.25 = crisp pack,
## 0.6 = soft rounded daypack).
func add_superbox(
		center: Vector3,
		half_extents: Vector3,
		roundness: float,
		segs_u: int,
		segs_v: int,
		color_fn: Callable,
		uv2_fn: Callable,
		skin_fn: Callable = Callable(),
		xform: Transform3D = Transform3D.IDENTITY,
		rot: Basis = Basis.IDENTITY
) -> void:
	var deform := func(unit: Vector3, _p: Vector3) -> Vector3:
		var sx := signf(unit.x) * pow(absf(unit.x), roundness)
		var sy := signf(unit.y) * pow(absf(unit.y), roundness)
		var sz := signf(unit.z) * pow(absf(unit.z), roundness)
		return center + rot * Vector3(sx * half_extents.x, sy * half_extents.y, sz * half_extents.z)
	add_ellipsoid(center, half_extents, segs_u, segs_v, color_fn, uv2_fn, skin_fn, deform, xform)


## Recomputes smooth area-weighted vertex normals, welding vertices that sit at
## the same quantized position and belong to the same region so UV seams stay
## silky smooth while material boundaries remain crisp.
func recompute_smooth_normals() -> void:
	var v_count := vertices.size()
	var accum := PackedVector3Array()
	accum.resize(v_count)
	for t in range(0, indices.size(), 3):
		var a := indices[t]
		var b := indices[t + 1]
		var c := indices[t + 2]
		var fn := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		accum[a] += fn
		accum[b] += fn
		accum[c] += fn
	# Weld normals at identical spatial positions within the same region.
	var groups := {}
	for i in v_count:
		var v := vertices[i]
		var reg := roundi(colors[i].r * 15.0)
		var key := Vector4i(roundi(v.x * 2000.0), roundi(v.y * 2000.0), roundi(v.z * 2000.0), reg)
		if groups.has(key):
			groups[key] = (groups[key] as Vector3) + accum[i]
		else:
			groups[key] = accum[i]
	for i in v_count:
		var v := vertices[i]
		var reg := roundi(colors[i].r * 15.0)
		var key := Vector4i(roundi(v.x * 2000.0), roundi(v.y * 2000.0), roundi(v.z * 2000.0), reg)
		var n: Vector3 = groups[key]
		if n.length_squared() > 1e-10:
			normals[i] = n.normalized()


func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if vertices.is_empty() or indices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	if _skinned:
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func make_weights(b0: int, w0: float, b1 := 0, w1 := 0.0, b2 := 0, w2 := 0.0, b3 := 0, w3 := 0.0) -> Array:
	var total := w0 + w1 + w2 + w3
	if total <= 1e-6:
		return [PackedInt32Array([b0, 0, 0, 0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0])]
	var inv := 1.0 / total
	return [
		PackedInt32Array([b0, b1, b2, b3]),
		PackedFloat32Array([w0 * inv, w1 * inv, w2 * inv, w3 * inv]),
	]
