extends RefCounted

const GameRulesScript = preload("res://autoload/game_rules.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var d

var _chat_root: VBoxContainer = null
var _chat_box: VBoxContainer = null
var _chat_input_wrap: PanelContainer = null
var _chat_input: LineEdit = null
var _chat_lines: Array = []
var _chat_last_send_ms: int = 0

func _init(p_drone) -> void:
	d = p_drone

func is_chat_open() -> bool:
	return _chat_input_wrap != null and _chat_input_wrap.visible

func _setup_chat_ui() -> void:
	var hud = d.get_node_or_null("HUD")
	if not hud or _chat_root:
		return
	_chat_root = VBoxContainer.new()
	_chat_root.name = "ChatRoot"
	_chat_root.anchor_left = 0.0
	_chat_root.anchor_right = 0.0
	_chat_root.anchor_top = 1.0
	_chat_root.anchor_bottom = 1.0
	_chat_root.offset_left = 16.0
	_chat_root.offset_right = 420.0
	_chat_root.offset_top = -390.0
	_chat_root.offset_bottom = -136.0
	_chat_root.alignment = BoxContainer.ALIGNMENT_END
	_chat_root.add_theme_constant_override("separation", 6)
	_chat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_chat_root)

	_chat_box = VBoxContainer.new()
	_chat_box.alignment = BoxContainer.ALIGNMENT_END
	_chat_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_box.add_theme_constant_override("separation", 4)
	_chat_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_root.add_child(_chat_box)

	_chat_input_wrap = PanelContainer.new()
	_chat_input_wrap.visible = false
	_chat_input_wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	var in_sb := ChamferStyleBox.new()
	in_sb.fill_color = Color(0.05, 0.06, 0.08, 0.92)
	in_sb.border_color = UI.ACCENT_PRIMARY
	in_sb.border_width = 1.5
	in_sb.cut_size = 6.0
	in_sb.corner_brackets = true
	in_sb.content_margin_left = 10.0
	in_sb.content_margin_right = 10.0
	in_sb.content_margin_top = 5.0
	in_sb.content_margin_bottom = 5.0
	_chat_input_wrap.add_theme_stylebox_override("panel", in_sb)
	_chat_root.add_child(_chat_input_wrap)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = I18nScript.t("Message... (Enter — send, Esc — close)")
	_chat_input.max_length = 120
	_chat_input.flat = true
	_chat_input.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_chat_input.add_theme_color_override("font_placeholder_color", UI.TEXT_SECONDARY)
	_chat_input.add_theme_color_override("caret_color", UI.ACCENT_PRIMARY)
	_chat_input.text_submitted.connect(_on_chat_submitted)
	_chat_input.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			_close_chat()
			_chat_input.accept_event()
	)
	_chat_input_wrap.add_child(_chat_input)

	var nm_c = d.get_node_or_null("/root/NetworkManager")
	if nm_c and not nm_c.chat_message.is_connected(_on_chat_received):
		nm_c.chat_message.connect(_on_chat_received)
	var ss_c = d.get_settings()
	if ss_c and ss_c.has_signal("chat_settings_changed"):
		if not ss_c.chat_settings_changed.is_connected(_apply_chat_settings):
			ss_c.chat_settings_changed.connect(_apply_chat_settings)
	if ss_c and ss_c.has_signal("hud_visual_settings_changed"):
		if not ss_c.hud_visual_settings_changed.is_connected(_apply_chat_settings):
			ss_c.hud_visual_settings_changed.connect(_apply_chat_settings)
	var vp_c: Viewport = d.get_viewport()
	if vp_c and not vp_c.size_changed.is_connected(_apply_chat_settings):
		vp_c.size_changed.connect(_apply_chat_settings)
		if not d.tree_exiting.is_connected(_on_drone_exiting_cleanup):
			d.tree_exiting.connect(_on_drone_exiting_cleanup)
	_apply_chat_settings()

func _on_drone_exiting_cleanup() -> void:
	if not is_instance_valid(d):
		return
	var vp_c: Viewport = d.get_viewport()
	if vp_c and vp_c.size_changed.is_connected(_apply_chat_settings):
		vp_c.size_changed.disconnect(_apply_chat_settings)
	var ss_c = d.get_settings()
	if ss_c:
		if ss_c.has_signal("chat_settings_changed") and ss_c.chat_settings_changed.is_connected(_apply_chat_settings):
			ss_c.chat_settings_changed.disconnect(_apply_chat_settings)
		if ss_c.has_signal("hud_visual_settings_changed") and ss_c.hud_visual_settings_changed.is_connected(_apply_chat_settings):
			ss_c.hud_visual_settings_changed.disconnect(_apply_chat_settings)

func _chat_enabled() -> bool:
	var ss_c = d.get_settings()
	return ss_c.chat_enabled if (ss_c and "chat_enabled" in ss_c) else true

func _get_chat_cfg(ss_c: Node) -> Dictionary:
	if ss_c and ss_c.has_method("get_hud_widget_cfg"):
		return ss_c.get_hud_widget_cfg("chat")
	var sc: float = clampf(float(ss_c.chat_scale), 0.5, 2.0) if (ss_c and "chat_scale" in ss_c) else 1.0
	return {"scale": sc, "alpha": 1.0, "offset": Vector2.ZERO}

func _apply_chat_settings() -> void:
	if not is_instance_valid(d) or not _chat_root or not is_instance_valid(_chat_root):
		return
	var ss_c = d.get_settings()
	var cfg: Dictionary = _get_chat_cfg(ss_c)
	var sc: float = clampf(float(cfg.get("scale", 1.0)), 0.5, 2.0)
	var al: float = clampf(float(cfg.get("alpha", 1.0)), 0.1, 1.0)
	var vp_c: Viewport = d.get_viewport()
	var vp_size: Vector2 = vp_c.get_visible_rect().size if vp_c else Vector2(1920.0, 1080.0)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1920.0, 1080.0)
	var off: Vector2 = Vector2.ZERO
	if ss_c and ss_c.has_method("virtual_offset_to_viewport") and ss_c.has_method("clamp_control_offset_to_viewport"):
		var raw_off: Vector2 = ss_c.virtual_offset_to_viewport(cfg.get("offset", Vector2.ZERO), vp_size)
		var base_size := Vector2(404.0 * sc, 254.0 * sc)
		var base_pos := Vector2(16.0, vp_size.y - 136.0 - 254.0 * sc)
		off = ss_c.clamp_control_offset_to_viewport(base_pos, base_size, Vector2.ZERO, 1.0, raw_off, vp_size)
	_chat_root.visible = _chat_enabled() and (not bool(d.get("simple_flight_hud")) or bool(d.get("allow_chat_in_simple_hud")))
	_chat_root.modulate.a = al
	_chat_root.offset_left = 16.0 + off.x
	_chat_root.offset_right = 16.0 + 404.0 * sc + off.x
	_chat_root.offset_bottom = -136.0 + off.y
	_chat_root.offset_top = -136.0 - 254.0 * sc + off.y
	for it in _chat_lines:
		if is_instance_valid(it.get("sender_lbl")):
			it["sender_lbl"].add_theme_font_size_override("font_size", int(13.0 * sc))
		if is_instance_valid(it.get("msg_lbl")):
			it["msg_lbl"].add_theme_font_size_override("font_size", int(13.0 * sc))
			it["msg_lbl"].custom_minimum_size = Vector2(260.0 * sc, 0.0)
	if _chat_input:
		_chat_input.add_theme_font_size_override("font_size", int(13.0 * sc))
	if not _chat_root.visible:
		_close_chat()

func _on_chat_received(sender: String, text: String) -> void:
	if not _chat_box:
		return
	var ss_c = d.get_settings()
	var cfg: Dictionary = _get_chat_cfg(ss_c)
	var sc: float = clampf(float(cfg.get("scale", 1.0)), 0.5, 2.0)

	var is_sys: bool = sender == "Система" or sender == "System"
	var sender_col := UI.TEXT_SECONDARY if is_sys else UI.ACCENT_PRIMARY
	var nm_c = d.get_node_or_null("/root/NetworkManager")
	if _chat_enabled() and nm_c and nm_c.is_network_active and sender != str(nm_c.my_player_name):
		var play_sound: bool = true
		if ss_c and "match_chat_sound_enabled" in ss_c:
			play_sound = bool(ss_c.match_chat_sound_enabled)
		if play_sound:
			var sfx = d.get_node_or_null("/root/SfxService")
			if sfx and sfx.has_method("play_sfx_2d"):
				sfx.play_sfx_2d("match_chat_ping")
	if nm_c and nm_c.is_network_active and not is_sys:
		for pid in nm_c.players:
			if nm_c.players[pid].player_name == sender:
				var tm: String = str(nm_c.players[pid].team)
				if tm == "blue":
					sender_col = Color("#4DC3FF")
				elif tm == "orange":
					sender_col = Color("#FF9E3D")
				break

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	var sb := ChamferStyleBox.new()
	sb.fill_color = Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, 0.84)
	sb.border_color = Color(sender_col.r, sender_col.g, sender_col.b, 0.50)
	sb.border_width = 1.0
	sb.cut_size = 5.0
	sb.content_margin_left = int(9.0 * sc)
	sb.content_margin_right = int(10.0 * sc)
	sb.content_margin_top = int(4.0 * sc)
	sb.content_margin_bottom = int(4.0 * sc)
	panel.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", int(6.0 * sc))
	panel.add_child(hb)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(2.5, 14.0 * sc)
	bar.color = sender_col
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(bar)

	var sender_lbl := Label.new()
	sender_lbl.text = (I18nScript.t("System") if is_sys else sender) + ":"
	sender_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sender_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	sender_lbl.add_theme_font_size_override("font_size", int(13.0 * sc))
	sender_lbl.add_theme_color_override("font_color", sender_col)
	hb.add_child(sender_lbl)

	var msg_lbl := Label.new()
	msg_lbl.text = text
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.custom_minimum_size = Vector2(260.0 * sc, 0.0)
	msg_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	msg_lbl.add_theme_font_size_override("font_size", int(13.0 * sc))
	msg_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	hb.add_child(msg_lbl)

	_chat_box.add_child(panel)

	_chat_lines.append({
		"panel": panel,
		"sender_lbl": sender_lbl,
		"msg_lbl": msg_lbl,
		"t": Time.get_ticks_msec(),
	})
	while _chat_lines.size() > 10:
		var old = _chat_lines.pop_front()
		if is_instance_valid(old.get("panel")):
			old["panel"].queue_free()

func _update_chat_fade() -> void:
	var now: int = Time.get_ticks_msec()
	var open: bool = is_chat_open()
	for it in _chat_lines:
		var target_ctrl = it.get("panel")
		if not is_instance_valid(target_ctrl):
			continue
		var age: float = (now - int(it["t"])) / 1000.0
		target_ctrl.modulate.a = 1.0 if open else clampf(1.0 - (age - 5.5) / 0.8, 0.0, 1.0)

func _open_chat() -> void:
	if not _chat_root or not _chat_enabled() or is_chat_open() or (d.is_dead and not GameRulesScript.is_freeze_tag()):
		return
	_chat_input_wrap.visible = true
	_chat_input.text = ""
	if d.has_method("_apply_mouse_capture"):
		d._apply_mouse_capture()
	_chat_input.grab_focus()

func _close_chat() -> void:
	if _chat_input:
		_chat_input.text = ""
		_chat_input.release_focus()
	if _chat_input_wrap:
		_chat_input_wrap.visible = false
	if is_instance_valid(d) and d.has_method("_apply_mouse_capture"):
		d._apply_mouse_capture()

func _on_chat_submitted(text: String) -> void:
	var clean = text.strip_edges()
	_close_chat()
	if clean.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	if now - _chat_last_send_ms < 700:
		d.show_toast_message(I18nScript.t("Slow down"), Color(1.0, 0.6, 0.3))
		return
	_chat_last_send_ms = now
	var nm_c = d.get_node_or_null("/root/NetworkManager")
	if nm_c and nm_c.is_network_active:
		nm_c.send_chat_message(clean)
	else:
		var ss_c = d.get_settings()
		var p_name: String = ss_c.player_name if (ss_c and "player_name" in ss_c and not str(ss_c.player_name).is_empty()) else I18nScript.t("Pilot")
		_on_chat_received(p_name, clean)
