extends "res://scripts/maps/editor/editor_tpl.gd"

const _OPT_IO := preload("res://scripts/maps/custom_map_io.gd")
var _opt_load_t := 0.0
var _opt_load_layer: CanvasLayer
var _opt_load_bar: ProgressBar
var _opt_load_lbl: Label
var _opt_load_sb: ChamferStyleBox

func _opt_load_build(parent: Control = null) -> void:
	if parent == null:
		return
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(false, false, 12.0, 8.0, 6.0, 0.92))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	_opt_load_lbl = Label.new()
	_opt_load_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_opt_load_lbl.add_theme_font_size_override("font_size", 13)
	_opt_load_lbl.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	vb.add_child(_opt_load_lbl)
	_opt_load_bar = ProgressBar.new()
	_opt_load_bar.show_percentage = false
	_opt_load_bar.max_value = _OPT_IO.OPT2_ADD_BLOCK_PCT
	_OPT_IO.opt2_last = {}
	_OPT_IO.opt2_dirty = true
	_opt_load_bar.custom_minimum_size = Vector2(0.0, 10.0)
	_opt_load_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bb := ChamferStyleBox.new()
	bb.fill_color = UITokens.BG_MAIN
	bb.border_color = UITokens.BORDER_DEFAULT
	bb.border_width = 1.0
	bb.cut_size = UITokens.CUT_XS
	_opt_load_sb = ChamferStyleBox.new()
	_opt_load_sb.fill_color = UITokens.STATE_SUCCESS
	_opt_load_sb.border_width = 0.0
	_opt_load_sb.cut_size = UITokens.CUT_XS
	_opt_load_bar.add_theme_stylebox_override("background", bb)
	_opt_load_bar.add_theme_stylebox_override("fill", _opt_load_sb)
	vb.add_child(_opt_load_bar)
	parent.add_child(pc)

func _opt_load_tick(delta: float) -> void:
	Opt2Prof.b("cost.ui")
	_opt2_tick_body(delta)
	Opt2Prof.e("cost.ui")

func _opt2_tick_body(delta: float) -> void:
	if not _data.has("objects") or _opt_load_bar == null:
		return
	_opt_load_t += delta
	var n: int = (_data["objects"] as Array).size()
	var iv := 1.0 if n <= 20000 else (3.0 if n <= 100000 else 8.0)
	var last: Dictionary = _OPT_IO.opt2_last
	var stale: bool = _OPT_IO.opt2_dirty or int(last.get("src", -1)) != n or _opt_load_t >= iv * 10.0
	if last.is_empty() or (stale and _opt_load_t >= iv and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		_opt_load_t = 0.0
		last = _OPT_IO.opt2_refresh(_data)
	var ver: int = _OPT_IO.opt2_ver
	if int(_opt_load_bar.get_meta("opt2_v", -1)) == ver:
		return
	_opt_load_bar.set_meta("opt2_v", ver)
	var p: float = float(last.get("pct", 0.0))
	var lv: int = int(last.get("level", 0))
	_opt_load_bar.value = p
	_opt_load_sb.fill_color = UITokens.STATE_SUCCESS if lv == 0 else (UITokens.STATE_WARNING if lv == 1 else UITokens.STATE_DANGER)
	var top_s := str(last.get("top", ""))
	if top_s == "":
		top_s = I18nScript.t("top contributor: —")
	_opt_load_lbl.text = I18nScript.t("Map load: %d%%\n%s\nobj %d · draw %d · tris %dk · shapes %d · lights %d") % [int(p), top_s, int(last.get("objs", 0)), int(last.get("draw", 0)), int(float(last.get("tris", 0)) / 1000.0), int(last.get("shapes", 0)), int(last.get("lights", 0))]

func _opt_load_publish_warn() -> void:
	var c: Dictionary = _OPT_IO.opt2_cost(_data["objects"], _data.get("parts", {}))
	var p: float = float(c["pct"])
	if p >= 100.0:
		_say(I18nScript.t("Map load %d%% — above budget, low-end devices will lag heavily. %s") % [int(p), str(c["top"])], 7.0)
	elif p >= _OPT_IO.OPT2_WARN_PCT:
		_say(I18nScript.t("Map load %d%%: low-end devices may lag") % int(p), 5.0)

func _rot_axis_toggle() -> void:
	_rot_axis = not _rot_axis
	if _rot_axis:
		_sel_rot = Vector3(snappedf(_sel_rot.x, 90.0), snappedf(_sel_rot.y, 90.0), snappedf(_sel_rot.z, 90.0))
		_sync_sliders()
		_ghost_pose()
		if not _selected.is_empty():
			_push_undo(I18nScript.t("Axis snap alignment"))
			var ref := (_selected[0] as Node3D).basis.orthonormalized()
			var re := ref.get_euler()
			var tgt := Basis.from_euler(Vector3(snappedf(rad_to_deg(re.x), 90.0), snappedf(rad_to_deg(re.y), 90.0), snappedf(rad_to_deg(re.z), 90.0)) * (PI / 180.0))
			var dq := tgt * ref.inverse()
			var cc := _sel_center()
			for n in _selected:
				var n3 := n as Node3D
				var i: int = _node_idx.get(n3, -1)
				if i < 0:
					continue
				n3.position = cc + dq * (n3.position - cc)
				n3.basis = dq * n3.basis
				var r := n3.rotation_degrees
				var od: Dictionary = _data["objects"][i]
				od["pos"] = [n3.position.x, n3.position.y, n3.position.z]
				od["rot"] = [r.x, r.y, r.z]
			_mark_dirty()
	_say(I18nScript.t("Axis rotation (90°): ") + (I18nScript.t("on") if _rot_axis else I18nScript.t("off")), 1.5)

func _pipette_start() -> void:
	_pip_img = get_viewport().get_texture().get_image()
	_pipette = true
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	_say(I18nScript.t("Eyedropper: LMB — pick color, RMB — cancel"), 2.0)

func _color_set(c: Color) -> void:
	_sel_color = c
	_picker.color = c
	if _hex_edit:
		_hex_edit.text = c.to_html(false)
	_rebuild_ghost()

func _glass_set(on: bool, apply_sel: bool = false) -> void:
	if on:
		var c := _sel_color
		if c.a >= 0.999:
			if _selected.is_empty() and c.is_equal_approx(Color(0.72, 0.72, 0.74, 1.0)):
				c = Color(GLASS_TINT.r, GLASS_TINT.g, GLASS_TINT.b, IO.GLASS_DEFAULT_ALPHA)
			else:
				c = Color(c.r, c.g, c.b, IO.GLASS_DEFAULT_ALPHA)
		c.a = clampf(c.a, GLASS_A_MIN, GLASS_A_MAX)
		_sel_glass = true
		_color_set(c)
		if apply_sel and not _selected.is_empty():
			_glass_apply_selected(true, c.a, true)
	else:
		var was_glass := _sel_glass
		_sel_glass = false
		if was_glass or _sel_color.a < 0.999:
			_color_set(Color(_sel_color.r, _sel_color.g, _sel_color.b, 1.0))
		if apply_sel and not _selected.is_empty():
			_glass_apply_selected(false, 1.0, true)
	_glass_sync()

func _glass_sync() -> void:
	_glass_ui_syncing = true
	if _glass_chk != null:
		_glass_chk.button_pressed = _sel_glass
	if _glass_row != null:
		_glass_row.visible = _sel_glass
	var pct := clampf(roundf((1.0 - _sel_color.a) * 100.0), 5.0, 95.0) if _sel_glass else 65.0
	if _glass_sl != null and _sel_glass:
		_glass_sl.set_value_no_signal(pct)
	if _glass_val_lbl != null and _sel_glass:
		_glass_val_lbl.text = I18nScript.t("Opacity: %d%%") % int(round(pct))
	for pb_raw in _glass_preset_btns:
		var pb := pb_raw as Button
		if is_instance_valid(pb):
			var p_val := float(pb.get_meta("glass_pct", 50))
			pb.theme_type_variation = &"ButtonPrimary" if (_sel_glass and absf(pct - p_val) <= 2.0) else &"ButtonSecondary"
	_glass_ui_syncing = false

func _color_mode_apply() -> void:
	_picker.sliders_visible = _color_adv
	_picker.color_modes_visible = _color_adv
	_picker.presets_visible = _color_adv
	_picker.sampler_visible = false
	_picker.hex_visible = false
	_mode_btn.text = I18nScript.t("Simple mode") if _color_adv else I18nScript.t("Advanced mode")

func _refresh_snap() -> void:
	if _snap_lbl:
		_snap_lbl.text = I18nScript.t("Snap [%s]: %s") % [_kn("snap"), I18nScript.t("ON") if _snap else I18nScript.t("OFF")]

func _props_open(i: int) -> void:
	if i == 0:
		_inv_tabs.current_tab = 0
		_set_ui(UI.INV)
	elif i == 1:
		_set_ui(UI.SIZE)
	else:
		_inv_tabs.current_tab = 1
		_set_ui(UI.INV)

func _history_goto(t: int) -> void:
	_opt2_hist_mute = true
	while _undo.size() > t:
		_undo_step()
	while _undo.size() < t and not _redo.is_empty():
		_redo_step()
	_opt2_hist_mute = false
	_refresh_history()

func _refresh_history() -> void:
	if _hist_box == null or _opt2_hist_mute:
		return
	for ch in _hist_box.get_children():
		ch.queue_free()
	var n := _undo.size()
	var r := _redo.size()
	if is_instance_valid(_hist_summary_lbl):
		_hist_summary_lbl.text = I18nScript.t("Step %d of %d") % [n, n + r]
	for t in range(n + r + 1):
		var nm := I18nScript.t("Initial state")
		if t >= 1 and t <= n:
			nm = str(_undo_names[t - 1])
		elif t > n:
			nm = str(_redo_names[r - (t - n)])
		var b := Button.new()
		b.theme_type_variation = &"ButtonPrimary" if t == n else &"ButtonSecondary"
		b.text = "#%02d  %s%s" % [t, nm, I18nScript.t("  (current)") if t == n else ""]
		if t == n:
			UIIcons.set_button_icon(b, "dot_green", 12)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = false
		if t > n:
			b.modulate = Color(1.0, 1.0, 1.0, 0.55)
		var target := t
		var cur_n := n
		b.pressed.connect(func():
			if target != cur_n:
				_history_goto(target)
		)
		_hist_box.add_child(b)

func _hint_chip(k: String, d: String, acc: Color, header: bool) -> Control:
	var chip := PanelContainer.new()
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ed_apply_theme(chip)
	var sb := _ed_panel_sb(false, false, 8.0, 4.0, 6.0, 0.94 if header else 0.88)
	sb.fill_color = Color(UITokens.BG_PANEL_ALT.r, UITokens.BG_PANEL_ALT.g, UITokens.BG_PANEL_ALT.b, 0.95) if header else Color(UITokens.BG_PANEL.r, UITokens.BG_PANEL.g, UITokens.BG_PANEL.b, 0.88)
	sb.border_color = acc if header else UITokens.BORDER_DEFAULT
	sb.border_width = 2.0 if header else 1.0
	chip.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(hb)
	if k != "":
		var kl := Label.new()
		kl.text = k
		kl.add_theme_font_size_override("font_size", 12)
		kl.add_theme_color_override("font_color", acc)
		hb.add_child(kl)
	var dl := Label.new()
	dl.text = d
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dl.custom_minimum_size = Vector2(100.0, 0.0)
	dl.add_theme_font_size_override("font_size", 13 if header else 12)
	dl.add_theme_color_override("font_color", acc if header else UITokens.TEXT_PRIMARY)
	hb.add_child(dl)
	return chip

func _refresh_hint() -> void:
	if _hint_list == null:
		return
	for ch in _hint_list.get_children():
		_hint_list.remove_child(ch)
		ch.queue_free()
	_hint_sc.visible = not _hints_folded
	if _hints_folded:
		return
	if not _hints_on:
		_hint_list.add_child(_hint_chip("", I18nScript.t("Enable hints: Esc → Settings"), UITokens.TEXT_SECONDARY, true))
		return
	var acc := UITokens.ACCENT_PRIMARY
	var title := I18nScript.t("BUILD")
	var rows: Array = [[I18nScript.t("LMB"), I18nScript.t("Place")], [I18nScript.t("Wheel"), I18nScript.t("Size")], [I18nScript.t("Alt+Wheel"), I18nScript.t("Height only")], [_kn("rotate"), I18nScript.t("Rotate: tap +15°, hold — mouse")], [_kn("snap"), I18nScript.t("Grid snap on/off")], [_kn("rot_axis"), I18nScript.t("90° axis rotation")], [_kn("reset_params"), I18nScript.t("Reset size & rotation")], ["1–9", I18nScript.t("Hotbar slot")], ["Ctrl+V", I18nScript.t("Paste")], [_kn("deselect"), I18nScript.t("Exit placement")]]
	var mv_keys := _kn("mv_fwd") + " " + _kn("mv_back") + " " + _kn("mv_left") + " " + _kn("mv_right") + " " + _kn("mv_up") + " " + _kn("mv_down")
	if _cut_mode:
		acc = UITokens.STATE_DANGER
		title = I18nScript.t("SHAPED CUTOUT")
		rows = [["V / B", I18nScript.t("Move / rotate gizmo")], ["Ctrl+T", I18nScript.t("Scale silhouette")], [mv_keys, I18nScript.t("Move silhouette")], ["Enter", I18nScript.t("Apply cutout")], ["Esc / Q", I18nScript.t("Cancel")]]
	elif _lt_open and _tool == TOOL.SELECT:
		title = I18nScript.t("LIGHT")
		rows = [[I18nScript.t("Ctrl+LMB"), I18nScript.t("Select shape")], ["Ctrl+J", I18nScript.t("Toggle emissive")], [I18nScript.t("Left panel"), I18nScript.t("Intensity, radius, glow, direction, focus")], [I18nScript.t("Blue arrow"), I18nScript.t("Drag end sphere — light direction")], [_kn("inv"), I18nScript.t("Inventory: \"Light\" shape — invisible lamp")], [_kn("deselect"), I18nScript.t("Clear selection")]]
	elif _sel_type == "text" and _tool == TOOL.BUILD:
		title = I18nScript.t("TEXT")
		rows = [[I18nScript.t("LMB"), I18nScript.t("Place text")], [I18nScript.t("Left panel"), I18nScript.t("Text, size, depth, font")], [_kn("deselect"), I18nScript.t("Exit")]]
	elif _tool == TOOL.PLASTIC:
		title = I18nScript.t("SCULPT")
		rows = [[I18nScript.t("Hold LMB"), I18nScript.t("Apply brush mode")], [I18nScript.t("Hold RMB"), I18nScript.t("Invert (push/pull)")], [I18nScript.t("Hold Ctrl+RMB"), I18nScript.t("Camera")], [I18nScript.t("Wheel"), I18nScript.t("Brush size")], [I18nScript.t("Left panel"), I18nScript.t("Mode, shape, falloff, strength 1-100")], ["I", I18nScript.t("Disable sculpt")], [_kn("deselect"), I18nScript.t("Exit")]]
	elif _tool == TOOL.BRUSH:
		title = I18nScript.t("BRUSH")
		rows = [[I18nScript.t("LMB"), I18nScript.t("Paint (on selection — paints all selected)")], [_kn("paint_sel"), I18nScript.t("Paint selection")], [_kn("color"), I18nScript.t("Disable brush")], [_kn("deselect"), I18nScript.t("Exit brush")]]
	elif _tool == TOOL.SELECT or _tool == TOOL.MOVE:
		title = I18nScript.t("SELECT · ") + (I18nScript.t("rotate") if _giz_mode == 2 else I18nScript.t("move"))
		rows = [[I18nScript.t("Ctrl+LMB"), I18nScript.t("Select / deselect")], [I18nScript.t("Hold Ctrl+LMB"), I18nScript.t("Quick select")], [I18nScript.t("Ctrl+Alt+LMB"), I18nScript.t("Single object ignoring group")], [_kn("giz_move"), I18nScript.t("Move")], [_kn("giz_rot"), I18nScript.t("Rotate", &"ed_rot_mode")], [_kn("rotate") + I18nScript.t(" hold"), I18nScript.t("Rotate with mouse (in rotate mode)")], [_kn("giz_axes"), I18nScript.t("Axes: object / world")], [_kn("rot_axis"), I18nScript.t("90° axis rotation")], [_kn("box_sel"), I18nScript.t("Box select (Enter — done, ") + _kn("delete_sel") + I18nScript.t(" — delete, ") + _kn("deselect") + I18nScript.t(" — cancel)")], [I18nScript.t("Enter / MMB / ") + _kn("deselect"), I18nScript.t("Clear selection")], [_kn("delete_sel"), I18nScript.t("Delete selection")], [_kn("paint_sel"), I18nScript.t("Paint selection")], [mv_keys, I18nScript.t("Nudge selection")], ["Ctrl+C / Ctrl+V", I18nScript.t("Copy / paste")], ["Ctrl+G / Ctrl+Shift+G", I18nScript.t("Group / ungroup")], ["Ctrl+B / Ctrl+Shift+B", I18nScript.t("Bake / unbake")], ["Ctrl+M", I18nScript.t("Create template from selection")], ["Ctrl+T", I18nScript.t("Transform")], [_kn("templates"), I18nScript.t("Templates")], ["L", I18nScript.t("Layers")]]
	elif _tool == TOOL.SCALE:
		title = I18nScript.t("TRANSFORM")
		rows = [[I18nScript.t("Ctrl+LMB"), I18nScript.t("Select / deselect")], [I18nScript.t("Drag face"), I18nScript.t("Single axis")], [I18nScript.t("Drag edge"), I18nScript.t("Two axes")], [I18nScript.t("Drag corner"), I18nScript.t("Uniform scale")], ["U", I18nScript.t("Deform (single selected object)")], ["Enter", I18nScript.t("Clear selection")], ["Ctrl+T", I18nScript.t("Exit transform")]]
		if _df_on:
			title = I18nScript.t("DEFORM")
			rows = [[I18nScript.t("LMB drag handle"), I18nScript.t("Corner: move vertex")], [I18nScript.t("LMB drag orange handle"), I18nScript.t("Face / edge: move")], [I18nScript.t("Wheel while dragging"), I18nScript.t("Narrow / widen face")], [_kn("snap"), I18nScript.t("Grid snap on/off")], ["U", I18nScript.t("Exit deform mode")]]
	elif _tool == TOOL.DELETE:
		acc = UITokens.STATE_DANGER
		if _hole_mode:
			title = I18nScript.t("DELETE · HOLES")
			rows = [
				[I18nScript.t("LMB"), I18nScript.t("Punch through-hole")],
				[I18nScript.t("Wheel"), I18nScript.t("Hole size")],
				[I18nScript.t("Left panel"), I18nScript.t("Shape and rotation 0°–360°")],
				["H", I18nScript.t("Disable hole mode")],
				[_kn("inv"), I18nScript.t("Inventory: shape/template — cut silhouette")]
			]
		else:
			title = I18nScript.t("DELETE", &"ed_tool")
			rows = [
				[I18nScript.t("LMB"), I18nScript.t("Delete object under crosshair")],
				[I18nScript.t("Hold LMB"), I18nScript.t("Erase by dragging across objects")],
				[I18nScript.t("Ctrl+LMB"), I18nScript.t("Delete entire group")],
				["H", I18nScript.t("Through-hole mode")],
				[_kn("inv"), I18nScript.t("Inventory: shape/template — cut silhouette")]
			]
	elif _tool == TOOL.SPRINT:
		title = I18nScript.t("SPRINT (TIME TRIAL)")
		rows = [
			[I18nScript.t("Left panel"), I18nScript.t("Point A (start) and Point B (finish)")],
			[I18nScript.t("Right panel"), I18nScript.t("Run list, best time, attempts")],
			[I18nScript.t("F5 / 'Start' button"), I18nScript.t("Start drone run")],
			[I18nScript.t("[R] in flight"), I18nScript.t("Restart (drone hovers until throttle)")],
			[I18nScript.t("Transform (F6)"), I18nScript.t("Scale finish sphere (B)")],
			["Esc", I18nScript.t("Exit flight / return to editor")]
		]
	elif _tool == TOOL.RULER:
		title = I18nScript.t("RULER")
		rows = [
			[I18nScript.t("LMB (click 1 → click 2)"), I18nScript.t("Measure distance from A to B")],
			[I18nScript.t("Ctrl + LMB / box H"), I18nScript.t("Select multiple objects (combined size)")],
			[I18nScript.t("Shift + LMB on object"), I18nScript.t("Quick dimensions of one object")],
			[_kn("snap"), I18nScript.t("Grid snap (0.5 m) on/off")],
			[I18nScript.t("RMB (tap) / Esc / ") + _kn("deselect"), I18nScript.t("Reset current measurement")],
			[_kn("tool_ruler"), I18nScript.t("Toggle ruler")]
		]
	rows.append_array([[I18nScript.t("Hold RMB + ") + _kn("fwd") + _kn("left") + _kn("back") + _kn("right"), I18nScript.t("Camera")], [_kn("up") + " / " + _kn("down"), I18nScript.t("Up / down (with RMB)")], [_kn("speed"), I18nScript.t("Speed 1/2")], [_kn("drone_ref") + I18nScript.t(" hold"), I18nScript.t("Drone silhouette at crosshair (scale ref)")], [_kn("fly"), I18nScript.t("Fly drone (Esc — return)")], ["Ctrl+" + _kn("undo") + " / Ctrl+" + _kn("redo"), I18nScript.t("Undo / redo (Ctrl+Y — redo)")], [_kn("tool_build") + " " + _kn("tool_brush") + " " + _kn("tool_select") + " " + _kn("tool_scale") + " " + _kn("tool_delete") + " " + _kn("tool_ruler"), I18nScript.t("Build / Brush / Select / Transform / Delete / Ruler")], [_kn("inv"), I18nScript.t("Inventory")], [_kn("color"), I18nScript.t("Brush")], [I18nScript.t("MMB / ") + _kn("deselect"), I18nScript.t("Clear selection")], ["Esc", I18nScript.t("Menu: settings, keys, history")]])
	_hint_list.add_child(_hint_chip("", title, acc, true))
	for r in rows:
		_hint_list.add_child(_hint_chip(str(r[0]), str(r[1]), acc, false))

func _say(text: String, secs: float = 3.0) -> void:
	if _toast_lbl != null:
		_toast_lbl.text = text
	elif _toast is Label:
		(_toast as Label).text = text
	if _toast != null:
		_toast.visible = true
	_toast_t = secs

func _push_recent(c: Color) -> void:
	for i in range(_recent.size() - 1, -1, -1):
		if (_recent[i] as Color).is_equal_approx(c):
			_recent.remove_at(i)
	_recent.push_front(c)
	while _recent.size() > 16:
		_recent.pop_back()
	IO.pref_set("editor", "recent", _recent)
	if _recent_box:
		_refresh_recent()

func _refresh_recent() -> void:
	for ch in _recent_box.get_children():
		ch.queue_free()
	for i in range(16):
		var b := Button.new()
		b.custom_minimum_size = Vector2(24.0, 24.0)
		b.focus_mode = Control.FOCUS_NONE
		if i < _recent.size():
			var c: Color = _recent[i]
			for st in ["normal", "hover", "pressed"]:
				var sb := ChamferStyleBox.new()
				sb.fill_color = c
				sb.border_color = UITokens.ACCENT_PRIMARY if st == "hover" else UITokens.BORDER_DEFAULT
				sb.border_width = 1.0
				sb.cut_size = UITokens.CUT_XS
				b.add_theme_stylebox_override(st, sb)
			b.pressed.connect(func(): _color_set(c))
		else:
			b.disabled = true
			var esb := ChamferStyleBox.new()
			esb.fill_color = UITokens.BG_PANEL_ALT
			esb.border_color = Color(UITokens.BORDER_DEFAULT.r, UITokens.BORDER_DEFAULT.g, UITokens.BORDER_DEFAULT.b, 0.45)
			esb.border_width = 1.0
			esb.cut_size = UITokens.CUT_XS
			b.add_theme_stylebox_override("disabled", esb)
		_recent_box.add_child(b)

func _reset_keys() -> void:
	_rebind_a = ""
	_keys = KEY_DEFAULT.duplicate()
	for a in KEY_ORDER:
		IO.pref_set("keys", a, _keys[a])
	_refresh_keys()

func _rebind(a: String, k: int) -> void:
	for o in KEY_ORDER:
		if o != a and int(_keys[o]) == k:
			_keys[o] = _keys[a]
			IO.pref_set("keys", o, _keys[o])
	_keys[a] = k
	IO.pref_set("keys", a, k)

func _refresh_keys() -> void:
	for a in KEY_ORDER:
		(_key_btns[a] as Button).text = _kn(a)
	if _help_lbl:
		_help_lbl.text = _help_text()
	_refresh_help_cards()
	_refresh_snap()

func _refresh_help_cards() -> void:
	if _help_cards_box == null or not is_instance_valid(_help_cards_box):
		return
	for ch in _help_cards_box.get_children():
		_help_cards_box.remove_child(ch)
		ch.queue_free()
	var groups := [
		[I18nScript.t("CAMERA & NAVIGATION"), [
			[I18nScript.t("RMB + Mouse"), I18nScript.t("Orbit camera")],
			["%s / %s / %s / %s" % [_kn("fwd"), _kn("back"), _kn("left"), _kn("right")], I18nScript.t("Move forward / back / left / right")],
			["%s / %s" % [_kn("up"), _kn("down")], I18nScript.t("Up / down")],
			[_kn("speed"), I18nScript.t("Toggle Speed 1 / Speed 2")],
			[I18nScript.t("Hold %s") % _kn("drone_ref"), I18nScript.t("Drone silhouette at crosshair")],
		]],
		[I18nScript.t("BUILDING & BRUSH"), [
			["%s / %s" % [_kn("inv"), _kn("templates")], I18nScript.t("Shapes inventory / templates")],
			[_kn("params"), I18nScript.t("Shape & light properties")],
			[I18nScript.t("LMB / Wheel"), I18nScript.t("Place shape / size (Alt — height)")],
			["%s / %s / %s" % [_kn("rotate"), _kn("snap"), _kn("reset_params")], I18nScript.t("Rotate 15° / snap / reset")],
			[_kn("color"), I18nScript.t("Paint brush (LMB on object)")],
		]],
		[I18nScript.t("SELECTION & TRANSFORM"), [
			[I18nScript.t("Ctrl + LMB"), I18nScript.t("Select / deselect (Alt — ignore group)")],
			[I18nScript.t("LMB / %s / %s") % [_kn("box_sel"), _kn("deselect")], I18nScript.t("Quick select / box / clear")],
			[I18nScript.t("Arrows / PgUp, PgDn"), I18nScript.t("Nudge selection")],
			["%s / %s" % [_kn("paint_sel"), _kn("delete_sel")], I18nScript.t("Paint / delete selection")],
			["%s / %s / %s" % [_kn("giz_move"), _kn("giz_rot"), _kn("giz_axes")], I18nScript.t("Move / rotate / axes")],
			["Ctrl + %s / %s / %s / %s" % [_kn("copy"), _kn("paste"), _kn("undo"), _kn("redo")], I18nScript.t("Copy / paste / undo / redo")],
			["Ctrl + %s / %s" % [_kn("group"), _kn("bake")], I18nScript.t("Group (Shift — ungroup) / bake")],
		]],
		[I18nScript.t("TOOLS & WINDOWS"), [
			["%s..%s" % [_kn("tool_build"), _kn("tool_ruler")], I18nScript.t("Build, Brush, Select, Move, Transform, Delete, Ruler")],
			[_kn("tool_plastic"), I18nScript.t("Tool: Sculpt")],
			["%s / Esc" % _kn("layers"), I18nScript.t("Layers panel / editor menu")],
		]],
		[I18nScript.t("DRONE TEST FLIGHT"), [
			[_kn("fly"), I18nScript.t("Start flight from camera (exit — %s or Esc)") % _kn("fly")],
		]],
	]
	for grp in groups:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := ChamferStyleBox.new()
		sb.fill_color = Color(0.08, 0.085, 0.10, 0.85)
		sb.border_color = UITokens.BORDER_DEFAULT
		sb.border_width = 1.0
		sb.cut_size = 6.0
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		pc.add_theme_stylebox_override("panel", sb)
		_help_cards_box.add_child(pc)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_child(vb)

		var hdr := Label.new()
		hdr.text = str(grp[0])
		hdr.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
		vb.add_child(hdr)

		for row_item in grp[1]:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 8)
			var k_lbl := Label.new()
			k_lbl.text = str(row_item[0])
			k_lbl.custom_minimum_size = Vector2(150.0, 0.0)
			k_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			k_lbl.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
			hb.add_child(k_lbl)
			var d_lbl := Label.new()
			d_lbl.text = str(row_item[1])
			d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hb.add_child(d_lbl)
			vb.add_child(hb)

func _help_text() -> String:
	var sections := PackedStringArray([
		I18nScript.t("[color=#C8FF1A][b]1. CAMERA & NAVIGATION[/b][/color]\n") +
		I18nScript.t("  [color=#C8FF1A][b]RMB (hold) + Mouse[/b][/color] — orbit camera\n") +
		I18nScript.t("  [color=#C8FF1A][b]%s / %s / %s / %s[/b][/color] — move forward / back / left / right\n") % [_kn("fwd"), _kn("back"), _kn("left"), _kn("right")] +
		I18nScript.t("  [color=#C8FF1A][b]%s / %s[/b][/color] — up / down\n") % [_kn("up"), _kn("down")] +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] — toggle Speed 1 / Speed 2\n") % _kn("speed") +
		I18nScript.t("  [color=#C8FF1A][b]Hold %s[/b][/color] — show drone silhouette at crosshair") % _kn("drone_ref"),

		I18nScript.t("[color=#C8FF1A][b]2. BUILDING & BRUSH[/b][/color]\n") +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] — shapes & templates inventory   |   [color=#C8FF1A][b]%s[/b][/color] — templates\n") % [_kn("inv"), _kn("templates")] +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] — shape properties (light intensity & radius, dimensions)\n") % _kn("params") +
		I18nScript.t("  [color=#C8FF1A][b]LMB[/b][/color] — place shape   |   [color=#C8FF1A][b]Wheel[/b][/color] — size ([b]Alt[/b] — height only)\n") +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] — rotate 15°   |   [color=#C8FF1A][b]%s[/b][/color] — grid snap on/off   |   [color=#C8FF1A][b]%s[/b][/color] — reset params\n") % [_kn("rotate"), _kn("snap"), _kn("reset_params")] +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] — brush (LMB paints the object or entire selection)") % _kn("color"),

		I18nScript.t("[color=#C8FF1A][b]3. SELECTION, GROUPS & TRANSFORM[/b][/color]\n") +
		I18nScript.t("  [color=#C8FF1A][b]Ctrl + LMB[/b][/color] — select / deselect ([b]Alt + LMB[/b] — single object ignoring group)\n") +
		I18nScript.t("  [color=#C8FF1A][b]Hold LMB[/b][/color] (in Select mode) — quick select   |   [color=#C8FF1A][b]%s[/b][/color] — box select\n") % _kn("box_sel") +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] or [color=#C8FF1A][b]RMB[/b][/color] on empty space — clear selection\n") % _kn("deselect") +
		I18nScript.t("  [color=#C8FF1A][b]Arrows / PgUp / PgDn[/b][/color] — nudge selection   |   [color=#C8FF1A][b]%s[/b][/color] — paint   |   [color=#C8FF1A][b]%s[/b][/color] — delete\n") % [_kn("paint_sel"), _kn("delete_sel")] +
		I18nScript.t("  [color=#C8FF1A][b]%s / %s[/b][/color] — move / rotate gizmo   |   [color=#C8FF1A][b]%s[/b][/color] — object / world axes\n") % [_kn("giz_move"), _kn("giz_rot"), _kn("giz_axes")] +
		I18nScript.t("  [color=#C8FF1A][b]Ctrl + %s / %s[/b][/color] — copy / paste   |   [color=#C8FF1A][b]Ctrl + %s[/b][/color] — undo   |   [color=#C8FF1A][b]Ctrl + %s[/b][/color] — redo\n") % [_kn("copy"), _kn("paste"), _kn("undo"), _kn("redo")] +
		I18nScript.t("  [color=#C8FF1A][b]Ctrl + %s[/b][/color] — group (with Shift — ungroup)   |   [color=#C8FF1A][b]Ctrl + %s[/b][/color] — bake") % [_kn("group"), _kn("bake")],

		I18nScript.t("[color=#C8FF1A][b]4. TOOLS & PANELS[/b][/color]\n") +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] Build   ·   [color=#C8FF1A][b]%s[/b][/color] Brush   ·   [color=#C8FF1A][b]%s[/b][/color] Select   ·   [color=#C8FF1A][b]%s[/b][/color] Move   ·   [color=#C8FF1A][b]%s[/b][/color] Transform   ·   [color=#C8FF1A][b]%s[/b][/color] Delete   ·   [color=#C8FF1A][b]%s[/b][/color] Sculpt   ·   [color=#C8FF1A][b]%s[/b][/color] Ruler\n") % [_kn("tool_build"), _kn("tool_brush"), _kn("tool_select"), _kn("tool_move"), _kn("tool_scale"), _kn("tool_delete"), _kn("tool_plastic"), _kn("tool_ruler")] +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] — layers panel   |   [color=#C8FF1A][b]Esc[/b][/color] — editor menu") % _kn("layers"),

		I18nScript.t("[color=#C8FF1A][b]5. DRONE TEST FLIGHT[/b][/color]\n") +
		I18nScript.t("  [color=#C8FF1A][b]%s[/b][/color] — drone test flight from camera (exit — [color=#C8FF1A][b]%s[/b][/color] or [color=#C8FF1A][b]Esc[/b][/color])") % [_kn("fly"), _kn("fly")],
	])
	return "\n\n".join(sections)

func _kn(a: String) -> String:
	return OS.get_keycode_string(int(_keys[a]))

func _add_pref(parent: Control, caption: String, value: float, cb: Callable, min_v: float = 0.05, max_v: float = 4.0, step_v: float = 0.05, suffix: String = "×") -> HSlider:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = caption
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hb.add_child(l)
	var v := Label.new()
	v.custom_minimum_size = Vector2(52.0, 0.0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	var fmt_val := func(x: float) -> String:
		if suffix == "%":
			return "%d%%" % roundi(x * 100.0)
		return "%.2f%s" % [x, suffix]
	v.text = fmt_val.call(value)
	hb.add_child(v)
	vb.add_child(hb)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = value
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(0.0, 20.0)
	sl.value_changed.connect(func(x: float):
		v.text = fmt_val.call(x)
		cb.call(x)
	)
	sl.drag_ended.connect(func(_c: bool): _save_prefs())
	vb.add_child(sl)
	parent.add_child(vb)
	return sl

func _save_prefs() -> void:
	IO.pref_set("editor", "sens", _sens_mult, false)
	IO.pref_set("editor", "speed", _move_mult, false)
	IO.pref_set("editor", "speed2", _move_mult2, false)
	IO.pref_set("editor", "sel_glow", _sel_glow, false)
	IO.pref_set("editor", "sel_scale", _sel_glow_scale, false)
	IO.pref_set("editor", "hints", _hints_on, false)
	IO.pref_set("editor", "sel_color", _sel_glow_col, false)
	IO.pref_set("editor", "sel_zone_color", _sel_zone_color, false)
	IO.pref_set("editor", "sel_zone_alpha", _sel_zone_alpha, false)
	IO.pref_set("editor", "bs_color", _bs_color, false)
	IO.pref_set("editor", "bs_alpha", _bs_alpha, false)
	IO.pref_set("editor", "no_limit", IO.opt2_no_limit, false)
	IO.pref_set("editor", "smooth_stop", _cam_smooth_stop, false)
	IO.pref_set("editor", "color_folded", _color_folded, false)
	IO.pref_set("editor", "hints_folded", _hints_folded, false)
	IO.pref_set("editor", "hide_bounds_contour", _hide_bounds_contour, false)
	IO.pref_set("editor", "ruler_snap_vertex", _ruler_snap_vertex, false)
	IO.pref_set("editor", "tex_override_paint", _tex_allow_override_paint, false)
	IO.pref_save()

func _load_prefs(load_templates_sync: bool = true) -> void:
	_sens_mult = float(IO.pref_get("editor", "sens", 1.0))
	_move_mult = float(IO.pref_get("editor", "speed", 1.0))
	_move_mult2 = float(IO.pref_get("editor", "speed2", SLOW_MULT))
	_sel_glow = float(IO.pref_get("editor", "sel_glow", SEL_GLOW_DEFAULT))
	_sel_glow_scale = clampf(float(IO.pref_get("editor", "sel_scale", SEL_SCALE_DEFAULT)), 0.1, 4.0)
	_hints_on = bool(IO.pref_get("editor", "hints", true))
	_cam_smooth_stop = bool(IO.pref_get("editor", "smooth_stop", true))
	_color_folded = bool(IO.pref_get("editor", "color_folded", true))
	_hints_folded = bool(IO.pref_get("editor", "hints_folded", true))
	_hide_bounds_contour = bool(IO.pref_get("editor", "hide_bounds_contour", false))
	_ruler_snap_vertex = bool(IO.pref_get("editor", "ruler_snap_vertex", true))
	_tex_allow_override_paint = bool(IO.pref_get("editor", "tex_override_paint", false))
	IO.opt2_no_limit = bool(IO.pref_get("editor", "no_limit", false))
	var sc_p = IO.pref_get("editor", "sel_color", SEL_COLOR_DEFAULT)
	if sc_p is Color:
		_sel_glow_col = sc_p
	var szc_p = IO.pref_get("editor", "sel_zone_color", SEL_ZONE_COLOR_DEFAULT)
	if szc_p is Color:
		_sel_zone_color = szc_p
	_sel_zone_alpha = clampf(float(IO.pref_get("editor", "sel_zone_alpha", SEL_ZONE_ALPHA_DEFAULT)), 0.0, 0.85)
	var bsc_p = IO.pref_get("editor", "bs_color", BS_COLOR_DEFAULT)
	if bsc_p is Color:
		_bs_color = bsc_p
	_bs_alpha = clampf(float(IO.pref_get("editor", "bs_alpha", BS_ALPHA_DEFAULT)), 0.0, 0.85)
	_keys = KEY_DEFAULT.duplicate()
	for a in KEY_ORDER:
		_keys[a] = int(IO.pref_get("keys", a, KEY_DEFAULT[a]))
		if a == "speed" and _keys[a] == KEY_CTRL:
			_keys[a] = KEY_DEFAULT[a]
	_recent.clear()
	for c in IO.pref_get("editor", "recent", []):
		if c is Color:
			_recent.append(c)
	_templates.clear()
	if load_templates_sync and has_method("_load_templates_from_disk"):
		_load_templates_from_disk()
	_packs.clear()

func _add_slider(parent: Control, caption: String, kind: int, axis: int, min_v: float, max_v: float, step: float) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = caption
	l.custom_minimum_size = Vector2(100.0, 0.0)
	hb.add_child(l)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(150.0, 20.0)
	hb.add_child(sl)
	var v := Label.new()
	v.custom_minimum_size = Vector2(52.0, 0.0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(v)
	parent.add_child(hb)
	var sp: SpinBox = null
	if kind == 3 or kind == 4:
		sp = SpinBox.new()
		sp.min_value = min_v
		sp.max_value = IO.MAX_LIGHT_ENERGY if kind == 3 else IO.MAX_LIGHT_RANGE
		sp.step = step
		sp.custom_minimum_size = Vector2(78.0, 0.0)
		sp.get_line_edit().text_submitted.connect(func(_t: String): sp.release_focus())
		sp.value_changed.connect(func(x: float):
			_light_undo()
			sl.set_value_no_signal(x)
			sl.value_changed.emit(x)
		)
		hb.add_child(sp)
		v.visible = false
	_sliders.append({"sl": sl, "lbl": v, "kind": kind, "axis": axis, "sp": sp})
	var cur := _slider_cur(kind, axis)
	sl.set_value_no_signal(cur)
	v.text = _fmt_val(kind, cur)
	if sp != null:
		sp.set_value_no_signal(cur)
	sl.drag_started.connect(func():
		if kind == 3 or kind == 4 or kind == 7:
			_light_undo()
		elif kind == 5 and not _selected.is_empty():
			_push_undo(I18nScript.t("Glow", &"ed_light"))
	)
	sl.value_changed.connect(func(x: float):
		if kind == 0:
			_sel_scale[axis] = x
			_sel_scale = IO.clamp_obj_scale(_sel_type, _sel_scale)
			x = _sel_scale[axis]
			sl.set_value_no_signal(x)
		elif kind == 1:
			_sel_rot[axis] = x
		elif kind == 3:
			_sel_energy = x
		elif kind == 4:
			_sel_range = x
		elif kind == 7:
			_sel_focus = x
		elif kind == 5:
			_sel_emit = x
		else:
			_sel_off[axis] = x
		v.text = _fmt_val(kind, x)
		if sp != null:
			sp.set_value_no_signal(x)
		_rebuild_ghost()
		if kind == 3 or kind == 4 or kind == 7:
			_light_edit(kind, x)
		elif kind == 5:
			_emit_apply_selected()
	)

func _sync_sliders() -> void:
	for it in _sliders:
		var x := _slider_cur(int(it["kind"]), int(it["axis"]))
		(it["sl"] as HSlider).set_value_no_signal(x)
		(it["lbl"] as Label).text = _fmt_val(int(it["kind"]), x)
		if it.get("sp") != null:
			(it["sp"] as SpinBox).set_value_no_signal(x)

func _fmt_val(kind: int, x: float) -> String:
	return ("%d°" % int(x)) if kind == 1 else ("%.2f" % x)

func _slider_cur(kind: int, axis: int) -> float:
	if kind == 0:
		return _sel_scale[axis]
	if kind == 1:
		return _sel_rot[axis]
	if kind == 5:
		return _sel_emit
	if kind == 7:
		return _sel_focus
	if kind == 3:
		return _sel_energy
	if kind == 4:
		return _sel_range
	return _sel_off[axis]

func _set_ui(m: int) -> void:
	if _ui_mode == UI.COLOR and m != UI.COLOR:
		_push_recent(_sel_color)
	if _ui_mode == UI.MENU and m == UI.NONE:
		_save_prefs()
	_rebind_a = ""
	_drag_axis = -1
	_ui_mode = m
	_hover_end()
	_rot_hold = false
	_inv.visible = (m == UI.INV)
	_menu.visible = (m == UI.MENU)
	_color_win.visible = (m == UI.NONE or m == UI.SIZE or m == UI.LAYERS)
	_tn_win.visible = (m == UI.TPLNEW)
	_desc_win.visible = (m == UI.DESC)
	_layers_win.visible = (m == UI.LAYERS)
	if _layers_btn:
		_layers_btn.text = I18nScript.t("Layers (L) ▾") if m == UI.LAYERS else I18nScript.t("Layers (L) ▸")
		_layers_btn.visible = (m == UI.NONE or m == UI.SIZE or m == UI.LAYERS)
		_layers_btn.theme_type_variation = &"ButtonPrimary" if m == UI.LAYERS else &"ButtonSecondary"
	if is_instance_valid(_layers_tb_btn):
		var l_act := (m == UI.LAYERS)
		_layers_tb_btn.theme_type_variation = &"ButtonIconPrimary" if l_act else &"ButtonIcon"
		for ch in _layers_tb_btn.get_children():
			if ch is ToolIconScript:
				ch.icon_color = UITokens.TEXT_ON_ACCENT if l_act else UITokens.TEXT_PRIMARY
	if is_instance_valid(_menu_tb_btn):
		var m_act := (m == UI.MENU)
		_menu_tb_btn.theme_type_variation = &"ButtonIconPrimary" if m_act else &"ButtonIcon"
		for ch in _menu_tb_btn.get_children():
			if ch is ToolIconScript:
				ch.icon_color = UITokens.TEXT_ON_ACCENT if m_act else UITokens.TEXT_PRIMARY
	if m == UI.LAYERS:
		_layers_n = 100
		_refresh_layers()
	if m == UI.MENU:
		if not _foreign_locked and not _path.is_empty():
			var m_meta: Dictionary = ObiContainer.read_file_meta(_path)
			if not m_meta.is_empty():
				_data["_content_sha"] = str(m_meta.get("content_sha", _data.get("_content_sha", "")))
				_data["_author_id"] = str(m_meta.get("author_id", _data.get("_author_id", "")))
				if m_meta.has("sig") and bool(m_meta.get("protected", false)):
					_data["_sig_status"] = AuthorCrypto.SIG_VALID
				elif not bool(m_meta.get("protected", false)):
					_data["_sig_status"] = AuthorCrypto.SIG_UNSIGNED
		if has_method("_refresh_protect_ui"):
			call("_refresh_protect_ui")
		_sync_bounds_ui()
		_sync_open_env_ui()
		_menu_apply_layout()
	_confirm.visible = false
	if m != UI.INV:
		_release_hover_vp()
	elif not _icon_pool_queue.is_empty() and not _icon_pool_busy:
		call_deferred("_pump_icon_pool")
	_rmb = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if m == UI.DESC:
		_desc_edit.grab_focus()
	elif m == UI.TPLNEW:
		_tn_edit.grab_focus()
	else:
		get_viewport().gui_release_focus()
	if _ghost:
		_ghost.visible = _ghost_shown()
	_spawn_dir_sync_ui(true)
	_sync_left_tool_panels()

func _sync_left_tool_panels() -> void:
	var pp_vis: bool = (_pixel_painter != null and is_instance_valid(_pixel_painter) and _pixel_painter.visible)
	var hud_allowed: bool = (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS) and not _flying and not _sprint_flying and not pp_vis
	var pure_none: bool = (_ui_mode == UI.NONE) and not _flying and not _sprint_flying and not pp_vis
	var sprint_active: bool = (_tool == TOOL.SPRINT) or _is_sprint_selected()

	if _tx_panel != null and is_instance_valid(_tx_panel):
		_tx_panel.visible = pure_none and _sel_type == "text" and _tool == TOOL.BUILD
	if _pl_panel != null and is_instance_valid(_pl_panel):
		_pl_panel.visible = pure_none and _tool == TOOL.PLASTIC
	if _lt_panel != null and is_instance_valid(_lt_panel):
		_lt_panel.visible = pure_none and _lt_open
	if _cut_panel != null and is_instance_valid(_cut_panel):
		_cut_panel.visible = pure_none and _cut_mode
	if _hole_panel != null and is_instance_valid(_hole_panel):
		_hole_panel.visible = hud_allowed and _hole_mode and _tool == TOOL.DELETE and not _cut_mode
	if _ruler_panel != null and is_instance_valid(_ruler_panel):
		_ruler_panel.visible = hud_allowed and _tool == TOOL.RULER
	if _ruler_hud_layer != null and is_instance_valid(_ruler_hud_layer):
		_ruler_hud_layer.visible = hud_allowed and _tool == TOOL.RULER
	if _sprint_panel_left != null and is_instance_valid(_sprint_panel_left):
		_sprint_panel_left.visible = pure_none and sprint_active
	if _sprint_panel_right != null and is_instance_valid(_sprint_panel_right):
		_sprint_panel_right.visible = pure_none and sprint_active
	_sync_sprint_markers_visibility()

	var show_paint: bool = pure_none and not _selected.is_empty() and (_tool == TOOL.BRUSH or _tool == TOOL.SELECT) and not _cut_mode
	var show_cut: bool = pure_none and not _selected.is_empty() and (_tool == TOOL.DELETE or _tool == TOOL.SELECT) and not _cut_mode
	var show_hole: bool = hud_allowed and _tool == TOOL.DELETE and not _cut_mode
	if _btn_open_paint != null and is_instance_valid(_btn_open_paint):
		_btn_open_paint.visible = show_paint
	if _btn_cut_shape != null and is_instance_valid(_btn_cut_shape):
		_btn_cut_shape.visible = show_cut
	if _hole_toggle_btn != null and is_instance_valid(_hole_toggle_btn):
		_hole_toggle_btn.visible = show_hole
		_hole_toggle_btn.button_pressed = _hole_mode
		_hole_toggle_btn.theme_type_variation = &"ButtonDanger" if _hole_mode else &"ButtonSecondary"
	if _ctx_bar != null and is_instance_valid(_ctx_bar):
		_ctx_bar.visible = show_paint or show_cut or show_hole

	var any_left_panel: bool = false
	if _left_tool_stack != null and is_instance_valid(_left_tool_stack):
		for ch in _left_tool_stack.get_children():
			if ch is Control and (ch as Control).visible:
				any_left_panel = true
				break
		_left_tool_stack.visible = hud_allowed and any_left_panel

	if _hint_box != null and is_instance_valid(_hint_box):
		_hint_box.visible = hud_allowed
		if hud_allowed and _hint_sc != null and is_instance_valid(_hint_sc):
			if _hints_folded:
				_hint_sc.visible = false
			else:
				var vp_h: float = 720.0
				var vp := get_viewport()
				if vp != null:
					var vr := vp.get_visible_rect()
					if vr.size.y > 100.0:
						vp_h = vr.size.y
				var stack_bottom: float = 74.0
				if _left_tool_stack != null and is_instance_valid(_left_tool_stack) and _left_tool_stack.visible:
					stack_bottom = 74.0 + _left_tool_stack.get_combined_minimum_size().y
				var btn_h: float = _hint_btn.get_combined_minimum_size().y if is_instance_valid(_hint_btn) else 34.0
				var avail_h: float = vp_h - 10.0 - btn_h - 5.0 - stack_bottom - 12.0
				if avail_h < 64.0:
					_hint_sc.visible = false
				else:
					_hint_sc.visible = true
					_hint_sc.custom_minimum_size = Vector2(326.0, minf(210.0, avail_h))

func _std_light_apply() -> void:
	var ar := get_node_or_null("TestArena")
	if ar == null:
		return
	var off: bool = bool(_data.get("no_std_light", false))
	if "no_std_light" in ar:
		ar.no_std_light = off
	var gm := ar.get_node_or_null("Geometry")
	if gm:
		for ch in gm.get_children():
			if str(ch.name).begins_with("CeilingLight_") or str(ch.name).begins_with("CeilingStrip_"):
				(ch as Node3D).visible = not off
	var is_open: bool = ("world_mode" in ar and str(ar.world_mode) == IO.WORLD_MODE_OPEN)
	if is_open:
		if ar.has_method("sync_open_world_night_mode"):
			ar.sync_open_world_night_mode(off)
		if ar.has_method("_apply_graphics_settings"):
			ar._apply_graphics_settings()
	else:
		var dl := ar.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
		if dl:
			dl.light_energy = 0.0 if off else 1.1
		var we := ar.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we:
			we.environment.ambient_light_energy = 0.15 if off else 1.5
	_sync_open_env_ui()

func _update_speed_panel() -> void:
	if _spd_panel == null:
		return
	var busy: bool = _flying or _sprint_flying or _cut_mode or _bs_on \
		or _ui_mode != UI.NONE \
		or (_pixel_painter != null and _pixel_painter.visible) \
		or (_tx_panel != null and _tx_panel.visible) \
		or (_pl_panel != null and _pl_panel.visible)
	_spd_panel.visible = not busy
	if not _spd_panel.visible:
		return
	if _spd_tag1:
		_spd_tag1.add_theme_color_override("font_color", Color(0.35, 1.0, 0.45) if not _speed2 else Color(0.6, 0.6, 0.6))
	if _spd_tag2:
		_spd_tag2.add_theme_color_override("font_color", Color(0.35, 1.0, 0.45) if _speed2 else Color(0.6, 0.6, 0.6))
	if _spd_sl1 and not _spd_sl1.has_focus() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_spd_sl1.set_value_no_signal(_move_mult)
	if _spd_lbl1:
		_spd_lbl1.text = "%.2fx" % _move_mult
	if _spd_sl2 and not _spd_sl2.has_focus() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_spd_sl2.set_value_no_signal(_move_mult2)
	if _spd_lbl2:
		_spd_lbl2.text = "%.2fx" % _move_mult2

func _export_keys_string() -> String:
	var out: Dictionary = {}
	for a in KEY_ORDER:
		out[a] = int(_keys.get(a, KEY_DEFAULT[a]))
	return JSON.stringify(out)

func _import_keys_string(text: String) -> bool:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	var dict: Dictionary = parsed as Dictionary
	for a in KEY_ORDER:
		if dict.has(a):
			_rebind(a, int(dict[a]))
	_refresh_keys()
	return true

func _export_keys_file(path: String) -> void:
	var s := _export_keys_string()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(s)
		f.close()
		_say(I18nScript.t("Key config saved to file!"))
	else:
		_say(I18nScript.t("Failed to write config file!"))

func _import_keys_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f:
		var s := f.get_as_text()
		f.close()
		if _import_keys_string(s):
			if _key_config_edit:
				_key_config_edit.text = s
			_say(I18nScript.t("Key config loaded from file!"))
		else:
			_say(I18nScript.t("Error: invalid config file format!"))
	else:
		_say(I18nScript.t("Failed to open file!"))

func _menu_is_live_dock() -> bool:
	return _ui_mode == UI.MENU and _menu_tabs != null and is_instance_valid(_menu_tabs) and (_menu_tabs.current_tab == 1 or _menu_tabs.current_tab == 2)

func _menu_apply_layout() -> void:
	if _menu == null or not is_instance_valid(_menu) or _menu_tabs == null or not is_instance_valid(_menu_tabs):
		return
	var cur_tab: int = _menu_tabs.current_tab
	var dock: bool = (cur_tab == 1 or cur_tab == 2)
	_menu_dock_mode = dock
	if not dock and _rmb:
		_rmb = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in range(_menu_tab_btns.size()):
		var tb := _menu_tab_btns[i] as Button
		if is_instance_valid(tb):
			tb.theme_type_variation = &"ButtonPrimary" if i == cur_tab else &"ButtonSecondary"
	if dock:
		_menu.anchor_left = 0.0
		_menu.anchor_right = 0.0
		_menu.anchor_top = 0.0
		_menu.anchor_bottom = 1.0
		_menu.grow_horizontal = Control.GROW_DIRECTION_END
		_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
		_menu.offset_left = 10.0
		_menu.offset_right = 414.0
		_menu.offset_top = 68.0
		_menu.offset_bottom = -10.0
		if is_instance_valid(_menu_vb):
			_menu_vb.custom_minimum_size = Vector2(372.0, 0.0)
		_menu_tabs.custom_minimum_size = Vector2(372.0, 0.0)
		if is_instance_valid(_menu_tab_grid):
			_menu_tab_grid.columns = 3
		if is_instance_valid(_menu_dock_hint):
			_menu_dock_hint.visible = true
		for db_raw in _menu_footer_danger_btns:
			var db := db_raw as Control
			if is_instance_valid(db):
				db.visible = false
	else:
		_menu.anchor_left = 0.5
		_menu.anchor_right = 0.5
		_menu.anchor_top = 0.5
		_menu.anchor_bottom = 0.5
		_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
		_menu.offset_left = -360.0
		_menu.offset_right = 360.0
		_menu.offset_top = -280.0
		_menu.offset_bottom = 280.0
		if is_instance_valid(_menu_vb):
			_menu_vb.custom_minimum_size = Vector2(688.0, 0.0)
		_menu_tabs.custom_minimum_size = Vector2(688.0, 390.0)
		if is_instance_valid(_menu_tab_grid):
			_menu_tab_grid.columns = 6
		if is_instance_valid(_menu_dock_hint):
			_menu_dock_hint.visible = false
		for db_raw in _menu_footer_danger_btns:
			var db := db_raw as Control
			if is_instance_valid(db):
				db.visible = true

func _spawn_dir_get_selected_nodes() -> Array[Node3D]:
	var res: Array[Node3D] = []
	var objs: Array = _data.get("objects", [])
	for n in _selected:
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var idx: int = _node_idx.get(n, -1)
		if idx >= 0 and idx < objs.size():
			var od: Dictionary = objs[idx] as Dictionary
			if _is_spawn_dir_type(str(od.get("type", ""))):
				res.append(n as Node3D)
	return res

func _spawn_dir_is_active() -> bool:
	if (_ui_mode != UI.NONE and _ui_mode != UI.LAYERS) or _flying or _sprint_flying or _cut_mode:
		return false
	if not _spawn_dir_get_selected_nodes().is_empty():
		return true
	return _tool == TOOL.BUILD and _is_spawn_dir_type(_sel_type)

func _spawn_dir_current_yaw() -> float:
	var nodes := _spawn_dir_get_selected_nodes()
	if not nodes.is_empty():
		return _spawn_dir_norm_deg(nodes[0].rotation_degrees.y)
	return _spawn_dir_norm_deg(_sel_rot.y)

func _spawn_dir_set_yaw(yaw_deg: float, push_undo_step: bool = true) -> void:
	var ny := _spawn_dir_norm_deg(yaw_deg)
	var nodes := _spawn_dir_get_selected_nodes()
	if not nodes.is_empty():
		if push_undo_step:
			_push_undo(I18nScript.t("Spawn direction"))
		var objs: Array = _data.get("objects", [])
		for n3 in nodes:
			var idx: int = _node_idx.get(n3, -1)
			if idx >= 0 and idx < objs.size():
				n3.rotation_degrees = Vector3(0.0, ny, 0.0)
				(objs[idx] as Dictionary)["rot"] = [0.0, ny, 0.0]
		_mark_dirty()
		_sync_sliders()
		_spawn_dir_sync_ui(true)
	elif _tool == TOOL.BUILD and _is_spawn_dir_type(_sel_type):
		_sel_rot = Vector3(0.0, ny, 0.0)
		_sync_sliders()
		_ghost_pose()
		_spawn_dir_sync_ui(true)

func _spawn_dir_add_delta(delta_deg: float) -> void:
	_spawn_dir_set_yaw(_spawn_dir_current_yaw() + delta_deg, true)

func _spawn_dir_face_center() -> void:
	var center := IO.vec3(IO.get_bounds(_data).get("pos"), Vector3.ZERO) if IO.get_world_mode(_data) == IO.WORLD_MODE_OPEN else Vector3.ZERO
	var nodes := _spawn_dir_get_selected_nodes()
	if not nodes.is_empty():
		_push_undo(I18nScript.t("Face spawn to center"))
		var objs: Array = _data.get("objects", [])
		for n3 in nodes:
			var idx: int = _node_idx.get(n3, -1)
			if idx < 0 or idx >= objs.size():
				continue
			var dir := Vector3(center.x - n3.position.x, 0.0, center.z - n3.position.z)
			if dir.length_squared() < 0.0001:
				continue
			var yaw := _spawn_dir_yaw_from_dir(dir)
			n3.rotation_degrees = Vector3(0.0, yaw, 0.0)
			(objs[idx] as Dictionary)["rot"] = [0.0, yaw, 0.0]
		_mark_dirty()
		_sync_sliders()
		_spawn_dir_sync_ui(true)
	elif _tool == TOOL.BUILD and _is_spawn_dir_type(_sel_type):
		var p_cur := _place_pos()
		var dir := Vector3(center.x - p_cur.x, 0.0, center.z - p_cur.z)
		if dir.length_squared() < 0.0001:
			_say(I18nScript.t("Spawn is already at map center"), 2.0)
			return
		_sel_rot = Vector3(0.0, _spawn_dir_yaw_from_dir(dir), 0.0)
		_sync_sliders()
		_ghost_pose()
		_spawn_dir_sync_ui(true)

func _spawn_dir_face_camera() -> void:
	_spawn_dir_set_yaw(_spawn_dir_norm_deg(rad_to_deg(_yaw)), true)

func _spawn_dir_face_each_other() -> void:
	var objs: Array = _data.get("objects", [])
	var nodes := _spawn_dir_get_selected_nodes()
	var ref_type := ""
	if not nodes.is_empty():
		var idx0: int = _node_idx.get(nodes[0], -1)
		if idx0 >= 0 and idx0 < objs.size():
			ref_type = str((objs[idx0] as Dictionary).get("type", ""))
	elif _tool == TOOL.BUILD and _is_spawn_dir_type(_sel_type):
		ref_type = _sel_type
	if ref_type.is_empty():
		return
	var type_a := "duel_spawn_1" if ref_type.begins_with("duel_spawn_") else "freeze_spawn_blue"
	var type_b := "duel_spawn_2" if ref_type.begins_with("duel_spawn_") else "freeze_spawn_orange"
	var idx_a := -1
	var idx_b := -1
	for i in range(objs.size()):
		var od: Dictionary = objs[i] as Dictionary
		var t := str(od.get("type", ""))
		if t == type_a and idx_a < 0:
			idx_a = i
		elif t == type_b and idx_b < 0:
			idx_b = i
	if nodes.is_empty():
		var partner_idx := idx_b if ref_type == type_a else idx_a
		if partner_idx < 0:
			_say(I18nScript.t("Place the paired spawn on the map first"), 2.5)
			return
		var p_cur := _place_pos()
		var p_part := IO.vec3((objs[partner_idx] as Dictionary).get("pos"), Vector3.ZERO)
		var dir_p := Vector3(p_part.x - p_cur.x, 0.0, p_part.z - p_cur.z)
		if dir_p.length_squared() < 0.0001:
			_say(I18nScript.t("Spawns are at the same point — move them apart"), 2.5)
			return
		_sel_rot = Vector3(0.0, _spawn_dir_yaw_from_dir(dir_p), 0.0)
		_sync_sliders()
		_ghost_pose()
		_spawn_dir_sync_ui(true)
		return
	if idx_a < 0 or idx_b < 0:
		_say(I18nScript.t("Place both paired spawns on the map to face them toward each other"), 2.5)
		return
	var oa: Dictionary = objs[idx_a] as Dictionary
	var ob: Dictionary = objs[idx_b] as Dictionary
	var pa := IO.vec3(oa.get("pos"), Vector3.ZERO)
	var pb := IO.vec3(ob.get("pos"), Vector3.ZERO)
	var dir_ab := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
	if dir_ab.length_squared() < 0.0001:
		_say(I18nScript.t("Spawns are at the same point — move them apart"), 2.5)
		return
	var yaw_a := _spawn_dir_yaw_from_dir(dir_ab)
	var yaw_b := _spawn_dir_yaw_from_dir(-dir_ab)
	_push_undo(I18nScript.t("Face spawns together"))
	oa["rot"] = [0.0, yaw_a, 0.0]
	ob["rot"] = [0.0, yaw_b, 0.0]
	if idx_a < _nodes.size() and is_instance_valid(_nodes[idx_a]) and _nodes[idx_a] is Node3D:
		(_nodes[idx_a] as Node3D).rotation_degrees = Vector3(0.0, yaw_a, 0.0)
	if idx_b < _nodes.size() and is_instance_valid(_nodes[idx_b]) and _nodes[idx_b] is Node3D:
		(_nodes[idx_b] as Node3D).rotation_degrees = Vector3(0.0, yaw_b, 0.0)
	_mark_dirty()
	_sync_sliders()
	_spawn_dir_sync_ui(true)
	_say(I18nScript.t("Paired spawns now face each other"), 2.0)

func _spawn_dir_sync_ui(force: bool = false) -> void:
	if _spawn_dir_panel == null or not is_instance_valid(_spawn_dir_panel):
		return
	var active := _spawn_dir_is_active()
	var nodes: Array[Node3D] = []
	if active:
		nodes = _spawn_dir_get_selected_nodes()
	var yaw := _spawn_dir_current_yaw() if active else 0.0
	var mode_tag := "none"
	if active:
		if nodes.is_empty():
			mode_tag = "place:" + _sel_type
		elif nodes.size() == 1:
			var idx0: int = _node_idx.get(nodes[0], -1)
			var t0 := str((_data.get("objects", [])[idx0] as Dictionary).get("type", "")) if idx0 >= 0 else ""
			mode_tag = "sel1:" + t0
		else:
			mode_tag = "selN:%d" % nodes.size()
	var sig := "%s|%d|%.1f" % [mode_tag, 1 if active else 0, yaw]
	if not force and sig == _spawn_dir_last_sig:
		return
	_spawn_dir_last_sig = sig
	_spawn_dir_panel.visible = active
	if not active:
		return
	_spawn_dir_ui_syncing = true
	var ang_i := int(round(yaw)) % 360
	if is_instance_valid(_spawn_dir_angle_lbl):
		_spawn_dir_angle_lbl.text = "%d°" % ang_i
	if is_instance_valid(_spawn_dir_target_lbl):
		if nodes.is_empty():
			_spawn_dir_target_lbl.text = I18nScript.t("Placing: ") + I18nScript.t(str(IO.TYPE_NAMES.get(_sel_type, _sel_type)))
		elif nodes.size() == 1:
			var idx1: int = _node_idx.get(nodes[0], -1)
			var t1 := str((_data.get("objects", [])[idx1] as Dictionary).get("type", "")) if idx1 >= 0 else ""
			_spawn_dir_target_lbl.text = I18nScript.t("Selected: ") + I18nScript.t(str(IO.TYPE_NAMES.get(t1, t1)))
		else:
			_spawn_dir_target_lbl.text = I18nScript.t("Spawns selected: %d") % nodes.size()
	if is_instance_valid(_spawn_dir_sl):
		_spawn_dir_sl.set_value_no_signal(clampf(roundf(yaw), 0.0, 359.0))
	if is_instance_valid(_spawn_dir_sp):
		_spawn_dir_sp.set_value_no_signal(clampf(roundf(yaw), 0.0, 359.0))
	_spawn_dir_ui_syncing = false
