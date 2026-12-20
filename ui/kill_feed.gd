class_name KillFeed
extends Control

const GameRulesScript = preload("res://autoload/game_rules.gd")

# ==============================================================================
# KillFeed — Лента событий матча в правом верхнем углу (стиль Acid Volt)
# Поддерживает: Футбол (голы, выбивание/перехват, сбития, аварии) и Дуэли (поимки, крушения)
# Работает и в одиночной, и в сетевой игре. Масштаб: SettingsService.killfeed_scale
# ==============================================================================

const MAX_ENTRIES: int = 8
const ENTRY_LIFETIME_SEC: float = 5.0
const ENTRY_FADEOUT_SEC: float = 0.55
const FONT_SIZE: int = 13
const BADGE_FONT_SIZE: int = 11
const MARGIN_TOP: float = 16.0
const MARGIN_RIGHT: float = 16.0

const TEAM_COLORS: Dictionary = {
	"blue":   Color("#4DC3FF"),
	"orange": Color("#FF9E3D"),
}
const DEATH_COLOR: Color = Color(0.78, 0.82, 0.88)
const LOCAL_BG_COLOR: Color = Color(0.07, 0.09, 0.11, 0.90)
const DEFAULT_BG_COLOR: Color = Color(0.05, 0.06, 0.08, 0.82)

const REASON_KILL:         String = "kill"
const REASON_FALL:         String = "fall"
const REASON_WALL:         String = "wall"
const REASON_KILL_VOLUME:  String = "kill_volume"

var _vbox: VBoxContainer = null
var local_peer_id: int = 1

func _ensure_vbox() -> void:
	if _vbox == null:
		_vbox = VBoxContainer.new()
		_vbox.name = "KillFeedVBox"
		_vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
		_vbox.add_theme_constant_override("separation", 6)
		_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		_vbox.size_flags_horizontal = SIZE_EXPAND_FILL
		_vbox.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(_vbox)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left   = -480.0
	offset_right  = -MARGIN_RIGHT
	offset_top    = MARGIN_TOP
	offset_bottom = 420.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_END

	mouse_filter = MOUSE_FILTER_IGNORE
	modulate.a = 0.95

	_ensure_vbox()
	_apply_scale()

	var ss = _get_settings_service()
	if ss and ss.has_signal("killfeed_settings_changed"):
		if not ss.killfeed_settings_changed.is_connected(_on_settings_changed):
			ss.killfeed_settings_changed.connect(_on_settings_changed)
	if ss and ss.has_signal("hud_visual_settings_changed"):
		if not ss.hud_visual_settings_changed.is_connected(_on_settings_changed):
			ss.hud_visual_settings_changed.connect(_on_settings_changed)
	var vp: Viewport = get_viewport()
	if vp and not vp.size_changed.is_connected(_on_settings_changed):
		vp.size_changed.connect(_on_settings_changed)

func _on_settings_changed() -> void:
	_apply_scale()

func _apply_scale() -> void:
	var ss = _get_settings_service()
	var cfg: Dictionary = ss.get_hud_widget_cfg("killfeed") if (ss and ss.has_method("get_hud_widget_cfg")) else {"scale": (ss.killfeed_scale if ss and "killfeed_scale" in ss else 1.0), "alpha": 1.0, "offset": Vector2.ZERO}
	var sc: float = clampf(float(cfg.get("scale", 1.0)), 0.5, 2.0)
	var al: float = clampf(float(cfg.get("alpha", 1.0)), 0.1, 1.0)
	var vp: Viewport = get_viewport()
	var vp_size: Vector2 = vp.get_visible_rect().size if vp else Vector2(1920.0, 1080.0)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1920.0, 1080.0)
	var pivot := Vector2(464.0, 0.0)
	var off: Vector2 = Vector2.ZERO
	if ss and ss.has_method("virtual_offset_to_viewport") and ss.has_method("clamp_control_offset_to_viewport"):
		var raw_off: Vector2 = ss.virtual_offset_to_viewport(cfg.get("offset", Vector2.ZERO), vp_size)
		var base_pos := Vector2(vp_size.x - 480.0, MARGIN_TOP)
		var base_size := Vector2(464.0, 420.0 - MARGIN_TOP)
		off = ss.clamp_control_offset_to_viewport(base_pos, base_size, pivot, sc, raw_off, vp_size)
	modulate.a = al
	pivot_offset = pivot
	scale = Vector2(sc, sc)
	offset_left = -480.0 + off.x
	offset_right = -MARGIN_RIGHT + off.x
	offset_top = MARGIN_TOP + off.y
	offset_bottom = 420.0 + off.y

# ──────────────────────────────────────────────────────────────────────────────
# Публичный API
# ──────────────────────────────────────────────────────────────────────────────

func add_event(killer_id: int, victim_id: int, reason: String) -> void:
	_ensure_vbox()
	var nm = _get_network_manager()
	var victim_name: String = _resolve_name(victim_id, nm)
	var victim_team: String = _resolve_team(victim_id, nm)
	var is_local: bool = (killer_id == local_peer_id or victim_id == local_peer_id)
	var row: PanelContainer = _build_row(killer_id, victim_id, reason, victim_name, victim_team, nm, is_local)
	_push_row(row)

func add_goal_event(scorer_name: String, scorer_team: String, conceding_team: String) -> void:
	_ensure_vbox()
	var is_local: bool = _is_local_name(scorer_name)
	var row: PanelContainer = _build_goal_row(scorer_name, scorer_team, conceding_team, is_local)
	_push_row(row)

func add_steal_event(stealer_name: String, stealer_team: String, victim_name: String, victim_team: String) -> void:
	_ensure_vbox()
	var is_local: bool = _is_local_name(stealer_name) or _is_local_name(victim_name)
	var row: PanelContainer = _build_steal_row(stealer_name, stealer_team, victim_name, victim_team, is_local)
	_push_row(row)

func _push_row(row: PanelContainer) -> void:
	_vbox.add_child(row)
	_vbox.move_child(row, 0)
	while _vbox.get_child_count() > MAX_ENTRIES:
		var last = _vbox.get_child(_vbox.get_child_count() - 1)
		_vbox.remove_child(last)
		last.queue_free()
	_animate_entry(row)

# ──────────────────────────────────────────────────────────────────────────────
# Построение строк UI в стиле Acid Volt
# ──────────────────────────────────────────────────────────────────────────────

func _create_base_panel(is_local: bool, accent_col: Color) -> Dictionary:
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = SIZE_SHRINK_END

	var style := ChamferStyleBox.new()
	style.fill_color = LOCAL_BG_COLOR if is_local else DEFAULT_BG_COLOR
	style.border_color = UI.ACCENT_PRIMARY if is_local else Color(accent_col.r, accent_col.g, accent_col.b, 0.55)
	style.border_width = 1.6 if is_local else 1.2
	style.cut_size = 6.0
	style.corner_brackets = is_local
	style.content_margin_left   = 10.0
	style.content_margin_right  = 10.0
	style.content_margin_top    = 5.0
	style.content_margin_bottom = 5.0
	panel.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)

	# Вертикальная цветная риска-маркер слева
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(3.0, 16.0)
	bar.color = accent_col
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	hbox.add_child(bar)

	return {"panel": panel, "hbox": hbox}

func _make_badge(text: String, col: Color, bg_alpha: float = 0.18) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	var st := ChamferStyleBox.new()
	st.fill_color = Color(col.r, col.g, col.b, bg_alpha)
	st.border_color = Color(col.r, col.g, col.b, 0.75)
	st.border_width = 1.0
	st.cut_size = 3.5
	st.content_margin_left = 7.0
	st.content_margin_right = 7.0
	st.content_margin_top = 1.0
	st.content_margin_bottom = 1.0
	badge.add_theme_stylebox_override("panel", st)

	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = MOUSE_FILTER_IGNORE
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", BADGE_FONT_SIZE)
	lbl.add_theme_color_override("font_color", col)
	badge.add_child(lbl)
	return badge

func _make_label(text: String, col: Color, _bold: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = MOUSE_FILTER_IGNORE
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", FONT_SIZE)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	lbl.add_theme_constant_override("outline_size", 2)
	return lbl

func _get_duel_or_team_color(peer_id: int, team_str: String) -> Color:
	if GameRulesScript.is_duel():
		return UI.ACCENT_PRIMARY if peer_id == local_peer_id else UI.STATE_DANGER
	return TEAM_COLORS.get(team_str, UI.TEXT_PRIMARY)

func _build_row(killer_id: int, victim_id: int, reason: String,
		victim_name: String, victim_team: String,
		nm: Node, is_local: bool) -> PanelContainer:
	var is_duel: bool = GameRulesScript.is_duel()
	var has_killer: bool = (reason == REASON_KILL or reason == "ram") and killer_id > 0 and killer_id != victim_id
	var v_col: Color = _get_duel_or_team_color(victim_id, victim_team)

	if has_killer:
		var killer_name := _resolve_name(killer_id, nm)
		var killer_team := _resolve_team(killer_id, nm)
		var k_col: Color = _get_duel_or_team_color(killer_id, killer_team)
		var base = _create_base_panel(is_local, k_col)
		var panel: PanelContainer = base["panel"]
		var hbox: HBoxContainer = base["hbox"]
		panel.name = "KFRow_kill_%d_%d" % [killer_id, victim_id]

		var action_txt: String = tr("TAG") if is_duel else (tr("RAM") if reason == "ram" else tr("KO"))
		var action_col: Color = UI.STATE_DANGER if is_duel else Color(1.0, 0.78, 0.25)

		hbox.add_child(_make_label(killer_name, k_col, true))
		hbox.add_child(_make_badge(action_txt, action_col))
		hbox.add_child(_make_label(victim_name, v_col, false))
		return panel
	else:
		var base = _create_base_panel(is_local, DEATH_COLOR)
		var panel: PanelContainer = base["panel"]
		var hbox: HBoxContainer = base["hbox"]
		panel.name = "KFRow_death_%d" % victim_id

		var death_badge: String
		match reason:
			REASON_FALL:        death_badge = tr("FALL")
			REASON_WALL:        death_badge = tr("CRASH")
			REASON_KILL_VOLUME: death_badge = tr("OUT")
			_:                  death_badge = tr("WRECK")
		hbox.add_child(_make_label(victim_name, v_col, false))
		hbox.add_child(_make_badge(death_badge, DEATH_COLOR, 0.14))
		return panel

func _build_goal_row(scorer_name: String, scorer_team: String, conceding_team: String, is_local: bool) -> PanelContainer:
	var s_col: Color = TEAM_COLORS.get(scorer_team, UI.ACCENT_PRIMARY)
	var c_col: Color = TEAM_COLORS.get(conceding_team, UI.TEXT_PRIMARY)
	var base = _create_base_panel(is_local, UI.ACCENT_PRIMARY)
	var panel: PanelContainer = base["panel"]
	var hbox: HBoxContainer = base["hbox"]
	panel.name = "KFRow_goal_%s" % scorer_name

	var c_name: String = tr("ON BLUE") if conceding_team == "blue" else tr("ON ORANGE")
	hbox.add_child(_make_label(scorer_name, s_col, true))
	hbox.add_child(_make_badge(tr("GOAL"), UI.ACCENT_PRIMARY, 0.24))
	hbox.add_child(_make_label(c_name, c_col, true))
	return panel

func _build_steal_row(stealer_name: String, stealer_team: String, victim_name: String, victim_team: String, is_local: bool) -> PanelContainer:
	var s_col: Color = TEAM_COLORS.get(stealer_team, UI.ACCENT_PRIMARY)
	var v_col: Color = TEAM_COLORS.get(victim_team, UI.TEXT_PRIMARY)
	var base = _create_base_panel(is_local, s_col)
	var panel: PanelContainer = base["panel"]
	var hbox: HBoxContainer = base["hbox"]
	panel.name = "KFRow_steal_%s_%s" % [stealer_name, victim_name]

	var act_txt: String = tr("KNOCKOUT") if GameRulesScript.knockout_ball_enabled else tr("STEAL")
	var act_col: Color = Color(1.0, 0.84, 0.25) if GameRulesScript.knockout_ball_enabled else Color(0.35, 0.90, 1.0)
	hbox.add_child(_make_label(stealer_name, s_col, true))
	hbox.add_child(_make_badge(act_txt, act_col, 0.20))
	hbox.add_child(_make_label(victim_name, v_col, true))
	return panel

# ──────────────────────────────────────────────────────────────────────────────
# Анимация появления и fade-out
# ──────────────────────────────────────────────────────────────────────────────

func _animate_entry(row: PanelContainer) -> void:
	row.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(row, "modulate:a", 1.0, 0.14).set_ease(Tween.EASE_OUT)
	tween.tween_interval(ENTRY_LIFETIME_SEC)
	tween.tween_property(row, "modulate:a", 0.0, ENTRY_FADEOUT_SEC)
	tween.tween_callback(func(): if is_instance_valid(row): row.queue_free())

# ──────────────────────────────────────────────────────────────────────────────
# Вспомогательные
# ──────────────────────────────────────────────────────────────────────────────

func _get_network_manager() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root:
		return get_tree().root.get_node_or_null("NetworkManager")
	return null

func _get_settings_service() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root:
		return get_tree().root.get_node_or_null("SettingsService")
	return null

func _is_local_name(p_name: String) -> bool:
	if p_name == "You" or p_name == "Вы" or p_name == tr("You"):
		return true
	var nm = _get_network_manager()
	if nm and nm.players.has(local_peer_id):
		return nm.players[local_peer_id].player_name == p_name
	return false

func _resolve_name(peer_id: int, nm: Node) -> String:
	if nm and nm.players.has(peer_id):
		return nm.players[peer_id].player_name
	if peer_id == local_peer_id:
		return tr("You")
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		var pr = get_tree().current_scene.find_child("RemoteDrone_%d" % peer_id, true, false)
		if pr and "player_name" in pr and not str(pr.player_name).is_empty():
			return str(pr.player_name)
	if peer_id <= 0:
		return ""
	return tr("Player_%d") % peer_id

func _resolve_team(peer_id: int, nm: Node) -> String:
	if nm and nm.players.has(peer_id):
		return nm.players[peer_id].team
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		var pr = get_tree().current_scene.find_child("RemoteDrone_%d" % peer_id, true, false)
		if pr and "team" in pr and not str(pr.team).is_empty():
			return str(pr.team)
	return "blue"
