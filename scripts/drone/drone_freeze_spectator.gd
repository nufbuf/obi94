class_name DroneFreezeSpectator
extends RefCounted

# ==============================================================================
# DroneFreezeSpectator — Модуль заморозки и камеры зрителя для «Заморозки» (П5б, Этап 3)
# - Блокировка полёта и фиксация позы при заморозке + ледяная виньетка
# - SpectatorCamera (top_level = true, PHYSICS_INTERPOLATION_MODE_OFF):
#   собственная сфера / 3-е лицо союзника / 1-е лицо союзника (по формулам demo_viewer.gd)
# - Переключение при смерти через 1.5 с на живого незамороженного союзника
# - Безопасная обработка ввода (не перехватывает при открытом чате и Esc-паузе)
# - Гарантированный сброс всех флагов и возврат drone.camera.current = true
# ==============================================================================

const UITheme := preload("res://ui/theme/ui_theme.tres")
const UI := preload("res://ui/ui_constants.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

enum ViewMode {
	OWN_SPHERE = 0,
	ALLY_THIRD_PERSON = 1,
	ALLY_FIRST_PERSON = 2,
}

const DEAD_AUTO_SWITCH_DELAY: float = 1.5

var drone: Node = null

var is_local_frozen: bool = false
var is_local_dead: bool = false
var spectator_active: bool = false
var view_mode: int = ViewMode.OWN_SPHERE
var target_pid: int = -1
var dead_auto_switch_timer: float = 0.0
var frozen_position: Vector3 = Vector3.ZERO
var frozen_basis: Basis = Basis.IDENTITY

var spectator_camera: Camera3D = null
var _chase_dir: Vector3 = Vector3.FORWARD
var _chase_snap: bool = true
var _hidden_proxy_model: Node3D = null
var _hidden_proxy_node: Node3D = null

var _ice_vignette: ColorRect = null
var _spec_bar: PanelContainer = null
var _spec_bar_sb: ChamferStyleBox = null
var _top_accent: ColorRect = null
var _status_badge: PanelContainer = null
var _status_badge_sb: ChamferStyleBox = null
var _lbl_status: Label = null
var _lbl_target: Label = null
var _btn_prev: Button = null
var _btn_next: Button = null
var _btn_view_mode: Button = null
var _reticle_saved: bool = false
var _reticle_was_visible: bool = true

static var _cached_ice_vig_shader: Shader = null


func _init(p_drone: Node) -> void:
	drone = p_drone


static func _get_ice_vignette_shader() -> Shader:
	if _cached_ice_vig_shader != null:
		return _cached_ice_vig_shader
	_cached_ice_vig_shader = Shader.new()
	_cached_ice_vig_shader.code = """shader_type canvas_item;

uniform float strength : hint_range(0.0, 1.0) = 0.72;
uniform vec4 ice_color : source_color = vec4(0.32, 0.84, 1.0, 1.0);

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered);
	float vig = smoothstep(0.52, 1.25, dist) * strength;
	COLOR = vec4(ice_color.rgb, clamp(vig * 0.55, 0.0, 0.65));
}
"""
	return _cached_ice_vig_shader


func _ensure_camera() -> void:
	if spectator_camera != null and is_instance_valid(spectator_camera):
		return
	if drone == null or not is_instance_valid(drone):
		return
	spectator_camera = Camera3D.new()
	spectator_camera.name = "FreezeSpectatorCamera"
	spectator_camera.top_level = true
	spectator_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spectator_camera.current = false
	var cam_node := drone.get("camera") as Camera3D
	if cam_node != null and is_instance_valid(cam_node):
		spectator_camera.fov = cam_node.fov
		spectator_camera.near = cam_node.near
		spectator_camera.far = cam_node.far
	drone.add_child(spectator_camera)


func _make_chip_style(fill_col: Color, border_col: Color, cut: float = 5.0, border_w: float = 1.4) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.cut_size = cut
	sb.border_width = border_w
	sb.corner_brackets = false
	sb.fill_color = fill_col
	sb.border_color = border_col
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func _apply_chip_button_theme(btn: Button, accent_col: Color, active: bool = false) -> void:
	if btn == null:
		return
	var norm_fill: Color = Color(accent_col.r, accent_col.g, accent_col.b, 0.20) if active else Color(0.08, 0.11, 0.17, 0.90)
	var norm_border: Color = accent_col if active else Color(accent_col.r, accent_col.g, accent_col.b, 0.65)
	var hov_fill: Color = Color(accent_col.r, accent_col.g, accent_col.b, 0.30)
	var prs_fill: Color = Color(accent_col.r, accent_col.g, accent_col.b, 0.42)
	var sb_norm: ChamferStyleBox = _make_chip_style(norm_fill, norm_border, 5.0, 1.4)
	var sb_hov: ChamferStyleBox = _make_chip_style(hov_fill, accent_col, 5.0, 1.6)
	var sb_prs: ChamferStyleBox = _make_chip_style(prs_fill, accent_col, 5.0, 1.8)
	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hov)
	btn.add_theme_stylebox_override("pressed", sb_prs)
	btn.add_theme_stylebox_override("focus", sb_hov)
	btn.add_theme_color_override("font_color", accent_col if active else UI.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)


func _ensure_ui() -> void:
	if drone == null or not is_instance_valid(drone):
		return
	var hud: Node = drone.get_node_or_null("HUD")
	if hud == null:
		return

	if _ice_vignette == null or not is_instance_valid(_ice_vignette):
		_ice_vignette = ColorRect.new()
		_ice_vignette.name = "FreezeIceVignette"
		_ice_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_ice_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = _get_ice_vignette_shader()
		_ice_vignette.material = mat
		_ice_vignette.visible = false
		hud.add_child(_ice_vignette)
		hud.move_child(_ice_vignette, 0)

	if _spec_bar == null or not is_instance_valid(_spec_bar):
		_spec_bar = PanelContainer.new()
		_spec_bar.name = "FreezeSpectatorBar"
		_spec_bar.theme = UITheme
		_spec_bar.anchor_left = 0.5
		_spec_bar.anchor_right = 0.5
		_spec_bar.anchor_top = 1.0
		_spec_bar.anchor_bottom = 1.0
		_spec_bar.offset_left = -260.0
		_spec_bar.offset_right = 260.0
		_spec_bar.offset_top = -160.0
		_spec_bar.offset_bottom = -114.0
		_spec_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_spec_bar.mouse_filter = Control.MOUSE_FILTER_PASS

		_spec_bar_sb = ChamferStyleBox.new()
		_spec_bar_sb.cut_size = UI.CUT_SM
		_spec_bar_sb.border_width = 1.6
		_spec_bar_sb.corner_brackets = true
		_spec_bar_sb.fill_color = Color(0.045, 0.068, 0.11, 0.92)
		_spec_bar_sb.border_color = Color(0.35, 0.85, 1.0, 0.88)
		_spec_bar_sb.content_margin_left = 12.0
		_spec_bar_sb.content_margin_right = 12.0
		_spec_bar_sb.content_margin_top = 6.0
		_spec_bar_sb.content_margin_bottom = 7.0
		_spec_bar.add_theme_stylebox_override("panel", _spec_bar_sb)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		_spec_bar.add_child(vb)

		_top_accent = ColorRect.new()
		_top_accent.custom_minimum_size = Vector2(0.0, 2.0)
		_top_accent.color = Color(0.38, 0.90, 1.0, 0.92)
		_top_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(_top_accent)

		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)
		vb.add_child(row)

		_status_badge = PanelContainer.new()
		_status_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_status_badge_sb = _make_chip_style(Color(0.14, 0.34, 0.46, 0.55), Color(0.42, 0.92, 1.0, 0.90), 5.0, 1.2)
		_status_badge_sb.content_margin_left = 8.0
		_status_badge_sb.content_margin_right = 8.0
		_status_badge_sb.content_margin_top = 3.0
		_status_badge_sb.content_margin_bottom = 3.0
		_status_badge.add_theme_stylebox_override("panel", _status_badge_sb)
		row.add_child(_status_badge)

		_lbl_status = Label.new()
		_lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_lbl_status.add_theme_font_size_override("font_size", 11)
		_lbl_status.add_theme_color_override("font_color", Color(0.75, 0.96, 1.0))
		_lbl_status.text = I18nScript.t("❄ FROZEN")
		_status_badge.add_child(_lbl_status)

		var sep := ColorRect.new()
		sep.custom_minimum_size = Vector2(1.0, 22.0)
		sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sep.color = Color(1.0, 1.0, 1.0, 0.16)
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sep)

		_btn_prev = Button.new()
		_btn_prev.text = "◀"
		_btn_prev.tooltip_text = I18nScript.t("Previous ally (RMB)")
		_btn_prev.custom_minimum_size = Vector2(32.0, 28.0)
		_btn_prev.focus_mode = Control.FOCUS_NONE
		_btn_prev.add_theme_font_size_override("font_size", 12)
		_apply_chip_button_theme(_btn_prev, Color(0.42, 0.90, 1.0), false)
		_btn_prev.pressed.connect(func() -> void: cycle_target(-1))
		row.add_child(_btn_prev)

		_lbl_target = Label.new()
		_lbl_target.custom_minimum_size = Vector2(138.0, 0.0)
		_lbl_target.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl_target.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_lbl_target.clip_text = true
		_lbl_target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_lbl_target.add_theme_font_size_override("font_size", 13)
		_lbl_target.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		_lbl_target.text = I18nScript.t("My sphere")
		row.add_child(_lbl_target)

		_btn_next = Button.new()
		_btn_next.text = "▶"
		_btn_next.tooltip_text = I18nScript.t("Next ally (LMB)")
		_btn_next.custom_minimum_size = Vector2(32.0, 28.0)
		_btn_next.focus_mode = Control.FOCUS_NONE
		_btn_next.add_theme_font_size_override("font_size", 12)
		_apply_chip_button_theme(_btn_next, Color(0.42, 0.90, 1.0), false)
		_btn_next.pressed.connect(func() -> void: cycle_target(1))
		row.add_child(_btn_next)

		_btn_view_mode = Button.new()
		_btn_view_mode.text = I18nScript.t("3RD PERSON [V]")
		_btn_view_mode.custom_minimum_size = Vector2(124.0, 28.0)
		_btn_view_mode.focus_mode = Control.FOCUS_NONE
		_btn_view_mode.add_theme_font_size_override("font_size", 11)
		_apply_chip_button_theme(_btn_view_mode, UI.ACCENT_PRIMARY, false)
		_btn_view_mode.pressed.connect(func() -> void: toggle_first_third_person())
		row.add_child(_btn_view_mode)

		_spec_bar.visible = false
		hud.add_child(_spec_bar)


func enter_frozen(p_frozen_pos: Vector3, p_frozen_basis: Basis = Basis.IDENTITY) -> void:
	if drone == null or not is_instance_valid(drone):
		return
	_ensure_camera()
	_ensure_ui()

	is_local_frozen = true
	is_local_dead = false
	spectator_active = true
	dead_auto_switch_timer = 0.0
	frozen_position = p_frozen_pos
	frozen_basis = p_frozen_basis if p_frozen_basis != Basis.IDENTITY else drone.global_transform.basis
	target_pid = -1
	view_mode = ViewMode.OWN_SPHERE
	_chase_snap = true

	drone.is_frozen = true
	drone.velocity = Vector3.ZERO
	if drone.get("flight_model") != null:
		drone.flight_model.velocity = Vector3.ZERO
	if drone.get("player_state") != null:
		drone.player_state.is_frozen = true
	var dvm := drone.get("drone_visual_model") as Node3D
	if dvm != null and is_instance_valid(dvm):
		dvm.visible = true
	var ice_node := drone.get("local_ice_sphere") as Node3D
	if ice_node != null and ice_node.has_method("set_frozen"):
		ice_node.set_frozen(true)
	if ice_node != null and ice_node.has_method("set_unfreeze_progress"):
		ice_node.set_unfreeze_progress(0.0, true)

	_activate_spectator_camera()
	if _ice_vignette:
		_ice_vignette.visible = true
	if _spec_bar:
		_spec_bar.visible = true
	_sync_reticle_visibility()
	_sync_mouse_cursor()
	_refresh_bar_labels()


func enter_dead() -> void:
	if drone == null or not is_instance_valid(drone):
		return
	_ensure_camera()
	_ensure_ui()

	is_local_frozen = false
	is_local_dead = true
	spectator_active = true
	dead_auto_switch_timer = DEAD_AUTO_SWITCH_DELAY
	target_pid = -1
	view_mode = ViewMode.OWN_SPHERE
	_chase_snap = true

	drone.is_frozen = false
	if drone.get("player_state") != null:
		drone.player_state.is_frozen = false
	var ds := drone.get("death_screen") as Control
	if ds != null and is_instance_valid(ds):
		ds.visible = false
	var ice_node := drone.get("local_ice_sphere") as Node3D
	if ice_node != null and ice_node.has_method("reset_visuals"):
		ice_node.reset_visuals()

	_activate_spectator_camera()
	if _ice_vignette:
		_ice_vignette.visible = false
	if _spec_bar:
		_spec_bar.visible = true
	_sync_reticle_visibility()
	_sync_mouse_cursor()
	_refresh_bar_labels()


func _activate_spectator_camera() -> void:
	if spectator_camera == null or not is_instance_valid(spectator_camera):
		return
	var cam_node := drone.get("camera") as Camera3D
	if cam_node != null and is_instance_valid(cam_node):
		spectator_camera.fov = cam_node.fov
		spectator_camera.global_transform = cam_node.global_transform
		cam_node.current = false
	spectator_camera.current = true


func get_available_targets() -> Array:
	var targets: Array = []
	if drone == null or not is_instance_valid(drone):
		return targets
	if is_local_frozen:
		targets.append({"pid": -1, "name": I18nScript.t("My sphere"), "node": drone})

	var remote_dict = drone.get("remote_drones")
	if remote_dict is Dictionary:
		var ally_pids: Array[int] = []
		for pid_key in remote_dict.keys():
			var proxy = remote_dict[pid_key]
			if proxy == null or not is_instance_valid(proxy):
				continue
			if not bool(proxy.get("is_teammate")):
				continue
			if bool(proxy.get("is_dead")) or bool(proxy.get("is_frozen")):
				continue
			ally_pids.append(int(pid_key))
		ally_pids.sort()
		for apid in ally_pids:
			var p = remote_dict[apid]
			var pname: String = str(p.get("player_name")) if p.get("player_name") != null else (I18nScript.t("Player %d") % apid)
			targets.append({"pid": apid, "name": pname, "node": p})
	return targets


func cycle_target(dir: int) -> int:
	if not spectator_active:
		return target_pid
	var targets: Array = get_available_targets()
	if targets.is_empty():
		target_pid = -1
		view_mode = ViewMode.OWN_SPHERE
		_refresh_bar_labels()
		return target_pid

	var cur_idx: int = -1
	for i in range(targets.size()):
		if int(targets[i]["pid"]) == target_pid:
			cur_idx = i
			break

	var step: int = 1 if dir >= 0 else -1
	var next_idx: int = 0 if cur_idx < 0 else posmod(cur_idx + step, targets.size())
	target_pid = int(targets[next_idx]["pid"])
	if target_pid == -1:
		view_mode = ViewMode.OWN_SPHERE
	elif view_mode == ViewMode.OWN_SPHERE:
		view_mode = ViewMode.ALLY_THIRD_PERSON
	_chase_snap = true
	_restore_hidden_proxy_model()
	_sync_reticle_visibility()
	_refresh_bar_labels()
	return target_pid


func toggle_first_third_person() -> int:
	if not spectator_active or target_pid == -1:
		return view_mode
	if view_mode == ViewMode.ALLY_THIRD_PERSON:
		view_mode = ViewMode.ALLY_FIRST_PERSON
	else:
		view_mode = ViewMode.ALLY_THIRD_PERSON
		_restore_hidden_proxy_model()
		_chase_snap = true
	_sync_reticle_visibility()
	_refresh_bar_labels()
	return view_mode


func _sync_reticle_visibility() -> void:
	if drone == null or not is_instance_valid(drone):
		return
	var reticle := drone.get_node_or_null("HUD/Reticle") as Control
	if reticle == null:
		return
	if spectator_active:
		if not _reticle_saved:
			_reticle_was_visible = reticle.visible
			_reticle_saved = true
		reticle.visible = (view_mode == ViewMode.ALLY_FIRST_PERSON and target_pid != -1)
	elif _reticle_saved:
		reticle.visible = _reticle_was_visible
		_reticle_saved = false


func is_input_blocked() -> bool:
	if drone == null or not is_instance_valid(drone):
		return true
	var chat_mod = drone.get("mod_chat")
	if chat_mod != null and chat_mod.has_method("is_chat_open") and chat_mod.is_chat_open():
		return true
	var pm := drone.get("pause_menu") as Control
	if pm != null and is_instance_valid(pm) and pm.visible:
		return true
	var egs := drone.get("end_game_scoreboard") as Control
	if egs != null and is_instance_valid(egs) and egs.visible:
		return true
	if bool(drone.get("is_paused")):
		return true
	return false


func _sync_mouse_cursor() -> void:
	if not spectator_active:
		return
	if drone != null and is_instance_valid(drone) and drone.has_method("_apply_mouse_capture"):
		drone._apply_mouse_capture()
	elif Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func handle_input(event: InputEvent) -> bool:
	if not spectator_active or is_input_blocked():
		return false
	if event is InputEventMouseButton and event.pressed:
		if _spec_bar != null and is_instance_valid(_spec_bar) and _spec_bar.visible:
			if _spec_bar.get_global_rect().has_point((event as InputEventMouseButton).position):
				return false
		if event.button_index == MOUSE_BUTTON_LEFT:
			cycle_target(1)
			return true
		if event.button_index == MOUSE_BUTTON_RIGHT:
			cycle_target(-1)
			return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_V or event.physical_keycode == KEY_V:
			toggle_first_third_person()
			return true
	return false


func _find_target_node(targets: Array) -> Node3D:
	for t in targets:
		if int(t["pid"]) == target_pid:
			return t["node"] as Node3D
	return null


func update(delta: float) -> void:
	if not spectator_active or drone == null or not is_instance_valid(drone):
		return

	var pm := drone.get("pause_menu") as Control
	var paused_now: bool = bool(drone.get("is_paused")) or (pm != null and is_instance_valid(pm) and pm.visible)
	if not paused_now and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		_sync_mouse_cursor()

	if is_local_dead and _lbl_status != null:
		_lbl_status.text = _format_dead_status_text()

	var targets: Array = get_available_targets()
	if is_local_dead and dead_auto_switch_timer > 0.0:
		dead_auto_switch_timer = maxf(0.0, dead_auto_switch_timer - delta)
		if dead_auto_switch_timer > 0.0:
			_update_camera_transform(drone as Node3D, delta)
			return
		if not targets.is_empty():
			target_pid = int(targets[0]["pid"])
			view_mode = ViewMode.ALLY_THIRD_PERSON
			_chase_snap = true
			_sync_reticle_visibility()
			_refresh_bar_labels()

	var target_node: Node3D = _find_target_node(targets)
	if target_node == null or not is_instance_valid(target_node):
		if not targets.is_empty():
			target_pid = int(targets[0]["pid"])
			view_mode = ViewMode.OWN_SPHERE if target_pid == -1 else ViewMode.ALLY_THIRD_PERSON
			target_node = targets[0]["node"] as Node3D
			_chase_snap = true
			_restore_hidden_proxy_model()
			_sync_reticle_visibility()
			_refresh_bar_labels()
		else:
			target_pid = -1
			view_mode = ViewMode.OWN_SPHERE
			target_node = drone as Node3D
			_sync_reticle_visibility()
			_refresh_bar_labels()

	_update_camera_transform(target_node, delta)


func _update_camera_transform(target_node: Node3D, delta: float) -> void:
	if spectator_camera == null or not is_instance_valid(spectator_camera):
		return
	if target_node == null or not is_instance_valid(target_node):
		return

	var cam_node := drone.get("camera") as Camera3D
	if cam_node != null and is_instance_valid(cam_node):
		spectator_camera.fov = cam_node.fov

	if view_mode == ViewMode.ALLY_FIRST_PERSON and target_pid != -1:
		var tilt_deg: float = float(drone.get("camera_tilt_angle")) if drone.get("camera_tilt_angle") != null else 25.0
		var tilt_basis := Basis(Vector3.RIGHT, deg_to_rad(tilt_deg))
		spectator_camera.global_position = target_node.global_position + target_node.global_transform.basis * Vector3(0.0, 0.05, -0.10)
		spectator_camera.global_transform.basis = (target_node.global_transform.basis * tilt_basis).orthonormalized()
		if _hidden_proxy_node != target_node:
			_restore_hidden_proxy_model()
			_hidden_proxy_node = target_node
		var proxy_model := target_node.get("drone_model") as Node3D
		if proxy_model != null and is_instance_valid(proxy_model):
			_hidden_proxy_model = proxy_model
			proxy_model.visible = false
		if target_node.has_method("set_spectator_hide_debug_meshes"):
			target_node.set_spectator_hide_debug_meshes(true)
		else:
			var cdm := target_node.get("collision_debug_mesh") as Node3D
			if cdm != null and is_instance_valid(cdm):
				cdm.visible = false
			var hdm := target_node.get("hitbox_debug_mesh") as Node3D
			if hdm != null and is_instance_valid(hdm):
				hdm.visible = false
		return

	_restore_hidden_proxy_model()
	var tp: Vector3 = target_node.global_position
	var basis_t: Basis = target_node.global_transform.basis
	var fwd: Vector3 = -basis_t.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	if basis_t.y.y > 0.0 and flat.length_squared() > 0.16:
		var target_dir: Vector3 = flat.normalized()
		if _chase_dir == Vector3.ZERO or _chase_snap:
			_chase_dir = target_dir
		else:
			var cur_yaw: float = atan2(_chase_dir.x, _chase_dir.z)
			var tgt_yaw: float = atan2(target_dir.x, target_dir.z)
			var blend: float = clampf(1.0 - exp(-delta * 6.0), 0.0, 1.0)
			var next_yaw: float = lerp_angle(cur_yaw, tgt_yaw, blend)
			_chase_dir = Vector3(sin(next_yaw), 0.0, cos(next_yaw))
	elif _chase_dir == Vector3.ZERO:
		_chase_dir = Vector3.FORWARD
	_chase_snap = false

	spectator_camera.global_position = tp - _chase_dir * 3.8 + Vector3.UP * 1.4
	var look_target: Vector3 = tp + Vector3.UP * 0.35
	if spectator_camera.global_position.distance_squared_to(look_target) > 0.001:
		spectator_camera.look_at(look_target, Vector3.UP)


func _restore_hidden_proxy_model() -> void:
	if _hidden_proxy_model != null and is_instance_valid(_hidden_proxy_model):
		_hidden_proxy_model.visible = true
	_hidden_proxy_model = null
	if _hidden_proxy_node != null and is_instance_valid(_hidden_proxy_node):
		if _hidden_proxy_node.has_method("set_spectator_hide_debug_meshes"):
			_hidden_proxy_node.set_spectator_hide_debug_meshes(false)
		elif _hidden_proxy_node.has_method("_update_debug_meshes"):
			_hidden_proxy_node._update_debug_meshes(false)
	_hidden_proxy_node = null


func _format_dead_status_text() -> String:
	if drone != null and is_instance_valid(drone):
		var mgr = drone.get("freeze_tag_manager")
		if mgr != null and is_instance_valid(mgr) and bool(mgr.get("respawn_enabled")) and mgr.has_method("get_respawn_time_left"):
			var lpid: int = int(drone.get("net_peer_id")) if drone.get("net_peer_id") != null else 1
			var left_s: float = float(mgr.get_respawn_time_left(lpid))
			if left_s > 0.0:
				if mgr.has_method("get_runner_respawns_left") and int(mgr.get_runner_respawns_left(lpid)) == 0:
					return I18nScript.t("⏱ RESPAWN %dS (LAST)") % int(ceil(left_s))
				return I18nScript.t("⏱ RESPAWN %dS") % int(ceil(left_s))
			if mgr.has_method("is_respawn_limit_reached") and mgr.is_respawn_limit_reached(lpid):
				return I18nScript.t("✕ OUT (LIMIT)")
	return I18nScript.t("✕ OUT")


func _refresh_bar_labels() -> void:
	var accent: Color = Color(0.38, 0.90, 1.0) if is_local_frozen else Color(1.0, 0.36, 0.30)
	if _spec_bar_sb != null:
		_spec_bar_sb.border_color = Color(accent.r, accent.g, accent.b, 0.88)
		if _spec_bar:
			_spec_bar.queue_redraw()
	if _top_accent != null:
		_top_accent.color = Color(accent.r, accent.g, accent.b, 0.92)
	if _status_badge_sb != null:
		_status_badge_sb.fill_color = Color(accent.r, accent.g, accent.b, 0.16)
		_status_badge_sb.border_color = Color(accent.r, accent.g, accent.b, 0.88)
		if _status_badge:
			_status_badge.queue_redraw()
	if _lbl_status:
		_lbl_status.text = I18nScript.t("❄ FROZEN") if is_local_frozen else _format_dead_status_text()
		_lbl_status.add_theme_color_override("font_color", accent)
	if _lbl_target:
		var targets: Array = get_available_targets()
		var tname: String = I18nScript.t("My sphere") if is_local_frozen else I18nScript.t("Waiting...")
		for t in targets:
			if int(t["pid"]) == target_pid:
				tname = str(t["name"])
				break
		_lbl_target.text = tname
	if _btn_view_mode:
		_btn_view_mode.visible = (target_pid != -1)
		var is_fp: bool = (view_mode == ViewMode.ALLY_FIRST_PERSON)
		_btn_view_mode.text = I18nScript.t("1ST PERSON [V]") if is_fp else I18nScript.t("3RD PERSON [V]")
		_apply_chip_button_theme(_btn_view_mode, UI.ACCENT_PRIMARY if is_fp else Color(0.42, 0.90, 1.0), is_fp)


func reset_all() -> void:
	is_local_frozen = false
	is_local_dead = false
	spectator_active = false
	view_mode = ViewMode.OWN_SPHERE
	target_pid = -1
	dead_auto_switch_timer = 0.0
	_chase_snap = true
	_restore_hidden_proxy_model()
	_sync_reticle_visibility()

	if drone != null and is_instance_valid(drone):
		drone.is_frozen = false
		if drone.get("player_state") != null:
			drone.player_state.is_frozen = false
		var dvm := drone.get("drone_visual_model") as Node3D
		if dvm != null and is_instance_valid(dvm):
			dvm.visible = false
		var ice_node := drone.get("local_ice_sphere") as Node3D
		if ice_node != null and ice_node.has_method("reset_visuals"):
			ice_node.reset_visuals()
		var cam_node := drone.get("camera") as Camera3D
		if cam_node != null and is_instance_valid(cam_node):
			cam_node.current = true

	if spectator_camera != null and is_instance_valid(spectator_camera):
		spectator_camera.current = false
	if _ice_vignette and is_instance_valid(_ice_vignette):
		_ice_vignette.visible = false
	if _spec_bar and is_instance_valid(_spec_bar):
		_spec_bar.visible = false
	var egs_end := drone.get("end_game_scoreboard") as Control if (drone != null and is_instance_valid(drone)) else null
	var end_open: bool = (egs_end != null and is_instance_valid(egs_end) and egs_end.visible)
	if not end_open and drone != null and is_instance_valid(drone) and drone.has_method("_apply_mouse_capture"):
		drone._apply_mouse_capture()
