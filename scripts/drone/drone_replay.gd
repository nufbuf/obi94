extends RefCounted

const DroneTrailScript = preload("res://scripts/drone_trail.gd")
const DroneModelBuilderScript = preload("res://scripts/drone/drone_model_builder.gd")
const UI_THEME = preload("res://ui/theme/ui_theme.tres")
const DroneHudDebugScript = preload("res://scripts/drone/drone_hud_debug.gd")
const GameRules = preload("res://autoload/game_rules.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")
const SOCCER_BALL_GHOST_SHADER = preload("res://shaders/soccer_ball_ghost.gdshader")
const BALL_XRAY_SHADER = preload("res://shaders/ball_xray.gdshader")
const REPLAY_POST_SEC: float = GameRules.REPLAY_POST_RECORD_SEC
const REPLAY_CAM_DIST: float = GameRules.REPLAY_CAM_DIST
const REPLAY_CAM_HEIGHT: float = GameRules.REPLAY_CAM_HEIGHT
const SLOWMO_SPEED: float = GameRules.REPLAY_SLOW_FACTOR

var d

var _replay_buf: Array = []
var _rec_ring: Array = []
var _rec_head: int = 0
var _rec_count: int = 0
var _rec_cap: int = 0
var _replay_rec_acc: float = 0.0
var _replay_active: bool = false
var _replay_can_skip: bool = false
var _last_crash_cd_sec: int = -1
var _replay_t: float = 0.0
var _replay_cur_speed: float = 1.0
var _replay_elapsed: float = 0.0
var _replay_ball: Node3D = null
var _replay_cam: Camera3D = null
var _replay_root: Node3D = null
var _replay_ball_ghost: MeshInstance3D = null
var _replay_ghosts: Dictionary = {}
var _replay_post_t: float = 0.0
var _replay_scorer_pid: int = -1
var _replay_follow_ball: bool = false
var _replay_cam_dir: Vector3 = Vector3.FORWARD
var _fixed_cam_offset_dir: Vector3 = Vector3.FORWARD
var _world_faded_materials: Dictionary = {}
var _fade_mat_cache: Dictionary = {}
var _fade_cached_alpha: float = -1.0
var _fade_scene_root: Node = null
var _fade_entries_cache: Array = []
var _replay_label: Label = null
var _replay_layer: CanvasLayer = null
var _replay_dt: float = 0.016
var _replay_sp_s: Vector3 = Vector3.ZERO
var _replay_vel_s: Vector3 = Vector3.ZERO
var _replay_look_s: Vector3 = Vector3.ZERO
var _replay_tr_backup: Dictionary = {}
var _crash_buf: Array = []
var _is_crash_replay: bool = false
var _replay_countdown_label: Label = null
var _replay_speed_mult: float = 1.0
var _death_time: float = 0.0
var _goal_time: float = 0.0
var _ball_search_time: float = 0.0
var _is_recording_death: bool = false
var _is_recording_goal: bool = false
var _replay_stick_left: Control = null
var _replay_stick_right: Control = null
var _event_frozen_target_pos: Vector3 = Vector3.ZERO
var _replay_badge_slowmo: Control = null
var _replay_hint_label: Label = null

func _init(p_drone) -> void:
	d = p_drone
	_rec_cap = int(ceil((GameRules.REPLAY_RECORD_SEC + REPLAY_POST_SEC + 2.0) * 65.0))
	_rec_ring.resize(_rec_cap)

func _rec_push(frame: Dictionary, now: float, max_age: float) -> void:
	if _rec_cap <= 0:
		return
	while _rec_count > 0 and now - float((_rec_ring[_rec_head] as Dictionary)["t"]) > max_age:
		_rec_ring[_rec_head] = null
		_rec_head = (_rec_head + 1) % _rec_cap
		_rec_count -= 1
	if _rec_count >= _rec_cap:
		_rec_head = (_rec_head + 1) % _rec_cap
		_rec_count -= 1
	var write_idx: int = (_rec_head + _rec_count) % _rec_cap
	_rec_ring[write_idx] = frame
	_rec_count += 1

func _rec_clear() -> void:
	while _rec_count > 0:
		_rec_ring[_rec_head] = null
		_rec_head = (_rec_head + 1) % _rec_cap
		_rec_count -= 1
	_rec_head = 0

func _rec_last_t() -> float:
	if _rec_count <= 0:
		return 0.0
	var last_idx: int = (_rec_head + _rec_count - 1) % _rec_cap
	return float((_rec_ring[last_idx] as Dictionary)["t"])

# ===== РЕПЛЕЙ =====
func _replay_update(delta: float) -> void:
	if _replay_active:
		_replay_play(delta)
		return
	if GameRules.is_duel():
		return
	if d.is_paused:
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if d.is_dead:
		if not _is_recording_death or (now - _death_time) >= REPLAY_POST_SEC:
			return
	elif d._post_goal_locked:
		if not _is_recording_goal or (now - _goal_time) >= REPLAY_POST_SEC:
			return
	else:
		_is_recording_goal = false

	_replay_rec_acc += delta
	if _replay_rec_acc < 1.0 / 60.0:
		return
	_replay_rec_acc = fmod(_replay_rec_acc, 1.0 / 60.0)
	if _replay_ball == null or not is_instance_valid(_replay_ball):
		if now - _ball_search_time >= 0.5:
			_ball_search_time = now
			if d.has_method("_get_ball"):
				_replay_ball = d._get_ball() as Node3D
			elif d.get_tree():
				var tree: SceneTree = d.get_tree()
				var sroot: Node = tree.current_scene if tree.current_scene else tree.root
				_replay_ball = sroot.find_child("FootballBall", true, false) as Node3D
	var d_trans: Transform3D = d.get_global_transform_interpolated() if d.has_method("get_global_transform_interpolated") else d.global_transform
	var local_st: Vector4 = d.mod_hud.last_stick_input if (d.mod_hud and "last_stick_input" in d.mod_hud) else Vector4.ZERO
	var ds: Array = [{"x": d_trans, "team": d.current_team, "pid": d.net_peer_id, "hb": d.player_state != null and d.player_state.has_ball, "cls": "hybrid", "dead": d.is_dead, "st": local_st}]
	for pid in d.remote_drones:
		var p = d.remote_drones[pid]
		if is_instance_valid(p) and p.is_inside_tree():
			var p_dead: bool = bool(p.is_dead) if "is_dead" in p else false
			var p_st: Vector4 = p.current_sticks if "current_sticks" in p else Vector4(p.target_thr * 2.0 - 1.0, 0.0, 0.0, 0.0)
			ds.append({"x": p.global_transform, "team": p.team, "pid": int(pid), "hb": p.has_ball, "cls": p.class_id, "dead": p_dead, "st": p_st})
	var bpos: Vector3 = _replay_ball.global_position if _replay_ball else Vector3.ZERO
	_rec_push({"t": now, "ball": bpos, "d": ds, "doors": _capture_door_states()}, now, GameRules.REPLAY_RECORD_SEC + REPLAY_POST_SEC)

func _on_drone_crashed() -> void:
	if GameRules.is_duel():
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	_death_time = now
	_is_recording_death = true
	var d_trans: Transform3D = d.get_global_transform_interpolated() if d.has_method("get_global_transform_interpolated") else d.global_transform
	var local_st: Vector4 = d.mod_hud.last_stick_input if (d.mod_hud and "last_stick_input" in d.mod_hud) else Vector4.ZERO
	var ds: Array = [{"x": d_trans, "team": d.current_team, "pid": d.net_peer_id, "hb": false, "cls": "hybrid", "dead": true, "st": local_st}]
	var bpos: Vector3 = _replay_ball.global_position if _replay_ball else Vector3.ZERO
	_rec_push({"t": now, "ball": bpos, "d": ds, "doors": _capture_door_states()}, now, GameRules.REPLAY_RECORD_SEC + REPLAY_POST_SEC)

var _doors_cache: Array = []
var _doors_cache_time: float = -10.0

func _capture_door_states() -> Array:
	var door_states: Array = []
	if d and is_instance_valid(d) and d.is_inside_tree():
		var tree: SceneTree = d.get_tree()
		if tree:
			# Кэш списка дверей: группу опрашиваем раз в секунду, а не 60 раз/с
			var t_now: float = Time.get_ticks_msec() / 1000.0
			if t_now - _doors_cache_time >= 1.0:
				_doors_cache_time = t_now
				_doors_cache = tree.get_nodes_in_group("airlock_doors")
			var doors = _doors_cache
			for dr in doors:
				if is_instance_valid(dr) and dr.has_method("get_replay_state"):
					door_states.append({
						"door": dr,
						"st": dr.get_replay_state()
					})
	return door_states

func _on_goal_scored() -> void:
	if GameRules.is_duel():
		return
	if _is_recording_goal:
		return
	_goal_time = Time.get_ticks_msec() / 1000.0
	_is_recording_goal = true

## Вырезает 8 секунд реплея вокруг события: 6 секунд до и 2 секунды после
func _slice_buffer_around_event(event_time: float, pre_sec: float = 6.0, post_sec: float = 2.0) -> Array:
	if _rec_count < 2:
		return []
	var t_start: float = event_time - pre_sec
	var t_end: float = event_time + post_sec
	var sliced: Array = []
	for idx in range(_rec_count):
		var f: Dictionary = _rec_ring[(_rec_head + idx) % _rec_cap]
		var ft: float = float(f["t"])
		if ft >= t_start - 0.05 and ft <= t_end + 0.05:
			sliced.append(f.duplicate(true))
	if sliced.size() < 2:
		for idx in range(_rec_count):
			var f_all: Dictionary = _rec_ring[(_rec_head + idx) % _rec_cap]
			sliced.append(f_all.duplicate(true))

	for f in sliced:
		f["t"] = float(f["t"]) - t_start

	var total_dur: float = pre_sec + post_sec
	if float(sliced[0]["t"]) > 0.0:
		var f0 = sliced[0].duplicate(true)
		f0["t"] = 0.0
		sliced.push_front(f0)
	else:
		sliced[0]["t"] = 0.0

	if float(sliced[sliced.size() - 1]["t"]) < total_dur:
		var fn = sliced[sliced.size() - 1].duplicate(true)
		fn["t"] = total_dur
		sliced.append(fn)
	else:
		sliced[sliced.size() - 1]["t"] = total_dur

	return sliced

func _crash_replay_start(duration_left: float = 8.0) -> void:
	if _replay_active or _rec_count < 2:
		return
	_is_recording_death = false
	var evt_t: float = _death_time
	if evt_t <= 0.0:
		evt_t = _rec_last_t() - GameRules.REPLAY_POST_EVENT_SEC
	_is_crash_replay = true
	# Буфер: 4.0 с до аварии (1.5 с нормы + 2.5 с в слоумо), 1.5 с после аварии
	_replay_buf = _slice_buffer_around_event(evt_t, GameRules.REPLAY_SLICE_PRE_SEC, GameRules.REPLAY_POST_EVENT_SEC)
	_rec_clear()
	_replay_speed_mult = 1.0
	_replay_start(true, d.net_peer_id, I18nScript.t("CRASH REPLAY"), duration_left)

func _crash_replay_update_countdown(sec: int) -> void:
	if _replay_countdown_label and is_instance_valid(_replay_countdown_label):
		if sec != _last_crash_cd_sec:
			_last_crash_cd_sec = sec
			_replay_countdown_label.text = I18nScript.t("Respawn in: %d s") % sec

func _replay_start(can_skip: bool, scorer_pid: int = -1, title_text: String = "", max_duration: float = -1.0, follow_ball: bool = false) -> void:
	if title_text.is_empty():
		title_text = I18nScript.t("GOAL REPLAY")
	_last_crash_cd_sec = -1
	if _replay_active:
		return
	if not _is_crash_replay:
		if _rec_count < 2:
			return
		_is_recording_goal = false
		var evt_t: float = _goal_time
		if evt_t <= 0.0:
			evt_t = _rec_last_t() - GameRules.REPLAY_POST_EVENT_SEC
		# Буфер: 4.0 с до гола (1.5 с нормы + 2.5 с в слоумо), 1.5 с после гола
		_replay_buf = _slice_buffer_around_event(evt_t, GameRules.REPLAY_SLICE_PRE_SEC, GameRules.REPLAY_POST_EVENT_SEC)
		_rec_clear()
		_replay_speed_mult = 1.0
	if _replay_buf.size() < 2:
		return
	var hud = d.get_node_or_null("HUD")
	_replay_active = true
	if d and d.has_method("set_lens_fx_enabled"):
		d.set_lens_fx_enabled(false)
	_replay_can_skip = can_skip
	_replay_elapsed = 0.0
	_replay_t = float(_replay_buf[0]["t"])
	_replay_cur_speed = 1.0
	_replay_scorer_pid = scorer_pid
	_replay_follow_ball = follow_ball and not _is_crash_replay
	var target_pos_init: Vector3 = Vector3.ZERO
	if _replay_buf.size() > 0:
		if _replay_follow_ball:
			var best_dt: float = 9999.0
			for f in _replay_buf:
				var dt_evt: float = absf(float(f["t"]) - GameRules.REPLAY_SLICE_PRE_SEC)
				if dt_evt < best_dt:
					best_dt = dt_evt
					target_pos_init = f["ball"] as Vector3
		else:
			for e in (_replay_buf[_replay_buf.size() - 1]["d"] as Array):
				if int(e["pid"]) == _replay_scorer_pid:
					target_pos_init = (e["x"] as Transform3D).origin
	var world_3d = d.get_world_3d() if (d != null and d.is_inside_tree()) else null
	_fixed_cam_offset_dir = _compute_best_camera_dir(target_pos_init, world_3d)
	_replay_cam_dir = _fixed_cam_offset_dir
	_replay_root = Node3D.new()
	_replay_root.top_level = true
	_replay_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	d.add_child(_replay_root)
	_replay_set_world_transparent(true)
	if d and is_instance_valid(d) and d.is_inside_tree() and d.get_tree():
		for dr in d.get_tree().get_nodes_in_group("airlock_doors"):
			if is_instance_valid(dr):
				dr.set("replay_active", true)
	var bm := SphereMesh.new()
	bm.radius = GameRules.BALL_RADIUS
	bm.height = GameRules.BALL_RADIUS * 2.0
	var bmat := ShaderMaterial.new()
	bmat.shader = SOCCER_BALL_GHOST_SHADER
	if BALL_XRAY_SHADER:
		var xm := ShaderMaterial.new()
		xm.shader = BALL_XRAY_SHADER
		bmat.next_pass = xm
	bm.material = bmat
	_replay_ball_ghost = MeshInstance3D.new()
	_replay_ball_ghost.mesh = bm
	_replay_root.add_child(_replay_ball_ghost)
	for f in _replay_buf:
		for e in (f["d"] as Array):
			var pid: int = int(e["pid"])
			if _replay_ghosts.has(pid):
				continue
			var cls: String = str(e["cls"])
			var team: String = str(e["team"])
			var col: Color = d.TEAM_COLORS.get(team, Color(0.2, 0.65, 1.0))
			var g := Node3D.new()
			_replay_root.add_child(g)
			var model: Node3D = DroneModelBuilderScript.build_simple(cls)
			var msc: float = DroneModelBuilderScript.get_class_scale(cls) * 1.5
			model.scale = Vector3(msc, msc, msc)
			model.position.y = DroneModelBuilderScript.get_visual_center_offset_y(msc)
			g.add_child(model)
			if model.has_method("set_team_color"):
				model.set_team_color(col)
			var tr = DroneTrailScript.new()
			g.add_child(tr)
			tr.set_team_color(col)
			g.set_meta("trail", tr)
			var nick := Label3D.new()
			nick.text = _replay_name_for(pid)
			nick.font = preload("res://ui/fonts/Oswald-Bold.ttf")
			nick.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			nick.no_depth_test = true
			nick.render_priority = 10
			nick.pixel_size = 0.006
			nick.font_size = 48
			nick.modulate = col.lerp(Color.WHITE, 0.58)
			nick.outline_modulate = Color(0.04, 0.05, 0.08, 0.96)
			nick.outline_size = 12
			_replay_root.add_child(nick)
			g.set_meta("nick", nick)

			var b_ico := UIIcons.make_sprite_3d("ball_carrier", 0.014, Color.WHITE, true, 15, false)
			b_ico.visible = false
			_replay_root.add_child(b_ico)
			g.set_meta("ball_icon", b_ico)

			var skull := UIIcons.make_sprite_3d("skull", 0.015, Color(1.0, 0.35, 0.35), false, 14, false)
			skull.visible = false
			_replay_root.add_child(skull)
			g.set_meta("skull", skull)

			_replay_ghosts[pid] = g
	if not _replay_ghosts.has(_replay_scorer_pid):
		_replay_scorer_pid = d.net_peer_id
	_replay_cam = Camera3D.new()
	_replay_cam.top_level = true
	_replay_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_replay_cam.fov = 80.0
	d.add_child(_replay_cam)
	_replay_cam.make_current()
	for p in d.remote_drones.values():
		if is_instance_valid(p):
			p.visible = false
	if _replay_ball and is_instance_valid(_replay_ball):
		_replay_ball.visible = false
	if hud:
		hud.visible = false
	_replay_layer = CanvasLayer.new()
	_replay_layer.layer = 120
	d.add_child(_replay_layer)
	_event_frozen_target_pos = Vector3.ZERO
	if _replay_layer:
		var panel := PanelContainer.new()
		panel.name = "ReplayBannerPanel"
		panel.theme = UI_THEME
		panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
		panel.anchor_left = 0.5
		panel.anchor_right = 0.5
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel.offset_top = 24.0
		panel.offset_left = -260.0
		panel.offset_right = 260.0
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var style := ChamferStyleBox.new()
		style.fill_color = Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.90)
		var accent_col: Color = UI.STATE_DANGER if _is_crash_replay else UI.ACCENT_PRIMARY
		style.border_color = accent_col
		style.border_width = 2.0
		style.cut_size = UI.CUT_BTN
		style.corner_brackets = true
		style.content_margin_left = 24
		style.content_margin_right = 24
		style.content_margin_top = 12
		style.content_margin_bottom = 12
		panel.add_theme_stylebox_override("panel", style)
		_replay_layer.add_child(panel)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 6)
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(vbox)

		var top_hbox := HBoxContainer.new()
		top_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		top_hbox.add_theme_constant_override("separation", 12)
		top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(top_hbox)

		_replay_label = Label.new()
		_replay_label.text = title_text
		_replay_label.theme_type_variation = &"LabelSection"
		_replay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_replay_label.add_theme_font_size_override("font_size", 24)
		_replay_label.add_theme_color_override("font_color", accent_col)
		_replay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_hbox.add_child(_replay_label)

		# Бейдж ⚡ SLOW-MO
		var badge := PanelContainer.new()
		badge.name = "SlowmoBadge"
		var b_style := ChamferStyleBox.new()
		b_style.fill_color = UI.ACCENT_PRIMARY
		b_style.border_width = 0.0
		b_style.cut_size = 4.0
		b_style.content_margin_left = 8
		b_style.content_margin_right = 8
		b_style.content_margin_top = 2
		b_style.content_margin_bottom = 2
		badge.add_theme_stylebox_override("panel", b_style)
		var b_lbl := Label.new()
		b_lbl.text = "SLOW-MO"
		b_lbl.add_theme_font_size_override("font_size", 12)
		b_lbl.add_theme_color_override("font_color", UI.TEXT_ON_ACCENT)
		badge.add_child(b_lbl)
		badge.visible = false
		top_hbox.add_child(badge)
		_replay_badge_slowmo = badge

		# Подсказка пропуска
		if can_skip:
			_replay_hint_label = Label.new()
			_replay_hint_label.text = I18nScript.t("[F / RMB / Space] — skip")
			_replay_hint_label.add_theme_font_size_override("font_size", 14)
			_replay_hint_label.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			_replay_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			vbox.add_child(_replay_hint_label)

		if _is_crash_replay:
			_replay_countdown_label = Label.new()
			_last_crash_cd_sec = int(ceil(max_duration if max_duration > 0.0 else 7.0))
			_replay_countdown_label.text = I18nScript.t("Respawn in: %d s") % _last_crash_cd_sec
			_replay_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_replay_countdown_label.add_theme_font_size_override("font_size", 16)
			_replay_countdown_label.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
			_replay_countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(_replay_countdown_label)

		if d.mod_hud:
			_replay_stick_left = d.mod_hud._make_stick_square(_replay_layer, -44.0, "THR/YAW")
			_replay_stick_right = d.mod_hud._make_stick_square(_replay_layer, +44.0, "PIT/ROL")
	_replay_apply(_replay_t, true)

func _get_replay_t_for_elapsed(elapsed: float) -> float:
	# 0.0 .. 1.5 с: обычная скорость 1.0x (прогресс буфера 0.0 .. 1.5)
	if elapsed <= GameRules.REPLAY_NORMAL_PRE_SEC:
		return elapsed
	# 1.5 .. 6.5 с: слоумо 0.5x (прогресс буфера от 1.5 до 4.0)
	# В 6.5 с реплея t буфера = 4.0 (момент гола или аварии)
	elif elapsed <= GameRules.REPLAY_SLOWMO_END_SEC:
		return GameRules.REPLAY_NORMAL_PRE_SEC + (elapsed - GameRules.REPLAY_NORMAL_PRE_SEC) * GameRules.REPLAY_SLOW_FACTOR
	# 6.5 .. 8.0 с: обычная скорость 1.0x после события (прогресс буфера от 4.0 до 5.5)
	else:
		return GameRules.REPLAY_SLICE_PRE_SEC + (elapsed - GameRules.REPLAY_SLOWMO_END_SEC)

func _replay_play(delta: float) -> void:
	_replay_elapsed += delta
	var max_time: float = GameRules.REPLAY_TOTAL_SEC
	if _replay_elapsed >= max_time or _replay_buf.size() < 2:
		_replay_stop()
		return
	var last_t: float = float(_replay_buf[_replay_buf.size() - 1]["t"])
	# Плавная смена скорости (1.0x ↔ слоумо) вместо мгновенного скачка — иначе картинка "дёргается" на стыках
	var target_speed: float = 1.0
	if _replay_elapsed >= GameRules.REPLAY_NORMAL_PRE_SEC and _replay_elapsed < GameRules.REPLAY_SLOWMO_END_SEC:
		target_speed = GameRules.REPLAY_SLOW_FACTOR
	_replay_cur_speed = move_toward(_replay_cur_speed, target_speed, 3.0 * delta)
	_replay_t = clampf(_replay_t + _replay_cur_speed * delta, 0.0, last_t)
	_replay_dt = delta
	_replay_apply(_replay_t, false)

	var is_slowmo: bool = (_replay_elapsed >= GameRules.REPLAY_NORMAL_PRE_SEC and _replay_elapsed < GameRules.REPLAY_SLOWMO_END_SEC)
	if _replay_badge_slowmo and is_instance_valid(_replay_badge_slowmo):
		_replay_badge_slowmo.visible = is_slowmo

	if _replay_label and is_instance_valid(_replay_label):
		var base_title: String = I18nScript.t("CRASH REPLAY") if _is_crash_replay else I18nScript.t("GOAL REPLAY")
		if _replay_label.text != base_title:
			_replay_label.text = base_title

	if _is_crash_replay and _replay_countdown_label and is_instance_valid(_replay_countdown_label):
		var cd_sec: int = int(ceil(max(0.0, GameRules.REPLAY_TOTAL_SEC - _replay_elapsed)))
		if cd_sec != _last_crash_cd_sec:
			_last_crash_cd_sec = cd_sec
			_replay_countdown_label.text = I18nScript.t("Respawn in: %d s") % cd_sec

func _compute_best_camera_dir(event_pos: Vector3, world_3d: World3D) -> Vector3:
	var approach_dir := Vector3.FORWARD
	if _replay_buf.size() >= 2:
		var p_first := event_pos
		var p_last := event_pos
		var found_first := false
		if _replay_follow_ball:
			for f in _replay_buf:
				var ft: float = float(f["t"])
				if ft >= 2.5 and ft <= 4.05:
					var pt_b: Vector3 = f["ball"] as Vector3
					if not found_first:
						p_first = pt_b
						found_first = true
					p_last = pt_b
			if not found_first:
				p_first = _replay_buf[0]["ball"] as Vector3
				p_last = _replay_buf[_replay_buf.size() - 1]["ball"] as Vector3
		else:
			for f in _replay_buf:
				for e in (f["d"] as Array):
					if int(e["pid"]) == _replay_scorer_pid:
						var pt: Vector3 = (e["x"] as Transform3D).origin
						if not found_first:
							p_first = pt
							found_first = true
						p_last = pt
		var delta_p: Vector3 = p_last - p_first
		delta_p.y = 0.0
		if delta_p.length_squared() > 0.1:
			approach_dir = delta_p.normalized()

	var fwd_flat := approach_dir
	if fwd_flat.length_squared() < 0.001:
		fwd_flat = Vector3.FORWARD

	# Кандидаты: позади курса, и под углами 28, -28, 55, -55 градусов
	var candidates: Array[Vector3] = [
		-fwd_flat,
		-fwd_flat.rotated(Vector3.UP, deg_to_rad(28.0)),
		-fwd_flat.rotated(Vector3.UP, deg_to_rad(-28.0)),
		-fwd_flat.rotated(Vector3.UP, deg_to_rad(55.0)),
		-fwd_flat.rotated(Vector3.UP, deg_to_rad(-55.0)),
	]

	if not world_3d or not world_3d.direct_space_state:
		return candidates[1]

	var space_state = world_3d.direct_space_state
	var best_dir = candidates[1]
	var best_score: float = -9999.0

	for i in range(candidates.size()):
		var c_dir: Vector3 = candidates[i]
		var cam_pos: Vector3 = event_pos - c_dir * REPLAY_CAM_DIST + Vector3.UP * REPLAY_CAM_HEIGHT
		var query := PhysicsRayQueryParameters3D.create(event_pos, cam_pos, 1)
		var hit: Dictionary = space_state.intersect_ray(query)

		var score: float = 0.0
		if hit.is_empty():
			score = 100.0
		else:
			var hit_dist: float = event_pos.distance_to(hit.get("position", cam_pos))
			score = hit_dist * 10.0

		if i == 0:
			score += 15.0
		elif i == 1 or i == 2:
			score += 25.0

		if score > best_score:
			best_score = score
			best_dir = c_dir

	return best_dir

func _get_camera_position(target_look: Vector3, heading: Vector3, world_3d: World3D) -> Vector3:
	var h := heading
	if h.length_squared() < 0.001:
		h = -Vector3.FORWARD
	else:
		h = h.normalized()
	var final_pos: Vector3 = target_look - h * REPLAY_CAM_DIST + Vector3.UP * REPLAY_CAM_HEIGHT
	if world_3d and world_3d.direct_space_state:
		var floor_query := PhysicsRayQueryParameters3D.create(final_pos, final_pos + Vector3.DOWN * 0.5, 1)
		var floor_hit: Dictionary = world_3d.direct_space_state.intersect_ray(floor_query)
		if not floor_hit.is_empty():
			final_pos.y = maxf(final_pos.y, float(floor_hit["position"].y) + 0.35)

	return final_pos

func _replay_apply(t: float, snap: bool) -> void:
	var i: int = 0
	while i < _replay_buf.size() - 2 and float(_replay_buf[i + 1]["t"]) <= t:
		i += 1
	var a: Dictionary = _replay_buf[i]
	var b: Dictionary = _replay_buf[mini(i + 1, _replay_buf.size() - 1)]
	var span: float = maxf(0.0001, float(b["t"]) - float(a["t"]))
	var k: float = clampf((t - float(a["t"])) / span, 0.0, 1.0)
	var bp: Vector3 = (a["ball"] as Vector3).lerp(b["ball"] as Vector3, k)
	_replay_ball_ghost.global_position = bp
	if a.has("doors"):
		for entry in (a["doors"] as Array):
			var dr = entry.get("door")
			var st = entry.get("st")
			if is_instance_valid(dr) and dr.has_method("apply_replay_state"):
				dr.apply_replay_state(st)
	var bmap: Dictionary = {}
	for e in (b["d"] as Array):
		bmap[int(e["pid"])] = e
	var seen: Dictionary = {}
	var carried: bool = false
	var cpos: Vector3 = bp
	var target_pos: Vector3 = bp
	var target_basis: Basis = Basis.IDENTITY
	var target_found: bool = false
	var target_sticks: Vector4 = Vector4.ZERO
	for e in (a["d"] as Array):
		var pid: int = int(e["pid"])
		var g: Node3D = _replay_ghosts.get(pid)
		if g == null:
			continue
		seen[pid] = true
		var xa: Transform3D = e["x"]
		var pos: Vector3 = xa.origin
		var vel: Vector3 = Vector3.ZERO
		var bas: Basis = xa.basis.orthonormalized()
		if bmap.has(pid):
			var xb: Transform3D = (bmap[pid] as Dictionary)["x"]
			pos = xa.origin.lerp(xb.origin, k)
			vel = (xb.origin - xa.origin) / span
			bas = Basis(xa.basis.get_rotation_quaternion().slerp(xb.basis.get_rotation_quaternion(), k))
		var is_dead_now: bool = bool(e.get("dead", false))
		var was_dead: bool = bool(g.get_meta("was_dead", false))
		if snap:
			was_dead = is_dead_now
			g.set_meta("was_dead", was_dead)

		if not was_dead and is_dead_now:
			g.set_meta("was_dead", true)
			DroneModelBuilderScript.spawn_explosion(_replay_root, pos, true)

		g.global_transform = Transform3D(bas, pos)
		var nk = g.get_meta("nick", null)
		var b_ico = g.get_meta("ball_icon", null)
		var tr = g.get_meta("trail")
		if snap and tr:
			tr.clear_trail()

		var g_model = g.get_child(0) if g.get_child_count() > 0 else null
		var skull = g.get_meta("skull", null)

		var is_carrier_now: bool = bool(e.get("hb", false))
		if is_dead_now:
			g.visible = true
			if g_model and g_model.has_method("set_dead_visual"):
				g_model.set_dead_visual(true)
			DroneModelBuilderScript.remove_outline(g)
			if nk:
				(nk as Label3D).visible = false
			if b_ico:
				(b_ico as Node3D).visible = false
			if skull:
				(skull as Node3D).visible = true
				(skull as Node3D).global_position = pos + Vector3(0.0, 0.65, 0.0)
			if tr:
				tr.clear_trail()
		else:
			g.visible = true
			if g_model and g_model.has_method("set_dead_visual"):
				g_model.set_dead_visual(false)
			if skull:
				(skull as Node3D).visible = false
			if nk:
				(nk as Label3D).visible = true
				(nk as Label3D).global_position = pos + Vector3(0.0, 1.0, 0.0)
			if b_ico:
				(b_ico as Node3D).visible = is_carrier_now
				if is_carrier_now:
					(b_ico as Node3D).global_position = pos + Vector3(0.0, 1.45, 0.0)
			if tr:
				tr.set_active(vel)
			if g_model and g_model.has_method("spin_propellers"):
				var is_slowmo: bool = (_replay_elapsed >= GameRules.REPLAY_NORMAL_PRE_SEC and _replay_elapsed < GameRules.REPLAY_SLOWMO_END_SEC)
				var prop_time_scale: float = GameRules.REPLAY_SLOW_FACTOR if is_slowmo else 1.0
				g_model.spin_propellers(clampf(_replay_dt, 0.001, 0.1) * prop_time_scale, 1.0)

		if is_carrier_now:
			carried = true
			cpos = pos
		if pid == _replay_scorer_pid:
			if is_dead_now and t >= GameRules.REPLAY_SLICE_PRE_SEC:
				if not g.has_meta("freeze_pos"):
					g.set_meta("freeze_pos", pos)
				pos = g.get_meta("freeze_pos")
				g.global_position = pos
			target_pos = pos
			target_basis = bas
			target_found = true
			var st_a: Vector4 = e.get("st", Vector4.ZERO)
			var st_b: Vector4 = (bmap[pid] as Dictionary).get("st", st_a) if bmap.has(pid) else st_a
			target_sticks = st_a.lerp(st_b, k)

	if _replay_follow_ball:
		target_pos = bp
		target_found = true
	elif not target_found:
		var my_g: Node3D = _replay_ghosts.get(d.net_peer_id)
		if my_g and my_g.visible:
			target_pos = my_g.global_position
			target_basis = my_g.global_transform.basis
			target_found = true
			var my_st_a: Vector4 = Vector4.ZERO
			for me in (a["d"] as Array):
				if int(me.get("pid", 0)) == d.net_peer_id:
					my_st_a = me.get("st", Vector4.ZERO)
					break
			var my_st_b: Vector4 = my_st_a
			if bmap.has(d.net_peer_id):
				my_st_b = (bmap[d.net_peer_id] as Dictionary).get("st", my_st_a)
			target_sticks = my_st_a.lerp(my_st_b, k)
		elif (a["d"] as Array).size() > 0:
			var fallback_e: Dictionary = (a["d"] as Array)[0]
			target_pos = (fallback_e["x"] as Transform3D).origin
			target_basis = (fallback_e["x"] as Transform3D).basis
			var f_pid = int(fallback_e.get("pid", 0))
			var st_a_fb: Vector4 = fallback_e.get("st", Vector4.ZERO)
			var st_b_fb: Vector4 = (bmap[f_pid] as Dictionary).get("st", st_a_fb) if bmap.has(f_pid) else st_a_fb
			target_sticks = st_a_fb.lerp(st_b_fb, k)

	if _replay_stick_left and _replay_stick_right:
		DroneHudDebugScript.update_stick_nodes(_replay_stick_left, _replay_stick_right, target_sticks.x, target_sticks.y, target_sticks.z, target_sticks.w)

	for pid in _replay_ghosts:
		if not seen.has(pid):
			(_replay_ghosts[pid] as Node3D).visible = false
			var nk_h = (_replay_ghosts[pid] as Node3D).get_meta("nick", null)
			if nk_h:
				(nk_h as Label3D).visible = false
	_replay_ball_ghost.visible = not carried
	if not carried:
		_replay_ball_ghost.global_position = bp

	var dt: float = clampf(_replay_dt, 0.001, 0.1)

	# Точка взгляда строго в центре дрона игрока или мяча (при голе броском)
	var look_offset_y: float = 0.15 if _replay_follow_ball else 0.35
	var target_look: Vector3 = target_pos + Vector3(0.0, look_offset_y, 0.0)
	if t >= GameRules.REPLAY_SLICE_PRE_SEC:
		if _event_frozen_target_pos == Vector3.ZERO:
			_event_frozen_target_pos = target_look
		target_look = _event_frozen_target_pos

	var world_3d = d.get_world_3d() if (d != null and d.is_inside_tree()) else null

	# Направление камеры зафиксировано на лучшей стороне, выбранной при старте реплея
	var desired_cam_pos: Vector3 = _get_camera_position(target_look, _fixed_cam_offset_dir, world_3d)

	if snap:
		_replay_cam.global_position = desired_cam_pos
		_replay_look_s = target_look
	else:
		_replay_cam.global_position = _replay_cam.global_position.lerp(desired_cam_pos, 1.0 - exp(-dt * 9.0))
		_replay_look_s = _replay_look_s.lerp(target_look, 1.0 - exp(-dt * 14.0))

	# Взгляд на игрока (Rocket League style, без рывков и дерганий ориентации)
	var look_vec: Vector3 = _replay_look_s - _replay_cam.global_position
	if look_vec.length_squared() > 0.001:
		var look_dir := look_vec.normalized()
		var up_vec := Vector3.UP
		if absf(look_dir.dot(Vector3.UP)) > 0.96:
			up_vec = Vector3.FORWARD
		_replay_cam.look_at(_replay_look_s, up_vec)

func _replay_stop() -> void:
	if not _replay_active:
		return
	_replay_active = false
	if d and is_instance_valid(d) and d.has_method("set_lens_fx_enabled"):
		d.set_lens_fx_enabled(true)
	_replay_follow_ball = false
	_replay_buf.clear()
	_rec_clear()
	_replay_elapsed = 0.0
	_is_crash_replay = false
	_is_recording_death = false
	_is_recording_goal = false
	_replay_countdown_label = null
	_replay_stick_left = null
	_replay_stick_right = null
	if d.camera:
		d.camera.make_current()
	if _replay_cam and is_instance_valid(_replay_cam):
		_replay_cam.queue_free()
	_replay_cam = null
	if _replay_root and is_instance_valid(_replay_root):
		_replay_root.queue_free()
	_replay_root = null
	_replay_ball_ghost = null
	_replay_ghosts.clear()
	_replay_set_world_transparent(false)
	if d and is_instance_valid(d) and d.is_inside_tree() and d.get_tree():
		for dr in d.get_tree().get_nodes_in_group("airlock_doors"):
			if is_instance_valid(dr):
				dr.set("replay_active", false)
				if dr.has_method("restore_live_visuals"):
					dr.restore_live_visuals()
	if _replay_layer and is_instance_valid(_replay_layer):
		_replay_layer.queue_free()
	_replay_layer = null
	var hud_s = d.get_node_or_null("HUD")
	if hud_s:
		hud_s.visible = true
	if _replay_label and is_instance_valid(_replay_label):
		_replay_label.queue_free()
	_replay_label = null
	for p in d.remote_drones.values():
		if is_instance_valid(p):
			p.visible = true
	if _replay_ball and is_instance_valid(_replay_ball):
		_replay_ball.visible = true

func _replay_name_for(pid: int) -> String:
	if pid == d.net_peer_id:
		var nm_n = d.get_node_or_null("/root/NetworkManager")
		if nm_n and nm_n.is_network_active:
			return str(nm_n.my_player_name)
		var ss_n = d.get_node_or_null("/root/SettingsService")
		return str(ss_n.player_name) if ss_n else I18nScript.t("Pilot")
	var pr = d.remote_drones.get(pid)
	if pr != null and is_instance_valid(pr):
		return str(pr.player_name)
	return I18nScript.t("Player")

func _replay_set_world_transparent(on: bool) -> void:
	if on:
		var ss = d.get_node_or_null("/root/SettingsService")
		var transparency_pct: float = float(ss.replay_obstacle_transparency) if ss and "replay_obstacle_transparency" in ss else 70.0
		if transparency_pct <= 0.0:
			return
		var target_alpha: float = clampf(1.0 - (transparency_pct / 100.0), 0.02, 1.0)
		_world_faded_materials.clear()
		if d and is_instance_valid(d) and d.is_inside_tree() and d.get_tree():
			var scene_root = d.get_tree().current_scene
			if scene_root:
				if not is_equal_approx(_fade_cached_alpha, target_alpha):
					_fade_mat_cache.clear()
					_fade_entries_cache.clear()
					_fade_cached_alpha = target_alpha
				if _fade_scene_root != scene_root:
					_fade_scene_root = scene_root
					_fade_entries_cache.clear()
				if _fade_entries_cache.is_empty():
					_collect_and_fade_world_meshes(scene_root, target_alpha, _fade_mat_cache)
				else:
					for entry in _fade_entries_cache:
						var gi: GeometryInstance3D = entry["gi"]
						if is_instance_valid(gi):
							_world_faded_materials[gi] = gi.material_override
							gi.material_override = entry["fade"]
	else:
		if not _world_faded_materials.is_empty():
			for gi in _world_faded_materials.keys():
				if is_instance_valid(gi):
					(gi as GeometryInstance3D).material_override = _world_faded_materials[gi]
			_world_faded_materials.clear()

func _collect_and_fade_world_meshes(node: Node, target_alpha: float = 0.35, mat_cache: Dictionary = {}) -> void:
	if not is_instance_valid(node):
		return
	if node == _replay_root or node == _replay_cam or node == d:
		return
	if node is CharacterBody3D or node.name.to_lower().contains("drone"):
		return
	# Границы арены и окружение карты остаются неизменными
	if node.name in ["Floor", "Ceiling", "WallPosX", "WallNegX", "WallPosZ", "WallNegZ", "DirectionalLight3D", "WorldEnvironment", "PauseCanvas", "HUD"]:
		return
	if node.name.begins_with("Pedestal") or node.name.begins_with("BallSpawnMarker"):
		return
	# Шлюзы синхронизируются с реплеем напрямую через apply_replay_state
	if node.is_in_group("airlock_doors") or (node.get_parent() != null and node.get_parent().is_in_group("airlock_doors")):
		return
	if node.name.begins_with("AirlockDoor") or (node.get_parent() != null and node.get_parent().name.begins_with("AirlockDoor")):
		return
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		if not _world_faded_materials.has(gi):
			var orig_mat = gi.material_override
			_world_faded_materials[gi] = orig_mat
			var base_mat: Material = orig_mat
			if base_mat == null and gi is MeshInstance3D:
				var mi := gi as MeshInstance3D
				base_mat = mi.get_active_material(0) if mi.mesh and mi.mesh.get_surface_count() > 0 else null

			var cache_key = base_mat if base_mat != null else "__default__"
			var fade_mat: StandardMaterial3D = mat_cache.get(cache_key)
			if fade_mat == null:
				fade_mat = StandardMaterial3D.new()
				if base_mat is StandardMaterial3D or base_mat is ORMMaterial3D:
					fade_mat = base_mat.duplicate() as StandardMaterial3D
					if fade_mat.emission_enabled:
						fade_mat.emission_energy_multiplier *= target_alpha
				elif base_mat is BaseMaterial3D:
					fade_mat.albedo_color = base_mat.albedo_color
					fade_mat.albedo_texture = base_mat.albedo_texture
				elif base_mat is ShaderMaterial and (base_mat as ShaderMaterial).get_shader_parameter("base_color") != null:
					var sc = (base_mat as ShaderMaterial).get_shader_parameter("base_color")
					if sc is Color:
						fade_mat.albedo_color = sc
					elif sc is Vector3:
						fade_mat.albedo_color = Color(sc.x, sc.y, sc.z)
					else:
						fade_mat.albedo_color = Color(0.85, 0.85, 0.85, target_alpha)
				else:
					fade_mat.albedo_color = Color(0.85, 0.85, 0.85, target_alpha)

				fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				fade_mat.albedo_color.a = target_alpha
				fade_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
				mat_cache[cache_key] = fade_mat
			_fade_entries_cache.append({"gi": gi, "fade": fade_mat})
			gi.material_override = fade_mat
	for child in node.get_children():
		_collect_and_fade_world_meshes(child, target_alpha, mat_cache)

func _replay_try_skip() -> void:
	if not _replay_can_skip:
		return
	if _is_crash_replay:
		_replay_stop()
		if d and d.death_screen:
			d.death_screen.visible = true
		return
	var nm_r = d.get_node_or_null("/root/NetworkManager")
	if nm_r and nm_r.is_network_active:
		nm_r.request_replay_skip()
		return
	var ball_r = d.get_tree().root.find_child("FootballBall", true, false) if d.get_tree() else null
	if ball_r and ball_r.has_method("handle_replay_skip"):
		ball_r.handle_replay_skip(d.net_peer_id)
