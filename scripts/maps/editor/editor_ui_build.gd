extends "res://scripts/maps/editor/editor_xf.gd"

func _tint_ghost() -> void:
	pass

func _build_ui() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 10
	add_child(cl)

	_ui_layer = cl
	var tl := CanvasLayer.new()
	tl.layer = 11
	add_child(tl)
	var toast_panel := PanelContainer.new()
	toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_panel.offset_bottom = -80.0
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.visible = false
	_ed_apply_theme(toast_panel)
	toast_panel.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 20.0, 8.0, 8.0, 0.94))
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 16)
	_toast_lbl.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	toast_panel.add_child(_toast_lbl)
	_toast = toast_panel
	tl.add_child(_toast)
	_hint_box = VBoxContainer.new()
	_ed_apply_theme(_hint_box)
	_hint_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hint_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_box.offset_left = 10.0
	_hint_box.offset_right = 336.0
	_hint_box.offset_bottom = -10.0
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.add_theme_constant_override("separation", 5)
	cl.add_child(_hint_box)
	_hint_btn = Button.new()
	_hint_btn.text = I18nScript.t("Hints ▸") if _hints_folded else I18nScript.t("Hints ▾")
	_hint_btn.theme_type_variation = &"ButtonSecondary"
	_hint_btn.focus_mode = Control.FOCUS_NONE
	_hint_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hint_btn.pressed.connect(func():
		_hints_folded = not _hints_folded
		_hint_btn.text = I18nScript.t("Hints ▸") if _hints_folded else I18nScript.t("Hints ▾")
		IO.pref_set("editor", "hints_folded", _hints_folded)
		_refresh_hint()
		_sync_left_tool_panels()
	)
	_hint_box.add_child(_hint_btn)
	_hint_sc = ScrollContainer.new()
	_hint_sc.custom_minimum_size = Vector2(326.0, 210.0)
	_hint_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hint_sc.visible = not _hints_folded
	_hint_box.add_child(_hint_sc)
	_hint_list = VBoxContainer.new()
	_hint_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_list.add_theme_constant_override("separation", 4)
	_hint_sc.add_child(_hint_list)
	_cross = Control.new()
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.visible = false
	for cr in [Rect2(-10.0, -1.0, 20.0, 2.0), Rect2(-1.0, -10.0, 2.0, 20.0)]:
		var crr := ColorRect.new()
		crr.position = cr.position
		crr.size = cr.size
		crr.color = Color(1.0, 1.0, 1.0, 0.85)
		crr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cross.add_child(crr)
	tl.add_child(_cross)


	var hb_panel := PanelContainer.new()
	hb_panel.name = "TopBarPanel"
	hb_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hb_panel.grow_horizontal = Control.GROW_DIRECTION_END
	hb_panel.grow_vertical = Control.GROW_DIRECTION_END
	hb_panel.offset_left = 10.0
	hb_panel.offset_right = 10.0
	hb_panel.offset_top = 10.0
	_ed_apply_theme(hb_panel)
	hb_panel.add_theme_stylebox_override("panel", _ed_panel_sb(true, false, 8.0, 6.0, 8.0, 0.94))
	cl.add_child(hb_panel)
	var hb_bar := HBoxContainer.new()
	hb_bar.add_theme_constant_override("separation", 4)
	hb_panel.add_child(hb_bar)
	for tbd in [["build", I18nScript.t("Build"), TOOL.BUILD], ["brush", I18nScript.t("Brush"), TOOL.BRUSH], ["select", I18nScript.t("Select"), TOOL.SELECT], ["transform", I18nScript.t("Transform"), TOOL.SCALE], ["delete", I18nScript.t("Delete", &"ed_tool"), TOOL.DELETE], ["plastic", I18nScript.t("Sculpt (I)"), TOOL.PLASTIC], ["sprint", I18nScript.t("Sprint (Time Trial)"), TOOL.SPRINT], ["ruler", I18nScript.t("Ruler (F8)"), TOOL.RULER]]:
		var tbb := Button.new()
		tbb.custom_minimum_size = Vector2(44.0, 44.0)
		tbb.tooltip_text = tbd[1]
		tbb.focus_mode = Control.FOCUS_NONE
		tbb.theme_type_variation = &"ButtonIcon"
		tbb.add_child(ToolIconScript.new(tbd[0]))
		tbb.set_meta("tool", int(tbd[2]))
		tbb.pressed.connect(_toggle_tool.bind(int(tbd[2])))
		hb_bar.add_child(tbb)
		_hotbar.append(tbb)
	hb_bar.add_child(VSeparator.new())
	var b_txt := Button.new()
	b_txt.name = "BtnTextTool"
	b_txt.text = ""
	b_txt.custom_minimum_size = Vector2(44.0, 44.0)
	b_txt.tooltip_text = I18nScript.t("3D Text")
	b_txt.focus_mode = Control.FOCUS_NONE
	b_txt.theme_type_variation = &"ButtonIcon"
	b_txt.add_child(ToolIconScript.new("text"))
	b_txt.pressed.connect(func(): _select_type("nothing" if _sel_type == "text" and _tool == TOOL.BUILD else "text"))
	_btn_text_tool = b_txt
	hb_bar.add_child(b_txt)
	var b_col := Button.new()
	b_col.name = "BtnColorSwatch"
	b_col.custom_minimum_size = Vector2(44.0, 44.0)
	b_col.tooltip_text = I18nScript.t("Color")
	b_col.focus_mode = Control.FOCUS_NONE
	b_col.theme_type_variation = &"ButtonIcon"
	b_col.pressed.connect(_toggle_tool.bind(TOOL.BRUSH))
	_cur_color = ColorRect.new()
	_cur_color.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cur_color.offset_left = 9.0
	_cur_color.offset_top = 9.0
	_cur_color.offset_right = -9.0
	_cur_color.offset_bottom = -9.0
	_cur_color.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cur_color.color = _sel_color
	b_col.add_child(_cur_color)
	hb_bar.add_child(b_col)
	hb_bar.add_child(VSeparator.new())
	_layers_tb_btn = null
	_menu_tb_btn = null
	var lb_defs := [["undo", I18nScript.t("Cancel"), _undo_step], ["redo", I18nScript.t("Redo"), _redo_step], ["drone", I18nScript.t("Drone"), _fly_start], ["layers", I18nScript.t("Layers"), func(): _set_ui(UI.NONE if _ui_mode == UI.LAYERS else UI.LAYERS)], ["menu", I18nScript.t("Menu"), func(): _set_ui(UI.NONE if _ui_mode == UI.MENU else UI.MENU)]]
	for lbd in lb_defs:
		var lbb := Button.new()
		lbb.custom_minimum_size = Vector2(44.0, 44.0)
		lbb.tooltip_text = lbd[1]
		lbb.focus_mode = Control.FOCUS_NONE
		lbb.theme_type_variation = &"ButtonIcon"
		lbb.add_child(ToolIconScript.new(lbd[0]))
		lbb.pressed.connect(lbd[2] as Callable)
		hb_bar.add_child(lbb)
		if str(lbd[0]) == "layers":
			_layers_tb_btn = lbb
		elif str(lbd[0]) == "menu":
			_menu_tb_btn = lbb

	var allow_yield: bool = is_inside_tree() and DisplayServer.get_name() != "headless"
	for t in SHAPES:
		_icons[t] = _request_shape_icon(t)
	_icons["text"] = _icons.get("block", _request_shape_icon("block"))
	_left_tool_stack = VBoxContainer.new()
	_left_tool_stack.name = "LeftToolStack"
	_left_tool_stack.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_left_tool_stack.offset_left = 10.0
	_left_tool_stack.offset_top = 74.0
	_left_tool_stack.grow_horizontal = Control.GROW_DIRECTION_END
	_left_tool_stack.grow_vertical = Control.GROW_DIRECTION_END
	_left_tool_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_tool_stack.add_theme_constant_override("separation", 8)
	_ed_apply_theme(_left_tool_stack)
	cl.add_child(_left_tool_stack)
	_ctx_bar_build(cl)
	_cut_panel_build(cl)
	_spawn_dir_ui_build(cl)
	_text_ui_build(cl)
	_pl_ui_build(cl)
	_light_ui_build(cl)
	_paint_btn_build(cl)
	_cut_btn_build(cl)
	_hole_ui_build(cl)
	_sprint_ui_build(cl)
	_ruler_ui_build(cl)
	_spd_ui_build(cl)
	if allow_yield:
		LoadingOverlayScript.update_progress(51.5, I18nScript.t("Building editor panels..."))
		await get_tree().process_frame
		if not is_inside_tree():
			return


	# Инвентарь (E)
	var iv := _make_window(cl, I18nScript.t("INVENTORY"), 1100.0, false)
	_inv = iv.get_parent() as Control
	_inv_tabs = TabContainer.new()
	_inv_tabs.focus_mode = Control.FOCUS_NONE
	_inv_tabs.drag_to_rearrange_enabled = true
	_inv_tabs.get_tab_bar().tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_ACTIVE_ONLY
	_inv_tabs.get_tab_bar().tab_close_pressed.connect(_pack_close)
	iv.add_child(_inv_tabs)
	var fv := VBoxContainer.new()
	fv.name = I18nScript.t("Shapes")
	fv.custom_minimum_size = Vector2(0.0, 520.0)
	_inv_tabs.add_child(fv)
	var fbar := HBoxContainer.new()
	fv.add_child(fbar)
	var f_search := LineEdit.new()
	f_search.placeholder_text = I18nScript.t("Search by name")
	f_search.clear_button_enabled = true
	f_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fbar.add_child(f_search)
	var fz_sl := HSlider.new()
	fz_sl.min_value = 0.3
	fz_sl.max_value = 1.0
	fz_sl.step = 0.01
	var shapes_zoom: float = clampf(float(IO.pref_get("editor", "shapes_zoom", 0.3)), 0.3, 1.0)
	fz_sl.value = shapes_zoom
	fz_sl.custom_minimum_size = Vector2(220.0, 0.0)
	fz_sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fz_sl.focus_mode = Control.FOCUS_NONE
	fz_sl.tooltip_text = I18nScript.t("Tile size")
	fbar.add_child(fz_sl)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fv.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	sc.add_child(grid)
	var map_t: String = IO.get_map_type(_data)
	var is_duel_map: bool = (map_t == IO.MAP_TYPE_DUEL)
	var is_freeze_map: bool = (map_t == IO.MAP_TYPE_FREEZE)
	for t in SHAPES:
		if t.begins_with("duel_") and not is_duel_map:
			continue
		if t.begins_with("freeze_spawn_") and not is_freeze_map:
			continue
		var b := Button.new()
		b.icon = _icons[t] as Texture2D
		b.expand_icon = true
		b.text = I18nScript.t(str(IO.TYPE_NAMES[t]))
		b.custom_minimum_size = Vector2(116.0, 116.0)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_constant_override("icon_max_width", 76)
		b.pressed.connect(func():
			if _tool == TOOL.DELETE:
				_start_cut_mode(t)
				_set_ui(UI.NONE)
				return
			_select_type(t)
			_set_ui(UI.NONE)
		)
		b.mouse_entered.connect(_hover_begin.bind(b, {"kind": "shape", "type": t}))
		b.set_drag_forwarding(_hb_drag.bind(b, {"k": "shape", "t": t}), Callable(), Callable())
		b.mouse_exited.connect(_hover_end)
		grid.add_child(b)

	var nb := Button.new()
	nb.text = I18nScript.t("None")
	UIIcons.set_button_icon(nb, "empty_set", 24)
	nb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nb.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	nb.add_theme_font_size_override("font_size", 16)
	nb.custom_minimum_size = Vector2(116.0, 116.0)
	nb.pressed.connect(func():
		_select_type("nothing")
		_set_ui(UI.NONE)
	)
	grid.add_child(nb)
	var resize_shapes := func(v: float) -> void:
		var z_clamped := clampf(v, 0.3, 1.0)
		var t := (z_clamped - 0.3) / 0.7
		var cols := clampi(int(round(lerpf(9.0, 2.0, t))), 2, 9)
		grid.columns = cols
		var h_sep := 4
		var avail_w := 1044.0
		var tile_w: float = floorf((avail_w - float(h_sep * (cols - 1))) / float(cols))
		var btn_h: float = tile_w * (0.85 if cols <= 5 else 1.0)
		for child in grid.get_children():
			if child is Button:
				var btn := child as Button
				btn.custom_minimum_size = Vector2(tile_w, btn_h)
				if btn == nb:
					btn.add_theme_font_size_override("font_size", 14 if cols >= 7 else 18)
				else:
					btn.add_theme_font_size_override("font_size", 11 if cols >= 7 else 13)
					btn.add_theme_constant_override("icon_max_width", maxi(32, int(tile_w * 0.66)))
	resize_shapes.call(shapes_zoom)
	fz_sl.value_changed.connect(func(v: float): resize_shapes.call(v))
	fz_sl.drag_ended.connect(func(_c: bool): IO.pref_set("editor", "shapes_zoom", fz_sl.value))
	f_search.text_changed.connect(func(s: String):
		var q := s.strip_edges().to_lower()
		for child in grid.get_children():
			if child is Button:
				var btn := child as Button
				btn.visible = (q == "" or btn.text.to_lower().contains(q))
	)
	var gv := VBoxContainer.new()
	gv.name = I18nScript.t("Glass")
	gv.custom_minimum_size = Vector2(0.0, 520.0)
	_inv_tabs.add_child(gv)
	var g_info := Label.new()
	g_info.text = I18nScript.t("Glass is a regular shape, just translucent. Adjust tint and opacity in the Color window.")
	g_info.add_theme_font_size_override("font_size", 12)
	gv.add_child(g_info)
	var g_grid := GridContainer.new()
	g_grid.columns = 6
	g_grid.add_theme_constant_override("h_separation", 4)
	g_grid.add_theme_constant_override("v_separation", 4)
	gv.add_child(g_grid)
	for gt in GLASS_SHAPES:
		var gb := Button.new()
		gb.icon = _icons[gt] as Texture2D
		gb.expand_icon = true
		gb.text = I18nScript.t("Glass: ") + I18nScript.t(str(IO.TYPE_NAMES[gt]))
		gb.custom_minimum_size = Vector2(160.0, 130.0)
		gb.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		gb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gb.add_theme_font_size_override("font_size", 11)
		gb.add_theme_constant_override("icon_max_width", 76)
		gb.add_theme_color_override("icon_normal_color", Color(GLASS_TINT.r, GLASS_TINT.g, GLASS_TINT.b, 0.6))
		gb.pressed.connect(func():
			if _tool == TOOL.DELETE:
				_start_cut_mode(gt)
				_set_ui(UI.NONE)
				return
			_select_type(gt)
			_glass_set(true)
			_set_ui(UI.NONE)
		)
		gb.mouse_entered.connect(_hover_begin.bind(gb, {"kind": "shape", "type": gt}))
		gb.set_drag_forwarding(_hb_drag.bind(gb, {"k": "shape", "t": gt, "glass": true}), Callable(), Callable())
		gb.mouse_exited.connect(_hover_end)
		g_grid.add_child(gb)
	var tv := VBoxContainer.new()
	tv.name = I18nScript.t("Templates")
	tv.custom_minimum_size = Vector2(0.0, 520.0)
	_inv_tabs.add_child(tv)
	_tpl_tv = tv
	var tbar := HBoxContainer.new()
	tv.add_child(tbar)
	_tpl_search = LineEdit.new()
	_tpl_search.placeholder_text = I18nScript.t("Search by name")
	_tpl_search.clear_button_enabled = true
	_tpl_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tpl_search.text_changed.connect(func(_s: String): _refresh_templates())
	tbar.add_child(_tpl_search)
	_tpl_name = LineEdit.new()
	_tpl_name.placeholder_text = I18nScript.t("Template name")
	_tpl_name.max_length = 24
	_tpl_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tpl_name.visible = false
	tbar.add_child(_tpl_name)
	_tpl_tags = LineEdit.new()
	_tpl_tags.placeholder_text = I18nScript.t("Tags: ramp, park")
	_tpl_tags.max_length = 80
	_tpl_tags.custom_minimum_size = Vector2(170.0, 0.0)
	_tpl_tags.visible = false
	tbar.add_child(_tpl_tags)

	var b_imp := Button.new()
	b_imp.text = I18nScript.t("Import .obibp")
	b_imp.focus_mode = Control.FOCUS_NONE
	b_imp.pressed.connect(func(): _bp_import_dlg.popup_centered_ratio(0.7))
	tbar.add_child(b_imp)
	var b_pack := Button.new()
	b_pack.text = I18nScript.t("Open pack…")
	b_pack.focus_mode = Control.FOCUS_NONE
	b_pack.pressed.connect(func(): _pack_dlg.popup_centered_ratio(0.7))
	tbar.add_child(b_pack)
	var z_sl := HSlider.new()
	z_sl.min_value = 0.3
	z_sl.max_value = 1.0
	z_sl.step = 0.01
	_tpl_zoom = clampf(float(IO.pref_get("editor", "tpl_zoom", 0.5)), 0.3, 1.0)
	z_sl.value = _tpl_zoom
	z_sl.custom_minimum_size = Vector2(220.0, 0.0)
	z_sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	z_sl.focus_mode = Control.FOCUS_NONE
	z_sl.tooltip_text = I18nScript.t("Tile size")
	z_sl.value_changed.connect(func(v: float):
		_tpl_zoom = v
		_tpl_resize_grid(_tpl_list)
		for pc in _inv_tabs.get_children():
			if pc.has_meta("pack"):
				_tpl_resize_grid(pc.get_child(0) as GridContainer)
	)
	z_sl.drag_ended.connect(func(_c: bool): IO.pref_set("editor", "tpl_zoom", _tpl_zoom))
	tbar.add_child(z_sl)
	_pack_name = LineEdit.new()
	_pack_name.placeholder_text = I18nScript.t("Pack name")
	_pack_name.max_length = 24
	_pack_name.custom_minimum_size = Vector2(120.0, 0.0)
	_pack_name.visible = false
	tbar.add_child(_pack_name)
	_pack_btn = Button.new()
	_pack_btn.text = I18nScript.t("Create pack")
	_pack_btn.focus_mode = Control.FOCUS_NONE
	_pack_btn.visible = false
	_pack_btn.pressed.connect(_pack_create)
	tbar.add_child(_pack_btn)
	_pack_prot_chk = CheckBox.new()
	_pack_prot_chk.text = I18nScript.t("Sign")
	_pack_prot_chk.button_pressed = true
	_pack_prot_chk.focus_mode = Control.FOCUS_NONE
	_pack_prot_chk.tooltip_text = I18nScript.t("Sign exported parts and packs with your personal author key")
	tbar.add_child(_pack_prot_chk)
	_pack_dlg = FileDialog.new()
	_pack_dlg.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_pack_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_pack_dlg.use_native_dialog = true
	_pack_dlg.dir_selected.connect(_pack_open)
	add_child(_pack_dlg)
	_bp_import_dlg = FileDialog.new()
	_bp_import_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_bp_import_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_bp_import_dlg.use_native_dialog = true
	_bp_import_dlg.filters = PackedStringArray([I18nScript.t("*.obibp, *.obipart, *.obipack, *.obitex ; OBI-FPV Files"), I18nScript.t("*.obibp ; OBI-FPV Blueprint"), I18nScript.t("*.obitex ; OBI-FPV Texture"), I18nScript.t("*.obipack ; OBI-FPV Pack")])
	_bp_import_dlg.file_selected.connect(_bp_import)
	add_child(_bp_import_dlg)
	_bp_export_dlg = FileDialog.new()
	_bp_export_dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_bp_export_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_bp_export_dlg.use_native_dialog = true
	_bp_export_dlg.filters = PackedStringArray([I18nScript.t("*.obibp ; OBI-FPV Blueprint")])
	_bp_export_dlg.file_selected.connect(_bp_export_done)
	add_child(_bp_export_dlg)
	var tsc := ScrollContainer.new()
	tsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tv.add_child(tsc)
	_tpl_list = GridContainer.new()
	_tpl_list.columns = 9
	_tpl_list.add_theme_constant_override("h_separation", 6)
	_tpl_list.add_theme_constant_override("v_separation", 6)
	_tpl_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tsc.add_child(_tpl_list)
	if allow_yield:
		var tpl_ok: bool = await _refresh_templates_async(52.0, 55.5)
		if not tpl_ok or not is_inside_tree():
			return
	else:
		_refresh_templates()
	for pp in (_data.get("packs", []) as Array):
		_pack_open(str(pp), false)
		if allow_yield:
			await get_tree().process_frame
			if not is_inside_tree():
				return

	# Палитра кисти
	var cv := _make_window(cl, I18nScript.t("COLOR"), 310.0, false)
	_color_win = cv.get_parent() as Control
	_color_win.name = "ColorPaletteWin"
	_color_win.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_color_win.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_color_win.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_color_win.offset_left = -12.0
	_color_win.offset_top = -12.0
	_color_win.offset_right = -12.0
	_color_win.offset_bottom = -12.0
	cv.add_theme_constant_override("separation", 6)
	var old_title := cv.get_child(0) as Label
	old_title.visible = false
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 6)
	var lbl_col_hdr := Label.new()
	lbl_col_hdr.text = I18nScript.t("COLOR")
	lbl_col_hdr.add_theme_font_size_override("font_size", 16)
	lbl_col_hdr.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	lbl_col_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_col_hdr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr_row.add_child(lbl_col_hdr)
	_mode_btn = Button.new()
	_mode_btn.focus_mode = Control.FOCUS_NONE
	_mode_btn.theme_type_variation = &"ButtonSecondary"
	_mode_btn.add_theme_font_size_override("font_size", 12)
	_mode_btn.pressed.connect(func():
		_color_adv = not _color_adv
		_color_mode_apply()
	)
	hdr_row.add_child(_mode_btn)
	var b_cf := Button.new()
	b_cf.focus_mode = Control.FOCUS_NONE
	b_cf.theme_type_variation = &"ButtonSecondary"
	b_cf.add_theme_font_size_override("font_size", 12)
	var apply_color_fold := func():
		b_cf.text = I18nScript.t("Expand ▸") if _color_folded else I18nScript.t("Collapse ▾")
		_mode_btn.visible = not _color_folded
		for ch in cv.get_children():
			if ch != hdr_row and ch != old_title:
				(ch as Control).visible = not _color_folded
	b_cf.pressed.connect(func():
		_color_folded = not _color_folded
		apply_color_fold.call()
		IO.pref_set("editor", "color_folded", _color_folded)
	)
	hdr_row.add_child(b_cf)
	cv.add_child(hdr_row)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	cv.add_child(crow)
	var cleft := VBoxContainer.new()
	cleft.custom_minimum_size = Vector2(154.0, 0.0)
	cleft.add_theme_constant_override("separation", 4)
	crow.add_child(cleft)
	var b_pip := Button.new()
	b_pip.text = I18nScript.t("Eyedropper")
	b_pip.focus_mode = Control.FOCUS_NONE
	b_pip.pressed.connect(_pipette_start)
	cleft.add_child(b_pip)
	_hex_edit = LineEdit.new()
	_hex_edit.max_length = 9
	_hex_edit.text = _sel_color.to_html(false)
	_hex_edit.text_submitted.connect(func(s: String):
		var nc := Color.from_string(s.strip_edges(), _sel_color)
		_color_set(Color(nc.r, nc.g, nc.b, _sel_color.a))
	)
	cleft.add_child(_hex_edit)
	var rl := Label.new()
	rl.text = I18nScript.t("Recent:")
	rl.add_theme_font_size_override("font_size", 12)
	rl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	cleft.add_child(rl)
	_recent_box = GridContainer.new()
	_recent_box.columns = 4
	_recent_box.add_theme_constant_override("h_separation", 4)
	_recent_box.add_theme_constant_override("v_separation", 4)
	cleft.add_child(_recent_box)
	var tx_lbl := Label.new()
	tx_lbl.text = I18nScript.t("Texture:")
	tx_lbl.add_theme_font_size_override("font_size", 12)
	tx_lbl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	cleft.add_child(tx_lbl)
	var tex_ob := OptionButton.new()
	tex_ob.focus_mode = Control.FOCUS_NONE
	var sel_ui_idx := 1
	for ui_i in range(IO.UI_TEX_OPTIONS.size()):
		var opt_d: Dictionary = IO.UI_TEX_OPTIONS[ui_i]
		var tid := int(opt_d["id"])
		tex_ob.add_item(str(opt_d["name"]), tid)
		if tid == _sel_tex:
			sel_ui_idx = ui_i
	tex_ob.select(sel_ui_idx)
	_tex_ob = tex_ob
	tex_ob.item_selected.connect(func(idx: int):
		_sel_tex = tex_ob.get_item_id(idx)
		if _selected.is_empty():
			if _tool == TOOL.BUILD:
				_rebuild_ghost()
		else:
			_tex_apply_selected()
	)
	cleft.add_child(tex_ob)
	cleft.add_child(HSeparator.new())
	var ltx_hdr := Label.new()
	ltx_hdr.text = I18nScript.t("Texture (library):")
	ltx_hdr.add_theme_font_size_override("font_size", 11)
	ltx_hdr.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	cleft.add_child(ltx_hdr)
	var ltx_row := HBoxContainer.new()
	ltx_row.add_theme_constant_override("separation", 6)
	var ltx_prev := TextureRect.new()
	ltx_prev.custom_minimum_size = Vector2(36.0, 36.0)
	ltx_prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ltx_prev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tex_obj_prev_rect = ltx_prev
	ltx_row.add_child(ltx_prev)
	var ltx_nm := Label.new()
	ltx_nm.text = I18nScript.t("None selected", &"ed_tex")
	ltx_nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ltx_nm.clip_text = true
	ltx_nm.add_theme_font_size_override("font_size", 11)
	_tex_obj_name_lbl = ltx_nm
	ltx_row.add_child(ltx_nm)
	cleft.add_child(ltx_row)
	var ltx_code := Label.new()
	ltx_code.text = ""
	ltx_code.visible = false
	ltx_code.clip_text = true
	ltx_code.add_theme_font_size_override("font_size", 10)
	ltx_code.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	_tex_obj_code_lbl = ltx_code
	cleft.add_child(ltx_code)
	var ltx_btns := HBoxContainer.new()
	ltx_btns.add_theme_constant_override("separation", 4)
	var b_ltx_pick := Button.new()
	b_ltx_pick.text = I18nScript.t("Library…")
	b_ltx_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ltx_pick.focus_mode = Control.FOCUS_NONE
	b_ltx_pick.add_theme_font_size_override("font_size", 11)
	b_ltx_pick.pressed.connect(func(): _open_tex_library_dialog("object"))
	ltx_btns.add_child(b_ltx_pick)
	var b_ltx_clr := Button.new()
	b_ltx_clr.text = "✕"
	b_ltx_clr.tooltip_text = I18nScript.t("Remove library texture")
	b_ltx_clr.focus_mode = Control.FOCUS_NONE
	b_ltx_clr.add_theme_font_size_override("font_size", 11)
	b_ltx_clr.pressed.connect(func(): _apply_lib_tex_to_selected("", -1.0, null, true))
	_tex_obj_clear_btn = b_ltx_clr
	ltx_btns.add_child(b_ltx_clr)
	cleft.add_child(ltx_btns)
	var ltx_sc_lbl := Label.new()
	ltx_sc_lbl.text = I18nScript.t("Scale: 0.50")
	ltx_sc_lbl.add_theme_font_size_override("font_size", 11)
	ltx_sc_lbl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	_tex_obj_scale_lbl = ltx_sc_lbl
	cleft.add_child(ltx_sc_lbl)
	var ltx_sc_sl := HSlider.new()
	ltx_sc_sl.min_value = 0.05
	ltx_sc_sl.max_value = 4.0
	ltx_sc_sl.step = 0.05
	ltx_sc_sl.value = _sel_tex_scale
	ltx_sc_sl.focus_mode = Control.FOCUS_NONE
	ltx_sc_sl.value_changed.connect(func(v: float):
		if _tex_ui_syncing:
			return
		_sel_tex_scale = v
		if _tex_obj_scale_lbl:
			_tex_obj_scale_lbl.text = I18nScript.t("Scale: %.2f") % v
		if not _sel_tex_id.is_empty():
			var need_undo := (not _tex_scale_undo_pushed) and (not _selected.is_empty())
			if need_undo:
				_tex_scale_undo_pushed = true
			_apply_lib_tex_to_selected(_sel_tex_id, v, null, need_undo)
	)
	ltx_sc_sl.drag_ended.connect(func(_c: bool):
		_tex_scale_undo_pushed = false
	)
	_tex_obj_scale_sl = ltx_sc_sl
	cleft.add_child(ltx_sc_sl)
	var ltx_rot_lbl := Label.new()
	ltx_rot_lbl.text = I18nScript.t("Rotation: %d°") % int(round(_sel_tex_rot))
	ltx_rot_lbl.add_theme_font_size_override("font_size", 11)
	ltx_rot_lbl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	_tex_obj_rot_lbl = ltx_rot_lbl
	cleft.add_child(ltx_rot_lbl)
	var ltx_rot_sl := HSlider.new()
	ltx_rot_sl.min_value = 0.0
	ltx_rot_sl.max_value = 360.0
	ltx_rot_sl.step = 5.0
	ltx_rot_sl.value = _sel_tex_rot
	ltx_rot_sl.focus_mode = Control.FOCUS_NONE
	ltx_rot_sl.value_changed.connect(func(v: float):
		if _tex_ui_syncing:
			return
		_sel_tex_rot = v
		if _tex_obj_rot_lbl:
			_tex_obj_rot_lbl.text = I18nScript.t("Rotation: %d°") % int(round(v))
		if not _sel_tex_id.is_empty():
			var need_undo := (not _tex_rot_undo_pushed) and (not _selected.is_empty())
			if need_undo:
				_tex_rot_undo_pushed = true
			_apply_lib_tex_to_selected(_sel_tex_id, _sel_tex_scale, null, need_undo, null, v)
	)
	ltx_rot_sl.drag_ended.connect(func(_c: bool):
		_tex_rot_undo_pushed = false
	)
	_tex_obj_rot_sl = ltx_rot_sl
	cleft.add_child(ltx_rot_sl)
	var ltx_tint := CheckBox.new()
	ltx_tint.text = I18nScript.t("Tint with color")
	ltx_tint.button_pressed = _sel_tex_tint
	ltx_tint.focus_mode = Control.FOCUS_NONE
	ltx_tint.add_theme_font_size_override("font_size", 11)
	ltx_tint.toggled.connect(func(on: bool):
		if _tex_ui_syncing:
			return
		_sel_tex_tint = on
		if not _sel_tex_id.is_empty():
			_apply_lib_tex_to_selected(_sel_tex_id, _sel_tex_scale, on, true)
	)
	_tex_obj_tint_chk = ltx_tint
	cleft.add_child(ltx_tint)
	var ltx_rand := CheckBox.new()
	ltx_rand.text = I18nScript.t("Randomize tiling")
	ltx_rand.tooltip_text = I18nScript.t("Randomize cell rotation and offset to hide tiling seams")
	ltx_rand.button_pressed = _sel_tex_random
	ltx_rand.focus_mode = Control.FOCUS_NONE
	ltx_rand.add_theme_font_size_override("font_size", 11)
	ltx_rand.toggled.connect(func(on: bool):
		if _tex_ui_syncing:
			return
		_sel_tex_random = on
		if not _sel_tex_id.is_empty():
			_apply_lib_tex_to_selected(_sel_tex_id, _sel_tex_scale, _sel_tex_tint, true, on)
	)
	_tex_obj_rand_chk = ltx_rand
	cleft.add_child(ltx_rand)
	var ltx_ovr := CheckButton.new()
	ltx_ovr.text = I18nScript.t("Over paint")
	ltx_ovr.tooltip_text = I18nScript.t("Allow applying library textures over or instead of paint/photos on painted objects and templates")
	ltx_ovr.button_pressed = _tex_allow_override_paint
	ltx_ovr.focus_mode = Control.FOCUS_NONE
	ltx_ovr.add_theme_font_size_override("font_size", 11)
	ltx_ovr.toggled.connect(func(on: bool):
		if _tex_ui_syncing:
			return
		_set_tex_override_paint(on)
	)
	_tex_obj_ovr_paint_chk = ltx_ovr
	cleft.add_child(ltx_ovr)
	_sync_obj_tex_panel()
	cleft.add_child(HSeparator.new())
	_glass_chk = CheckButton.new()
	_glass_chk.text = I18nScript.t("Glass")
	_glass_chk.button_pressed = _sel_glass
	_glass_chk.focus_mode = Control.FOCUS_NONE
	_glass_chk.add_theme_font_size_override("font_size", 12)
	_glass_chk.tooltip_text = I18nScript.t("Turn shape or selected objects into glass (translucent, solid, cannot be painted in Paint Shop)")
	_glass_chk.toggled.connect(func(on: bool):
		if _glass_ui_syncing:
			return
		_glass_set(on, true)
	)
	cleft.add_child(_glass_chk)
	_glass_row = VBoxContainer.new()
	_glass_row.visible = false
	_glass_row.add_theme_constant_override("separation", 3)
	_glass_val_lbl = Label.new()
	_glass_val_lbl.text = I18nScript.t("Opacity: 65%")
	_glass_val_lbl.add_theme_font_size_override("font_size", 11)
	_glass_val_lbl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	_glass_row.add_child(_glass_val_lbl)
	_glass_sl = HSlider.new()
	_glass_sl.min_value = 5.0
	_glass_sl.max_value = 95.0
	_glass_sl.step = 1.0
	_glass_sl.value = 65.0
	_glass_sl.focus_mode = Control.FOCUS_NONE
	_glass_sl.tooltip_text = I18nScript.t("Glass opacity: 5–95%. Cannot be completely invisible")
	_glass_sl.value_changed.connect(func(v: float):
		if _glass_ui_syncing:
			return
		if _glass_val_lbl != null:
			_glass_val_lbl.text = I18nScript.t("Opacity: %d%%") % int(round(v))
		if _sel_glass:
			var new_a := clampf(1.0 - v / 100.0, GLASS_A_MIN, GLASS_A_MAX)
			_color_set(Color(_sel_color.r, _sel_color.g, _sel_color.b, new_a))
			if not _selected.is_empty():
				var need_undo := not _glass_sl_undo_pushed
				if need_undo:
					_glass_sl_undo_pushed = true
				_glass_apply_selected(true, new_a, need_undo)
	)
	_glass_sl.drag_ended.connect(func(_c: bool):
		_glass_sl_undo_pushed = false
	)
	_glass_row.add_child(_glass_sl)
	var gp_row := HBoxContainer.new()
	gp_row.add_theme_constant_override("separation", 4)
	_glass_preset_btns.clear()
	for pct in [25, 50, 75]:
		var pb_g := Button.new()
		pb_g.text = "%d%%" % pct
		pb_g.theme_type_variation = &"ButtonSecondary"
		pb_g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb_g.focus_mode = Control.FOCUS_NONE
		pb_g.add_theme_font_size_override("font_size", 11)
		pb_g.set_meta("glass_pct", pct)
		pb_g.pressed.connect(func():
			var target_a := clampf(1.0 - float(pct) / 100.0, GLASS_A_MIN, GLASS_A_MAX)
			if not _sel_glass:
				_glass_set(true, false)
			_color_set(Color(_sel_color.r, _sel_color.g, _sel_color.b, target_a))
			_glass_sync()
			if not _selected.is_empty():
				_glass_apply_selected(true, target_a, true)
		)
		gp_row.add_child(pb_g)
		_glass_preset_btns.append(pb_g)
	_glass_row.add_child(gp_row)
	cleft.add_child(_glass_row)
	_picker = ColorPicker.new()
	_picker.color = _sel_color
	_picker.edit_alpha = true
	_picker.add_theme_constant_override("sv_width", 140)
	_picker.add_theme_constant_override("sv_height", 140)
	_picker.add_theme_constant_override("h_width", 18)
	_picker.color_changed.connect(func(c: Color):
		if _sel_glass:
			c.a = clampf(c.a, GLASS_A_MIN, GLASS_A_MAX)
			_picker.color = c
		_sel_color = c
		_glass_sync()
		if _hex_edit:
			_hex_edit.text = c.to_html(false)
		_rebuild_ghost()
	)
	crow.add_child(_picker)
	_refresh_recent()
	_color_mode_apply()
	apply_color_fold.call()


	# Слои (L)
	var lv := _make_window(cl, I18nScript.t("LAYERS"), 420.0, true)
	_layers_win = lv.get_parent() as Control
	_layers_win.offset_top = 64.0
	_layers_win.offset_right = -10.0
	_layers_btn = Button.new()
	_layers_btn.name = "BtnLayersTop"
	_layers_btn.text = I18nScript.t("Layers (L) ▸")
	_layers_btn.theme_type_variation = &"ButtonSecondary"
	_ed_apply_theme(_layers_btn)
	_layers_btn.custom_minimum_size = Vector2(124.0, 44.0)
	_layers_btn.focus_mode = Control.FOCUS_NONE
	_layers_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_layers_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_layers_btn.offset_top = 10.0
	_layers_btn.offset_right = -10.0
	_layers_btn.pressed.connect(func(): _set_ui(UI.NONE if _ui_mode == UI.LAYERS else UI.LAYERS))
	cl.add_child(_layers_btn)

	_opt_suggest_btn = Button.new()
	_opt_suggest_btn.text = I18nScript.t("Bake for +FPS")
	UIIcons.set_button_icon(_opt_suggest_btn, "bulb", 14)
	_opt_suggest_btn.focus_mode = Control.FOCUS_NONE
	_opt_suggest_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_opt_suggest_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_opt_suggest_btn.offset_top = 10.0
	_opt_suggest_btn.offset_right = -142.0
	_opt_suggest_btn.custom_minimum_size = Vector2(0.0, 44.0)
	_opt_suggest_btn.visible = false
	_ed_apply_theme(_opt_suggest_btn)
	_opt_suggest_btn.add_theme_stylebox_override("normal", _ed_btn_sb(Color(0.18, 0.14, 0.04, 0.94), UITokens.STATE_WARNING, 6.0, 12.0, 6.0))
	_opt_suggest_btn.add_theme_color_override("font_color", UITokens.STATE_WARNING)
	_opt_suggest_btn.pressed.connect(func():
		_bake_sel()
		_update_bake_suggestion()
	)
	cl.add_child(_opt_suggest_btn)
	var lbar := HBoxContainer.new()
	lv.add_child(lbar)
	var b_grp := Button.new()
	b_grp.text = I18nScript.t("Group (Ctrl+G)")
	b_grp.focus_mode = Control.FOCUS_NONE
	b_grp.pressed.connect(_group_sel)
	lbar.add_child(b_grp)
	var b_ungrp := Button.new()
	b_ungrp.text = I18nScript.t("Ungroup")
	b_ungrp.focus_mode = Control.FOCUS_NONE
	b_ungrp.pressed.connect(_ungroup_sel)
	lbar.add_child(b_ungrp)
	var b_fold := Button.new()
	b_fold.text = I18nScript.t("Collapse all")
	b_fold.focus_mode = Control.FOCUS_NONE
	b_fold.pressed.connect(_layers_toggle_all)
	lbar.add_child(b_fold)
	var b_find := Button.new()
	b_find.text = I18nScript.t("Reveal selected in layers")
	b_find.focus_mode = Control.FOCUS_NONE
	b_find.pressed.connect(_layers_find_sel)
	lv.add_child(b_find)
	var lsc := ScrollContainer.new()
	lsc.custom_minimum_size = Vector2(0.0, 440.0)
	lv.add_child(lsc)
	_layers_sc = lsc
	_layers_box = VBoxContainer.new()
	_layers_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lsc.add_child(_layers_box)

	# Меню (Esc)
	var mv := _make_window(cl, I18nScript.t("EDITOR MENU"), 688.0, false)
	mv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_vb = mv
	_menu = mv.get_parent() as Control
	_menu.name = "EditorMenuWin"
	_menu_tab_grid = GridContainer.new()
	_menu_tab_grid.columns = 6
	_menu_tab_grid.add_theme_constant_override("h_separation", 4)
	_menu_tab_grid.add_theme_constant_override("v_separation", 4)
	mv.add_child(_menu_tab_grid)
	_menu_tab_btns.clear()
	_menu_dock_hint = Label.new()
	_menu_dock_hint.text = I18nScript.t("RMB + WASD on right — look around")
	_menu_dock_hint.theme_type_variation = &"LabelCaption"
	_menu_dock_hint.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	_menu_dock_hint.visible = false
	mv.add_child(_menu_dock_hint)
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(688.0, 390.0)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tabs_visible = false
	tabs.focus_mode = Control.FOCUS_NONE
	var tabs_panel_sb := _ed_panel_sb(false, false, 4.0, 4.0, 6.0, 0.45)
	tabs_panel_sb.fill_color = Color(0.055, 0.058, 0.068, 0.45)
	tabs_panel_sb.border_width = 1.0
	tabs_panel_sb.shadow_enabled = false
	tabs.add_theme_stylebox_override("panel", tabs_panel_sb)
	mv.add_child(tabs)
	_menu_tabs = tabs
	var tab_titles := [I18nScript.t("Map"), I18nScript.t("Arena"), I18nScript.t("Settings"), I18nScript.t("Controls"), I18nScript.t("History"), I18nScript.t("Help")]
	for t_i in range(tab_titles.size()):
		var tb_m := Button.new()
		tb_m.text = tab_titles[t_i]
		tb_m.focus_mode = Control.FOCUS_NONE
		tb_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb_m.theme_type_variation = &"ButtonPrimary" if t_i == 0 else &"ButtonSecondary"
		var cap_i: int = t_i
		tb_m.pressed.connect(func():
			tabs.current_tab = cap_i
		)
		_menu_tab_grid.add_child(tb_m)
		_menu_tab_btns.append(tb_m)
	tabs.tab_changed.connect(func(_idx: int):
		_menu_apply_layout()
	)

	var make_tab_scroll := func(tab_title: String, allow_h_scroll: bool = false) -> VBoxContainer:
		var _mt_sc := ScrollContainer.new()
		_mt_sc.name = tab_title
		_mt_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if allow_h_scroll else ScrollContainer.SCROLL_MODE_DISABLED
		_mt_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mt_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tabs.add_child(_mt_sc)
		var _mt_mc := MarginContainer.new()
		_mt_mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mt_mc.add_theme_constant_override("margin_left", 6)
		_mt_mc.add_theme_constant_override("margin_right", 8)
		_mt_mc.add_theme_constant_override("margin_top", 8)
		_mt_mc.add_theme_constant_override("margin_bottom", 8)
		_mt_sc.add_child(_mt_mc)
		var _mt_vb := VBoxContainer.new()
		_mt_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mt_vb.add_theme_constant_override("separation", 8)
		_mt_mc.add_child(_mt_vb)
		return _mt_vb

	# --- Вкладка 1: Карта ---
	var t_main: VBoxContainer = make_tab_scroll.call(I18nScript.t("Map"), false)
	var card_load: VBoxContainer = _make_menu_card(t_main, I18nScript.t("Map load"), "CardMapLoad")
	_opt_load_build(card_load)

	var card_pass: VBoxContainer = _make_menu_card(t_main, I18nScript.t("Map info"), "CardMapPassport")

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	var lbl_nm := Label.new()
	lbl_nm.text = I18nScript.t("Name:")
	lbl_nm.custom_minimum_size = Vector2(90.0, 0.0)
	name_row.add_child(lbl_nm)
	_name_edit = LineEdit.new()
	_name_edit.text = str(_data["name"])
	_name_edit.max_length = 32
	_name_edit.placeholder_text = I18nScript.t("Map name")
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(t: String):
		if _foreign_locked:
			_name_edit.text = str(_data["name"])
			return
		if t.strip_edges() != "":
			_data["name"] = t.strip_edges()
			_mark_dirty()
	)
	name_row.add_child(_name_edit)
	var b_desc := Button.new()
	b_desc.text = I18nScript.t("Description")
	b_desc.theme_type_variation = &"ButtonSecondary"
	b_desc.focus_mode = Control.FOCUS_NONE
	b_desc.pressed.connect(func(): _set_ui(UI.DESC))
	name_row.add_child(b_desc)
	card_pass.add_child(name_row)

	var author_row := HBoxContainer.new()
	author_row.add_theme_constant_override("separation", 8)
	var author := Label.new()
	author.text = I18nScript.t("Author: ") + str(_data["creator"])
	author.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	author_row.add_child(author)
	var b_cp_id := Button.new()
	b_cp_id.text = I18nScript.t("Author ID")
	b_cp_id.tooltip_text = I18nScript.t("Copy Author ID")
	b_cp_id.theme_type_variation = &"ButtonSecondary"
	b_cp_id.focus_mode = Control.FOCUS_NONE
	b_cp_id.pressed.connect(func():
		var aid := str(_data.get("_author_id", ""))
		if aid.is_empty():
			aid = AuthorCrypto.get_my_author_id()
		var formatted := AuthorCrypto.format_code(aid)
		DisplayServer.clipboard_set(formatted)
		_say(I18nScript.t("Author ID copied: ") + formatted)
	)
	author_row.add_child(b_cp_id)
	var b_cp_code := Button.new()
	b_cp_code.text = I18nScript.t("Map code")
	b_cp_code.tooltip_text = I18nScript.t("Copy map code")
	b_cp_code.theme_type_variation = &"ButtonSecondary"
	b_cp_code.focus_mode = Control.FOCUS_NONE
	b_cp_code.pressed.connect(func():
		var code := IO.get_map_code(_data)
		if code.is_empty():
			_say(I18nScript.t("Map code will appear after saving"))
			return
		DisplayServer.clipboard_set(code)
		_say(I18nScript.t("Map code copied: ") + code)
	)
	author_row.add_child(b_cp_code)
	card_pass.add_child(author_row)

	var card_prot: VBoxContainer = _make_menu_card(t_main, I18nScript.t("Signature & protection"), "CardMapProtect")
	_protect_chk = CheckBox.new()
	_protect_chk.text = I18nScript.t("Protect map with author signature")
	_protect_chk.focus_mode = Control.FOCUS_NONE
	_protect_chk.toggled.connect(func(pressed: bool):
		if _foreign_locked:
			_protect_chk.set_pressed_no_signal(bool(_data.get("protected", false)))
			return
		_data["protected"] = pressed
		_save_sync_compile()
		var reloaded := IO.read_map(_path)
		if not reloaded.is_empty():
			_data["_sig_status"] = reloaded.get("_sig_status", AuthorCrypto.SIG_UNSIGNED)
			_data["_author_id"] = reloaded.get("_author_id", "")
			_data["_content_sha"] = reloaded.get("_content_sha", "")
		_refresh_protect_ui()
	)
	card_prot.add_child(_protect_chk)
	_protect_info = Label.new()
	_protect_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_protect_info.theme_type_variation = &"LabelCaption"
	card_prot.add_child(_protect_info)
	_copy_btn = Button.new()
	_copy_btn.text = I18nScript.t("Save as my own copy (strip author signature)")
	_copy_btn.theme_type_variation = &"ButtonSecondary"
	_copy_btn.focus_mode = Control.FOCUS_NONE
	_copy_btn.pressed.connect(_save_as_own_copy)
	card_prot.add_child(_copy_btn)
	_refresh_protect_ui()

	_confirm = Control.new()
	_confirm.visible = false
	mv.add_child(_confirm)

	# --- Вкладка 2: Арена ---
	var t_arena: VBoxContainer = make_tab_scroll.call(I18nScript.t("Arena"))
	var cur_wm: String = IO.get_world_mode(_data)

	var box_open_cfg := VBoxContainer.new()
	box_open_cfg.add_theme_constant_override("separation", 6)
	box_open_cfg.visible = (cur_wm == IO.WORLD_MODE_OPEN)
	t_arena.add_child(box_open_cfg)

	var box_arena_cfg := VBoxContainer.new()
	box_arena_cfg.add_theme_constant_override("separation", 6)
	box_arena_cfg.visible = (cur_wm == IO.WORLD_MODE_ARENA)
	t_arena.add_child(box_arena_cfg)

	var sec_bounds: VBoxContainer = _make_menu_section(
		box_open_cfg,
		I18nScript.t("Zone bounds"),
		true,
		I18nScript.t("Move zone in 3D (V) or resize with frame (F6). Deform and sculpt are disabled for zones."),
		"SectionArenaBounds"
	)

	var btn_center_cam := Button.new()
	btn_center_cam.text = I18nScript.t("To map center (0, 0)")
	btn_center_cam.theme_type_variation = &"ButtonSecondary"
	btn_center_cam.focus_mode = Control.FOCUS_NONE
	btn_center_cam.pressed.connect(func(): _center_editor_camera())
	sec_bounds.add_child(btn_center_cam)

	var is_duel_open: bool = (IO.get_map_type(_data) == IO.MAP_TYPE_DUEL)
	_bounds_duel_btn_wall = null
	_bounds_duel_btn_shrink = null
	_bounds_duel_shrink_box = null
	_bounds_shrink_r0_sl = null
	_bounds_shrink_r0_sp = null
	_bounds_shrink_rmin_sl = null
	_bounds_shrink_rmin_sp = null
	_bounds_shrink_pos_spins = []
	if is_duel_open:
		var dm_lbl := Label.new()
		dm_lbl.text = I18nScript.t("Duel zone type:")
		dm_lbl.theme_type_variation = &"LabelCaption"
		sec_bounds.add_child(dm_lbl)

		var dm_hb := HBoxContainer.new()
		dm_hb.add_theme_constant_override("separation", 6)
		sec_bounds.add_child(dm_hb)

		_bounds_duel_btn_wall = Button.new()
		_bounds_duel_btn_wall.text = I18nScript.t("Wall zone")
		_bounds_duel_btn_wall.theme_type_variation = &"ButtonSecondary"
		_bounds_duel_btn_wall.focus_mode = Control.FOCUS_NONE
		_bounds_duel_btn_wall.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bounds_duel_btn_wall.pressed.connect(func(): _set_bounds_duel_mode(IO.DUEL_ZONE_MODE_WALL))
		dm_hb.add_child(_bounds_duel_btn_wall)

		_bounds_duel_btn_shrink = Button.new()
		_bounds_duel_btn_shrink.text = I18nScript.t("Shrinking sphere")
		_bounds_duel_btn_shrink.theme_type_variation = &"ButtonSecondary"
		_bounds_duel_btn_shrink.focus_mode = Control.FOCUS_NONE
		_bounds_duel_btn_shrink.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bounds_duel_btn_shrink.pressed.connect(func(): _set_bounds_duel_mode(IO.DUEL_ZONE_MODE_SHRINK))
		dm_hb.add_child(_bounds_duel_btn_shrink)

		_bounds_duel_shrink_box = VBoxContainer.new()
		_bounds_duel_shrink_box.add_theme_constant_override("separation", 6)
		sec_bounds.add_child(_bounds_duel_shrink_box)

		var shrink_3d_hb := HBoxContainer.new()
		shrink_3d_hb.add_theme_constant_override("separation", 6)
		_bounds_duel_shrink_box.add_child(shrink_3d_hb)

		var btn_sel_shrink := Button.new()
		btn_sel_shrink.text = I18nScript.t("Select in 3D")
		btn_sel_shrink.theme_type_variation = &"ButtonPrimary"
		btn_sel_shrink.focus_mode = Control.FOCUS_NONE
		btn_sel_shrink.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_sel_shrink.pressed.connect(func(): _select_map_bounds(false))
		shrink_3d_hb.add_child(btn_sel_shrink)

		var btn_scale_shrink := Button.new()
		btn_scale_shrink.text = I18nScript.t("Frame (F6)")
		btn_scale_shrink.theme_type_variation = &"ButtonSecondary"
		btn_scale_shrink.focus_mode = Control.FOCUS_NONE
		btn_scale_shrink.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_scale_shrink.pressed.connect(func(): _select_map_bounds(true))
		shrink_3d_hb.add_child(btn_scale_shrink)

		var shrink_presets_hb := HBoxContainer.new()
		shrink_presets_hb.add_theme_constant_override("separation", 6)
		_bounds_duel_shrink_box.add_child(shrink_presets_hb)
		for sr_def in [[I18nScript.t("50m"), 50.0], [I18nScript.t("80m"), 80.0], [I18nScript.t("150m"), 150.0], [I18nScript.t("300m"), 300.0]]:
			var spb := Button.new()
			spb.text = sr_def[0]
			spb.theme_type_variation = &"ButtonSecondary"
			spb.focus_mode = Control.FOCUS_NONE
			spb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var sr_val: float = sr_def[1]
			spb.pressed.connect(func(): _apply_bounds_shrink_preset(sr_val))
			shrink_presets_hb.add_child(spb)

		var make_shrink_row := func(caption: String, min_v: float, max_v: float, cur_v: float, is_r0: bool) -> Array:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 6)
			var l := Label.new()
			l.text = caption
			l.custom_minimum_size = Vector2(106.0, 0.0)
			hb.add_child(l)
			var sl := HSlider.new()
			sl.min_value = min_v
			sl.max_value = max_v
			sl.step = 1.0
			sl.value = cur_v
			sl.focus_mode = Control.FOCUS_NONE
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sl.custom_minimum_size = Vector2(70.0, 20.0)
			hb.add_child(sl)
			var sp := SpinBox.new()
			sp.min_value = min_v
			sp.max_value = max_v
			sp.step = 1.0
			sp.value = cur_v
			sp.suffix = I18nScript.t(" m")
			sp.custom_minimum_size = Vector2(82.0, 0.0)
			sp.get_line_edit().text_submitted.connect(func(_t: String): sp.release_focus())
			hb.add_child(sp)
			sl.drag_started.connect(func():
				_bounds_slider_undo_active = true
				_opt2_undo_begin([])
			)
			sl.drag_ended.connect(func(_changed: bool):
				if _bounds_slider_undo_active:
					_bounds_slider_undo_active = false
					_opt2_undo_commit(I18nScript.t("Starting sphere radius") if is_r0 else I18nScript.t("Minimum sphere radius"))
			)
			sl.value_changed.connect(func(v: float):
				if _bounds_ui_syncing:
					return
				sp.set_value_no_signal(v)
				if is_r0:
					_set_bounds_shrink_r0(v, not _bounds_slider_undo_active)
				else:
					_set_bounds_shrink_rmin(v, not _bounds_slider_undo_active)
			)
			sp.value_changed.connect(func(v: float):
				if _bounds_ui_syncing:
					return
				sl.set_value_no_signal(v)
				if is_r0:
					_set_bounds_shrink_r0(v, true)
				else:
					_set_bounds_shrink_rmin(v, true)
			)
			_bounds_duel_shrink_box.add_child(hb)
			return [sl, sp]

		var cur_shr_init: Dictionary = IO.get_bounds(_data)
		var init_r0: float = float(cur_shr_init.get("shrink_r0", IO.DUEL_SHRINK_R0_DEFAULT))
		var init_rmin: float = float(cur_shr_init.get("shrink_r_min", 0.0))
		var r0_pair: Array = make_shrink_row.call(I18nScript.t("Start radius (R0):"), IO.DUEL_SHRINK_R0_MIN, IO.DUEL_SHRINK_R0_MAX, init_r0, true)
		_bounds_shrink_r0_sl = r0_pair[0]
		_bounds_shrink_r0_sp = r0_pair[1]
		var rmin_pair: Array = make_shrink_row.call(I18nScript.t("End radius (R min):"), 0.0, IO.DUEL_SHRINK_R0_MAX, init_rmin, false)
		_bounds_shrink_rmin_sl = rmin_pair[0]
		_bounds_shrink_rmin_sp = rmin_pair[1]

		var sh_pos_vb := VBoxContainer.new()
		sh_pos_vb.add_theme_constant_override("separation", 4)
		_bounds_duel_shrink_box.add_child(sh_pos_vb)
		var sh_pos_hdr := HBoxContainer.new()
		sh_pos_hdr.add_theme_constant_override("separation", 6)
		sh_pos_vb.add_child(sh_pos_hdr)
		var sh_pos_lbl := Label.new()
		sh_pos_lbl.text = I18nScript.t("Center (m):")
		sh_pos_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh_pos_hdr.add_child(sh_pos_lbl)
		var btn_reset_sh_pos := Button.new()
		btn_reset_sh_pos.text = I18nScript.t("Reset")
		btn_reset_sh_pos.tooltip_text = I18nScript.t("Reset sphere center to (0, 20, 0)")
		btn_reset_sh_pos.theme_type_variation = &"ButtonSecondary"
		btn_reset_sh_pos.focus_mode = Control.FOCUS_NONE
		btn_reset_sh_pos.pressed.connect(func(): _reset_bounds_shrink_center())
		sh_pos_hdr.add_child(btn_reset_sh_pos)
		var sh_pos_hb := HBoxContainer.new()
		sh_pos_hb.add_theme_constant_override("separation", 4)
		sh_pos_vb.add_child(sh_pos_hb)
		_bounds_shrink_pos_spins = []
		var cur_sh_pos: Array = cur_shr_init.get("pos", [0.0, 20.0, 0.0])
		var sh_ax_prefixes := ["X:", "Y:", "Z:"]
		for ax_sp in range(3):
			var spsp := SpinBox.new()
			spsp.min_value = -10000.0
			spsp.max_value = 10000.0
			spsp.step = 1.0
			spsp.prefix = sh_ax_prefixes[ax_sp]
			spsp.value = float(cur_sh_pos[ax_sp]) if cur_sh_pos.size() >= 3 else 0.0
			spsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spsp.custom_minimum_size = Vector2(64.0, 0.0)
			spsp.get_line_edit().text_submitted.connect(func(_t: String): spsp.release_focus())
			var ax_idx_sp: int = ax_sp
			spsp.value_changed.connect(func(v: float):
				if _bounds_ui_syncing:
					return
				_set_bounds_pos_axis(ax_idx_sp, v, true)
			)
			sh_pos_hb.add_child(spsp)
			_bounds_shrink_pos_spins.append(spsp)

	_bounds_wall_cfg_box = VBoxContainer.new()
	_bounds_wall_cfg_box.add_theme_constant_override("separation", 6)
	sec_bounds.add_child(_bounds_wall_cfg_box)

	var cur_b: Dictionary = IO.get_bounds(_data)
	var cur_bsz: Array = cur_b.get("size", [IO.DEFAULT_OPEN_BOUNDS_SIZE.x, IO.DEFAULT_OPEN_BOUNDS_SIZE.y, IO.DEFAULT_OPEN_BOUNDS_SIZE.z])

	_bounds_chk_enabled = CheckBox.new()
	_bounds_chk_enabled.text = I18nScript.t("Zone bounds (plasma walls)")
	_bounds_chk_enabled.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bounds_chk_enabled.button_pressed = bool(cur_b.get("enabled", true))
	_bounds_chk_enabled.focus_mode = Control.FOCUS_NONE
	_bounds_wall_cfg_box.add_child(_bounds_chk_enabled)

	_bounds_controls_box = VBoxContainer.new()
	_bounds_controls_box.add_theme_constant_override("separation", 6)
	_bounds_wall_cfg_box.add_child(_bounds_controls_box)

	_bounds_chk_enabled.toggled.connect(func(on: bool):
		if _bounds_ui_syncing:
			return
		_set_bounds_enabled(on)
	)

	var sel3d_hb := HBoxContainer.new()
	sel3d_hb.add_theme_constant_override("separation", 6)
	_bounds_controls_box.add_child(sel3d_hb)

	var btn_sel_bounds := Button.new()
	btn_sel_bounds.text = I18nScript.t("Select in 3D")
	btn_sel_bounds.theme_type_variation = &"ButtonPrimary"
	btn_sel_bounds.focus_mode = Control.FOCUS_NONE
	btn_sel_bounds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_sel_bounds.pressed.connect(func(): _select_map_bounds(false))
	sel3d_hb.add_child(btn_sel_bounds)

	var btn_scale_bounds := Button.new()
	btn_scale_bounds.text = I18nScript.t("Frame (F6)")
	btn_scale_bounds.theme_type_variation = &"ButtonSecondary"
	btn_scale_bounds.focus_mode = Control.FOCUS_NONE
	btn_scale_bounds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_scale_bounds.pressed.connect(func(): _select_map_bounds(true))
	sel3d_hb.add_child(btn_scale_bounds)

	var shape_lbl := Label.new()
	shape_lbl.text = I18nScript.t("Zone shape:")
	shape_lbl.theme_type_variation = &"LabelCaption"
	_bounds_controls_box.add_child(shape_lbl)

	var shape_hb := HBoxContainer.new()
	shape_hb.add_theme_constant_override("separation", 6)
	_bounds_controls_box.add_child(shape_hb)
	_bounds_shape_btns.clear()
	for sh_def in [
		[IO.BOUNDS_SHAPE_BOX, I18nScript.t("Box", &"bounds_box")],
		[IO.BOUNDS_SHAPE_SPHERE, I18nScript.t("Sphere")],
		[IO.BOUNDS_SHAPE_CYLINDER, I18nScript.t("Cylinder")],
	]:
		var sh_id: String = sh_def[0]
		var sh_btn := Button.new()
		sh_btn.text = sh_def[1]
		sh_btn.theme_type_variation = &"ButtonSecondary"
		sh_btn.focus_mode = Control.FOCUS_NONE
		sh_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh_btn.pressed.connect(func(): _set_bounds_shape(sh_id))
		shape_hb.add_child(sh_btn)
		_bounds_shape_btns[sh_id] = sh_btn

	_bounds_shape_hint_lbl = Label.new()
	_bounds_shape_hint_lbl.theme_type_variation = &"LabelCaption"
	_bounds_shape_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bounds_controls_box.add_child(_bounds_shape_hint_lbl)

	var ob_presets_hb := GridContainer.new()
	ob_presets_hb.columns = 3
	ob_presets_hb.add_theme_constant_override("h_separation", 4)
	ob_presets_hb.add_theme_constant_override("v_separation", 4)
	_bounds_controls_box.add_child(ob_presets_hb)
	for opd in [
		[I18nScript.t("100m"), Vector3(100.0, 100.0, 100.0)],
		[I18nScript.t("300m"), Vector3(300.0, 250.0, 300.0)],
		[I18nScript.t("600m"), Vector3(600.0, 250.0, 600.0)],
		[I18nScript.t("1000m"), Vector3(1000.0, 250.0, 1000.0)],
		[I18nScript.t("2000m"), Vector3(2000.0, 250.0, 2000.0)],
	]:
		var opb := Button.new()
		opb.text = opd[0]
		opb.theme_type_variation = &"ButtonSecondary"
		opb.focus_mode = Control.FOCUS_NONE
		opb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var osz: Vector3 = opd[1]
		opb.pressed.connect(func(): _apply_bounds_preset(osz))
		ob_presets_hb.add_child(opb)

	_bounds_size_sliders = [null, null, null]
	_bounds_size_spins = [null, null, null]
	var make_bounds_dim_row := func(parent: Control, ax_i: int, caption: String, min_v: float, max_v: float, cur_v: float) -> Control:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var l := Label.new()
		l.text = caption
		l.custom_minimum_size = Vector2(102.0, 0.0)
		hb.add_child(l)
		var sl := HSlider.new()
		sl.min_value = min_v
		sl.max_value = max_v
		sl.step = 1.0
		sl.value = cur_v
		sl.focus_mode = Control.FOCUS_NONE
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.custom_minimum_size = Vector2(70.0, 20.0)
		hb.add_child(sl)
		var sp := SpinBox.new()
		sp.min_value = min_v
		sp.max_value = max_v
		sp.step = 1.0
		sp.value = cur_v
		sp.suffix = I18nScript.t(" m")
		sp.custom_minimum_size = Vector2(82.0, 0.0)
		sp.get_line_edit().text_submitted.connect(func(_t: String): sp.release_focus())
		hb.add_child(sp)
		sl.drag_started.connect(func():
			_bounds_slider_undo_active = true
			_opt2_undo_begin([])
		)
		sl.drag_ended.connect(func(_changed: bool):
			if _bounds_slider_undo_active:
				_bounds_slider_undo_active = false
				_opt2_undo_commit(I18nScript.t("Zone size"))
		)
		sl.value_changed.connect(func(v: float):
			if _bounds_ui_syncing:
				return
			sp.set_value_no_signal(v)
			_set_bounds_dim(ax_i, v, not _bounds_slider_undo_active)
		)
		sp.value_changed.connect(func(v: float):
			if _bounds_ui_syncing:
				return
			sl.set_value_no_signal(v)
			_set_bounds_dim(ax_i, v, true)
		)
		_bounds_size_sliders[ax_i] = sl
		_bounds_size_spins[ax_i] = sp
		parent.add_child(hb)
		return hb

	make_bounds_dim_row.call(_bounds_controls_box, 0, I18nScript.t("Width (X):"), IO.BOUNDS_MIN_SIZE.x, IO.BOUNDS_MAX_SIZE.x, float(cur_bsz[0]))
	make_bounds_dim_row.call(_bounds_controls_box, 2, I18nScript.t("Length (Z):"), IO.BOUNDS_MIN_SIZE.z, IO.BOUNDS_MAX_SIZE.z, float(cur_bsz[2]))

	_bounds_chk_ceil = CheckBox.new()
	_bounds_chk_ceil.text = I18nScript.t("Plasma ceiling")
	_bounds_chk_ceil.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bounds_chk_ceil.button_pressed = bool(cur_b.get("ceiling", true))
	_bounds_chk_ceil.focus_mode = Control.FOCUS_NONE
	_bounds_controls_box.add_child(_bounds_chk_ceil)
	_bounds_chk_ceil.toggled.connect(func(on: bool):
		if _bounds_ui_syncing:
			return
		_set_bounds_ceiling(on)
	)

	_bounds_ceil_row = make_bounds_dim_row.call(_bounds_controls_box, 1, I18nScript.t("Height (Y):"), IO.BOUNDS_MIN_SIZE.y, IO.BOUNDS_MAX_SIZE.y, float(cur_bsz[1]))

	var pos_vb := VBoxContainer.new()
	pos_vb.add_theme_constant_override("separation", 4)
	_bounds_controls_box.add_child(pos_vb)
	var pos_hdr := HBoxContainer.new()
	pos_hdr.add_theme_constant_override("separation", 6)
	pos_vb.add_child(pos_hdr)
	var pos_lbl := Label.new()
	pos_lbl.text = I18nScript.t("Center (m):")
	pos_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pos_hdr.add_child(pos_lbl)
	var btn_reset_pos := Button.new()
	btn_reset_pos.text = I18nScript.t("Reset")
	btn_reset_pos.tooltip_text = I18nScript.t("Reset zone center to (0, height/2, 0)")
	btn_reset_pos.theme_type_variation = &"ButtonSecondary"
	btn_reset_pos.focus_mode = Control.FOCUS_NONE
	btn_reset_pos.pressed.connect(func(): _reset_bounds_center())
	pos_hdr.add_child(btn_reset_pos)
	var pos_hb := HBoxContainer.new()
	pos_hb.add_theme_constant_override("separation", 4)
	pos_vb.add_child(pos_hb)
	_bounds_pos_spins = []
	var cur_bpos: Array = cur_b.get("pos", [0.0, IO.DEFAULT_OPEN_BOUNDS_SIZE.y * 0.5, 0.0])
	var ax_prefixes := ["X:", "Y:", "Z:"]
	for ax_p in range(3):
		var psp := SpinBox.new()
		psp.min_value = -10000.0
		psp.max_value = 10000.0
		psp.step = 1.0
		psp.prefix = ax_prefixes[ax_p]
		psp.value = float(cur_bpos[ax_p]) if cur_bpos.size() >= 3 else 0.0
		psp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		psp.custom_minimum_size = Vector2(64.0, 0.0)
		psp.get_line_edit().text_submitted.connect(func(_t: String): psp.release_focus())
		var ax_idx_p: int = ax_p
		psp.value_changed.connect(func(v: float):
			if _bounds_ui_syncing:
				return
			_set_bounds_pos_axis(ax_idx_p, v, true)
		)
		pos_hb.add_child(psp)
		_bounds_pos_spins.append(psp)

	var rot_vb := VBoxContainer.new()
	rot_vb.add_theme_constant_override("separation", 4)
	_bounds_controls_box.add_child(rot_vb)
	var rot_hdr := HBoxContainer.new()
	rot_hdr.add_theme_constant_override("separation", 6)
	rot_vb.add_child(rot_hdr)
	var rot_lbl := Label.new()
	rot_lbl.text = I18nScript.t("Rotation (°):")
	rot_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rot_hdr.add_child(rot_lbl)
	var btn_reset_rot := Button.new()
	btn_reset_rot.text = I18nScript.t("Reset")
	btn_reset_rot.tooltip_text = I18nScript.t("Reset zone rotation angles to (0, 0, 0)")
	btn_reset_rot.theme_type_variation = &"ButtonSecondary"
	btn_reset_rot.focus_mode = Control.FOCUS_NONE
	btn_reset_rot.pressed.connect(func(): _reset_bounds_rot())
	rot_hdr.add_child(btn_reset_rot)
	var rot_hb := HBoxContainer.new()
	rot_hb.add_theme_constant_override("separation", 4)
	rot_vb.add_child(rot_hb)
	_bounds_rot_spins = []
	var cur_brot: Array = cur_b.get("rot", [0.0, 0.0, 0.0])
	for ax_r in range(3):
		var rsp := SpinBox.new()
		rsp.min_value = -180.0
		rsp.max_value = 180.0
		rsp.step = 1.0
		rsp.prefix = ax_prefixes[ax_r]
		rsp.value = float(cur_brot[ax_r]) if cur_brot.size() >= 3 else 0.0
		rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rsp.custom_minimum_size = Vector2(64.0, 0.0)
		rsp.get_line_edit().text_submitted.connect(func(_t: String): rsp.release_focus())
		var ax_idx_r: int = ax_r
		rsp.value_changed.connect(func(v: float):
			if _bounds_ui_syncing:
				return
			_set_bounds_rot_axis(ax_idx_r, v, true)
		)
		rot_hb.add_child(rsp)
		_bounds_rot_spins.append(rsp)

	_sync_bounds_ui()

	var sec_env: VBoxContainer = _make_menu_section(box_open_cfg, I18nScript.t("Sun & clouds"), false, "", "SectionArenaEnv")

	_env_no_light_warn = Label.new()
	_env_no_light_warn.text = I18nScript.t("Night mode: enable \"Standard arena light\" in Settings.")
	_env_no_light_warn.theme_type_variation = &"LabelCaption"
	_env_no_light_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_env_no_light_warn.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
	_env_no_light_warn.visible = bool(_data.get("no_std_light", false))
	sec_env.add_child(_env_no_light_warn)

	var sun_presets_hb := GridContainer.new()
	sun_presets_hb.columns = 3
	sun_presets_hb.add_theme_constant_override("h_separation", 4)
	sun_presets_hb.add_theme_constant_override("v_separation", 4)
	sec_env.add_child(sun_presets_hb)
	_env_sun_preset_btns = []
	for sp_item in OPEN_ENV_SUN_PRESETS:
		var sp_name: String = str(sp_item[0])
		var sp_elev: float = float(sp_item[1])
		var sp_btn := Button.new()
		sp_btn.text = I18nScript.t(sp_name)
		sp_btn.theme_type_variation = &"ButtonSecondary"
		sp_btn.focus_mode = Control.FOCUS_NONE
		sp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp_btn.pressed.connect(func(): _apply_open_env_sun_preset(sp_name, sp_elev))
		sun_presets_hb.add_child(sp_btn)
		_env_sun_preset_btns.append([sp_btn, sp_name])

	var elev_hb := HBoxContainer.new()
	elev_hb.add_theme_constant_override("separation", 6)
	sec_env.add_child(elev_hb)
	var elev_lbl := Label.new()
	elev_lbl.text = I18nScript.t("Sun elevation:")
	elev_lbl.custom_minimum_size = Vector2(108.0, 0.0)
	elev_hb.add_child(elev_lbl)
	_env_sun_elev_sl = HSlider.new()
	_env_sun_elev_sl.min_value = IO.OPEN_ENV_SUN_ELEV_MIN
	_env_sun_elev_sl.max_value = IO.OPEN_ENV_SUN_ELEV_MAX
	_env_sun_elev_sl.step = 1.0
	_env_sun_elev_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_env_sun_elev_sl.focus_mode = Control.FOCUS_NONE
	_env_sun_elev_sl.value_changed.connect(func(v: float):
		if _env_ui_syncing:
			return
		_set_open_env_sun_elev(v)
	)
	elev_hb.add_child(_env_sun_elev_sl)
	_env_sun_elev_lbl = Label.new()
	_env_sun_elev_lbl.custom_minimum_size = Vector2(42.0, 0.0)
	_env_sun_elev_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	elev_hb.add_child(_env_sun_elev_lbl)

	var azim_hb := HBoxContainer.new()
	azim_hb.add_theme_constant_override("separation", 6)
	sec_env.add_child(azim_hb)
	var azim_lbl := Label.new()
	azim_lbl.text = I18nScript.t("Azimuth:")
	azim_lbl.custom_minimum_size = Vector2(108.0, 0.0)
	azim_hb.add_child(azim_lbl)
	_env_sun_azim_sl = HSlider.new()
	_env_sun_azim_sl.min_value = 0.0
	_env_sun_azim_sl.max_value = 360.0
	_env_sun_azim_sl.step = 1.0
	_env_sun_azim_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_env_sun_azim_sl.focus_mode = Control.FOCUS_NONE
	_env_sun_azim_sl.value_changed.connect(func(v: float):
		if _env_ui_syncing:
			return
		_set_open_env_sun_azim(v)
	)
	azim_hb.add_child(_env_sun_azim_sl)
	_env_sun_azim_lbl = Label.new()
	_env_sun_azim_lbl.custom_minimum_size = Vector2(42.0, 0.0)
	_env_sun_azim_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	azim_hb.add_child(_env_sun_azim_lbl)

	var cloud_chk_hb := HBoxContainer.new()
	cloud_chk_hb.add_theme_constant_override("separation", 8)
	sec_env.add_child(cloud_chk_hb)
	_env_clouds_chk = CheckBox.new()
	_env_clouds_chk.text = I18nScript.t("Clouds")
	_env_clouds_chk.focus_mode = Control.FOCUS_NONE
	_env_clouds_chk.toggled.connect(func(on: bool):
		if _env_ui_syncing:
			return
		_set_open_env_clouds_enabled(on)
	)
	cloud_chk_hb.add_child(_env_clouds_chk)
	_env_clouds_move_chk = CheckBox.new()
	_env_clouds_move_chk.text = I18nScript.t("Moving clouds")
	_env_clouds_move_chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_env_clouds_move_chk.focus_mode = Control.FOCUS_NONE
	_env_clouds_move_chk.toggled.connect(func(on: bool):
		if _env_ui_syncing:
			return
		_set_open_env_clouds_moving(on)
	)
	cloud_chk_hb.add_child(_env_clouds_move_chk)

	var cloud_pres_lbl := Label.new()
	cloud_pres_lbl.text = I18nScript.t("Cloud cover:")
	cloud_pres_lbl.theme_type_variation = &"LabelCaption"
	sec_env.add_child(cloud_pres_lbl)
	var cloud_pres_hb := HBoxContainer.new()
	cloud_pres_hb.add_theme_constant_override("separation", 6)
	sec_env.add_child(cloud_pres_hb)
	_env_clouds_preset_btns = []
	for cp_item in [[I18nScript.t("Clear sky"), 0.20], [I18nScript.t("Moderate"), 0.50], [I18nScript.t("Cloudy"), 0.78]]:
		var cp_name: String = str(cp_item[0])
		var cp_val: float = float(cp_item[1])
		var cp_btn := Button.new()
		cp_btn.text = cp_name
		cp_btn.theme_type_variation = &"ButtonSecondary"
		cp_btn.focus_mode = Control.FOCUS_NONE
		cp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp_btn.pressed.connect(func(): _set_open_env_clouds_density(cp_val))
		cloud_pres_hb.add_child(cp_btn)
		_env_clouds_preset_btns.append([cp_btn, cp_val])

	var dens_hb := HBoxContainer.new()
	dens_hb.add_theme_constant_override("separation", 6)
	sec_env.add_child(dens_hb)
	var dens_lbl := Label.new()
	dens_lbl.text = I18nScript.t("Density:")
	dens_lbl.custom_minimum_size = Vector2(108.0, 0.0)
	dens_hb.add_child(dens_lbl)
	_env_clouds_dens_sl = HSlider.new()
	_env_clouds_dens_sl.min_value = 0.0
	_env_clouds_dens_sl.max_value = 1.0
	_env_clouds_dens_sl.step = 0.02
	_env_clouds_dens_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_env_clouds_dens_sl.focus_mode = Control.FOCUS_NONE
	_env_clouds_dens_sl.value_changed.connect(func(v: float):
		if _env_ui_syncing:
			return
		_set_open_env_clouds_density(v)
	)
	dens_hb.add_child(_env_clouds_dens_sl)
	_env_clouds_dens_lbl = Label.new()
	_env_clouds_dens_lbl.custom_minimum_size = Vector2(42.0, 0.0)
	_env_clouds_dens_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dens_hb.add_child(_env_clouds_dens_lbl)

	_env_clouds_seed_lbl = Label.new()
	_env_clouds_seed_lbl.theme_type_variation = &"LabelCaption"
	sec_env.add_child(_env_clouds_seed_lbl)
	var env_act_hb := HBoxContainer.new()
	env_act_hb.add_theme_constant_override("separation", 6)
	sec_env.add_child(env_act_hb)
	var btn_other_clouds := Button.new()
	btn_other_clouds.text = I18nScript.t("Randomize clouds")
	btn_other_clouds.theme_type_variation = &"ButtonSecondary"
	btn_other_clouds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_other_clouds.focus_mode = Control.FOCUS_NONE
	btn_other_clouds.pressed.connect(func(): _randomize_open_env_clouds())
	env_act_hb.add_child(btn_other_clouds)
	var btn_reset_env := Button.new()
	btn_reset_env.text = I18nScript.t("Reset (Day)")
	btn_reset_env.theme_type_variation = &"ButtonSecondary"
	btn_reset_env.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_reset_env.focus_mode = Control.FOCUS_NONE
	btn_reset_env.pressed.connect(func(): _reset_open_env_defaults())
	env_act_hb.add_child(btn_reset_env)

	_sync_open_env_ui()

	var sec_arena_sz: VBoxContainer = _make_menu_section(box_arena_cfg, I18nScript.t("Arena dimensions"), true, "", "SectionArenaSize")

	var preset_hbox := GridContainer.new()
	preset_hbox.columns = 2
	preset_hbox.add_theme_constant_override("h_separation", 6)
	preset_hbox.add_theme_constant_override("v_separation", 4)
	sec_arena_sz.add_child(preset_hbox)

	var p_defs = [
		[I18nScript.t("Cube 100m"), Vector3(100.0, 100.0, 100.0)],
		[I18nScript.t("Standard 60x100"), Vector3(60.0, 25.0, 100.0)],
		[I18nScript.t("Large 100x160"), Vector3(100.0, 30.0, 160.0)],
		[I18nScript.t("Max 150x250"), Vector3(150.0, 40.0, 250.0)],
	]
	for pd in p_defs:
		var pb := Button.new()
		pb.text = pd[0]
		pb.theme_type_variation = &"ButtonSecondary"
		pb.focus_mode = Control.FOCUS_NONE
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var target_sz: Vector3 = pd[1]
		var name_str: String = str(pd[0])
		pb.pressed.connect(func(): _apply_arena_preset(target_sz, name_str))
		preset_hbox.add_child(pb)

	var cur_as: Vector3 = Vector3(100.0, 100.0, 100.0)
	var cur_a := _get_arena()
	if is_instance_valid(cur_a) and "arena_size" in cur_a:
		cur_as = cur_a.arena_size
	elif _data.has("arena_size"):
		cur_as = IO.vec3(_data["arena_size"], cur_as)

	_add_arena_dim(sec_arena_sz, I18nScript.t("Width (X, 25..150 m):"), 25.0, 150.0, cur_as.x, func(val: float): _set_arena_dim(0, val))
	_add_arena_dim(sec_arena_sz, I18nScript.t("Height (Y, 12..100 m):"), 12.0, 100.0, cur_as.y, func(val: float): _set_arena_dim(1, val))
	_add_arena_dim(sec_arena_sz, I18nScript.t("Length (Z, 40..250 m):"), 40.0, 250.0, cur_as.z, func(val: float): _set_arena_dim(2, val))

	var sec_surfaces: VBoxContainer = _make_menu_section(t_arena, I18nScript.t("Surfaces & floor"), false, "", "SectionArenaSurfaces")

	var hb_img_cfg := VBoxContainer.new()
	hb_img_cfg.add_theme_constant_override("separation", 4)
	var hb_img_mode := HBoxContainer.new()
	hb_img_mode.add_theme_constant_override("separation", 6)
	var l_mode := Label.new()
	l_mode.text = I18nScript.t("Image mode:")
	l_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb_img_mode.add_child(l_mode)
	var opt_mode := OptionButton.new()
	opt_mode.add_item(I18nScript.t("Stretch"))
	opt_mode.add_item(I18nScript.t("Tile"))
	opt_mode.focus_mode = Control.FOCUS_NONE
	hb_img_mode.add_child(opt_mode)
	hb_img_cfg.add_child(hb_img_mode)
	var hb_img_rep := HBoxContainer.new()
	hb_img_rep.add_theme_constant_override("separation", 6)
	var l_rep := Label.new()
	l_rep.text = I18nScript.t("Repeat:")
	hb_img_rep.add_child(l_rep)
	var s_rep := HSlider.new()
	s_rep.min_value = 1.0
	s_rep.max_value = 30.0
	s_rep.step = 1.0
	s_rep.value = 4.0
	s_rep.focus_mode = Control.FOCUS_NONE
	s_rep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l_rep_val := Label.new()
	l_rep_val.text = "4x"
	l_rep_val.custom_minimum_size = Vector2(36.0, 0.0)
	l_rep_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s_rep.value_changed.connect(func(v: float): l_rep_val.text = "%dx" % int(v))
	hb_img_rep.add_child(s_rep)
	hb_img_rep.add_child(l_rep_val)
	hb_img_cfg.add_child(hb_img_rep)
	sec_surfaces.add_child(hb_img_cfg)

	var surfs := [["floor", I18nScript.t("Floor")]]
	if cur_wm != IO.WORLD_MODE_OPEN:
		surfs = [
			["ceiling", I18nScript.t("Ceiling")],
			["floor", I18nScript.t("Floor")],
			["walls_all", I18nScript.t("All walls")],
			["wall_pos_x", I18nScript.t("Wall X+ (Right)")],
			["wall_neg_x", I18nScript.t("Wall X- (Left)")],
			["wall_pos_z", I18nScript.t("Wall Z+ (Orange)")],
			["wall_neg_z", I18nScript.t("Wall Z- (Blue)")]
		]
	var walls_indiv_box: VBoxContainer = null
	if cur_wm != IO.WORLD_MODE_OPEN:
		walls_indiv_box = _make_menu_section(sec_surfaces, I18nScript.t("Individual walls"), false, "", "SectionArenaWalls")
	var theme_keys := ArenaThemes.THEMES.keys()
	var saved_themes: Dictionary = _data.get("arena_themes", {}) if _data.get("arena_themes") is Dictionary else {}
	for s_info in surfs:
		var s_key: String = s_info[0]
		var s_name: String = s_info[1]
		var is_floor_surf: bool = (s_key == "floor")
		var is_indiv_wall: bool = s_key.begins_with("wall_") and s_key != "walls_all"
		var surf_parent: VBoxContainer = walls_indiv_box if (is_indiv_wall and walls_indiv_box != null) else sec_surfaces
		var item_keys: Array[String] = []
		if is_floor_surf:
			item_keys.append(ArenaThemes.DEFAULT_FLOOR_ID)
		for tk_raw in theme_keys:
			item_keys.append(str(tk_raw))

		var s_blk := VBoxContainer.new()
		s_blk.add_theme_constant_override("separation", 4)
		var s_row := HBoxContainer.new()
		s_row.add_theme_constant_override("separation", 6)
		s_blk.add_child(s_row)

		var lbl_s := Label.new()
		lbl_s.text = s_name
		lbl_s.custom_minimum_size = Vector2(82.0, 0.0)
		s_row.add_child(lbl_s)

		var opt_t := OptionButton.new()
		opt_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt_t.fit_to_longest_item = false
		opt_t.clip_text = true
		opt_t.focus_mode = Control.FOCUS_NONE
		var cur_saved = saved_themes.get(s_key, {})
		var cur_type: String = str(cur_saved.get("type", "")) if cur_saved is Dictionary else ""
		var cur_tid: String = str(cur_saved.get("id", "")) if (cur_saved is Dictionary and cur_type == "theme") else ""
		var sel_idx: int = -1
		for tk_i in range(item_keys.size()):
			var tk: String = item_keys[tk_i]
			if tk == ArenaThemes.DEFAULT_FLOOR_ID:
				opt_t.add_item(I18nScript.t(ArenaThemes.DEFAULT_FLOOR_NAME))
			else:
				opt_t.add_item(I18nScript.t(str(ArenaThemes.THEMES[tk].get("name", tk))))
			if tk == cur_tid:
				sel_idx = tk_i
		if is_floor_surf:
			if cur_type == "custom" or cur_type == "lib_tex":
				sel_idx = -1
			elif sel_idx < 0 and (cur_type == "" or cur_type == "default" or cur_tid == "" or cur_tid == ArenaThemes.DEFAULT_FLOOR_ID):
				sel_idx = 0
		elif cur_type == "custom" or cur_type == "lib_tex":
			sel_idx = -1
		if sel_idx >= 0:
			opt_t.select(sel_idx)
		elif is_floor_surf:
			opt_t.select(-1)
		opt_t.item_selected.connect(func(t_idx: int):
			if t_idx < 0 or t_idx >= item_keys.size():
				return
			var t_key: String = item_keys[t_idx]
			var a = _get_arena()
			if is_instance_valid(a) and a.has_method("apply_surface_theme"):
				if is_floor_surf and t_key == ArenaThemes.DEFAULT_FLOOR_ID:
					a.apply_surface_theme("floor", null)
					if _data.get("arena_themes") is Dictionary:
						(_data["arena_themes"] as Dictionary).erase("floor")
					_mark_dirty()
					_say(I18nScript.t("Default floor restored"))
					return
				var is_open: bool = ("world_mode" in a and str(a.world_mode) == IO.WORLD_MODE_OPEN)
				var mat: Material = ArenaThemes.create_floor_material(t_key, is_open) if is_floor_surf else ArenaThemes.create_theme_material(t_key)
				var ap_fl: bool = _floor_rand_chk.button_pressed if (is_floor_surf and _floor_rand_chk != null) else true
				if is_floor_surf:
					mat = ArenaThemes.set_floor_anti_pattern(mat, ap_fl, not is_open)
				a.apply_surface_theme(s_key, mat)
				if not (_data.get("arena_themes") is Dictionary):
					_data["arena_themes"] = {}
				var th_rec: Dictionary = {"type": "theme", "id": t_key}
				if is_floor_surf:
					th_rec["anti_pattern"] = ap_fl
				_data["arena_themes"][s_key] = th_rec
				_mark_dirty()
				_say(I18nScript.t("Theme \"%s\" applied: %s") % [I18nScript.t(str(ArenaThemes.THEMES[t_key].get("name", t_key))), s_name])
		)
		s_row.add_child(opt_t)

		var s_btns_hb := HBoxContainer.new()
		s_btns_hb.add_theme_constant_override("separation", 6)
		var b_img := Button.new()
		b_img.text = I18nScript.t("Image...")
		b_img.theme_type_variation = &"ButtonSecondary"
		b_img.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_img.focus_mode = Control.FOCUS_NONE
		b_img.pressed.connect(func():
			var fd := FileDialog.new()
			fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			fd.access = FileDialog.ACCESS_FILESYSTEM
			fd.use_native_dialog = true
			fd.filters = [I18nScript.t("*.png, *.jpg, *.jpeg, *.webp ; Images")]
			fd.title = I18nScript.t("Image for: %s") % s_name
			fd.canceled.connect(fd.queue_free)
			fd.file_selected.connect(func(path: String):
				var mode_str := "stretch" if opt_mode.selected == 0 else "tile"
				var rep_cnt := s_rep.value
				var a = _get_arena()
				var is_open: bool = (is_instance_valid(a) and "world_mode" in a and str(a.world_mode) == IO.WORLD_MODE_OPEN)
				var mat: Material = ArenaThemes.load_custom_floor_image_material(path, mode_str, rep_cnt, is_open) if is_floor_surf else ArenaThemes.load_custom_image_material(path, mode_str, rep_cnt)
				if mat == null:
					_say(I18nScript.t("Failed to load image: %s") % path)
					fd.queue_free()
					return
				if is_instance_valid(a) and a.has_method("apply_surface_theme"):
					var ap_c: bool = _floor_rand_chk.button_pressed if (is_floor_surf and _floor_rand_chk != null) else true
					if is_floor_surf:
						mat = ArenaThemes.set_floor_anti_pattern(mat, ap_c, false)
					a.apply_surface_theme(s_key, mat)
					if is_floor_surf:
						opt_t.select(-1)
					if not (_data.get("arena_themes") is Dictionary):
						_data["arena_themes"] = {}
					var c_rec: Dictionary = {"type": "custom", "path": path, "mode": mode_str, "repeat": rep_cnt}
					if is_floor_surf:
						c_rec["anti_pattern"] = ap_c
					_data["arena_themes"][s_key] = c_rec
					_mark_dirty()
					_say(I18nScript.t("Image applied: %s") % s_name)
				fd.queue_free()
			)
			add_child(fd)
			fd.popup_centered(Vector2i(800, 600))
		)
		s_btns_hb.add_child(b_img)
		var b_lib_surf := Button.new()
		b_lib_surf.text = I18nScript.t("Library…")
		b_lib_surf.theme_type_variation = &"ButtonSecondary"
		b_lib_surf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_lib_surf.focus_mode = Control.FOCUS_NONE
		b_lib_surf.pressed.connect(func(): _open_tex_library_dialog(s_key, opt_t))
		s_btns_hb.add_child(b_lib_surf)
		s_blk.add_child(s_btns_hb)
		surf_parent.add_child(s_blk)
		if is_floor_surf:
			var cb_fl_rand := CheckBox.new()
			cb_fl_rand.text = I18nScript.t("Random floor tiling (seamless)")
			cb_fl_rand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cb_fl_rand.button_pressed = bool(cur_saved.get("anti_pattern", true)) if cur_saved is Dictionary else true
			cb_fl_rand.focus_mode = Control.FOCUS_NONE
			cb_fl_rand.toggled.connect(func(on: bool):
				if _data.get("arena_themes") is Dictionary and (_data["arena_themes"] as Dictionary).get("floor") is Dictionary:
					((_data["arena_themes"] as Dictionary)["floor"] as Dictionary)["anti_pattern"] = on
					_mark_dirty()
				var a_fl = _get_arena()
				if is_instance_valid(a_fl):
					var fl_mi = a_fl.get_node_or_null("Geometry/Floor/MeshInstance3D") as MeshInstance3D
					if fl_mi != null and fl_mi.material_override != null:
						fl_mi.material_override = ArenaThemes.set_floor_anti_pattern(fl_mi.material_override, on, true)
			)
			_floor_rand_chk = cb_fl_rand
			surf_parent.add_child(cb_fl_rand)

	var sec_match: VBoxContainer = _make_menu_section(t_arena, I18nScript.t("Match & spawns"), false, "", "SectionArenaMatch")

	var arena_mt: String = IO.get_map_type(_data)
	var match_grid := GridContainer.new()
	match_grid.columns = 2
	match_grid.add_theme_constant_override("h_separation", 8)
	match_grid.add_theme_constant_override("v_separation", 6)
	sec_match.add_child(match_grid)
	if arena_mt == IO.MAP_TYPE_DUEL:
		for d_btn_def in [
			[I18nScript.t("Player 1 Spawn"), func(): _select_type("duel_spawn_1"); _set_ui(UI.NONE)],
			[I18nScript.t("Player 2 Spawn"), func(): _select_type("duel_spawn_2"); _set_ui(UI.NONE)],
			[I18nScript.t("Map bounds in 3D"), func(): _select_map_bounds(false)],
		]:
			var db := Button.new()
			db.text = d_btn_def[0]
			db.theme_type_variation = &"ButtonSecondary"
			db.focus_mode = Control.FOCUS_NONE
			db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			db.pressed.connect(d_btn_def[1] as Callable)
			match_grid.add_child(db)
	elif arena_mt == IO.MAP_TYPE_FREEZE:
		for f_btn_def in [
			[I18nScript.t("Blue Spawn (4)"), func(): _select_type("freeze_spawn_blue"); _set_ui(UI.NONE)],
			[I18nScript.t("Orange Spawn (4)"), func(): _select_type("freeze_spawn_orange"); _set_ui(UI.NONE)],
			[I18nScript.t("Map bounds in 3D"), func(): _select_map_bounds(false)],
		]:
			var fb := Button.new()
			fb.text = f_btn_def[0]
			fb.theme_type_variation = &"ButtonSecondary"
			fb.focus_mode = Control.FOCUS_NONE
			fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			fb.pressed.connect(f_btn_def[1] as Callable)
			match_grid.add_child(fb)
	elif arena_mt == IO.MAP_TYPE_FREE_FLIGHT:
		var ffb := Button.new()
		ffb.text = I18nScript.t("Map bounds in 3D")
		ffb.theme_type_variation = &"ButtonSecondary"
		ffb.focus_mode = Control.FOCUS_NONE
		ffb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ffb.pressed.connect(func(): _select_map_bounds(false))
		match_grid.add_child(ffb)
	else:
		for m_btn_def in [
			[I18nScript.t("Blue goal"), func(): _select_arena_goal("blue")],
			[I18nScript.t("Orange goal"), func(): _select_arena_goal("orange")],
			[I18nScript.t("Ball: Kickoff"), func(): _select_ball_marker("start")],
			[I18nScript.t("Ball: Blue"), func(): _select_ball_marker("blue")],
			[I18nScript.t("Ball: Orange"), func(): _select_ball_marker("orange")],
			[I18nScript.t("Reset balls"), func(): _reset_ball_spawns_ui()],
		]:
			var mb := Button.new()
			mb.text = m_btn_def[0]
			mb.theme_type_variation = &"ButtonSecondary"
			mb.focus_mode = Control.FOCUS_NONE
			mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mb.pressed.connect(m_btn_def[1] as Callable)
			match_grid.add_child(mb)

	# --- Вкладка 3: Настройки ---
	var t_set: VBoxContainer = make_tab_scroll.call(I18nScript.t("Settings"))
	var sec_set_cam: VBoxContainer = _make_menu_section(t_set, I18nScript.t("Camera & controls"), true, "", "SectionSettingsCamera")
	_add_pref(sec_set_cam, I18nScript.t("Mouse sensitivity"), _sens_mult, func(x: float): _sens_mult = x)

	var smooth_cb := CheckButton.new()
	smooth_cb.text = I18nScript.t("Smooth camera damping")
	smooth_cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	smooth_cb.tooltip_text = I18nScript.t("Smooth camera velocity damping instead of instant stop")
	smooth_cb.button_pressed = _cam_smooth_stop
	smooth_cb.focus_mode = Control.FOCUS_NONE
	smooth_cb.toggled.connect(func(on: bool):
		_cam_smooth_stop = on
		_save_prefs()
	)
	sec_set_cam.add_child(smooth_cb)

	var sec_set_sel: VBoxContainer = _make_menu_section(t_set, I18nScript.t("Selection & outlines"), false, "", "SectionSettingsSelection")

	var make_color_row := func(parent_box: Control, caption: String, init_col: Color, on_change: Callable, reset_tip: String, on_reset: Callable) -> ColorPickerButton:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var lbl := Label.new()
		lbl.text = caption
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hb.add_child(lbl)
		var cpb := ColorPickerButton.new()
		cpb.color = init_col
		cpb.edit_alpha = false
		cpb.custom_minimum_size = Vector2(68.0, 28.0)
		cpb.focus_mode = Control.FOCUS_NONE
		var pk: ColorPicker = cpb.get_picker()
		pk.sliders_visible = false
		pk.color_modes_visible = false
		pk.presets_visible = false
		pk.hex_visible = false
		pk.sampler_visible = true
		cpb.color_changed.connect(on_change)
		cpb.popup_closed.connect(func(): _save_prefs())
		hb.add_child(cpb)
		var btn_reset := Button.new()
		btn_reset.text = I18nScript.t("Reset")
		btn_reset.tooltip_text = reset_tip
		btn_reset.theme_type_variation = &"ButtonSecondary"
		btn_reset.focus_mode = Control.FOCUS_NONE
		btn_reset.pressed.connect(on_reset.bind(cpb))
		hb.add_child(btn_reset)
		parent_box.add_child(hb)
		return cpb

	var sl_sel_glow := _add_pref(sec_set_sel, I18nScript.t("Selection glow intensity"), _sel_glow, func(x: float): _sel_glow = x; _update_sel_overlay_params())
	var sl_sel_scale := _add_pref(sec_set_sel, I18nScript.t("Selection plasma scale"), _sel_glow_scale, func(x: float): _sel_glow_scale = x; _update_sel_overlay_params(), 0.1, 4.0, 0.05, "×")
	make_color_row.call(
		sec_set_sel,
		I18nScript.t("Selection color"),
		_sel_glow_col,
		func(c: Color):
			_sel_glow_col = c
			_update_sel_overlay_params(),
		I18nScript.t("Reset selection glow, color, and scale to defaults"),
		func(cpb: ColorPickerButton):
			_sel_glow = SEL_GLOW_DEFAULT
			_sel_glow_col = SEL_COLOR_DEFAULT
			_sel_glow_scale = SEL_SCALE_DEFAULT
			sl_sel_glow.value = _sel_glow
			sl_sel_scale.value = _sel_glow_scale
			cpb.color = _sel_glow_col
			_update_sel_overlay_params()
			_save_prefs()
	)

	sec_set_sel.add_child(HSeparator.new())
	var sl_sz_alpha := _add_pref(sec_set_sel, I18nScript.t("Multi-select box opacity"), _sel_zone_alpha, func(x: float): _sel_zone_alpha = x; _update_sel_zone_appearance(), 0.0, 0.85, 0.02, "%")
	make_color_row.call(
		sec_set_sel,
		I18nScript.t("Multi-select box color"),
		_sel_zone_color,
		func(c: Color):
			_sel_zone_color = c
			_update_sel_zone_appearance(),
		I18nScript.t("Reset multi-select box (2+ objects) color and opacity to defaults"),
		func(cpb: ColorPickerButton):
			_sel_zone_color = SEL_ZONE_COLOR_DEFAULT
			_sel_zone_alpha = SEL_ZONE_ALPHA_DEFAULT
			sl_sz_alpha.value = _sel_zone_alpha
			cpb.color = _sel_zone_color
			_update_sel_zone_appearance()
			_save_prefs()
	)

	sec_set_sel.add_child(HSeparator.new())
	var sl_bs_alpha := _add_pref(sec_set_sel, I18nScript.t("Selection frame opacity (H)"), _bs_alpha, func(x: float): _bs_alpha = x; _update_bs_appearance(), 0.0, 0.85, 0.02, "%")
	make_color_row.call(
		sec_set_sel,
		I18nScript.t("Selection frame color (H)"),
		_bs_color,
		func(c: Color):
			_bs_color = c
			_update_bs_appearance(),
		I18nScript.t("Reset 3D box select frame (H) color and opacity to defaults"),
		func(cpb: ColorPickerButton):
			_bs_color = BS_COLOR_DEFAULT
			_bs_alpha = BS_ALPHA_DEFAULT
			sl_bs_alpha.value = _bs_alpha
			cpb.color = _bs_color
			_update_bs_appearance()
			_save_prefs()
	)

	var sec_set_ed: VBoxContainer = _make_menu_section(t_set, I18nScript.t("Editor & limits"), true, "", "SectionSettingsEditor")

	var hint_cb := CheckButton.new()
	hint_cb.text = I18nScript.t("Editor hints")
	hint_cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_cb.button_pressed = _hints_on
	hint_cb.focus_mode = Control.FOCUS_NONE
	hint_cb.toggled.connect(func(on: bool):
		_hints_on = on
		_save_prefs()
		_refresh_hint()
	)
	sec_set_ed.add_child(hint_cb)

	var std_cb := CheckButton.new()
	std_cb.text = I18nScript.t("Standard arena light")
	std_cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	std_cb.button_pressed = not bool(_data.get("no_std_light", false))
	std_cb.focus_mode = Control.FOCUS_NONE
	std_cb.toggled.connect(func(on: bool):
		_data["no_std_light"] = not on
		_std_light_apply()
		_mark_dirty()
	)
	sec_set_ed.add_child(std_cb)

	var no_limit_cb := CheckButton.new()
	no_limit_cb.text = I18nScript.t("Disable object limits")
	no_limit_cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	no_limit_cb.tooltip_text = I18nScript.t("Removes limits on object, part, and light counts on the map")
	no_limit_cb.button_pressed = IO.opt2_no_limit
	no_limit_cb.focus_mode = Control.FOCUS_NONE
	no_limit_cb.toggled.connect(func(on: bool):
		IO.opt2_no_limit = on
		_save_prefs()
		if on:
			_say(I18nScript.t("Object count limits disabled"), 3.0)
	)
	sec_set_ed.add_child(no_limit_cb)

	var hide_bounds_cb := CheckButton.new()
	hide_bounds_cb.text = I18nScript.t("Hide map boundary outline in editor")
	hide_bounds_cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hide_bounds_cb.tooltip_text = I18nScript.t("Visually hides the 3D plasma boundary outline only in the editor (in gameplay it remains visible and active)")
	hide_bounds_cb.button_pressed = _hide_bounds_contour
	hide_bounds_cb.focus_mode = Control.FOCUS_NONE
	hide_bounds_cb.toggled.connect(func(on: bool):
		_hide_bounds_contour = on
		if on and _is_bounds_selected():
			_clear_sel()
		_update_bounds_visual_visibility()
		_save_prefs()
	)
	sec_set_ed.add_child(hide_bounds_cb)

	# --- Вкладка 4: Управление ---
	var t_keys_mc := MarginContainer.new()
	t_keys_mc.name = I18nScript.t("Controls")
	t_keys_mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_keys_mc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_keys_mc.add_theme_constant_override("margin_left", 6)
	t_keys_mc.add_theme_constant_override("margin_right", 8)
	t_keys_mc.add_theme_constant_override("margin_top", 8)
	t_keys_mc.add_theme_constant_override("margin_bottom", 8)
	tabs.add_child(t_keys_mc)
	var t_keys := VBoxContainer.new()
	t_keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_keys.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_keys.add_theme_constant_override("separation", 6)
	t_keys_mc.add_child(t_keys)

	var keys_search := LineEdit.new()
	keys_search.name = "KeysSearchEdit"
	keys_search.placeholder_text = I18nScript.t("Search action or key…")
	keys_search.clear_button_enabled = true
	keys_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_keys.add_child(keys_search)

	var keys_cat_hb := HBoxContainer.new()
	keys_cat_hb.name = "KeysFilterBar"
	keys_cat_hb.add_theme_constant_override("separation", 4)
	t_keys.add_child(keys_cat_hb)

	var key_cat_map: Dictionary = {
		"fwd": "cam", "back": "cam", "left": "cam", "right": "cam", "up": "cam", "down": "cam", "speed": "cam", "fly": "cam", "drone_ref": "cam",
		"inv": "build", "templates": "build", "params": "build", "rotate": "build", "snap": "build", "reset_params": "build", "color": "build", "create_tpl": "build", "light_toggle": "build",
		"deselect": "sel", "paint_sel": "sel", "delete_sel": "sel", "mv_fwd": "sel", "mv_back": "sel", "mv_left": "sel", "mv_right": "sel", "mv_up": "sel", "mv_down": "sel", "box_sel": "sel", "rot_axis": "sel", "deform": "sel", "copy": "sel", "paste": "sel", "group": "sel", "bake": "sel", "quick_scale": "sel", "sel_zone": "sel", "undo": "sel", "redo": "sel",
		"giz_move": "tools", "giz_rot": "tools", "giz_axes": "tools", "tool_build": "tools", "tool_brush": "tools", "tool_select": "tools", "tool_move": "tools", "tool_scale": "tools", "tool_delete": "tools", "tool_plastic": "tools", "tool_ruler": "tools", "layers": "tools",
	}
	var key_rows: Array = []
	var key_filter_cat: Array = ["all"]
	var key_cat_btns: Array = []
	var apply_keys_filter := func() -> void:
		var q: String = keys_search.text.strip_edges().to_lower()
		var cat: String = str(key_filter_cat[0])
		for row_info in key_rows:
			var r_node := row_info["row"] as Control
			var r_cat: String = str(row_info["cat"])
			var r_action: String = str(row_info["action"])
			var r_name: String = str(row_info["name_lower"])
			var r_key: String = _kn(r_action).to_lower()
			var cat_ok: bool = (cat == "all" or r_cat == cat)
			var q_ok: bool = q.is_empty() or r_name.find(q) >= 0 or r_key.find(q) >= 0
			r_node.visible = cat_ok and q_ok

	for cat_def in [["all", I18nScript.t("All")], ["cam", I18nScript.t("Camera")], ["build", I18nScript.t("Building")], ["sel", I18nScript.t("Select")], ["tools", I18nScript.t("Tools")]]:
		var c_id: String = cat_def[0]
		var c_btn := Button.new()
		c_btn.text = cat_def[1]
		c_btn.theme_type_variation = &"ButtonPrimary" if c_id == "all" else &"ButtonSecondary"
		c_btn.focus_mode = Control.FOCUS_NONE
		c_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c_btn.pressed.connect(func():
			key_filter_cat[0] = c_id
			for pair in key_cat_btns:
				var b_it := pair[0] as Button
				var id_it: String = str(pair[1])
				b_it.theme_type_variation = &"ButtonPrimary" if id_it == c_id else &"ButtonSecondary"
			apply_keys_filter.call()
		)
		keys_cat_hb.add_child(c_btn)
		key_cat_btns.append([c_btn, c_id])
	keys_search.text_changed.connect(func(_t: String): apply_keys_filter.call())

	var ksc := ScrollContainer.new()
	ksc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ksc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ksc.custom_minimum_size = Vector2(0.0, 180.0)
	t_keys.add_child(ksc)
	var kv := VBoxContainer.new()
	kv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kv.add_theme_constant_override("separation", 4)
	ksc.add_child(kv)
	for a in KEY_ORDER:
		var kh := HBoxContainer.new()
		kh.add_theme_constant_override("separation", 6)
		var kl := Label.new()
		kl.text = I18nScript.t(KEY_NAMES[a])
		kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kh.add_child(kl)
		var kb := Button.new()
		kb.custom_minimum_size = Vector2(160.0, 0.0)
		kb.theme_type_variation = &"ButtonSecondary"
		kb.focus_mode = Control.FOCUS_NONE
		kb.pressed.connect(func():
			_rebind_a = a
			kb.text = I18nScript.t("Press a key…")
		)
		kh.add_child(kb)
		kv.add_child(kh)
		_key_btns[a] = kb
		key_rows.append({"row": kh, "action": a, "cat": str(key_cat_map.get(a, "tools")), "name_lower": I18nScript.t(str(KEY_NAMES[a])).to_lower()})

	var card_keys_cfg: VBoxContainer = _make_menu_card(t_keys, I18nScript.t("Key profile"), "CardKeysConfig")
	var edit_box := HBoxContainer.new()
	edit_box.add_theme_constant_override("separation", 6)
	card_keys_cfg.add_child(edit_box)
	_key_config_edit = LineEdit.new()
	_key_config_edit.placeholder_text = I18nScript.t("Key config JSON...")
	_key_config_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit_box.add_child(_key_config_edit)
	var b_copy := Button.new()
	b_copy.text = I18nScript.t("Copy")
	b_copy.theme_type_variation = &"ButtonSecondary"
	b_copy.focus_mode = Control.FOCUS_NONE
	b_copy.pressed.connect(func():
		var json_str: String = _export_keys_string()
		DisplayServer.clipboard_set(json_str)
		if _key_config_edit:
			_key_config_edit.text = json_str
		_say(I18nScript.t("Key config copied to clipboard!"))
	)
	edit_box.add_child(b_copy)
	var b_paste := Button.new()
	b_paste.text = I18nScript.t("Apply")
	b_paste.theme_type_variation = &"ButtonPrimary"
	b_paste.focus_mode = Control.FOCUS_NONE
	b_paste.pressed.connect(func():
		var txt: String = _key_config_edit.text.strip_edges() if _key_config_edit else ""
		if txt.is_empty():
			txt = DisplayServer.clipboard_get().strip_edges()
		if txt.is_empty():
			_say(I18nScript.t("Field and clipboard are empty!"))
			return
		if _import_keys_string(txt):
			if _key_config_edit:
				_key_config_edit.text = txt
			_say(I18nScript.t("Key config applied successfully!"))
		else:
			_say(I18nScript.t("Error: invalid config format"))
	)
	edit_box.add_child(b_paste)

	var file_box := HBoxContainer.new()
	file_box.add_theme_constant_override("separation", 6)
	card_keys_cfg.add_child(file_box)
	var b_kreset := Button.new()
	b_kreset.text = I18nScript.t("Reset keys")
	b_kreset.theme_type_variation = &"ButtonDanger"
	b_kreset.focus_mode = Control.FOCUS_NONE
	b_kreset.pressed.connect(_reset_keys)
	file_box.add_child(b_kreset)
	var b_save_file := Button.new()
	b_save_file.text = I18nScript.t("Export .json")
	b_save_file.theme_type_variation = &"ButtonSecondary"
	b_save_file.focus_mode = Control.FOCUS_NONE
	b_save_file.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_save_file.pressed.connect(func():
		if _key_export_dlg:
			_key_export_dlg.popup_centered(Vector2i(640, 420))
	)
	file_box.add_child(b_save_file)
	var b_load_file := Button.new()
	b_load_file.text = I18nScript.t("Import .json")
	b_load_file.theme_type_variation = &"ButtonSecondary"
	b_load_file.focus_mode = Control.FOCUS_NONE
	b_load_file.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_load_file.pressed.connect(func():
		if _key_import_dlg:
			_key_import_dlg.popup_centered(Vector2i(640, 420))
	)
	file_box.add_child(b_load_file)

	_key_export_dlg = FileDialog.new()
	_key_export_dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_key_export_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_key_export_dlg.filters = PackedStringArray([I18nScript.t("*.json ; JSON Files")])
	_key_export_dlg.current_file = "editor_keys.json"
	_key_export_dlg.file_selected.connect(func(path: String): _export_keys_file(path))
	cl.add_child(_key_export_dlg)

	_key_import_dlg = FileDialog.new()
	_key_import_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_key_import_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_key_import_dlg.filters = PackedStringArray([I18nScript.t("*.json ; JSON Files")])
	_key_import_dlg.file_selected.connect(func(path: String): _import_keys_file(path))
	cl.add_child(_key_import_dlg)

	# --- Вкладка 5: История ---
	var t_hist_mc := MarginContainer.new()
	t_hist_mc.name = I18nScript.t("History")
	t_hist_mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_hist_mc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_hist_mc.add_theme_constant_override("margin_left", 8)
	t_hist_mc.add_theme_constant_override("margin_right", 8)
	t_hist_mc.add_theme_constant_override("margin_top", 8)
	t_hist_mc.add_theme_constant_override("margin_bottom", 8)
	tabs.add_child(t_hist_mc)
	var t_hist_vb := VBoxContainer.new()
	t_hist_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_hist_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_hist_vb.add_theme_constant_override("separation", 6)
	t_hist_mc.add_child(t_hist_vb)
	var hist_hdr := HBoxContainer.new()
	hist_hdr.add_theme_constant_override("separation", 6)
	t_hist_vb.add_child(hist_hdr)
	_hist_summary_lbl = Label.new()
	_hist_summary_lbl.theme_type_variation = &"LabelCaption"
	_hist_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hist_hdr.add_child(_hist_summary_lbl)
	var b_hist_undo := Button.new()
	b_hist_undo.text = I18nScript.t("Undo")
	b_hist_undo.theme_type_variation = &"ButtonSecondary"
	b_hist_undo.focus_mode = Control.FOCUS_NONE
	b_hist_undo.pressed.connect(func(): _undo_step())
	hist_hdr.add_child(b_hist_undo)
	var b_hist_redo := Button.new()
	b_hist_redo.text = I18nScript.t("Redo", &"ed_redo_btn")
	b_hist_redo.theme_type_variation = &"ButtonSecondary"
	b_hist_redo.focus_mode = Control.FOCUS_NONE
	b_hist_redo.pressed.connect(func(): _redo_step())
	hist_hdr.add_child(b_hist_redo)
	var t_hist := ScrollContainer.new()
	t_hist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_hist.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_hist.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	t_hist_vb.add_child(t_hist)
	_hist_box = VBoxContainer.new()
	_hist_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hist_box.add_theme_constant_override("separation", 4)
	t_hist.add_child(_hist_box)
	_refresh_history()

	# --- Вкладка 6: Помощь ---
	var t_help := ScrollContainer.new()
	t_help.name = I18nScript.t("Help")
	t_help.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(t_help)
	var help_mc := MarginContainer.new()
	help_mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_mc.add_theme_constant_override("margin_left", 8)
	help_mc.add_theme_constant_override("margin_right", 8)
	help_mc.add_theme_constant_override("margin_top", 8)
	help_mc.add_theme_constant_override("margin_bottom", 8)
	t_help.add_child(help_mc)
	_help_lbl = null
	_help_cards_box = VBoxContainer.new()
	_help_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_help_cards_box.add_theme_constant_override("separation", 8)
	help_mc.add_child(_help_cards_box)
	_refresh_keys()

	# --- Постоянный подвал действий под вкладками ---
	var menu_footer := HBoxContainer.new()
	menu_footer.add_theme_constant_override("separation", 6)
	mv.add_child(menu_footer)

	var b_exit := Button.new()
	b_exit.text = I18nScript.t("Exit to menu")
	b_exit.theme_type_variation = &"ButtonDanger"
	b_exit.focus_mode = Control.FOCUS_NONE
	b_exit.pressed.connect(func():
		_ed_confirm_dialog(I18nScript.t("EXIT TO MAIN MENU"), I18nScript.t("Unsaved changes will be saved automatically."), _exit, true)
	)
	menu_footer.add_child(b_exit)

	var b_clear := Button.new()
	b_clear.text = I18nScript.t("Clear map")
	b_clear.theme_type_variation = &"ButtonDanger"
	b_clear.focus_mode = Control.FOCUS_NONE
	b_clear.pressed.connect(func():
		_ed_confirm_dialog(I18nScript.t("CLEAR MAP"), I18nScript.t("Delete ALL objects? You can undo with Ctrl+Z."), _clear_all, true)
	)
	menu_footer.add_child(b_clear)
	_menu_footer_danger_btns = [b_exit, b_clear]

	var sp_f := Control.new()
	sp_f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_footer.add_child(sp_f)

	var b_fly := Button.new()
	b_fly.text = I18nScript.t("Drone")
	b_fly.tooltip_text = I18nScript.t("Fly drone (F5)")
	b_fly.theme_type_variation = &"ButtonSecondary"
	b_fly.focus_mode = Control.FOCUS_NONE
	b_fly.pressed.connect(_fly_start)
	menu_footer.add_child(b_fly)

	var b_save := Button.new()
	b_save.text = I18nScript.t("Save")
	b_save.theme_type_variation = &"ButtonSecondary"
	b_save.focus_mode = Control.FOCUS_NONE
	b_save.pressed.connect(func():
		_save_sync_compile()
		_say(I18nScript.t("Map saved successfully!"))
	)
	menu_footer.add_child(b_save)

	var b_resume := Button.new()
	b_resume.text = I18nScript.t("Resume")
	b_resume.theme_type_variation = &"ButtonPrimary"
	b_resume.focus_mode = Control.FOCUS_NONE
	b_resume.pressed.connect(func(): _set_ui(UI.NONE))
	menu_footer.add_child(b_resume)
	_menu_apply_layout()

	# Окно создания шаблона (Ctrl+M)
	var tnv := _make_window(cl, I18nScript.t("CREATE TEMPLATE"), 420.0, false)
	_tn_win = tnv.get_parent() as Control
	_tn_edit = LineEdit.new()
	_tn_edit.placeholder_text = I18nScript.t("Template name")
	_tn_edit.max_length = 24
	_tn_edit.text_submitted.connect(func(_s: String): _tpl_dialog_ok())
	tnv.add_child(_tn_edit)
	var tnb := HBoxContainer.new()
	tnv.add_child(tnb)
	var tn_ok := Button.new()
	tn_ok.text = I18nScript.t("Create template")
	tn_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tn_ok.focus_mode = Control.FOCUS_NONE
	tn_ok.pressed.connect(_tpl_dialog_ok)
	tnb.add_child(tn_ok)
	var tn_no := Button.new()
	tn_no.text = I18nScript.t("Cancel")
	tn_no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tn_no.focus_mode = Control.FOCUS_NONE
	tn_no.pressed.connect(func(): _set_ui(UI.NONE))
	tnb.add_child(tn_no)

	# Окно описания карты
	var dv := _make_window(cl, I18nScript.t("MAP DESCRIPTION"), 520.0, false)
	_desc_win = dv.get_parent() as Control
	_desc_edit = TextEdit.new()
	_desc_edit.text = str(_data["description"])
	_desc_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_desc_edit.placeholder_text = I18nScript.t("Map description (up to %d chars)") % IO.DESC_MAX
	_desc_edit.custom_minimum_size = Vector2(0.0, 220.0)
	_desc_edit.text_changed.connect(func():
		if _desc_edit.text.length() > IO.DESC_MAX:
			_desc_edit.text = _desc_edit.text.substr(0, IO.DESC_MAX)
			var last := _desc_edit.get_line_count() - 1
			_desc_edit.set_caret_line(last)
			_desc_edit.set_caret_column(_desc_edit.get_line(last).length())
		_data["description"] = _desc_edit.text
		_mark_dirty()
	)
	dv.add_child(_desc_edit)
	var b_back := Button.new()
	b_back.text = I18nScript.t("Return")
	b_back.pressed.connect(func(): _set_ui(UI.MENU))
	dv.add_child(b_back)
	if allow_yield:
		LoadingOverlayScript.update_progress(56.5, I18nScript.t("Preparing texture library..."))
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_tex_lib_ui_build(cl)

func _make_menu_section(parent: Control, title: String, expanded: bool = true, tip_text: String = "", section_name: String = "") -> VBoxContainer:
	var sec := VBoxContainer.new()
	if not section_name.is_empty():
		sec.name = section_name
	sec.add_theme_constant_override("separation", 4)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(sec)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 4)
	sec.add_child(hdr)

	var header_btn := Button.new()
	header_btn.name = "SectionHeaderBtn"
	header_btn.theme_type_variation = &"ButtonSecondary"
	header_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_btn.focus_mode = Control.FOCUS_NONE
	var title_up: String = title.to_upper()
	header_btn.text = ("▾  " if expanded else "▸  ") + title_up
	hdr.add_child(header_btn)

	if not tip_text.is_empty():
		var tip := InfoTipButtonScript.new()
		tip.setup(tip_text, title)
		tip.custom_minimum_size = Vector2(30.0, 30.0)
		tip.add_theme_font_size_override("font_size", 14)
		tip.focus_mode = Control.FOCUS_NONE
		hdr.add_child(tip)

	var body := PanelContainer.new()
	body.name = "SectionBody"
	body.visible = expanded
	var sb := ChamferStyleBox.new()
	sb.fill_color = Color(0.08, 0.085, 0.10, 0.85)
	sb.border_color = UITokens.BORDER_DEFAULT
	sb.border_width = 1.0
	sb.cut_size = 6.0
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	body.add_theme_stylebox_override("panel", sb)
	sec.add_child(body)

	var content := VBoxContainer.new()
	content.name = "SectionContent"
	content.add_theme_constant_override("separation", 6)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(content)

	header_btn.pressed.connect(func():
		body.visible = not body.visible
		header_btn.text = ("▾  " if body.visible else "▸  ") + title_up
	)
	return content

func _make_menu_card(parent: Control, title: String, card_name: String = "") -> VBoxContainer:
	var pc := PanelContainer.new()
	if not card_name.is_empty():
		pc.name = card_name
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
	parent.add_child(pc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_child(vb)

	var lbl := Label.new()
	lbl.text = title.to_upper()
	lbl.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	vb.add_child(lbl)
	return vb

func _make_window(parent: Node, title: String, w: float, right_side: bool) -> VBoxContainer:
	var pc := PanelContainer.new()
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(true, false, 16.0, 14.0, 10.0, 0.96))
	if right_side:
		pc.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		pc.offset_top = 80.0
		pc.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		pc.offset_right = -12.0
	else:
		pc.set_anchors_preset(Control.PRESET_CENTER)
		pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_END if right_side else Control.GROW_DIRECTION_BOTH
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.custom_minimum_size = Vector2(w, 0.0)
	pc.add_child(vb)
	var t := Label.new()
	t.text = title.to_upper()
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	vb.add_child(t)
	return vb

func _ed_add_left_tool_panel(cl: Node, pc: Control) -> void:
	if _left_tool_stack != null and is_instance_valid(_left_tool_stack):
		pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_left_tool_stack.add_child(pc)
	else:
		pc.set_anchors_preset(Control.PRESET_TOP_LEFT)
		pc.offset_left = 10.0
		pc.offset_top = 74.0
		cl.add_child(pc)

func _ctx_bar_build(cl: Node) -> void:
	var pc := PanelContainer.new()
	pc.name = "ContextActionBar"
	pc.visible = false
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 12.0, 8.0, 8.0, 0.95))
	_ed_add_left_tool_panel(cl, pc)
	_ctx_bar = pc
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(296.0, 0.0)
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var tl := Label.new()
	tl.text = I18nScript.t("QUICK ACTIONS")
	tl.add_theme_font_size_override("font_size", 12)
	tl.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	vb.add_child(tl)
	_ctx_actions_box = VBoxContainer.new()
	_ctx_actions_box.add_theme_constant_override("separation", 6)
	vb.add_child(_ctx_actions_box)

const ICON_POOL_VP_SIZE := 320

func _is_potato_preset() -> bool:
	var ss := get_node_or_null("/root/SettingsService")
	if ss == null:
		return false
	if ss.has_method("is_potato_preset") and bool(ss.call("is_potato_preset")):
		return true
	return int(ss.get("graphics_quality_preset")) == 5

func _is_low_gpu_icons() -> bool:
	var ss := get_node_or_null("/root/SettingsService")
	if ss == null:
		return false
	if _is_potato_preset():
		return true
	if ss.has_method("is_low_gpu_mode") and bool(ss.call("is_low_gpu_mode")):
		return true
	return false

func _clear_node_children(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()

func _create_icon_preview_vp(vp_size: Vector2i) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = vp_size
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED if _is_low_gpu_icons() else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.physics_object_picking = false
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var parent: Node = _ui_layer if is_instance_valid(_ui_layer) else self
	parent.add_child(vp)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.88, 0.95)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	vp.add_child(light)
	var rig := Node3D.new()
	rig.rotation_degrees = Vector3(-20.0, -35.0, 0.0)
	vp.add_child(rig)
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 30.0
	cam.position = Vector3(0.0, 0.0, 3.0)
	rig.add_child(cam)
	var root := Node3D.new()
	vp.add_child(root)
	vp.set_meta("pivot", rig)
	return {"vp": vp, "rig": rig, "root": root}

func _build_tpl_preview_node(objs: Array) -> Node3D:
	var pivot := Node3D.new()
	var rad := 0.1
	var total_objs := objs.size()
	var step := maxi(1, int(ceil(float(total_objs) / 48.0)))
	for oi in range(0, total_objs, step):
		var od: Dictionary = objs[oi]
		var nd: Node3D = IO.build_object(od, false, false, total_objs <= 48, true)
		if nd == null:
			continue
		pivot.add_child(nd)
		var sz := Vector3.ONE
		var o_type := str(od.get("type", "block"))
		if o_type == "baked" or o_type == "carved" or o_type == "inst":
			if nd.get_child_count() > 0 and nd.get_child(0) is MeshInstance3D and (nd.get_child(0) as MeshInstance3D).mesh != null:
				sz = (nd.get_child(0) as MeshInstance3D).mesh.get_aabb().size
		else:
			sz = IO.make_mesh(o_type, IO.vec3(od.get("scale"), Vector3.ONE)).get_aabb().size
		rad = maxf(rad, nd.position.length() + sz.length() * 0.5)
	pivot.scale = Vector3.ONE * (1.45 / (rad * 2.0))
	var gcell := 0.5 * pivot.scale.x
	for nd2 in pivot.get_children():
		var nd2_node := nd2 as Node3D
		if nd2_node == null or nd2_node.get_child_count() == 0:
			continue
		var mi2 := nd2_node.get_child(0) as MeshInstance3D
		if mi2 == null:
			continue
		var m2 := mi2.material_override as StandardMaterial3D
		if m2 != null and m2.next_pass is ShaderMaterial:
			(m2.next_pass as ShaderMaterial).set_shader_parameter("cell", gcell)
	return pivot

func _build_shape_preview_node(t: String) -> Node3D:
	var container := Node3D.new()
	var mesh := IO.make_mesh(t, Vector3.ONE)
	var bb := mesh.get_aabb()
	var k := 1.45 / maxf(bb.size.length(), 0.001)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if t == "gate_sq" or t == "gate_circle":
		var smat := ShaderMaterial.new()
		smat.shader = IO.AIRLOCK_SHADER
		smat.set_shader_parameter("door_color", Vector3(0.85, 0.88, 0.92))
		smat.set_shader_parameter("accent_color", Vector3(0.95, 0.78, 0.12))
		smat.set_shader_parameter("alpha", 0.9)
		smat.set_shader_parameter("emission_mult", 0.6)
		smat.set_shader_parameter("door_size", Vector2(4.0, 4.0))
		smat.set_shader_parameter("is_circle_door", t == "gate_circle")
		smat.set_shader_parameter("is_solid", true)
		smat.set_shader_parameter("circle_visible", false)
		smat.set_shader_parameter("circle_radius", 0.0)
		mi.material_override = smat
	elif t == "sig_door_sq" or t == "sig_door_circle":
		var smat := ShaderMaterial.new()
		smat.shader = IO.SIGNAL_GATE_SHADER
		smat.set_shader_parameter("door_color", Vector3(0.88, 0.82, 0.95))
		smat.set_shader_parameter("accent_color", Vector3(0.76, 0.56, 1.0))
		smat.set_shader_parameter("alpha", 0.9)
		smat.set_shader_parameter("emission_mult", 0.6)
		smat.set_shader_parameter("door_size", Vector2(4.0, 4.0))
		smat.set_shader_parameter("is_circle_door", t == "sig_door_circle")
		smat.set_shader_parameter("is_solid", true)
		smat.set_shader_parameter("circle_visible", false)
		smat.set_shader_parameter("circle_radius", 0.0)
		mi.material_override = smat
	elif t == "sig_frame_sq" or t == "sig_frame_circle":
		var smat := ShaderMaterial.new()
		smat.shader = IO.SIGNAL_FRAME_SHADER
		smat.set_shader_parameter("frame_color", Vector3(0.76, 0.56, 1.0))
		smat.set_shader_parameter("alpha", 0.4)
		smat.set_shader_parameter("emission_mult", 0.9)
		smat.set_shader_parameter("door_size", Vector2(4.0, 4.0))
		smat.set_shader_parameter("is_circle", t == "sig_frame_circle")
		smat.set_shader_parameter("is_triggered", false)
		smat.set_shader_parameter("is_pattern", false)
		mi.material_override = smat
	elif t == "pattern_door_sq" or t == "pattern_door_circle":
		var smat := ShaderMaterial.new()
		smat.shader = IO.SIGNAL_GATE_SHADER
		smat.set_shader_parameter("door_color", Vector3(0.85, 0.95, 0.88))
		smat.set_shader_parameter("accent_color", Vector3(0.32, 0.88, 0.55))
		smat.set_shader_parameter("alpha", 0.9)
		smat.set_shader_parameter("emission_mult", 0.6)
		smat.set_shader_parameter("door_size", Vector2(4.0, 4.0))
		smat.set_shader_parameter("is_circle_door", t == "pattern_door_circle")
		smat.set_shader_parameter("is_solid", true)
		smat.set_shader_parameter("circle_visible", false)
		smat.set_shader_parameter("circle_radius", 0.0)
		mi.material_override = smat
	elif t == "pattern_frame_sq" or t == "pattern_frame_circle":
		var smat := ShaderMaterial.new()
		smat.shader = IO.SIGNAL_FRAME_SHADER
		smat.set_shader_parameter("frame_color", Vector3(0.32, 0.88, 0.55))
		smat.set_shader_parameter("alpha", 0.4)
		smat.set_shader_parameter("emission_mult", 0.9)
		smat.set_shader_parameter("door_size", Vector2(4.0, 4.0))
		smat.set_shader_parameter("is_circle", t == "pattern_frame_circle")
		smat.set_shader_parameter("is_triggered", false)
		smat.set_shader_parameter("is_pattern", true)
		mi.material_override = smat
	elif t == "oneway_door_sq" or t == "oneway_door_circle":
		var smat := ShaderMaterial.new()
		smat.shader = IO.ONEWAY_DOOR_SHADER
		smat.set_shader_parameter("door_color", Vector3(0.85, 0.84, 0.92))
		smat.set_shader_parameter("accent_color", Vector3(0.72, 0.15, 0.95))
		smat.set_shader_parameter("alpha", 0.85)
		smat.set_shader_parameter("emission_mult", 0.65)
		smat.set_shader_parameter("door_size", Vector2(4.0, 4.0))
		smat.set_shader_parameter("is_circle_door", t == "oneway_door_circle")
		mi.material_override = smat
	elif t.begins_with("duel_role_door_"):
		var is_blue := t.contains("_blue_")
		var smat := ShaderMaterial.new()
		smat.shader = IO.AIRLOCK_SHADER
		smat.set_shader_parameter("door_color", Color(0.80, 0.88, 0.96) if is_blue else Color(0.95, 0.85, 0.78))
		smat.set_shader_parameter("accent_color", Color(0.15, 0.75, 1.0) if is_blue else Color(1.0, 0.52, 0.14))
		smat.set_shader_parameter("alpha", 0.9)
		smat.set_shader_parameter("emission_mult", 0.65)
		smat.set_shader_parameter("door_size", Vector2(4.0, 4.0))
		smat.set_shader_parameter("is_circle_door", t.ends_with("_circle"))
		smat.set_shader_parameter("is_solid", true)
		smat.set_shader_parameter("circle_visible", false)
		smat.set_shader_parameter("circle_radius", 0.0)
		mi.material_override = smat
	elif t == "duel_spawn_1" or t == "duel_spawn_2" or t == "duel_zone_box" or t == "freeze_spawn_blue" or t == "freeze_spawn_orange":
		var dmat := StandardMaterial3D.new()
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if t == "duel_spawn_1" or t == "freeze_spawn_orange":
			dmat.albedo_color = Color(1.0, 0.55, 0.10, 0.85)
		elif t == "duel_spawn_2" or t == "freeze_spawn_blue":
			dmat.albedo_color = Color(0.20, 0.55, 1.0, 0.85)
		else:
			dmat.albedo_color = Color(0.10, 0.35, 0.95, 0.45)
		mi.material_override = dmat
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.8, 0.82, 0.9)
		var gm := IO.grid_material(mat.albedo_color)
		gm.set_shader_parameter("cell", 0.5 * k)
		mat.next_pass = gm
		mi.material_override = mat
	mi.scale = Vector3.ONE * k
	mi.position = -bb.get_center() * k
	container.add_child(mi)
	if t == "drone":
		mi.visible = false
		var dm: Node3D = IO.DRONE_BUILDER.build("hybrid")
		dm.scale = Vector3.ONE * k
		container.add_child(dm)
	return container

func _make_icon_placeholder_tex(is_headless: bool) -> ImageTexture:
	var sz: int = 32 if is_headless else 16
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.32, 0.38, 0.46, 0.85) if is_headless else Color(0.0, 0.0, 0.0, 0.0))
	return ImageTexture.create_from_image(img)

func _ensure_icon_pool_vp() -> bool:
	if is_instance_valid(_icon_pool_vp) and is_instance_valid(_icon_pool_root):
		return true
	if not is_inside_tree():
		return false
	var res := _create_icon_preview_vp(Vector2i(ICON_POOL_VP_SIZE, ICON_POOL_VP_SIZE))
	_icon_pool_vp = res["vp"] as SubViewport
	_icon_pool_root = res["root"] as Node3D
	return is_instance_valid(_icon_pool_vp) and is_instance_valid(_icon_pool_root)

func _enqueue_icon_render(req: Dictionary, high_priority: bool = false) -> void:
	if high_priority:
		_icon_pool_queue.push_front(req)
	else:
		_icon_pool_queue.append(req)
	if not _icon_pool_busy:
		call_deferred("_pump_icon_pool")

func _request_shape_icon(t: String) -> ImageTexture:
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var tex := _make_icon_placeholder_tex(is_headless)
	if is_headless:
		return tex
	_enqueue_icon_render({"kind": "shape", "type": t, "size": 256, "tex": tex, "owner": null, "cache_key": ""})
	return tex

func _request_tpl_icon(objs: Array, target_size: int = 320, owner: Node = null, cache_key: String = "", high_priority: bool = false) -> ImageTexture:
	if not cache_key.is_empty() and _icon_pool_cache.has(cache_key):
		var cached = _icon_pool_cache[cache_key]
		if cached is ImageTexture and is_instance_valid(cached):
			return cached as ImageTexture
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var tex := _make_icon_placeholder_tex(is_headless)
	if not cache_key.is_empty():
		if _icon_pool_cache.size() >= 256:
			_icon_pool_cache.clear()
		_icon_pool_cache[cache_key] = tex
	if is_headless:
		return tex
	_enqueue_icon_render({"kind": "tpl", "objs": objs, "size": clampi(target_size, 64, ICON_POOL_VP_SIZE), "tex": tex, "owner": owner, "cache_key": cache_key}, high_priority)
	return tex

func _pump_icon_pool() -> void:
	if _icon_pool_busy:
		return
	_icon_pool_busy = true
	while not _icon_pool_queue.is_empty():
		if not is_instance_valid(self) or not is_inside_tree():
			break
		var item: Dictionary = _icon_pool_queue.pop_front()
		var owner_obj = item.get("owner", null)
		if owner_obj != null and (not is_instance_valid(owner_obj) or (owner_obj is Node and (owner_obj as Node).is_queued_for_deletion())):
			var ckey_skip := str(item.get("cache_key", ""))
			if not ckey_skip.is_empty():
				_icon_pool_cache.erase(ckey_skip)
			continue
		if not _ensure_icon_pool_vp():
			break
		_clear_node_children(_icon_pool_root)
		var preview_nd: Node3D = null
		if str(item.get("kind", "")) == "shape":
			preview_nd = _build_shape_preview_node(str(item.get("type", "block")))
		else:
			preview_nd = _build_tpl_preview_node(item.get("objs", []) as Array)
		if preview_nd != null:
			_icon_pool_root.add_child(preview_nd)
		_icon_pool_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var tree := get_tree()
		if tree == null:
			break
		await tree.process_frame
		if not is_instance_valid(self) or not is_inside_tree():
			break
		await RenderingServer.frame_post_draw
		if not is_instance_valid(self) or not is_inside_tree():
			break
		if is_instance_valid(_icon_pool_vp) and _icon_pool_vp.get_texture() != null:
			var cap := _icon_pool_vp.get_texture().get_image()
			if cap != null and not cap.is_empty():
				var target_sz: int = int(item.get("size", 256))
				if target_sz > 0 and target_sz < cap.get_width():
					cap.resize(target_sz, target_sz, Image.INTERPOLATE_BILINEAR)
				var out_tex := item.get("tex") as ImageTexture
				if out_tex != null:
					out_tex.set_image(cap)
		_clear_node_children(_icon_pool_root)
	if is_instance_valid(_icon_pool_root):
		_clear_node_children(_icon_pool_root)
	if is_instance_valid(_icon_pool_vp):
		_icon_pool_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_icon_pool_busy = false
	if not _icon_pool_queue.is_empty() and is_instance_valid(self) and is_inside_tree():
		call_deferred("_pump_icon_pool")

func _tx_row(parent: Control, caption: String, value: float, mn: float, mx: float, st: float, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = caption
	l.custom_minimum_size = Vector2(90.0, 0.0)
	l.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	hb.add_child(l)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = st
	sl.value = value
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var vl := Label.new()
	vl.text = "%.2f" % value
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.custom_minimum_size = Vector2(48.0, 0.0)
	vl.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	sl.value_changed.connect(func(v: float):
		vl.text = "%.2f" % v
		cb.call(v)
	)
	hb.add_child(sl)
	hb.add_child(vl)
	parent.add_child(hb)

func _text_ui_build(cl: Node) -> void:
	var pc := PanelContainer.new()
	pc.name = "TextToolPanel"
	pc.visible = false
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 12.0, 10.0, 8.0, 0.95))
	_ed_add_left_tool_panel(cl, pc)
	_tx_panel = pc
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(296.0, 0.0)
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var tl := Label.new()
	tl.text = I18nScript.t("3D TEXT")
	tl.add_theme_font_size_override("font_size", 14)
	tl.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	vb.add_child(tl)
	var sub_tl := Label.new()
	sub_tl.text = I18nScript.t("Color — in right palette")
	sub_tl.theme_type_variation = &"LabelCaption"
	sub_tl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	vb.add_child(sub_tl)
	var le := LineEdit.new()
	le.text = _sel_text
	le.placeholder_text = I18nScript.t("Enter text…")
	le.max_length = 120
	le.text_changed.connect(func(s: String):
		_sel_text = s
		_rebuild_ghost()
	)
	vb.add_child(le)
	_tx_row(vb, I18nScript.t("Size"), _sel_fsize, 0.2, 10.0, 0.1, func(v: float):
		_sel_fsize = v
		_rebuild_ghost()
	)
	_tx_row(vb, I18nScript.t("Thickness"), _sel_tdepth, 0.02, 2.0, 0.02, func(v: float):
		_sel_tdepth = v
		_rebuild_ghost()
	)
	var fb := Button.new()
	fb.text = I18nScript.t("Load font…")
	fb.theme_type_variation = &"ButtonSecondary"
	fb.focus_mode = Control.FOCUS_NONE
	vb.add_child(fb)
	_tx_dlg = FileDialog.new()
	_tx_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_tx_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_tx_dlg.use_native_dialog = true
	_tx_dlg.filters = PackedStringArray([I18nScript.t("*.ttf, *.otf, *.woff, *.woff2 ; Fonts")])
	_tx_dlg.file_selected.connect(func(p: String):
		_sel_font = p
		fb.text = I18nScript.t("Font: ") + p.get_file()
		_rebuild_ghost()
	)
	add_child(_tx_dlg)
	fb.pressed.connect(func(): _tx_dlg.popup_centered_ratio(0.7))

func _pl_ui_build(cl: Node) -> void:
	var pc := PanelContainer.new()
	pc.name = "PlasticToolPanel"
	pc.visible = false
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 12.0, 10.0, 8.0, 0.95))
	_ed_add_left_tool_panel(cl, pc)
	_pl_panel = pc
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(296.0, 0.0)
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var tl := Label.new()
	tl.text = I18nScript.t("SCULPT")
	tl.add_theme_font_size_override("font_size", 14)
	tl.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	vb.add_child(tl)
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 6)
	vb.add_child(mh)
	var bg := ButtonGroup.new()
	var mode_btns: Array[Button] = []
	for mi in range(2):
		var mb := Button.new()
		mb.text = [I18nScript.t("Matter"), I18nScript.t("Move")][mi]
		mb.toggle_mode = true
		mb.button_group = bg
		mb.button_pressed = mi == _pl_mode
		mb.theme_type_variation = &"ButtonPrimary" if mi == _pl_mode else &"ButtonSecondary"
		mb.focus_mode = Control.FOCUS_NONE
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mode_idx := mi
		mb.pressed.connect(func():
			_pl_mode = mode_idx
			for idx in range(mode_btns.size()):
				mode_btns[idx].theme_type_variation = &"ButtonPrimary" if idx == _pl_mode else &"ButtonSecondary"
		)
		mode_btns.append(mb)
		mh.add_child(mb)
	for od in [[I18nScript.t("Brush shape"), PL_SHAPES, 0], [I18nScript.t("Sculpt falloff"), PL_METHODS, 1], [I18nScript.t("Brush mode"), [I18nScript.t("Push"), I18nScript.t("Pull"), I18nScript.t("Smooth", &"ed_sculpt"), I18nScript.t("Flatten")], 2]]:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var ol := Label.new()
		ol.text = str(od[0])
		ol.custom_minimum_size = Vector2(106.0, 0.0)
		ol.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		hb.add_child(ol)
		var ob := OptionButton.new()
		ob.focus_mode = Control.FOCUS_NONE
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for s in od[1]:
			var s_txt: String = str(s)
			if int(od[2]) == 0:
				ob.add_item(I18nScript.t(s_txt, &"ed_shape") if s_txt == "Square" else I18nScript.t(s_txt))
			elif int(od[2]) == 1:
				ob.add_item(I18nScript.t(s_txt))
			else:
				ob.add_item(s_txt)
		var which: int = od[2]
		ob.selected = _pl_shape if which == 0 else (_pl_method if which == 1 else _pl_bm)
		ob.item_selected.connect(func(ix: int):
			if which == 0:
				_pl_shape = ix
			elif which == 1:
				_pl_method = ix
			else:
				_pl_bm = ix
		)
		hb.add_child(ob)
		vb.add_child(hb)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 6)
	var sl := Label.new()
	sl.text = I18nScript.t("Strength")
	sl.custom_minimum_size = Vector2(106.0, 0.0)
	sl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	sh.add_child(sl)
	var ss := HSlider.new()
	ss.min_value = 1.0
	ss.max_value = 100.0
	ss.step = 1.0
	ss.value = _pl_str
	ss.focus_mode = Control.FOCUS_NONE
	ss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ss.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sv := Label.new()
	sv.text = "%d" % int(_pl_str)
	sv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sv.custom_minimum_size = Vector2(34.0, 0.0)
	sv.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	ss.value_changed.connect(func(v: float):
		_pl_str = v
		sv.text = "%d" % int(v)
	)
	sh.add_child(ss)
	sh.add_child(sv)
	vb.add_child(sh)
	_pl_size_lbl = Label.new()
	_pl_size_lbl.text = I18nScript.t("Brush size: %.2f") % _pl_r
	_pl_size_lbl.theme_type_variation = &"LabelCaption"
	_pl_size_lbl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	vb.add_child(_pl_size_lbl)
	var zh := HBoxContainer.new()
	zh.add_theme_constant_override("separation", 6)
	var zl := Label.new()
	zl.text = I18nScript.t("Size")
	zl.custom_minimum_size = Vector2(106.0, 0.0)
	zl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	zh.add_child(zl)
	var zs := HSlider.new()
	zs.min_value = 0.1
	zs.max_value = 6.0
	zs.step = 0.02
	zs.value = _pl_r
	zs.focus_mode = Control.FOCUS_NONE
	zs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	zs.value_changed.connect(func(v: float):
		_pl_r = v
		_pl_size_lbl.text = I18nScript.t("Brush size: %.2f") % _pl_r
	)
	zh.add_child(zs)
	vb.add_child(zh)
	set_meta("pl_size_sl", zs)

func _light_ui_build(cl: Node) -> void:
	var pc := PanelContainer.new()
	pc.name = "LightToolPanel"
	pc.visible = false
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 12.0, 10.0, 8.0, 0.95))
	_ed_add_left_tool_panel(cl, pc)
	_lt_panel = pc
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(296.0, 0.0)
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var tl := Label.new()
	tl.text = I18nScript.t("LIGHT")
	tl.add_theme_font_size_override("font_size", 14)
	tl.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	vb.add_child(tl)
	var sub_tl := Label.new()
	sub_tl.text = I18nScript.t("Shape color = light color")
	sub_tl.theme_type_variation = &"LabelCaption"
	sub_tl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	vb.add_child(sub_tl)
	var cb_on := CheckButton.new()
	cb_on.text = I18nScript.t("Make object emissive (Ctrl+J)")
	cb_on.focus_mode = Control.FOCUS_NONE
	cb_on.toggled.connect(func(on: bool): _lt_set_sel(on))
	vb.add_child(cb_on)
	_lt_on_cb = cb_on
	_add_slider(vb, I18nScript.t("Light intensity"), 3, 0, 0.0, 16.0, 0.1)
	_add_slider(vb, I18nScript.t("Radius"), 4, 0, 0.5, 40.0, 0.5)
	_add_slider(vb, I18nScript.t("Shape glow"), 5, 0, 0.0, 100.0, 1.0)
	var cb_dir := CheckButton.new()
	cb_dir.text = I18nScript.t("Directional light")
	cb_dir.focus_mode = Control.FOCUS_NONE
	cb_dir.toggled.connect(func(on: bool): _lt_dir_set_sel(on))
	vb.add_child(cb_dir)
	_lt_dir_cb = cb_dir
	_add_slider(vb, I18nScript.t("Focus"), 7, 0, 0.0, 100.0, 1.0)
	_lt_focus_row = vb.get_child(vb.get_child_count() - 1) as Control
	_lt_focus_row.visible = false

func _paint_btn_build(cl: Node) -> void:
	var btn := Button.new()
	btn.text = I18nScript.t("Paint Shop")
	btn.tooltip_text = I18nScript.t("Open Paint Shop: materials, brushes & decals")
	UIIcons.set_button_icon(btn, "palette", 16)
	btn.focus_mode = Control.FOCUS_NONE
	btn.theme_type_variation = &"ButtonPrimary"
	btn.custom_minimum_size = Vector2(0.0, 34.0)
	btn.visible = false
	if _ctx_actions_box != null and is_instance_valid(_ctx_actions_box):
		_ctx_actions_box.add_child(btn)
	else:
		cl.add_child(btn)
	_btn_open_paint = btn
	btn.pressed.connect(_open_pixel_painter)

func _cut_panel_build(cl: Node) -> void:
	var pc := PanelContainer.new()
	pc.name = "CutToolPanel"
	pc.visible = false
	_ed_apply_theme(pc)
	var sb := _ed_panel_sb(true, false, 12.0, 10.0, 8.0, 0.95)
	sb.border_color = UITokens.STATE_DANGER
	pc.add_theme_stylebox_override("panel", sb)
	_ed_add_left_tool_panel(cl, pc)
	_cut_panel = pc
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(296.0, 0.0)
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var tl := Label.new()
	tl.text = I18nScript.t("SHAPED CUTOUT")
	tl.add_theme_font_size_override("font_size", 14)
	tl.add_theme_color_override("font_color", UITokens.STATE_DANGER)
	vb.add_child(tl)
	var sub_tl := Label.new()
	sub_tl.text = I18nScript.t("Align silhouette and press Enter")
	sub_tl.theme_type_variation = &"LabelCaption"
	sub_tl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	vb.add_child(sub_tl)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)
	var btn_cut := Button.new()
	btn_cut.text = I18nScript.t("Apply (Enter)")
	UIIcons.set_button_icon(btn_cut, "scissors", 16)
	btn_cut.focus_mode = Control.FOCUS_NONE
	btn_cut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_cut.theme_type_variation = &"ButtonDanger"
	btn_cut.pressed.connect(_apply_cut_mode)
	hb.add_child(btn_cut)
	var btn_cancel := Button.new()
	btn_cancel.text = I18nScript.t("Cancel (Esc)")
	btn_cancel.focus_mode = Control.FOCUS_NONE
	btn_cancel.theme_type_variation = &"ButtonSecondary"
	btn_cancel.pressed.connect(_cancel_cut_mode)
	hb.add_child(btn_cancel)

func _cut_btn_build(cl: Node) -> void:
	var btn := Button.new()
	btn.text = I18nScript.t("Shaped cutout")
	UIIcons.set_button_icon(btn, "scissors", 16)
	btn.focus_mode = Control.FOCUS_NONE
	btn.theme_type_variation = &"ButtonDanger"
	btn.custom_minimum_size = Vector2(0.0, 34.0)
	btn.visible = false
	if _ctx_actions_box != null and is_instance_valid(_ctx_actions_box):
		_ctx_actions_box.add_child(btn)
	else:
		cl.add_child(btn)
	_btn_cut_shape = btn
	btn.pressed.connect(func():
		if not _selected.is_empty():
			_cut_target = _selected[0]
			_cut_target_idx = _node_idx.get(_cut_target, -1)
		_set_tool(TOOL.DELETE)
		_set_ui(UI.INV)
		_say(I18nScript.t("Select a shape or template for shaped cutout"), 3.5)
	)

func _hole_ui_build(cl: Node) -> void:
	var pc := PanelContainer.new()
	pc.name = "HoleToolPanel"
	pc.visible = false
	_ed_apply_theme(pc)
	var sb_hole := _ed_panel_sb(true, false, 12.0, 10.0, 8.0, 0.95)
	sb_hole.border_color = UITokens.STATE_DANGER
	pc.add_theme_stylebox_override("panel", sb_hole)
	_ed_add_left_tool_panel(cl, pc)
	_hole_panel = pc

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(296.0, 0.0)
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vb.add_child(hdr)
	var tl := Label.new()
	tl.text = I18nScript.t("THROUGH-HOLE")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.add_theme_font_size_override("font_size", 14)
	tl.add_theme_color_override("font_color", UITokens.STATE_DANGER)
	hdr.add_child(tl)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.theme_type_variation = &"ButtonGhost"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28.0, 28.0)
	close_btn.pressed.connect(func(): _toggle_hole_mode(0))
	hdr.add_child(close_btn)

	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 6)
	vb.add_child(fh)
	var fl := Label.new()
	fl.text = I18nScript.t("Shape")
	fl.custom_minimum_size = Vector2(82.0, 0.0)
	fl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	fh.add_child(fl)
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sel_ix := 0
	for i in range(HOLE_SHAPES.size()):
		var sd: Dictionary = HOLE_SHAPES[i]
		var h_nm: String = str(sd["name"])
		opt.add_item(I18nScript.t(h_nm, &"ed_shape") if h_nm == "Square" else I18nScript.t(h_nm))
		if str(sd["id"]) == _hole_shape:
			sel_ix = i
	opt.selected = sel_ix
	opt.item_selected.connect(func(ix: int):
		if ix >= 0 and ix < HOLE_SHAPES.size():
			_hole_shape = str(HOLE_SHAPES[ix]["id"])
			_hole_preview_shape = ""
			_hole_preview_update()
	)
	_hole_shape_opt = opt
	fh.add_child(opt)

	var ah := HBoxContainer.new()
	ah.add_theme_constant_override("separation", 6)
	vb.add_child(ah)
	var al := Label.new()
	al.text = I18nScript.t("Rotate")
	al.custom_minimum_size = Vector2(82.0, 0.0)
	al.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	ah.add_child(al)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 360.0
	sl.step = 1.0
	sl.value = _hole_angle
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(140.0, 20.0)
	var av := Label.new()
	av.text = "%d°" % int(_hole_angle)
	av.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	av.custom_minimum_size = Vector2(44.0, 0.0)
	av.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	sl.value_changed.connect(func(v: float):
		_hole_angle = v
		av.text = "%d°" % int(v)
		_hole_preview_update()
	)
	_hole_angle_slider = sl
	_hole_angle_lbl = av
	ah.add_child(sl)
	ah.add_child(av)

	var cb_view := CheckButton.new()
	cb_view.text = I18nScript.t("Along camera view")
	cb_view.button_pressed = _hole_view_dir
	cb_view.focus_mode = Control.FOCUS_NONE
	cb_view.toggled.connect(func(on: bool):
		_hole_view_dir = on
		_hole_preview_update()
	)
	vb.add_child(cb_view)

	var tbtn := Button.new()
	tbtn.text = I18nScript.t("Through-holes (H)")
	tbtn.toggle_mode = true
	tbtn.button_pressed = _hole_mode
	tbtn.theme_type_variation = &"ButtonDanger" if _hole_mode else &"ButtonSecondary"
	tbtn.focus_mode = Control.FOCUS_NONE
	tbtn.custom_minimum_size = Vector2(0.0, 34.0)
	tbtn.visible = false
	tbtn.pressed.connect(func(): _toggle_hole_mode())
	if _ctx_actions_box != null and is_instance_valid(_ctx_actions_box):
		_ctx_actions_box.add_child(tbtn)
	else:
		cl.add_child(tbtn)
	_hole_toggle_btn = tbtn

func _add_arena_dim(parent: Control, caption: String, min_v: float, max_v: float, cur_v: float, cb: Callable) -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = caption
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var v := Label.new()
	v.custom_minimum_size = Vector2(54.0, 0.0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	v.text = I18nScript.t("%d m") % int(cur_v)
	hb.add_child(v)
	vb.add_child(hb)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = 1.0
	sl.value = cur_v
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(0.0, 20.0)
	sl.value_changed.connect(func(x: float):
		v.text = I18nScript.t("%d m") % int(x)
		cb.call(x)
	)
	vb.add_child(sl)
	parent.add_child(vb)

func _sprint_ui_build(cl: Node) -> void:
	var pc_left := PanelContainer.new()
	pc_left.name = "SprintToolPanel"
	pc_left.visible = false
	_ed_apply_theme(pc_left)
	pc_left.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 12.0, 10.0, 8.0, 0.95))
	_ed_add_left_tool_panel(cl, pc_left)
	_sprint_panel_left = pc_left

	var vb_l := VBoxContainer.new()
	vb_l.custom_minimum_size = Vector2(296.0, 0.0)
	vb_l.add_theme_constant_override("separation", 6)
	pc_left.add_child(vb_l)

	var t_title := Label.new()
	t_title.text = I18nScript.t("SPRINT MODE")
	t_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_title.add_theme_font_size_override("font_size", 14)
	t_title.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	vb_l.add_child(t_title)

	var btn_a := Button.new()
	btn_a.text = I18nScript.t("Place Point A (Start)")
	btn_a.theme_type_variation = &"ButtonSecondary"
	UIIcons.set_button_icon(btn_a, "dot_green", 14)
	btn_a.focus_mode = Control.FOCUS_NONE
	btn_a.pressed.connect(_sprint_set_point_a)
	vb_l.add_child(btn_a)

	var btn_b := Button.new()
	btn_b.text = I18nScript.t("Place Point B (Finish)")
	btn_b.theme_type_variation = &"ButtonSecondary"
	UIIcons.set_button_icon(btn_b, "dot_blue", 14)
	btn_b.focus_mode = Control.FOCUS_NONE
	btn_b.pressed.connect(_sprint_set_point_b)
	vb_l.add_child(btn_b)

	var hb_sh := HBoxContainer.new()
	hb_sh.add_theme_constant_override("separation", 6)
	var l_sh := Label.new()
	l_sh.text = I18nScript.t("Shape:")
	l_sh.theme_type_variation = &"LabelCaption"
	l_sh.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	hb_sh.add_child(l_sh)
	var b_sh_box := Button.new()
	b_sh_box.text = I18nScript.t("Box")
	b_sh_box.theme_type_variation = &"ButtonSecondary"
	UIIcons.set_button_icon(b_sh_box, "square_filled", 14)
	b_sh_box.focus_mode = Control.FOCUS_NONE
	b_sh_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sh_box.pressed.connect(func(): _sprint_set_finish_shape("box"))
	hb_sh.add_child(b_sh_box)
	var b_sh_sp := Button.new()
	b_sh_sp.text = I18nScript.t("Sphere")
	b_sh_sp.theme_type_variation = &"ButtonSecondary"
	UIIcons.set_button_icon(b_sh_sp, "circle_outline", 14)
	b_sh_sp.focus_mode = Control.FOCUS_NONE
	b_sh_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sh_sp.pressed.connect(func(): _sprint_set_finish_shape("sphere"))
	hb_sh.add_child(b_sh_sp)
	vb_l.add_child(hb_sh)

	_sprint_dist_lbl = Label.new()
	_sprint_dist_lbl.text = I18nScript.t("Distance: 0.0 m")
	_sprint_dist_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sprint_dist_lbl.theme_type_variation = &"LabelCaption"
	_sprint_dist_lbl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	vb_l.add_child(_sprint_dist_lbl)

	var sep_spd := HSeparator.new()
	vb_l.add_child(sep_spd)

	var l_spd_title := Label.new()
	l_spd_title.text = I18nScript.t("Time scale:")
	l_spd_title.theme_type_variation = &"LabelCaption"
	l_spd_title.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	vb_l.add_child(l_spd_title)

	_sprint_speed_lbl = Label.new()
	_sprint_speed_lbl.text = I18nScript.t("100% (1.0x — Normal)")
	_sprint_speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sprint_speed_lbl.add_theme_font_size_override("font_size", 13)
	_sprint_speed_lbl.add_theme_color_override("font_color", UITokens.STATE_SUCCESS)
	vb_l.add_child(_sprint_speed_lbl)

	var hb_spd_btn := HBoxContainer.new()
	hb_spd_btn.add_theme_constant_override("separation", 3)
	for spd_pair in [["1x", 1.0], ["0.75x", 0.75], ["0.5x", 0.5], ["0.33x", 0.333], ["0.25x", 0.25]]:
		var b_spd := Button.new()
		b_spd.text = spd_pair[0]
		b_spd.theme_type_variation = &"ButtonSecondary"
		b_spd.focus_mode = Control.FOCUS_NONE
		b_spd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_spd.custom_minimum_size = Vector2(0.0, 26.0)
		var s_val: float = spd_pair[1]
		b_spd.pressed.connect(func(): _sprint_set_time_scale(s_val))
		hb_spd_btn.add_child(b_spd)
	vb_l.add_child(hb_spd_btn)

	var h_sl := HSlider.new()
	h_sl.min_value = 0.2
	h_sl.max_value = 1.0
	h_sl.step = 0.05
	h_sl.value = _sprint_time_scale
	h_sl.focus_mode = Control.FOCUS_NONE
	h_sl.value_changed.connect(func(v: float): _sprint_set_time_scale(v))
	_sprint_speed_slider = h_sl
	vb_l.add_child(h_sl)

	var btn_start := Button.new()
	btn_start.text = I18nScript.t("START RUN (F5)")
	UIIcons.set_button_icon(btn_start, "rocket", 16)
	btn_start.focus_mode = Control.FOCUS_NONE
	btn_start.custom_minimum_size = Vector2(0.0, 36.0)
	btn_start.theme_type_variation = &"ButtonPrimary"
	btn_start.pressed.connect(_sprint_start)
	vb_l.add_child(btn_start)

	var vb_r := _make_window(cl, I18nScript.t("SPRINT: RUNS"), 340.0, true)
	_sprint_panel_right = vb_r.get_parent() as Control
	_sprint_panel_right_vb = vb_r
	_sprint_panel_right.visible = false
	_sprint_confirm_dialog = null
	_sprint_confirm_msg = null

func _sprint_update_right_panel() -> void:
	if _sprint_panel_right_vb == null or not is_instance_valid(_sprint_panel_right_vb):
		return
	for ch in _sprint_panel_right_vb.get_children():
		ch.queue_free()

	if not (_data.get("sprints") is Array):
		_data["sprints"] = []
	if _data["sprints"].is_empty():
		_data["sprints"].append({
			"name": I18nScript.t("Main"),
			"pos_a": [_sprint_pos_a.x, _sprint_pos_a.y, _sprint_pos_a.z],
			"pos_b": [_sprint_pos_b.x, _sprint_pos_b.y, _sprint_pos_b.z],
			"scale_b": [1.0, 1.0, 1.0],
			"rot_b": [0.0, 0.0, 0.0],
			"best_time": -1.0,
			"attempts": []
		})
		_sprint_cur_idx = 0

	if _sprint_view_mode == 0:
		var t_head := Label.new()
		t_head.text = I18nScript.t("RUN LIST")
		t_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_head.add_theme_font_size_override("font_size", 15)
		t_head.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
		_sprint_panel_right_vb.add_child(t_head)

		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(0.0, 260.0)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_sprint_panel_right_vb.add_child(sc)

		var list_vb := VBoxContainer.new()
		list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list_vb.add_theme_constant_override("separation", 6)
		sc.add_child(list_vb)

		var sprints: Array = _data["sprints"]
		for i in range(sprints.size()):
			var sp: Dictionary = sprints[i]
			var run_name: String = str(sp.get("name", I18nScript.t("Run %d") % (i + 1)))
			var best: float = float(sp.get("best_time", -1.0))
			var time_txt := (I18nScript.t("%.3f s") % best) if best > 0.0 else I18nScript.t("no time")
			var att_cnt: int = (sp.get("attempts", []) as Array).size()

			var b_run := Button.new()
			b_run.text = ""
			b_run.focus_mode = Control.FOCUS_NONE
			b_run.custom_minimum_size = Vector2(0.0, 36.0)
			var sb_norm := _ed_btn_sb(UITokens.BG_PANEL_ALT, UITokens.BORDER_DEFAULT, 6.0, 10.0, 6.0)
			var sb_hov := _ed_btn_sb(UITokens.BG_PANEL_ALT.lightened(0.08), UITokens.ACCENT_PRIMARY, 6.0, 10.0, 6.0)
			b_run.add_theme_stylebox_override("normal", sb_norm)
			b_run.add_theme_stylebox_override("hover", sb_hov)
			b_run.add_theme_stylebox_override("pressed", sb_hov)

			var row_mc := MarginContainer.new()
			row_mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			row_mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_mc.add_theme_constant_override("margin_left", 10)
			row_mc.add_theme_constant_override("margin_right", 10)
			b_run.add_child(row_mc)

			var row_hb := HBoxContainer.new()
			row_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_hb.add_theme_constant_override("separation", 6)
			row_mc.add_child(row_hb)

			var ico_tr := TextureRect.new()
			ico_tr.texture = UIIcons.get_icon("timer")
			ico_tr.custom_minimum_size = Vector2(14.0, 14.0)
			ico_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ico_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ico_tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ico_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ico_tr.modulate = UITokens.TEXT_PRIMARY
			row_hb.add_child(ico_tr)

			var lbl_name := Label.new()
			lbl_name.text = run_name
			lbl_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lbl_name.clip_text = true
			lbl_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			lbl_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl_name.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
			row_hb.add_child(lbl_name)

			var lbl_stats := Label.new()
			lbl_stats.text = "%s (%d)" % [time_txt, att_cnt]
			lbl_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			lbl_stats.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lbl_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl_stats.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
			row_hb.add_child(lbl_stats)

			b_run.mouse_entered.connect(func():
				ico_tr.modulate = UITokens.ACCENT_PRIMARY
				lbl_name.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
				lbl_stats.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
			)
			b_run.mouse_exited.connect(func():
				ico_tr.modulate = UITokens.TEXT_PRIMARY
				lbl_name.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
				lbl_stats.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
			)
			b_run.pressed.connect(func():
				_sprint_cur_idx = i
				_sprint_load_current_run()
				_sprint_view_mode = 1
				_sprint_update_right_panel()
			)
			list_vb.add_child(b_run)

		var b_add := Button.new()
		b_add.text = I18nScript.t("Add new run")
		b_add.theme_type_variation = &"ButtonPrimary"
		UIIcons.set_button_icon(b_add, "plus", 14)
		b_add.focus_mode = Control.FOCUS_NONE
		b_add.pressed.connect(_sprint_add_run)
		_sprint_panel_right_vb.add_child(b_add)

	else:
		var b_back := Button.new()
		b_back.text = I18nScript.t("← Back to runs")
		b_back.theme_type_variation = &"ButtonSecondary"
		b_back.focus_mode = Control.FOCUS_NONE
		b_back.pressed.connect(func():
			_sprint_view_mode = 0
			_sprint_update_right_panel()
		)
		_sprint_panel_right_vb.add_child(b_back)

		if _sprint_cur_idx < 0 or _sprint_cur_idx >= _data["sprints"].size():
			_sprint_cur_idx = 0
		var cur_sp: Dictionary = _data["sprints"][_sprint_cur_idx]

		var hb_name := HBoxContainer.new()
		var l_name := Label.new()
		l_name.text = I18nScript.t("Name:")
		l_name.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		hb_name.add_child(l_name)
		var le_name := LineEdit.new()
		le_name.text = str(cur_sp.get("name", I18nScript.t("Run")))
		le_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le_name.text_changed.connect(func(new_text: String):
			_sprint_rename_run(new_text)
		)
		hb_name.add_child(le_name)
		_sprint_panel_right_vb.add_child(hb_name)

		var best_panel := PanelContainer.new()
		best_panel.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 10.0, 8.0, 8.0, 0.92))
		_sprint_panel_right_vb.add_child(best_panel)

		var bp_vb := VBoxContainer.new()
		bp_vb.add_theme_constant_override("separation", 2)
		best_panel.add_child(bp_vb)

		var l_best_caption := Label.new()
		l_best_caption.text = I18nScript.t("BEST TIME")
		l_best_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_best_caption.add_theme_font_size_override("font_size", 12)
		l_best_caption.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
		bp_vb.add_child(l_best_caption)

		var l_best_val := Label.new()
		var b_val: float = float(cur_sp.get("best_time", -1.0))
		l_best_val.text = (I18nScript.t("%.3f sec") % b_val) if b_val > 0.0 else "--:--.---"
		l_best_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_best_val.add_theme_font_size_override("font_size", 28)
		l_best_val.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY if b_val > 0.0 else UITokens.TEXT_SECONDARY)
		bp_vb.add_child(l_best_val)
		_sprint_best_ui_lbl = l_best_val

		var dist: float = _sprint_pos_a.distance_to(_sprint_pos_b)
		var l_dist_info := Label.new()
		l_dist_info.text = I18nScript.t("Distance: %.1f m") % dist
		l_dist_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_dist_info.theme_type_variation = &"LabelCaption"
		l_dist_info.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		_sprint_panel_right_vb.add_child(l_dist_info)

		var l_att_title := Label.new()
		l_att_title.text = I18nScript.t("Attempt history (click — trajectory):")
		l_att_title.add_theme_font_size_override("font_size", 13)
		l_att_title.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		_sprint_panel_right_vb.add_child(l_att_title)

		if _sprint_selected_attempt != -1:
			var hb_sel_info := HBoxContainer.new()
			hb_sel_info.add_theme_constant_override("separation", 6)
			var l_sel := Label.new()
			l_sel.text = I18nScript.t("Attempt #%d trajectory") % (_sprint_selected_attempt + 1)
			l_sel.theme_type_variation = &"LabelCaption"
			l_sel.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
			l_sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb_sel_info.add_child(l_sel)

			var b_reset_path := Button.new()
			b_reset_path.text = I18nScript.t("Best")
			b_reset_path.theme_type_variation = &"ButtonSecondary"
			UIIcons.set_button_icon(b_reset_path, "trophy", 14)
			b_reset_path.focus_mode = Control.FOCUS_NONE
			b_reset_path.tooltip_text = I18nScript.t("Show record trajectory again")
			b_reset_path.pressed.connect(func(): _sprint_show_attempt_path(-1))
			hb_sel_info.add_child(b_reset_path)
			_sprint_panel_right_vb.add_child(hb_sel_info)

		var att_sc := ScrollContainer.new()
		att_sc.custom_minimum_size = Vector2(0.0, 180.0)
		att_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_sprint_panel_right_vb.add_child(att_sc)

		var att_vb := VBoxContainer.new()
		att_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		att_vb.add_theme_constant_override("separation", 4)
		att_sc.add_child(att_vb)
		_sprint_history_vb = att_vb

		var attempts: Array = cur_sp.get("attempts", [])
		if attempts.is_empty():
			var l_empty := Label.new()
			l_empty.text = I18nScript.t("(no recorded attempts yet)")
			l_empty.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
			att_vb.add_child(l_empty)
		else:
			for a_idx in range(attempts.size()):
				var att = attempts[a_idx]
				var t_val: float = float(att.get("time", 0.0)) if att is Dictionary else float(att)
				var d_val: String = str(att.get("date", "")) if att is Dictionary else ""
				var spd_val: float = float(att.get("speed", 1.0)) if att is Dictionary else 1.0
				var spd_badge: String = ""
				if spd_val < 0.98:
					spd_badge = " [%.2fx]" % spd_val

				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 6)

				var b_item := Button.new()
				b_item.focus_mode = Control.FOCUS_NONE
				b_item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b_item.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b_item.custom_minimum_size = Vector2(0.0, 26.0)
				b_item.tooltip_text = I18nScript.t("Show this attempt trajectory (green line)")

				var is_best := (b_val > 0.0 and absf(t_val - b_val) < 0.001)
				var is_sel := (_sprint_selected_attempt == a_idx)
				if is_best:
					UIIcons.set_button_icon(b_item, "star", 13)
				var pre := "#" if is_best else "   #"
				b_item.text = I18nScript.t("%s%d  ·  %.3f s%s  %s") % [pre, a_idx + 1, t_val, spd_badge, ("(%s)" % d_val if d_val != "" else "")]

				var item_fill: Color = UITokens.BG_PANEL_ALT if (is_sel or is_best) else Color(UITokens.BG_PANEL.r, UITokens.BG_PANEL.g, UITokens.BG_PANEL.b, 0.85)
				var item_border: Color = UITokens.ACCENT_PRIMARY if is_sel else (Color(1.0, 0.85, 0.2, 0.75) if is_best else UITokens.BORDER_DEFAULT)
				var sb_item := _ed_btn_sb(item_fill, item_border, 4.0, 6.0, 4.0)
				sb_item.border_width = 2.0 if is_sel else 1.0
				b_item.add_theme_stylebox_override("normal", sb_item)

				var sb_hover := sb_item.duplicate() as ChamferStyleBox
				sb_hover.fill_color = sb_hover.fill_color.lightened(0.12)
				sb_hover.border_color = UITokens.BORDER_HOVER
				b_item.add_theme_stylebox_override("hover", sb_hover)

				if is_best:
					b_item.add_theme_color_override("font_color", Color(1.0, 0.9, 0.2))
				if is_sel:
					b_item.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)

				var cur_a := a_idx
				b_item.pressed.connect(func(): _sprint_show_attempt_path(cur_a))
				row.add_child(b_item)

				var b_del := Button.new()
				b_del.text = "✕"
				b_del.focus_mode = Control.FOCUS_NONE
				b_del.custom_minimum_size = Vector2(28.0, 24.0)
				b_del.theme_type_variation = &"ButtonDanger"
				var del_att_idx := a_idx
				b_del.pressed.connect(func():
					_ed_confirm_dialog(I18nScript.t("DELETE ATTEMPT"), I18nScript.t("Delete attempt #%d (%.3f s)?") % [del_att_idx + 1, t_val], func():
						_sprint_delete_attempt(del_att_idx)
					, true)
				)
				row.add_child(b_del)

				att_vb.add_child(row)

		if _data["sprints"].size() > 1:
			var b_del_run := Button.new()
			b_del_run.text = I18nScript.t("Delete this run")
			UIIcons.set_button_icon(b_del_run, "trash", 14)
			b_del_run.focus_mode = Control.FOCUS_NONE
			b_del_run.theme_type_variation = &"ButtonDanger"
			var del_run_idx := _sprint_cur_idx
			b_del_run.pressed.connect(func():
				_ed_confirm_dialog(I18nScript.t("DELETE RUN"), I18nScript.t("Delete entire run \"%s\"?") % str(cur_sp.get("name", I18nScript.t("Run"))), func():
					_sprint_delete_run(del_run_idx)
				, true)
			)
			_sprint_panel_right_vb.add_child(b_del_run)


func _spd_ui_build(cl: Node) -> void:
	var pc := PanelContainer.new()
	pc.name = "SpeedPanel"
	pc.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pc.offset_bottom = -6.0

	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(false, false, 14.0, 5.0, 6.0, 0.92))
	cl.add_child(pc)
	_spd_panel = pc

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	pc.add_child(hb)

	var btn_c := Button.new()
	btn_c.text = "[C]"
	btn_c.tooltip_text = I18nScript.t("Toggle Speed 1 / Speed 2 (key C)")
	btn_c.focus_mode = Control.FOCUS_NONE
	btn_c.custom_minimum_size = Vector2(36.0, 24.0)
	btn_c.pressed.connect(func():
		_speed2 = !_speed2
		_say(I18nScript.t("Speed ") + ("2" if _speed2 else "1"), 1.0)
	)
	hb.add_child(btn_c)

	_spd_tag1 = Label.new()
	_spd_tag1.text = "1:"
	_spd_tag1.tooltip_text = I18nScript.t("Speed 1")
	hb.add_child(_spd_tag1)

	_spd_sl1 = HSlider.new()
	_spd_sl1.min_value = 0.02
	_spd_sl1.max_value = 10.0
	_spd_sl1.step = 0.02
	_spd_sl1.value = _move_mult
	_spd_sl1.custom_minimum_size = Vector2(165.0, 20.0)
	_spd_sl1.focus_mode = Control.FOCUS_NONE
	_spd_sl1.value_changed.connect(func(v: float):
		_move_mult = v
		if _spd_lbl1:
			_spd_lbl1.text = "%.2fx" % v
	)
	hb.add_child(_spd_sl1)

	_spd_lbl1 = Label.new()
	_spd_lbl1.text = "%.2fx" % _move_mult
	_spd_lbl1.custom_minimum_size = Vector2(52.0, 0.0)
	hb.add_child(_spd_lbl1)

	var sep := VSeparator.new()
	hb.add_child(sep)

	_spd_tag2 = Label.new()
	_spd_tag2.text = "2:"
	_spd_tag2.tooltip_text = I18nScript.t("Speed 2 (toggle with C)")
	hb.add_child(_spd_tag2)

	_spd_sl2 = HSlider.new()
	_spd_sl2.min_value = 0.02
	_spd_sl2.max_value = 10.0
	_spd_sl2.step = 0.02
	_spd_sl2.value = _move_mult2
	_spd_sl2.custom_minimum_size = Vector2(165.0, 20.0)
	_spd_sl2.focus_mode = Control.FOCUS_NONE
	_spd_sl2.value_changed.connect(func(v: float):
		_move_mult2 = v
		if _spd_lbl2:
			_spd_lbl2.text = "%.2fx" % v
	)
	hb.add_child(_spd_sl2)

	_spd_lbl2 = Label.new()
	_spd_lbl2.text = "%.2fx" % _move_mult2
	_spd_lbl2.custom_minimum_size = Vector2(52.0, 0.0)
	hb.add_child(_spd_lbl2)

func _spawn_dir_ui_build(cl: Node) -> void:
	var pc := PanelContainer.new()
	pc.name = "SpawnDirPanel"
	pc.visible = false
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 12.0, 10.0, 8.0, 0.95))
	_ed_add_left_tool_panel(cl, pc)
	_spawn_dir_panel = pc

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(296.0, 0.0)
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	var tl := Label.new()
	tl.text = I18nScript.t("SPAWN DIRECTION")
	tl.add_theme_font_size_override("font_size", 14)
	tl.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)
	_spawn_dir_angle_lbl = Label.new()
	_spawn_dir_angle_lbl.text = "0°"
	_spawn_dir_angle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_spawn_dir_angle_lbl.add_theme_font_size_override("font_size", 16)
	_spawn_dir_angle_lbl.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	hdr.add_child(_spawn_dir_angle_lbl)
	vb.add_child(hdr)

	_spawn_dir_target_lbl = Label.new()
	_spawn_dir_target_lbl.text = ""
	_spawn_dir_target_lbl.theme_type_variation = &"LabelCaption"
	_spawn_dir_target_lbl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	vb.add_child(_spawn_dir_target_lbl)

	var ang_hb := HBoxContainer.new()
	ang_hb.add_theme_constant_override("separation", 6)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 359.0
	sl.step = 1.0
	sl.value = 0.0
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sp := SpinBox.new()
	sp.min_value = 0.0
	sp.max_value = 359.0
	sp.step = 1.0
	sp.value = 0.0
	sp.suffix = "°"
	sp.custom_minimum_size = Vector2(76.0, 0.0)
	sp.get_line_edit().text_submitted.connect(func(_t: String): sp.release_focus())
	sl.value_changed.connect(func(v: float):
		if _spawn_dir_ui_syncing:
			return
		var need_undo := (not _spawn_dir_sl_undo_pushed) and (not _spawn_dir_get_selected_nodes().is_empty())
		if need_undo:
			_spawn_dir_sl_undo_pushed = true
		_spawn_dir_set_yaw(v, need_undo)
	)
	sl.drag_ended.connect(func(_c: bool):
		_spawn_dir_sl_undo_pushed = false
	)
	sp.value_changed.connect(func(v: float):
		if _spawn_dir_ui_syncing:
			return
		_spawn_dir_set_yaw(v, true)
	)
	ang_hb.add_child(sl)
	ang_hb.add_child(sp)
	_spawn_dir_sl = sl
	_spawn_dir_sp = sp
	vb.add_child(ang_hb)

	var step_hb := HBoxContainer.new()
	step_hb.add_theme_constant_override("separation", 4)
	for s_def in [["-90°", -90.0], ["-45°", -45.0], ["+45°", 45.0], ["+90°", 90.0], ["180°", 180.0]]:
		var sb := Button.new()
		sb.text = str(s_def[0])
		sb.theme_type_variation = &"ButtonSecondary"
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.focus_mode = Control.FOCUS_NONE
		sb.add_theme_font_size_override("font_size", 12)
		var d_val: float = float(s_def[1])
		sb.pressed.connect(func(): _spawn_dir_add_delta(d_val))
		step_hb.add_child(sb)
	vb.add_child(step_hb)

	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 4)
	var b_ctr := Button.new()
	b_ctr.text = I18nScript.t("To center")
	b_ctr.theme_type_variation = &"ButtonSecondary"
	b_ctr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ctr.focus_mode = Control.FOCUS_NONE
	b_ctr.add_theme_font_size_override("font_size", 12)
	b_ctr.pressed.connect(func(): _spawn_dir_face_center())
	act_hb.add_child(b_ctr)

	var b_cam := Button.new()
	b_cam.text = I18nScript.t("Match camera")
	b_cam.theme_type_variation = &"ButtonSecondary"
	b_cam.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_cam.focus_mode = Control.FOCUS_NONE
	b_cam.add_theme_font_size_override("font_size", 12)
	b_cam.pressed.connect(func(): _spawn_dir_face_camera())
	act_hb.add_child(b_cam)

	var b_pair := Button.new()
	b_pair.text = I18nScript.t("Face each other")
	b_pair.theme_type_variation = &"ButtonPrimary"
	b_pair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_pair.focus_mode = Control.FOCUS_NONE
	b_pair.add_theme_font_size_override("font_size", 12)
	b_pair.pressed.connect(func(): _spawn_dir_face_each_other())
	_spawn_dir_btn_pair = b_pair
	act_hb.add_child(b_pair)
	vb.add_child(act_hb)

func _refresh_protect_ui() -> void:
	var st: String = str(_data.get("_sig_status", AuthorCrypto.SIG_UNSIGNED))
	var aid: String = str(_data.get("_author_id", ""))
	var my_aid: String = AuthorCrypto.get_my_author_id()
	var code: String = IO.get_map_code(_data)
	var prot: bool = bool(_data.get("protected", false))
	if _protect_chk:
		_protect_chk.set_pressed_no_signal(prot)
		_protect_chk.disabled = _foreign_locked
	if _copy_btn:
		_copy_btn.visible = _foreign_locked
	if _name_edit:
		_name_edit.editable = not _foreign_locked
	if _protect_info:
		var lines: PackedStringArray = []
		if _foreign_locked:
			if st == AuthorCrypto.SIG_INVALID:
				lines.append(I18nScript.t("Protection: SIGNATURE BROKEN (read-only)"))
				_protect_info.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
			else:
				lines.append(I18nScript.t("Protection: third-party map, read-only (Author ID: %s)") % AuthorCrypto.format_code(aid))
				_protect_info.add_theme_color_override("font_color", Color(1.0, 0.8, 0.35))
		elif st == AuthorCrypto.SIG_VALID and prot:
			lines.append(I18nScript.t("Protection: active | Your ID: %s") % AuthorCrypto.format_code(aid))
			_protect_info.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55))
		else:
			lines.append(I18nScript.t("Protection: off | Your ID: %s") % AuthorCrypto.format_code(my_aid))
			_protect_info.remove_theme_color_override("font_color")
		if not code.is_empty():
			lines.append(I18nScript.t("Map code: %s") % code)
		_protect_info.text = "\n".join(lines)

func _sync_bounds_ui() -> void:
	if _bounds_wall_cfg_box == null or not is_instance_valid(_bounds_wall_cfg_box):
		return
	_bounds_ui_syncing = true
	var b: Dictionary = IO.get_bounds(_data)
	var is_duel: bool = (IO.get_map_type(_data) == IO.MAP_TYPE_DUEL)
	var dm: String = str(b.get("duel_zone_mode", IO.DUEL_ZONE_MODE_WALL))
	var is_shrink: bool = is_duel and dm == IO.DUEL_ZONE_MODE_SHRINK
	if is_instance_valid(_bounds_duel_btn_wall):
		_bounds_duel_btn_wall.theme_type_variation = &"ButtonPrimary" if dm == IO.DUEL_ZONE_MODE_WALL else &"ButtonSecondary"
	if is_instance_valid(_bounds_duel_btn_shrink):
		_bounds_duel_btn_shrink.theme_type_variation = &"ButtonPrimary" if is_shrink else &"ButtonSecondary"
	if is_instance_valid(_bounds_duel_shrink_box):
		_bounds_duel_shrink_box.visible = is_shrink
		if is_shrink:
			var r0_v: float = clampf(float(b.get("shrink_r0", IO.DUEL_SHRINK_R0_DEFAULT)), IO.DUEL_SHRINK_R0_MIN, IO.DUEL_SHRINK_R0_MAX)
			var rmin_v: float = clampf(float(b.get("shrink_r_min", 0.0)), 0.0, r0_v)
			if is_instance_valid(_bounds_shrink_r0_sl):
				_bounds_shrink_r0_sl.set_value_no_signal(r0_v)
			if is_instance_valid(_bounds_shrink_r0_sp):
				_bounds_shrink_r0_sp.set_value_no_signal(r0_v)
			if is_instance_valid(_bounds_shrink_rmin_sl):
				_bounds_shrink_rmin_sl.max_value = r0_v
				_bounds_shrink_rmin_sl.set_value_no_signal(rmin_v)
			if is_instance_valid(_bounds_shrink_rmin_sp):
				_bounds_shrink_rmin_sp.max_value = r0_v
				_bounds_shrink_rmin_sp.set_value_no_signal(rmin_v)
			var sh_pos_arr: Array = b.get("pos", [0.0, 20.0, 0.0])
			for ax_sh in range(3):
				if ax_sh < _bounds_shrink_pos_spins.size() and is_instance_valid(_bounds_shrink_pos_spins[ax_sh]) and sh_pos_arr.size() >= 3:
					(_bounds_shrink_pos_spins[ax_sh] as SpinBox).set_value_no_signal(float(sh_pos_arr[ax_sh]))
	_bounds_wall_cfg_box.visible = not is_shrink
	var en: bool = bool(b.get("enabled", true))
	if is_instance_valid(_bounds_chk_enabled):
		_bounds_chk_enabled.set_pressed_no_signal(en)
	if is_instance_valid(_bounds_controls_box):
		_bounds_controls_box.visible = en
	var sh: String = str(b.get("shape", IO.BOUNDS_SHAPE_BOX))
	for sk in _bounds_shape_btns.keys():
		var sb_btn := _bounds_shape_btns[sk] as Button
		if is_instance_valid(sb_btn):
			sb_btn.theme_type_variation = &"ButtonPrimary" if str(sk) == sh else &"ButtonSecondary"
	if is_instance_valid(_bounds_shape_hint_lbl):
		if sh == IO.BOUNDS_SHAPE_SPHERE:
			_bounds_shape_hint_lbl.text = I18nScript.t("Sphere: move, rotate, and ellipsoid scale on X/Y/Z.")
		elif sh == IO.BOUNDS_SHAPE_CYLINDER:
			_bounds_shape_hint_lbl.text = I18nScript.t("Cylinder: X/Z oval, Y height, Y-only rotation.")
		else:
			_bounds_shape_hint_lbl.text = I18nScript.t("Box: move, rotate, and resize sides.")
	var sz_arr: Array = b.get("size", [IO.DEFAULT_OPEN_BOUNDS_SIZE.x, IO.DEFAULT_OPEN_BOUNDS_SIZE.y, IO.DEFAULT_OPEN_BOUNDS_SIZE.z])
	var pos_arr: Array = b.get("pos", [0.0, IO.DEFAULT_OPEN_BOUNDS_SIZE.y * 0.5, 0.0])
	var rot_arr: Array = b.get("rot", [0.0, 0.0, 0.0])
	var tilted_box: bool = (sh == IO.BOUNDS_SHAPE_BOX) and rot_arr.size() >= 3 and (absf(float(rot_arr[0])) > 0.01 or absf(float(rot_arr[2])) > 0.01)
	var has_ceil: bool = bool(b.get("ceiling", true))
	if is_instance_valid(_bounds_chk_ceil):
		_bounds_chk_ceil.visible = (sh == IO.BOUNDS_SHAPE_BOX)
		_bounds_chk_ceil.disabled = tilted_box
		_bounds_chk_ceil.set_pressed_no_signal(has_ceil or tilted_box)
	if is_instance_valid(_bounds_ceil_row):
		_bounds_ceil_row.visible = (sh != IO.BOUNDS_SHAPE_BOX) or has_ceil or tilted_box
	for ax in range(3):
		if ax < _bounds_size_sliders.size() and is_instance_valid(_bounds_size_sliders[ax]) and sz_arr.size() >= 3:
			(_bounds_size_sliders[ax] as HSlider).set_value_no_signal(float(sz_arr[ax]))
		if ax < _bounds_size_spins.size() and is_instance_valid(_bounds_size_spins[ax]) and sz_arr.size() >= 3:
			(_bounds_size_spins[ax] as SpinBox).set_value_no_signal(float(sz_arr[ax]))
		if ax < _bounds_pos_spins.size() and is_instance_valid(_bounds_pos_spins[ax]) and pos_arr.size() >= 3:
			(_bounds_pos_spins[ax] as SpinBox).set_value_no_signal(float(pos_arr[ax]))
		if ax < _bounds_rot_spins.size() and is_instance_valid(_bounds_rot_spins[ax]) and rot_arr.size() >= 3:
			var rsp := _bounds_rot_spins[ax] as SpinBox
			rsp.set_value_no_signal(float(rot_arr[ax]))
			var rot_locked: bool = (sh == IO.BOUNDS_SHAPE_CYLINDER and ax != 1)
			rsp.editable = not rot_locked
			rsp.modulate = Color(1, 1, 1, 0.45) if rot_locked else Color.WHITE
	_bounds_ui_syncing = false

func _sync_open_env_ui() -> void:
	if _env_sun_elev_sl == null or not is_instance_valid(_env_sun_elev_sl):
		return
	_env_ui_syncing = true
	var env_d: Dictionary = IO.get_open_env(_data)
	var elev: float = float(env_d["sun_elevation"])
	var azim: float = float(env_d["sun_azimuth"])
	var clouds_en: bool = bool(env_d["clouds_enabled"])
	var clouds_mov: bool = bool(env_d["clouds_moving"])
	var clouds_dens: float = float(env_d["clouds_density"])
	var clouds_seed: int = int(env_d["clouds_seed"])

	if is_instance_valid(_env_no_light_warn):
		_env_no_light_warn.visible = bool(_data.get("no_std_light", false))
	_env_sun_elev_sl.set_value_no_signal(elev)
	if is_instance_valid(_env_sun_elev_lbl):
		_env_sun_elev_lbl.text = "%d°" % int(round(elev))
	var active_sun_preset: String = _get_open_env_sun_preset_name(elev)
	for s_item in _env_sun_preset_btns:
		if s_item is Array and (s_item as Array).size() >= 2:
			var s_btn := s_item[0] as Button
			var s_name: String = str(s_item[1])
			if is_instance_valid(s_btn):
				s_btn.theme_type_variation = &"ButtonPrimary" if s_name == active_sun_preset else &"ButtonSecondary"
	if is_instance_valid(_env_sun_azim_sl):
		_env_sun_azim_sl.set_value_no_signal(azim)
	if is_instance_valid(_env_sun_azim_lbl):
		_env_sun_azim_lbl.text = "%d°" % int(round(azim))
	if is_instance_valid(_env_clouds_chk):
		_env_clouds_chk.set_pressed_no_signal(clouds_en)
	if is_instance_valid(_env_clouds_move_chk):
		_env_clouds_move_chk.set_pressed_no_signal(clouds_mov)
		_env_clouds_move_chk.disabled = not clouds_en
	if is_instance_valid(_env_clouds_dens_sl):
		_env_clouds_dens_sl.set_value_no_signal(clouds_dens)
		_env_clouds_dens_sl.editable = clouds_en
		_env_clouds_dens_sl.modulate = Color.WHITE if clouds_en else Color(1, 1, 1, 0.45)
	if is_instance_valid(_env_clouds_dens_lbl):
		_env_clouds_dens_lbl.text = "%d%%" % int(round(clouds_dens * 100.0))
	if is_instance_valid(_env_clouds_seed_lbl):
		_env_clouds_seed_lbl.text = I18nScript.t("Pattern #%d") % clouds_seed
	for item in _env_clouds_preset_btns:
		if item is Array and (item as Array).size() >= 2:
			var btn := item[0] as Button
			var p_val: float = float(item[1])
			if is_instance_valid(btn):
				btn.disabled = not clouds_en
				btn.theme_type_variation = &"ButtonPrimary" if (clouds_en and absf(clouds_dens - p_val) <= 0.08) else &"ButtonSecondary"
	_env_ui_syncing = false

func _ruler_ui_build(cl: Node) -> void:
	var hud := Control.new()
	hud.name = "RulerHudLayer"
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	cl.add_child(hud)
	_ruler_hud_layer = hud

	var make_badge := func(border_col: Color, text_col: Color, fsize: int, pad_x: float, pad_y: float, cut: float) -> Array:
		var b_pc := PanelContainer.new()
		b_pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b_pc.visible = false
		var b_sb := ChamferStyleBox.new()
		b_sb.fill_color = Color(0.055, 0.058, 0.072, 0.92)
		b_sb.border_color = border_col
		b_sb.border_width = 2.0
		b_sb.cut_size = cut
		b_sb.corner_brackets = false
		b_sb.shadow_enabled = true
		b_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
		b_sb.content_margin_left = pad_x
		b_sb.content_margin_right = pad_x
		b_sb.content_margin_top = pad_y
		b_sb.content_margin_bottom = pad_y
		b_pc.add_theme_stylebox_override("panel", b_sb)
		var b_lbl := Label.new()
		b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b_lbl.add_theme_font_size_override("font_size", fsize)
		b_lbl.add_theme_color_override("font_color", text_col)
		b_pc.add_child(b_lbl)
		hud.add_child(b_pc)
		return [b_pc, b_lbl]

	var bm: Array = make_badge.call(UITokens.ACCENT_PRIMARY, UITokens.ACCENT_PRIMARY, 18, 12.0, 4.0, 6.0)
	_ruler_badge_main = bm[0]
	_ruler_badge_main_lbl = bm[1]
	var bx: Array = make_badge.call(Color(1.0, 0.34, 0.34), Color(1.0, 0.88, 0.88), 14, 9.0, 3.0, 5.0)
	_ruler_badge_x = bx[0]
	_ruler_badge_x_lbl = bx[1]
	var by: Array = make_badge.call(Color(0.30, 1.0, 0.48), Color(0.86, 1.0, 0.90), 14, 9.0, 3.0, 5.0)
	_ruler_badge_y = by[0]
	_ruler_badge_y_lbl = by[1]
	var bz: Array = make_badge.call(Color(0.34, 0.68, 1.0), Color(0.86, 0.94, 1.0), 14, 9.0, 3.0, 5.0)
	_ruler_badge_z = bz[0]
	_ruler_badge_z_lbl = bz[1]

	var pc := PanelContainer.new()
	pc.name = "RulerToolPanel"
	pc.visible = false
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 12.0, 10.0, 8.0, 0.95))
	_ed_add_left_tool_panel(cl, pc)
	_ruler_panel = pc

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(296.0, 0.0)
	vb.add_theme_constant_override("separation", 8)
	pc.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vb.add_child(hdr)

	var tl := Label.new()
	tl.text = I18nScript.t("RULER")
	tl.add_theme_font_size_override("font_size", 16)
	tl.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)

	var btn_pts := Button.new()
	btn_pts.text = I18nScript.t("Points", &"ed_ruler")
	btn_pts.tooltip_text = I18nScript.t("Measure distance between two points (A → B)")
	btn_pts.focus_mode = Control.FOCUS_NONE
	btn_pts.theme_type_variation = &"ButtonPrimary"
	btn_pts.pressed.connect(func():
		if _ruler_obj_mode:
			_ruler_obj_mode = false
			_ruler_clear()
	)
	hdr.add_child(btn_pts)
	_ruler_btn_pts = btn_pts

	var btn_obj := Button.new()
	btn_obj.text = I18nScript.t("Object")
	btn_obj.tooltip_text = I18nScript.t("Measure 1 object (LMB) or multiple (Ctrl + LMB / box H)")
	btn_obj.focus_mode = Control.FOCUS_NONE
	btn_obj.theme_type_variation = &"ButtonSecondary"
	btn_obj.pressed.connect(func():
		if not _ruler_obj_mode:
			_ruler_obj_mode = true
			if _selected.is_empty():
				_ruler_clear()
			else:
				_ruler_measure_selection()
	)
	hdr.add_child(btn_obj)
	_ruler_btn_obj = btn_obj

	var card := PanelContainer.new()
	var card_sb := ChamferStyleBox.new()
	card_sb.fill_color = Color(0.055, 0.058, 0.068, 0.90)
	card_sb.border_color = UITokens.BORDER_DEFAULT
	card_sb.border_width = 1.0
	card_sb.cut_size = 7.0
	card_sb.corner_brackets = false
	card_sb.content_margin_left = 12.0
	card_sb.content_margin_right = 12.0
	card_sb.content_margin_top = 10.0
	card_sb.content_margin_bottom = 10.0
	card.add_theme_stylebox_override("panel", card_sb)
	vb.add_child(card)

	var card_vb := VBoxContainer.new()
	card_vb.add_theme_constant_override("separation", 5)
	card.add_child(card_vb)

	var hero := Label.new()
	hero.text = I18nScript.t("Pick a point")
	hero.add_theme_font_size_override("font_size", 24)
	hero.add_theme_color_override("font_color", UITokens.ACCENT_PRIMARY)
	card_vb.add_child(hero)
	_ruler_hero_lbl = hero

	var sub := Label.new()
	sub.text = I18nScript.t("Click 1 — start · Shift+Click — object")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	card_vb.add_child(sub)
	_ruler_sub_lbl = sub

	var make_stat_row := func(dot_col: Color, title_str: String) -> Array:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.visible = false
		var dot := ColorRect.new()
		dot.color = dot_col
		dot.custom_minimum_size = Vector2(8.0, 8.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(dot)
		var nl := Label.new()
		nl.text = title_str
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_font_size_override("font_size", 14)
		nl.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		hb.add_child(nl)
		var vl := Label.new()
		vl.text = I18nScript.t("0.00 m")
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vl.add_theme_font_size_override("font_size", 15)
		vl.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
		hb.add_child(vl)
		card_vb.add_child(hb)
		return [hb, nl, vl]

	var r_h: Array = make_stat_row.call(UITokens.ACCENT_SECONDARY, I18nScript.t("Horizontal"))
	_ruler_row_horiz = r_h[0]
	_ruler_val_horiz = r_h[2]
	var r_x: Array = make_stat_row.call(Color(1.0, 0.34, 0.34), I18nScript.t("Red axis (X)"))
	_ruler_row_x = r_x[0]
	_ruler_lbl_x_name = r_x[1]
	_ruler_val_x = r_x[2]
	var r_y: Array = make_stat_row.call(Color(0.30, 1.0, 0.48), I18nScript.t("Height (green)"))
	_ruler_row_y = r_y[0]
	_ruler_lbl_y_name = r_y[1]
	_ruler_val_y = r_y[2]
	var r_z: Array = make_stat_row.call(Color(0.34, 0.68, 1.0), I18nScript.t("Blue axis (Z)"))
	_ruler_row_z = r_z[0]
	_ruler_lbl_z_name = r_z[1]
	_ruler_val_z = r_z[2]

	var snap_cb := CheckButton.new()
	snap_cb.text = I18nScript.t("Snap to corners & centers")
	snap_cb.button_pressed = _ruler_snap_vertex
	snap_cb.focus_mode = Control.FOCUS_NONE
	snap_cb.toggled.connect(func(on: bool):
		_ruler_snap_vertex = on
		_save_prefs()
	)
	vb.add_child(snap_cb)
	_ruler_snap_cb = snap_cb

	var btn_reset := Button.new()
	btn_reset.text = I18nScript.t("Reset measurement (RMB / Esc)")
	btn_reset.theme_type_variation = &"ButtonSecondary"
	btn_reset.focus_mode = Control.FOCUS_NONE
	btn_reset.disabled = true
	btn_reset.pressed.connect(func(): _ruler_clear())
	vb.add_child(btn_reset)
	_ruler_reset_btn = btn_reset


func _sync_obj_tex_panel() -> void:
	_tex_ui_syncing = true
	var tid: String = _sel_tex_id if TextureLib.id_ok(_sel_tex_id) else ""
	var rec: Dictionary = TextureLib.get_tex_rec(tid) if not tid.is_empty() else {}
	if _tex_obj_name_lbl != null:
		_tex_obj_name_lbl.text = str(rec.get("name", tid)) if not rec.is_empty() else (I18nScript.t("Not found") if not tid.is_empty() else I18nScript.t("None selected", &"ed_tex"))
	if _tex_obj_code_lbl != null:
		if not rec.is_empty():
			_tex_obj_code_lbl.text = I18nScript.t("Code: %s | Author: %s") % [TextureLib.get_tex_code(rec), TextureLib.get_author_code(rec)]
			_tex_obj_code_lbl.visible = true
		else:
			_tex_obj_code_lbl.text = ""
			_tex_obj_code_lbl.visible = false
	if _tex_obj_prev_rect != null:
		if not rec.is_empty():
			var ctex := TextureSpherePreview.get_cached(rec)
			_tex_obj_prev_rect.texture = ctex
			if ctex == null:
				TextureSpherePreview.request_preview(self, rec, func(ptex: ImageTexture):
					if is_instance_valid(_tex_obj_prev_rect) and _sel_tex_id == tid:
						_tex_obj_prev_rect.texture = ptex
				)
		else:
			_tex_obj_prev_rect.texture = null
	if _tex_obj_clear_btn != null:
		_tex_obj_clear_btn.disabled = tid.is_empty()
	if _tex_obj_scale_sl != null:
		_tex_obj_scale_sl.value = clampf(_sel_tex_scale, 0.05, 4.0)
		_tex_obj_scale_sl.editable = not tid.is_empty()
	if _tex_obj_scale_lbl != null:
		_tex_obj_scale_lbl.text = I18nScript.t("Scale: %.2f") % clampf(_sel_tex_scale, 0.05, 4.0)
	if _tex_obj_rot_sl != null:
		_tex_obj_rot_sl.value = clampf(_sel_tex_rot, 0.0, 360.0)
		_tex_obj_rot_sl.editable = not tid.is_empty()
	if _tex_obj_rot_lbl != null:
		_tex_obj_rot_lbl.text = I18nScript.t("Rotation: %d°") % int(round(clampf(_sel_tex_rot, 0.0, 360.0)))
	if _tex_obj_tint_chk != null:
		_tex_obj_tint_chk.button_pressed = _sel_tex_tint
		_tex_obj_tint_chk.disabled = tid.is_empty()
	if _tex_obj_rand_chk != null:
		_tex_obj_rand_chk.button_pressed = _sel_tex_random
		_tex_obj_rand_chk.disabled = tid.is_empty()
	if _tex_obj_ovr_paint_chk != null:
		_tex_obj_ovr_paint_chk.button_pressed = _tex_allow_override_paint
	_tex_ui_syncing = false


func _set_tex_override_paint(on: bool) -> void:
	_tex_allow_override_paint = on
	var prev_sync := _tex_ui_syncing
	_tex_ui_syncing = true
	if _tex_obj_ovr_paint_chk != null:
		_tex_obj_ovr_paint_chk.button_pressed = on
	if _tex_lib_ovr_paint_chk != null:
		_tex_lib_ovr_paint_chk.button_pressed = on
	_tex_ui_syncing = prev_sync
	if on and _tex_lib_warn_lbl != null:
		_tex_lib_warn_lbl.visible = false
	_save_prefs()


func _tex_lib_ui_build(cl: Node) -> void:
	var vb := _make_window(cl, I18nScript.t("TEXTURE LIBRARY"), 880.0, false)
	_tex_lib_win = vb.get_parent() as Control
	_tex_lib_win.visible = false

	_tex_lib_title_lbl = vb.get_child(0) as Label

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 6)
	vb.add_child(top_bar)

	_tex_lib_search = LineEdit.new()
	_tex_lib_search.placeholder_text = I18nScript.t("Search by name, texture code, or author...")
	_tex_lib_search.clear_button_enabled = true
	_tex_lib_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tex_lib_search.text_changed.connect(func(_s: String): _refresh_tex_lib_grid())
	top_bar.add_child(_tex_lib_search)

	var b_imp_img := Button.new()
	b_imp_img.text = I18nScript.t("Import image…")
	b_imp_img.focus_mode = Control.FOCUS_NONE
	b_imp_img.theme_type_variation = &"ButtonPrimary"
	b_imp_img.pressed.connect(_open_tex_import_image_dialog)
	top_bar.add_child(b_imp_img)

	var b_imp_file := Button.new()
	b_imp_file.text = I18nScript.t("Import .obitex / .obipack…")
	b_imp_file.focus_mode = Control.FOCUS_NONE
	b_imp_file.pressed.connect(func():
		var fd := FileDialog.new()
		fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.use_native_dialog = true
		fd.filters = PackedStringArray([I18nScript.t("*.obitex, *.obipack ; OBI-FPV Textures & Packs"), I18nScript.t("*.obitex ; OBI-FPV Texture"), I18nScript.t("*.obipack ; OBI-FPV Pack")])
		fd.title = I18nScript.t("Import texture or pack")
		fd.canceled.connect(fd.queue_free)
		fd.file_selected.connect(func(p: String):
			var ext := p.get_extension().to_lower()
			if ext == TextureStore.EXT_TEX:
				_imp_tex_open(p)
			else:
				_imp_open(p)
			fd.queue_free()
		)
		add_child(fd)
		fd.popup_centered(Vector2i(800, 600))
	)
	top_bar.add_child(b_imp_file)

	var b_close := Button.new()
	b_close.text = I18nScript.t("Close")
	b_close.focus_mode = Control.FOCUS_NONE
	b_close.pressed.connect(func():
		if _tex_lib_win != null:
			_tex_lib_win.visible = false
	)
	top_bar.add_child(b_close)

	_tex_lib_ovr_paint_chk = CheckButton.new()
	_tex_lib_ovr_paint_chk.text = I18nScript.t("Allow overlaying over paint / drawings (on objects & templates)")
	_tex_lib_ovr_paint_chk.tooltip_text = I18nScript.t("When off, textures will not overwrite existing paint or photos on painted objects and templates")
	_tex_lib_ovr_paint_chk.button_pressed = _tex_allow_override_paint
	_tex_lib_ovr_paint_chk.focus_mode = Control.FOCUS_NONE
	_tex_lib_ovr_paint_chk.add_theme_font_size_override("font_size", 12)
	_tex_lib_ovr_paint_chk.toggled.connect(func(on: bool):
		if _tex_ui_syncing:
			return
		_set_tex_override_paint(on)
	)
	vb.add_child(_tex_lib_ovr_paint_chk)

	_tex_lib_warn_lbl = Label.new()
	_tex_lib_warn_lbl.visible = false
	_tex_lib_warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tex_lib_warn_lbl.add_theme_font_size_override("font_size", 12)
	_tex_lib_warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.28))
	vb.add_child(_tex_lib_warn_lbl)

	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0.0, 410.0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)

	_tex_lib_grid = GridContainer.new()
	_tex_lib_grid.columns = 4
	_tex_lib_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tex_lib_grid.add_theme_constant_override("h_separation", 8)
	_tex_lib_grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(_tex_lib_grid)

	vb.add_child(HSeparator.new())

	var pack_bar := HBoxContainer.new()
	pack_bar.add_theme_constant_override("separation", 8)
	vb.add_child(pack_bar)

	_tex_lib_pack_name = LineEdit.new()
	_tex_lib_pack_name.placeholder_text = I18nScript.t("New pack name (.obipack)")
	_tex_lib_pack_name.max_length = 28
	_tex_lib_pack_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pack_bar.add_child(_tex_lib_pack_name)

	_tex_lib_pack_inc_tpl = CheckBox.new()
	_tex_lib_pack_inc_tpl.text = I18nScript.t("+ templates (0)")
	_tex_lib_pack_inc_tpl.focus_mode = Control.FOCUS_NONE
	_tex_lib_pack_inc_tpl.tooltip_text = I18nScript.t("Include templates checked in the Templates tab into this .obipack")
	pack_bar.add_child(_tex_lib_pack_inc_tpl)

	_tex_lib_pack_prot = CheckBox.new()
	_tex_lib_pack_prot.text = I18nScript.t("Sign")
	_tex_lib_pack_prot.button_pressed = true
	_tex_lib_pack_prot.focus_mode = Control.FOCUS_NONE
	pack_bar.add_child(_tex_lib_pack_prot)

	_tex_lib_pack_btn = Button.new()
	_tex_lib_pack_btn.text = I18nScript.t("Pack into .obipack (0)")
	_tex_lib_pack_btn.focus_mode = Control.FOCUS_NONE
	_tex_lib_pack_btn.pressed.connect(_tex_pack_create)
	pack_bar.add_child(_tex_lib_pack_btn)

	_tex_export_dlg = FileDialog.new()
	_tex_export_dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_tex_export_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_tex_export_dlg.use_native_dialog = true
	_tex_export_dlg.filters = PackedStringArray([I18nScript.t("*.obitex ; OBI-FPV Texture")])
	_tex_export_dlg.file_selected.connect(_tex_lib_export_done)
	add_child(_tex_export_dlg)


func _open_tex_library_dialog(mode: String = "object", floor_opt: OptionButton = null) -> void:
	_tex_lib_mode = mode
	_tex_lib_floor_opt = floor_opt
	if _tex_lib_title_lbl != null:
		if mode == "object":
			_tex_lib_title_lbl.text = I18nScript.t("TEXTURE LIBRARY (OBJECT)")
		elif mode == "floor":
			_tex_lib_title_lbl.text = I18nScript.t("TEXTURE LIBRARY (MAP FLOOR)")
		else:
			_tex_lib_title_lbl.text = I18nScript.t("TEXTURE LIBRARY (SURFACE)")
	if _tex_lib_pack_inc_tpl != null:
		_tex_lib_pack_inc_tpl.text = I18nScript.t("+ templates (%d)") % _tpl_sel.size()
		_tex_lib_pack_inc_tpl.disabled = _tpl_sel.is_empty()
		if _tpl_sel.is_empty():
			_tex_lib_pack_inc_tpl.button_pressed = false
	if _tex_lib_ovr_paint_chk != null:
		_tex_lib_ovr_paint_chk.visible = (mode == "object")
		var prev_s := _tex_ui_syncing
		_tex_ui_syncing = true
		_tex_lib_ovr_paint_chk.button_pressed = _tex_allow_override_paint
		_tex_ui_syncing = prev_s
	if _tex_lib_warn_lbl != null:
		_tex_lib_warn_lbl.visible = false
	_refresh_tex_lib_grid()
	if _tex_lib_win != null:
		_tex_lib_win.visible = true


func _tex_lib_update_pack_btn() -> void:
	if _tex_lib_pack_btn != null:
		var cnt: int = _tex_lib_pack_sel.size()
		_tex_lib_pack_btn.text = I18nScript.t("Pack into .obipack (%d)") % cnt


func _refresh_tex_lib_grid() -> void:
	if _tex_lib_grid == null:
		return
	for ch in _tex_lib_grid.get_children():
		ch.queue_free()
	var items: Array = TextureStore.list()
	var q: String = _tex_lib_search.text.strip_edges().to_lower() if _tex_lib_search != null else ""
	var shown := 0
	for raw_it in items:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var tid: String = str(it.get("id", ""))
		var tname: String = str(it.get("name", I18nScript.t("Texture")))
		var tcode: String = TextureLib.get_tex_code(it)
		var acode: String = TextureLib.get_author_code(it)
		if not q.is_empty():
			var hay := (tname + " " + tcode + " " + acode + " " + tid + " " + str(it.get("author", ""))).to_lower()
			if hay.find(q) < 0:
				continue
		shown += 1
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(202.0, 0.0)
		card.add_theme_stylebox_override("panel", _ed_panel_sb(false, _sel_tex_id == tid, 8.0, 8.0, 6.0, 0.92))
		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)
		card.add_child(cvb)

		var sphere_rect := TextureRect.new()
		sphere_rect.custom_minimum_size = Vector2(92.0, 92.0)
		sphere_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		sphere_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sphere_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cvb.add_child(sphere_rect)

		var cached_sp := TextureSpherePreview.get_cached(it)
		if cached_sp != null:
			sphere_rect.texture = cached_sp
		else:
			var full_rec := TextureStore.load_texture(tid)
			if not full_rec.is_empty():
				TextureSpherePreview.request_preview(self, full_rec, func(ptex: ImageTexture):
					if is_instance_valid(sphere_rect):
						sphere_rect.texture = ptex
				)

		var lbl_nm := Label.new()
		lbl_nm.text = tname
		lbl_nm.clip_text = true
		lbl_nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_nm.tooltip_text = tname
		cvb.add_child(lbl_nm)

		var lbl_dim := Label.new()
		var dim_txt := "%dx%d" % [int(it.get("w", 0)), int(it.get("h", 0))]
		if bool(it.get("seamless", false)):
			dim_txt += I18nScript.t(" · Seamless")
		lbl_dim.text = dim_txt
		lbl_dim.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_dim.add_theme_font_size_override("font_size", 11)
		lbl_dim.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		cvb.add_child(lbl_dim)

		var lbl_codes := Label.new()
		lbl_codes.text = I18nScript.t("Code: %s\nAuthor: %s") % [tcode, acode]
		lbl_codes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_codes.add_theme_font_size_override("font_size", 11)
		var sig_st: String = str(it.get("sig_status", AuthorCrypto.SIG_UNSIGNED))
		if sig_st == AuthorCrypto.SIG_VALID:
			lbl_codes.add_theme_color_override("font_color", Color(0.55, 0.95, 0.62))
		elif sig_st == AuthorCrypto.SIG_INVALID:
			lbl_codes.add_theme_color_override("font_color", Color(1.0, 0.38, 0.38))
		else:
			lbl_codes.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		cvb.add_child(lbl_codes)

		var b_use := Button.new()
		b_use.text = I18nScript.t("Apply")
		b_use.focus_mode = Control.FOCUS_NONE
		b_use.theme_type_variation = &"ButtonPrimary"
		b_use.pressed.connect(func():
			var ok := true
			if _tex_lib_mode == "object":
				ok = _apply_lib_tex_to_selected(tid, _sel_tex_scale, _sel_tex_tint, true)
			else:
				_apply_lib_tex_to_surface(_tex_lib_mode, tid, _tex_lib_floor_opt)
			if ok and _tex_lib_win != null:
				_tex_lib_win.visible = false
		)
		cvb.add_child(b_use)

		var act_hb := HBoxContainer.new()
		act_hb.add_theme_constant_override("separation", 4)
		cvb.add_child(act_hb)

		var chk_pk := CheckBox.new()
		chk_pk.text = I18nScript.t("Include")
		chk_pk.button_pressed = _tex_lib_pack_sel.has(tid)
		chk_pk.focus_mode = Control.FOCUS_NONE
		chk_pk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chk_pk.add_theme_font_size_override("font_size", 11)
		chk_pk.toggled.connect(func(on: bool):
			if on:
				_tex_lib_pack_sel[tid] = true
			else:
				_tex_lib_pack_sel.erase(tid)
			_tex_lib_update_pack_btn()
		)
		act_hb.add_child(chk_pk)

		var b_exp := Button.new()
		b_exp.text = ".obitex"
		b_exp.tooltip_text = I18nScript.t("Export texture to .obitex file")
		b_exp.focus_mode = Control.FOCUS_NONE
		b_exp.add_theme_font_size_override("font_size", 11)
		b_exp.pressed.connect(_tex_lib_export_start.bind(tid))
		act_hb.add_child(b_exp)

		var b_del := Button.new()
		b_del.text = "✕"
		b_del.tooltip_text = I18nScript.t("Delete from local library")
		b_del.focus_mode = Control.FOCUS_NONE
		b_del.add_theme_font_size_override("font_size", 11)
		b_del.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
		b_del.pressed.connect(_tex_lib_del_ask.bind(tid, tname))
		act_hb.add_child(b_del)

		_tex_lib_grid.add_child(card)
	if shown == 0:
		var emp := Label.new()
		emp.text = I18nScript.t("No textures yet. Click \"Import image…\" or open .obitex / .obipack.")
		emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		emp.custom_minimum_size = Vector2(560.0, 0.0)
		emp.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
		_tex_lib_grid.add_child(emp)
	_tex_lib_update_pack_btn()


func _open_tex_import_image_dialog() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.filters = PackedStringArray([I18nScript.t("*.png, *.jpg, *.jpeg, *.webp ; Images")])
	fd.title = I18nScript.t("Select an image for texture")
	fd.canceled.connect(fd.queue_free)
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		var dlg := ConfirmationDialog.new()
		dlg.title = I18nScript.t("Import texture to library")
		dlg.ok_button_text = I18nScript.t("Add")
		dlg.cancel_button_text = I18nScript.t("Cancel")
		var vb := VBoxContainer.new()
		vb.custom_minimum_size = Vector2(360.0, 0.0)
		vb.add_theme_constant_override("separation", 8)
		var le_nm := LineEdit.new()
		le_nm.placeholder_text = I18nScript.t("Texture name")
		le_nm.text = path.get_file().get_basename().substr(0, 32)
		le_nm.max_length = 32
		vb.add_child(le_nm)
		var ob_sz := OptionButton.new()
		ob_sz.add_item(I18nScript.t("512 × 512 (Recommended)"), 512)
		ob_sz.add_item(I18nScript.t("1024 × 1024 (Detailed)"), 1024)
		ob_sz.select(0)
		vb.add_child(ob_sz)
		var cb_sl := CheckBox.new()
		cb_sl.text = I18nScript.t("Make seamless (blend edges for tiling)")
		cb_sl.button_pressed = true
		vb.add_child(cb_sl)
		var cb_sg := CheckBox.new()
		cb_sg.text = I18nScript.t("Sign with personal author key")
		cb_sg.button_pressed = true
		vb.add_child(cb_sg)
		dlg.add_child(vb)
		dlg.confirmed.connect(func():
			var max_d: int = ob_sz.get_item_id(ob_sz.selected)
			var author_nm := str(_data.get("creator", ""))
			var res := TextureStore.import_image(path, le_nm.text, author_nm, max_d, cb_sl.button_pressed, cb_sg.button_pressed)
			if not bool(res.get("ok", false)):
				_say(str(res.get("err", I18nScript.t("Texture import error"))))
			else:
				var rec: Dictionary = res.get("rec", {})
				TextureSpherePreview.request_preview(self, rec, Callable())
				_refresh_tex_lib_grid()
				_say(I18nScript.t("Texture \"%s\" added (Code: %s)") % [str(rec.get("name", "")), TextureLib.get_tex_code(rec)])
			dlg.queue_free()
		)
		dlg.canceled.connect(dlg.queue_free)
		_ui_layer.add_child(dlg)
		dlg.popup_centered()
	)
	add_child(fd)
	fd.popup_centered(Vector2i(800, 600))


func _apply_lib_tex_to_surface(surface_key: String, tex_id: String, opt_t: OptionButton = null) -> void:
	if not TextureLib.id_ok(tex_id):
		return
	TextureLib.ensure_embedded(_data, tex_id)
	var a = _get_arena()
	if is_instance_valid(a) and a.has_method("apply_surface_theme"):
		var is_open: bool = ("world_mode" in a and str(a.world_mode) == IO.WORLD_MODE_OPEN)
		var is_floor_surf: bool = (surface_key == "floor")
		var usc: float = 0.25 if is_floor_surf else 0.5
		var ap: bool = _floor_rand_chk.button_pressed if (is_floor_surf and _floor_rand_chk != null) else true
		var mat: Material = ArenaThemes.load_library_floor_material(tex_id, usc, ap, is_open) if is_floor_surf else TextureLib.get_object_material(tex_id, Color.WHITE, usc, false, 0.0, false, false, false, false, ap)
		if mat == null:
			_say(I18nScript.t("Failed to load texture for surface"))
			return
		a.apply_surface_theme(surface_key, mat)
		if opt_t != null and is_instance_valid(opt_t):
			opt_t.select(-1)
		if not (_data.get("arena_themes") is Dictionary):
			_data["arena_themes"] = {}
		(_data["arena_themes"] as Dictionary)[surface_key] = {"type": "lib_tex", "tex_id": tex_id, "uv_scale": usc, "anti_pattern": ap}
		_mark_dirty()
		var rec := TextureLib.get_tex_rec(tex_id)
		_say(I18nScript.t("Texture \"%s\" applied: %s") % [str(rec.get("name", tex_id)), surface_key])


func _tex_lib_export_start(tex_id: String) -> void:
	_tex_export_id = tex_id
	var rec := TextureStore.load_texture(tex_id)
	if _tex_export_dlg != null:
		_tex_export_dlg.current_file = IO.safe_filename(str(rec.get("name", "texture"))) + "." + TextureStore.EXT_TEX
		_tex_export_dlg.popup_centered_ratio(0.65)


func _tex_lib_export_done(path: String) -> void:
	var tid := _tex_export_id
	_tex_export_id = ""
	if tid.is_empty():
		return
	var prot: bool = _tex_lib_pack_prot.button_pressed if _tex_lib_pack_prot != null else true
	if TextureStore.export_texture(tid, path, {"protected": prot}):
		_say(I18nScript.t("Texture saved: ") + path.get_file())
	else:
		_say(I18nScript.t("Failed to export texture"))


func _tex_lib_del_ask(tex_id: String, tex_name: String) -> void:
	_ed_confirm_dialog(
		I18nScript.t("DELETE TEXTURE"),
		I18nScript.t("Delete texture \"%s\" from local library?\nIt will remain on saved maps.") % tex_name,
		func():
			_tex_lib_pack_sel.erase(tex_id)
			TextureStore.remove(tex_id)
			_refresh_tex_lib_grid()
	, true)
