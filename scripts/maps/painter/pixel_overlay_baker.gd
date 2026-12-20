class_name PixelOverlayBaker
extends RefCounted

# ==============================================================================
# PixelOverlayBaker: быстрое запекание наложенного изображения в RGBA8-пиксели
# (через прямой доступ к PackedByteArray и пропуск окклюзии для выпуклых форм).
# ==============================================================================

const _MeshUnwrap = preload("res://scripts/maps/painter/pixel_mesh_unwrap.gd")
const _GameRules = preload("res://autoload/game_rules.gd")

const OVERLAY_FACING_MIN := 0.05
const OVERLAY_FACING_FADE := 0.3
const OVERLAY_OCCLUSION_EPS := 0.003

const WRAP_CYLINDER_TYPES: Array[String] = ["cylinder", "column", "disc", "stick", "prism", "hexcol", "pentcol", "octcol", "cone", "frustum", "pyramid"]
const WRAP_SPHERE_TYPES: Array[String] = ["sphere", "hemisphere", "capsule", "octa", "diamond"]
const CONVEX_TYPES: Array[String] = [
	"block", "slab", "wall", "beam", "pillar", "tile", "cube",
	"cylinder", "column", "disc", "stick", "prism", "hexcol", "pentcol", "octcol",
	"cone", "frustum", "pyramid", "sphere", "hemisphere", "capsule", "octa", "diamond"
]


static func is_target_wrappable(td: Dictionary) -> bool:
	var obj: Dictionary = td.get("obj", {})
	if obj.has("deformed"):
		return false
	if bool(td.get("is_box", false)):
		return true
	var ty := str(td.get("type", obj.get("type", "")))
	if _MeshUnwrap.is_box_type(ty):
		return true
	return (ty in WRAP_CYLINDER_TYPES) or (ty in WRAP_SPHERE_TYPES)


static func is_target_smooth_wrappable(td: Dictionary) -> bool:
	if not is_target_wrappable(td):
		return false
	if bool(td.get("is_box", false)):
		return false
	var obj: Dictionary = td.get("obj", {})
	var ty := str(td.get("type", obj.get("type", "")))
	return not _MeshUnwrap.is_box_type(ty)


static func find_affected_targets(targets: Array[Dictionary], state: Dictionary) -> Array[int]:
	var out: Array[int] = []
	if targets.is_empty():
		return out
	if targets.size() == 1 or bool(state.get("tile", false)):
		for i in range(targets.size()):
			out.append(i)
		return out

	var overlay_mode: int = int(state.get("mode", 0))
	var pos_pivot: Vector3 = state.get("pos", Vector3.ZERO)
	var dir_pivot: Vector3 = state.get("dir", Vector3.FORWARD)
	var right_base: Vector3 = state.get("right", Vector3.RIGHT)
	var up_base: Vector3 = state.get("up", Vector3.UP)
	var base_size: Vector2 = state.get("base_size", Vector2(2.0, 2.0))
	var offset: Vector2 = state.get("offset", Vector2.ZERO)
	var scale_all: float = float(state.get("scale_all", 1.0))
	var scale_x: float = float(state.get("scale_x", 1.0))
	var scale_y: float = float(state.get("scale_y", 1.0))
	var rot_deg: float = float(state.get("rot", 0.0))

	var eff_w := maxf(0.001, base_size.x * scale_all * scale_x)
	var eff_h := maxf(0.001, base_size.y * scale_all * scale_y)
	var rot_rad := deg_to_rad(rot_deg)
	var right_axis := right_base.rotated(dir_pivot, rot_rad).normalized()
	var up_axis := up_base.rotated(dir_pivot, rot_rad).normalized()
	var ctr_pivot := pos_pivot + right_axis * offset.x + up_axis * offset.y

	for i in range(targets.size()):
		var td: Dictionary = targets[i]
		var mi: MeshInstance3D = td.get("mesh_instance") as MeshInstance3D
		if mi == null:
			continue
		var aabb: AABB = td.get("mesh_aabb", AABB())
		if aabb.size.length_squared() < 1e-6 and mi.mesh != null:
			aabb = mi.mesh.get_aabb()
		if aabb.size.length_squared() < 1e-6:
			out.append(i)
			continue

		var xf: Transform3D = mi.transform
		var p_min := Vector3(INF, INF, INF)
		var p_max := Vector3(-INF, -INF, -INF)
		var min_x := INF
		var max_x := -INF
		var min_y := INF
		var max_y := -INF
		for ci in range(8):
			var corner_l := Vector3(
				aabb.position.x + (aabb.size.x if (ci & 1) != 0 else 0.0),
				aabb.position.y + (aabb.size.y if (ci & 2) != 0 else 0.0),
				aabb.position.z + (aabb.size.z if (ci & 4) != 0 else 0.0)
			)
			var cp: Vector3 = xf * corner_l
			p_min = p_min.min(cp)
			p_max = p_max.max(cp)
			var d := cp - ctr_pivot
			var px := d.dot(right_axis)
			var py := d.dot(up_axis)
			min_x = minf(min_x, px)
			max_x = maxf(max_x, px)
			min_y = minf(min_y, py)
			max_y = maxf(max_y, py)

		if overlay_mode == 1 and is_target_wrappable(td):
			var closest := ctr_pivot.clamp(p_min, p_max)
			var max_reach := maxf(eff_w, eff_h) * 0.75 + (p_max - p_min).length() * 0.5
			if ctr_pivot.distance_to(closest) <= max_reach:
				out.append(i)
		else:
			if max_x >= -eff_w * 0.55 and min_x <= eff_w * 0.55 and max_y >= -eff_h * 0.55 and min_y <= eff_h * 0.55:
				out.append(i)
	return out


static func is_target_convex(td: Dictionary) -> bool:
	var obj: Dictionary = td.get("obj", {})
	if obj.has("deformed") or obj.has("v"):
		return false
	var ty := str(td.get("type", obj.get("type", "")))
	if ty == "carved" or ty == "":
		return false
	return ty in CONVEX_TYPES


static func project_texel_to_overlay(
	pos_l: Vector3,
	nrm_l: Vector3,
	origin_l: Vector3,
	forward_l: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	eff_w: float,
	eff_h: float,
	offset: Vector2,
	flip_x: bool,
	flip_y: bool,
	is_tile: bool
) -> Vector3:
	var facing := nrm_l.dot(-forward_l)
	if facing <= OVERLAY_FACING_MIN:
		return Vector3.ZERO
	var d := pos_l - origin_l
	var qx := d.dot(right_l)
	var qy := d.dot(up_l)
	var u := (qx - offset.x) / eff_w + 0.5
	var v := -(qy - offset.y) / eff_h + 0.5
	if flip_x:
		u = 1.0 - u
	if flip_y:
		v = 1.0 - v
	if is_tile:
		u = fposmod(u, 1.0)
		v = fposmod(v, 1.0)
	elif u < 0.0 or u >= 1.0 or v < 0.0 or v >= 1.0:
		return Vector3.ZERO
	var alpha_mult := smoothstep(OVERLAY_FACING_MIN, OVERLAY_FACING_MIN + OVERLAY_FACING_FADE, facing)
	return Vector3(u, v, alpha_mult)


static func get_target_tri_mesh(td: Dictionary) -> TriangleMesh:
	if td.has("tri_mesh"):
		return td["tri_mesh"] as TriangleMesh
	var mi: MeshInstance3D = td.get("mesh_instance") as MeshInstance3D
	var m: Mesh = mi.mesh if mi != null and mi.mesh != null else td.get("final_mesh") as Mesh
	var tm: TriangleMesh = m.generate_triangle_mesh() if m != null else null
	td["tri_mesh"] = tm
	return tm


static func compute_occlusion_cavity(tri_mesh: TriangleMesh, origin_l: Vector3, ray_dir: Vector3) -> Dictionary:
	if tri_mesh == null:
		return {}
	var surf_probe := tri_mesh.intersect_ray(origin_l + ray_dir * 0.02, -ray_dir)
	if surf_probe.is_empty():
		return {}
	if (surf_probe["position"] as Vector3).distance_squared_to(origin_l) > 0.05 * 0.05:
		return {}
	var fwd_probe := tri_mesh.intersect_ray(origin_l + ray_dir * OVERLAY_OCCLUSION_EPS, ray_dir)
	if fwd_probe.is_empty():
		return {}
	var hit_t: float = (fwd_probe["position"] as Vector3).dot(ray_dir)
	var orig_t: float = origin_l.dot(ray_dir)
	if hit_t <= orig_t + OVERLAY_OCCLUSION_EPS * 2.0:
		return {}
	var cavity_point: Vector3 = origin_l + ray_dir * ((hit_t - orig_t) * 0.5)
	return {"ceiling_t": hit_t - OVERLAY_OCCLUSION_EPS, "cavity_point": cavity_point}


static func is_texel_occluded(
	tri_mesh: TriangleMesh,
	pos_l: Vector3,
	nrm_l: Vector3,
	ray_dir: Vector3,
	cavity: Dictionary = {}
) -> bool:
	if tri_mesh == null:
		return false
	if cavity.is_empty():
		return not tri_mesh.intersect_ray(pos_l + ray_dir * OVERLAY_OCCLUSION_EPS, ray_dir).is_empty()
	var ceiling_t: float = float(cavity["ceiling_t"])
	if pos_l.dot(ray_dir) >= ceiling_t:
		return true
	var start := pos_l + nrm_l * OVERLAY_OCCLUSION_EPS
	var cavity_point: Vector3 = cavity["cavity_point"]
	var to_cav := cavity_point - start
	var dist := to_cav.length()
	if dist <= OVERLAY_OCCLUSION_EPS:
		return false
	var hit := tri_mesh.intersect_ray(start, to_cav / dist)
	if hit.is_empty():
		return false
	var max_d := dist - OVERLAY_OCCLUSION_EPS
	return (hit["position"] as Vector3).distance_squared_to(start) < max_d * max_d


static func build_overlay_mip_pyramid(src_img: Image) -> Array[Image]:
	if src_img == null or src_img.is_empty():
		return []
	var mips: Array[Image] = [src_img]
	var cur := src_img
	while cur.get_width() > 1 or cur.get_height() > 1:
		var cw := cur.get_width()
		var ch := cur.get_height()
		var next_img: Image = cur.duplicate() as Image
		if cw >= 2 and ch >= 2 and (cw % 2) == 0 and (ch % 2) == 0:
			next_img.shrink_x2()
		else:
			var nw := maxi(1, cw >> 1)
			var nh := maxi(1, ch >> 1)
			next_img.resize(nw, nh, Image.INTERPOLATE_BILINEAR)
		mips.append(next_img)
		cur = next_img
	return mips


static func select_overlay_mip_level(
	iw: int,
	ih: int,
	eff_w: float,
	eff_h: float,
	texel_density: float,
	mip_count: int,
	hd_sharp: bool = false
) -> int:
	if mip_count <= 1:
		return 0
	var dens := maxf(0.001, texel_density)
	var poster_px_w := maxf(1.0, eff_w * dens)
	var poster_px_h := maxf(1.0, eff_h * dens)
	var ratio := maxf(float(iw) / poster_px_w, float(ih) / poster_px_h)
	if ratio <= 1.0:
		return 0
	var lvl := int(floor(log(ratio) / log(2.0)))
	if hd_sharp:
		lvl -= 1
	return clampi(lvl, 0, mip_count - 1)


static func box_corner_ds_dt(pu: float, z: float, hu: float, u0: float, hv: float, v0: float, side_sign: float, sgn_v: float) -> Vector2:
	var x_edge := maxf(0.0, hu - side_sign * pu)
	var r := sqrt(x_edge * x_edge + z * z)
	var s_rel := ((z * z - x_edge * x_edge) / r) if r > 1e-6 else 0.0
	var t_rel := ((2.0 * x_edge * z) / r) if r > 1e-6 else 0.0
	return Vector2((side_sign * hu - u0) + side_sign * s_rel, (sgn_v * hv - v0) + sgn_v * t_rel)


static func sample_uv_color(
	u: float,
	v: float,
	iw: int,
	ih: int,
	sample_img: Image,
	opacity: float = 1.0,
	alpha_mult: float = 1.0
) -> Color:
	if sample_img == null or sample_img.is_empty():
		return Color(0.0, 0.0, 0.0, 0.0)
	var col := sample_img.get_pixel(clampi(int(u * float(iw)), 0, iw - 1), clampi(int(v * float(ih)), 0, ih - 1))
	if alpha_mult < 0.999:
		col.a *= alpha_mult
	if opacity < 0.99:
		col.a *= opacity
	return col


static func _ensure_rgba8(im: Image) -> Image:
	if im.get_format() == Image.FORMAT_RGBA8:
		return im
	var dup := im.duplicate() as Image
	dup.convert(Image.FORMAT_RGBA8)
	return dup


static func _blend_sample_byte(
	dst_bytes: PackedByteArray,
	tw: int,
	th: int,
	qx: int,
	qy: int,
	src_bytes: PackedByteArray,
	sw: int,
	sh: int,
	u: float,
	v: float,
	alpha_scale: float,
	direct_overwrite_opaque: bool
) -> bool:
	if qx < 0 or qx >= tw or qy < 0 or qy >= th:
		return false
	var sx := clampi(int(u * float(sw)), 0, sw - 1)
	var sy := clampi(int(v * float(sh)), 0, sh - 1)
	var s_idx := (sy * sw + sx) * 4
	var raw_sa := float(src_bytes[s_idx + 3]) * (1.0 / 255.0)
	var sa := raw_sa * alpha_scale
	if sa <= 0.01:
		return false
	var d_idx := (qy * tw + qx) * 4
	var da_b := dst_bytes[d_idx + 3]
	var sr := src_bytes[s_idx]
	var sg := src_bytes[s_idx + 1]
	var sb := src_bytes[s_idx + 2]
	var sa_b := clampi(roundi(sa * 255.0), 0, 255)
	if da_b <= 2 or (direct_overwrite_opaque and sa >= 0.99):
		dst_bytes[d_idx] = sr
		dst_bytes[d_idx + 1] = sg
		dst_bytes[d_idx + 2] = sb
		dst_bytes[d_idx + 3] = sa_b
		return true
	var da := float(da_b) * (1.0 / 255.0)
	var inv_sa := 1.0 - sa
	var out_a := da * inv_sa + sa
	var inv_out := 1.0 / maxf(out_a, 1e-6)
	var d_w := da * inv_sa
	dst_bytes[d_idx] = clampi(roundi((float(dst_bytes[d_idx]) * d_w + float(sr) * sa) * inv_out), 0, 255)
	dst_bytes[d_idx + 1] = clampi(roundi((float(dst_bytes[d_idx + 1]) * d_w + float(sg) * sa) * inv_out), 0, 255)
	dst_bytes[d_idx + 2] = clampi(roundi((float(dst_bytes[d_idx + 2]) * d_w + float(sb) * sa) * inv_out), 0, 255)
	dst_bytes[d_idx + 3] = clampi(roundi(out_a * 255.0), 0, 255)
	return true


static func _apply_wrap_q_byte(
	q: Vector2,
	offset: Vector2,
	eff_w: float,
	eff_h: float,
	flip_x: bool,
	flip_y: bool,
	is_tile: bool,
	opacity: float,
	src_bytes: PackedByteArray,
	sw: int,
	sh: int,
	dst_bytes: PackedByteArray,
	tw: int,
	th: int,
	qx: int,
	qy: int
) -> bool:
	var u := (q.x - offset.x) / eff_w + 0.5
	var v := -(q.y - offset.y) / eff_h + 0.5
	if flip_x:
		u = 1.0 - u
	if flip_y:
		v = 1.0 - v
	if is_tile:
		u = fposmod(u, 1.0)
		v = fposmod(v, 1.0)
	elif u < 0.0 or u >= 1.0 or v < 0.0 or v >= 1.0:
		return false
	return _blend_sample_byte(dst_bytes, tw, th, qx, qy, src_bytes, sw, sh, u, v, opacity, true)


static func bake_all_targets(
	targets: Array[Dictionary],
	overlay_mips: Array[Image],
	loaded_img: Image,
	state: Dictionary
) -> void:
	if loaded_img == null or targets.is_empty():
		return
	var mips := overlay_mips
	if mips.is_empty() or mips[0] != loaded_img:
		mips = build_overlay_mip_pyramid(loaded_img)

	var overlay_mode: int = int(state.get("mode", 0))
	var pos_pivot: Vector3 = state.get("pos", Vector3.ZERO)
	var dir_pivot: Vector3 = state.get("dir", Vector3.FORWARD)
	var right_base: Vector3 = state.get("right", Vector3.RIGHT)
	var up_base: Vector3 = state.get("up", Vector3.UP)
	var base_size: Vector2 = state.get("base_size", Vector2(2.0, 2.0))
	var offset: Vector2 = state.get("offset", Vector2.ZERO)
	var scale_all: float = float(state.get("scale_all", 1.0))
	var scale_x: float = float(state.get("scale_x", 1.0))
	var scale_y: float = float(state.get("scale_y", 1.0))
	var rot_deg: float = float(state.get("rot", 0.0))
	var flip_x: bool = bool(state.get("flip_x", false))
	var flip_y: bool = bool(state.get("flip_y", false))
	var opacity: float = float(state.get("opacity", 1.0))
	var is_tile: bool = bool(state.get("tile", false))

	var eff_w := maxf(0.001, base_size.x * scale_all * scale_x)
	var eff_h := maxf(0.001, base_size.y * scale_all * scale_y)
	var rot_rad := deg_to_rad(rot_deg)
	var right_axis := right_base.rotated(dir_pivot, rot_rad)
	var up_axis := up_base.rotated(dir_pivot, rot_rad)

	var iw := loaded_img.get_width()
	var ih := loaded_img.get_height()
	var defer_dilate: bool = bool(state.get("defer_dilate", false))

	for td in targets:
		td["_last_bake_changed"] = false
		var base_im: Image = td.get("base_img_before_overlay")
		var target_img: Image = td.get("img")
		if base_im == null or target_img == null:
			continue

		var mi: MeshInstance3D = td.get("mesh_instance")
		if mi == null:
			continue

		var p_pos: PackedVector3Array = td.get("texel_pos", PackedVector3Array())
		var p_nrm: PackedVector3Array = td.get("texel_nrm", PackedVector3Array())
		var p_proj_nrm: PackedVector3Array = td.get("texel_smooth_nrm", p_nrm)
		if p_proj_nrm.size() != p_pos.size():
			p_proj_nrm = p_nrm
		var p_coords: PackedInt32Array = td.get("texel_coords", PackedInt32Array())
		var count := p_pos.size()
		if count == 0 or p_nrm.size() != count or p_coords.size() < count * 2:
			target_img.copy_from(base_im)
			continue

		var t_dens: float = float(td.get("density", _GameRules.PIXEL_DENSITY))
		var hd_sharp: bool = bool(state.get("hd_sharp", false))
		var mip_lvl := select_overlay_mip_level(iw, ih, eff_w, eff_h, t_dens, mips.size(), hd_sharp)
		var sample_img := _ensure_rgba8(mips[mip_lvl])
		var sw := sample_img.get_width()
		var sh := sample_img.get_height()
		var src_bytes: PackedByteArray = sample_img.get_data()

		var base_rgba := _ensure_rgba8(base_im)
		var tw := target_img.get_width()
		var th := target_img.get_height()
		if base_rgba.get_width() != tw or base_rgba.get_height() != th:
			target_img.copy_from(base_im)
			base_rgba = _ensure_rgba8(target_img)
		var base_bytes: PackedByteArray = base_rgba.get_data()
		var dst_bytes: PackedByteArray = base_bytes.duplicate()

		var p_inv: Transform3D = mi.transform.affine_inverse()
		var origin_l: Vector3 = p_inv * pos_pivot
		var forward_l: Vector3 = (p_inv.basis * dir_pivot).normalized()
		var right_l: Vector3 = (p_inv.basis * right_axis).normalized()
		var up_l: Vector3 = (p_inv.basis * up_axis).normalized()

		if overlay_mode == 1 and is_target_wrappable(td):
			var n0 := -forward_l
			var obj: Dictionary = td.get("obj", {})
			var ty := str(td.get("type", obj.get("type", "")))
			if bool(td.get("is_box", false)) or _MeshUnwrap.is_box_type(ty):
				_bake_wrap_box(td, p_pos, p_nrm, p_coords, origin_l, n0, right_l, up_l, eff_w, eff_h, offset, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th)
			elif ty in WRAP_SPHERE_TYPES:
				var up0_l := (p_inv.basis * up_base).normalized()
				_bake_wrap_sphere(td, ty, p_pos, p_coords, origin_l, n0, right_l, up_l, up0_l, eff_w, eff_h, offset, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th)
			else:
				_bake_wrap_cylinder(td, p_pos, p_nrm, p_coords, origin_l, n0, right_l, up_l, eff_w, eff_h, offset, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th)
		else:
			var check_occ := not is_target_convex(td)
			var tri_mesh: TriangleMesh = get_target_tri_mesh(td) if check_occ else null
			var ray_dir_l: Vector3 = -forward_l
			var cavity: Dictionary = compute_occlusion_cavity(tri_mesh, origin_l, ray_dir_l) if check_occ else {}

			for i in range(count):
				var pos_i := p_pos[i]
				var proj_nrm := p_proj_nrm[i]
				var facing := proj_nrm.dot(ray_dir_l)
				if facing <= OVERLAY_FACING_MIN:
					continue
				var d := pos_i - origin_l
				var qx_f := d.dot(right_l)
				var qy_f := d.dot(up_l)
				var u := (qx_f - offset.x) / eff_w + 0.5
				var v := -(qy_f - offset.y) / eff_h + 0.5
				if flip_x:
					u = 1.0 - u
				if flip_y:
					v = 1.0 - v
				if is_tile:
					u = fposmod(u, 1.0)
					v = fposmod(v, 1.0)
				elif u < 0.0 or u >= 1.0 or v < 0.0 or v >= 1.0:
					continue
				if check_occ and is_texel_occluded(tri_mesh, pos_i, p_nrm[i], ray_dir_l, cavity):
					continue
				var alpha_mult := smoothstep(OVERLAY_FACING_MIN, OVERLAY_FACING_MIN + OVERLAY_FACING_FADE, facing)
				var qx := p_coords[i * 2]
				var qy := p_coords[i * 2 + 1]
				_blend_sample_byte(dst_bytes, tw, th, qx, qy, src_bytes, sw, sh, u, v, alpha_mult * opacity, false)

		var target_changed := (dst_bytes != base_bytes)
		td["_last_bake_changed"] = target_changed
		if not target_changed:
			continue

		if defer_dilate:
			td["pad_dirty"] = true
		else:
			var uv_mask_v = td.get("uv_mask")
			if uv_mask_v is PackedByteArray and (uv_mask_v as PackedByteArray).size() == tw * th:
				dst_bytes = _MeshUnwrap.dilate_uv_padding_bytes(dst_bytes, tw, th, uv_mask_v as PackedByteArray, 4)

		target_img.set_data(tw, th, false, Image.FORMAT_RGBA8, dst_bytes)
		var tex: ImageTexture = td.get("tex") as ImageTexture
		if tex != null:
			tex.update(target_img)


static func _bake_wrap_box(
	td: Dictionary,
	p_pos: PackedVector3Array,
	p_nrm: PackedVector3Array,
	p_coords: PackedInt32Array,
	origin_l: Vector3,
	n0: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	eff_w: float,
	eff_h: float,
	offset: Vector2,
	flip_x: bool,
	flip_y: bool,
	is_tile: bool,
	opacity: float,
	src_bytes: PackedByteArray,
	sw: int,
	sh: int,
	dst_bytes: PackedByteArray,
	tw: int,
	th: int
) -> void:
	var mi: MeshInstance3D = td.get("mesh_instance")
	var bh: Vector3 = td.get("box_half", Vector3.ZERO)
	if bh.length_squared() < 1e-6:
		var box_aabb: AABB = td.get("mesh_aabb", AABB())
		if box_aabb.size.length_squared() < 1e-6 and mi != null and mi.mesh != null:
			box_aabb = mi.mesh.get_aabb()
		bh = box_aabb.size * 0.5 if box_aabb.size.length_squared() >= 1e-6 else Vector3.ONE

	var face_axes: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	var a_n := Vector3.BACK
	var best_dot := -2.0
	for ax in face_axes:
		var d_ax := n0.dot(ax)
		if d_ax > best_dot:
			best_dot = d_ax
			a_n = ax

	var a_u: Vector3
	var a_v: Vector3
	if absf(a_n.y) < 0.5:
		a_v = Vector3.UP
		a_u = a_v.cross(a_n).normalized()
	else:
		a_u = Vector3.RIGHT
		a_v = a_n.cross(a_u).normalized()

	var hu := maxf(0.001, absf(a_u.dot(bh)))
	var hv := maxf(0.001, absf(a_v.dot(bh)))
	var hn := maxf(0.001, absf(a_n.dot(bh)))

	var u0 := clampf(origin_l.dot(a_u), -hu, hu)
	var v0 := clampf(origin_l.dot(a_v), -hv, hv)

	var ru := a_u.dot(right_l)
	var rv := a_v.dot(right_l)
	var uu := a_u.dot(up_l)
	var uv := a_v.dot(up_l)

	var perim_u := 4.0 * (hu + hn)
	var max_k := 0 if is_tile else clampi(ceili((offset.length() + 0.5 * sqrt(eff_w * eff_w + eff_h * eff_h) + 0.5 * perim_u) / maxf(0.001, perim_u)), 1, 6)

	var half_w := eff_w * 0.5
	var half_h := eff_h * 0.5
	var ds_min := INF
	var ds_max := -INF
	var dt_min := INF
	var dt_max := -INF
	var corners: Array[Vector2] = [Vector2(-half_w, -half_h), Vector2(half_w, -half_h), Vector2(half_w, half_h), Vector2(-half_w, half_h)]
	for c in corners:
		var qc := offset + c
		var dsc := qc.x * ru + qc.y * uu
		var dtc := qc.x * rv + qc.y * uv
		ds_min = minf(ds_min, dsc)
		ds_max = maxf(ds_max, dsc)
		dt_min = minf(dt_min, dtc)
		dt_max = maxf(dt_max, dtc)

	var wrap_corner_r := is_tile or (ds_max > hu - u0 + 0.01)
	var wrap_corner_l := is_tile or (ds_min < -hu - u0 - 0.01)
	var wrap_corner_t := is_tile or (dt_max > hv - v0 + 0.01)
	var wrap_corner_b := is_tile or (dt_min < -hv - v0 - 0.01)

	var count := p_pos.size()
	for i in range(count):
		var pos := p_pos[i]
		var nrm := p_nrm[i]
		var pu := clampf(pos.dot(a_u), -hu, hu)
		var pv := clampf(pos.dot(a_v), -hv, hv)
		var pn := clampf(pos.dot(a_n), -hn, hn)
		var nu := nrm.dot(a_u)
		var nv := nrm.dot(a_v)
		var nn := nrm.dot(a_n)
		var qx := p_coords[i * 2]
		var qy := p_coords[i * 2 + 1]

		if absf(nv) >= absf(nu) and absf(nv) >= absf(nn):
			var z := maxf(0.0, hn - pn)
			var sgn_v := 1.0 if nv > 0.0 else -1.0
			var corner_tb := wrap_corner_t if nv > 0.0 else wrap_corner_b
			var use_r := corner_tb and wrap_corner_r
			var use_l := corner_tb and wrap_corner_l
			var ds0: float
			var dt0: float
			if use_r and use_l:
				var p_r := box_corner_ds_dt(pu, z, hu, u0, hv, v0, 1.0, sgn_v)
				var p_l := box_corner_ds_dt(pu, z, hu, u0, hv, v0, -1.0, sgn_v)
				var w := smoothstep(-hu, hu, pu)
				ds0 = lerpf(p_l.x, p_r.x, w)
				dt0 = lerpf(p_l.y, p_r.y, w)
			elif use_r:
				var p_r := box_corner_ds_dt(pu, z, hu, u0, hv, v0, 1.0, sgn_v)
				ds0 = p_r.x
				dt0 = p_r.y
			elif use_l:
				var p_l := box_corner_ds_dt(pu, z, hu, u0, hv, v0, -1.0, sgn_v)
				ds0 = p_l.x
				dt0 = p_l.y
			else:
				ds0 = pu - u0
				dt0 = (sgn_v * hv - v0) + sgn_v * z
			var q_cap := Vector2(ds0 * ru + dt0 * rv, ds0 * uu + dt0 * uv)
			_apply_wrap_q_byte(q_cap, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy)
		else:
			var ds0: float
			var is_back := false
			if nn >= absf(nu):
				ds0 = pu - u0
			elif nu >= absf(nn):
				ds0 = (hu - u0) + (hn - pn)
			elif -nu >= absf(nn):
				ds0 = (-hu - u0) - (hn - pn)
			else:
				is_back = true
				var s_right := (hu - u0) + 2.0 * hn + (hu - pu)
				ds0 = fposmod(s_right + 0.5 * perim_u, perim_u) - 0.5 * perim_u
			var dt0 := pv - v0
			var painted := false
			for k in range(-max_k, max_k + 1):
				var dsk := ds0 + float(k) * perim_u
				var q := Vector2(dsk * ru + dt0 * rv, dsk * uu + dt0 * uv)
				if _apply_wrap_q_byte(q, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy):
					painted = true
			if is_back and not painted:
				var ds_v := pu - u0
				var dt_v_top := (hv - v0) + 2.0 * hn + (hv - pv)
				var q_top := Vector2(ds_v * ru + dt_v_top * rv, ds_v * uu + dt_v_top * uv)
				if not _apply_wrap_q_byte(q_top, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy):
					var dt_v_bot := (-hv - v0) - 2.0 * hn - (hv + pv)
					var q_bot := Vector2(ds_v * ru + dt_v_bot * rv, ds_v * uu + dt_v_bot * uv)
					_apply_wrap_q_byte(q_bot, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy)


static func _bake_wrap_cylinder(
	td: Dictionary,
	p_pos: PackedVector3Array,
	p_nrm: PackedVector3Array,
	p_coords: PackedInt32Array,
	origin_l: Vector3,
	n0: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	eff_w: float,
	eff_h: float,
	offset: Vector2,
	flip_x: bool,
	flip_y: bool,
	is_tile: bool,
	opacity: float,
	src_bytes: PackedByteArray,
	sw: int,
	sh: int,
	dst_bytes: PackedByteArray,
	tw: int,
	th: int
) -> void:
	var mi: MeshInstance3D = td.get("mesh_instance")
	var aabb: AABB = td.get("mesh_aabb", AABB())
	if aabb.size.length_squared() < 1e-6 and mi != null and mi.mesh != null:
		aabb = mi.mesh.get_aabb()
	if aabb.size.length_squared() < 1e-6:
		aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)

	var y_bot := aabb.position.y
	var y_top := aabb.end.y
	var r_aabb := 0.25 * (aabb.size.x + aabb.size.z)
	var r_orig := Vector2(origin_l.x, origin_l.z).length()
	var rad := maxf(0.05, maxf(r_aabb, r_orig))
	var count := p_pos.size()

	if absf(n0.y) < 0.9:
		var n_horiz := Vector3(n0.x, 0.0, n0.z)
		if n_horiz.length_squared() < 1e-6:
			n_horiz = Vector3(origin_l.x, 0.0, origin_l.z)
		if n_horiz.length_squared() < 1e-6:
			n_horiz = Vector3.BACK
		n_horiz = n_horiz.normalized()
		var t_horiz := Vector3.UP.cross(n_horiz).normalized()
		var u_vert := Vector3.UP
		var ru := t_horiz.dot(right_l)
		var rv := u_vert.dot(right_l)
		var uu := t_horiz.dot(up_l)
		var uv := u_vert.dot(up_l)
		var circum := TAU * rad
		var max_k := 0 if is_tile else clampi(ceili((offset.length() + 0.5 * sqrt(eff_w * eff_w + eff_h * eff_h) + 0.5 * circum) / maxf(0.001, circum)), 1, 6)

		for i in range(count):
			var pos := p_pos[i]
			var nrm := p_nrm[i]
			var qx := p_coords[i * 2]
			var qy := p_coords[i * 2 + 1]
			var xh := pos.dot(t_horiz)
			var zh := pos.dot(n_horiz)

			if absf(nrm.y) > 0.95:
				var r_cap := maxf(rad * 0.985, sqrt(xh * xh + zh * zh))
				var ux := clampf(xh / maxf(0.001, r_cap), -1.0, 1.0)
				var z_rim := sqrt(maxf(0.0, r_cap * r_cap - xh * xh))
				var ds_cap := rad * asin(ux)
				var d_cap := maxf(0.0, z_rim - zh)
				var dt_cap := (y_top - origin_l.y) + d_cap if nrm.y > 0.0 else (y_bot - origin_l.y) - d_cap
				var q_cap := Vector2(ds_cap * ru + dt_cap * rv, ds_cap * uu + dt_cap * uv)
				_apply_wrap_q_byte(q_cap, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy)
			else:
				var dtheta := atan2(xh, zh)
				var ds0 := rad * dtheta
				var dt0 := pos.y - origin_l.y
				for k in range(-max_k, max_k + 1):
					var dsk := ds0 + float(k) * circum
					var q := Vector2(dsk * ru + dt0 * rv, dsk * uu + dt0 * uv)
					_apply_wrap_q_byte(q, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy)
	else:
		var y_rim := y_top if n0.y > 0.0 else y_bot
		for i in range(count):
			var pos := p_pos[i]
			var nrm := p_nrm[i]
			var qx := p_coords[i * 2]
			var qy := p_coords[i * 2 + 1]
			if nrm.y * n0.y > 0.9:
				var d := pos - origin_l
				var q := Vector2(d.dot(right_l), d.dot(up_l))
				_apply_wrap_q_byte(q, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy)
			elif absf(nrm.y) <= 0.95:
				var dy := absf(y_rim - pos.y)
				var radial := Vector3(pos.x, 0.0, pos.z)
				var r_dir := radial.normalized() if radial.length_squared() > 1e-6 else Vector3.BACK
				var p_unfolded := Vector3(pos.x, y_rim, pos.z) + r_dir * dy
				var d := p_unfolded - origin_l
				var q := Vector2(d.dot(right_l), d.dot(up_l))
				_apply_wrap_q_byte(q, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy)


static func _bake_wrap_sphere(
	td: Dictionary,
	ty: String,
	p_pos: PackedVector3Array,
	p_coords: PackedInt32Array,
	origin_l: Vector3,
	n0: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	up0_l: Vector3,
	eff_w: float,
	eff_h: float,
	offset: Vector2,
	flip_x: bool,
	flip_y: bool,
	is_tile: bool,
	opacity: float,
	src_bytes: PackedByteArray,
	sw: int,
	sh: int,
	dst_bytes: PackedByteArray,
	tw: int,
	th: int
) -> void:
	var mi: MeshInstance3D = td.get("mesh_instance")
	var aabb: AABB = td.get("mesh_aabb", AABB())
	if aabb.size.length_squared() < 1e-6 and mi != null and mi.mesh != null:
		aabb = mi.mesh.get_aabb()
	if aabb.size.length_squared() < 1e-6:
		aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)

	var c_sph := aabb.get_center()
	var r_eq := maxf(0.05, 0.25 * (aabb.size.x + aabb.size.z))
	var circum := TAU * r_eq
	var max_k := 0 if is_tile else clampi(ceili((offset.length() + 0.5 * sqrt(eff_w * eff_w + eff_h * eff_h) + 0.5 * circum) / maxf(0.001, circum)), 1, 6)
	var count := p_pos.size()

	if ty == "capsule" and absf(n0.y) < 0.75:
		var h_cyl := maxf(0.0, 0.5 * aabb.size.y - r_eq)
		var n_horiz := Vector3(n0.x, 0.0, n0.z)
		if n_horiz.length_squared() < 1e-6:
			n_horiz = Vector3(origin_l.x - c_sph.x, 0.0, origin_l.z - c_sph.z)
		if n_horiz.length_squared() < 1e-6:
			n_horiz = Vector3.BACK
		n_horiz = n_horiz.normalized()
		var t_horiz := Vector3.UP.cross(n_horiz).normalized()
		var ru := t_horiz.dot(right_l)
		var rv := Vector3.UP.dot(right_l)
		var uu := t_horiz.dot(up_l)
		var uv := Vector3.UP.dot(up_l)

		var y_o := origin_l.y - c_sph.y
		var s_o := y_o
		if y_o > h_cyl:
			s_o = h_cyl + r_eq * asin(clampf((y_o - h_cyl) / r_eq, 0.0, 1.0))
		elif y_o < -h_cyl:
			s_o = -h_cyl - r_eq * asin(clampf((-h_cyl - y_o) / r_eq, 0.0, 1.0))

		for i in range(count):
			var rel := p_pos[i] - c_sph
			var ds0 := r_eq * atan2(rel.dot(t_horiz), rel.dot(n_horiz))
			var s_p := rel.y
			if rel.y > h_cyl:
				s_p = h_cyl + r_eq * asin(clampf((rel.y - h_cyl) / r_eq, 0.0, 1.0))
			elif rel.y < -h_cyl:
				s_p = -h_cyl - r_eq * asin(clampf((-h_cyl - rel.y) / r_eq, 0.0, 1.0))
			var dt0 := s_p - s_o
			var qx := p_coords[i * 2]
			var qy := p_coords[i * 2 + 1]
			for k in range(-max_k, max_k + 1):
				var dsk := ds0 + float(k) * circum
				var q := Vector2(dsk * ru + dt0 * rv, dsk * uu + dt0 * uv)
				_apply_wrap_q_byte(q, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy)
		return

	if ty == "hemisphere":
		c_sph.y = aabb.position.y
	var r_mer := maxf(0.05, aabb.size.y if ty == "hemisphere" else 0.5 * (r_eq + 0.5 * aabb.size.y))
	var n0_axis := (origin_l - c_sph).normalized() if (origin_l - c_sph).length_squared() > 1e-6 else n0
	var u0_axis := up0_l - n0_axis * up0_l.dot(n0_axis)
	if u0_axis.length_squared() < 1e-6:
		u0_axis = Vector3.UP - n0_axis * n0_axis.y
	if u0_axis.length_squared() < 1e-6:
		u0_axis = Vector3.FORWARD - n0_axis * n0_axis.z
	u0_axis = u0_axis.normalized()
	var t0_axis := u0_axis.cross(n0_axis).normalized()

	var ru := t0_axis.dot(right_l)
	var rv := u0_axis.dot(right_l)
	var uu := t0_axis.dot(up_l)
	var uv := u0_axis.dot(up_l)

	for i in range(count):
		var to_p := p_pos[i] - c_sph
		var v_dir := to_p.normalized() if to_p.length_squared() > 1e-8 else n0_axis
		var lon := atan2(v_dir.dot(t0_axis), v_dir.dot(n0_axis))
		var lat := asin(clampf(v_dir.dot(u0_axis), -1.0, 1.0))
		var ds0 := r_eq * lon
		var dt0 := r_mer * lat
		var qx := p_coords[i * 2]
		var qy := p_coords[i * 2 + 1]
		for k in range(-max_k, max_k + 1):
			var dsk := ds0 + float(k) * circum
			var q := Vector2(dsk * ru + dt0 * rv, dsk * uu + dt0 * uv)
			_apply_wrap_q_byte(q, offset, eff_w, eff_h, flip_x, flip_y, is_tile, opacity, src_bytes, sw, sh, dst_bytes, tw, th, qx, qy)
