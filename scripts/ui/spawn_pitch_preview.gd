class_name SpawnPitchPreview
extends Control

const DEFAULT_FOV: float = 90.0
const POLL_INTERVAL_SEC: float = 0.15

var spawn_pitch_deg: float = 0.0
var camera_tilt_deg: float = 25.0
var fov_deg: float = DEFAULT_FOV

var _ss: Node = null
var _poll_acc: float = 0.0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(320.0, 132.0)


func _exit_tree() -> void:
	_unbind_settings()


func _unbind_settings() -> void:
	if _ss == null or not is_instance_valid(_ss):
		_ss = null
		return
	var cb := Callable(self, "_sync_from_settings")
	for sig_name in ["gameplay_options_changed", "calibration_changed"]:
		if _ss.has_signal(sig_name) and _ss.is_connected(sig_name, cb):
			_ss.disconnect(sig_name, cb)
	var cb_fov := Callable(self, "_on_fov_changed")
	if _ss.has_signal("fov_changed") and _ss.is_connected("fov_changed", cb_fov):
		_ss.disconnect("fov_changed", cb_fov)
	_ss = null


func bind_settings(ss: Node) -> void:
	if _ss == ss:
		_sync_from_settings()
		return
	_unbind_settings()
	_ss = ss
	if _ss != null and is_instance_valid(_ss):
		var cb := Callable(self, "_sync_from_settings")
		for sig_name in ["gameplay_options_changed", "calibration_changed"]:
			if _ss.has_signal(sig_name) and not _ss.is_connected(sig_name, cb):
				_ss.connect(sig_name, cb)
		var cb_fov := Callable(self, "_on_fov_changed")
		if _ss.has_signal("fov_changed") and not _ss.is_connected("fov_changed", cb_fov):
			_ss.connect("fov_changed", cb_fov)
	_sync_from_settings()


func _on_fov_changed(_val: float) -> void:
	_sync_from_settings()


func _sync_from_settings() -> void:
	if _ss == null or not is_instance_valid(_ss):
		return
	var sp: float = float(_ss.spawn_pitch_deg) if ("spawn_pitch_deg" in _ss) else 0.0
	var ct: float = float(_ss.camera_angle) if ("camera_angle" in _ss) else 25.0
	var fv: float = float(_ss.fov_angle) if ("fov_angle" in _ss) else DEFAULT_FOV
	set_angles(sp, ct, fv)


func set_angles(p_spawn_pitch: float, p_camera_tilt: float, p_fov: float = DEFAULT_FOV) -> void:
	var new_sp: float = clampf(p_spawn_pitch, 0.0, 60.0)
	var new_ct: float = clampf(p_camera_tilt, 0.0, 65.0)
	var new_fv: float = clampf(p_fov, 60.0, 120.0)
	if is_equal_approx(new_sp, spawn_pitch_deg) and is_equal_approx(new_ct, camera_tilt_deg) and is_equal_approx(new_fv, fov_deg):
		return
	spawn_pitch_deg = new_sp
	camera_tilt_deg = new_ct
	fov_deg = new_fv
	queue_redraw()


func get_net_camera_pitch_deg() -> float:
	return camera_tilt_deg - spawn_pitch_deg


func _process(delta: float) -> void:
	if _ss == null or not is_instance_valid(_ss) or not is_visible_in_tree():
		return
	_poll_acc += delta
	if _poll_acc < POLL_INTERVAL_SEC:
		return
	_poll_acc = 0.0
	var ct: float = float(_ss.camera_angle) if ("camera_angle" in _ss) else camera_tilt_deg
	var fv: float = float(_ss.fov_angle) if ("fov_angle" in _ss) else fov_deg
	if not is_equal_approx(ct, camera_tilt_deg) or not is_equal_approx(fv, fov_deg):
		set_angles(spawn_pitch_deg, ct, fv)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 10.0 or h < 10.0:
		return

	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, UI.BG_MAIN, true)

	var net_deg: float = get_net_camera_pitch_deg()
	var pitch_rad: float = deg_to_rad(net_deg)
	var inv_cam := Basis(Vector3.RIGHT, -pitch_rad)
	var vfov_rad: float = deg_to_rad(clampf(fov_deg, 60.0, 120.0) * 0.62)
	var focal: float = (h * 0.5) / maxf(0.15, tan(vfov_rad * 0.5))
	var center := Vector2(w * 0.5, h * 0.5)

	# Проекция полосы пола/потолка по линии горизонта (y = 0 на бесконечности)
	var horizon_y: float = center.y + tan(pitch_rad) * focal
	var cl_hor: float = clampf(horizon_y, 0.0, h)
	draw_rect(Rect2(0.0, 0.0, w, cl_hor), UI.BG_PANEL, true)
	draw_rect(Rect2(0.0, cl_hor, w, h - cl_hor), UI.BG_PANEL_ALT, true)

	# 3D тестовая комната: пол y=-1.3, потолок y=+5.5, ширина +-7.0, длина 0..-22
	var floor_y: float = -1.3
	var ceil_y: float = 5.5
	var half_w: float = 7.0
	var room_len: float = 22.0

	var col_wall := Color(UI.ACCENT_SECONDARY.r, UI.ACCENT_SECONDARY.g, UI.ACCENT_SECONDARY.b, 0.35)
	var col_floor := Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.38)
	var col_ceil := Color(UI.BORDER_DEFAULT.r, UI.BORDER_DEFAULT.g, UI.BORDER_DEFAULT.b, 0.45)

	# Продольные линии пола и потолка
	for ix in range(-3, 4):
		var x: float = float(ix) * (half_w / 3.0)
		_draw_3d_line(inv_cam, focal, center, Vector3(x, floor_y, -0.5), Vector3(x, floor_y, -room_len), col_floor, 1.0)
		_draw_3d_line(inv_cam, focal, center, Vector3(x, ceil_y, -0.5), Vector3(x, ceil_y, -room_len), col_ceil, 1.0)

	# Поперечные линии пола и потолка
	for iz in range(1, 7):
		var z: float = -float(iz) * (room_len / 6.0)
		_draw_3d_line(inv_cam, focal, center, Vector3(-half_w, floor_y, z), Vector3(half_w, floor_y, z), col_floor, 1.0)
		_draw_3d_line(inv_cam, focal, center, Vector3(-half_w, ceil_y, z), Vector3(half_w, ceil_y, z), col_ceil, 1.0)

	# Вертикальные рёбра стен
	for iz_w in [2, 4, 6]:
		var zw: float = -float(iz_w) * (room_len / 6.0)
		_draw_3d_line(inv_cam, focal, center, Vector3(-half_w, floor_y, zw), Vector3(-half_w, ceil_y, zw), col_wall, 1.0)
		_draw_3d_line(inv_cam, focal, center, Vector3(half_w, floor_y, zw), Vector3(half_w, ceil_y, zw), col_wall, 1.0)

	# Дальняя стена и ориентир-кольцо на уровне взгляда (y = 0)
	_draw_3d_line(inv_cam, focal, center, Vector3(-half_w, floor_y, -room_len), Vector3(half_w, floor_y, -room_len), col_wall, 1.5)
	_draw_3d_line(inv_cam, focal, center, Vector3(-half_w, ceil_y, -room_len), Vector3(half_w, ceil_y, -room_len), col_wall, 1.5)
	var ring_col := Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.85)
	var ring_segs: int = 16
	var ring_r: float = 1.85
	for i in range(ring_segs):
		var a0: float = float(i) * TAU / float(ring_segs)
		var a1: float = float(i + 1) * TAU / float(ring_segs)
		_draw_3d_line(
			inv_cam, focal, center,
			Vector3(cos(a0) * ring_r, sin(a0) * ring_r, -room_len),
			Vector3(cos(a1) * ring_r, sin(a1) * ring_r, -room_len),
			ring_col, 1.6
		)

	# Линия горизонта (0° относительно земли)
	_draw_3d_line(inv_cam, focal, center, Vector3(-half_w, 0.0, -room_len), Vector3(half_w, 0.0, -room_len), Color(UI.ACCENT_SECONDARY.r, UI.ACCENT_SECONDARY.g, UI.ACCENT_SECONDARY.b, 0.55), 1.2)

	# Центральный прицел камеры (+)
	var ch_col := Color(UI.TEXT_PRIMARY.r, UI.TEXT_PRIMARY.g, UI.TEXT_PRIMARY.b, 0.92)
	draw_line(center + Vector2(-7.0, 0.0), center + Vector2(-2.0, 0.0), ch_col, 1.6)
	draw_line(center + Vector2(2.0, 0.0), center + Vector2(7.0, 0.0), ch_col, 1.6)
	draw_line(center + Vector2(0.0, -7.0), center + Vector2(0.0, -2.0), ch_col, 1.6)
	draw_line(center + Vector2(0.0, 2.0), center + Vector2(0.0, 7.0), ch_col, 1.6)

	# Мини-схема дрона сбоку в левом нижнем углу
	_draw_side_drone_diagram(Vector2(34.0, h - 22.0))

	# Верхняя строка углов
	var fnt: Font = get_theme_default_font()
	if fnt != null:
		var net_col: Color = UI.STATE_SUCCESS if absf(net_deg) <= 5.0 else UI.TEXT_PRIMARY
		var txt := tr("Body: -%d° | Camera: +%d° | View: %+d°") % [int(round(spawn_pitch_deg)), int(round(camera_tilt_deg)), int(round(net_deg))]
		draw_rect(Rect2(4.0, 4.0, w - 8.0, 20.0), Color(UI.BG_MAIN.r, UI.BG_MAIN.g, UI.BG_MAIN.b, 0.80), true)
		draw_string(fnt, Vector2(10.0, 18.0), txt, HORIZONTAL_ALIGNMENT_LEFT, w - 20.0, 12, net_col)

	draw_rect(rect, UI.BORDER_DEFAULT, false, 1.5)


func _draw_3d_line(inv_cam: Basis, focal: float, center: Vector2, p0: Vector3, p1: Vector3, col: Color, width: float) -> void:
	var c0: Vector3 = inv_cam * p0
	var c1: Vector3 = inv_cam * p1
	var near_z: float = -0.25
	if c0.z > near_z and c1.z > near_z:
		return
	if c0.z > near_z:
		var t: float = (near_z - c0.z) / (c1.z - c0.z)
		c0 = c0.lerp(c1, t)
	elif c1.z > near_z:
		var t: float = (near_z - c1.z) / (c0.z - c1.z)
		c1 = c1.lerp(c0, t)
	var s0 := Vector2(center.x + (c0.x / -c0.z) * focal, center.y - (c0.y / -c0.z) * focal)
	var s1 := Vector2(center.x + (c1.x / -c1.z) * focal, center.y - (c1.y / -c1.z) * focal)
	draw_line(s0, s1, col, width, true)


func _draw_side_drone_diagram(origin: Vector2) -> void:
	draw_rect(Rect2(origin.x - 28.0, origin.y - 26.0, 58.0, 44.0), Color(UI.BG_MAIN.r, UI.BG_MAIN.g, UI.BG_MAIN.b, 0.85), true)
	draw_line(origin + Vector2(-22.0, 12.0), origin + Vector2(24.0, 12.0), UI.BORDER_DEFAULT, 1.5)
	var sp_rad: float = deg_to_rad(spawn_pitch_deg)
	var body_dir := Vector2(cos(sp_rad), sin(sp_rad))
	var up_dir := Vector2(sin(sp_rad), -cos(sp_rad))
	var p_back: Vector2 = origin - body_dir * 12.0
	var p_front: Vector2 = origin + body_dir * 12.0
	draw_line(p_back, p_front, UI.AXIS_THROTTLE, 3.0)
	draw_line(origin, origin + up_dir * 16.0, UI.ACCENT_PRIMARY, 1.8)
	var net_rad: float = deg_to_rad(get_net_camera_pitch_deg())
	var look_dir := Vector2(cos(net_rad), -sin(net_rad))
	draw_line(origin + body_dir * 6.0, origin + body_dir * 6.0 + look_dir * 18.0, UI.AXIS_PITCH, 1.5)
