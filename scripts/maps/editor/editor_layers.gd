extends "res://scripts/maps/editor/editor_sel.gd"

func _layers_aim(path: Array, idx: int) -> void:
	_layers_pick(path, false, idx)
	if _selected.is_empty():
		return
	var d := _sel_box().get_center() - _cam.global_position
	if d.length() < 0.01:
		return
	d = d.normalized()
	_yaw = atan2(-d.x, -d.z)
	_pitch = clampf(asin(d.y), -1.55, 1.55)
	_cam.rotation = Vector3(_pitch, _yaw, 0.0)
	_aim_t = 1.5

func _layers_row_btns(hb: HBoxContainer, idxs: Array, path: Array, idx: int) -> void:
	var all_hid := not idxs.is_empty()
	for k in idxs:
		if not bool((_data["objects"][k] as Dictionary).get("hid", false)):
			all_hid = false
	var eb := Button.new()
	eb.custom_minimum_size = Vector2(40.0, 40.0)
	eb.tooltip_text = I18nScript.t("Hide / show layer (90% transparency)")
	eb.focus_mode = Control.FOCUS_NONE
	eb.add_child(ToolIconScript.new("eye_off" if all_hid else "eye"))
	eb.pressed.connect(func(): _layers_set_hid(idxs, not all_hid))
	hb.add_child(eb)
	var ab := Button.new()
	ab.custom_minimum_size = Vector2(40.0, 40.0)
	ab.tooltip_text = I18nScript.t("Aim camera at layer and highlight")
	ab.focus_mode = Control.FOCUS_NONE
	ab.add_child(ToolIconScript.new("aim"))
	ab.pressed.connect(func(): _layers_aim(path, idx))
	hb.add_child(ab)
	var fb_t := ""
	if idx >= 0:
		fb_t = str((_data["objects"][idx] as Dictionary).get("type", ""))
	if path.size() > 0 or fb_t == "baked":
		var fb := Button.new()
		fb.custom_minimum_size = Vector2(40.0, 40.0)
		fb.tooltip_text = I18nScript.t("Unbake", &"ed_layer_unbake") if fb_t == "baked" else I18nScript.t("Bake group")
		fb.focus_mode = Control.FOCUS_NONE
		fb.add_child(ToolIconScript.new("fire"))
		if fb_t == "baked":
			fb.pressed.connect(func(): _unbake_idx([idx]))
		else:
			fb.pressed.connect(func(): _bake_idx(idxs, str((_data["groups"] as Dictionary).get(str(path[path.size() - 1]), I18nScript.t("Group"))), path.slice(0, path.size() - 1)))
		hb.add_child(fb)

func _layers_hl(b: Button) -> void:
	var osb := _ed_btn_sb(UITokens.BG_PANEL_ALT, _sel_glow_col, 4.0, 4.0, 4.0)
	osb.border_width = 3.0
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, osb)
	b.set_meta("sb", osb)
	_layer_sel_btns.append(b)

func _sel_sig() -> int:
	var sg := _selected.size()
	if sg > 0 and is_instance_valid(_selected[sg - 1]):
		sg = sg * 31 + int((_selected[sg - 1] as Node).get_instance_id() % 1000003)
	return sg

func _group_idx(path: Array) -> Array:
	_opt2_ly_ensure()
	if path.is_empty():
		var all: Array = []
		all.resize((_data["objects"] as Array).size())
		for k in range(all.size()):
			all[k] = k
		return all
	return _opt2_ly_mem.get(_gkey(path), [])

func _layers_set_hid(idxs: Array, hid: bool) -> void:
	if idxs.is_empty():
		return
	_push_undo(I18nScript.t("Hide layer"))
	for k in idxs:
		var od: Dictionary = _data["objects"][k]
		if hid:
			od["hid"] = true
		else:
			od.erase("hid")
		_apply_hid(k)
	_mark_dirty()
	_refresh_layers()

func _apply_hid(i: int) -> void:
	var n := _nodes[i] as Node3D
	if n == null:
		return
	if n.get_child_count() == 0 or not (n.get_child(0) is MeshInstance3D):
		return
	var o: Dictionary = _data["objects"][i]
	var mi := n.get_child(0) as MeshInstance3D
	var hid := bool(o.get("hid", false))
	var m := mi.material_override as StandardMaterial3D
	if m == null:
		if mi.material_override is ShaderMaterial:
			mi.visible = not hid
		return
	if hid and not m.has_meta("hid_unique"):
		m = m.duplicate() as StandardMaterial3D
		m.set_meta("hid_unique", true)
		mi.material_override = m
	var raw_c := IO.to_color(o.get("color"))
	var has_paint := IO.has_own_paint_data(o)
	var c := Color(1.0, 1.0, 1.0, 1.0) if str(o.get("type", "")) == "baked" else (Color(1.0, 1.0, 1.0, raw_c.a) if has_paint else raw_c)
	m.albedo_color = Color(c.r, c.g, c.b, c.a * (0.1 if hid else 1.0))
	var base_alpha := bool(m.get_meta("alpha", false)) or c.a < 0.999
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if (hid or base_alpha) else BaseMaterial3D.TRANSPARENCY_DISABLED

func _layers_rename_group(gid: String, s: String) -> void:
	s = s.strip_edges()
	var gs: Dictionary = _data["groups"]
	if s == "" or not gs.has(gid) or s == str(gs[gid]):
		return
	_push_undo(I18nScript.t("Rename group"))
	gs[gid] = s
	_mark_dirty()

func _layers_rename_obj(o: Dictionary, s: String) -> void:
	s = s.strip_edges()
	if s == str(o.get("name", "")):
		return
	_push_undo(I18nScript.t("Rename", &"ed_undo_rename"))
	if s == "":
		o.erase("name")
	else:
		o["name"] = s
	_mark_dirty()

func _layers_pick(path: Array, add: bool, idx: int = -1) -> void:
	var ids: Array = [idx] if idx >= 0 else _group_idx(path)
	var tg: Array = []
	for k in ids:
		var nd = _nodes[k]
		if nd == null:
			nd = _opt_thaw(k)
		if nd != null:
			tg.append(nd)
	var cur: Dictionary = {}
	for s in _selected:
		cur[s] = true
	var all_sel := add and not tg.is_empty()
	for tn in tg:
		if not cur.has(tn):
			all_sel = false
			break
	if all_sel:
		var drop: Dictionary = {}
		for tn2 in tg:
			drop[tn2] = true
			_mark_sel(tn2, false)
		var keep: Array = []
		for s2 in _selected:
			if not drop.has(s2):
				keep.append(s2)
		_selected.clear()
		_selected.append_array(keep)
		_refresh_layers()
		return
	if not add:
		_clear_sel()
		cur.clear()
	for tn3 in tg:
		if not cur.has(tn3):
			cur[tn3] = true
			_selected.append(tn3)
			_mark_sel(tn3, true)
	_refresh_layers()

func _layers_obj_row(i: int, depth: int) -> void:
	_layers_cnt += 1
	var o: Dictionary = _data["objects"][i]
	var t := str(o.get("type", "block"))
	var hb := HBoxContainer.new()
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(24.0 * depth, 0.0)
	hb.add_child(sp)
	var b := Button.new()
	b.custom_minimum_size = Vector2(96.0, 96.0)
	b.focus_mode = Control.FOCUS_NONE
	var od: Dictionary = o.duplicate(true)
	od["pos"] = [0.0, 0.0, 0.0]
	od["rot"] = [0.0, 0.0, 0.0]
	var lyr_key := ""
	if not IO.has_own_paint_data(o) and t != "baked" and t != "carved" and t != "inst":
		lyr_key = "lo:%s:%s:%s:%s:%s:%s" % [t, str(o.get("scale", "")), str(o.get("color", "")), str(o.get("glass", "")), str(o.get("tex", "")), str(o.get("emit", ""))]
	b.icon = _request_tpl_icon([od], 128, b, lyr_key, true)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 92)
	if _selected.has(_nodes[i]):
		var osb := _ed_btn_sb(UITokens.BG_PANEL_ALT, _sel_glow_col, 4.0, 4.0, 4.0)
		osb.border_width = 3.0
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, osb)
		b.set_meta("sb", osb)
		_layer_sel_btns.append(b)
	b.pressed.connect(func(): _layers_pick([], Input.is_key_pressed(KEY_CTRL), i))
	hb.add_child(b)
	var le := LineEdit.new()
	le.text = str(o.get("name", ""))
	le.placeholder_text = I18nScript.t(str(IO.TYPE_NAMES.get(t, "Object")))
	le.max_length = 32
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	le.text_submitted.connect(func(s: String): _layers_rename_obj(o, s))
	le.focus_exited.connect(func(): _layers_rename_obj(o, le.text))
	hb.add_child(le)
	_layers_row_btns(hb, [i], [], i)
	_layers_rowmap[i] = hb
	_layers_box.add_child(hb)

func _layers_group_row(gid: String, pre: Array, depth: int) -> void:
	_layers_cnt += 1
	var hb := HBoxContainer.new()
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(24.0 * depth, 0.0)
	hb.add_child(sp)
	var tg := Button.new()
	tg.text = "▸" if _layers_closed.has(_gkey(pre + [gid])) else "▾"
	tg.custom_minimum_size = Vector2(32.0, 40.0)
	tg.focus_mode = Control.FOCUS_NONE
	tg.pressed.connect(func():
		var gk := _gkey(pre + [gid])
		if _layers_closed.has(gk):
			_layers_closed.erase(gk)
		else:
			_layers_closed[gk] = true
		_refresh_layers()
	)
	hb.add_child(tg)
	var b := Button.new()
	b.custom_minimum_size = Vector2(96.0, 96.0)
	b.focus_mode = Control.FOCUS_NONE
	var gobjs: Array = []
	var gc := Vector3.ZERO
	var gm: Array = _opt2_ly_mem.get(_gkey(pre + [gid]), [])
	var gstep := maxi(1, int(gm.size() / 48.0))
	var gq := 0
	while gq < gm.size():
		var go: Dictionary = _data["objects"][gm[gq]]
		gobjs.append(go)
		gc += IO.vec3(go.get("pos"), Vector3.ZERO)
		gq += gstep
	if gobjs.size() > 0:
		gc /= float(gobjs.size())
	var grel: Array = []
	for go2 in gobjs:
		var gd: Dictionary = (go2 as Dictionary).duplicate(true)
		var gp: Vector3 = IO.vec3(gd.get("pos"), Vector3.ZERO) - gc
		gd["pos"] = [gp.x, gp.y, gp.z]
		grel.append(gd)
	b.icon = _request_tpl_icon(grel, 128, b, "", true)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 92)
	var path: Array = pre + [gid]
	_opt2_ly_rows.append([b, -1, _gkey(path)])
	if _opt2_ly_group_full(_gkey(path)):
		_layers_hl(b)
	b.pressed.connect(func(): _layers_pick(path, Input.is_key_pressed(KEY_CTRL)))
	hb.add_child(b)
	var le := LineEdit.new()
	le.text = str((_data["groups"] as Dictionary).get(gid, I18nScript.t("Group")))
	le.max_length = 32
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(func(s: String): _layers_rename_group(gid, s))
	le.focus_exited.connect(func(): _layers_rename_group(gid, le.text))
	hb.add_child(le)
	_layers_row_btns(hb, _group_idx(path), path, -1)
	_layers_box.add_child(hb)

func _layers_tree(pre: Array, depth: int) -> void:
	var ent: Dictionary = _opt2_ly_kids.get(_gkey(pre), {})
	if ent.is_empty():
		return
	var leaf: Array = ent["l"]
	for gid in (ent["g"] as Dictionary).keys():
		if _layers_cnt >= _layers_n:
			return
		var gk0 := _gkey(pre + [gid])
		if not _layers_seen.has(gk0):
			_layers_seen[gk0] = true
			_layers_closed[gk0] = true
		_layers_group_row(gid, pre, depth)
		if not _layers_closed.has(_gkey(pre + [gid])):
			_layers_tree(pre + [gid], depth + 1)
	for i in leaf:
		if _layers_cnt >= _layers_n:
			return
		_layers_obj_row(i, depth)

func _layers_toggle_all() -> void:
	var keys: Array = []
	for o in (_data["objects"] as Array):
		var g = (o as Dictionary).get("group", [])
		if g is Array:
			for k in range(1, g.size() + 1):
				var gk := _gkey(g.slice(0, k))
				if not keys.has(gk):
					keys.append(gk)
	var all_closed := not keys.is_empty()
	for gk in keys:
		if not _layers_closed.has(gk):
			all_closed = false
	_layers_closed.clear()
	for sk in keys:
		_layers_seen[sk] = true
	if not all_closed:
		for gk in keys:
			_layers_closed[gk] = true
	_refresh_layers()

func _gkey(path: Array) -> String:
	var s := ""
	for x in path:
		s += str(x) + "/"
	return s

var _opt2_ly_sig: Array = []
var _opt2_ly_vsig: Array = []
var _opt2_ly_kids: Dictionary = {}
var _opt2_ly_mem: Dictionary = {}
var _opt2_ly_cnt: Dictionary = {}
var _opt2_ly_rows: Array = []
var _opt2_ly_selset: Dictionary = {}

func _opt2_ly_sig_now() -> Array:
	var objs: Array = _data["objects"]
	var n := objs.size()
	var fp := 0
	var step := maxi(1, n >> 6)
	var k := 0
	while k < n:
		fp = fp * 31 + hash((objs[k] as Dictionary).get("group", []))
		k += step
	return [n, (_data["groups"] as Dictionary).size(), _undo.size(), _redo.size(), fp]

func _opt2_ly_build() -> void:
	_opt2_ly_kids.clear()
	_opt2_ly_mem.clear()
	var objs: Array = _data["objects"]
	for i in range(objs.size()):
		var g = (objs[i] as Dictionary).get("group", [])
		if not (g is Array):
			g = []
		var key := ""
		var d := 0
		while true:
			var ent: Dictionary = _opt2_ly_kids.get(key, {})
			if ent.is_empty():
				ent = {"g": {}, "l": []}
				_opt2_ly_kids[key] = ent
			if d >= g.size():
				(ent["l"] as Array).append(i)
				break
			var gid := str(g[d])
			(ent["g"] as Dictionary)[gid] = true
			key += gid + "/"
			var mem: Array = _opt2_ly_mem.get(key, [])
			mem.append(i)
			_opt2_ly_mem[key] = mem
			d += 1

func _opt2_ly_ensure() -> void:
	var sg := _opt2_ly_sig_now()
	if sg != _opt2_ly_sig:
		_opt2_ly_build()
		_opt2_ly_sig = sg

func _opt2_ly_counts() -> void:
	_opt2_ly_cnt.clear()
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var g = (_data["objects"][i] as Dictionary).get("group", [])
		if g is Array:
			var key := ""
			for x in g:
				key += str(x) + "/"
				_opt2_ly_cnt[key] = int(_opt2_ly_cnt.get(key, 0)) + 1

func _opt2_ly_group_full(gk: String) -> bool:
	var m: Array = _opt2_ly_mem.get(gk, [])
	return not m.is_empty() and int(_opt2_ly_cnt.get(gk, 0)) == m.size()

func _opt2_ly_style(b: Button, on: bool) -> void:
	var has := b.has_meta("sb")
	if on and not has:
		_layers_hl(b)
	elif not on and has:
		for st in ["normal", "hover", "pressed"]:
			b.remove_theme_stylebox_override(st)
		b.remove_meta("sb")
		_layer_sel_btns.erase(b)

func _opt2_ly_sel_update() -> void:
	_layers_sig = _sel_sig()
	for r in _opt2_ly_rows:
		var b = r[0]
		if b == null or not is_instance_valid(b):
			continue
		var on := false
		if int(r[1]) >= 0:
			on = int(r[1]) < _nodes.size() and _opt2_ly_selset.has(_nodes[int(r[1])])
		else:
			on = _opt2_ly_group_full(str(r[2]))
		_opt2_ly_style(b as Button, on)

func _refresh_layers() -> void:
	if _layers_box == null or _ui_mode != UI.LAYERS:
		return
	Opt2Prof.b("layers.refresh")
	_opt2_ly_selset.clear()
	for sn in _selected:
		_opt2_ly_selset[sn] = true
	var st := _opt2_ly_sig_now()
	var light: bool = _opt2_ly_vsig == [st, _layers_closed.size(), _layers_n] and _sel_sig() != _layers_sig and _layers_box.get_child_count() > 0
	_opt2_ly_counts()
	if light:
		_opt2_ly_sel_update()
		Opt2Prof.e("layers.refresh")
		return
	_opt2_ly_build()
	_opt2_ly_sig = st
	_opt2_ly_rows.clear()
	_layers_sig = _sel_sig()
	_layer_sel_btns.clear()
	_layers_rowmap.clear()
	for ch in _layers_box.get_children():
		ch.queue_free()
	_layers_cnt = 0
	_layers_tree([], 0)
	for ri in _layers_rowmap.keys():
		var rh = _layers_rowmap[ri]
		if is_instance_valid(rh) and (rh as Node).get_child_count() > 1:
			_opt2_ly_rows.append([(rh as Node).get_child(1), int(ri), ""])
	_opt2_ly_vsig = [st, _layers_closed.size(), _layers_n]
	Opt2Prof.e("layers.refresh")
	if _layers_cnt >= _layers_n:
		var more := Button.new()
		more.text = I18nScript.t("Show more")
		more.focus_mode = Control.FOCUS_NONE
		more.pressed.connect(func():
			_layers_n += 100
			_refresh_layers()
		)
		_layers_box.add_child(more)

func _layers_pos(pre: Array, target: int, cnt: Array) -> bool:
	var gids: Array = []
	var leaf: Array = []
	for i in range((_data["objects"] as Array).size()):
		var g = (_data["objects"][i] as Dictionary).get("group", [])
		if not (g is Array) or g.size() < pre.size() or g.slice(0, pre.size()) != pre:
			continue
		if g.size() == pre.size():
			leaf.append(i)
		elif not gids.has(str(g[pre.size()])):
			gids.append(str(g[pre.size()]))
	for gid in gids:
		cnt[0] += 1
		var gk := _gkey(pre + [gid])
		if _layers_seen.has(gk) and not _layers_closed.has(gk):
			if _layers_pos(pre + [gid], target, cnt):
				return true
	for i in leaf:
		cnt[0] += 1
		if i == target:
			return true
	return false

func _layers_find_sel() -> void:
	if _selected.is_empty():
		_say(I18nScript.t("No objects selected"))
		return
	var idx: int = _node_idx.get(_selected[0], -1)
	if idx < 0:
		return
	var g = (_data["objects"][idx] as Dictionary).get("group", [])
	if g is Array:
		for k in range(1, g.size() + 1):
			var gk := _gkey(g.slice(0, k))
			_layers_seen[gk] = true
			_layers_closed.erase(gk)
	var cnt: Array = [0]
	_layers_pos([], idx, cnt)
	_layers_n = maxi(100, cnt[0] + 10)
	_refresh_layers()
	await get_tree().process_frame
	await get_tree().process_frame
	var row = _layers_rowmap.get(idx)
	if row != null and is_instance_valid(row) and _layers_sc != null:
		_layers_sc.ensure_control_visible(row)
