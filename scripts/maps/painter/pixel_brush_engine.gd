class_name PixelBrushEngine
extends RefCounted

# ==============================================================================
# PixelBrushEngine: быстрые кисти (Маркер, Спрей, Заливка/Градиент, Фигуры,
# Ластик), Симметрия X/Y/Z, Неон-маска (1/4 R8), BVH выбор UV, батчинг
# tex.update() 1 раз за кадр и Copy-on-Write Undo/Redo.
# ==============================================================================

const _BrushMath = preload("res://scripts/maps/painter/pixel_brush_math.gd")
const _GameRules = preload("res://autoload/game_rules.gd")

const BRUSH_MODE_MARKER := 0
const BRUSH_MODE_SPRAY := 1
const BRUSH_MODE_ERASER := 2

const SHAPE_LINE := 0
const SHAPE_RECT := 1
const SHAPE_CIRCLE := 2


static func _get_tri_mesh(td: Dictionary) -> TriangleMesh:
	if td.has("tri_mesh"):
		return td["tri_mesh"] as TriangleMesh
	var mi: MeshInstance3D = td.get("mesh_instance") as MeshInstance3D
	var m: Mesh = mi.mesh if mi != null and mi.mesh != null else td.get("final_mesh") as Mesh
	var tm: TriangleMesh = m.generate_triangle_mesh() if m != null else null
	td["tri_mesh"] = tm
	return tm


static func _get_cached_inv_xf(td: Dictionary, mi: MeshInstance3D) -> Transform3D:
	if td.has("cached_xf") and td.has("inv_xf") and (td["cached_xf"] as Transform3D) == mi.transform:
		return td["inv_xf"] as Transform3D
	var inv := mi.transform.affine_inverse()
	td["cached_xf"] = mi.transform
	td["inv_xf"] = inv
	return inv


static func _get_tri_uv_and_nrm(
	verts: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	face_idx: int,
	lp: Vector3,
	dir_l: Vector3
) -> Dictionary:
	var has_idx := indices.size() > 0
	var base := face_idx * 3
	var limit := indices.size() if has_idx else verts.size()
	if face_idx < 0 or base + 2 >= limit:
		return {"ok": false}
	var i0 := indices[base] if has_idx else base
	var i1 := indices[base + 1] if has_idx else base + 1
	var i2 := indices[base + 2] if has_idx else base + 2
	if i0 >= verts.size() or i1 >= verts.size() or i2 >= verts.size():
		return {"ok": false}

	var a := verts[i0]
	var b := verts[i1]
	var c := verts[i2]
	var pl := Plane(a, b, c)
	if pl.normal.length_squared() > 1e-10 and absf(pl.distance_to(lp)) > 0.03:
		return {"ok": false}

	var v0 := b - a
	var v1 := c - a
	var v2 := lp - a
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d11 := v1.dot(v1)
	var d20 := v2.dot(v0)
	var d21 := v2.dot(v1)
	var denom := d00 * d11 - d01 * d01
	if absf(denom) > 1e-12:
		var bv := (d11 * d20 - d01 * d21) / denom
		var bw := (d00 * d21 - d01 * d20) / denom
		var bu := 1.0 - bv - bw
		if bu < -0.05 or bv < -0.05 or bw < -0.05:
			return {"ok": false}

	var w := _BrushMath.barycentric_weights(lp, a, b, c)
	var uv := w.x * uvs[i0] + w.y * uvs[i1] + w.z * uvs[i2]
	var nrm := pl.normal
	if nrm.length_squared() > 1e-10 and nrm.dot(dir_l) > 0.0:
		nrm = -nrm
	return {
		"ok": true,
		"uv": Vector2(clampf(uv.x, 0.0, 1.0), clampf(uv.y, 0.0, 1.0)),
		"pos": lp,
		"nrm": nrm
	}


static func pick_uv_fast(
	td: Dictionary,
	from_l: Vector3,
	dir_l: Vector3,
	hit_local: Vector3,
	hit_nrm_local: Vector3,
	face_idx: int
) -> Dictionary:
	if not bool(td.get("has_mesh_arrays", false)):
		return {"ok": false}
	var verts: PackedVector3Array = td.get("mesh_verts", PackedVector3Array())
	var uvs: PackedVector2Array = td.get("mesh_uvs_arr", PackedVector2Array())
	if uvs.is_empty():
		uvs = td.get("mesh_uvs", PackedVector2Array())
	var indices: PackedInt32Array = td.get("mesh_indices", PackedInt32Array())
	if verts.size() < 3 or uvs.size() != verts.size():
		return {"ok": false}

	# 1. Быстрый путь O(1) по face_index от Jolt/PhysicsRayQuery
	if face_idx >= 0:
		var fast_res := _get_tri_uv_and_nrm(verts, uvs, indices, face_idx, hit_local, dir_l)
		if bool(fast_res.get("ok", false)):
			return fast_res

	# 2. Быстрый путь O(log N) через нативный C++ BVH TriangleMesh
	var tm := _get_tri_mesh(td)
	if tm != null:
		var thit := tm.intersect_ray(from_l, dir_l)
		if not thit.is_empty():
			var t_face := int(thit.get("face_index", -1))
			var t_pos: Vector3 = thit.get("position", hit_local)
			var bvh_res := _get_tri_uv_and_nrm(verts, uvs, indices, t_face, t_pos, dir_l)
			if bool(bvh_res.get("ok", false)):
				return bvh_res

	# 3. Линейный fallback (Möller–Trumbore)
	var tc := int(indices.size() / 3) if indices.size() > 0 else int(verts.size() / 3)
	var best_t := INF
	var best_uv := Vector2(-1.0, -1.0)
	var best_pos := hit_local
	var best_nrm := hit_nrm_local
	var has_idx := indices.size() > 0

	for t in range(tc):
		var i0 := indices[t * 3] if has_idx else t * 3
		var i1 := indices[t * 3 + 1] if has_idx else t * 3 + 1
		var i2 := indices[t * 3 + 2] if has_idx else t * 3 + 2
		if i0 >= verts.size() or i1 >= verts.size() or i2 >= verts.size():
			continue
		var v0 := verts[i0]
		var v1 := verts[i1]
		var v2 := verts[i2]
		var edge1 := v1 - v0
		var edge2 := v2 - v0
		var h := dir_l.cross(edge2)
		var a := edge1.dot(h)
		if absf(a) < 1e-8:
			continue
		var f := 1.0 / a
		var s := from_l - v0
		var u := f * s.dot(h)
		if u < 0.0 or u > 1.0:
			continue
		var q := s.cross(edge1)
		var v := f * dir_l.dot(q)
		if v < 0.0 or u + v > 1.0:
			continue
		var dist := f * edge2.dot(q)
		if dist > 1e-5 and dist < best_t:
			best_t = dist
			var w := 1.0 - u - v
			best_uv = uvs[i0] * w + uvs[i1] * u + uvs[i2] * v
			best_pos = v0 * w + v1 * u + v2 * v
			best_nrm = Plane(v0, v1, v2).normal
			if best_nrm.dot(dir_l) > 0.0:
				best_nrm = -best_nrm

	if best_uv.x >= 0.0 and best_uv.y >= 0.0:
		return {
			"ok": true,
			"uv": Vector2(clampf(best_uv.x, 0.0, 1.0), clampf(best_uv.y, 0.0, 1.0)),
			"pos": best_pos,
			"nrm": best_nrm
		}

	# 4. Резерв: ближайший треугольник к hit_local
	var best_d := INF
	for t in range(tc):
		var i0 := indices[t * 3] if has_idx else t * 3
		var i1 := indices[t * 3 + 1] if has_idx else t * 3 + 1
		var i2 := indices[t * 3 + 2] if has_idx else t * 3 + 2
		if i0 >= verts.size() or i1 >= verts.size() or i2 >= verts.size():
			continue
		var v0 := verts[i0]
		var v1 := verts[i1]
		var v2 := verts[i2]
		var d := hit_local.distance_squared_to((v0 + v1 + v2) / 3.0)
		if d < best_d:
			best_d = d
			var w := _BrushMath.barycentric_weights(hit_local, v0, v1, v2)
			best_uv = uvs[i0] * w.x + uvs[i1] * w.y + uvs[i2] * w.z

	if best_uv.x >= 0.0 and best_uv.y >= 0.0:
		return {
			"ok": true,
			"uv": Vector2(clampf(best_uv.x, 0.0, 1.0), clampf(best_uv.y, 0.0, 1.0)),
			"pos": hit_local,
			"nrm": hit_nrm_local
		}
	return {"ok": false}


# ==============================================================================
# Хелперы Неон-маски (1/4 разрешения, FORMAT_R8), валидности текселей и симметрии
# ==============================================================================

static func ensure_glow_image(td: Dictionary) -> Image:
	var existing := td.get("glow_img") as Image
	if existing != null and not existing.is_empty():
		return existing
	var iw := maxi(1, int(td.get("img_w", 256)))
	var ih := maxi(1, int(td.get("img_h", 256)))
	var gs := _BrushMath.calc_glow_size(iw, ih)
	var gim := Image.create(gs.x, gs.y, false, Image.FORMAT_R8)
	gim.fill(Color(0.0, 0.0, 0.0, 1.0))
	td["glow_img"] = gim
	return gim


static func ensure_glow_texture(td: Dictionary) -> ImageTexture:
	var gim := td.get("glow_img") as Image
	if gim == null or gim.is_empty():
		return null
	var gtex := td.get("glow_tex") as ImageTexture
	if gtex == null:
		gtex = ImageTexture.create_from_image(gim)
		td["glow_tex"] = gtex
		var prev_mat := td.get("prev_mat") as ShaderMaterial
		if prev_mat != null:
			prev_mat.set_shader_parameter("paint_glow_tex", gtex)
	return gtex


static func _stamp_glow_byte(
	glow_data: PackedByteArray,
	gw: int,
	gh: int,
	iw: int,
	ih: int,
	px: int,
	py: int,
	weight: float,
	is_neon: bool,
	is_erase: bool,
	additive_mode: bool = false
) -> void:
	if gw <= 0 or gh <= 0 or glow_data.size() != gw * gh:
		return
	var gx := clampi(int(floorf((float(px) + 0.5) * float(gw) / float(maxi(1, iw)))), 0, gw - 1)
	var gy := clampi(int(floorf((float(py) + 0.5) * float(gh) / float(maxi(1, ih)))), 0, gh - 1)
	var gidx := gy * gw + gx
	var old_b := glow_data[gidx]
	var w_clamped := clampf(weight, 0.0, 1.0)
	if is_neon and not is_erase:
		var nb := int(round(w_clamped * 255.0))
		if additive_mode:
			glow_data[gidx] = mini(255, old_b + int(round(w_clamped * 215.0)))
		elif nb > old_b:
			glow_data[gidx] = nb
	elif old_b > 0:
		if w_clamped >= 0.99:
			glow_data[gidx] = 0
		else:
			glow_data[gidx] = int(round(float(old_b) * (1.0 - w_clamped)))


static func _stamp_glow_img(
	glow_img: Image,
	iw: int,
	ih: int,
	px: int,
	py: int,
	weight: float,
	is_neon: bool,
	is_erase: bool,
	additive_mode: bool = false
) -> void:
	if glow_img == null:
		return
	var gw := glow_img.get_width()
	var gh := glow_img.get_height()
	var gx := clampi(int(floorf((float(px) + 0.5) * float(gw) / float(maxi(1, iw)))), 0, gw - 1)
	var gy := clampi(int(floorf((float(py) + 0.5) * float(gh) / float(maxi(1, ih)))), 0, gh - 1)
	var old_v := glow_img.get_pixel(gx, gy).r
	var w_clamped := clampf(weight, 0.0, 1.0)
	if is_neon and not is_erase:
		var nv := clampf(old_v + w_clamped * 0.85, 0.0, 1.0) if additive_mode else maxf(old_v, w_clamped)
		if nv > old_v + 0.003:
			glow_img.set_pixel(gx, gy, Color(nv, 0.0, 0.0, 1.0))
	elif old_v > 0.003:
		var nv := 0.0 if w_clamped >= 0.99 else old_v * (1.0 - w_clamped)
		glow_img.set_pixel(gx, gy, Color(nv, 0.0, 0.0, 1.0))


static func build_symmetry_signs(sym_x: bool, sym_y: bool, sym_z: bool) -> Array[Vector3]:
	var xs := [1.0, -1.0] if sym_x else [1.0]
	var ys := [1.0, -1.0] if sym_y else [1.0]
	var zs := [1.0, -1.0] if sym_z else [1.0]
	var out: Array[Vector3] = []
	for sx in xs:
		for sy in ys:
			for sz in zs:
				out.append(Vector3(sx, sy, sz))
	return out


static func get_texel_valid_mask(td: Dictionary) -> PackedByteArray:
	if td.has("texel_valid_mask"):
		return td["texel_valid_mask"] as PackedByteArray
	var iw := int(td.get("img_w", 0))
	var ih := int(td.get("img_h", 0))
	var coords: PackedInt32Array = td.get("texel_coords", PackedInt32Array())
	if iw <= 0 or ih <= 0 or coords.size() < 2:
		var empty := PackedByteArray()
		td["texel_valid_mask"] = empty
		return empty
	var mask := PackedByteArray()
	mask.resize(iw * ih)
	mask.fill(0)
	var count := coords.size() / 2
	for i in range(count):
		var px := coords[i * 2]
		var py := coords[i * 2 + 1]
		if px >= 0 and px < iw and py >= 0 and py < ih:
			mask[py * iw + px] = 1
	td["texel_valid_mask"] = mask
	return mask


static func find_nearest_texel_px(td: Dictionary, local_pos: Vector3, local_nrm: Vector3) -> Vector2i:
	var t_pos: PackedVector3Array = td.get("texel_pos", PackedVector3Array())
	var t_nrm: PackedVector3Array = td.get("texel_nrm", PackedVector3Array())
	var t_coords: PackedInt32Array = td.get("texel_coords", PackedInt32Array())
	if t_pos.is_empty() or t_coords.size() < t_pos.size() * 2:
		return Vector2i(-1, -1)
	var t_grid: Dictionary = td.get("texel_grid", {})
	var cell_sz := float(td.get("texel_cell_size", 0.15))
	var best_idx := -1
	var best_d2 := 0.12

	if not t_grid.is_empty() and cell_sz > 0.001:
		var cx := floori(local_pos.x / cell_sz)
		var cy := floori(local_pos.y / cell_sz)
		var cz := floori(local_pos.z / cell_sz)
		for dz in range(-1, 2):
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var ck := Vector3i(cx + dx, cy + dy, cz + dz)
					if not t_grid.has(ck):
						continue
					var cell_idxs: PackedInt32Array = t_grid[ck]
					for i in cell_idxs:
						if t_nrm[i].dot(local_nrm) < 0.25:
							continue
						var d2 := t_pos[i].distance_squared_to(local_pos)
						if d2 < best_d2:
							best_d2 = d2
							best_idx = i

	if best_idx < 0:
		var n := t_pos.size()
		for i in range(n):
			if t_nrm[i].dot(local_nrm) < 0.25:
				continue
			var d2 := t_pos[i].distance_squared_to(local_pos)
			if d2 < best_d2:
				best_d2 = d2
				best_idx = i

	if best_idx < 0:
		return Vector2i(-1, -1)
	return Vector2i(t_coords[best_idx * 2], t_coords[best_idx * 2 + 1])


# ==============================================================================
# Быстрое смешивание пикселей (Image и PackedByteArray RGBA8)
# ==============================================================================

static func _blend_pixel_img(
	im: Image,
	iw: int,
	ih: int,
	px: int,
	py: int,
	c: Color,
	w: float,
	is_erase: bool,
	smooth_edge: bool,
	use_pat: bool,
	brush_pattern: int,
	brush_pat_scale: int
) -> void:
	if px < 0 or px >= iw or py < 0 or py >= ih or w <= 0.001:
		return
	if is_erase:
		if not smooth_edge or w >= 0.99:
			im.set_pixel(px, py, Color(0.0, 0.0, 0.0, 0.0))
		else:
			var dst := im.get_pixel(px, py)
			var na := dst.a * (1.0 - w)
			if na < 0.01:
				im.set_pixel(px, py, Color(0.0, 0.0, 0.0, 0.0))
			else:
				im.set_pixel(px, py, Color(dst.r, dst.g, dst.b, na))
		return

	var src := _BrushMath.get_pattern_pixel_color(px, py, c, brush_pattern, brush_pat_scale) if use_pat else c
	var eff_a := src.a * clampf(w, 0.0, 1.0)
	if eff_a <= 0.002:
		return
	if (not smooth_edge and eff_a >= 0.5) or eff_a >= 0.995:
		im.set_pixel(px, py, Color(src.r, src.g, src.b, eff_a if smooth_edge else src.a))
		return

	var dst := im.get_pixel(px, py)
	var out_a := eff_a + dst.a * (1.0 - eff_a)
	if out_a < 0.002:
		return
	var inv_out := 1.0 / out_a
	var out_r := (src.r * eff_a + dst.r * dst.a * (1.0 - eff_a)) * inv_out
	var out_g := (src.g * eff_a + dst.g * dst.a * (1.0 - eff_a)) * inv_out
	var out_b := (src.b * eff_a + dst.b * dst.a * (1.0 - eff_a)) * inv_out
	im.set_pixel(px, py, Color(out_r, out_g, out_b, out_a))


static func _blend_pixel_rgba8_byte(data: PackedByteArray, idx: int, sr: float, sg: float, sb: float, eff_a: float) -> void:
	if eff_a <= 0.002:
		return
	var off := idx * 4
	if eff_a >= 0.995:
		data[off] = clampi(int(round(sr * 255.0)), 0, 255)
		data[off + 1] = clampi(int(round(sg * 255.0)), 0, 255)
		data[off + 2] = clampi(int(round(sb * 255.0)), 0, 255)
		data[off + 3] = 255
		return
	var da := float(data[off + 3]) / 255.0
	var out_a := eff_a + da * (1.0 - eff_a)
	if out_a <= 0.002:
		return
	var dr := float(data[off]) / 255.0
	var dg := float(data[off + 1]) / 255.0
	var db := float(data[off + 2]) / 255.0
	var inv_out := 1.0 / out_a
	var oma := 1.0 - eff_a
	data[off] = clampi(int(round(((sr * eff_a + dr * da * oma) * inv_out) * 255.0)), 0, 255)
	data[off + 1] = clampi(int(round(((sg * eff_a + dg * da * oma) * inv_out) * 255.0)), 0, 255)
	data[off + 2] = clampi(int(round(((sb * eff_a + db * da * oma) * inv_out) * 255.0)), 0, 255)
	data[off + 3] = clampi(int(round(out_a * 255.0)), 0, 255)


static func _paint_px_with_glow(
	td: Dictionary,
	im: Image,
	iw: int,
	ih: int,
	px: int,
	py: int,
	c: Color,
	w: float,
	is_erase: bool,
	smooth_edge: bool,
	use_pat: bool,
	brush_pattern: int,
	brush_pat_scale: int,
	brush_neon: bool,
	additive_glow: bool = false
) -> void:
	_blend_pixel_img(im, iw, ih, px, py, c, w, is_erase, smooth_edge, use_pat, brush_pattern, brush_pat_scale)
	if brush_neon and not is_erase:
		var gim := ensure_glow_image(td)
		_stamp_glow_img(gim, iw, ih, px, py, w * c.a, true, false, additive_glow)
		td["has_neon"] = true
		td["glow_dirty"] = true
		td["glow_undo_dirty"] = true
	elif bool(td.get("has_neon", false)):
		var gim := td.get("glow_img") as Image
		if gim != null:
			_stamp_glow_img(gim, iw, ih, px, py, w, false, is_erase, false)
			td["glow_dirty"] = true
			td["glow_undo_dirty"] = true


# ==============================================================================
# Кисть: Маркер, Спрей, Ластик (с поддержкой Гладкий/Пиксель, Симметрии и Неона)
# ==============================================================================

static func apply_brush(
	targets: Array[Dictionary],
	active_idx: int,
	px: int,
	py: int,
	c: Color,
	is_pen: bool,
	brush_size: int,
	brush_shape: int,
	brush_pattern: int,
	brush_pat_scale: int,
	hover_has_3d: bool,
	hover_pos_3d: Vector3,
	hover_nrm_3d: Vector3,
	hover_tan_3d: Vector3,
	hover_bitan_3d: Vector3,
	smooth_edge: bool = false,
	brush_mode: int = BRUSH_MODE_MARKER,
	brush_neon: bool = false,
	spray_tick: int = 0,
	sym_x: bool = false,
	sym_y: bool = false,
	sym_z: bool = false,
	sym_center: Vector3 = Vector3.ZERO
) -> bool:
	if active_idx < 0 or active_idx >= targets.size():
		return false
	var active_td: Dictionary = targets[active_idx]
	var is_erase := (not is_pen) or (brush_mode == BRUSH_MODE_ERASER) or (c.a <= 0.005)
	var is_spray := (not is_erase) and (brush_mode == BRUSH_MODE_SPRAY)
	var use_pat := (not is_erase) and (not is_spray) and brush_pattern > 0 and c.a > 0.01
	var sym_signs := build_symmetry_signs(sym_x, sym_y, sym_z)

	# 1-пиксельный режим Маркера или Ластика (с поддержкой симметрии X/Y/Z)
	if brush_size <= 1 and not is_spray:
		var im0: Image = active_td.get("img") as Image
		if im0 == null:
			return false
		_paint_px_with_glow(
			active_td, im0, im0.get_width(), im0.get_height(), px, py,
			c, 1.0, is_erase, smooth_edge, use_pat, brush_pattern, brush_pat_scale, brush_neon
		)
		active_td["tex_dirty"] = true
		active_td["modified"] = true
		active_td["undo_dirty"] = true

		if sym_signs.size() > 1 and hover_has_3d:
			var active_mi0: MeshInstance3D = active_td["mesh_instance"] as MeshInstance3D
			var hpos_piv0: Vector3 = active_mi0.transform * hover_pos_3d
			var hn_piv0: Vector3 = (active_mi0.transform.basis * hover_nrm_3d).normalized()
			for sv_idx in range(1, sym_signs.size()):
				var sv := sym_signs[sv_idx]
				var mpos_piv := (hpos_piv0 - sym_center) * sv + sym_center
				var mn_piv := (hn_piv0 * sv).normalized()
				for td in targets:
					var mi: MeshInstance3D = td.get("mesh_instance") as MeshInstance3D
					var im: Image = td.get("img") as Image
					if mi == null or im == null:
						continue
					var p_inv := _get_cached_inv_xf(td, mi)
					var mpos_l := p_inv * mpos_piv
					var m_aabb: AABB = td.get("mesh_aabb", AABB())
					if m_aabb.size.length_squared() > 1e-6 and not m_aabb.grow(0.25).has_point(mpos_l):
						continue
					var mn_l := (p_inv.basis * mn_piv).normalized()
					var mpx := find_nearest_texel_px(td, mpos_l, mn_l)
					if mpx.x >= 0 and mpx.y >= 0:
						_paint_px_with_glow(
							td, im, im.get_width(), im.get_height(), mpx.x, mpx.y,
							c, 1.0, is_erase, smooth_edge, use_pat, brush_pattern, brush_pat_scale, brush_neon
						)
						td["tex_dirty"] = true
						td["modified"] = true
						td["undo_dirty"] = true
		return true

	var any_touched := false
	if hover_has_3d:
		var active_mi: MeshInstance3D = active_td["mesh_instance"] as MeshInstance3D
		var hpos_pivot: Vector3 = active_mi.transform * hover_pos_3d
		var hn_pivot: Vector3 = (active_mi.transform.basis * hover_nrm_3d).normalized()
		var htan_pivot: Vector3 = (active_mi.transform.basis * hover_tan_3d).normalized()
		var hbitan_pivot: Vector3 = (active_mi.transform.basis * hover_bitan_3d).normalized()
		var eff_size := maxi(brush_size, 4) if is_spray else brush_size
		var max_r := float(eff_size) * 0.5 + (1.4 if smooth_edge else 0.65)

		for sv_idx in range(sym_signs.size()):
			var sv := sym_signs[sv_idx]
			var s_pos_piv := (hpos_pivot - sym_center) * sv + sym_center
			var s_n_piv := (hn_pivot * sv).normalized()
			var s_tan_piv := (htan_pivot * sv).normalized()
			var s_bitan_piv := (hbitan_pivot * sv).normalized()

			for td in targets:
				var t_pos: PackedVector3Array = td.get("texel_pos", PackedVector3Array())
				if t_pos.is_empty():
					continue
				var im: Image = td.get("img") as Image
				if im == null:
					continue
				var iw := im.get_width()
				var ih := im.get_height()
				var t_dens: float = float(td.get("density", _GameRules.PIXEL_DENSITY))
				var max_dist := (max_r * 1.45 / maxf(t_dens, 1.0))
				var max_dist_sq := max_dist * max_dist

				var mi: MeshInstance3D = td["mesh_instance"] as MeshInstance3D
				var p_inv := _get_cached_inv_xf(td, mi)
				var hpos_l := p_inv * s_pos_piv

				var m_aabb: AABB = td.get("mesh_aabb", AABB())
				if m_aabb.size.length_squared() > 1e-6 and not m_aabb.grow(max_dist).has_point(hpos_l):
					continue

				var hn_l := (p_inv.basis * s_n_piv).normalized()
				var htan_l := (p_inv.basis * s_tan_piv).normalized()
				var hbitan_l := (p_inv.basis * s_bitan_piv).normalized()
				var t_nrm: PackedVector3Array = td["texel_nrm"]
				var t_coords: PackedInt32Array = td["texel_coords"]
				var any_pix := false

				var min_bx := hpos_l.x - max_dist
				var max_bx := hpos_l.x + max_dist
				var min_by := hpos_l.y - max_dist
				var max_by := hpos_l.y + max_dist
				var min_bz := hpos_l.z - max_dist
				var max_bz := hpos_l.z + max_dist

				var t_grid: Dictionary = td.get("texel_grid", {})
				var cell_sz: float = float(td.get("texel_cell_size", 0.0))

				if not t_grid.is_empty() and cell_sz > 0.001:
					var min_cx := floori(min_bx / cell_sz)
					var max_cx := floori(max_bx / cell_sz)
					var min_cy := floori(min_by / cell_sz)
					var max_cy := floori(max_by / cell_sz)
					var min_cz := floori(min_bz / cell_sz)
					var max_cz := floori(max_bz / cell_sz)

					for cz in range(min_cz, max_cz + 1):
						for cy in range(min_cy, max_cy + 1):
							for cx in range(min_cx, max_cx + 1):
								var ckey := Vector3i(cx, cy, cz)
								if not t_grid.has(ckey):
									continue
								var cell_indices: PackedInt32Array = t_grid[ckey]
								for i in cell_indices:
									var p3 := t_pos[i]
									if p3.x < min_bx or p3.x > max_bx or p3.y < min_by or p3.y > max_by or p3.z < min_bz or p3.z > max_bz:
										continue
									if p3.distance_squared_to(hpos_l) > max_dist_sq:
										continue
									if t_nrm[i].dot(hn_l) < -0.25:
										continue
									var d := (p3 - hpos_l) * t_dens
									var rx := d.dot(htan_l)
									var ry := d.dot(hbitan_l)
									var rz := absf(d.dot(hn_l))
									if rz > max_r:
										continue
									var sx := signf(rx) if rx != 0.0 else 1.0
									var sy := signf(ry) if ry != 0.0 else 1.0
									var ax := absf(rx)
									var ay := absf(ry)
									if ax >= ay:
										rx = sx * (ax + rz * 0.85)
									else:
										ry = sy * (ay + rz * 0.85)
									var qx := t_coords[i * 2]
									var qy := t_coords[i * 2 + 1]
									var w: float
									if is_spray:
										w = _BrushMath.compute_spray_weight(rx, ry, eff_size, smooth_edge, qx, qy, spray_tick + sv_idx * 31)
									else:
										w = _BrushMath.compute_brush_weight(rx, ry, eff_size, brush_shape, smooth_edge)
									if w > 0.001:
										_paint_px_with_glow(
											td, im, iw, ih, qx, qy, c, w, is_erase, smooth_edge,
											use_pat, brush_pattern, brush_pat_scale, brush_neon, is_spray
										)
										any_pix = true
				else:
					var count := t_pos.size()
					for i in range(count):
						var p3 := t_pos[i]
						if p3.x < min_bx or p3.x > max_bx or p3.y < min_by or p3.y > max_by or p3.z < min_bz or p3.z > max_bz:
							continue
						if p3.distance_squared_to(hpos_l) > max_dist_sq:
							continue
						if t_nrm[i].dot(hn_l) < -0.25:
							continue
						var d := (p3 - hpos_l) * t_dens
						var rx := d.dot(htan_l)
						var ry := d.dot(hbitan_l)
						var rz := absf(d.dot(hn_l))
						if rz > max_r:
							continue
						var sx := signf(rx) if rx != 0.0 else 1.0
						var sy := signf(ry) if ry != 0.0 else 1.0
						var ax := absf(rx)
						var ay := absf(ry)
						if ax >= ay:
							rx = sx * (ax + rz * 0.85)
						else:
							ry = sy * (ay + rz * 0.85)
						var qx := t_coords[i * 2]
						var qy := t_coords[i * 2 + 1]
						var w: float
						if is_spray:
							w = _BrushMath.compute_spray_weight(rx, ry, eff_size, smooth_edge, qx, qy, spray_tick + sv_idx * 31)
						else:
							w = _BrushMath.compute_brush_weight(rx, ry, eff_size, brush_shape, smooth_edge)
						if w > 0.001:
							_paint_px_with_glow(
								td, im, iw, ih, qx, qy, c, w, is_erase, smooth_edge,
								use_pat, brush_pattern, brush_pat_scale, brush_neon, is_spray
							)
							any_pix = true

				if sv_idx == 0 and td == active_td and not is_spray:
					_paint_px_with_glow(
						td, im, iw, ih, px, py, c, 1.0, is_erase, smooth_edge,
						use_pat, brush_pattern, brush_pat_scale, brush_neon, false
					)
					any_pix = true

				if any_pix:
					td["tex_dirty"] = true
					td["modified"] = true
					td["undo_dirty"] = true
					any_touched = true
	else:
		var im_act: Image = active_td.get("img") as Image
		if im_act == null:
			return false
		var iw := im_act.get_width()
		var ih := im_act.get_height()
		var eff_size := maxi(brush_size, 4) if is_spray else brush_size
		var half_sz := int(eff_size / 2)
		var x_min := px - half_sz
		var y_min := py - half_sz
		var h_off := float(eff_size - 1) * 0.5
		for dy in range(eff_size):
			for dx in range(eff_size):
				var qx := clampi(x_min + dx, 0, iw - 1)
				var qy := clampi(y_min + dy, 0, ih - 1)
				var w: float
				if is_spray:
					w = _BrushMath.compute_spray_weight(float(dx) - h_off, float(dy) - h_off, eff_size, smooth_edge, qx, qy, spray_tick)
				elif not smooth_edge:
					w = 1.0 if _BrushMath.is_pixel_in_brush(dx, dy, eff_size, brush_shape) else 0.0
				else:
					w = _BrushMath.compute_brush_weight(float(dx) - h_off, float(dy) - h_off, eff_size, brush_shape, true)
				if w > 0.001:
					_paint_px_with_glow(
						active_td, im_act, iw, ih, qx, qy, c, w, is_erase, smooth_edge,
						use_pat, brush_pattern, brush_pat_scale, brush_neon, is_spray
					)
		active_td["tex_dirty"] = true
		active_td["modified"] = true
		active_td["undo_dirty"] = true
		any_touched = true

	return any_touched


# ==============================================================================
# Быстрая заливка (Flood Fill) через PackedByteArray (0 перетеканий между гранями)
# ==============================================================================

static func _flood_fill_single_target(
	td: Dictionary,
	seed_px: int,
	seed_py: int,
	fill_col: Color,
	tolerance: float,
	brush_neon: bool,
	seen: PackedByteArray
) -> bool:
	var im := td.get("img") as Image
	if im == null:
		return false
	var iw := im.get_width()
	var ih := im.get_height()
	if seed_px < 0 or seed_px >= iw or seed_py < 0 or seed_py >= ih:
		return false
	var total := iw * ih
	if seen.size() != total:
		return false
	var start_idx := seed_py * iw + seed_px
	if seen[start_idx] != 0:
		return false

	var valid_mask := get_texel_valid_mask(td)
	var has_mask := valid_mask.size() == total
	if has_mask and valid_mask[start_idx] == 0:
		return false

	var data: PackedByteArray = im.get_data()
	if data.size() != total * 4:
		return false

	var s_off := start_idx * 4
	var sr := int(data[s_off])
	var sg := int(data[s_off + 1])
	var sb := int(data[s_off + 2])
	var sa := int(data[s_off + 3])
	var tol_b := clampi(int(round(clampf(tolerance, 0.0, 1.0) * 255.0)), 0, 255)
	var start_transparent := sa < 8

	var fr := clampi(int(round(fill_col.r * 255.0)), 0, 255)
	var fg := clampi(int(round(fill_col.g * 255.0)), 0, 255)
	var fb := clampi(int(round(fill_col.b * 255.0)), 0, 255)
	var fa := clampi(int(round(fill_col.a * 255.0)), 0, 255)
	var is_erase := fa <= 2
	if is_erase and start_transparent and not bool(td.get("has_neon", false)):
		return false

	var use_glow := brush_neon or bool(td.get("has_neon", false))
	var gim: Image = null
	var glow_data := PackedByteArray()
	var gw := 0
	var gh := 0
	if use_glow:
		gim = ensure_glow_image(td) if brush_neon else (td.get("glow_img") as Image)
		if gim != null:
			gw = gim.get_width()
			gh = gim.get_height()
			glow_data = gim.get_data()

	var queue := PackedInt32Array()
	queue.resize(total)
	var head := 0
	var tail := 0
	queue[tail] = start_idx
	tail += 1
	seen[start_idx] = 1

	var changed_count := 0
	while head < tail:
		var idx := queue[head]
		head += 1
		var off := idx * 4
		if is_erase:
			data[off] = 0
			data[off + 1] = 0
			data[off + 2] = 0
			data[off + 3] = 0
		else:
			data[off] = fr
			data[off + 1] = fg
			data[off + 2] = fb
			data[off + 3] = fa
		var px := idx % iw
		var py := int(idx / iw)
		if gim != null:
			_stamp_glow_byte(glow_data, gw, gh, iw, ih, px, py, 1.0, brush_neon, is_erase)
		changed_count += 1

		# 4 соседа без аллокаций массива
		if px > 0:
			var ni := idx - 1
			if seen[ni] == 0 and (not has_mask or valid_mask[ni] != 0):
				var noff := ni * 4
				var na := int(data[noff + 3])
				var match_ok := (na <= maxi(8, tol_b)) if start_transparent else (
					absi(int(data[noff]) - sr) <= tol_b and
					absi(int(data[noff + 1]) - sg) <= tol_b and
					absi(int(data[noff + 2]) - sb) <= tol_b and
					absi(na - sa) <= tol_b
				)
				if match_ok:
					seen[ni] = 1
					queue[tail] = ni
					tail += 1
		if px + 1 < iw:
			var ni := idx + 1
			if seen[ni] == 0 and (not has_mask or valid_mask[ni] != 0):
				var noff := ni * 4
				var na := int(data[noff + 3])
				var match_ok := (na <= maxi(8, tol_b)) if start_transparent else (
					absi(int(data[noff]) - sr) <= tol_b and
					absi(int(data[noff + 1]) - sg) <= tol_b and
					absi(int(data[noff + 2]) - sb) <= tol_b and
					absi(na - sa) <= tol_b
				)
				if match_ok:
					seen[ni] = 1
					queue[tail] = ni
					tail += 1
		if py > 0:
			var ni := idx - iw
			if seen[ni] == 0 and (not has_mask or valid_mask[ni] != 0):
				var noff := ni * 4
				var na := int(data[noff + 3])
				var match_ok := (na <= maxi(8, tol_b)) if start_transparent else (
					absi(int(data[noff]) - sr) <= tol_b and
					absi(int(data[noff + 1]) - sg) <= tol_b and
					absi(int(data[noff + 2]) - sb) <= tol_b and
					absi(na - sa) <= tol_b
				)
				if match_ok:
					seen[ni] = 1
					queue[tail] = ni
					tail += 1
		if py + 1 < ih:
			var ni := idx + iw
			if seen[ni] == 0 and (not has_mask or valid_mask[ni] != 0):
				var noff := ni * 4
				var na := int(data[noff + 3])
				var match_ok := (na <= maxi(8, tol_b)) if start_transparent else (
					absi(int(data[noff]) - sr) <= tol_b and
					absi(int(data[noff + 1]) - sg) <= tol_b and
					absi(int(data[noff + 2]) - sb) <= tol_b and
					absi(na - sa) <= tol_b
				)
				if match_ok:
					seen[ni] = 1
					queue[tail] = ni
					tail += 1

	if changed_count <= 0:
		return false
	im.set_data(iw, ih, false, Image.FORMAT_RGBA8, data)
	td["tex_dirty"] = true
	td["modified"] = true
	td["undo_dirty"] = true
	if gim != null and glow_data.size() == gw * gh:
		gim.set_data(gw, gh, false, Image.FORMAT_R8, glow_data)
		if brush_neon and not is_erase:
			td["has_neon"] = true
		td["glow_dirty"] = true
		td["glow_undo_dirty"] = true
	return true


static func apply_flood_fill(
	targets: Array[Dictionary],
	active_idx: int,
	px: int,
	py: int,
	fill_col: Color,
	tolerance: float,
	brush_neon: bool,
	hover_has_3d: bool,
	hover_pos_3d: Vector3,
	hover_nrm_3d: Vector3,
	sym_x: bool = false,
	sym_y: bool = false,
	sym_z: bool = false,
	sym_center: Vector3 = Vector3.ZERO
) -> bool:
	if active_idx < 0 or active_idx >= targets.size():
		return false
	var seen_by_target: Array[PackedByteArray] = []
	for td in targets:
		var im := td.get("img") as Image
		var sb := PackedByteArray()
		if im != null:
			sb.resize(im.get_width() * im.get_height())
			sb.fill(0)
		seen_by_target.append(sb)

	var any_ok := _flood_fill_single_target(targets[active_idx], px, py, fill_col, tolerance, brush_neon, seen_by_target[active_idx])
	var sym_signs := build_symmetry_signs(sym_x, sym_y, sym_z)
	if sym_signs.size() > 1 and hover_has_3d:
		var active_td: Dictionary = targets[active_idx]
		var active_mi := active_td.get("mesh_instance") as MeshInstance3D
		if active_mi != null:
			var hpos_piv: Vector3 = active_mi.transform * hover_pos_3d
			var hn_piv: Vector3 = (active_mi.transform.basis * hover_nrm_3d).normalized()
			for sv_idx in range(1, sym_signs.size()):
				var sv := sym_signs[sv_idx]
				var mpos_piv := (hpos_piv - sym_center) * sv + sym_center
				var mn_piv := (hn_piv * sv).normalized()
				for ti in range(targets.size()):
					var td := targets[ti]
					var mi := td.get("mesh_instance") as MeshInstance3D
					if mi == null:
						continue
					var p_inv := _get_cached_inv_xf(td, mi)
					var mpos_l := p_inv * mpos_piv
					var m_aabb: AABB = td.get("mesh_aabb", AABB())
					if m_aabb.size.length_squared() > 1e-6 and not m_aabb.grow(0.25).has_point(mpos_l):
						continue
					var mn_l := (p_inv.basis * mn_piv).normalized()
					var mpx := find_nearest_texel_px(td, mpos_l, mn_l)
					if mpx.x >= 0 and mpx.y >= 0:
						if _flood_fill_single_target(td, mpx.x, mpx.y, fill_col, tolerance, brush_neon, seen_by_target[ti]):
							any_ok = true
	return any_ok


# ==============================================================================
# Градиент по грани (с поддержкой живого превью, симметрии и неона)
# ==============================================================================

static func _restore_preview_untouched(targets: Array[Dictionary], base_snapshots: Array, base_glow_snapshots: Array) -> void:
	if base_snapshots.size() != targets.size():
		return
	for ti in range(targets.size()):
		var td := targets[ti]
		if not bool(td.get("_preview_touched", false)):
			continue
		var base_im = base_snapshots[ti]
		var im := td.get("img") as Image
		if base_im is Image and im != null:
			im.copy_from(base_im as Image)
			td["tex_dirty"] = true
		if base_glow_snapshots.size() == targets.size():
			var bg = base_glow_snapshots[ti]
			var gim := td.get("glow_img") as Image
			if bg is Image:
				if gim == null:
					gim = ensure_glow_image(td)
				gim.copy_from(bg as Image)
				td["glow_dirty"] = true
				td["has_neon"] = true
			elif gim != null:
				gim.fill(Color(0.0, 0.0, 0.0, 1.0))
				td["glow_dirty"] = true
				td["has_neon"] = false
		td["_preview_touched"] = false


static func apply_gradient(
	targets: Array[Dictionary],
	start_pivot: Vector3,
	end_pivot: Vector3,
	nrm_pivot: Vector3,
	col_start: Color,
	col_end: Color,
	brush_neon: bool,
	sym_x: bool = false,
	sym_y: bool = false,
	sym_z: bool = false,
	sym_center: Vector3 = Vector3.ZERO,
	base_snapshots: Array = [],
	base_glow_snapshots: Array = []
) -> bool:
	var has_base := base_snapshots.size() == targets.size()
	if has_base:
		_restore_preview_untouched(targets, base_snapshots, base_glow_snapshots)
	var sym_signs := build_symmetry_signs(sym_x, sym_y, sym_z)
	var any_touched := false

	for ti in range(targets.size()):
		var td := targets[ti]
		var t_pos: PackedVector3Array = td.get("texel_pos", PackedVector3Array())
		if t_pos.is_empty():
			continue
		var im := td.get("img") as Image
		if im == null:
			continue
		var iw := im.get_width()
		var ih := im.get_height()
		var base_im: Image = (base_snapshots[ti] as Image) if (has_base and base_snapshots[ti] is Image) else im
		var data := base_im.get_data()
		if data.size() != iw * ih * 4:
			continue

		var use_glow := brush_neon or bool(td.get("has_neon", false)) or (base_glow_snapshots.size() == targets.size() and base_glow_snapshots[ti] is Image)
		var gim: Image = null
		var glow_data := PackedByteArray()
		var gw := 0
		var gh := 0
		if use_glow:
			gim = ensure_glow_image(td) if brush_neon else (td.get("glow_img") as Image)
			if gim != null:
				gw = gim.get_width()
				gh = gim.get_height()
				if base_glow_snapshots.size() == targets.size() and base_glow_snapshots[ti] is Image:
					glow_data = (base_glow_snapshots[ti] as Image).get_data()
				else:
					glow_data = gim.get_data()

		var mi := td.get("mesh_instance") as MeshInstance3D
		if mi == null:
			continue
		var p_inv := _get_cached_inv_xf(td, mi)
		var t_nrm: PackedVector3Array = td["texel_nrm"]
		var t_coords: PackedInt32Array = td["texel_coords"]
		var count := t_pos.size()
		var touched_target := false

		for sv in sym_signs:
			var a_piv := (start_pivot - sym_center) * sv + sym_center
			var b_piv := (end_pivot - sym_center) * sv + sym_center
			var n_piv := (nrm_pivot * sv).normalized()
			var a_l := p_inv * a_piv
			var b_l := p_inv * b_piv
			var n_l := (p_inv.basis * n_piv).normalized()
			var ab_l := b_l - a_l
			var ab_l2 := maxf(ab_l.length_squared(), 1e-6)

			for i in range(count):
				if t_nrm[i].dot(n_l) < 0.55:
					continue
				var p3 := t_pos[i]
				if absf((p3 - a_l).dot(n_l)) > 0.18:
					continue
				var t := clampf((p3 - a_l).dot(ab_l) / ab_l2, 0.0, 1.0)
				var col := col_start.lerp(col_end, t)
				if col.a <= 0.002:
					continue
				var px := t_coords[i * 2]
				var py := t_coords[i * 2 + 1]
				if px < 0 or px >= iw or py < 0 or py >= ih:
					continue
				var idx := py * iw + px
				_blend_pixel_rgba8_byte(data, idx, col.r, col.g, col.b, col.a)
				if gim != null:
					_stamp_glow_byte(glow_data, gw, gh, iw, ih, px, py, col.a, brush_neon, false)
				touched_target = true

		if touched_target:
			im.set_data(iw, ih, false, Image.FORMAT_RGBA8, data)
			td["tex_dirty"] = true
			td["modified"] = true
			td["undo_dirty"] = true
			if has_base:
				td["_preview_touched"] = true
			if gim != null and glow_data.size() == gw * gh:
				gim.set_data(gw, gh, false, Image.FORMAT_R8, glow_data)
				if brush_neon:
					td["has_neon"] = true
				td["glow_dirty"] = true
				td["glow_undo_dirty"] = true
			any_touched = true

	return any_touched


# ==============================================================================
# Фигуры на грани: Линия (с 15°/45°), Прямоугольник, Круг (PackedByteArray + grid)
# ==============================================================================

static func apply_shape(
	targets: Array[Dictionary],
	shape_kind: int,
	start_pivot: Vector3,
	end_pivot: Vector3,
	nrm_pivot: Vector3,
	tan_pivot: Vector3,
	bitan_pivot: Vector3,
	col: Color,
	line_width_px: int,
	filled: bool,
	smooth_edge: bool,
	snap_angle_or_square: bool,
	brush_neon: bool,
	sym_x: bool = false,
	sym_y: bool = false,
	sym_z: bool = false,
	sym_center: Vector3 = Vector3.ZERO,
	base_snapshots: Array = [],
	base_glow_snapshots: Array = []
) -> bool:
	if col.a <= 0.002:
		return false
	var has_base := base_snapshots.size() == targets.size()
	if has_base:
		_restore_preview_untouched(targets, base_snapshots, base_glow_snapshots)

	var eff_end_pivot := end_pivot
	if snap_angle_or_square:
		var delta := end_pivot - start_pivot
		var du := delta.dot(tan_pivot)
		var dv := delta.dot(bitan_pivot)
		if shape_kind == SHAPE_LINE:
			var sn := _BrushMath.snap_2d_angle_15(Vector2(du, dv))
			eff_end_pivot = start_pivot + tan_pivot * sn.x + bitan_pivot * sn.y
		elif shape_kind == SHAPE_RECT:
			var m := maxf(absf(du), absf(dv))
			var su := 1.0 if du >= 0.0 else -1.0
			var sv_dir := 1.0 if dv >= 0.0 else -1.0
			eff_end_pivot = start_pivot + tan_pivot * (su * m) + bitan_pivot * (sv_dir * m)

	var sym_signs := build_symmetry_signs(sym_x, sym_y, sym_z)
	var half_lw := maxf(float(line_width_px) * 0.5, 0.55)
	var any_touched := false

	for ti in range(targets.size()):
		var td := targets[ti]
		var t_pos: PackedVector3Array = td.get("texel_pos", PackedVector3Array())
		if t_pos.is_empty():
			continue
		var im := td.get("img") as Image
		if im == null:
			continue
		var iw := im.get_width()
		var ih := im.get_height()
		var base_im: Image = (base_snapshots[ti] as Image) if (has_base and base_snapshots[ti] is Image) else im
		var data := base_im.get_data()
		if data.size() != iw * ih * 4:
			continue

		var use_glow := brush_neon or bool(td.get("has_neon", false)) or (base_glow_snapshots.size() == targets.size() and base_glow_snapshots[ti] is Image)
		var gim: Image = null
		var glow_data := PackedByteArray()
		var gw := 0
		var gh := 0
		if use_glow:
			gim = ensure_glow_image(td) if brush_neon else (td.get("glow_img") as Image)
			if gim != null:
				gw = gim.get_width()
				gh = gim.get_height()
				if base_glow_snapshots.size() == targets.size() and base_glow_snapshots[ti] is Image:
					glow_data = (base_glow_snapshots[ti] as Image).get_data()
				else:
					glow_data = gim.get_data()

		var mi := td.get("mesh_instance") as MeshInstance3D
		if mi == null:
			continue
		var p_inv := _get_cached_inv_xf(td, mi)
		var t_dens := maxf(float(td.get("density", _GameRules.PIXEL_DENSITY)), 1.0)
		var pad_world := (half_lw + 2.5) / t_dens + 0.14
		var t_nrm: PackedVector3Array = td["texel_nrm"]
		var t_coords: PackedInt32Array = td["texel_coords"]
		var t_grid: Dictionary = td.get("texel_grid", {})
		var cell_sz := float(td.get("texel_cell_size", 0.0))
		var m_aabb: AABB = td.get("mesh_aabb", AABB())
		var touched_target := false

		for sv in sym_signs:
			var s_piv := (start_pivot - sym_center) * sv + sym_center
			var e_piv := (eff_end_pivot - sym_center) * sv + sym_center
			var n_piv := (nrm_pivot * sv).normalized()
			var t_piv := (tan_pivot * sv).normalized()
			var b_piv := (bitan_pivot * sv).normalized()

			var s_l := p_inv * s_piv
			var e_l := p_inv * e_piv
			var n_l := (p_inv.basis * n_piv).normalized()
			var t_l := (p_inv.basis * t_piv).normalized()
			var b_l := (p_inv.basis * b_piv).normalized()

			var end_2d_px := Vector2((e_l - s_l).dot(t_l) * t_dens, (e_l - s_l).dot(b_l) * t_dens)
			var rect_ctr := end_2d_px * 0.5
			var rect_half := Vector2(absf(end_2d_px.x) * 0.5, absf(end_2d_px.y) * 0.5)
			var circ_r := end_2d_px.length()

			var shape_bb := AABB(s_l, Vector3.ZERO).expand(e_l)
			if shape_kind == SHAPE_RECT:
				var du_w := (e_l - s_l).dot(t_l)
				var dv_w := (e_l - s_l).dot(b_l)
				shape_bb = shape_bb.expand(s_l + t_l * du_w).expand(s_l + b_l * dv_w)
			elif shape_kind == SHAPE_CIRCLE:
				var r_w := s_l.distance_to(e_l)
				shape_bb = AABB(s_l - Vector3(r_w, r_w, r_w), Vector3(r_w * 2.0, r_w * 2.0, r_w * 2.0))
			shape_bb = shape_bb.grow(pad_world)
			if m_aabb.size.length_squared() > 1e-6 and not m_aabb.intersects(shape_bb):
				continue

			var bb_min := shape_bb.position
			var bb_max := shape_bb.position + shape_bb.size
			var plane_tol := maxf(0.22, pad_world)

			if not t_grid.is_empty() and cell_sz > 0.001:
				var min_cx := floori(bb_min.x / cell_sz)
				var max_cx := floori(bb_max.x / cell_sz)
				var min_cy := floori(bb_min.y / cell_sz)
				var max_cy := floori(bb_max.y / cell_sz)
				var min_cz := floori(bb_min.z / cell_sz)
				var max_cz := floori(bb_max.z / cell_sz)

				for cz in range(min_cz, max_cz + 1):
					for cy in range(min_cy, max_cy + 1):
						for cx in range(min_cx, max_cx + 1):
							var ckey := Vector3i(cx, cy, cz)
							if not t_grid.has(ckey):
								continue
							var cell_indices: PackedInt32Array = t_grid[ckey]
							for i in cell_indices:
								var p3 := t_pos[i]
								if p3.x < bb_min.x or p3.x > bb_max.x or p3.y < bb_min.y or p3.y > bb_max.y or p3.z < bb_min.z or p3.z > bb_max.z:
									continue
								if t_nrm[i].dot(n_l) < 0.25:
									continue
								if absf((p3 - s_l).dot(n_l)) > plane_tol:
									continue
								var d_px := (p3 - s_l) * t_dens
								var u := d_px.dot(t_l)
								var v := d_px.dot(b_l)
								var sdf := 9999.0
								if shape_kind == SHAPE_LINE:
									sdf = _BrushMath.dist_point_to_segment_2d(Vector2(u, v), Vector2.ZERO, end_2d_px) - half_lw
								elif shape_kind == SHAPE_RECT:
									var q := Vector2(absf(u - rect_ctr.x), absf(v - rect_ctr.y)) - rect_half
									var d_box := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)
									sdf = d_box if filled else (absf(d_box) - half_lw)
								elif shape_kind == SHAPE_CIRCLE:
									var d_circ := Vector2(u, v).length() - circ_r
									sdf = d_circ if filled else (absf(d_circ) - half_lw)
								var w := 0.0
								if smooth_edge:
									var t_w := clampf(0.6 - sdf / 1.25, 0.0, 1.0)
									w = t_w * t_w * (3.0 - 2.0 * t_w)
								else:
									w = 1.0 if sdf <= 0.1 else 0.0
								if w > 0.001:
									var px := t_coords[i * 2]
									var py := t_coords[i * 2 + 1]
									if px >= 0 and px < iw and py >= 0 and py < ih:
										_blend_pixel_rgba8_byte(data, py * iw + px, col.r, col.g, col.b, col.a * w)
										if gim != null:
											_stamp_glow_byte(glow_data, gw, gh, iw, ih, px, py, col.a * w, brush_neon, false)
										touched_target = true
			else:
				var count := t_pos.size()
				for i in range(count):
					var p3 := t_pos[i]
					if p3.x < bb_min.x or p3.x > bb_max.x or p3.y < bb_min.y or p3.y > bb_max.y or p3.z < bb_min.z or p3.z > bb_max.z:
						continue
					if t_nrm[i].dot(n_l) < 0.25:
						continue
					if absf((p3 - s_l).dot(n_l)) > plane_tol:
						continue
					var d_px := (p3 - s_l) * t_dens
					var u := d_px.dot(t_l)
					var v := d_px.dot(b_l)
					var sdf := 9999.0
					if shape_kind == SHAPE_LINE:
						sdf = _BrushMath.dist_point_to_segment_2d(Vector2(u, v), Vector2.ZERO, end_2d_px) - half_lw
					elif shape_kind == SHAPE_RECT:
						var q := Vector2(absf(u - rect_ctr.x), absf(v - rect_ctr.y)) - rect_half
						var d_box := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)
						sdf = d_box if filled else (absf(d_box) - half_lw)
					elif shape_kind == SHAPE_CIRCLE:
						var d_circ := Vector2(u, v).length() - circ_r
						sdf = d_circ if filled else (absf(d_circ) - half_lw)
					var w := 0.0
					if smooth_edge:
						var t_w := clampf(0.6 - sdf / 1.25, 0.0, 1.0)
						w = t_w * t_w * (3.0 - 2.0 * t_w)
					else:
						w = 1.0 if sdf <= 0.1 else 0.0
					if w > 0.001:
						var px := t_coords[i * 2]
						var py := t_coords[i * 2 + 1]
						if px >= 0 and px < iw and py >= 0 and py < ih:
							_blend_pixel_rgba8_byte(data, py * iw + px, col.r, col.g, col.b, col.a * w)
							if gim != null:
								_stamp_glow_byte(glow_data, gw, gh, iw, ih, px, py, col.a * w, brush_neon, false)
							touched_target = true

		if touched_target:
			im.set_data(iw, ih, false, Image.FORMAT_RGBA8, data)
			td["tex_dirty"] = true
			td["modified"] = true
			td["undo_dirty"] = true
			if has_base:
				td["_preview_touched"] = true
			if gim != null and glow_data.size() == gw * gh:
				gim.set_data(gw, gh, false, Image.FORMAT_R8, glow_data)
				if brush_neon:
					td["has_neon"] = true
				td["glow_dirty"] = true
				td["glow_undo_dirty"] = true
			any_touched = true

	return any_touched


static func _copy_image_resized(src: Image, dst: Image) -> void:
	if src == null or dst == null:
		return
	if src.get_size() == dst.get_size() and src.get_format() == dst.get_format():
		dst.copy_from(src)
		return
	var tmp: Image = src.duplicate() as Image
	if tmp.get_format() != dst.get_format():
		tmp.convert(dst.get_format())
	if tmp.get_size() != dst.get_size():
		tmp.resize(dst.get_width(), dst.get_height(), Image.INTERPOLATE_BILINEAR)
	dst.copy_from(tmp)


static func restore_snapshots(targets: Array[Dictionary], base_imgs: Array, base_glows: Array) -> void:
	var n := mini(targets.size(), base_imgs.size())
	for ti in range(n):
		var td := targets[ti]
		var bi = base_imgs[ti]
		var im := td.get("img") as Image
		if bi is Image and im != null:
			_copy_image_resized(bi as Image, im)
			td["tex_dirty"] = true
		if ti < base_glows.size():
			var bg = base_glows[ti]
			var gim := td.get("glow_img") as Image
			if bg is Image:
				if gim == null:
					gim = ensure_glow_image(td)
				_copy_image_resized(bg as Image, gim)
				td["glow_dirty"] = true
				td["has_neon"] = true
			elif gim != null:
				gim.fill(Color(0.0, 0.0, 0.0, 1.0))
				td["glow_dirty"] = true
				td["has_neon"] = false
		td["_preview_touched"] = false
	flush_dirty_textures(targets)


# ==============================================================================
# Батчинг tex.update() и Copy-on-Write Undo/Redo (Краска + Неон-маска)
# ==============================================================================

static func flush_dirty_textures(targets: Array[Dictionary]) -> int:
	var updated := 0
	for td in targets:
		if bool(td.get("tex_dirty", false)):
			var tex: ImageTexture = td.get("tex") as ImageTexture
			var im: Image = td.get("img") as Image
			if tex != null and im != null:
				tex.update(im)
				updated += 1
			td["tex_dirty"] = false
		if bool(td.get("glow_dirty", false)):
			var gim: Image = td.get("glow_img") as Image
			if gim != null:
				var gtex := ensure_glow_texture(td)
				if gtex != null:
					gtex.update(gim)
					updated += 1
			td["glow_dirty"] = false
	return updated


static func _capture_cow_step(targets: Array[Dictionary]) -> Array:
	var step: Array = []
	for td in targets:
		var im: Image = td.get("img") as Image
		if im == null:
			step.append(null)
			continue
		var last_snap: Image = td.get("last_snapshot") as Image
		if last_snap != null and not bool(td.get("undo_dirty", true)):
			step.append(last_snap)
		else:
			var snap := im.duplicate() as Image
			td["last_snapshot"] = snap
			td["undo_dirty"] = false
			step.append(snap)
	return step


static func _capture_glow_cow_step(targets: Array[Dictionary]) -> Array:
	var step: Array = []
	for td in targets:
		var gim: Image = td.get("glow_img") as Image
		if gim == null or not bool(td.get("has_neon", false)):
			step.append(null)
			continue
		var last_gsnap: Image = td.get("last_glow_snapshot") as Image
		if last_gsnap != null and not bool(td.get("glow_undo_dirty", true)):
			step.append(last_gsnap)
		else:
			var snap := gim.duplicate() as Image
			td["last_glow_snapshot"] = snap
			td["glow_undo_dirty"] = false
			step.append(snap)
	return step


static func push_undo_step(
	targets: Array[Dictionary],
	undo_stack: Array,
	redo_stack: Array,
	max_undo: int,
	glow_stacks: Dictionary = {}
) -> void:
	undo_stack.append(_capture_cow_step(targets))
	if undo_stack.size() > max_undo:
		undo_stack.pop_front()
	redo_stack.clear()
	if not glow_stacks.is_empty():
		var g_undo: Array = glow_stacks.get("undo", [])
		var g_redo: Array = glow_stacks.get("redo", [])
		g_undo.append(_capture_glow_cow_step(targets))
		if g_undo.size() > max_undo:
			g_undo.pop_front()
		g_redo.clear()


static func apply_history_step(
	targets: Array[Dictionary],
	from_stack: Array,
	to_stack: Array,
	glow_stacks: Dictionary = {}
) -> bool:
	if from_stack.is_empty():
		return false
	to_stack.append(_capture_cow_step(targets))
	var step: Array = from_stack.pop_back()
	var n := mini(targets.size(), step.size())
	for i in range(n):
		var snap = step[i]
		if not (snap is Image):
			continue
		var snap_im := snap as Image
		var td: Dictionary = targets[i]
		var cur_snap: Image = td.get("last_snapshot") as Image
		if snap_im == cur_snap and not bool(td.get("undo_dirty", false)):
			continue
		var im: Image = td.get("img") as Image
		var size_changed := (im != null and snap_im.get_size() != im.get_size())
		if im != null:
			_copy_image_resized(snap_im, im)
		else:
			td["img"] = snap_im.duplicate() as Image
		td["pad_dirty"] = size_changed
		td["last_snapshot"] = snap_im
		td["undo_dirty"] = false
		td["tex_dirty"] = true
		td["modified"] = true

	if not glow_stacks.is_empty():
		var g_from: Array = glow_stacks.get("from", [])
		var g_to: Array = glow_stacks.get("to", [])
		if not g_from.is_empty():
			g_to.append(_capture_glow_cow_step(targets))
			var gstep: Array = g_from.pop_back()
			var gn := mini(targets.size(), gstep.size())
			for i in range(gn):
				var gsnap = gstep[i]
				var td: Dictionary = targets[i]
				if gsnap is Image:
					var gsnap_im := gsnap as Image
					var gim := td.get("glow_img") as Image
					if gim == null:
						gim = ensure_glow_image(td)
					_copy_image_resized(gsnap_im, gim)
					td["last_glow_snapshot"] = gsnap_im
					td["glow_undo_dirty"] = false
					td["has_neon"] = true
					td["glow_dirty"] = true
				else:
					var gim := td.get("glow_img") as Image
					if gim != null and bool(td.get("has_neon", false)):
						gim.fill(Color(0.0, 0.0, 0.0, 1.0))
						td["glow_dirty"] = true
					td["last_glow_snapshot"] = null
					td["glow_undo_dirty"] = false
					td["has_neon"] = false

	flush_dirty_textures(targets)
	return true
