class_name PixelOverlayGizmo
extends Control

# ==============================================================================
# PixelOverlayGizmo: 3D-рамка и интерактивные 2D-ручки поверх вьюпорта для
# прямого перетаскивания, масштабирования и поворота наложенной картинки.
# ==============================================================================

enum HANDLE {
	NONE,
	CORNER_TL,
	CORNER_TR,
	CORNER_BR,
	CORNER_BL,
	EDGE_L,
	EDGE_R,
	EDGE_T,
	EDGE_B,
	ROTATE
}

const COL_FRAME := Color(0.25, 0.92, 0.98, 0.92)
const COL_FRAME_WRAP := Color(0.78, 1.0, 0.12, 0.92)
const COL_HANDLE_FILL := Color(0.95, 0.97, 1.0, 0.95)
const COL_HANDLE_BORDER := Color(0.10, 0.14, 0.18, 0.98)
const COL_HANDLE_HOVER := Color(0.82, 1.0, 0.10, 1.0)
const COL_ROT_FILL := Color(1.0, 0.72, 0.16, 0.98)
const COL_BADGE_BG := Color(0.07, 0.09, 0.12, 0.88)

var _pivot: Node3D = null
var _cam: Camera3D = null
var _vp: SubViewport = null
var _vp_container: SubViewportContainer = null

var _frame_mi: MeshInstance3D = null
var _frame_im: ImmediateMesh = null
var _frame_mat: StandardMaterial3D = null

var _active := false
var _hover_handle: int = HANDLE.NONE
var _drag_handle: int = HANDLE.NONE
var _shift_snap := false

var _screen_pts: Dictionary = {} # HANDLE -> Vector2
var _screen_center := Vector2.ZERO
var _has_screen_center := false
var _last_state: Dictionary = {}
var _drag_badge_text := ""
var _drag_badge_pos := Vector2.ZERO


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


func setup(pivot: Node3D, cam: Camera3D, vp: SubViewport, vp_container: SubViewportContainer) -> void:
	_pivot = pivot
	_cam = cam
	_vp = vp
	_vp_container = vp_container
	if _pivot != null and _frame_mi == null:
		_frame_im = ImmediateMesh.new()
		_frame_mat = StandardMaterial3D.new()
		_frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_frame_mat.vertex_color_use_as_albedo = true
		_frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_frame_mat.no_depth_test = true
		_frame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_frame_mat.render_priority = 5
		_frame_mi = MeshInstance3D.new()
		_frame_mi.mesh = _frame_im
		_frame_mi.material_override = _frame_mat
		_frame_mi.visible = false
		_pivot.add_child(_frame_mi)


func set_active(on: bool) -> void:
	_active = on
	visible = on
	if _frame_mi != null:
		_frame_mi.visible = on
	if not on:
		_hover_handle = HANDLE.NONE
		_drag_handle = HANDLE.NONE
		_screen_pts.clear()
		_has_screen_center = false
		_drag_badge_text = ""
	queue_redraw()


func set_hover_handle(h: int) -> void:
	if _hover_handle != h:
		_hover_handle = h
		queue_redraw()


func set_drag_info(h: int, badge_text: String = "", badge_pos: Vector2 = Vector2.ZERO, shift_snap: bool = false) -> void:
	_drag_handle = h
	_drag_badge_text = badge_text
	_drag_badge_pos = badge_pos
	_shift_snap = shift_snap
	queue_redraw()


func get_screen_center() -> Vector2:
	return _screen_center


func has_screen_center() -> bool:
	return _has_screen_center


func _to_world(pivot_pt: Vector3) -> Vector3:
	if _pivot != null and _pivot.is_inside_tree():
		return _pivot.global_transform * pivot_pt
	return pivot_pt


func _unproject(pivot_pt: Vector3) -> Dictionary:
	if _cam == null or not is_instance_valid(_cam) or not _cam.is_inside_tree():
		return {"ok": false, "pos": Vector2.ZERO}
	var wpt := _to_world(pivot_pt)
	if _cam.is_position_behind(wpt):
		return {"ok": false, "pos": Vector2.ZERO}
	var p := _cam.unproject_position(wpt)
	if _vp != null and _vp_container != null and _vp.size.x > 0 and _vp.size.y > 0:
		p *= _vp_container.size / Vector2(_vp.size)
	return {"ok": true, "pos": p}


func sync_state(state: Dictionary) -> void:
	_last_state = state
	var on := bool(state.get("active", false))
	if not on:
		set_active(false)
		return
	_active = true
	visible = true

	var pos: Vector3 = state.get("pos", Vector3.ZERO)
	var dir: Vector3 = state.get("dir", Vector3.FORWARD)
	var right_base: Vector3 = state.get("right", Vector3.RIGHT)
	var up_base: Vector3 = state.get("up", Vector3.UP)
	var base_size: Vector2 = state.get("base_size", Vector2(2.0, 2.0))
	var offset: Vector2 = state.get("offset", Vector2.ZERO)
	var scale_all: float = float(state.get("scale_all", 1.0))
	var scale_x: float = float(state.get("scale_x", 1.0))
	var scale_y: float = float(state.get("scale_y", 1.0))
	var rot_deg: float = float(state.get("rot", 0.0))
	var is_wrap: bool = int(state.get("mode", 0)) == 1

	var eff_w := maxf(0.001, base_size.x * scale_all * scale_x)
	var eff_h := maxf(0.001, base_size.y * scale_all * scale_y)
	var rot_rad := deg_to_rad(rot_deg)
	var right_axis := right_base.rotated(dir, rot_rad)
	var up_axis := up_base.rotated(dir, rot_rad)

	var lift := -dir * 0.015
	var ctr := pos + right_axis * offset.x + up_axis * offset.y + lift
	var hw := eff_w * 0.5
	var hh := eff_h * 0.5

	var p_tl := ctr - right_axis * hw + up_axis * hh
	var p_tr := ctr + right_axis * hw + up_axis * hh
	var p_br := ctr + right_axis * hw - up_axis * hh
	var p_bl := ctr - right_axis * hw - up_axis * hh
	var p_l := ctr - right_axis * hw
	var p_r := ctr + right_axis * hw
	var p_t := ctr + up_axis * hh
	var p_b := ctr - up_axis * hh

	var dist_cam := 4.0
	if _cam != null and _cam.is_inside_tree():
		dist_cam = _cam.global_position.distance_to(_to_world(ctr))
	var arm_len := clampf(dist_cam * 0.065, 0.12, maxf(eff_h * 0.5, 0.35))
	var p_rot := p_t + up_axis * arm_len

	# 3D-рамка через ImmediateMesh
	if _frame_im != null and _frame_mi != null:
		_frame_mi.visible = true
		_frame_im.clear_surfaces()
		var line_col := COL_FRAME_WRAP if is_wrap else COL_FRAME
		var cross_col := Color(line_col.r, line_col.g, line_col.b, 0.55)
		var stalk_col := Color(COL_ROT_FILL.r, COL_ROT_FILL.g, COL_ROT_FILL.b, 0.9)
		_frame_im.surface_begin(Mesh.PRIMITIVE_LINES)
		_add_seg(_frame_im, p_tl, p_tr, line_col)
		_add_seg(_frame_im, p_tr, p_br, line_col)
		_add_seg(_frame_im, p_br, p_bl, line_col)
		_add_seg(_frame_im, p_bl, p_tl, line_col)
		var cross_r := minf(0.18, minf(hw, hh) * 0.3)
		if cross_r > 0.005:
			_add_seg(_frame_im, ctr - right_axis * cross_r, ctr + right_axis * cross_r, cross_col)
			_add_seg(_frame_im, ctr - up_axis * cross_r, ctr + up_axis * cross_r, cross_col)
		_add_seg(_frame_im, p_t, p_rot, stalk_col)
		_frame_im.surface_end()

	# 2D-проекция всех ручек
	_screen_pts.clear()
	var pts_3d := {
		HANDLE.CORNER_TL: p_tl,
		HANDLE.CORNER_TR: p_tr,
		HANDLE.CORNER_BR: p_br,
		HANDLE.CORNER_BL: p_bl,
		HANDLE.EDGE_L: p_l,
		HANDLE.EDGE_R: p_r,
		HANDLE.EDGE_T: p_t,
		HANDLE.EDGE_B: p_b,
		HANDLE.ROTATE: p_rot,
	}
	for h_id in pts_3d.keys():
		var proj := _unproject(pts_3d[h_id])
		if bool(proj["ok"]):
			_screen_pts[h_id] = proj["pos"]

	var c_proj := _unproject(ctr)
	_has_screen_center = bool(c_proj["ok"])
	if _has_screen_center:
		_screen_center = c_proj["pos"]

	queue_redraw()


static func _add_seg(im: ImmediateMesh, a: Vector3, b: Vector3, col: Color) -> void:
	im.surface_set_color(col)
	im.surface_add_vertex(a)
	im.surface_set_color(col)
	im.surface_add_vertex(b)


func hit_test(screen_pos: Vector2) -> int:
	if not _active or _screen_pts.is_empty():
		return HANDLE.NONE
	if _screen_pts.has(HANDLE.ROTATE):
		if screen_pos.distance_to(_screen_pts[HANDLE.ROTATE]) <= 15.0:
			return HANDLE.ROTATE
	var corners: Array[int] = [HANDLE.CORNER_TL, HANDLE.CORNER_TR, HANDLE.CORNER_BR, HANDLE.CORNER_BL]
	for h_id: int in corners:
		if _screen_pts.has(h_id) and screen_pos.distance_to(_screen_pts[h_id]) <= 13.0:
			return h_id
	var edges: Array[int] = [HANDLE.EDGE_L, HANDLE.EDGE_R, HANDLE.EDGE_T, HANDLE.EDGE_B]
	for h_id: int in edges:
		if _screen_pts.has(h_id) and screen_pos.distance_to(_screen_pts[h_id]) <= 11.0:
			return h_id
	return HANDLE.NONE


func _draw() -> void:
	if not _active or _screen_pts.is_empty():
		return

	# Рисуем 2D-контур между спроецированными углами (дублирует и делает ручки чёткими поверх любой геометрии)
	var corner_order: Array[int] = [HANDLE.CORNER_TL, HANDLE.CORNER_TR, HANDLE.CORNER_BR, HANDLE.CORNER_BL]
	var has_all_corners := true
	for ch: int in corner_order:
		if not _screen_pts.has(ch):
			has_all_corners = false
			break
	if has_all_corners:
		var poly_col := Color(COL_FRAME.r, COL_FRAME.g, COL_FRAME.b, 0.35)
		for i in range(4):
			var a: Vector2 = _screen_pts[corner_order[i]]
			var b: Vector2 = _screen_pts[corner_order[(i + 1) % 4]]
			draw_line(a, b, poly_col, 1.5, true)

	if _screen_pts.has(HANDLE.EDGE_T) and _screen_pts.has(HANDLE.ROTATE):
		draw_line(_screen_pts[HANDLE.EDGE_T], _screen_pts[HANDLE.ROTATE], Color(COL_ROT_FILL.r, COL_ROT_FILL.g, COL_ROT_FILL.b, 0.75), 1.5, true)

	# Боковые ручки
	var edges: Array[int] = [HANDLE.EDGE_L, HANDLE.EDGE_R, HANDLE.EDGE_T, HANDLE.EDGE_B]
	for h_id: int in edges:
		if not _screen_pts.has(h_id):
			continue
		var p: Vector2 = _screen_pts[h_id]
		var active_h: bool = (_hover_handle == h_id or _drag_handle == h_id)
		var sz := 9.0 if active_h else 7.0
		var r := Rect2(p - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz))
		draw_rect(r, COL_HANDLE_HOVER if active_h else COL_HANDLE_FILL, true)
		draw_rect(r, COL_HANDLE_BORDER, false, 1.5)

	# Угловые ручки
	for h_id: int in corner_order:
		if not _screen_pts.has(h_id):
			continue
		var p: Vector2 = _screen_pts[h_id]
		var active_h: bool = (_hover_handle == h_id or _drag_handle == h_id)
		var sz := 12.0 if active_h else 10.0
		var r := Rect2(p - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz))
		draw_rect(r, COL_HANDLE_HOVER if active_h else COL_HANDLE_FILL, true)
		draw_rect(r, COL_HANDLE_BORDER, false, 1.8)

	# Ручка поворота (круглая)
	if _screen_pts.has(HANDLE.ROTATE):
		var rp: Vector2 = _screen_pts[HANDLE.ROTATE]
		var active_r := (_hover_handle == HANDLE.ROTATE or _drag_handle == HANDLE.ROTATE)
		var rad := 9.0 if active_r else 7.5
		draw_circle(rp, rad, COL_HANDLE_HOVER if active_r else COL_ROT_FILL)
		draw_arc(rp, rad, 0.0, TAU, 20, COL_HANDLE_BORDER, 1.8, true)
		draw_circle(rp, 2.2, COL_HANDLE_BORDER)

	# Инфо-бейдж при перетаскивании
	if _drag_handle != HANDLE.NONE and _drag_badge_text != "":
		var font := ThemeDB.fallback_font
		var fsz := 13
		var txt_sz := font.get_string_size(_drag_badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
		var pad := Vector2(8.0, 4.0)
		var bpos := _drag_badge_pos + Vector2(16.0, -28.0)
		bpos.x = clampf(bpos.x, 8.0, maxf(8.0, size.x - txt_sz.x - pad.x * 2.0 - 8.0))
		bpos.y = clampf(bpos.y, 8.0, maxf(8.0, size.y - txt_sz.y - pad.y * 2.0 - 8.0))
		var brect := Rect2(bpos, txt_sz + pad * 2.0)
		draw_rect(brect, COL_BADGE_BG, true)
		draw_rect(brect, COL_HANDLE_HOVER if _shift_snap else COL_FRAME, false, 1.5)
		draw_string(font, bpos + Vector2(pad.x, pad.y + txt_sz.y - 3.0), _drag_badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color.WHITE)


static func snap_angle_15(deg: float) -> float:
	var snapped := roundf(deg / 15.0) * 15.0
	if snapped > 180.0 or snapped < -180.0:
		snapped = wrapf(snapped, -180.0, 180.0)
	if is_equal_approx(snapped, -180.0):
		snapped = 180.0
	return snapped


func project_ray_to_overlay_plane(screen_pos: Vector2, plane_pt_pivot: Vector3, plane_nrm_pivot: Vector3) -> Dictionary:
	if _cam == null or not is_instance_valid(_cam) or not _cam.is_inside_tree():
		return {"ok": false, "pos": Vector3.ZERO}
	var ray_pos := screen_pos
	if _vp != null and _vp_container != null and _vp_container.size.x > 0.0 and _vp_container.size.y > 0.0:
		ray_pos *= Vector2(_vp.size) / _vp_container.size
	var from_w := _cam.project_ray_origin(ray_pos)
	var dir_w := _cam.project_ray_normal(ray_pos)
	var piv_inv := _pivot.global_transform.affine_inverse() if (_pivot != null and _pivot.is_inside_tree()) else Transform3D.IDENTITY
	var from_p := piv_inv * from_w
	var dir_p := (piv_inv.basis * dir_w).normalized()
	var n := plane_nrm_pivot.normalized() if plane_nrm_pivot.length_squared() > 1e-6 else Vector3.BACK
	var pl := Plane(n, plane_pt_pivot)
	var hit: Variant = pl.intersects_ray(from_p, dir_p)
	if hit == null:
		return {"ok": false, "pos": Vector3.ZERO}
	return {"ok": true, "pos": hit as Vector3}


static func compute_fit_to_face(
	targets: Array[Dictionary],
	overlay_pos: Vector3,
	overlay_dir: Vector3,
	right_axis: Vector3,
	up_axis: Vector3,
	base_size: Vector2,
	preview_aabb: AABB
) -> Dictionary:
	var face_w := maxf(0.1, preview_aabb.size.x)
	var face_h := maxf(0.1, preview_aabb.size.y)
	var center_p := preview_aabb.get_center()
	var n_out := (-overlay_dir).normalized() if overlay_dir.length_squared() > 1e-6 else Vector3.BACK
	var r_ax := right_axis.normalized() if right_axis.length_squared() > 1e-6 else Vector3.RIGHT
	var u_ax := up_axis.normalized() if up_axis.length_squared() > 1e-6 else Vector3.UP

	var best_td: Dictionary = {}
	if not targets.is_empty():
		var best_dist := INF
		for td in targets:
			var mi: MeshInstance3D = td.get("mesh_instance") as MeshInstance3D
			if mi == null:
				continue
			var m_aabb: AABB = td.get("mesh_aabb", AABB())
			if m_aabb.size.length_squared() < 1e-6 and mi.mesh != null:
				m_aabb = mi.mesh.get_aabb()
			var c_p: Vector3 = mi.transform * m_aabb.get_center()
			var d := c_p.distance_squared_to(overlay_pos)
			if d < best_dist:
				best_dist = d
				best_td = td

	if not best_td.is_empty():
		var mi: MeshInstance3D = best_td["mesh_instance"] as MeshInstance3D
		var p_inv := mi.transform.affine_inverse()
		var n_l := (p_inv.basis * n_out).normalized()
		var m_aabb: AABB = best_td.get("mesh_aabb", AABB())
		if m_aabb.size.length_squared() < 1e-6 and mi.mesh != null:
			m_aabb = mi.mesh.get_aabb()

		if bool(best_td.get("is_box", false)):
			var bh: Vector3 = best_td.get("box_half", m_aabb.size * 0.5)
			var face_axes: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
			var a_n := Vector3.BACK
			var best_dot := -2.0
			for ax in face_axes:
				var da := n_l.dot(ax)
				if da > best_dot:
					best_dot = da
					a_n = ax
			var a_u := Vector3.RIGHT if absf(a_n.y) > 0.5 else Vector3.UP.cross(a_n).normalized()
			var a_v := a_n.cross(a_u).normalized() if absf(a_n.y) > 0.5 else Vector3.UP
			var hu := maxf(0.001, absf(a_u.dot(bh)))
			var hv := maxf(0.001, absf(a_v.dot(bh)))
			var hn := maxf(0.001, absf(a_n.dot(bh)))
			var fc_l := a_n * hn
			center_p = mi.transform * fc_l
			n_out = (mi.transform.basis * a_n).normalized()

			var corners_l: Array[Vector3] = [
				fc_l - a_u * hu - a_v * hv,
				fc_l + a_u * hu - a_v * hv,
				fc_l + a_u * hu + a_v * hv,
				fc_l - a_u * hu + a_v * hv,
			]
			var min_r := INF
			var max_r := -INF
			var min_u := INF
			var max_u := -INF
			for cl in corners_l:
				var dp := (mi.transform * cl) - center_p
				var pr := dp.dot(r_ax)
				var pu := dp.dot(u_ax)
				min_r = minf(min_r, pr)
				max_r = maxf(max_r, pr)
				min_u = minf(min_u, pu)
				max_u = maxf(max_u, pu)
			face_w = maxf(0.05, max_r - min_r)
			face_h = maxf(0.05, max_u - min_u)
		else:
			var aabb_pos := m_aabb.position
			var aabb_sz := m_aabb.size
			var c_l := m_aabb.get_center()
			var min_r := INF
			var max_r := -INF
			var min_u := INF
			var max_u := -INF
			var max_n := -INF
			for ix in range(2):
				for iy in range(2):
					for iz in range(2):
						var pt_l := aabb_pos + Vector3(aabb_sz.x * ix, aabb_sz.y * iy, aabb_sz.z * iz)
						var dp := (mi.transform * pt_l) - (mi.transform * c_l)
						min_r = minf(min_r, dp.dot(r_ax))
						max_r = maxf(max_r, dp.dot(r_ax))
						min_u = minf(min_u, dp.dot(u_ax))
						max_u = maxf(max_u, dp.dot(u_ax))
						max_n = maxf(max_n, dp.dot(n_out))
			face_w = maxf(0.05, max_r - min_r)
			face_h = maxf(0.05, max_u - min_u)
			center_p = (mi.transform * c_l) + n_out * maxf(0.0, max_n)

	var fit_scale := clampf(
		minf(face_w / maxf(0.001, base_size.x), face_h / maxf(0.001, base_size.y)),
		0.02,
		20.0
	)
	return {
		"pos": center_p,
		"nrm": n_out,
		"scale_all": fit_scale,
		"offset": Vector2.ZERO
	}
