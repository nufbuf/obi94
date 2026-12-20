extends "res://scripts/maps/editor/editor_layers.gd"

func _tpl_dialog_ok() -> void:
	if _tn_edit.text.strip_edges() == "":
		_say(I18nScript.t("Enter template name"))
		return
	_tpl_name.text = _tn_edit.text
	_tpl_tags.text = ""
	_tpl_create()
	_tpl_name.text = ""
	_tn_edit.text = ""
	_set_ui(UI.NONE)

func _tpl_dialog_open() -> void:
	if _selected.is_empty():
		_say(I18nScript.t("Select objects first"))
		return
	_set_ui(UI.TPLNEW)

func _pack_refresh_icons() -> void:
	await get_tree().process_frame
	_set_ui(UI.INV)

func _pack_create() -> void:
	var tex_ids: Array = _tex_lib_pack_sel.keys()
	if _tpl_sel.is_empty() and tex_ids.is_empty():
		return
	var nm := _pack_name.text.strip_edges()
	if nm == "":
		nm = I18nScript.t("Pack")
	var root := _tpl_dir()
	DirAccess.make_dir_recursive_absolute(root)
	if not DirAccess.dir_exists_absolute(root):
		root = ProjectSettings.globalize_path(PartStore.PACK_DIR)
		DirAccess.make_dir_recursive_absolute(root)
	var base := IO.safe_filename(nm)
	var dir := root.path_join(base + "." + PartStore.EXT_PACK)
	var n := 2
	while FileAccess.file_exists(dir):
		dir = root.path_join(base + "_" + str(n) + "." + PartStore.EXT_PACK)
		n += 1
	var plist: Array = []
	var author := str(_data.get("creator", ""))
	for k in _tpl_sel:
		var tp: Dictionary = _templates[int(k)]
		var part: Dictionary = PartLib.from_bp(IO.bp_pack(str(tp["name"]), tp.get("tags", []), tp["objects"], tp.get("groups", {})), author)
		if not part.is_empty():
			plist.append(part)
	var want_prot: bool = _pack_prot_chk.button_pressed if _pack_prot_chk != null else true
	if (plist.is_empty() and tex_ids.is_empty()) or not PartStore.export_pack(plist, dir, {"name": nm, "author": author, "protected": want_prot}, tex_ids):
		_say(I18nScript.t("Failed to create pack"))
		return
	_tpl_sel.clear()
	_tex_lib_pack_sel.clear()
	_pack_name.text = ""
	_tpl_sel_refresh()
	_refresh_tex_lib_grid()
	_pack_open(dir)
	_pack_refresh_icons()
	_say(I18nScript.t("Pack \"%s\" created in templates folder") % nm)


func _tex_pack_create() -> void:
	var tex_ids: Array = _tex_lib_pack_sel.keys()
	var inc_tpl: bool = _tex_lib_pack_inc_tpl != null and _tex_lib_pack_inc_tpl.button_pressed
	var plist: Array = []
	var author := str(_data.get("creator", ""))
	if inc_tpl:
		for k in _tpl_sel:
			if int(k) >= 0 and int(k) < _templates.size():
				var tp: Dictionary = _templates[int(k)]
				var part: Dictionary = PartLib.from_bp(IO.bp_pack(str(tp["name"]), tp.get("tags", []), tp["objects"], tp.get("groups", {})), author)
				if not part.is_empty():
					plist.append(part)
	if tex_ids.is_empty() and plist.is_empty():
		_say(I18nScript.t("Check at least one texture (or template) for the pack"))
		return
	var nm := _tex_lib_pack_name.text.strip_edges() if _tex_lib_pack_name != null else ""
	if nm.is_empty():
		nm = I18nScript.t("Texture pack")
	var root := _tpl_dir()
	DirAccess.make_dir_recursive_absolute(root)
	if not DirAccess.dir_exists_absolute(root):
		root = ProjectSettings.globalize_path(PartStore.PACK_DIR)
		DirAccess.make_dir_recursive_absolute(root)
	var base := IO.safe_filename(nm)
	var dst := root.path_join(base + "." + PartStore.EXT_PACK)
	var n := 2
	while FileAccess.file_exists(dst):
		dst = root.path_join(base + "_" + str(n) + "." + PartStore.EXT_PACK)
		n += 1
	var want_prot: bool = _tex_lib_pack_prot.button_pressed if _tex_lib_pack_prot != null else true
	if not PartStore.export_pack(plist, dst, {"name": nm, "author": author, "protected": want_prot}, tex_ids):
		_say(I18nScript.t("Failed to pack .obipack"))
		return
	_tex_lib_pack_sel.clear()
	if inc_tpl:
		_tpl_sel.clear()
		_tpl_sel_refresh()
	if _tex_lib_pack_name != null:
		_tex_lib_pack_name.text = ""
	_refresh_tex_lib_grid()
	_say(I18nScript.t("Pack \"%s\" (%s) created in templates") % [nm, dst.get_file()])

func _tpl_resize_grid(g: GridContainer) -> void:
	if g == null:
		return
	var z_clamped := clampf(_tpl_zoom, 0.3, 1.0)
	var t := (z_clamped - 0.3) / 0.7
	var cols := clampi(int(round(lerpf(9.0, 2.0, t))), 2, 9)
	g.columns = cols
	var h_sep := 6
	var v_sep := 6
	g.add_theme_constant_override("h_separation", h_sep)
	g.add_theme_constant_override("v_separation", v_sep)
	var avail_w := 1044.0
	var total_gap: float = float(h_sep * (cols - 1))
	var tile_w: float = floorf((avail_w - total_gap) / float(cols))
	var btn_h: float = tile_w * (0.85 if cols <= 5 else 0.82)
	for tile in g.get_children():
		if tile is VBoxContainer:
			(tile as Control).custom_minimum_size = Vector2(tile_w, 0.0)
			if tile.get_child_count() > 0 and tile.get_child(0) is Button:
				var pbb := tile.get_child(0) as Button
				pbb.custom_minimum_size = Vector2(tile_w, btn_h)
				pbb.add_theme_constant_override("icon_max_width", maxi(32, int(tile_w - 8)))
			if tile.get_child_count() > 1 and tile.get_child(1) is Label:
				var lbl := tile.get_child(1) as Label
				lbl.add_theme_font_size_override("font_size", 10 if cols >= 7 else 12)

func _tpl_sel_refresh() -> void:
	for k in _tpl_btns.keys():
		var tb = _tpl_btns[k]
		if is_instance_valid(tb):
			(tb as Button).modulate = Color(1.0, 0.9, 0.35) if _tpl_sel.has(int(k)) else Color(1.0, 1.0, 1.0)
	if _pack_btn != null:
		var has := not _tpl_sel.is_empty()
		_pack_btn.visible = has
		_pack_name.visible = has
		_pack_btn.text = I18nScript.t("Create pack (%d)") % _tpl_sel.size()

func _tpl_click(i: int) -> void:
	if Input.is_key_pressed(KEY_CTRL):
		if _tpl_sel.has(i):
			_tpl_sel.erase(i)
		else:
			_tpl_sel.append(i)
		_tpl_anchor = i
	elif Input.is_key_pressed(KEY_SHIFT) and _tpl_anchor >= 0 and not _tpl_sel.is_empty():
		_tpl_sel.clear()
		for j in range(mini(_tpl_anchor, i), maxi(_tpl_anchor, i) + 1):
			if _tpl_btns.has(j):
				_tpl_sel.append(j)
	else:
		_tpl_sel.clear()
		_tpl_anchor = i
		_tpl_sel_refresh()
		_tpl_use(i)
		return
	_tpl_sel_refresh()

func _tpl_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://").path_join("templates")
	return OS.get_executable_path().get_base_dir().path_join("templates")

static func _read_templates_dir_sync(root: String, existing_names: Dictionary) -> Array:
	var out: Array = []
	if root.is_empty() or not DirAccess.dir_exists_absolute(root):
		return out
	var stack: Array = [root]
	var seen: Dictionary = existing_names.duplicate()
	while not stack.is_empty():
		var dpath: String = str(stack.pop_back())
		var da := DirAccess.open(dpath)
		if da == null:
			continue
		da.list_dir_begin()
		var fname := da.get_next()
		while fname != "":
			if not fname.begins_with("."):
				var full := dpath.path_join(fname)
				if da.current_is_dir():
					stack.append(full)
				elif fname.get_extension().to_lower() == "obibp":
					var d := IO.bp_read(full)
					if not d.is_empty():
						var bp_name := str(d.get("name", fname.get_basename()))
						if not seen.has(bp_name):
							out.append(d)
							seen[bp_name] = true
			fname = da.get_next()
		da.list_dir_end()
	return out

func _load_templates_from_disk() -> void:
	var loaded_names: Dictionary = {}
	for tp in _templates:
		if tp is Dictionary:
			loaded_names[str((tp as Dictionary).get("name", ""))] = true
	for d in _read_templates_dir_sync(_tpl_dir(), loaded_names):
		_templates.append(d)

func _load_templates_from_disk_async() -> void:
	var loaded_names: Dictionary = {}
	for tp in _templates:
		if tp is Dictionary:
			loaded_names[str((tp as Dictionary).get("name", ""))] = true
	var root_dir: String = _tpl_dir()
	var found_v: Variant = await LoadingOverlayScript.run_threaded(
		func() -> Array: return _read_templates_dir_sync(root_dir, loaded_names),
		I18nScript.t("Reading template library"),
		40.0,
		44.0
	)
	if not is_inside_tree():
		return
	if found_v is Array:
		for d in (found_v as Array):
			_templates.append(d)

func _hb_drag_baked(_at: Vector2, src: Button, ico: Texture2D, d: Dictionary) -> Variant:
	var pv := TextureRect.new()
	pv.texture = ico
	pv.custom_minimum_size = Vector2(64.0, 64.0)
	pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pv.modulate = Color(1.0, 1.0, 1.0, 0.85)
	src.set_drag_preview(pv)
	return d

func _hb_clear_all() -> void:
	for i in range(_hb.size()):
		_hb[i] = null
	_hb_active = -1
	_hb_store()
	_hb_refresh()
	_say(I18nScript.t("Hotbar cleared"), 1.0)

func _hb_clear(i: int) -> void:
	if _hb[i] == null:
		return
	_hb[i] = null
	if _hb_active == i:
		_hb_active = -1
	_hb_store()
	_hb_refresh()

func _hb_drop(_at: Vector2, d: Variant, i: int) -> void:
	_hb[i] = (d as Dictionary).duplicate(true)
	_hb_store()
	_hb_refresh()

func _hb_can_drop(_at: Vector2, d: Variant) -> bool:
	return d is Dictionary and d.has("k")

func _hb_drag(_at: Vector2, src: Button, d: Dictionary) -> Variant:
	var pv := TextureRect.new()
	pv.texture = src.icon
	pv.custom_minimum_size = Vector2(64.0, 64.0)
	pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pv.modulate = Color(1.0, 1.0, 1.0, 0.85)
	src.set_drag_preview(pv)
	return d

func _hb_gui(ev: InputEvent, i: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and (ev.button_index == MOUSE_BUTTON_RIGHT or ev.button_index == MOUSE_BUTTON_MIDDLE):
		_hb_clear(i)

func _hb_use(i: int) -> void:
	var s = _hb[i]
	if s == null:
		return
	if _tool == TOOL.DELETE:
		if str(s["k"]) == "shape":
			_start_cut_mode(str(s["t"]))
		else:
			_tpl_cur = (s["tpl"] as Dictionary).duplicate(true)
			_start_cut_mode("template", _tpl_cur)
		if _ui_mode == UI.INV:
			_set_ui(UI.NONE)
		return
	if str(s["k"]) == "shape":
		_select_type(str(s["t"]))
		if bool(s.get("glass", false)):
			_glass_set(true)
	else:
		_tpl_cur = s["tpl"] as Dictionary
		_tpl_baked = bool(s.get("baked", true))
		_tpl_scale = 1.0
		_select_type("template")
	if _ui_mode == UI.INV:
		_set_ui(UI.NONE)
	_hb_active = i
	_hb_hl()

func _hb_hl() -> void:
	for i in range(_hb_btns.size()):
		(_hb_btns[i] as Button).modulate = Color(1.0, 0.9, 0.35) if i == _hb_active else Color(1.0, 1.0, 1.0)

func _hb_refresh() -> void:
	for i in range(_hb_btns.size()):
		var b := _hb_btns[i] as Button
		var s = _hb[i]
		b.icon = null
		b.remove_theme_color_override("icon_normal_color")
		for bch in b.get_children():
			if bch.has_meta("badge"):
				b.remove_child(bch)
				bch.queue_free()
		b.tooltip_text = I18nScript.t("Empty: drag a shape or template from inventory")
		if s != null:
			if str(s["k"]) == "shape":
				b.icon = _icons[str(s["t"])] as Texture2D
				if bool(s.get("glass", false)):
					b.tooltip_text = I18nScript.t("Glass: ") + I18nScript.t(str(IO.TYPE_NAMES[str(s["t"])]))
					b.add_theme_color_override("icon_normal_color", Color(GLASS_TINT.r, GLASS_TINT.g, GLASS_TINT.b, 0.65))
				else:
					b.tooltip_text = I18nScript.t(str(IO.TYPE_NAMES[str(s["t"])]))
			else:
				var hb_tp := s["tpl"] as Dictionary
				var hb_objs: Array = hb_tp.get("objects", [])
				if hb_objs.size() > 500:
					b.icon = UIIcons.get_icon("box")
					b.text = ""
				else:
					var hb_key := "hb:%s:%d:%d" % [str(hb_tp.get("name", "")), hb_objs.size(), hb_objs.hash()]
					b.icon = _request_tpl_icon(hb_objs, 128, b, hb_key, true)
					b.text = ""
				b.tooltip_text = I18nScript.t("Template: ") + str(hb_tp.get("name", ""))
	_hb_hl()

func _hb_build(parent: Node) -> void:
	_hb_box = HBoxContainer.new()
	_hb_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hb_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hb_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hb_box.offset_bottom = -12.0
	_hb_box.add_theme_constant_override("separation", 4)
	parent.add_child(_hb_box)
	for i in range(9):
		var b := Button.new()
		b.custom_minimum_size = Vector2(56.0, 56.0)
		b.focus_mode = Control.FOCUS_NONE
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 44)
		b.pressed.connect(_hb_use.bind(i))
		b.gui_input.connect(_hb_gui.bind(i))
		b.set_drag_forwarding(Callable(), _hb_can_drop, _hb_drop.bind(i))
		var nl := Label.new()
		nl.text = str(i + 1)
		nl.position = Vector2(5.0, 1.0)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(nl)
		_hb_box.add_child(b)
		_hb_btns.append(b)
	var bx := Button.new()
	bx.text = "✕"
	bx.custom_minimum_size = Vector2(36.0, 56.0)
	bx.tooltip_text = I18nScript.t("Clear entire hotbar (RMB on slot — clear one)")
	bx.focus_mode = Control.FOCUS_NONE
	bx.pressed.connect(_hb_clear_all)
	_hb_box.add_child(bx)
	_hb_refresh()

func _hb_store() -> void:
	_data["hotbar"] = _hb.duplicate(true)
	_mark_dirty()

func _hb_load() -> void:
	_hb.clear()
	var src = _data.get("hotbar")
	for i in range(9):
		var s = null
		if src is Array and i < (src as Array).size() and (src as Array)[i] is Dictionary:
			var d: Dictionary = (src as Array)[i]
			if str(d.get("k", "")) == "shape" and SHAPES.has(str(d.get("t", ""))):
				s = d
			elif str(d.get("k", "")) == "tpl" and d.get("tpl") is Dictionary and (d["tpl"] as Dictionary).get("objects") is Array:
				s = d
		_hb.append(s)
	if not (src is Array):
		for i in range(5):
			_hb[i] = {"k": "shape", "t": SHAPES[i]}
		_hb_store()

func _place_tpl() -> void:
	if _tpl_rel.is_empty() or _ghost == null or not _ghost_ok:
		return
	var has_custom_content := false
	for bsrc in _tpl_rel:
		if bsrc is Dictionary and IO.has_own_paint_data(bsrc as Dictionary):
			has_custom_content = true
			break
	if not has_custom_content and not _tpl_baked and _tpl_rel.size() > 1 and _opt2_place_tpl_inst():
		return
	var b := Basis.from_euler(Vector3(deg_to_rad(_sel_rot.x), deg_to_rad(_sel_rot.y), deg_to_rad(_sel_rot.z)))
	var should_bake: bool = _tpl_baked and not has_custom_content and _tpl_rel.size() > 20
	if should_bake:
		var parts: Array = []
		for bsrc in _tpl_rel:
			parts.append(_fast_dup_obj(bsrc as Dictionary))
		if parts.is_empty() or (not IO.opt2_no_limit and (_data["objects"] as Array).size() >= IO.MAX_OBJECTS):
			return
		var bp := _place_pos()
		var tname := str(_tpl_cur.get("name", ""))
		var bo := {"type": "baked", "name": tname, "pos": [bp.x, bp.y, bp.z], "rot": [_sel_rot.x, _sel_rot.y, _sel_rot.z], "scale": [1.0, 1.0, 1.0], "color": [0.72, 0.72, 0.74, 1.0], "parts": parts}
		if not _obj_ok(bo, bp):
			_say(I18nScript.t("Cannot place here: goal/ball zone or arena boundary"))
			return
		var cur_b: Dictionary = IO.opt2_current(_data)
		if not IO.opt2_can_add(cur_b, 0, 1):
			_say(I18nScript.t("Map overloaded: template not added"))
			return
		var show_p: bool = parts.size() >= 80 or _objs_work_weight(parts) >= 150
		if show_p:
			await _prog_show(I18nScript.t("Placing template \"%s\"") % tname, I18nScript.t("Preparing structure (%d parts)...") % parts.size(), 25.0)
		_push_undo(I18nScript.t("Template (baked): ") + tname)
		if show_p:
			await _prog_update_and_present(60.0, I18nScript.t("Baking geometry and collision..."))
		(_data["objects"] as Array).append(bo)
		_spawn_node(bo)
		IO.opt2_bump(bo, _data.get("parts", {}))
		_mark_dirty()
		if show_p:
			_prog_update(100.0, I18nScript.t("Done!"))
			_prog_hide()
		return
	var objs: Array = []
	for src in _tpl_rel:
		var o: Dictionary = _fast_dup_obj(src as Dictionary)
		var rp := b * IO.vec3(o.get("pos"), Vector3.ZERO)
		o["pos"] = [rp.x, rp.y, rp.z]
		var rr := (b * Basis.from_euler(IO.vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0))).get_euler() * (180.0 / PI)
		o["rot"] = [rr.x, rr.y, rr.z]
		objs.append(o)
	var nm := str(_tpl_cur.get("name", ""))
	_paste_objects(objs, I18nScript.t("Template: ") + nm, nm, _tpl_cur.get("groups", {}), _place_pos())

func _ghost_pose() -> void:
	if _sel_type == "template" and _ghost:
		_ghost.basis = Basis.from_euler(Vector3(deg_to_rad(_sel_rot.x), deg_to_rad(_sel_rot.y), deg_to_rad(_sel_rot.z)))
	else:
		_rebuild_ghost()

var _tpl_bounds_cache: Dictionary = {}

func _tpl_bounds(objs: Array) -> AABB:
	if objs.is_empty():
		return AABB(Vector3.ZERO, Vector3.ONE)
	var o0: Dictionary = objs[0] if objs[0] is Dictionary else {}
	var o1: Dictionary = objs[objs.size() - 1] if objs[objs.size() - 1] is Dictionary else {}
	var bkey := Vector3i(objs.size(), hash(o0.get("pos", [])) ^ hash(o0.get("scale", [])), hash(o1.get("pos", [])) ^ hash(o1.get("scale", [])))
	if _tpl_bounds_cache.has(bkey):
		return _tpl_bounds_cache[bkey]
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	for src in objs:
		var od: Dictionary = src
		var o_type := str(od.get("type", "block"))
		var sc := IO.vec3(od.get("scale"), Vector3.ONE)
		var center_off := Vector3.ZERO
		var h: Vector3
		if o_type == "carved" and od.has("v"):
			var raw_v = od["v"]
			if (raw_v is Array or raw_v is PackedFloat32Array) and raw_v.size() >= 9:
				var cmn := Vector3(INF, INF, INF)
				var cmx := Vector3(-INF, -INF, -INF)
				var step_v := 3 if raw_v.size() <= 360 else 27
				for k in range(0, raw_v.size() - 2, step_v):
					var pt := Vector3(float(raw_v[k]), float(raw_v[k + 1]), float(raw_v[k + 2])) * sc
					cmn = cmn.min(pt)
					cmx = cmx.max(pt)
				if cmn.x != INF:
					h = (cmx - cmn) * 0.5
					center_off = (cmn + cmx) * 0.5
				else:
					h = sc * 0.5
			else:
				h = sc * 0.5
		else:
			var base_sz := IO.base_size_for_type(o_type)
			h = (base_sz * sc) * 0.5
		var b := Basis.from_euler(IO.vec3(od.get("rot"), Vector3.ZERO) * (PI / 180.0))
		var e := Vector3(
			absf(b.x.x) * h.x + absf(b.y.x) * h.y + absf(b.z.x) * h.z,
			absf(b.x.y) * h.x + absf(b.y.y) * h.y + absf(b.z.y) * h.z,
			absf(b.x.z) * h.x + absf(b.y.z) * h.y + absf(b.z.z) * h.z)
		var p := IO.vec3(od.get("pos"), Vector3.ZERO) + b * center_off
		mn = mn.min(p - e)
		mx = mx.max(p + e)
	var res_bb := AABB(Vector3.ZERO, Vector3.ONE) if mn.x == INF else AABB(mn, mx - mn)
	if _tpl_bounds_cache.size() > 1024:
		_tpl_bounds_cache.clear()
	_tpl_bounds_cache[bkey] = res_bb
	return res_bb

func _pack_open(path: String, persist: bool = true) -> void:
	path = path.replace("\\", "/").trim_suffix("/")
	if persist and _packs.has(path):
		_say(I18nScript.t("This pack is already open"))
		return
	var tpls: Array = []
	var pack_info: Dictionary = {}
	if path.get_extension().to_lower() == PartStore.EXT_PACK:
		var pr := _imp_pack_read(path)
		tpls = pr["tpls"]
		pack_info = pr["info"]
	else:
		for fn in DirAccess.get_files_at(path):
			if tpls.size() >= 60:
				break
			if fn.get_extension().to_lower() == IO.BP_EXT:
				var d := IO.bp_read(path + "/" + fn)
				if not d.is_empty():
					tpls.append(d)
	var pack_texs: Array = pack_info.get("textures", []) if pack_info.get("textures") is Array else []
	if tpls.is_empty() and pack_texs.is_empty():
		_say(I18nScript.t("Pack or folder contains no parts, blueprints, or textures"))
		return
	var wrap := VBoxContainer.new()
	wrap.custom_minimum_size = Vector2(0.0, 480.0)
	wrap.set_meta("pack", path)
	_inv_tabs.add_child(wrap)
	_inv_tabs.set_tab_title(_inv_tabs.get_tab_idx_from_control(wrap), path.get_file())
	if not pack_info.is_empty():
		var sig_lbl := Label.new()
		var sig_st: String = str(pack_info.get("sig_status", AuthorCrypto.SIG_UNSIGNED))
		var sig_aid: String = str(pack_info.get("author_id", ""))
		var csha: String = str(pack_info.get("content_sha", ""))
		var au: String = str(pack_info.get("author", ""))
		var au_txt: String = au if au != "" else I18nScript.t("unspecified")
		var code_txt: String = AuthorCrypto.format_code(csha, 4, 8) if not csha.is_empty() else "-"
		if sig_st == AuthorCrypto.SIG_VALID:
			sig_lbl.text = I18nScript.t("Protection: valid author signature | Author: %s | ID: %s | Pack code: %s") % [au_txt, AuthorCrypto.format_code(sig_aid), code_txt]
			sig_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55))
		elif sig_st == AuthorCrypto.SIG_INVALID:
			sig_lbl.text = I18nScript.t("WARNING: signature broken — pack was modified! | Pack code: %s") % code_txt
			sig_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		else:
			sig_lbl.text = I18nScript.t("Protection: unsigned pack | Author: %s | Pack code: %s") % [au_txt, code_txt]
			sig_lbl.add_theme_color_override("font_color", Color(0.75, 0.75, 0.78))
		var p_meta: Dictionary = pack_info.get("meta", {}) if pack_info.get("meta") is Dictionary else {}
		var p_name: String = str(p_meta.get("name", path.get_file().get_basename()))
		var p_trust: Dictionary = TrustStore.check_and_remember("part", p_name, au, sig_st, sig_aid, csha, bool(pack_info.get("protected", false)))
		if bool(p_trust.get("conflict", false)):
			sig_lbl.text += "\n" + str(p_trust["reason"])
			sig_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		wrap.add_child(sig_lbl)
	if not pack_texs.is_empty():
		var tx_bar := HBoxContainer.new()
		tx_bar.add_theme_constant_override("separation", 8)
		var tx_cnt_lbl := Label.new()
		tx_cnt_lbl.text = I18nScript.t("Textures in pack: %d pcs") % pack_texs.size()
		tx_cnt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tx_bar.add_child(tx_cnt_lbl)
		var b_inst_all := Button.new()
		b_inst_all.text = I18nScript.t("Install all (%d parts / %d textures)") % [tpls.size(), pack_texs.size()]
		b_inst_all.focus_mode = Control.FOCUS_NONE
		b_inst_all.pressed.connect(func():
			var res := PartStore.install_card_all(pack_info)
			_refresh_templates()
			_refresh_tex_lib_grid()
			_say(I18nScript.t("Installed: %d parts, %d textures") % [(res["parts"] as Array).size(), (res["textures"] as Array).size()])
		)
		tx_bar.add_child(b_inst_all)
		wrap.add_child(tx_bar)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0.0, 450.0)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wrap.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(grid)
	for d2 in tpls:
		var tp: Dictionary = d2
		var tile := VBoxContainer.new()
		tile.custom_minimum_size = Vector2(370.0, 0.0)
		var pb := Button.new()
		pb.custom_minimum_size = Vector2(370.0, 300.0)
		pb.add_theme_constant_override("icon_max_width", 360)
		pb.focus_mode = Control.FOCUS_NONE
		var t_objs: Array = tp.get("objects", [])
		if t_objs.size() > 500:
			pb.text = I18nScript.t("Large structure\n(%d objects)\n(no preview)") % t_objs.size()
			pb.add_theme_font_size_override("font_size", 16)
			pb.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
		else:
			var pk_key := "pk:%s:%s:%d:%d" % [path.get_file(), str(tp.get("name", "")), t_objs.size(), t_objs.hash()]
			pb.icon = _request_tpl_icon(t_objs, 320, pb, pk_key)
			pb.expand_icon = true
			pb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pb.mouse_entered.connect(_hover_begin.bind(pb, {"kind": "tpl", "objs": t_objs}))
			pb.mouse_exited.connect(_hover_end)
		pb.pressed.connect(_pack_use.bind(tp))
		pb.set_drag_forwarding(_hb_drag.bind(pb, {"k": "tpl", "tpl": tp, "baked": true}), Callable(), Callable())
		tile.add_child(pb)
		var act_bar := HBoxContainer.new()
		act_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		act_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		act_bar.offset_top = 3.0
		act_bar.offset_right = -3.0
		act_bar.add_theme_constant_override("separation", 2)
		act_bar.modulate = Color(1.0, 1.0, 1.0, 0.45)
		act_bar.mouse_filter = Control.MOUSE_FILTER_PASS
		pb.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		pb.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		act_bar.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		act_bar.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		pb.add_child(act_bar)
		var b_i := Button.new()
		b_i.text = ""
		UIIcons.set_button_icon(b_i, "info", 14)
		b_i.custom_minimum_size = Vector2(22.0, 22.0)
		b_i.tooltip_text = I18nScript.t("Template info (tris, size, resources)")
		b_i.focus_mode = Control.FOCUS_NONE
		b_i.add_theme_font_size_override("font_size", 11)
		b_i.pressed.connect(_tpl_show_info.bind(tp))
		act_bar.add_child(b_i)
		var nl := Label.new()
		nl.text = "%s (%d)" % [str(tp["name"]), (tp["objects"] as Array).size()]
		nl.clip_text = true
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.tooltip_text = I18nScript.t("%s (%d parts)") % [str(tp["name"]), (tp["objects"] as Array).size()]
		tile.add_child(nl)
		grid.add_child(tile)
	for raw_trec in pack_texs:
		if not (raw_trec is Dictionary):
			continue
		var trec: Dictionary = raw_trec as Dictionary
		var t_tile := VBoxContainer.new()
		t_tile.custom_minimum_size = Vector2(370.0, 0.0)
		var t_btn := Button.new()
		t_btn.custom_minimum_size = Vector2(370.0, 160.0)
		t_btn.focus_mode = Control.FOCUS_NONE
		var t_hb := HBoxContainer.new()
		t_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		t_hb.offset_left = 10.0
		t_hb.offset_right = -10.0
		t_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_hb.add_theme_constant_override("separation", 12)
		var t_rect := TextureRect.new()
		t_rect.custom_minimum_size = Vector2(110.0, 110.0)
		t_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_hb.add_child(t_rect)
		TextureSpherePreview.request_preview(self, trec, func(ptex: ImageTexture):
			if is_instance_valid(t_rect):
				t_rect.texture = ptex
		)
		var t_info := Label.new()
		t_info.text = I18nScript.t("%s\n%dx%d | Code: %s\nAuthor: %s\nClick to install and apply") % [
			str(trec.get("name", I18nScript.t("Texture"))),
			int(trec.get("w", 0)),
			int(trec.get("h", 0)),
			TextureLib.get_tex_code(trec),
			TextureLib.get_author_code(trec),
		]
		t_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_hb.add_child(t_info)
		t_btn.add_child(t_hb)
		t_btn.pressed.connect(func():
			var tex_raws: Dictionary = pack_info.get("tex_raws", {}) if pack_info.get("tex_raws") is Dictionary else {}
			var tid_key := str(trec.get("id", ""))
			var rb: PackedByteArray = tex_raws.get(tid_key, PackedByteArray()) if tex_raws.get(tid_key) is PackedByteArray else PackedByteArray()
			var inst_id := TextureStore.install_rec(trec, {"pack_sig_status": str(pack_info.get("sig_status", AuthorCrypto.SIG_UNSIGNED)), "author_id": str(pack_info.get("author_id", ""))}, rb)
			if inst_id.is_empty():
				_say(I18nScript.t("Failed to install texture"))
				return
			_refresh_tex_lib_grid()
			_apply_lib_tex_to_selected(inst_id)
			_set_ui(UI.NONE)
			_say(I18nScript.t("Texture \"%s\" installed and selected") % str(trec.get("name", "")))
		)
		t_tile.add_child(t_btn)
		grid.add_child(t_tile)
	_tpl_resize_grid(grid)
	if not _packs.has(path):
		_packs.append(path)
	if persist:
		_data["packs"] = _packs.duplicate()
		_mark_dirty()
		_inv_tabs.current_tab = _inv_tabs.get_tab_idx_from_control(wrap)

func _pack_close(idx: int) -> void:
	var c := _inv_tabs.get_tab_control(idx)
	if c == null or not c.has_meta("pack"):
		_say(I18nScript.t("This tab cannot be closed"), 1.5)
		return
	_hover_end()
	_packs.erase(str(c.get_meta("pack")))
	_data["packs"] = _packs.duplicate()
	_mark_dirty()
	c.queue_free()

func _pack_use(tp: Dictionary) -> void:
	if tp.has("bundle"):
		_imp_use_bundle(tp["bundle"])
		return
	_tpl_cur = tp
	_tpl_baked = true
	_tpl_scale = 1.0
	_select_type("template")
	_set_ui(UI.NONE)

func _add_pts(m: Mesh, xf: Transform3D, out: PackedVector3Array, full: bool) -> void:
	if full and m.get_surface_count() > 0:
		var vs: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in vs:
			out.append(xf * v)
		return
	var bb := m.get_aabb()
	for ix in range(2):
		for iy in range(2):
			for iz in range(2):
				out.append(xf * (bb.position + bb.size * Vector3(ix, iy, iz)))

func _bp_export_done(path: String) -> void:
	if _imp_export_id != "":
		_imp_export_done(path)
		return
	if _bp_export_idx < 0 or _bp_export_idx >= _templates.size():
		return
	var tp: Dictionary = _templates[_bp_export_idx]
	if path.get_extension().to_lower() == PartStore.EXT_PART:
		_imp_export_template(tp, path)
		return
	if IO.bp_write(path, IO.bp_pack(str(tp["name"]), tp.get("tags", []), tp["objects"], tp.get("groups", {}))):
		_say(I18nScript.t("Blueprint saved: ") + path.get_file())
	else:
		_say(I18nScript.t("Failed to save file"))

func _bp_export_start(i: int) -> void:
	_imp_export_id = ""
	_bp_export_idx = i
	_imp_dlg_filters()
	_bp_export_dlg.current_file = IO.safe_filename(str(_templates[i]["name"])) + "." + PartStore.EXT_PART
	_bp_export_dlg.popup_centered_ratio(0.7)

func _bp_import(path: String) -> void:
	var xt := path.get_extension().to_lower()
	if xt == PartStore.EXT_PART or xt == PartStore.EXT_PACK:
		_imp_open(path)
		return
	if xt == TextureStore.EXT_TEX:
		_imp_tex_open(path)
		return
	var d := IO.bp_read(path)
	if d.is_empty():
		_say(I18nScript.t("File is corrupted or not a blueprint"))
		return
	_templates.append(d)
	var tdir := _tpl_dir()
	DirAccess.make_dir_recursive_absolute(tdir)
	IO.bp_write(tdir.path_join(IO.safe_filename(str(d.get("name", "imported"))) + "." + IO.BP_EXT), d)
	_refresh_templates()
	_say(I18nScript.t("Blueprint \"%s\" added to templates") % str(d["name"]))

func _delete_template_file(tpl_name: String) -> void:
	var roots := [_tpl_dir(), ProjectSettings.globalize_path("res://templates"), ProjectSettings.globalize_path("user://templates")]
	var target_fn := IO.safe_filename(tpl_name) + "." + IO.BP_EXT
	for root in roots:
		if not DirAccess.dir_exists_absolute(root):
			continue
		var stack := [root]
		while not stack.is_empty():
			var dpath: String = stack.pop_back()
			for sdir in DirAccess.get_directories_at(dpath):
				if not sdir.begins_with("."):
					stack.append(dpath.path_join(sdir))
			for fname in DirAccess.get_files_at(dpath):
				if fname.begins_with("."):
					continue
				var full := dpath.path_join(fname)
				if fname == target_fn or fname.get_basename() == tpl_name or fname.get_basename() == IO.safe_filename(tpl_name):
					DirAccess.remove_absolute(full)
				elif fname.get_extension().to_lower() == "obibp":
					var d := IO.bp_read(full)
					if str(d.get("name", "")) == tpl_name or str(d.get("name", "")).strip_edges().to_lower() == tpl_name.strip_edges().to_lower():
						DirAccess.remove_absolute(full)

func _tpl_del_ask(i: int) -> void:
	if i < 0 or i >= _templates.size():
		return
	var nm := str(_templates[i].get("name", I18nScript.t("Template")))
	var cd := ConfirmationDialog.new()
	cd.dialog_text = I18nScript.t("Delete template \"%s\"?") % nm
	cd.ok_button_text = I18nScript.t("Yes")
	cd.cancel_button_text = I18nScript.t("No")
	cd.confirmed.connect(func():
		_tpl_sel.clear()
		_delete_template_file(nm)
		for idx in range(_templates.size() - 1, -1, -1):
			if str(_templates[idx].get("name", "")) == nm:
				_templates.remove_at(idx)
		_refresh_templates()
		_say(I18nScript.t("Template \"%s\" deleted") % nm)
	)
	cd.visibility_changed.connect(func():
		if not cd.visible:
			cd.queue_free()
	)
	_ui_layer.add_child(cd)
	cd.popup_centered()

func _tpl_show_info(tp: Dictionary) -> void:
	var nm := str(tp.get("name", I18nScript.t("Template")))
	var t_objs: Array = tp.get("objects", [])
	var flat: Array = _expand_objects(t_objs)
	var cost: Dictionary = PartLib.calc_cost(flat, "auto")
	var ab: AABB = _tpl_bounds(t_objs)

	var has_paint := false
	var paint_bytes := 0
	for o in flat:
		if o is Dictionary:
			var pb := IO.get_paint_b64(o as Dictionary)
			if not pb.is_empty():
				has_paint = true
				paint_bytes += pb.length()

	var ad := AcceptDialog.new()
	ad.title = I18nScript.t("Template info: ") + nm
	ad.ok_button_text = I18nScript.t("Close")

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)

	var add_row := func(icon_name: String, txt: String, col: Color = Color.WHITE, fsz: int = 0) -> void:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.add_child(UIIcons.make_icon_rect(icon_name, 16, col))
		var lbl := Label.new()
		lbl.text = txt
		if fsz > 0:
			lbl.add_theme_font_size_override("font_size", fsz)
		if col != Color.WHITE:
			lbl.add_theme_color_override("font_color", col)
		hb.add_child(lbl)
		vb.add_child(hb)

	add_row.call("box", I18nScript.t("Template: %s") % nm, Color.WHITE, 16)
	add_row.call("dot_blue", I18nScript.t("Objects: %d (total parts: %d)") % [t_objs.size(), flat.size()])
	add_row.call("triangle_up", I18nScript.t("Polygons (triangles): ~%d") % int(cost.get("tris", 0)))
	add_row.call("shield", I18nScript.t("Collision shapes: %d") % int(cost.get("shapes", 0)))
	add_row.call("ruler", I18nScript.t("Dimensions (W × H × D): %.2f × %.2f × %.2f m") % [ab.size.x, ab.size.y, ab.size.z])
	add_row.call("palette", I18nScript.t("Draw calls: ~%d") % int(cost.get("draw", 1)))

	if has_paint:
		add_row.call("brush", I18nScript.t("Contains custom paint (~%d KB)") % int(paint_bytes / 1024), Color(0.4, 1.0, 0.6))

	ad.add_child(vb)
	ad.visibility_changed.connect(func():
		if not ad.visible:
			ad.queue_free()
	)
	_ui_layer.add_child(ad)
	ad.popup_centered(Vector2i(420, 260))

var _imp_export_id := ""

func _imp_lbl(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(360.0, 0.0)
	parent.add_child(l)

func _imp_files_dropped(files: PackedStringArray) -> void:
	if not is_inside_tree() or _ui_layer == null:
		return
	for p in files:
		var xt := p.get_extension().to_lower()
		if xt == PartStore.EXT_PART or xt == PartStore.EXT_PACK:
			_imp_open(p)
			return
		if xt == TextureStore.EXT_TEX:
			_imp_tex_open(p)
			return
	for p in files:
		if p.get_extension().to_lower() == IO.BP_EXT:
			_bp_import(p)
			return

func _imp_tex_open(path: String) -> void:
	var c: Dictionary = TextureStore.add_file(path)
	if not bool(c.get("ok", false)):
		_say(str(c.get("err", I18nScript.t("Failed to open texture"))))
		return
	_imp_card_show(c)

func _imp_open(path: String) -> void:
	var c: Dictionary = PartStore.add_file(path)
	if not c["ok"]:
		_say(str(c["err"]))
		return
	_imp_card_show(c)

func _imp_card_show(c: Dictionary) -> void:
	_hover_end()
	var parts: Array = c.get("parts", [])
	var texs: Array = c.get("textures", [])
	var p: Dictionary = c.get("part", {})
	var is_tex_kind: bool = str(c.get("kind", "")) == "tex" or (parts.is_empty() and not texs.is_empty())
	var one := (texs.size() == 1) if is_tex_kind else (parts.size() == 1 and texs.is_empty())
	var cd2 := ConfirmationDialog.new()
	cd2.title = (I18nScript.t("Import texture") if is_tex_kind else I18nScript.t("Import part")) if one else I18nScript.t("Import pack")
	cd2.ok_button_text = I18nScript.t("Add to library")
	cd2.cancel_button_text = I18nScript.t("Cancel")
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(380.0, 0.0)
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not parts.is_empty():
		tr.texture = _request_tpl_icon(c["preview"], 320, cd2, "", true)
		tr.custom_minimum_size = Vector2(360.0, 260.0)
	else:
		tr.custom_minimum_size = Vector2(160.0, 160.0)
		if not texs.is_empty() and texs[0] is Dictionary:
			TextureSpherePreview.request_preview(self, texs[0] as Dictionary, func(ptex: ImageTexture):
				if is_instance_valid(tr):
					tr.texture = ptex
			)
	vb.add_child(tr)
	var pack_meta: Dictionary = c["meta"] if c.get("meta") is Dictionary else {}
	var pack_nm: String = str(pack_meta.get("name", ""))
	var title_txt := ""
	if is_tex_kind:
		if one and not texs.is_empty():
			var t0: Dictionary = texs[0] as Dictionary
			title_txt = "%s (%dx%d)" % [str(t0.get("name", I18nScript.t("Texture"))), int(t0.get("w", 0)), int(t0.get("h", 0))]
		else:
			title_txt = (I18nScript.t("Texture pack \"%s\": %d pcs") % [pack_nm, texs.size()]) if pack_nm != "" else (I18nScript.t("Texture pack: %d pcs") % texs.size())
	else:
		if parts.size() == 1 and texs.is_empty():
			title_txt = str(p.get("name", I18nScript.t("Part")))
		elif texs.is_empty():
			title_txt = (I18nScript.t("Pack \"%s\": %d parts") % [pack_nm, parts.size()]) if pack_nm != "" else (I18nScript.t("Pack: %d parts") % parts.size())
		else:
			title_txt = (I18nScript.t("Pack \"%s\": %d parts, %d textures") % [pack_nm, parts.size(), texs.size()]) if pack_nm != "" else (I18nScript.t("Pack: %d parts, %d textures") % [parts.size(), texs.size()])
	_imp_lbl(vb, title_txt)
	var au := str(c.get("author", ""))
	_imp_lbl(vb, I18nScript.t("Author: ") + (au if au != "" else I18nScript.t("unspecified")))
	var sig_st: String = str(c.get("sig_status", AuthorCrypto.SIG_UNSIGNED))
	var sig_aid: String = str(c.get("author_id", ""))
	var sig_lbl := Label.new()
	sig_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sig_lbl.custom_minimum_size = Vector2(360.0, 0.0)
	if sig_st == AuthorCrypto.SIG_VALID:
		sig_lbl.text = I18nScript.t("Protection: valid author signature (ID: %s)") % AuthorCrypto.format_code(sig_aid)
		sig_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55))
	elif sig_st == AuthorCrypto.SIG_INVALID:
		sig_lbl.text = I18nScript.t("WARNING: signature broken — file was modified!")
		sig_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	else:
		sig_lbl.text = I18nScript.t("Protection: unsigned file")
		sig_lbl.add_theme_color_override("font_color", Color(0.75, 0.75, 0.78))
	vb.add_child(sig_lbl)
	var csha: String = str(c.get("content_sha", ""))
	if not csha.is_empty():
		_imp_lbl(vb, (I18nScript.t("Texture code: ") if (is_tex_kind and one) else I18nScript.t("File code: ")) + AuthorCrypto.format_code(csha, 4, 8))
	var t_name: String = pack_nm if (not one and pack_nm != "") else (str((texs[0] as Dictionary).get("name", "")) if (is_tex_kind and not texs.is_empty()) else str(p.get("name", "")))
	var trust_kind: String = "tex" if is_tex_kind else "part"
	var imp_trust: Dictionary = TrustStore.check_and_remember(trust_kind, t_name, au, sig_st, sig_aid, csha, bool(c.get("protected", false)))
	if bool(imp_trust.get("conflict", false)):
		var w_lbl := Label.new()
		w_lbl.text = str(imp_trust["reason"])
		w_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		w_lbl.custom_minimum_size = Vector2(360.0, 0.0)
		w_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		vb.add_child(w_lbl)
	if not parts.is_empty():
		_imp_lbl(vb, (I18nScript.t("Map cost: %s%% of budget") if one else I18nScript.t("Pack cost (one of each): %s%% of budget")) % str(c["cost_pct"]))
		_imp_lbl(vb, I18nScript.t("Part hash: ") + str(c["hash"]).substr(0, 8))
		for q in parts:
			if not bool((q as Dictionary)["remix"]):
				_imp_lbl(vb, I18nScript.t("Author disabled ungrouping and making unique: ") + str(q["name"]))
		if int(c.get("lights", 0)) > 0:
			_imp_lbl(vb, I18nScript.t("Internal lights stripped: %d") % int(c["lights"]))
	if not texs.is_empty() and not (is_tex_kind and one):
		_imp_lbl(vb, I18nScript.t("Included textures: %d pcs") % texs.size())
	cd2.add_child(vb)
	cd2.confirmed.connect(_imp_card_ok.bind(c))
	cd2.visibility_changed.connect(func():
		if not cd2.visible:
			cd2.queue_free()
	)
	_ui_layer.add_child(cd2)
	cd2.popup_centered()

func _imp_card_ok(c: Dictionary) -> void:
	if str(c.get("kind", "")) == "tex":
		var trec: Dictionary = c.get("tex", {})
		var rb: PackedByteArray = c.get("raw_obi", PackedByteArray()) if c.get("raw_obi") is PackedByteArray else PackedByteArray()
		var tid := TextureStore.install_rec(trec, {"pack_sig_status": str(c.get("sig_status", AuthorCrypto.SIG_UNSIGNED)), "author_id": str(c.get("author_id", ""))}, rb)
		if tid.is_empty():
			_say(I18nScript.t("Failed to save texture to library"))
			return
		_refresh_tex_lib_grid()
		if not _selected.is_empty():
			_apply_lib_tex_to_selected(tid)
			_say(I18nScript.t("Texture added to library and applied"))
		else:
			_say(I18nScript.t("Texture added to library"))
		return
	var res: Dictionary = PartStore.install_card_all(c)
	var ids: Array = res.get("parts", [])
	var tids: Array = res.get("textures", [])
	if ids.is_empty() and tids.is_empty():
		_say(I18nScript.t("Failed to save contents to library"))
		return
	_refresh_templates()
	_refresh_tex_lib_grid()
	if ids.size() == 1 and (c.get("parts", []) as Array).size() == 1 and tids.is_empty():
		var b: Dictionary = PartStore.bundle(str(ids[0]))
		if not b.is_empty():
			_say(I18nScript.t("Part \"%s\" added to library. Click on the map to place") % str(b["part"]["name"]))
			_imp_use_bundle(b)
			return
	_say(I18nScript.t("Added to library: %d parts, %d textures") % [ids.size(), tids.size()])

func _imp_embed(b: Dictionary) -> bool:
	if not (_data.get("parts") is Dictionary):
		_data["parts"] = {}
	var parts: Dictionary = _data["parts"]
	var all: Dictionary = b["all"]
	var add: Dictionary = {}
	for k in all:
		if not parts.has(k):
			add[k] = (all[k] as Dictionary).duplicate(true)
	if add.is_empty():
		PartLib.set_parts(parts)
		return true
	if not IO.opt2_no_limit and parts.size() + add.size() > PartLib.MAX_PARTS:
		_say(I18nScript.t("Too many parts in map (limit %d)") % PartLib.MAX_PARTS)
		return false
	var test := parts.duplicate()
	test.merge(add)
	var ve: String = PartLib.validate(test)
	if ve != "":
		_say(ve)
		return false
	parts.merge(add)
	PartLib.set_parts(parts)
	_mark_dirty()
	return true

func _imp_use_bundle(b: Dictionary) -> void:
	if not _imp_embed(b):
		return
	var p: Dictionary = b["part"]
	var inst: Dictionary = PartLib.make_inst(str(p["id"]), {"pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.72, 0.72, 0.74, 1.0]})
	_tpl_cur = {"name": str(p["name"]), "tags": [], "groups": {}, "objects": [inst]}
	_tpl_baked = false
	_tpl_scale = 1.0
	_select_type("template")
	_set_ui(UI.NONE)

func _imp_use_id(id: String) -> void:
	var b: Dictionary = PartStore.bundle(id)
	if b.is_empty():
		_say(I18nScript.t("Part not found or corrupted"))
		return
	_imp_use_bundle(b)

func _imp_pack_read(path: String) -> Dictionary:
	var out: Array = []
	var c: Dictionary = PartStore.add_file(path)
	if not c["ok"]:
		_say(str(c["err"]))
		return {"tpls": out, "info": {}}
	var all: Dictionary = (c["deps"] as Dictionary).duplicate()
	for p in c["parts"]:
		all[p["id"]] = p
	for p in c["parts"]:
		var pd: Dictionary = p
		out.append({"name": str(pd["name"]), "tags": [], "groups": {}, "objects": PartStore.preview_part(pd, all), "bundle": {"part": pd, "deps": c["deps"], "all": all}})
	return {"tpls": out, "info": c}

func _imp_pack_tpls(path: String) -> Array:
	return _imp_pack_read(path)["tpls"]

func _imp_lib_tiles() -> void:
	var lib: Array = PartStore.list()
	if lib.is_empty():
		return
	var q := ""
	if _tpl_search != null:
		q = _tpl_search.text.strip_edges().to_lower()
	var shown := 0
	for it in lib:
		var id := str(it["id"])
		if q != "" and str(it["name"]).to_lower().find(q) < 0:
			continue
		if shown >= 40:
			break
		shown += 1
		var tile := VBoxContainer.new()
		tile.custom_minimum_size = Vector2(370.0, 0.0)
		tile.add_theme_constant_override("separation", 4)
		_tpl_list.add_child(tile)
		var prev_objs: Array = PartStore.preview_of(id)
		var pb := Button.new()
		pb.custom_minimum_size = Vector2(370.0, 300.0)
		pb.add_theme_constant_override("icon_max_width", 360)
		pb.focus_mode = Control.FOCUS_NONE
		if prev_objs.size() > 500:
			pb.text = I18nScript.t("Large structure\n(%d objects)\n(no preview)") % prev_objs.size()
			pb.add_theme_font_size_override("font_size", 16)
			pb.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
		else:
			var lib_key := "lib:%s:%d" % [id, prev_objs.size()]
			pb.icon = _request_tpl_icon(prev_objs, 320, pb, lib_key)
			pb.expand_icon = true
			pb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pb.mouse_entered.connect(_hover_begin.bind(pb, {"kind": "tpl", "objs": prev_objs}))
			pb.mouse_exited.connect(_hover_end)
		pb.pressed.connect(_imp_use_id.bind(id))
		tile.add_child(pb)
		var act_bar := HBoxContainer.new()
		act_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		act_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		act_bar.offset_top = 3.0
		act_bar.offset_right = -3.0
		act_bar.add_theme_constant_override("separation", 2)
		act_bar.modulate = Color(1.0, 1.0, 1.0, 0.45)
		act_bar.mouse_filter = Control.MOUSE_FILTER_PASS
		pb.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		pb.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		act_bar.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		act_bar.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		pb.add_child(act_bar)
		var b_i := Button.new()
		b_i.text = ""
		UIIcons.set_button_icon(b_i, "info", 14)
		b_i.custom_minimum_size = Vector2(22.0, 22.0)
		b_i.tooltip_text = I18nScript.t("Part info (tris, size, resources)")
		b_i.focus_mode = Control.FOCUS_NONE
		b_i.add_theme_font_size_override("font_size", 11)
		var it_tp := {"name": str(it.get("name", I18nScript.t("Part"))), "objects": prev_objs}
		b_i.pressed.connect(_tpl_show_info.bind(it_tp))
		act_bar.add_child(b_i)
		var b_x := Button.new()
		b_x.custom_minimum_size = Vector2(22.0, 22.0)
		b_x.tooltip_text = I18nScript.t("Save part file (.obipart)")
		b_x.focus_mode = Control.FOCUS_NONE
		b_x.add_child(ToolIconScript.new("file"))
		b_x.pressed.connect(_imp_export_start.bind(id))
		act_bar.add_child(b_x)
		var b_d := Button.new()
		b_d.text = "✕"
		b_d.custom_minimum_size = Vector2(22.0, 22.0)
		b_d.tooltip_text = I18nScript.t("Delete from library")
		b_d.focus_mode = Control.FOCUS_NONE
		b_d.add_theme_font_size_override("font_size", 11)
		b_d.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
		b_d.pressed.connect(_imp_del_ask.bind(id))
		act_bar.add_child(b_d)
		var nl := Label.new()
		nl.text = str(it["name"])
		nl.clip_text = true
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.tooltip_text = str(it["name"]) + ("" if bool(it["remix"]) else I18nScript.t("  (non-remixable)"))
		tile.add_child(nl)

func _imp_lib_tiles_async(pct_from: float = 52.0, pct_to: float = 54.0) -> bool:
	var lib: Array = PartStore.list()
	if lib.is_empty():
		return true
	var q := ""
	if _tpl_search != null:
		q = _tpl_search.text.strip_edges().to_lower()
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var slice_t: int = Time.get_ticks_usec()
	var shown := 0
	var est_total: int = maxi(mini(lib.size(), 40), 1)
	for it in lib:
		var id := str(it["id"])
		if q != "" and str(it["name"]).to_lower().find(q) < 0:
			continue
		if shown >= 40:
			break
		shown += 1
		var tile := VBoxContainer.new()
		tile.custom_minimum_size = Vector2(370.0, 0.0)
		tile.add_theme_constant_override("separation", 4)
		_tpl_list.add_child(tile)
		var prev_objs: Array = PartStore.preview_of(id)
		var pb := Button.new()
		pb.custom_minimum_size = Vector2(370.0, 300.0)
		pb.add_theme_constant_override("icon_max_width", 360)
		pb.focus_mode = Control.FOCUS_NONE
		if prev_objs.size() > 500:
			pb.text = I18nScript.t("Large structure\n(%d objects)\n(no preview)") % prev_objs.size()
			pb.add_theme_font_size_override("font_size", 16)
			pb.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
		else:
			var lib_key := "lib:%s:%d" % [id, prev_objs.size()]
			pb.icon = _request_tpl_icon(prev_objs, 320, pb, lib_key)
			pb.expand_icon = true
			pb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pb.mouse_entered.connect(_hover_begin.bind(pb, {"kind": "tpl", "objs": prev_objs}))
			pb.mouse_exited.connect(_hover_end)
		pb.pressed.connect(_imp_use_id.bind(id))
		tile.add_child(pb)
		var act_bar := HBoxContainer.new()
		act_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		act_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		act_bar.offset_top = 3.0
		act_bar.offset_right = -3.0
		act_bar.add_theme_constant_override("separation", 2)
		act_bar.modulate = Color(1.0, 1.0, 1.0, 0.45)
		act_bar.mouse_filter = Control.MOUSE_FILTER_PASS
		pb.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		pb.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		act_bar.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		act_bar.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		pb.add_child(act_bar)
		var b_i := Button.new()
		b_i.text = ""
		UIIcons.set_button_icon(b_i, "info", 14)
		b_i.custom_minimum_size = Vector2(22.0, 22.0)
		b_i.tooltip_text = I18nScript.t("Part info (tris, size, resources)")
		b_i.focus_mode = Control.FOCUS_NONE
		b_i.add_theme_font_size_override("font_size", 11)
		var it_tp := {"name": str(it.get("name", I18nScript.t("Part"))), "objects": prev_objs}
		b_i.pressed.connect(_tpl_show_info.bind(it_tp))
		act_bar.add_child(b_i)
		var b_x := Button.new()
		b_x.custom_minimum_size = Vector2(22.0, 22.0)
		b_x.tooltip_text = I18nScript.t("Save part file (.obipart)")
		b_x.focus_mode = Control.FOCUS_NONE
		b_x.add_child(ToolIconScript.new("file"))
		b_x.pressed.connect(_imp_export_start.bind(id))
		act_bar.add_child(b_x)
		var b_d := Button.new()
		b_d.text = "✕"
		b_d.custom_minimum_size = Vector2(22.0, 22.0)
		b_d.tooltip_text = I18nScript.t("Delete from library")
		b_d.focus_mode = Control.FOCUS_NONE
		b_d.add_theme_font_size_override("font_size", 11)
		b_d.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
		b_d.pressed.connect(_imp_del_ask.bind(id))
		act_bar.add_child(b_d)
		var nl := Label.new()
		nl.text = str(it["name"])
		nl.clip_text = true
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.tooltip_text = str(it["name"]) + ("" if bool(it["remix"]) else I18nScript.t("  (non-remixable)"))
		tile.add_child(nl)
		if not is_headless and Time.get_ticks_usec() - slice_t >= 6000:
			LoadingOverlayScript.update_progress(lerpf(pct_from, pct_to, float(shown) / float(est_total)), I18nScript.t("Part library previews (%d)...") % shown)
			await get_tree().process_frame
			if not is_inside_tree():
				return false
			slice_t = Time.get_ticks_usec()
	return true

func _imp_del_ask(id: String) -> void:
	var cd3 := ConfirmationDialog.new()
	cd3.dialog_text = I18nScript.t("Delete part from library?\nIt will stay embedded on maps.")
	cd3.ok_button_text = I18nScript.t("Yes")
	cd3.cancel_button_text = I18nScript.t("No")
	cd3.confirmed.connect(func():
		PartStore.remove(id)
		_refresh_templates()
	)
	cd3.visibility_changed.connect(func():
		if not cd3.visible:
			cd3.queue_free()
	)
	_ui_layer.add_child(cd3)
	cd3.popup_centered()

func _imp_dlg_filters() -> void:
	var f := I18nScript.t("*.obipart ; OBI-FPV Part")
	var fl := PackedStringArray([f])
	for x in _bp_export_dlg.filters:
		if x != f:
			fl.append(x)
	_bp_export_dlg.filters = fl

func _imp_export_start(id: String) -> void:
	var p: Dictionary = PartStore.load_part(id)
	_imp_export_id = id
	_bp_export_idx = -1
	_imp_dlg_filters()
	_bp_export_dlg.current_file = IO.safe_filename(str(p.get("name", I18nScript.t("part")))) + "." + PartStore.EXT_PART
	_bp_export_dlg.popup_centered_ratio(0.7)

func _imp_export_done(path: String) -> void:
	var id := _imp_export_id
	_imp_export_id = ""
	var p: Dictionary = PartStore.load_part(id)
	var want_prot: bool = _pack_prot_chk.button_pressed if _pack_prot_chk != null else true
	if PartStore.export_part(id, path, {"name": str(p.get("name", "")), "author": str(p.get("author", "")), "protected": want_prot}):
		_say(I18nScript.t("Part saved: ") + path.get_file())
	else:
		_say(I18nScript.t("Failed to save file"))

func _imp_export_template(tp: Dictionary, path: String) -> void:
	var bp: Dictionary = IO.bp_pack(str(tp["name"]), tp.get("tags", []), tp["objects"], tp.get("groups", {}))
	var part: Dictionary = PartLib.from_bp(bp, str(_data.get("creator", "")))
	var id := "" if part.is_empty() else PartStore.install(part)
	var want_prot: bool = _pack_prot_chk.button_pressed if _pack_prot_chk != null else true
	if id != "" and PartStore.export_part(id, path, {"name": str(part["name"]), "author": str(part["author"]), "protected": want_prot}):
		_say(I18nScript.t("Part saved: ") + path.get_file())
		_refresh_templates()
	else:
		_say(I18nScript.t("Failed to save file"))

func _refresh_templates() -> void:
	if _tpl_list == null:
		return
	_hover_end()
	_tpl_btns.clear()
	for ch in _tpl_list.get_children():
		ch.queue_free()
	_imp_lib_tiles()
	var q := ""
	if _tpl_search != null:
		q = _tpl_search.text.strip_edges().to_lower()
	if _templates.is_empty() and _tpl_list.get_child_count() == 0:
		var e := Label.new()
		e.text = I18nScript.t("No templates yet. Create a blueprint from selection or import a file.")
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.custom_minimum_size = Vector2(700.0, 0.0)
		_tpl_list.add_child(e)
		return
	for i in range(_templates.size()):
		var tp: Dictionary = _templates[i]
		if q != "" and str(tp["name"]).to_lower().find(q) < 0:
			continue
		var tile := VBoxContainer.new()
		tile.add_theme_constant_override("separation", 2)
		_tpl_list.add_child(tile)
		var t_objs: Array = tp.get("objects", [])
		var pb := Button.new()
		pb.focus_mode = Control.FOCUS_NONE
		if t_objs.size() > 500:
			pb.text = I18nScript.t("%d parts") % t_objs.size()
			pb.tooltip_text = I18nScript.t("Large structure (%d objects)\n(no preview)") % t_objs.size()
			pb.add_theme_font_size_override("font_size", 13)
			pb.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
		else:
			var tpl_key := "tpl:%s:%d:%d" % [str(tp.get("name", "")), t_objs.size(), t_objs.hash()]
			pb.icon = _request_tpl_icon(t_objs, 320, pb, tpl_key)
			pb.expand_icon = true
			pb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pb.mouse_entered.connect(_hover_begin.bind(pb, {"kind": "tpl", "objs": t_objs}))
			pb.mouse_exited.connect(_hover_end)
		_tpl_btns[i] = pb
		pb.pressed.connect(_tpl_click.bind(i))
		pb.set_drag_forwarding(_hb_drag.bind(pb, {"k": "tpl", "tpl": tp, "baked": true}), Callable(), Callable())
		tile.add_child(pb)
		var act_bar := HBoxContainer.new()
		act_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		act_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		act_bar.offset_top = 3.0
		act_bar.offset_right = -3.0
		act_bar.add_theme_constant_override("separation", 2)
		act_bar.modulate = Color(1.0, 1.0, 1.0, 0.45)
		act_bar.mouse_filter = Control.MOUSE_FILTER_PASS
		pb.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		pb.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		act_bar.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		act_bar.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		pb.add_child(act_bar)
		var b_i := Button.new()
		b_i.text = ""
		UIIcons.set_button_icon(b_i, "info", 14)
		b_i.custom_minimum_size = Vector2(22.0, 22.0)
		b_i.tooltip_text = I18nScript.t("Template info (tris, size, resources)")
		b_i.focus_mode = Control.FOCUS_NONE
		b_i.add_theme_font_size_override("font_size", 11)
		b_i.pressed.connect(_tpl_show_info.bind(tp))
		act_bar.add_child(b_i)
		var b_x := Button.new()
		b_x.custom_minimum_size = Vector2(22.0, 22.0)
		b_x.tooltip_text = I18nScript.t("Save blueprint file")
		b_x.focus_mode = Control.FOCUS_NONE
		b_x.add_child(ToolIconScript.new("file"))
		b_x.pressed.connect(_bp_export_start.bind(i))
		act_bar.add_child(b_x)
		var b_d := Button.new()
		b_d.text = "✕"
		b_d.custom_minimum_size = Vector2(22.0, 22.0)
		b_d.tooltip_text = I18nScript.t("Delete template")
		b_d.focus_mode = Control.FOCUS_NONE
		b_d.add_theme_font_size_override("font_size", 11)
		b_d.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
		b_d.pressed.connect(_tpl_del_ask.bind(i))
		act_bar.add_child(b_d)
		var nl := Label.new()
		nl.text = "%s (%d)" % [str(tp["name"]), (tp["objects"] as Array).size()]
		nl.clip_text = true
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.tooltip_text = I18nScript.t("%s (%d parts)") % [str(tp["name"]), (tp["objects"] as Array).size()]
		tile.add_child(nl)
	_tpl_resize_grid(_tpl_list)
	_tpl_sel_refresh()

func _refresh_templates_async(pct_from: float = 52.0, pct_to: float = 56.0) -> bool:
	if _tpl_list == null:
		return true
	_hover_end()
	_tpl_btns.clear()
	for ch in _tpl_list.get_children():
		ch.queue_free()
	var mid_pct: float = lerpf(pct_from, pct_to, 0.4)
	var imp_ok: bool = await _imp_lib_tiles_async(pct_from, mid_pct)
	if not imp_ok or not is_inside_tree():
		return false
	var q := ""
	if _tpl_search != null:
		q = _tpl_search.text.strip_edges().to_lower()
	if _templates.is_empty() and _tpl_list.get_child_count() == 0:
		var e := Label.new()
		e.text = I18nScript.t("No templates yet. Create a blueprint from selection or import a file.")
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.custom_minimum_size = Vector2(700.0, 0.0)
		_tpl_list.add_child(e)
		return true
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var slice_t: int = Time.get_ticks_usec()
	var tpl_total: int = maxi(_templates.size(), 1)
	for i in range(_templates.size()):
		var tp: Dictionary = _templates[i]
		if q != "" and str(tp["name"]).to_lower().find(q) < 0:
			continue
		var tile := VBoxContainer.new()
		tile.add_theme_constant_override("separation", 2)
		_tpl_list.add_child(tile)
		var t_objs: Array = tp.get("objects", [])
		var pb := Button.new()
		pb.focus_mode = Control.FOCUS_NONE
		if t_objs.size() > 500:
			pb.text = I18nScript.t("%d parts") % t_objs.size()
			pb.tooltip_text = I18nScript.t("Large structure (%d objects)\n(no preview)") % t_objs.size()
			pb.add_theme_font_size_override("font_size", 13)
			pb.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
		else:
			var tpl_key := "tpl:%s:%d:%d" % [str(tp.get("name", "")), t_objs.size(), t_objs.hash()]
			pb.icon = _request_tpl_icon(t_objs, 320, pb, tpl_key)
			pb.expand_icon = true
			pb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pb.mouse_entered.connect(_hover_begin.bind(pb, {"kind": "tpl", "objs": t_objs}))
			pb.mouse_exited.connect(_hover_end)
		_tpl_btns[i] = pb
		pb.pressed.connect(_tpl_click.bind(i))
		pb.set_drag_forwarding(_hb_drag.bind(pb, {"k": "tpl", "tpl": tp, "baked": true}), Callable(), Callable())
		tile.add_child(pb)
		var act_bar := HBoxContainer.new()
		act_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		act_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		act_bar.offset_top = 3.0
		act_bar.offset_right = -3.0
		act_bar.add_theme_constant_override("separation", 2)
		act_bar.modulate = Color(1.0, 1.0, 1.0, 0.45)
		act_bar.mouse_filter = Control.MOUSE_FILTER_PASS
		pb.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		pb.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		act_bar.mouse_entered.connect(func(): act_bar.modulate.a = 1.0)
		act_bar.mouse_exited.connect(func(): act_bar.modulate.a = 0.45)
		pb.add_child(act_bar)
		var b_i := Button.new()
		b_i.text = ""
		UIIcons.set_button_icon(b_i, "info", 14)
		b_i.custom_minimum_size = Vector2(22.0, 22.0)
		b_i.tooltip_text = I18nScript.t("Template info (tris, size, resources)")
		b_i.focus_mode = Control.FOCUS_NONE
		b_i.add_theme_font_size_override("font_size", 11)
		b_i.pressed.connect(_tpl_show_info.bind(tp))
		act_bar.add_child(b_i)
		var b_x := Button.new()
		b_x.custom_minimum_size = Vector2(22.0, 22.0)
		b_x.tooltip_text = I18nScript.t("Save blueprint file")
		b_x.focus_mode = Control.FOCUS_NONE
		b_x.add_child(ToolIconScript.new("file"))
		b_x.pressed.connect(_bp_export_start.bind(i))
		act_bar.add_child(b_x)
		var b_d := Button.new()
		b_d.text = "✕"
		b_d.custom_minimum_size = Vector2(22.0, 22.0)
		b_d.tooltip_text = I18nScript.t("Delete template")
		b_d.focus_mode = Control.FOCUS_NONE
		b_d.add_theme_font_size_override("font_size", 11)
		b_d.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
		b_d.pressed.connect(_tpl_del_ask.bind(i))
		act_bar.add_child(b_d)
		var nl := Label.new()
		nl.text = "%s (%d)" % [str(tp["name"]), (tp["objects"] as Array).size()]
		nl.clip_text = true
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.tooltip_text = I18nScript.t("%s (%d parts)") % [str(tp["name"]), (tp["objects"] as Array).size()]
		tile.add_child(nl)
		if not is_headless and Time.get_ticks_usec() - slice_t >= 6000:
			LoadingOverlayScript.update_progress(lerpf(mid_pct, pct_to, float(i + 1) / float(tpl_total)), I18nScript.t("Preparing templates (%d / %d)...") % [i + 1, _templates.size()])
			await get_tree().process_frame
			if not is_inside_tree():
				return false
			slice_t = Time.get_ticks_usec()
	_tpl_resize_grid(_tpl_list)
	_tpl_sel_refresh()
	return true

func _tpl_use(i: int, baked: bool = true) -> void:
	if i < 0 or i >= _templates.size():
		return
	var tp: Dictionary = _templates[i]
	if _tool == TOOL.DELETE:
		_tpl_cur = tp
		_start_cut_mode("template", _tpl_cur)
		_set_ui(UI.NONE)
		return
	_tpl_cur = tp
	_tpl_baked = baked
	_tpl_scale = 1.0

	var tobjs: Array = tp.get("objects", [])
	if tobjs.size() > 50:
		await _prog_show(I18nScript.t("Preparing template \"%s\"") % str(tp.get("name", I18nScript.t("Template"))), I18nScript.t("Building geometry (%d objects)...") % tobjs.size(), 25.0)
		await _prog_update_and_present(60.0, I18nScript.t("Creating 3D ghost..."))
		_select_type("template")
		_set_ui(UI.NONE)
		_prog_update(100.0, I18nScript.t("Done!"))
		_prog_hide()
	else:
		_select_type("template")
		_set_ui(UI.NONE)

func _tpl_create() -> void:
	var nm := _tpl_name.text.strip_edges()
	if nm == "":
		_say(I18nScript.t("Enter template name"))
		return
	if _selected.is_empty():
		_say(I18nScript.t("Select objects on the map first"))
		return

	await _prog_show(I18nScript.t("Creating template \"%s\"") % nm, I18nScript.t("Collecting selected objects..."), 15.0)

	var objs := _tpl_expand(_sel_objects_rel())
	if objs.is_empty():
		_prog_hide()
		_say(I18nScript.t("Nothing to save into template"))
		return

	await _prog_update_and_present(45.0, I18nScript.t("Packing structure (%d objects)...") % objs.size())

	var new_tpl := {"name": nm, "tags": IO.parse_tags(_tpl_tags.text), "groups": IO.groups_for(objs, _data["groups"]), "objects": objs}
	_templates.append(new_tpl)

	await _prog_update_and_present(75.0, I18nScript.t("Saving file to disk..."))

	var tdir := _tpl_dir()
	DirAccess.make_dir_recursive_absolute(tdir)
	var out_bp_path: String = tdir.path_join(IO.safe_filename(nm) + "." + IO.BP_EXT)
	await LoadingOverlayScript.run_threaded(
		func() -> bool:
			IO.bp_write(out_bp_path, new_tpl)
			return true,
		I18nScript.t("Saving file to disk"),
		75.0,
		86.0
	)
	if not is_inside_tree():
		_prog_hide()
		return
	_tpl_name.text = ""
	_tpl_tags.text = ""

	await _prog_update_and_present(88.0, I18nScript.t("Refreshing template library..."))

	var tpl_ref_ok: bool = await _refresh_templates_async(88.0, 98.0)
	if not tpl_ref_ok or not is_inside_tree():
		_prog_hide()
		return

	_prog_update(100.0, I18nScript.t("Done!"))
	_prog_hide()

	_say(I18nScript.t("Template \"%s\" saved (%d objects)") % [nm, objs.size()])

func _tpl_expand(objs: Array) -> Array:
	return _expand_objects(objs)

func _opt2_tpl_part() -> String:
	if _tpl_rel.is_empty():
		return ""
	var nm := str(_tpl_cur.get("name", I18nScript.t("Template")))
	var key := "%s|%d" % [nm, hash(_tpl_rel)]
	_opt2_parts_ensure()
	var parts: Dictionary = _data["parts"]
	for pid in parts:
		if str((parts[pid] as Dictionary).get("tpl", "")) == key:
			return str(pid)
	var objs: Array = []
	for s in _tpl_rel:
		var d: Dictionary = (s as Dictionary).duplicate(true)
		d.erase("group")
		objs.append(d)
	var bpd := {"bp": 1, "name": nm, "tags": [], "groups": {}, "objects": objs}
	var part: Dictionary = PartLib.from_bp(bpd, str(_data.get("creator", "")))
	if part.is_empty():
		return ""
	if PartLib.validate({str(part.get("id", "")): part}) != "":
		return ""
	part["tpl"] = key
	parts[str(part["id"])] = part
	PartLib.set_parts(parts)
	return str(part["id"])

func _opt2_place_tpl_inst() -> bool:
	var pid := _opt2_tpl_part()
	if pid == "":
		return false
	var cur: Dictionary = IO.opt2_cost(_data["objects"], _data["parts"])
	if not IO.opt2_can_add(cur, 1, 0):
		_say(I18nScript.t("Map is full: template not added"))
		return true
	var nm := str(_tpl_cur.get("name", ""))
	var bp := _place_pos()
	var isrc := {"pos": [bp.x, bp.y, bp.z], "rot": [_sel_rot.x, _sel_rot.y, _sel_rot.z], "scale": [1.0, 1.0, 1.0], "color": [0.72, 0.72, 0.74, 1.0], "name": nm}
	var io: Dictionary = PartLib.make_inst(pid, isrc)
	if not _obj_ok(io, bp):
		_say(I18nScript.t("Cannot place here: goal/ball zone or arena boundary"))
		return true
	_opt2_undo_group_begin(I18nScript.t("Template: ") + nm)
	(_data["objects"] as Array).append(io)
	Opt2Prof.b("inst.build")
	_spawn_node(io)
	Opt2Prof.e("inst.build")
	_opt2_undo_group_end()
	_mark_dirty()
	return true
