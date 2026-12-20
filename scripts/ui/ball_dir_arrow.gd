extends Control

const CrosshairViewScript = preload("res://scripts/ui/crosshair_view.gd")

const DIST_NEAR: float = 8.0
const DIST_FAR: float = 75.0
const MIN_ALPHA: float = 0.28
const MAX_ALPHA: float = 1.0

var active: bool = false
var kind: int = 0
var _cam: Camera3D = null
var _target: Node3D = null
var _ang: float = 0.0
var _drawn_ang: float = NAN
var _drawn_kind: int = -1
var _needs_redraw: bool = true
var _shown: bool = false
var _ss: Node = null

func _ready() -> void:
	_ss = get_node_or_null("/root/SettingsService")
	if _ss and _ss.has_signal("crosshair_changed"):
		if not _ss.crosshair_changed.is_connected(_on_crosshair_settings_changed):
			_ss.crosshair_changed.connect(_on_crosshair_settings_changed)

func _on_crosshair_settings_changed() -> void:
	_needs_redraw = true

func setup(cam: Camera3D, target: Node3D, k: int) -> void:
	_cam = cam
	_target = target
	if kind != k:
		kind = k
		_needs_redraw = true
	active = true

func _process(delta: float) -> void:
	if not active or _cam == null or not is_instance_valid(_cam) or _target == null or not is_instance_valid(_target):
		visible = false
		_shown = false
		return
	var tp: Vector3 = _target.global_position
	var screen_c: Vector2 = get_viewport().get_visible_rect().size * 0.5
	if not _cam.is_position_behind(tp) and _cam.unproject_position(tp).distance_to(screen_c) < 110.0:
		visible = false
		_shown = false
		return
	var loc: Vector3 = _cam.global_transform.affine_inverse() * tp
	var d := Vector2(loc.x, -loc.y)
	if d.length_squared() < 0.0001:
		d = Vector2.UP
	var want: float = d.angle()
	var was_shown: bool = _shown
	if _shown:
		if absf(angle_difference(_ang, want)) < 0.0005:
			_ang = want
		else:
			_ang = lerp_angle(_ang, want, 1.0 - exp(-20.0 * delta))
	else:
		_ang = want
	_shown = true
	visible = true
	var dist: float = _cam.global_position.distance_to(tp)
	if _ss and _ss.has_method("get_marker_alpha"):
		modulate.a = _ss.get_marker_alpha(dist, DIST_NEAR, DIST_FAR, MIN_ALPHA)
	else:
		var dist_t: float = clampf((dist - DIST_NEAR) / (DIST_FAR - DIST_NEAR), 0.0, 1.0)
		modulate.a = lerpf(MAX_ALPHA, MIN_ALPHA, pow(dist_t, 0.85))
	if _needs_redraw or not was_shown or is_nan(_drawn_ang) or kind != _drawn_kind or absf(angle_difference(_ang, _drawn_ang)) >= 0.0015:
		_drawn_ang = _ang
		_drawn_kind = kind
		_needs_redraw = false
		queue_redraw()

func _draw() -> void:
	var dir := Vector2.from_angle(_ang)
	var msz: float = 12.0
	if _ss:
		msz = float(_ss.mark_size_free_ball) if kind == 0 else (float(_ss.mark_size_team_ball) if kind == 1 else float(_ss.mark_size_enemy_ball))
	var sc: float = msz / 12.0
	var custom_tex: Texture2D = _ss.get_custom_marker_texture(kind) if (_ss and _ss.has_method("get_custom_marker_texture")) else null
	draw_set_transform(size * 0.5 + dir * 94.0, 0.0, Vector2(sc, sc))
	CrosshairViewScript.draw_acid_ball_arrow(self, -dir * 94.0, dir, kind, 1.0, custom_tex)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
