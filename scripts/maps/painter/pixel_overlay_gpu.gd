class_name PixelOverlayGpu
extends RefCounted

# ==============================================================================
# PixelOverlayGpu: интерактивное GPU-превью наложения картинок (0 лагов)
# через ShaderMaterial.next_pass поверх текстуры объекта.
# ==============================================================================

const _OverlayBaker = preload("res://scripts/maps/painter/pixel_overlay_baker.gd")
const _MeshUnwrap = preload("res://scripts/maps/painter/pixel_mesh_unwrap.gd")
const _GameRules = preload("res://autoload/game_rules.gd")

const OVERLAY_SHADER: Shader = preload("res://shaders/pixel_overlay_preview.gdshader")

const MODE_PROJECTION := 0
const MODE_WRAP_BOX := 1
const MODE_WRAP_CYL_SIDE := 2
const MODE_WRAP_CYL_CAP := 3
const MODE_WRAP_CAPSULE := 4
const MODE_WRAP_SPHERE := 5


static func create_overlay_texture(src_img: Image) -> ImageTexture:
	if src_img == null or src_img.is_empty():
		return null
	var im := src_img.duplicate() as Image
	if im.get_format() != Image.FORMAT_RGBA8:
		im.convert(Image.FORMAT_RGBA8)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


static func attach_to_targets(targets: Array[Dictionary], overlay_tex: ImageTexture) -> void:
	for td in targets:
		var om: ShaderMaterial = td.get("overlay_mat") as ShaderMaterial
		if om == null:
			om = ShaderMaterial.new()
			om.shader = OVERLAY_SHADER
			om.render_priority = 1
			td["overlay_mat"] = om
		om.set_shader_parameter("overlay_tex", overlay_tex)
		om.set_shader_parameter("overlay_active", overlay_tex != null)
		var prev_mat: Material = td.get("prev_mat") as Material
		var grid_mat: ShaderMaterial = td.get("grid_mat") as ShaderMaterial
		if prev_mat != null:
			prev_mat.next_pass = om
		om.next_pass = grid_mat


static func detach_from_targets(targets: Array[Dictionary]) -> void:
	for td in targets:
		var om: ShaderMaterial = td.get("overlay_mat") as ShaderMaterial
		if om != null:
			om.set_shader_parameter("overlay_active", false)
			om.set_shader_parameter("overlay_tex", null)
			om.next_pass = null
		var prev_mat: Material = td.get("prev_mat") as Material
		var grid_mat: ShaderMaterial = td.get("grid_mat") as ShaderMaterial
		if prev_mat != null:
			prev_mat.next_pass = grid_mat


static func _get_cached_inv_xf(td: Dictionary, mi: MeshInstance3D) -> Transform3D:
	var m_xf: Transform3D = mi.transform
	if td.has("cached_xf") and td.has("inv_xf") and (td["cached_xf"] as Transform3D) == m_xf:
		return td["inv_xf"] as Transform3D
	var inv := m_xf.affine_inverse()
	td["cached_xf"] = m_xf
	td["inv_xf"] = inv
	return inv


static func update_targets(targets: Array[Dictionary], state: Dictionary) -> void:
	if targets.is_empty():
		return
	var is_active := bool(state.get("active", false))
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
	var iw: int = maxi(1, int(state.get("img_w", 1)))
	var ih: int = maxi(1, int(state.get("img_h", 1)))
	var mip_count: int = maxi(1, int(state.get("mip_count", 1)))

	var eff_w := maxf(0.001, base_size.x * scale_all * scale_x)
	var eff_h := maxf(0.001, base_size.y * scale_all * scale_y)
	var rot_rad := deg_to_rad(rot_deg)
	var right_axis := right_base.rotated(dir_pivot, rot_rad)
	var up_axis := up_base.rotated(dir_pivot, rot_rad)

	for td in targets:
		var om: ShaderMaterial = td.get("overlay_mat") as ShaderMaterial
		if om == null:
			continue
		om.set_shader_parameter("overlay_active", is_active)
		if not is_active:
			continue

		var mi: MeshInstance3D = td.get("mesh_instance") as MeshInstance3D
		if mi == null:
			om.set_shader_parameter("overlay_active", false)
			continue

		var p_inv := _get_cached_inv_xf(td, mi)
		var origin_l: Vector3 = p_inv * pos_pivot
		var forward_l: Vector3 = (p_inv.basis * dir_pivot).normalized()
		var right_l: Vector3 = (p_inv.basis * right_axis).normalized()
		var up_l: Vector3 = (p_inv.basis * up_axis).normalized()

		var t_dens: float = float(td.get("density", _GameRules.PIXEL_DENSITY))
		var mip_lvl := _OverlayBaker.select_overlay_mip_level(iw, ih, eff_w, eff_h, t_dens, mip_count)

		om.set_shader_parameter("mip_lod", float(mip_lvl))
		om.set_shader_parameter("overlay_opacity", opacity)
		om.set_shader_parameter("eff_size", Vector2(eff_w, eff_h))
		om.set_shader_parameter("overlay_offset", offset)
		om.set_shader_parameter("flip_x", flip_x)
		om.set_shader_parameter("flip_y", flip_y)
		om.set_shader_parameter("is_tile", is_tile)
		om.set_shader_parameter("origin_l", origin_l)
		om.set_shader_parameter("forward_l", forward_l)
		om.set_shader_parameter("right_l", right_l)
		om.set_shader_parameter("up_l", up_l)

		if overlay_mode != 1 or not _OverlayBaker.is_target_wrappable(td):
			om.set_shader_parameter("overlay_mode", MODE_PROJECTION)
			continue

		var n0 := -forward_l
		var obj: Dictionary = td.get("obj", {})
		var ty := str(td.get("type", obj.get("type", "")))
		if bool(td.get("is_box", false)) or _MeshUnwrap.is_box_type(ty):
			_set_wrap_box_uniforms(om, td, mi, origin_l, n0, right_l, up_l, eff_w, eff_h, offset, is_tile)
		elif ty in _OverlayBaker.WRAP_SPHERE_TYPES:
			var up0_l := (p_inv.basis * up_base).normalized()
			_set_wrap_sphere_uniforms(om, td, mi, ty, origin_l, n0, right_l, up_l, up0_l, eff_w, eff_h, offset, is_tile)
		else:
			_set_wrap_cyl_uniforms(om, td, mi, origin_l, n0, right_l, up_l, eff_w, eff_h, offset, is_tile)


static func _set_wrap_box_uniforms(
	om: ShaderMaterial,
	td: Dictionary,
	mi: MeshInstance3D,
	origin_l: Vector3,
	n0: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	eff_w: float,
	eff_h: float,
	offset: Vector2,
	is_tile: bool
) -> void:
	var bh: Vector3 = td.get("box_half", Vector3.ZERO)
	if bh.length_squared() < 1e-6:
		var box_aabb: AABB = td.get("mesh_aabb", AABB())
		if box_aabb.size.length_squared() < 1e-6 and mi.mesh != null:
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

	var wrap_r := 1.0 if (is_tile or ds_max > hu - u0 + 0.01) else 0.0
	var wrap_l := 1.0 if (is_tile or ds_min < -hu - u0 - 0.01) else 0.0
	var wrap_t := 1.0 if (is_tile or dt_max > hv - v0 + 0.01) else 0.0
	var wrap_b := 1.0 if (is_tile or dt_min < -hv - v0 - 0.01) else 0.0

	om.set_shader_parameter("overlay_mode", MODE_WRAP_BOX)
	om.set_shader_parameter("wrap_ax_u", a_u)
	om.set_shader_parameter("wrap_ax_v", a_v)
	om.set_shader_parameter("wrap_ax_n", a_n)
	om.set_shader_parameter("wrap_rot_dots", Vector4(ru, rv, uu, uv))
	om.set_shader_parameter("wrap_p1", Vector4(hu, hv, hn, perim_u))
	om.set_shader_parameter("wrap_p2", Vector4(u0, v0, float(max_k), 0.0))
	om.set_shader_parameter("wrap_corners", Vector4(wrap_r, wrap_l, wrap_t, wrap_b))


static func _set_wrap_cyl_uniforms(
	om: ShaderMaterial,
	td: Dictionary,
	mi: MeshInstance3D,
	origin_l: Vector3,
	n0: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	eff_w: float,
	eff_h: float,
	offset: Vector2,
	is_tile: bool
) -> void:
	var aabb: AABB = td.get("mesh_aabb", AABB())
	if aabb.size.length_squared() < 1e-6 and mi.mesh != null:
		aabb = mi.mesh.get_aabb()
	if aabb.size.length_squared() < 1e-6:
		aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)

	var y_bot := aabb.position.y
	var y_top := aabb.end.y
	var r_aabb := 0.25 * (aabb.size.x + aabb.size.z)
	var r_orig := Vector2(origin_l.x, origin_l.z).length()
	var rad := maxf(0.05, maxf(r_aabb, r_orig))

	if absf(n0.y) < 0.9:
		var n_horiz := Vector3(n0.x, 0.0, n0.z)
		if n_horiz.length_squared() < 1e-6:
			n_horiz = Vector3(origin_l.x, 0.0, origin_l.z)
		if n_horiz.length_squared() < 1e-6:
			n_horiz = Vector3.BACK
		n_horiz = n_horiz.normalized()
		var t_horiz := Vector3.UP.cross(n_horiz).normalized()
		var ru := t_horiz.dot(right_l)
		var rv := Vector3.UP.dot(right_l)
		var uu := t_horiz.dot(up_l)
		var uv := Vector3.UP.dot(up_l)
		var circum := TAU * rad
		var max_k := 0 if is_tile else clampi(ceili((offset.length() + 0.5 * sqrt(eff_w * eff_w + eff_h * eff_h) + 0.5 * circum) / maxf(0.001, circum)), 1, 6)

		om.set_shader_parameter("overlay_mode", MODE_WRAP_CYL_SIDE)
		om.set_shader_parameter("wrap_ax_u", t_horiz)
		om.set_shader_parameter("wrap_ax_n", n_horiz)
		om.set_shader_parameter("wrap_rot_dots", Vector4(ru, rv, uu, uv))
		om.set_shader_parameter("wrap_p1", Vector4(rad, circum, y_bot, y_top))
		om.set_shader_parameter("wrap_p2", Vector4(origin_l.y, float(max_k), 0.0, 0.0))
	else:
		var y_rim := y_top if n0.y > 0.0 else y_bot
		var sgn_y := 1.0 if n0.y > 0.0 else -1.0
		om.set_shader_parameter("overlay_mode", MODE_WRAP_CYL_CAP)
		om.set_shader_parameter("wrap_p1", Vector4(y_rim, sgn_y, 0.0, 0.0))


static func _set_wrap_sphere_uniforms(
	om: ShaderMaterial,
	td: Dictionary,
	mi: MeshInstance3D,
	ty: String,
	origin_l: Vector3,
	n0: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	up0_l: Vector3,
	eff_w: float,
	eff_h: float,
	offset: Vector2,
	is_tile: bool
) -> void:
	var aabb: AABB = td.get("mesh_aabb", AABB())
	if aabb.size.length_squared() < 1e-6 and mi.mesh != null:
		aabb = mi.mesh.get_aabb()
	if aabb.size.length_squared() < 1e-6:
		aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)

	var c_sph := aabb.get_center()
	var r_eq := maxf(0.05, 0.25 * (aabb.size.x + aabb.size.z))
	var circum := TAU * r_eq
	var max_k := 0 if is_tile else clampi(ceili((offset.length() + 0.5 * sqrt(eff_w * eff_w + eff_h * eff_h) + 0.5 * circum) / maxf(0.001, circum)), 1, 6)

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

		om.set_shader_parameter("overlay_mode", MODE_WRAP_CAPSULE)
		om.set_shader_parameter("wrap_ax_u", t_horiz)
		om.set_shader_parameter("wrap_ax_n", n_horiz)
		om.set_shader_parameter("wrap_rot_dots", Vector4(ru, rv, uu, uv))
		om.set_shader_parameter("wrap_p1", Vector4(c_sph.x, c_sph.y, c_sph.z, r_eq))
		om.set_shader_parameter("wrap_p2", Vector4(h_cyl, s_o, circum, float(max_k)))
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

	om.set_shader_parameter("overlay_mode", MODE_WRAP_SPHERE)
	om.set_shader_parameter("wrap_ax_u", t0_axis)
	om.set_shader_parameter("wrap_ax_v", u0_axis)
	om.set_shader_parameter("wrap_ax_n", n0_axis)
	om.set_shader_parameter("wrap_rot_dots", Vector4(ru, rv, uu, uv))
	om.set_shader_parameter("wrap_p1", Vector4(c_sph.x, c_sph.y, c_sph.z, r_eq))
	om.set_shader_parameter("wrap_p2", Vector4(r_mer, circum, float(max_k), 0.0))
