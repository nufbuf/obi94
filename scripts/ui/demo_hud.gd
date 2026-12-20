class_name DemoHUD extends Control
const I18nScript = preload("res://scripts/core/i18n.gd")

# ==============================================================================
# DemoHUD: Интерфейс просмотра демки в стиле CS2
# Таймлайн с интерактивными маркерами событий, табло, переключение игроков, скорости
# ==============================================================================

signal seek_requested(time_sec: float)
signal play_pause_toggled(is_paused: bool)
signal speed_changed(speed_mult: float)
signal player_selected(pid: int)
signal camera_mode_toggled()
signal exit_requested()
signal free_cam_speed_changed(speed: float)
signal fov_changed(fov_val: float)

const UITheme = preload("res://ui/theme/ui_theme.tres")
signal transparent_objects_toggled(enabled: bool)
signal trajectories_toggled(enabled: bool)
signal duel_zone_toggled(enabled: bool)

const DroneHudDebugScript = preload("res://scripts/drone/drone_hud_debug.gd")
const PreviewTrashHelper = preload("res://scripts/ui/preview_trash_helper.gd")
const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")

var _viewer: Node = null

# Верхнее табло
var _lbl_left_tag: Label = null
var _lbl_right_tag: Label = null
var _lbl_left_score: Label = null
var _lbl_right_score: Label = null
var _lbl_score_sep: Label = null
var _pnl_left_score: PanelContainer = null
var _pnl_right_score: PanelContainer = null
var _sb_score_normal: StyleBox = null
var _sb_score_lead: StyleBox = null
var _lbl_timer: Label = null
var _lbl_bounty: Label = null
var _lbl_target_info: Label = null
var _lbl_cam_mode: Label = null

# Нижняя панель таймлайна
var _bottom_panel: PanelContainer = null
var _timeline_slider: HSlider = null
var _current_time: float = 0.0
var _markers_container: Control = null
var _lbl_curr_time: Label = null
var _lbl_total_time: Label = null

const FREE_CAM_SPEED_MIN: float = 2.0
const FREE_CAM_SPEED_MAX: float = 150.0
const FREE_CAM_SPEED_DEFAULT: float = 25.0

const PLAYBACK_SPEED_MIN: float = 0.1
const PLAYBACK_SPEED_MAX: float = 4.0
const PLAYBACK_SPEED_DEFAULT: float = 1.0
const PLAYBACK_SPEED_STEP: float = 0.05

# Кнопки управления
var _btn_play_pause: Button = null
var _btn_cam_mode: Button = null
var _sld_speed: HSlider = null
var _lbl_speed: Label = null
var _btn_speed_reset: Button = null
var _sld_fly: HSlider = null
var _lbl_fly: Label = null
var _sld_fov: HSlider = null
var _lbl_fov: Label = null
var _opt_lens: OptionButton = null
var _sld_lens_str: HSlider = null
var _lbl_lens_str: Label = null
var _sld_rscale: HSlider = null
var _lbl_rscale: Label = null
var _rscale_dragging: bool = false
var _rscale_dirty: bool = false
var _rscale_save_timer: Timer = null

# Список игроков для быстрого переключения (слева)
var _roster_bar: VBoxContainer = null
var _players_panel: PanelContainer = null
var _btn_players_toggle: Button = null
var _players_root: VBoxContainer = null
var _players_scale: float = 1.0
var _roster_items: Array = []
var _sb_roster_normal: StyleBox = null
var _sb_roster_selected: StyleBox = null

# Правая колонка: Вид / Слои, Подсказки (сверху вниз)
var _right_root: VBoxContainer = null
var _player_panel: PanelContainer = null
var _hints_panel: PanelContainer = null
var _btn_hints_toggle: Button = null
var _settings_panel: PanelContainer = null
var _btn_settings_toggle: Button = null
var _chk_duel_zone: CheckBox = null

# Чат матча (пул готовых элементов, 0 аллокаций во время воспроизведения)
const MAX_CHAT_SLOTS: int = 10
var _chat_root: VBoxContainer = null
var _chat_box: VBoxContainer = null
var _chat_slots: Array = []
var _chat_messages: Array = []
var _roster_meta: Array = []
var _any_chat_slot_active: bool = false

# Оверлей ожидания возрождения
var _death_overlay_panel: PanelContainer = null
var _lbl_death_timer: Label = null

# Визуализация стиков
var _stick_left: Control = null
var _stick_right: Control = null

# Прицел от 1-го лица
var _crosshair: Control = null

# Панель диагностики и FPS (F3 / H)
var _system_info_panel: PanelContainer = null
var _fps_line_label: Label = null
var _phys_line_label: Label = null
var _diag_line_label: Label = null
var _diag_timer: float = 0.0

var _is_user_dragging: bool = false
var _events: Array = []
var _duration: float = 1.0

# Кэширование UI для предотвращения просадок FPS (исключает пересчёт стилей/шрифтов каждый кадр)
var _last_rendered_target_pid: int = -999
var _last_rendered_carrier_pid: int = -999
var _last_curr_sec: int = -1
var _last_clock_sec: int = -1
var _last_b_score: int = -1
var _last_o_score: int = -1
var _last_target_name: String = ""
var _last_cam_mode_str: String = ""
var _last_is_paused: int = -1
var _last_death_state: bool = false
var _last_death_sec: int = -1
var _current_marker_filter_pid: int = -999
var _is_duel: bool = false
var _is_freeze: bool = false
var _traj_colors: Dictionary = {}
var _last_duel_bounty: int = -1
var _last_duel_state_hash: int = -1
var _last_freeze_state_hash: int = -1

func _init(viewer: Node) -> void:
	_viewer = viewer

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_build_ui()

func setup_demo(meta: Dictionary, is_duel: bool = false, traj_colors: Dictionary = {}, is_freeze: bool = false) -> void:
	_is_duel = is_duel
	_is_freeze = is_freeze
	_traj_colors = traj_colors
	_last_rendered_target_pid = -999
	_last_rendered_carrier_pid = -999
	_last_duel_bounty = -1
	_last_duel_state_hash = -1
	_last_freeze_state_hash = -1
	if _lbl_bounty:
		_lbl_bounty.visible = _is_duel or _is_freeze
	if _chk_duel_zone:
		_chk_duel_zone.visible = _is_duel
		_chk_duel_zone.set_pressed_no_signal(true)
	if _is_freeze:
		if _lbl_bounty:
			_lbl_bounty.text = I18nScript.t("❄ FREEZE TAG")
		if _lbl_left_tag:
			_lbl_left_tag.text = I18nScript.t("BLUE TEAM")
			_lbl_left_tag.add_theme_color_override("font_color", Color(0.3, 0.7, 1.0))
		if _lbl_right_tag:
			_lbl_right_tag.text = I18nScript.t("ORG.")
			_lbl_right_tag.add_theme_color_override("font_color", Color(1.0, 0.6, 0.2))
	elif not _is_duel:
		if _lbl_left_tag:
			_lbl_left_tag.text = I18nScript.t("BLUE TEAM")
			_lbl_left_tag.add_theme_color_override("font_color", Color(0.3, 0.7, 1.0))
		if _lbl_right_tag:
			_lbl_right_tag.text = I18nScript.t("ORANGE TEAM")
			_lbl_right_tag.add_theme_color_override("font_color", Color(1.0, 0.6, 0.2))
	_events = meta.get("events", [])
	_duration = maxf(1.0, float(meta.get("duration_sec", 1.0)))
	_timeline_slider.max_value = _duration
	_lbl_total_time.text = _format_time(_duration)
	if _sld_fov and meta.has("fov"):
		var fov_val = clampf(float(meta.get("fov", 90.0)), 50.0, 130.0)
		_sld_fov.set_value_no_signal(fov_val)
		if _lbl_fov:
			_lbl_fov.text = "FOV: %d" % int(round(fov_val))
	_roster_meta = meta.get("roster", [])
	_chat_messages = meta.get("chat_messages", []).duplicate(true)
	if not _chat_messages.is_empty():
		_chat_messages.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	_hide_all_chat_slots()
	_build_roster_buttons(meta.get("roster", []))
	_spawn_timeline_markers()

func update_playback_state(curr_t: float, is_paused: bool, speed: float, cur_target_name: String, cam_mode_str: String, sticks: Vector4, b_score: int, o_score: int, clock_time: float, carrier_pid: int = -1, cur_target_pid: int = -1, target_is_dead: bool = false, respawn_left: float = 0.0) -> void:
	_current_time = curr_t
	_update_chat_playback(curr_t)
	if not _is_user_dragging and _timeline_slider:
		_timeline_slider.set_value_no_signal(curr_t)

	var curr_s: int = int(curr_t)
	if curr_s != _last_curr_sec:
		_last_curr_sec = curr_s
		_lbl_curr_time.text = _format_time(curr_t)

	var clock_s: int = int(clock_time)
	if clock_s != _last_clock_sec:
		_last_clock_sec = clock_s
		_lbl_timer.text = "%s" % _format_time(clock_time)

	if not _is_duel and (b_score != _last_b_score or o_score != _last_o_score):
		_last_b_score = b_score
		_last_o_score = o_score
		_update_score_display(b_score, o_score, true)

	var cam_changed: bool = (cam_mode_str != _last_cam_mode_str)
	if cam_changed:
		_last_cam_mode_str = cam_mode_str
		if _btn_cam_mode:
			_btn_cam_mode.text = I18nScript.t("Camera: %s [V]") % cam_mode_str.to_upper()
		if _lbl_cam_mode:
			_lbl_cam_mode.text = I18nScript.t("[V] Mode: %s") % cam_mode_str

	if cur_target_name != _last_target_name or cam_changed:
		_last_target_name = cur_target_name
		if _lbl_target_info:
			if cam_mode_str.begins_with("Free") or cam_mode_str.begins_with("Свободная") or cam_mode_str.begins_with(I18nScript.t("Free cam")):
				_lbl_target_info.text = I18nScript.t("Free camera")
			else:
				_lbl_target_info.text = I18nScript.t("Pilot: %s") % cur_target_name

	var paused_int = 1 if is_paused else 0
	if paused_int != _last_is_paused:
		_last_is_paused = paused_int
		_btn_play_pause.text = I18nScript.t("Play") if is_paused else I18nScript.t("Pause")
		UIIcons.set_button_icon(_btn_play_pause, "play" if is_paused else "pause", 16)

	# Обновление иконки мяча и голубой рамки активного игрока ТОЛЬКО при смене
	if not _is_duel and not _is_freeze and (carrier_pid != _last_rendered_carrier_pid or cur_target_pid != _last_rendered_target_pid):
		_last_rendered_carrier_pid = carrier_pid
		_last_rendered_target_pid = cur_target_pid
		_init_roster_styles()
		for it in _roster_items:
			var pid: int = int(it.get("pid", 0))
			var btn: Button = it.get("btn", null)
			if btn and is_instance_valid(btn):
				var has_ball = (carrier_pid > 0 and pid == carrier_pid)
				var is_bot := bool(it.get("is_bot", false))
				var base_name = str(it.get("name", I18nScript.t("Player")))
				btn.text = base_name
				UIIcons.set_button_icon(btn, "ball_carrier" if has_ball else ("bot" if is_bot else "user"), 14)

				# Голубая рамка вокруг игрока за которым наблюдаем
				var is_selected: bool = (pid == cur_target_pid)
				var sb: StyleBox = _sb_roster_selected if is_selected else _sb_roster_normal
				btn.add_theme_stylebox_override("normal", sb)
				btn.add_theme_stylebox_override("hover", sb)
				btn.add_theme_stylebox_override("pressed", sb)

	# Фильтрация маркеров таймлайна по выбранному игроку
	var effective_filter_pid = cur_target_pid if not (cam_mode_str.begins_with("Free") or cam_mode_str.begins_with("Свободная") or cam_mode_str.begins_with(I18nScript.t("Free cam"))) else -1
	if effective_filter_pid != _current_marker_filter_pid:
		_current_marker_filter_pid = effective_filter_pid
		_spawn_timeline_markers(effective_filter_pid)

	# Оверлей ожидания возрождения при гибели
	var show_death: bool = target_is_dead and not (cam_mode_str.begins_with("Free") or cam_mode_str.begins_with("Свободная") or cam_mode_str.begins_with(I18nScript.t("Free cam")))
	if _death_overlay_panel:
		if show_death:
			if not _last_death_state:
				_death_overlay_panel.visible = true
				_last_death_state = true
			var sec_left: int = int(ceil(maxf(0.0, respawn_left)))
			if sec_left != _last_death_sec:
				_last_death_sec = sec_left
				if _lbl_death_timer:
					_lbl_death_timer.text = I18nScript.t("Respawn in: %d s") % sec_left
		else:
			if _last_death_state:
				_death_overlay_panel.visible = false
				_last_death_state = false
				_last_death_sec = -1

	# Стики пульта (THR/YAW, PIT/ROL) - скрываются в свободном режиме камеры
	var is_free_cam: bool = cam_mode_str.begins_with("Free") or cam_mode_str.begins_with("Свободная") or cam_mode_str.begins_with(I18nScript.t("Free cam"))
	if _stick_left and _stick_right:
		if is_free_cam:
			if _stick_left.visible:
				_stick_left.visible = false
				_stick_right.visible = false
		else:
			if not _stick_left.visible:
				_stick_left.visible = true
				_stick_right.visible = true
			DroneHudDebugScript.update_stick_nodes(_stick_left, _stick_right, sticks.x, sticks.y, sticks.z, sticks.w)

	# Прицел активен только в режиме 1-го лица И скрывается пока игрок умер
	if _crosshair:
		var cross_vis: bool = (cam_mode_str.begins_with("1st") or cam_mode_str.begins_with("1-е") or cam_mode_str.begins_with(I18nScript.t("1st person"))) and not show_death
		if _crosshair.visible != cross_vis:
			_crosshair.visible = cross_vis

	_update_diagnostics(0.016)

func update_duel_state(p_teams: Dictionary, p_scores: Dictionary, bounty: int, cur_target_pid: int) -> void:
	if not _is_duel:
		return
	if _lbl_bounty and bounty != _last_duel_bounty:
		_last_duel_bounty = bounty
		_lbl_bounty.text = I18nScript.t("Capture bonus: +%d") % bounty

	var state_h: int = cur_target_pid * 31
	for it in _roster_items:
		var pid: int = int(it.get("pid", 0))
		var t_str: String = str(p_teams.get(pid, it.get("team", "blue")))
		var sc_val: int = int(p_scores.get(pid, 0))
		state_h = state_h * 131 + (1 if t_str == "orange" else 2) * 1000003 + sc_val

	if state_h == _last_duel_state_hash:
		return
	_last_duel_state_hash = state_h

	var orange_col := Color(1.0, 0.65, 0.2)
	var blue_col := Color(0.35, 0.82, 1.0)

	if _roster_items.size() >= 1:
		var it0: Dictionary = _roster_items[0]
		var pid0: int = int(it0.get("pid", 0))
		var n0: String = str(it0.get("name", I18nScript.t("Player 1")))
		var r0: String = str(p_teams.get(pid0, it0.get("team", "blue")))
		var s0: int = int(p_scores.get(pid0, 0))
		if _lbl_left_tag:
			_lbl_left_tag.text = "%s (%s)" % [n0, I18nScript.t("RUNNER") if r0 == "orange" else I18nScript.t("HUNTER")]
			_lbl_left_tag.add_theme_color_override("font_color", orange_col if r0 == "orange" else blue_col)
		if _roster_items.size() >= 2:
			var it1: Dictionary = _roster_items[1]
			var pid1: int = int(it1.get("pid", 0))
			var n1: String = str(it1.get("name", I18nScript.t("Player 2")))
			var r1: String = str(p_teams.get(pid1, it1.get("team", "orange")))
			var s1: int = int(p_scores.get(pid1, 0))
			if _lbl_right_tag:
				_lbl_right_tag.text = "(%s) %s" % [I18nScript.t("RUNNER") if r1 == "orange" else I18nScript.t("HUNTER"), n1]
				_lbl_right_tag.add_theme_color_override("font_color", orange_col if r1 == "orange" else blue_col)
			_update_score_display(s0, s1, true)
		else:
			_update_score_display(s0, 0, false)

	_init_roster_styles()
	for it in _roster_items:
		var pid: int = int(it.get("pid", 0))
		var btn: Button = it.get("btn", null)
		if btn and is_instance_valid(btn):
			var p_team: String = str(p_teams.get(pid, it.get("team", "blue")))
			var p_sc: int = int(p_scores.get(pid, 0))
			var role_badge: String = I18nScript.t("Runner") if p_team == "orange" else I18nScript.t("Hunter")
			var base_name: String = str(it.get("name", I18nScript.t("Player")))
			btn.text = "%s • %s (%d)" % [base_name, role_badge, p_sc]
			UIIcons.set_button_icon(btn, "runner" if p_team == "orange" else "target", 14)
			btn.add_theme_color_override("font_color", orange_col if p_team == "orange" else blue_col)
			var is_selected: bool = (pid == cur_target_pid)
			var sb: StyleBox = _sb_roster_selected if is_selected else _sb_roster_normal
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", sb)
			btn.add_theme_stylebox_override("pressed", sb)


func update_freeze_state(round_idx: int, max_rounds: int, hunter_team: String, frozen_pids: Dictionary, cur_target_pid: int) -> void:
	if not _is_freeze:
		return
	var h_val: int = round_idx * 1000 + max_rounds * 31 + (1 if hunter_team == "orange" else 2) * 7 + cur_target_pid * 13
	for pid_k in frozen_pids.keys():
		if bool(frozen_pids[pid_k]):
			h_val = h_val * 37 + int(pid_k)
	if h_val == _last_freeze_state_hash:
		return
	_last_freeze_state_hash = h_val

	if _lbl_bounty:
		_lbl_bounty.text = I18nScript.t("❄ FREEZE TAG • ROUND %d/%d") % [maxi(1, round_idx), maxi(1, max_rounds)]

	var col_hunt := Color(0.35, 0.85, 1.0)
	var col_run := Color(1.0, 0.65, 0.2)
	var col_ice := Color(0.65, 0.96, 1.0)
	if _lbl_left_tag:
		_lbl_left_tag.text = I18nScript.t("BLUE (%s)") % (I18nScript.t("HUNT.") if hunter_team == "blue" else I18nScript.t("RUN."))
		_lbl_left_tag.add_theme_color_override("font_color", col_hunt if hunter_team == "blue" else col_run)
	if _lbl_right_tag:
		_lbl_right_tag.text = I18nScript.t("(%s) ORG.") % (I18nScript.t("HUNT.") if hunter_team == "orange" else I18nScript.t("RUN."))
		_lbl_right_tag.add_theme_color_override("font_color", col_hunt if hunter_team == "orange" else col_run)

	_init_roster_styles()
	for it in _roster_items:
		var pid: int = int(it.get("pid", 0))
		var btn: Button = it.get("btn", null)
		if btn and is_instance_valid(btn):
			var p_team: String = str(it.get("team", "blue"))
			var is_bot: bool = bool(it.get("is_bot", false))
			var is_fr: bool = bool(frozen_pids.get(pid, false))
			var base_name: String = (I18nScript.t("[BOT] ") if is_bot else "") + str(it.get("name", I18nScript.t("Player")))
			btn.text = ("❄ " + base_name) if is_fr else base_name
			UIIcons.set_button_icon(btn, "bot" if is_bot else "user", 14)
			var role_col: Color = col_ice if is_fr else (col_hunt if p_team == hunter_team else col_run)
			btn.add_theme_color_override("font_color", role_col)
			var is_selected: bool = (pid == cur_target_pid)
			var sb: StyleBox = _sb_roster_selected if is_selected else _sb_roster_normal
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", sb)
			btn.add_theme_stylebox_override("pressed", sb)

func toggle_system_info() -> void:
	if _system_info_panel:
		_system_info_panel.visible = not _system_info_panel.visible
		if _system_info_panel.visible:
			_update_diagnostics(0.0, true)

func _make_plate_sb(fill: Color, border: Color, cut: float = UI.CUT_SM, border_w: float = UI.BORDER_W, pad_x: float = 14.0, pad_y: float = 8.0) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = border_w
	sb.cut_size = cut
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _setup_system_panel() -> void:
	if _system_info_panel:
		return
	var panel = PanelContainer.new()
	panel.name = "DemoSystemInfoPanel"
	panel.position = Vector2(24, 240)
	panel.custom_minimum_size = Vector2(320, 0)
	panel.visible = false

	panel.add_theme_stylebox_override("panel", _make_plate_sb(UI.HUD_PLATE_BG, UI.BORDER_DEFAULT, UI.CUT_SM, UI.BORDER_W, 12.0, 8.0))
	add_child(panel)
	_system_info_panel = panel

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	panel.add_child(vb)

	var h_box = HBoxContainer.new()
	var t_lbl = Label.new()
	t_lbl.text = I18nScript.t("REPLAY DIAGNOSTICS")
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	h_box.add_child(t_lbl)
	var spc = Control.new()
	spc.size_flags_horizontal = SIZE_EXPAND_FILL
	h_box.add_child(spc)
	var k_lbl = Label.new()
	k_lbl.text = "[F3 / H]"
	k_lbl.add_theme_font_size_override("font_size", 12)
	k_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	h_box.add_child(k_lbl)
	vb.add_child(h_box)

	_fps_line_label = Label.new()
	_fps_line_label.add_theme_font_size_override("font_size", 14)
	vb.add_child(_fps_line_label)

	_phys_line_label = Label.new()
	_phys_line_label.add_theme_font_size_override("font_size", 12)
	_phys_line_label.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vb.add_child(_phys_line_label)

	_diag_line_label = Label.new()
	_diag_line_label.add_theme_font_size_override("font_size", 12)
	_diag_line_label.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	vb.add_child(_diag_line_label)

func _update_diagnostics(delta: float, force: bool = false) -> void:
	if _system_info_panel == null or not _system_info_panel.visible:
		return
	_diag_timer += delta
	if not force and _diag_timer < 0.2:
		return
	_diag_timer = 0.0

	var fps_ctr = get_node_or_null("/root/FpsCounter")
	if fps_ctr:
		if _fps_line_label:
			_fps_line_label.text = fps_ctr.get_fps_text()
			_fps_line_label.add_theme_color_override("font_color", fps_ctr.get_fps_color())
		if _phys_line_label:
			_phys_line_label.text = fps_ctr.get_physics_text()

	if _diag_line_label:
		var proc_ms = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var draws = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var objs = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		var vram_mb = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
		_diag_line_label.text = I18nScript.t("Frame: %.1f ms · Draw: %d · Objects: %d · VRAM: %.0f MB") % [proc_ms, draws, objs, vram_mb]

func _build_ui() -> void:
	theme = UITheme
	# 1. Верхняя панель табло
	var top_card = PanelContainer.new()
	top_card.anchor_left = 0.5
	top_card.anchor_right = 0.5
	top_card.offset_left = -280.0
	top_card.offset_right = 280.0
	top_card.offset_top = 16.0
	top_card.custom_minimum_size = Vector2(560, 56)

	top_card.add_theme_stylebox_override("panel", _make_plate_sb(UI.HUD_PLATE_BG, UI.BORDER_DEFAULT, UI.CUT_PANEL, UI.BORDER_W, 18.0, 8.0))
	add_child(top_card)

	var top_vb = VBoxContainer.new()
	top_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_vb.add_theme_constant_override("separation", 4)
	top_card.add_child(top_vb)

	var score_hb = HBoxContainer.new()
	score_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	score_hb.add_theme_constant_override("separation", 16)
	top_vb.add_child(score_hb)

	var lbl_blue_tag = Label.new()
	lbl_blue_tag.text = I18nScript.t("BLUE TEAM")
	lbl_blue_tag.add_theme_font_size_override("font_size", 16)
	lbl_blue_tag.add_theme_color_override("font_color", Color(0.3, 0.7, 1.0))
	score_hb.add_child(lbl_blue_tag)
	_lbl_left_tag = lbl_blue_tag

	_sb_score_normal = _make_plate_sb(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), UI.CUT_XS, 0.0, 10.0, 2.0)

	_sb_score_lead = _make_plate_sb(Color(UI.ACCENT_PRIMARY, 0.14), UI.ACCENT_PRIMARY, UI.CUT_XS, UI.BORDER_W, 10.0, 2.0)

	var score_pair = HBoxContainer.new()
	score_pair.alignment = BoxContainer.ALIGNMENT_CENTER
	score_pair.add_theme_constant_override("separation", 10)
	score_hb.add_child(score_pair)

	_pnl_left_score = PanelContainer.new()
	_pnl_left_score.add_theme_stylebox_override("panel", _sb_score_normal)
	score_pair.add_child(_pnl_left_score)

	_lbl_left_score = Label.new()
	_lbl_left_score.text = "0"
	_lbl_left_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_left_score.add_theme_font_size_override("font_size", 24)
	_lbl_left_score.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_pnl_left_score.add_child(_lbl_left_score)

	_lbl_timer = Label.new()
	_lbl_timer.text = "00:00"
	_lbl_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_timer.add_theme_font_size_override("font_size", 16)
	_lbl_timer.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	score_pair.add_child(_lbl_timer)

	_pnl_right_score = PanelContainer.new()
	_pnl_right_score.add_theme_stylebox_override("panel", _sb_score_normal)
	score_pair.add_child(_pnl_right_score)

	_lbl_right_score = Label.new()
	_lbl_right_score.text = "0"
	_lbl_right_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_right_score.add_theme_font_size_override("font_size", 24)
	_lbl_right_score.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_pnl_right_score.add_child(_lbl_right_score)

	var lbl_org_tag = Label.new()
	lbl_org_tag.text = I18nScript.t("ORANGE TEAM")
	lbl_org_tag.add_theme_font_size_override("font_size", 16)
	lbl_org_tag.add_theme_color_override("font_color", Color(1.0, 0.6, 0.2))
	score_hb.add_child(lbl_org_tag)
	_lbl_right_tag = lbl_org_tag

	var sub_hb = HBoxContainer.new()
	sub_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_vb.add_child(sub_hb)

	_lbl_bounty = Label.new()
	_lbl_bounty.text = I18nScript.t("Capture bonus: +%d") % 0
	_lbl_bounty.add_theme_font_size_override("font_size", 14)
	_lbl_bounty.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_lbl_bounty.visible = false
	sub_hb.add_child(_lbl_bounty)

	# 2. Кнопка выхода и вкладка игроков в левом верхнем углу
	var btn_exit = Button.new()
	btn_exit.theme_type_variation = &"ButtonSecondary"
	btn_exit.text = I18nScript.t("← Replay list")
	btn_exit.position = Vector2(24, 16)
	btn_exit.custom_minimum_size = Vector2(160, 40)
	btn_exit.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
	btn_exit.focus_mode = Control.FOCUS_NONE
	btn_exit.pressed.connect(func(): exit_requested.emit())
	add_child(btn_exit)

	_build_players_widget()

	# Панель системной информации / FPS (F3 / H)
	_setup_system_panel()

	# 3. Прицел по центру экрана
	_crosshair = _make_crosshair()
	add_child(_crosshair)

	# Оверлей ожидания возрождения
	_build_death_overlay()

	# Правая колонка вкладок: Вид / Слои и Подсказки (сверху вниз)
	_right_root = VBoxContainer.new()
	_right_root.name = "DemoRightRoot"
	_right_root.anchor_left = 1.0
	_right_root.anchor_right = 1.0
	_right_root.anchor_top = 0.0
	_right_root.anchor_bottom = 0.0
	_right_root.offset_left = -310.0
	_right_root.offset_right = -24.0
	_right_root.offset_top = 16.0
	_right_root.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_right_root.grow_vertical = Control.GROW_DIRECTION_END
	_right_root.add_theme_constant_override("separation", 6)
	add_child(_right_root)

	_build_settings_widget()
	_build_hints_widget()

	# Чат матча
	_build_chat_ui()

	# 4. Стики пульта внизу по бокам (над единым медиабаром)
	_stick_left = _build_stick_widget(-44.0, "THR/YAW")
	_stick_right = _build_stick_widget(+44.0, "PIT/ROL")

	# 5. Единый нижний медиабар («Кинотеатр»): таймлайн + управление воспроизведением
	_bottom_panel = PanelContainer.new()
	_bottom_panel.name = "DemoBottomMediaBar"
	_bottom_panel.anchor_left = 0.0
	_bottom_panel.anchor_right = 1.0
	_bottom_panel.anchor_top = 1.0
	_bottom_panel.anchor_bottom = 1.0
	_bottom_panel.offset_left = 24.0
	_bottom_panel.offset_right = -24.0
	_bottom_panel.offset_bottom = -10.0
	_bottom_panel.offset_top = -10.0
	_bottom_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_bottom_panel.add_theme_stylebox_override("panel", _make_plate_sb(Color(UI.BG_PANEL, 0.84), UI.BORDER_DEFAULT, UI.CUT_SM, UI.BORDER_W, 14.0, 8.0))
	add_child(_bottom_panel)

	var bottom_vb := VBoxContainer.new()
	bottom_vb.add_theme_constant_override("separation", 6)
	_bottom_panel.add_child(bottom_vb)

	# Строка таймлайна с маркерами
	var time_row = HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 12)
	bottom_vb.add_child(time_row)

	_lbl_curr_time = Label.new()
	_lbl_curr_time.text = "00:00"
	_lbl_curr_time.custom_minimum_size = Vector2(52, 0)
	_lbl_curr_time.add_theme_font_size_override("font_size", 14)
	_lbl_curr_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_row.add_child(_lbl_curr_time)

	# Контейнер для слайдера и наложенных иконок событий
	var slider_box = Control.new()
	slider_box.size_flags_horizontal = SIZE_EXPAND_FILL
	slider_box.custom_minimum_size = Vector2(0, 24)
	time_row.add_child(slider_box)

	_timeline_slider = HSlider.new()
	_timeline_slider.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_timeline_slider.min_value = 0.0
	_timeline_slider.max_value = 100.0
	_timeline_slider.step = 0.001
	_timeline_slider.focus_mode = Control.FOCUS_NONE
	_timeline_slider.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_is_user_dragging = true
				var pct = clampf(ev.position.x / _timeline_slider.size.x, 0.0, 1.0)
				var new_val = pct * _timeline_slider.max_value
				_timeline_slider.set_value_no_signal(new_val)
				seek_requested.emit(new_val)
			else:
				_is_user_dragging = false
				seek_requested.emit(_timeline_slider.value)
	)
	_timeline_slider.drag_started.connect(func(): _is_user_dragging = true)
	_timeline_slider.drag_ended.connect(func(val_changed: bool):
		_is_user_dragging = false
		seek_requested.emit(_timeline_slider.value)
	)
	_timeline_slider.value_changed.connect(func(val: float):
		if _is_user_dragging:
			seek_requested.emit(val)
	)
	slider_box.add_child(_timeline_slider)

	_markers_container = Control.new()
	_markers_container.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_markers_container.mouse_filter = MOUSE_FILTER_IGNORE
	slider_box.add_child(_markers_container)

	_lbl_total_time = Label.new()
	_lbl_total_time.text = "05:00"
	_lbl_total_time.custom_minimum_size = Vector2(52, 0)
	_lbl_total_time.add_theme_font_size_override("font_size", 14)
	time_row.add_child(_lbl_total_time)

	_build_player_widget(bottom_vb)

func _build_players_widget() -> void:
	_players_scale = clampf(float(PreviewTrashHelper.get_ui_pref("demo_roster_scale", 1.0)), 0.60, 1.50)
	var root := VBoxContainer.new()
	root.name = "DemoPlayersRoot"
	root.position = Vector2(24, 62)
	root.custom_minimum_size = Vector2(roundf(210.0 * _players_scale), 0)
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	_players_root = root

	_btn_players_toggle = Button.new()
	_btn_players_toggle.theme_type_variation = &"ButtonSecondary"
	_btn_players_toggle.text = I18nScript.t("Players ▾")
	UIIcons.set_button_icon(_btn_players_toggle, "users", 16)
	_btn_players_toggle.focus_mode = Control.FOCUS_NONE
	_btn_players_toggle.custom_minimum_size = Vector2(160, 38)
	_btn_players_toggle.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
	_btn_players_toggle.pressed.connect(func():
		_players_panel.visible = not _players_panel.visible
		_btn_players_toggle.text = I18nScript.t("Players ▾") if _players_panel.visible else I18nScript.t("Players ▸")
	)
	root.add_child(_btn_players_toggle)

	_players_panel = PanelContainer.new()
	_players_panel.add_theme_stylebox_override("panel", _make_plate_sb(UI.HUD_PLATE_BG, UI.BORDER_DEFAULT, UI.CUT_SM, UI.BORDER_W, 8.0, 8.0))
	root.add_child(_players_panel)

	_roster_bar = VBoxContainer.new()
	_roster_bar.add_theme_constant_override("separation", 6)
	_players_panel.add_child(_roster_bar)

func _build_player_widget(parent_box: VBoxContainer) -> void:
	_player_panel = PanelContainer.new()
	_player_panel.name = "DemoMediaControls"
	_player_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	parent_box.add_child(_player_panel)

	var media_row := HBoxContainer.new()
	media_row.add_theme_constant_override("separation", 10)
	media_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_player_panel.add_child(media_row)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	ctrl_row.add_theme_constant_override("separation", 4)
	media_row.add_child(ctrl_row)

	var btn_rewind5 := Button.new()
	btn_rewind5.theme_type_variation = &"ButtonSecondary"
	btn_rewind5.text = I18nScript.t("-5s")
	btn_rewind5.add_theme_font_size_override("font_size", 14)
	btn_rewind5.custom_minimum_size = Vector2(48, 38)
	btn_rewind5.focus_mode = Control.FOCUS_NONE
	btn_rewind5.pressed.connect(func():
		_current_time = maxf(0.0, _current_time - 5.0)
		seek_requested.emit(_current_time)
	)
	ctrl_row.add_child(btn_rewind5)

	var btn_prev_frame := Button.new()
	btn_prev_frame.theme_type_variation = &"ButtonSecondary"
	btn_prev_frame.text = I18nScript.t("-1f")
	btn_prev_frame.add_theme_font_size_override("font_size", 14)
	btn_prev_frame.custom_minimum_size = Vector2(44, 38)
	btn_prev_frame.focus_mode = Control.FOCUS_NONE
	btn_prev_frame.pressed.connect(func():
		_current_time = maxf(0.0, _current_time - 1.0 / 60.0)
		seek_requested.emit(_current_time)
	)
	ctrl_row.add_child(btn_prev_frame)

	_btn_play_pause = Button.new()
	_btn_play_pause.theme_type_variation = &"ButtonPrimary"
	_btn_play_pause.text = I18nScript.t("Pause")
	UIIcons.set_button_icon(_btn_play_pause, "pause", 16)
	_btn_play_pause.add_theme_font_size_override("font_size", 14)
	_btn_play_pause.focus_mode = Control.FOCUS_NONE
	_btn_play_pause.custom_minimum_size = Vector2(96, 38)
	_btn_play_pause.pressed.connect(func(): play_pause_toggled.emit(false))
	ctrl_row.add_child(_btn_play_pause)

	var btn_next_frame := Button.new()
	btn_next_frame.theme_type_variation = &"ButtonSecondary"
	btn_next_frame.text = I18nScript.t("+1f")
	btn_next_frame.add_theme_font_size_override("font_size", 14)
	btn_next_frame.custom_minimum_size = Vector2(44, 38)
	btn_next_frame.focus_mode = Control.FOCUS_NONE
	btn_next_frame.pressed.connect(func():
		_current_time = minf(_duration, _current_time + 1.0 / 60.0)
		seek_requested.emit(_current_time)
	)
	ctrl_row.add_child(btn_next_frame)

	var btn_fwd5 := Button.new()
	btn_fwd5.theme_type_variation = &"ButtonSecondary"
	btn_fwd5.text = I18nScript.t("+5s")
	btn_fwd5.add_theme_font_size_override("font_size", 14)
	btn_fwd5.custom_minimum_size = Vector2(48, 38)
	btn_fwd5.focus_mode = Control.FOCUS_NONE
	btn_fwd5.pressed.connect(func():
		_current_time = minf(_duration, _current_time + 5.0)
		seek_requested.emit(_current_time)
	)
	ctrl_row.add_child(btn_fwd5)

	# Скорость воспроизведения (ползунок 0.10x – 4.00x с шагом 0.05x + сброс 1.0x)
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 6)
	speed_row.size_flags_horizontal = SIZE_EXPAND_FILL
	media_row.add_child(speed_row)

	_lbl_speed = Label.new()
	_lbl_speed.text = _format_playback_speed(PLAYBACK_SPEED_DEFAULT)
	_lbl_speed.add_theme_font_size_override("font_size", 14)
	_lbl_speed.custom_minimum_size = Vector2(_calc_speed_label_min_width(), 0.0)
	_lbl_speed.clip_text = true
	_lbl_speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	speed_row.add_child(_lbl_speed)

	_sld_speed = HSlider.new()
	_sld_speed.focus_mode = Control.FOCUS_NONE
	_sld_speed.min_value = PLAYBACK_SPEED_MIN
	_sld_speed.max_value = PLAYBACK_SPEED_MAX
	_sld_speed.step = PLAYBACK_SPEED_STEP
	_sld_speed.value = PLAYBACK_SPEED_DEFAULT
	_sld_speed.custom_minimum_size = Vector2(110, 0)
	_sld_speed.size_flags_horizontal = SIZE_EXPAND_FILL
	_sld_speed.size_flags_vertical = SIZE_SHRINK_CENTER
	_sld_speed.tooltip_text = I18nScript.t("Replay playback speed (0.10x – 4.00x, step 0.05x)")
	_sld_speed.value_changed.connect(func(v: float) -> void:
		var sp: float = snappedf(clampf(v, PLAYBACK_SPEED_MIN, PLAYBACK_SPEED_MAX), PLAYBACK_SPEED_STEP)
		if _lbl_speed:
			_lbl_speed.text = _format_playback_speed(sp)
		speed_changed.emit(sp)
	)
	speed_row.add_child(_sld_speed)

	_btn_speed_reset = Button.new()
	_btn_speed_reset.theme_type_variation = &"ButtonSecondary"
	_btn_speed_reset.text = "1.0x"
	_btn_speed_reset.add_theme_font_size_override("font_size", 14)
	_btn_speed_reset.custom_minimum_size = Vector2(54, 38)
	_btn_speed_reset.focus_mode = Control.FOCUS_NONE
	_btn_speed_reset.tooltip_text = I18nScript.t("Reset playback speed to 1.00x")
	_btn_speed_reset.pressed.connect(func() -> void:
		if _sld_speed:
			_sld_speed.value = PLAYBACK_SPEED_DEFAULT
	)
	speed_row.add_child(_btn_speed_reset)

	_btn_cam_mode = Button.new()
	_btn_cam_mode.theme_type_variation = &"ButtonSecondary"
	_btn_cam_mode.text = I18nScript.t("Camera: 1ST PERSON [V]")
	UIIcons.set_button_icon(_btn_cam_mode, "camera", 16)
	_btn_cam_mode.add_theme_font_size_override("font_size", 14)
	_btn_cam_mode.custom_minimum_size = Vector2(226, 38)
	_btn_cam_mode.focus_mode = Control.FOCUS_NONE
	_btn_cam_mode.pressed.connect(func(): camera_mode_toggled.emit())
	media_row.add_child(_btn_cam_mode)

	var pilot_plate := PanelContainer.new()
	pilot_plate.name = "DemoPilotIndicator"
	pilot_plate.add_theme_stylebox_override("panel", _make_plate_sb(UI.BG_PANEL_ALT, UI.BORDER_DEFAULT, UI.CUT_XS, 1.0, 10.0, 4.0))
	pilot_plate.custom_minimum_size = Vector2(180, 38)
	pilot_plate.size_flags_horizontal = SIZE_EXPAND_FILL
	media_row.add_child(pilot_plate)

	var pilot_hb := HBoxContainer.new()
	pilot_hb.add_theme_constant_override("separation", 6)
	pilot_hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	pilot_plate.add_child(pilot_hb)

	pilot_hb.add_child(UIIcons.make_icon_rect("user", 16, UI.ACCENT_PRIMARY))

	_lbl_target_info = Label.new()
	_lbl_target_info.text = I18nScript.t("Pilot: —")
	_lbl_target_info.add_theme_font_size_override("font_size", 14)
	_lbl_target_info.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_lbl_target_info.clip_text = true
	_lbl_target_info.size_flags_horizontal = SIZE_EXPAND_FILL
	_lbl_target_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pilot_hb.add_child(_lbl_target_info)

func _init_roster_styles() -> void:
	if _sb_roster_normal != null:
		return
	_sb_roster_normal = _make_plate_sb(UI.BG_PANEL, UI.BORDER_DEFAULT, UI.CUT_XS, 1.0, 12.0, 4.0)
	_sb_roster_selected = _make_plate_sb(UI.BG_PANEL_ALT, UI.ACCENT_PRIMARY, UI.CUT_XS, UI.BORDER_W, 12.0, 4.0)

func _build_hints_widget() -> void:
	_btn_hints_toggle = Button.new()
	_btn_hints_toggle.theme_type_variation = &"ButtonSecondary"
	_btn_hints_toggle.text = I18nScript.t("Hints ▸")
	UIIcons.set_button_icon(_btn_hints_toggle, "question", 16)
	_btn_hints_toggle.focus_mode = Control.FOCUS_NONE
	_btn_hints_toggle.custom_minimum_size = Vector2(260, 38)
	_btn_hints_toggle.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
	_btn_hints_toggle.pressed.connect(func():
		_hints_panel.visible = not _hints_panel.visible
		_btn_hints_toggle.text = I18nScript.t("Hints ▾") if _hints_panel.visible else I18nScript.t("Hints ▸")
	)
	_right_root.add_child(_btn_hints_toggle)

	_hints_panel = PanelContainer.new()
	_hints_panel.visible = false
	_hints_panel.add_theme_stylebox_override("panel", _make_plate_sb(UI.HUD_PLATE_BG, UI.BORDER_DEFAULT, UI.CUT_SM, UI.BORDER_W, 12.0, 8.0))

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_hints_panel.add_child(vb)

	var title_lbl = Label.new()
	title_lbl.text = I18nScript.t("CONTROL HINTS")
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	vb.add_child(title_lbl)

	var lines: Array[String] = [
		I18nScript.t("[P] — Pause / Play"),
		I18nScript.t("[Tab] / [1..9] — Switch player"),
		I18nScript.t("[V] — Camera mode (1st / 3rd / Free)"),
		I18nScript.t("[F3 / H] — Diagnostics & FPS"),
		I18nScript.t("Free cam: RMB + WASD, Space / Shift, Scroll")
	]
	for line in lines:
		var lbl = Label.new()
		lbl.text = line
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		vb.add_child(lbl)

	_right_root.add_child(_hints_panel)

func _update_score_display(left_val: int, right_val: int, has_right: bool = true) -> void:
	if _lbl_left_score:
		_lbl_left_score.text = "%d" % left_val
	if _lbl_right_score:
		_lbl_right_score.text = "%d" % right_val
	if _lbl_score_sep:
		_lbl_score_sep.visible = has_right
	if _pnl_right_score:
		_pnl_right_score.visible = has_right
	if _pnl_left_score and _sb_score_normal and _sb_score_lead:
		var left_leads: bool = has_right and left_val > right_val
		_pnl_left_score.add_theme_stylebox_override("panel", _sb_score_lead if left_leads else _sb_score_normal)
	if _pnl_right_score and _sb_score_normal and _sb_score_lead:
		var right_leads: bool = has_right and right_val > left_val
		_pnl_right_score.add_theme_stylebox_override("panel", _sb_score_lead if right_leads else _sb_score_normal)

func _build_settings_widget() -> void:
	_btn_settings_toggle = Button.new()
	_btn_settings_toggle.theme_type_variation = &"ButtonSecondary"
	_btn_settings_toggle.text = I18nScript.t("View / Layers ▸")
	UIIcons.set_button_icon(_btn_settings_toggle, "settings", 16)
	_btn_settings_toggle.focus_mode = Control.FOCUS_NONE
	_btn_settings_toggle.custom_minimum_size = Vector2(260, 38)
	_btn_settings_toggle.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
	_btn_settings_toggle.pressed.connect(func():
		_settings_panel.visible = not _settings_panel.visible
		_btn_settings_toggle.text = I18nScript.t("View / Layers ▾") if _settings_panel.visible else I18nScript.t("View / Layers ▸")
	)
	_right_root.add_child(_btn_settings_toggle)

	_settings_panel = PanelContainer.new()
	_settings_panel.visible = false
	_settings_panel.add_theme_stylebox_override("panel", _make_plate_sb(UI.HUD_PLATE_BG, UI.BORDER_DEFAULT, UI.CUT_SM, UI.BORDER_W, 12.0, 10.0))

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_settings_panel.add_child(vb)

	# Прозрачные объекты
	var chk_transp = CheckBox.new()
	chk_transp.text = I18nScript.t("Transparent objects")
	chk_transp.focus_mode = Control.FOCUS_NONE
	chk_transp.tooltip_text = I18nScript.t("Make map obstacles semi-transparent to see through walls")
	chk_transp.toggled.connect(func(v: bool):
		transparent_objects_toggled.emit(v)
	)
	vb.add_child(chk_transp)

	# Траектории полёта игроков
	var chk_traj = CheckBox.new()
	chk_traj.text = I18nScript.t("Trajectories")
	chk_traj.focus_mode = Control.FOCUS_NONE
	chk_traj.tooltip_text = I18nScript.t("Show flight trajectory lines for all players (dot color next to player name)")
	chk_traj.toggled.connect(func(v: bool):
		trajectories_toggled.emit(v)
	)
	vb.add_child(chk_traj)

	# Отображение зоны (только для дуэли)
	_chk_duel_zone = CheckBox.new()
	_chk_duel_zone.text = I18nScript.t("Show zone")
	_chk_duel_zone.button_pressed = true
	_chk_duel_zone.visible = false
	_chk_duel_zone.focus_mode = Control.FOCUS_NONE
	_chk_duel_zone.tooltip_text = I18nScript.t("Show or hide the shrinking duel safe zone sphere")
	_chk_duel_zone.toggled.connect(func(v: bool):
		duel_zone_toggled.emit(v)
	)
	vb.add_child(_chk_duel_zone)

	var lbl_col_w: float = _calc_settings_label_min_width()

	# Скорость полёта в режиме свободного просмотра
	var fly_row = HBoxContainer.new()
	fly_row.add_theme_constant_override("separation", 8)
	vb.add_child(fly_row)

	var lbl_fly = Label.new()
	lbl_fly.text = I18nScript.t("Fly: %d") % int(round(FREE_CAM_SPEED_DEFAULT))
	lbl_fly.custom_minimum_size = Vector2(lbl_col_w, 0.0)
	lbl_fly.clip_text = true
	fly_row.add_child(lbl_fly)
	_lbl_fly = lbl_fly

	var sld_fly = HSlider.new()
	sld_fly.focus_mode = Control.FOCUS_NONE
	sld_fly.min_value = FREE_CAM_SPEED_MIN
	sld_fly.max_value = FREE_CAM_SPEED_MAX
	sld_fly.step = 1.0
	sld_fly.value = FREE_CAM_SPEED_DEFAULT
	sld_fly.custom_minimum_size = Vector2(124, 0)
	sld_fly.size_flags_horizontal = SIZE_EXPAND_FILL
	sld_fly.size_flags_vertical = SIZE_SHRINK_CENTER
	sld_fly.tooltip_text = I18nScript.t("Camera flight speed in free cam mode")
	sld_fly.value_changed.connect(func(v: float) -> void:
		var clamped: float = clampf(v, FREE_CAM_SPEED_MIN, FREE_CAM_SPEED_MAX)
		lbl_fly.text = I18nScript.t("Fly: %d") % int(round(clamped))
		free_cam_speed_changed.emit(clamped)
	)
	fly_row.add_child(sld_fly)
	_sld_fly = sld_fly

	# Ползунок FOV (угол обзора камеры)
	var fov_row = HBoxContainer.new()
	fov_row.add_theme_constant_override("separation", 8)
	vb.add_child(fov_row)

	var lbl_fov = Label.new()
	lbl_fov.text = "FOV: 90"
	lbl_fov.custom_minimum_size = Vector2(lbl_col_w, 0.0)
	lbl_fov.clip_text = true
	fov_row.add_child(lbl_fov)
	_lbl_fov = lbl_fov

	var sld_fov = HSlider.new()
	sld_fov.focus_mode = Control.FOCUS_NONE
	sld_fov.min_value = 50.0
	sld_fov.max_value = 130.0
	sld_fov.step = 1.0
	sld_fov.value = 90.0
	sld_fov.custom_minimum_size = Vector2(124, 0)
	sld_fov.size_flags_horizontal = SIZE_EXPAND_FILL
	sld_fov.size_flags_vertical = SIZE_SHRINK_CENTER
	sld_fov.tooltip_text = I18nScript.t("Camera field of view (FOV 50° - 130°)")
	sld_fov.value_changed.connect(func(v: float) -> void:
		lbl_fov.text = "FOV: %d" % int(round(v))
		fov_changed.emit(v)
	)
	fov_row.add_child(sld_fov)
	_sld_fov = sld_fov

	# Объектив (Lens)
	var ss_lens: Node = get_node_or_null("/root/SettingsService")
	var lens_row = HBoxContainer.new()
	lens_row.add_theme_constant_override("separation", 8)
	vb.add_child(lens_row)

	var lbl_lens = Label.new()
	lbl_lens.text = I18nScript.t("Lens:")
	lbl_lens.custom_minimum_size = Vector2(lbl_col_w, 0.0)
	lbl_lens.clip_text = true
	lens_row.add_child(lbl_lens)

	var opt_lens = OptionButton.new()
	opt_lens.focus_mode = Control.FOCUS_NONE
	opt_lens.size_flags_horizontal = SIZE_EXPAND_FILL
	opt_lens.custom_minimum_size = Vector2(124, 0)
	for i in range(SettingsServiceScript.LENS_MODE_NAMES.size()):
		opt_lens.add_item(SettingsServiceScript.LENS_MODE_NAMES[i], i)
	if ss_lens:
		opt_lens.selected = clampi(int(ss_lens.get("lens_mode")), 0, SettingsServiceScript.LENS_MODE_NAMES.size() - 1)
	opt_lens.item_selected.connect(func(idx: int) -> void:
		var ss_cur: Node = get_node_or_null("/root/SettingsService")
		if ss_cur and ss_cur.has_method("set_lens_mode"):
			ss_cur.set_lens_mode(idx)
	)
	lens_row.add_child(opt_lens)
	_opt_lens = opt_lens

	var lens_str_row = HBoxContainer.new()
	lens_str_row.add_theme_constant_override("separation", 8)
	vb.add_child(lens_str_row)

	var init_lens_pct: float = roundf((float(ss_lens.get("lens_strength")) if ss_lens else SettingsServiceScript.LENS_STRENGTH_DEFAULT) * 100.0)
	var lbl_lens_str = Label.new()
	lbl_lens_str.text = I18nScript.t("Strength: %d%%") % int(round(init_lens_pct))
	lbl_lens_str.custom_minimum_size = Vector2(lbl_col_w, 0.0)
	lbl_lens_str.clip_text = true
	lens_str_row.add_child(lbl_lens_str)
	_lbl_lens_str = lbl_lens_str

	var sld_lens_str = HSlider.new()
	sld_lens_str.focus_mode = Control.FOCUS_NONE
	sld_lens_str.min_value = 0.0
	sld_lens_str.max_value = 100.0
	sld_lens_str.step = 1.0
	sld_lens_str.value = init_lens_pct
	sld_lens_str.custom_minimum_size = Vector2(124, 0)
	sld_lens_str.size_flags_horizontal = SIZE_EXPAND_FILL
	sld_lens_str.size_flags_vertical = SIZE_SHRINK_CENTER
	sld_lens_str.tooltip_text = I18nScript.t("Lens distortion strength (0% - 100%)")
	sld_lens_str.value_changed.connect(func(v: float) -> void:
		lbl_lens_str.text = I18nScript.t("Strength: %d%%") % int(round(v))
		var ss_cur: Node = get_node_or_null("/root/SettingsService")
		if ss_cur and ss_cur.has_method("set_lens_strength"):
			ss_cur.set_lens_strength(v / 100.0)
	)
	lens_str_row.add_child(sld_lens_str)
	_sld_lens_str = sld_lens_str

	# Масштаб списка игроков слева (60% - 150%)
	var roster_row = HBoxContainer.new()
	roster_row.add_theme_constant_override("separation", 8)
	vb.add_child(roster_row)

	var lbl_rscale = Label.new()
	lbl_rscale.text = I18nScript.t("List: %d%%") % int(round(_players_scale * 100.0))
	lbl_rscale.custom_minimum_size = Vector2(lbl_col_w, 0.0)
	lbl_rscale.clip_text = true
	lbl_rscale.tooltip_text = I18nScript.t("Display scale of the player list on the left")
	roster_row.add_child(lbl_rscale)
	_lbl_rscale = lbl_rscale

	_rscale_save_timer = Timer.new()
	_rscale_save_timer.one_shot = true
	_rscale_save_timer.wait_time = 0.35
	_rscale_save_timer.timeout.connect(_flush_roster_scale_pref)
	add_child(_rscale_save_timer)

	var sld_rscale = HSlider.new()
	sld_rscale.focus_mode = Control.FOCUS_NONE
	sld_rscale.min_value = 60.0
	sld_rscale.max_value = 150.0
	sld_rscale.step = 5.0
	sld_rscale.value = roundf(_players_scale * 100.0)
	sld_rscale.custom_minimum_size = Vector2(124, 0)
	sld_rscale.size_flags_horizontal = SIZE_EXPAND_FILL
	sld_rscale.size_flags_vertical = SIZE_SHRINK_CENTER
	sld_rscale.tooltip_text = I18nScript.t("Scale of the player list on the left (60% – 150%)")
	sld_rscale.drag_started.connect(func() -> void:
		_rscale_dragging = true
		if _rscale_save_timer:
			_rscale_save_timer.stop()
	)
	sld_rscale.drag_ended.connect(func(_val_changed: bool) -> void:
		_rscale_dragging = false
		if _rscale_save_timer:
			_rscale_save_timer.stop()
		_flush_roster_scale_pref()
	)
	sld_rscale.value_changed.connect(func(v: float) -> void:
		var new_scale: float = clampf(v / 100.0, 0.60, 1.50)
		lbl_rscale.text = I18nScript.t("List: %d%%") % int(round(v))
		if not is_equal_approx(new_scale, _players_scale):
			_players_scale = new_scale
			_apply_players_scale()
		_rscale_dirty = true
		if not _rscale_dragging and _rscale_save_timer and _rscale_save_timer.is_inside_tree():
			_rscale_save_timer.start()
	)
	roster_row.add_child(sld_rscale)
	_sld_rscale = sld_rscale
	_apply_players_scale()

	_right_root.add_child(_settings_panel)

func _calc_settings_label_min_width() -> float:
	var font: Font = UITheme.get_font("font", "Label")
	var font_size: int = UITheme.get_font_size("font_size", "Label")
	if font_size <= 0:
		font_size = 20
	var max_w: float = 0.0
	if font != null:
		var samples: Array[String] = [
			I18nScript.t("Fly: 150"),
			I18nScript.t("Fly: 888"),
			"FOV: 130",
			"FOV: 888",
			I18nScript.t("Lens:"),
			I18nScript.t("Strength: 100%"),
			I18nScript.t("List: 150%"),
			I18nScript.t("List: 888%"),
		]
		for sample: String in samples:
			var sz: Vector2 = font.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			max_w = maxf(max_w, sz.x)
	return maxf(124.0, ceilf(max_w) + 10.0)

func _flush_roster_scale_pref() -> void:
	if not _rscale_dirty:
		return
	_rscale_dirty = false
	PreviewTrashHelper.set_ui_pref("demo_roster_scale", _players_scale)

func _exit_tree() -> void:
	_flush_roster_scale_pref()

func _format_playback_speed(speed: float) -> String:
	var sp: float = snappedf(clampf(speed, PLAYBACK_SPEED_MIN, PLAYBACK_SPEED_MAX), PLAYBACK_SPEED_STEP)
	return I18nScript.t("Speed: %.2fx") % sp

func _calc_speed_label_min_width() -> float:
	var font: Font = UITheme.get_font("font", "Label")
	var font_size: int = 14
	var max_w: float = 0.0
	if font != null:
		for sample: String in [I18nScript.t("Speed: 4.00x"), I18nScript.t("Speed: 8.88x")]:
			var sz: Vector2 = font.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			max_w = maxf(max_w, sz.x)
	return maxf(112.0, ceilf(max_w) + 10.0)

func set_playback_speed(speed: float) -> void:
	var sp: float = snappedf(clampf(speed, PLAYBACK_SPEED_MIN, PLAYBACK_SPEED_MAX), PLAYBACK_SPEED_STEP)
	if _sld_speed:
		_sld_speed.set_value_no_signal(sp)
	if _lbl_speed:
		_lbl_speed.text = _format_playback_speed(sp)

func set_free_cam_speed(speed: float) -> void:
	var clamped: float = clampf(speed, FREE_CAM_SPEED_MIN, FREE_CAM_SPEED_MAX)
	if _sld_fly:
		_sld_fly.set_value_no_signal(clamped)
	if _lbl_fly:
		_lbl_fly.text = I18nScript.t("Fly: %d") % int(round(clamped))

func is_point_over_settings_slider(screen_pos: Vector2) -> bool:
	if _player_panel != null and _player_panel.visible and _sld_speed != null and _sld_speed.is_visible_in_tree():
		if _sld_speed.get_global_rect().has_point(screen_pos):
			return true
	if _settings_panel == null or not _settings_panel.visible:
		return false
	for sld: HSlider in [_sld_fly, _sld_fov, _sld_lens_str, _sld_rscale]:
		if sld != null and sld.is_visible_in_tree() and sld.get_global_rect().has_point(screen_pos):
			return true
	return false

func _build_chat_ui() -> void:
	_chat_root = VBoxContainer.new()
	_chat_root.name = "DemoChatRoot"
	_chat_root.anchor_left = 0.0
	_chat_root.anchor_right = 0.0
	_chat_root.anchor_top = 1.0
	_chat_root.anchor_bottom = 1.0
	_chat_root.offset_left = 24.0
	_chat_root.offset_right = 424.0
	_chat_root.offset_top = -412.0
	_chat_root.offset_bottom = -126.0
	_chat_root.alignment = BoxContainer.ALIGNMENT_END
	_chat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chat_root)

	_chat_box = VBoxContainer.new()
	_chat_box.name = "DemoChatBox"
	_chat_box.alignment = BoxContainer.ALIGNMENT_END
	_chat_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_box.add_theme_constant_override("separation", 3)
	_chat_root.add_child(_chat_box)

	var sb := _make_plate_sb(Color(UI.BG_PANEL, 0.76), Color(UI.BORDER_DEFAULT, 0.55), UI.CUT_XS, 1.0, 8.0, 3.0)

	_chat_slots.clear()
	for i in range(MAX_CHAT_SLOTS):
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		panel.add_theme_stylebox_override("panel", sb)
		panel.visible = false

		var lbl := Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(360.0, 0.0)
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		lbl.add_theme_constant_override("outline_size", 4)
		panel.add_child(lbl)

		_chat_box.add_child(panel)
		_chat_slots.append({
			"panel": panel,
			"lbl": lbl,
			"last_text": "",
			"last_col": Color.WHITE,
			"active": false
		})

	var ss = _get_settings_service()
	if ss and ss.has_signal("chat_settings_changed"):
		ss.chat_settings_changed.connect(_apply_chat_settings)
	_apply_chat_settings()

func _get_settings_service() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root:
		return get_tree().root.get_node_or_null("SettingsService")
	return null

func _apply_chat_settings() -> void:
	if not _chat_root:
		return
	var ss = _get_settings_service()
	var on: bool = bool(ss.chat_enabled) if ss and "chat_enabled" in ss else true
	var sc: float = clampf(float(ss.chat_scale), 0.6, 1.8) if ss and "chat_scale" in ss else 1.0
	_chat_root.visible = on
	_chat_root.offset_right = _chat_root.offset_left + 400.0 * sc
	for slot in _chat_slots:
		if is_instance_valid(slot["lbl"]):
			slot["lbl"].add_theme_font_size_override("font_size", int(14.0 * sc))
			slot["lbl"].custom_minimum_size = Vector2(360.0 * sc, 0.0)
		if is_instance_valid(slot["panel"]):
			var sb = slot["panel"].get_theme_stylebox("panel")
			if sb is StyleBox:
				sb.content_margin_left = int(8.0 * sc)
				sb.content_margin_right = int(8.0 * sc)
				sb.content_margin_top = int(3.0 * sc)
				sb.content_margin_bottom = int(3.0 * sc)

func _update_chat_playback(curr_t: float) -> void:
	if not _chat_root or not _chat_root.visible:
		return
	if _chat_messages.is_empty():
		if _any_chat_slot_active:
			_hide_all_chat_slots()
		return

	# Быстрый двоичный поиск самого свежего сообщения на текущий момент curr_t
	var low: int = 0
	var high: int = _chat_messages.size() - 1
	var upper_idx: int = -1
	while low <= high:
		var mid: int = (low + high) >> 1
		if float(_chat_messages[mid].get("t", 0.0)) <= curr_t:
			upper_idx = mid
			low = mid + 1
		else:
			high = mid - 1

	if upper_idx < 0:
		if _any_chat_slot_active:
			_hide_all_chat_slots()
		return

	# Находим начало диапазона видимости (не старше 5.8 сек, до 10 сообщений)
	var start_idx: int = upper_idx
	while start_idx >= 0:
		var m_t: float = float(_chat_messages[start_idx].get("t", 0.0))
		if curr_t - m_t >= 5.8:
			start_idx += 1
			break
		if upper_idx - start_idx >= MAX_CHAT_SLOTS - 1:
			break
		start_idx -= 1
	if start_idx < 0:
		start_idx = 0

	var count: int = upper_idx - start_idx + 1
	if count <= 0 or (curr_t - float(_chat_messages[upper_idx].get("t", 0.0)) >= 5.8):
		if _any_chat_slot_active:
			_hide_all_chat_slots()
		return

	# Отображаем сообщения в пуле слотов без аллокаций
	for slot_idx in range(count):
		var msg: Dictionary = _chat_messages[start_idx + slot_idx]
		var slot: Dictionary = _chat_slots[slot_idx]
		var age: float = maxf(0.0, curr_t - float(msg.get("t", 0.0)))
		var target_alpha: float = 1.0 if age <= 5.0 else clampf(1.0 - (age - 5.0) / 0.8, 0.0, 1.0)

		var sender: String = str(msg.get("sender", ""))
		var text: String = str(msg.get("text", ""))
		var full_text: String = "%s: %s" % [sender, text]

		if slot["last_text"] != full_text:
			slot["last_text"] = full_text
			slot["lbl"].text = full_text
			var col := _get_chat_sender_color(sender, str(msg.get("team", "")))
			slot["last_col"] = col
			slot["lbl"].add_theme_color_override("font_color", col)

		slot["panel"].modulate.a = target_alpha
		if not slot["active"]:
			slot["panel"].visible = true
			slot["active"] = true

	# Скрываем неиспользуемые слоты
	for i in range(count, MAX_CHAT_SLOTS):
		var slot: Dictionary = _chat_slots[i]
		if slot["active"]:
			slot["panel"].visible = false
			slot["last_text"] = ""
			slot["active"] = false

	_any_chat_slot_active = true

func _hide_all_chat_slots() -> void:
	for slot in _chat_slots:
		if slot["active"]:
			slot["panel"].visible = false
			slot["last_text"] = ""
			slot["active"] = false
	_any_chat_slot_active = false

func _get_chat_sender_color(sender: String, team: String) -> Color:
	if sender == "System" or sender == "Система" or team == "system":
		return Color(0.75, 0.75, 0.75)
	if team == "blue":
		return Color(0.15, 0.75, 1.0)
	if team == "orange":
		return Color(1.0, 0.541, 0.122)
	for r in _roster_meta:
		if str(r.get("name", "")) == sender:
			var r_team = str(r.get("team", ""))
			if r_team == "blue":
				return Color(0.15, 0.75, 1.0)
			elif r_team == "orange":
				return Color(1.0, 0.541, 0.122)
	return Color(1.0, 1.0, 1.0)

func _build_death_overlay() -> void:
	_death_overlay_panel = PanelContainer.new()
	_death_overlay_panel.anchor_left = 0.5
	_death_overlay_panel.anchor_top = 0.5
	_death_overlay_panel.anchor_right = 0.5
	_death_overlay_panel.anchor_bottom = 0.5
	_death_overlay_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_death_overlay_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_death_overlay_panel.custom_minimum_size = Vector2(340, 110)
	_death_overlay_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_death_overlay_panel.visible = false

	_death_overlay_panel.add_theme_stylebox_override("panel", _make_plate_sb(UI.BG_PANEL, UI.STATE_DANGER, UI.CUT_PANEL, UI.BORDER_W, 36.0, 18.0))
	add_child(_death_overlay_panel)

	var vb = VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	_death_overlay_panel.add_child(vb)

	var title_lbl = Label.new()
	title_lbl.text = I18nScript.t("PLAYER DESTROYED")
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 24)
	title_lbl.add_theme_color_override("font_color", UI.STATE_DANGER)
	vb.add_child(title_lbl)

	_lbl_death_timer = Label.new()
	_lbl_death_timer.text = I18nScript.t("Respawn in: %d s") % 10
	_lbl_death_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_death_timer.add_theme_font_size_override("font_size", 16)
	_lbl_death_timer.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	vb.add_child(_lbl_death_timer)

	var sub_lbl = Label.new()
	sub_lbl.text = I18nScript.t("Waiting for drone respawn in replay")
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vb.add_child(sub_lbl)

func _build_roster_buttons(roster: Array) -> void:
	_init_roster_styles()
	for ch in _roster_bar.get_children():
		ch.queue_free()
	_roster_items.clear()

	for entry in roster:
		var pid: int = int(entry.get("pid", 0))
		var p_name: String = str(entry.get("name", I18nScript.t("Player")))
		var p_team: String = str(entry.get("team", "blue"))
		var is_bot: bool = bool(entry.get("is_bot", false))

		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_stylebox_override("normal", _sb_roster_normal)
		btn.add_theme_stylebox_override("hover", _sb_roster_normal)
		btn.add_theme_stylebox_override("pressed", _sb_roster_normal)
		if _traj_colors.has(pid):
			var t_col: Color = _traj_colors[pid]
			var dot_img := Image.create(10, 10, false, Image.FORMAT_RGBA8)
			dot_img.fill(t_col)
			btn.icon = ImageTexture.create_from_image(dot_img)
		btn.text = (I18nScript.t("[BOT] ") if is_bot else "") + p_name
		var col := Color(0.3, 0.7, 1.0) if p_team == "blue" else Color(1.0, 0.6, 0.2)
		btn.add_theme_color_override("font_color", col)
		btn.pressed.connect(func(): player_selected.emit(pid))
		_roster_bar.add_child(btn)
		_roster_items.append({
			"pid": pid,
			"btn": btn,
			"name": p_name,
			"team": p_team,
			"is_bot": is_bot
		})
	_apply_players_scale()

func _apply_players_scale() -> void:
	var s := clampf(_players_scale, 0.60, 1.50)
	if _players_root:
		_players_root.custom_minimum_size.x = roundf(210.0 * s)
	if _btn_players_toggle:
		_btn_players_toggle.custom_minimum_size = Vector2(roundf(150.0 * s), roundf(32.0 * s))
		_btn_players_toggle.add_theme_font_size_override("font_size", clampi(int(round(float(UI.FONT_CAPTION) * s)), 10, 22))
	if _roster_bar:
		_roster_bar.add_theme_constant_override("separation", maxi(2, int(round(6.0 * s))))
	_init_roster_styles()
	var mv := clampf(4.0 * s, 1.0, 8.0)
	var mh := clampf(12.0 * s, 6.0, 18.0)
	for sb: StyleBox in [_sb_roster_normal, _sb_roster_selected]:
		if sb != null:
			sb.content_margin_top = mv
			sb.content_margin_bottom = mv
			sb.content_margin_left = mh
			sb.content_margin_right = mh
	var fsz := clampi(int(round(14.0 * s)), 9, 24)
	var bh := roundf(28.0 * s)
	for item in _roster_items:
		var b := item.get("btn") as Button
		if is_instance_valid(b):
			b.add_theme_font_size_override("font_size", fsz)
			b.custom_minimum_size = Vector2(0.0, bh)

func _spawn_timeline_markers(filter_pid: int = -1) -> void:
	if not _markers_container:
		return
	for ch in _markers_container.get_children():
		_markers_container.remove_child(ch)
		ch.queue_free()

	var sb_marker := StyleBoxEmpty.new()
	sb_marker.content_margin_left = 0.0
	sb_marker.content_margin_top = 0.0
	sb_marker.content_margin_right = 0.0
	sb_marker.content_margin_bottom = 0.0

	for ev in _events:
		var ev_t: float = float(ev.get("t", 0.0))
		var ev_type: String = str(ev.get("type", ""))
		var actor: int = int(ev.get("actor", -1))
		var target: int = int(ev.get("target", -1))

		# Фильтрация по текущему выбранному игроку/боту
		if filter_pid > 0 and not _is_duel:
			var belongs_to_player: bool = false
			if ev_type == "goal" or ev_type == "role_swap":
				belongs_to_player = true
			elif ev_type == "death" or ev_type == "crash":
				belongs_to_player = (target == filter_pid or (actor == filter_pid and target == -1))
			elif ev_type == "kill":
				belongs_to_player = (actor == filter_pid)
			elif ev_type == "pass" or ev_type == "steal" or ev_type == "throw" or ev_type == "pickup":
				belongs_to_player = (actor == filter_pid)
			else:
				belongs_to_player = (actor == filter_pid or target == filter_pid)

			if not belongs_to_player:
				continue

		var pct: float = clampf(ev_t / _duration, 0.0, 1.0)

		var icon_name := "circle_filled"
		var tip_title := I18nScript.t("Event")
		match ev_type:
			"goal":
				icon_name = "ball"
				tip_title = I18nScript.t("Goal!")
			"death", "crash":
				icon_name = "skull"
				tip_title = I18nScript.t("Crash / Takedown")
			"kill":
				icon_name = "target"
				tip_title = I18nScript.t("Enemy takedown")
			"pass":
				icon_name = "handshake"
				tip_title = I18nScript.t("Pass to ally")
			"steal":
				icon_name = "bolt"
				tip_title = I18nScript.t("Ball steal")
			"throw":
				icon_name = "rocket"
				tip_title = I18nScript.t("Ball throw")
			"role_swap":
				icon_name = "refresh"
				tip_title = I18nScript.t("Role swap")
			"freeze":
				icon_name = "target"
				tip_title = I18nScript.t("Freeze")
			"unfreeze":
				icon_name = "bolt"
				tip_title = I18nScript.t("Unfreeze")

		var btn_m := Button.new()
		btn_m.text = ""
		UIIcons.set_button_icon(btn_m, icon_name, 16)
		btn_m.flat = true
		btn_m.focus_mode = Control.FOCUS_NONE
		btn_m.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn_m.add_theme_stylebox_override("normal", sb_marker)
		btn_m.add_theme_stylebox_override("hover", sb_marker)
		btn_m.add_theme_stylebox_override("pressed", sb_marker)
		btn_m.add_theme_stylebox_override("focus", sb_marker)
		btn_m.add_theme_stylebox_override("disabled", sb_marker)
		btn_m.tooltip_text = "%s [%s]\n%s" % [tip_title, _format_time(ev_t), str(ev.get("desc", ""))]
		btn_m.custom_minimum_size = Vector2(22, 22)
		btn_m.add_theme_font_size_override("font_size", 14)
		if ev_type == "goal":
			btn_m.add_theme_color_override("icon_normal_color", Color(1.0, 0.88, 0.25))
			btn_m.add_theme_color_override("icon_hover_color", Color(1.0, 0.96, 0.55))
			btn_m.add_theme_color_override("icon_pressed_color", Color(1.0, 0.8, 0.15))
		elif ev_type == "freeze":
			btn_m.add_theme_color_override("icon_normal_color", Color(0.35, 0.88, 1.0))
		elif ev_type == "unfreeze":
			btn_m.add_theme_color_override("icon_normal_color", Color(0.45, 1.0, 0.65))
		if ev_type == "goal" or ev_type == "role_swap":
			btn_m.z_index = 2
		btn_m.anchor_left = pct
		btn_m.anchor_right = pct
		btn_m.offset_left = -11.0
		btn_m.offset_right = 11.0
		btn_m.offset_top = 1.0
		btn_m.offset_bottom = 23.0
		btn_m.mouse_filter = MOUSE_FILTER_PASS
		btn_m.pressed.connect(func():
			seek_requested.emit(maxf(0.0, ev_t - 2.0))
		)
		_markers_container.add_child(btn_m)

func _make_crosshair() -> Control:
	var c := Control.new()
	c.set_anchors_preset(PRESET_CENTER)
	c.mouse_filter = MOUSE_FILTER_IGNORE

	var dot := ColorRect.new()
	dot.color = Color(1.0, 1.0, 1.0, 0.85)
	dot.size = Vector2(4, 4)
	dot.position = Vector2(-2, -2)
	dot.mouse_filter = MOUSE_FILTER_IGNORE
	c.add_child(dot)

	var l_left := ColorRect.new()
	l_left.color = Color(1, 1, 1, 0.75)
	l_left.size = Vector2(10, 2)
	l_left.position = Vector2(-16, -1)
	c.add_child(l_left)

	var l_right := ColorRect.new()
	l_right.color = Color(1, 1, 1, 0.75)
	l_right.size = Vector2(10, 2)
	l_right.position = Vector2(6, -1)
	c.add_child(l_right)

	var l_top := ColorRect.new()
	l_top.color = Color(1, 1, 1, 0.75)
	l_top.size = Vector2(2, 10)
	l_top.position = Vector2(-1, -16)
	c.add_child(l_top)

	var l_bot := ColorRect.new()
	l_bot.color = Color(1, 1, 1, 0.75)
	l_bot.size = Vector2(2, 10)
	l_bot.position = Vector2(-1, 6)
	c.add_child(l_bot)

	return c

func _format_time(sec: float) -> String:
	var s: int = int(floor(sec))
	var m: int = s / 60
	s = s % 60
	return "%02d:%02d" % [m, s]

func _build_stick_widget(offset_x: float, title: String) -> Control:
	var sz := 54.0
	var bottom_clearance := 130.0
	var outer := Control.new()
	outer.name = title + "_Outer"
	outer.custom_minimum_size = Vector2(sz, sz)
	outer.anchor_left = 0.5
	outer.anchor_right = 0.5
	outer.anchor_top = 1.0
	outer.anchor_bottom = 1.0
	outer.offset_left = offset_x - sz * 0.5
	outer.offset_right = offset_x + sz * 0.5
	outer.offset_top = -(sz + bottom_clearance)
	outer.offset_bottom = -bottom_clearance

	var border := Panel.new()
	border.set_anchors_preset(PRESET_FULL_RECT)
	border.add_theme_stylebox_override("panel", _make_plate_sb(UI.HUD_PLATE_BG, UI.BORDER_DEFAULT, UI.CUT_XS, 1.0, 0.0, 0.0))
	outer.add_child(border)

	var hline := ColorRect.new()
	hline.color = Color(1, 1, 1, 0.15)
	hline.anchor_left = 0.0
	hline.anchor_right = 1.0
	hline.anchor_top = 0.5
	hline.anchor_bottom = 0.5
	hline.offset_top = -0.5
	hline.offset_bottom = 0.5
	outer.add_child(hline)

	var vline := ColorRect.new()
	vline.color = Color(1, 1, 1, 0.15)
	vline.anchor_left = 0.5
	vline.anchor_right = 0.5
	vline.anchor_top = 0.0
	vline.anchor_bottom = 1.0
	vline.offset_left = -0.5
	vline.offset_right = 0.5
	outer.add_child(vline)

	var dot := ColorRect.new()
	dot.name = "Dot"
	dot.color = UI.ACCENT_PRIMARY
	dot.size = Vector2(6, 6)
	dot.position = Vector2((sz - 6) * 0.5, (sz - 6) * 0.5)
	outer.add_child(dot)
	DroneHudDebugScript.attach_stick_trail(outer, dot)

	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl.anchor_left = 0.5
	lbl.anchor_right = 0.5
	lbl.anchor_top = 1.0
	lbl.anchor_bottom = 1.0
	lbl.offset_left = -30.0
	lbl.offset_right = 30.0
	lbl.offset_top = 2.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(lbl)

	add_child(outer)
	return outer

