extends "res://scripts/maps/editor/editor_base.gd"

func _fast_dup_obj(xd: Dictionary) -> Dictionary:
	var has_v := xd.has("v")
	var has_p := xd.has("parts")
	var has_uv := xd.has("paint_uv")
	if not has_v and not has_p and not has_uv:
		return xd.duplicate(true)
	var vv = xd.get("v")
	var pp = xd.get("parts")
	var puv = xd.get("paint_uv")
	var tmp: Dictionary = xd.duplicate(false)
	tmp.erase("v")
	tmp.erase("parts")
	tmp.erase("paint_uv")
	var cp: Dictionary = tmp.duplicate(true)
	if has_v:
		cp["v"] = vv
	if has_p:
		if pp is Array:
			var nparts: Array = []
			for p_elem in pp:
				if p_elem is Dictionary:
					nparts.append(_fast_dup_obj(p_elem as Dictionary))
				else:
					nparts.append(p_elem)
			cp["parts"] = nparts
		else:
			cp["parts"] = pp
	if has_uv:
		cp["paint_uv"] = puv
	return cp

func _objs_work_weight(objs: Array) -> int:
	var w := 0
	for x in objs:
		if not (x is Dictionary):
			continue
		var d: Dictionary = x
		w += 1
		var pr = d.get("parts")
		if pr is Array:
			w += (pr as Array).size()
		var vv = d.get("v")
		if vv is Array or vv is PackedFloat32Array or vv is PackedVector3Array:
			w += int(vv.size() / 90)
	return w

func _prog_show(title_text: String, status_text: String, pct: float = 10.0) -> void:
	await LoadingOverlayScript.show_and_present(title_text, status_text, pct)

func _prog_update(pct: float, status_text: String = "") -> void:
	LoadingOverlayScript.update_progress(pct, status_text)

func _prog_update_and_present(pct: float, status_text: String = "") -> void:
	await LoadingOverlayScript.update_and_present(pct, status_text)

func _prog_hide() -> void:
	LoadingOverlayScript.hide_loading()

func _unbake_sel(sync: bool = false) -> void:
	var idxs: Array = []
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i >= 0:
			idxs.append(i)
	_unbake_idx(idxs, sync)
func _bake_sel() -> void:
	var idxs: Array = []
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i >= 0:
			var oty_b := str((_data["objects"][i] as Dictionary).get("type", ""))
			if IO.is_freeze_spawn_type(oty_b) or oty_b == "duel_spawn_1" or oty_b == "duel_spawn_2" or oty_b == "duel_zone_box":
				continue
			idxs.append(i)
	_bake_idx(idxs, I18nScript.t("Baked object"), [])
	_update_bake_suggestion()

func _unbake_idx(idxs: Array, sync: bool = false) -> void:
	var gone: Array = []
	var made: Array = []
	for k in idxs:
		var o: Dictionary = _data["objects"][k]
		var srcs: Array = _opt2_src_parts(o)
		if srcs.is_empty():
			continue
		gone.append(k)
		var rb := Basis.from_euler(IO.vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0))
		var sc := IO.vec3(o.get("scale"), Vector3.ONE)
		var bp := IO.vec3(o.get("pos"), Vector3.ZERO)
		for src in srcs:
			var p: Dictionary = _fast_dup_obj(src as Dictionary)
			var pp := bp + rb * (sc * IO.vec3(p.get("pos"), Vector3.ZERO))
			var rr := (rb * Basis.from_euler(IO.vec3(p.get("rot"), Vector3.ZERO) * (PI / 180.0))).get_euler() * (180.0 / PI)
			var ps := IO.clamp_obj_scale(str(p.get("type", "block")), IO.vec3(p.get("scale"), Vector3.ONE) * sc)
			p["pos"] = [pp.x, pp.y, pp.z]
			p["rot"] = [rr.x, rr.y, rr.z]
			p["scale"] = [ps.x, ps.y, ps.z]
			if not (p.get("group") is Array) and o.get("group") is Array:
				p["group"] = (o["group"] as Array).duplicate()
			made.append(p)
	if gone.is_empty():
		_say(I18nScript.t("No baked objects"))
		return
	var cur: Dictionary = IO.opt2_cost(_data["objects"], _data.get("parts", {}))
	if not IO.opt2_can_add(cur, made.size(), 0):
		_say(I18nScript.t("Map is full: cannot unbake"))
		return
	var total_m := made.size()
	var show_p := not sync and (total_m >= 50 or _objs_work_weight(made) >= 150)
	if show_p:
		await _prog_show(I18nScript.t("Unbaking structure"), I18nScript.t("Unbaking objects (0 / %d)...") % total_m, 10.0)
	_opt2_undo_group_begin(I18nScript.t("Unbake"))
	_clear_sel()
	_remove_many(gone)
	var t_u0 := Time.get_ticks_msec()
	for idx_u in range(total_m):
		var p2: Dictionary = made[idx_u]
		(_data["objects"] as Array).append(p2)
		var nd := _spawn_node(p2)
		if nd != null:
			_selected.append(nd)
			_mark_sel(nd, true)
		if show_p and (Time.get_ticks_msec() - t_u0 >= 8 or idx_u == total_m - 1):
			_prog_update(float(idx_u + 1) * 100.0 / float(total_m), I18nScript.t("Unbaking objects (%d / %d)...") % [idx_u + 1, total_m])
			await get_tree().process_frame
			t_u0 = Time.get_ticks_msec()
	_opt2_undo_group_end()
	if show_p:
		_prog_hide()
	_mark_dirty()
	_refresh_layers()
	_say(I18nScript.t("Unbaked objects: %d") % made.size())

func _opt2_is_inst(o: Dictionary) -> bool:
	return str(o.get("type", "")) == "inst" or str(o.get("t", "")) == "inst"

func _opt2_parts_ensure() -> void:
	if not (_data.get("parts") is Dictionary):
		_data["parts"] = {}
	PartLib.set_parts(_data["parts"])

func _opt2_src_parts(o: Dictionary) -> Array:
	if str(o.get("type", "")) == "baked":
		return o.get("parts", []) as Array
	if _opt2_is_inst(o):
		_opt2_parts_ensure()
		Opt2Prof.b("part.expand")
		var ex: Array = PartLib.expand(str(o.get("part", "")))
		Opt2Prof.e("part.expand")
		return ex
	return []

func _expand_objects(objs: Array, max_depth: int = 4) -> Array:
	var current: Array = objs
	for _pass in range(max_depth):
		var has_nested := false
		var out: Array = []
		for src in current:
			var o: Dictionary = src
			var ty := str(o.get("type", ""))
			if ty != "baked" and not _opt2_is_inst(o):
				out.append(o)
				continue
			has_nested = true
			var rb := Basis.from_euler(IO.vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0))
			var sc := IO.vec3(o.get("scale"), Vector3.ONE)
			var bp := IO.vec3(o.get("pos"), Vector3.ZERO)
			for ps in _opt2_src_parts(o):
				var p: Dictionary = _fast_dup_obj(ps as Dictionary)
				var pp := bp + rb * (sc * IO.vec3(p.get("pos"), Vector3.ZERO))
				var rr := (rb * Basis.from_euler(IO.vec3(p.get("rot"), Vector3.ZERO) * (PI / 180.0))).get_euler() * (180.0 / PI)
				var pz := IO.clamp_obj_scale(str(p.get("type", "block")), IO.vec3(p.get("scale"), Vector3.ONE) * sc)
				p["pos"] = [pp.x, pp.y, pp.z]
				p["rot"] = [rr.x, rr.y, rr.z]
				p["scale"] = [pz.x, pz.y, pz.z]
				if not (p.get("group") is Array) and o.get("group") is Array:
					p["group"] = (o["group"] as Array).duplicate()
				out.append(p)
		current = out
		if not has_nested:
			break
	return current

func _opt2_make_unique(i: int) -> void:
	if i < 0 or i >= (_data["objects"] as Array).size():
		return
	var o: Dictionary = _data["objects"][i]
	if not _opt2_is_inst(o):
		_say(I18nScript.t("This is not a part instance"))
		return
	_opt2_parts_ensure()
	var srcp: Dictionary = PartLib.get_part(str(o.get("part", "")))
	if srcp.is_empty():
		_say(I18nScript.t("Part not found"))
		return
	var np: Dictionary = srcp.duplicate(true)
	np["id"] = PartLib.new_id()
	np["name"] = str(srcp.get("name", I18nScript.t("Part"))) + I18nScript.t(" (copy)")
	np.erase("tpl")
	(_data["parts"] as Dictionary)[str(np["id"])] = np
	_opt2_undo_begin([i])
	o["part"] = str(np["id"])
	_opt2_undo_commit(I18nScript.t("Make unique"))
	_mark_dirty()
	_say(I18nScript.t("Part made unique"))

func _opt2_make_unique_sel() -> void:
	var idxs: Array = []
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i >= 0 and _opt2_is_inst(_data["objects"][i]):
			idxs.append(i)
	if idxs.is_empty():
		_say(I18nScript.t("Select a part instance"))
		return
	_opt2_undo_group_begin(I18nScript.t("Make unique"))
	for k in idxs:
		_opt2_make_unique(k)
	_opt2_undo_group_end()

func _opt2_convert_sel() -> void:
	var idxs: Array = []
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i >= 0 and str((_data["objects"][i] as Dictionary).get("type", "")) == "baked":
			idxs.append(i)
	_opt2_convert_legacy_baked(idxs)

func _opt2_convert_legacy_baked(idxs: Array) -> void:
	_opt2_parts_ensure()
	var gone: Array = []
	var made: Array = []
	var newp := {}
	var seen := {}
	for k in idxs:
		var o: Dictionary = _data["objects"][k]
		if str(o.get("type", "")) != "baked":
			continue
		var part: Dictionary = PartLib.from_baked(o, str(_data.get("creator", "")))
		if part.is_empty():
			continue
		# ПРОВЕРИТЬ: если content_hash включает id, дедупликация просто не сработает (безвредно).
		var h: String = PartLib.content_hash(part)
		if seen.has(h):
			part = seen[h]
		else:
			seen[h] = part
			newp[str(part["id"])] = part
		var io: Dictionary = PartLib.make_inst(str(part["id"]), o)
		io.erase("parts")
		if o.get("group") is Array:
			io["group"] = (o["group"] as Array).duplicate()
		if str(o.get("name", "")) != "":
			io["name"] = str(o["name"])
		gone.append(k)
		made.append(io)
	if gone.is_empty():
		_say(I18nScript.t("No baked objects to convert"))
		return
	var verr: String = PartLib.validate(newp)
	if verr != "":
		_say(I18nScript.t("Conversion canceled: ") + verr)
		return
	_opt2_undo_group_begin(I18nScript.t("Convert baked objects"))
	for pid in newp:
		(_data["parts"] as Dictionary)[pid] = newp[pid]
	_clear_sel()
	_remove_many(gone)
	for io2 in made:
		(_data["objects"] as Array).append(io2)
		var nd := _spawn_node(io2)
		if nd != null:
			_selected.append(nd)
			_mark_sel(nd, true)
	_opt2_undo_group_end()
	_mark_dirty()
	_refresh_layers()
	_say(I18nScript.t("Converted to parts: %d") % made.size())

func _bake_idx(idxs: Array, bake_name: String, grp: Array) -> void:
	var take: Array = []
	var c := Vector3.ZERO
	for k in idxs:
		var o: Dictionary = _data["objects"][k]
		var t := str(o.get("type", ""))
		if t == "light" or t == "drone" or t == "text" or t == "spawn":
			continue
		take.append(k)
		c += IO.vec3(o.get("pos"), Vector3.ZERO)
	if take.size() < 2:
		_say(I18nScript.t("Select at least 2 objects"))
		return
	c /= float(take.size())
	var raw_objs: Array = []
	for k in take:
		var p: Dictionary = _fast_dup_obj(_data["objects"][k] as Dictionary)
		p.erase("hid")
		p.erase("group")
		var rp := IO.vec3(p.get("pos"), Vector3.ZERO) - c
		p["pos"] = [rp.x, rp.y, rp.z]
		raw_objs.append(p)
	var objs: Array = _expand_objects(raw_objs)
	var show_bp := take.size() >= 50 or _objs_work_weight(objs) >= 150
	if show_bp:
		await _prog_show(I18nScript.t("Baking objects"), I18nScript.t("Packing parts (%d pcs)...") % objs.size(), 25.0)
	# ПРОВЕРИТЬ: объекты уже относительные (pos - c), поэтому origin = ZERO. Если make_part всё равно сдвигает на origin — при ZERO сдвига нет.
	var part: Dictionary = PartLib.make_part(bake_name, str(_data.get("creator", "")), objs, Vector3.ZERO)
	var perr: String = I18nScript.t("part is empty")
	if not part.is_empty():
		perr = PartLib.validate({str(part.get("id", "")): part})
	if perr != "":
		if show_bp:
			_prog_hide()
		_say(I18nScript.t("Part not created: ") + perr)
		return
	var p_cost: Dictionary = part.get("cost", {})
	var p_tris: int = int(p_cost.get("tris", 0))
	if p_tris > 5000000:
		if show_bp:
			_prog_hide()
		_say(I18nScript.t("Bake canceled: object would exceed polygon limit (limit 5M, current %d)") % p_tris, 4.0)
		return
	if show_bp:
		await _prog_update_and_present(65.0, I18nScript.t("Building merged object..."))
	_opt2_parts_ensure()
	_opt2_undo_group_begin(I18nScript.t("Bake"))
	(_data["parts"] as Dictionary)[str(part["id"])] = part
	_clear_sel()
	_remove_many(take)
	var isrc := {"pos": [c.x, c.y, c.z], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 0.0 + 1.0], "color": [0.72, 0.72, 0.74, 1.0], "name": bake_name}
	var bo: Dictionary = PartLib.make_inst(str(part["id"]), isrc)
	if grp.size() > 0:
		bo["group"] = grp.duplicate()
	(_data["objects"] as Array).append(bo)
	Opt2Prof.b("inst.build")
	var nd := _spawn_node(bo)
	Opt2Prof.e("inst.build")
	if nd != null:
		_selected.append(nd)
		_mark_sel(nd, true)
	_opt2_undo_group_end()
	if show_bp:
		_prog_hide()
	_mark_dirty()
	_refresh_layers()
	if objs.size() > take.size():
		_say(I18nScript.t("Baked objects: %d (%d parts)") % [take.size(), objs.size()])
	else:
		_say(I18nScript.t("Baked objects: %d") % objs.size())

func _remove_many(idxs: Array) -> void:
	var gone := {}
	for k in idxs:
		gone[int(k)] = true
	if not _selected.is_empty():
		_selected = _selected.filter(func(sn):
			var idx: int = _node_idx.get(sn, -1)
			return not gone.has(idx)
		)
	if not _opt2_ju.is_empty() and not _opt2_ju.has("snap"):
		var gk: Array = gone.keys()
		gk.sort()
		_opt2_ju_rec_del(gk)
	_del_hover = null
	var no: Array = []
	var nn: Array = []
	for i in range(_nodes.size()):
		var n = _nodes[i]
		if gone.has(i):
			if n != null:
				_node_idx.erase(n)
				(n as Node).queue_free()
			_opt_frozen_drop(i)
		else:
			no.append(_data["objects"][i])
			nn.append(n)
	_nodes = nn
	_data["objects"] = no
	for j in range(nn.size()):
		if nn[j] != null:
			_node_idx[nn[j]] = j
	_opt_remap_frozen(gone)
	var used_g := {}
	for uo in no:
		for ug in (uo as Dictionary).get("group", []):
			used_g[str(ug)] = true
	if _data.has("groups") and _data["groups"] is Dictionary:
		for uk in (_data["groups"] as Dictionary).keys():
			if not used_g.has(uk):
				(_data["groups"] as Dictionary).erase(uk)
	_mark_dirty()
	IO.opt2_refresh(_data)
	_refresh_layers()

func _clean_sel_valid() -> void:
	if _selected.is_empty():
		return
	var valid: Array = []
	for n in _selected:
		if is_instance_valid(n) and (n is Node3D) and (n as Node3D).is_inside_tree():
			valid.append(n)
	if valid.size() != _selected.size():
		_selected = valid

func _sel_box_f() -> AABB:
	_clean_sel_valid()
	if _drag_axis == 4 and _opt_xf_live:
		return _opt_xf_live_box
	var sg := _opt_sel_sig()
	if sg.size() > 0 and sg == _opt_sbf_sig:
		if _drag_axis != 4:
			_xf_fb = _opt_sbf_fb
		return _opt_sbf_box
	if _drag_axis != 4:
		_xf_fb = _xf_frame()
	var fi := Transform3D(_xf_fb.transposed(), Vector3.ZERO)
	var box := AABB()
	var first := true
	for n in _selected:
		if not is_instance_valid(n) or not (n is Node3D) or not (n as Node3D).is_inside_tree():
			continue
		if _is_bounds_node(n):
			var b_sz := _get_bounds_size()
			var b_bb: AABB = (fi * (n as Node3D).global_transform) * AABB(-b_sz * 0.5, b_sz)
			box = b_bb if first else box.merge(b_bb)
			first = false
			continue
		if n.get_child_count() == 0 or not (n.get_child(0) is MeshInstance3D):
			continue
		var bb: AABB = (fi * (n as Node3D).global_transform) * ((n.get_child(0) as MeshInstance3D).mesh.get_aabb())
		box = bb if first else box.merge(bb)
		first = false
	_opt_sbf_sig = sg
	_opt_sbf_box = box
	_opt_sbf_fb = _xf_fb
	return box

func _xf_frame() -> Basis:
	_clean_sel_valid()
	var fb := Basis.IDENTITY
	var first := true
	for n in _selected:
		if not is_instance_valid(n) or not (n is Node3D) or not (n as Node3D).is_inside_tree():
			continue
		var nb := (n as Node3D).global_transform.basis.orthonormalized()
		if first:
			fb = nb
			first = false
		elif not nb.is_equal_approx(fb):
			return Basis.IDENTITY
	return fb

func _rot_sel_apply() -> void:
	var rs := 90.0 if _rot_axis else 5.0
	var ay := snappedf(_rot_acc.x, rs) if (_snap or _rot_axis) else _rot_acc.x
	var ax := snappedf(_rot_acc.y, rs) if (_snap or _rot_axis) else _rot_acc.y
	var q := Basis(Vector3.UP, deg_to_rad(ay)) * Basis(Vector3.RIGHT, deg_to_rad(ax))
	var np: Array = []
	for e in _rot_orig:
		var p: Vector3 = _rot_center + q * ((e["pos"] as Vector3) - _rot_center)
		if not _node_ok(e["n"], p, q * (e["basis"] as Basis)) and _node_ok(e["n"], e["pos"], e["basis"]):
			return
		np.append(p)
	if not _rot_pushed:
		_rot_pushed = true
		if not _sel_cutters_only():
			_push_undo(I18nScript.t("Rotate", &"ed_rot_mode"))
	for j in range(_rot_orig.size()):
		var e: Dictionary = _rot_orig[j]
		var n3: Node3D = e["n"]
		if _is_bounds_node(n3):
			if _is_duel_shrink_active():
				_say(I18nScript.t("The shrinking sphere is perfectly round — rotation is not needed"), 2.0)
				continue
			var b := _ensure_bounds_dict()
			var sh := str(b.get("shape", IO.BOUNDS_SHAPE_BOX))
			if sh == IO.BOUNDS_SHAPE_CYLINDER:
				if absf(ax) > 2.0:
					_say(I18nScript.t("Cylinder rotates only around the vertical Y axis (tilt disabled)"), 2.0)
				var qy := Basis(Vector3.UP, deg_to_rad(ay))
				var new_yaw: float = (qy * (e["basis"] as Basis)).get_euler().y
				var p_cyl: Vector3 = _rot_center + qy * ((e["pos"] as Vector3) - _rot_center)
				n3.position = p_cyl
				n3.rotation = Vector3(0.0, new_yaw, 0.0)
				b["pos"] = [p_cyl.x, p_cyl.y, p_cyl.z]
				b["rot"] = [0.0, rad_to_deg(new_yaw), 0.0]
			else:
				n3.position = np[j]
				n3.basis = (q * (e["basis"] as Basis)).orthonormalized()
				var rb := n3.rotation_degrees
				b["pos"] = [np[j].x, np[j].y, np[j].z]
				b["rot"] = [rb.x, rb.y, rb.z]
			_apply_bounds_data_live(true)
			continue
		var i: int = _node_idx.get(n3, -1)
		if i < 0:
			continue
		var o: Dictionary = _data["objects"][i]
		var od_type := str(o.get("type", ""))
		if od_type == "duel_spawn_1" or od_type == "duel_spawn_2" or od_type == "freeze_spawn_blue" or od_type == "freeze_spawn_orange":
			var qy_ds := Basis(Vector3.UP, deg_to_rad(ay))
			var new_yaw_ds: float = (qy_ds * (e["basis"] as Basis)).get_euler().y
			var p_ds: Vector3 = _rot_center + qy_ds * ((e["pos"] as Vector3) - _rot_center)
			n3.position = p_ds
			n3.rotation = Vector3(0.0, new_yaw_ds, 0.0)
			o["pos"] = [p_ds.x, p_ds.y, p_ds.z]
			o["rot"] = [0.0, rad_to_deg(new_yaw_ds), 0.0]
		else:
			n3.position = np[j]
			n3.basis = q * (e["basis"] as Basis)
			var r := n3.rotation_degrees
			o["pos"] = [n3.position.x, n3.position.y, n3.position.z]
			o["rot"] = [r.x, r.y, r.z]
	_mark_dirty()

func _del_mark(n, on: bool) -> void:
	if n == null or not is_instance_valid(n) or _selected.has(n):
		return
	if n.get_child_count() == 0 or not (n.get_child(0) is MeshInstance3D):
		return
	var m := (n.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
	if m == null:
		return
	if not on:
		_glow_restore(n, m)
		return
	m.emission_enabled = true
	m.emission = Color(1.0, 0.1, 0.1)
	m.emission_energy_multiplier = 0.6

func _del_hover_update() -> void:
	_opt2_pk_tick()
	_cut_overlap_tick()
	if _del_hover != null and not is_instance_valid(_del_hover):
		_del_hover = null
	var want: Node = null
	if _tool == TOOL.DELETE and _hole_mode:
		_hole_preview_update()
	else:
		_hole_hide_preview()
		if _tool == TOOL.DELETE and not _cut_mode and _ui_mode == UI.NONE and not _rmb:
			var hi := _opt2_ray_resolve()
			if hi >= 0 and hi < _nodes.size() and _nodes[hi] != null:
				want = _nodes[hi]
	if want == _del_hover:
		return
	_del_mark(_del_hover, false)
	_del_hover = want
	_del_mark(want, true)

func _del_pick(group: bool) -> void:
	var hi := _opt2_ray_resolve()
	if hi < 0:
		return
	var n = _opt2_node_of(hi)
	if n == null:
		return
	var mem: Array = _sel_members(n, group)
	if mem.is_empty():
		return
	if not _del_pushed:
		_del_pushed = true
		_push_undo(I18nScript.t("Delete (eraser)"))
	for m in mem:
		var i: int = _node_idx.get(m, -1)
		if i >= 0:
			_remove_at(i)
	_del_hover = null

func _opt_box_dirty() -> void:
	_opt_sbf_sig = []
	_opt_sb_sig = []

func _opt_mesh_id(n: Node) -> int:
	if n.get_child_count() > 0 and n.get_child(0) is MeshInstance3D:
		var m := (n.get_child(0) as MeshInstance3D).mesh
		if m != null:
			return m.get_instance_id()
	return 0

func _opt_sel_sig() -> Array:
	_clean_sel_valid()
	var cnt := _selected.size()
	if cnt == 0:
		return []
	var a: Variant = _selected[0]
	var z: Variant = _selected[cnt - 1]
	if not is_instance_valid(a) or not is_instance_valid(z):
		return []
	if not (a is Node3D) or not (z is Node3D):
		return []
	if not (a as Node3D).is_inside_tree() or not (z as Node3D).is_inside_tree():
		return []
	var sig := [cnt, (a as Node3D).get_instance_id(), (z as Node3D).get_instance_id(), (a as Node3D).global_transform, (z as Node3D).global_transform, _opt_mesh_id(a as Node), _opt_mesh_id(z as Node)]
	if _is_bounds_node(a) or _is_bounds_node(z):
		sig.append(_get_bounds_size())
	return sig

func _opt_grp_ok(lo: Vector3, hi: Vector3, fb: Basis) -> bool:
	var mn := lo.min(hi)
	var mx := lo.max(hi)
	for ci in range(8):
		var w: Vector3 = fb * Vector3(mx.x if (ci & 1) != 0 else mn.x, mx.y if (ci & 2) != 0 else mn.y, mx.z if (ci & 4) != 0 else mn.z)
		if w.x < IO.active_arena_min.x or w.x > IO.active_arena_max.x or w.y < IO.active_arena_min.y or w.y > IO.active_arena_max.y or w.z < IO.active_arena_min.z or w.z > IO.active_arena_max.z:
			return false
	return IO.can_place_box(fb * ((mn + mx) * 0.5), fb, (mx - mn) * 0.5, Vector3.ZERO)

func _opt_mesh_aabb(ty: String, k: Vector3) -> AABB:
	var key := "%s|%.4f|%.4f|%.4f" % [ty, k.x, k.y, k.z]
	if _opt_aabb_cache.has(key):
		return _opt_aabb_cache[key]
	if _opt_aabb_cache.size() > OPT_CACHE_MAX:
		_opt_aabb_cache.clear()
	var bb0: AABB = IO.make_mesh(ty, k).get_aabb()
	_opt_aabb_cache[key] = bb0
	return bb0

func _obj_ok(o: Dictionary, p: Vector3) -> bool:
	var ty := str(o.get("type", "block"))
	var b := Basis.from_euler(IO.vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0))
	var k := IO.vec3(o.get("scale"), Vector3.ONE)
	if ty == "baked":
		var bb := _tpl_bounds(o.get("parts", []))
		return IO.can_place_box(p, b, bb.size * 0.5 * k, bb.get_center() * k)
	var mb: AABB
	if ty == "text":
		mb = IO.make_text_mesh(o).get_aabb()
	else:
		mb = _opt_mesh_aabb(ty, k)
	return IO.can_place_box(p, b, mb.size * 0.5, mb.get_center())

func _node_ok(n: Node3D, p: Vector3, b: Basis) -> bool:
	if not is_instance_valid(n):
		return false
	if n.has_meta("match_entity"):
		var me: String = str(n.get_meta("match_entity"))
		if me == "map_bounds":
			return absf(p.x) <= 100000.0 and absf(p.y) <= 100000.0 and absf(p.z) <= 100000.0
		var cur_size = Vector3(60.0, 25.0, 100.0)
		var cur_a := _get_arena()
		if is_instance_valid(cur_a) and "arena_size" in cur_a:
			cur_size = cur_a.arena_size
		if me.begins_with("goal_"):
			var yaw = b.get_euler().y
			var clamped = _clamp_goal_pos(p, rad_to_deg(yaw), cur_size)
			return p.distance_squared_to(clamped) < 0.001
		else:
			var hx = cur_size.x * 0.5 - 0.5
			var hz = cur_size.z * 0.5 - 0.5
			var hy = cur_size.y - 0.5
			return p.x >= -hx and p.x <= hx and p.z >= -hz and p.z <= hz and p.y >= 0.5 and p.y <= hy
	var half := Vector3.ZERO
	var off := Vector3.ZERO
	if n.get_child_count() > 0 and n.get_child(0) is MeshInstance3D:
		var bb := (n.get_child(0) as MeshInstance3D).mesh.get_aabb()
		half = bb.size * 0.5
		off = bb.get_center()
	return IO.can_place_box(p, b, half, off)

func _sel_basis() -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(_sel_rot.x), deg_to_rad(_sel_rot.y), deg_to_rad(_sel_rot.z)))

func _sel_box() -> AABB:
	_clean_sel_valid()
	var sg := _opt_sel_sig()
	if sg.size() > 0 and sg == _opt_sb_sig:
		return _opt_sb_box
	var box := AABB()
	var first := true
	for n in _selected:
		if not is_instance_valid(n) or not (n is Node3D) or not (n as Node3D).is_inside_tree():
			continue
		if _is_bounds_node(n):
			var b_sz := _get_bounds_size()
			var b_bb: AABB = (n as Node3D).global_transform * AABB(-b_sz * 0.5, b_sz)
			box = b_bb if first else box.merge(b_bb)
			first = false
			continue
		if n.get_child_count() == 0 or not (n.get_child(0) is MeshInstance3D):
			continue
		var bb: AABB = (n as Node3D).global_transform * ((n.get_child(0) as MeshInstance3D).mesh.get_aabb())
		box = bb if first else box.merge(bb)
		first = false
	_opt_sb_sig = sg
	_opt_sb_box = box
	return box

func _paint_step() -> void:
	var r := _ray()
	if r.is_empty():
		return
	var n = r["collider"]
	if n == _paint_last or _node_idx.get(n, -1) < 0:
		return
	_paint_last = n
	if not _paint_pushed:
		_paint_pushed = true
		_push_undo(I18nScript.t("Paint"))
		_push_recent(_sel_color)
	if _selected.has(n):
		for s in _selected:
			_paint_node(s)
	else:
		_paint_node(n)
	_mark_dirty()

func _paste_objects(objs: Array, label: String, wrap: String = "", gnames: Dictionary = {}, at: Vector3 = Vector3(INF, INF, INF)) -> void:
	if objs.is_empty():
		_say(I18nScript.t("Clipboard is empty"))
		return
	var hv := 0
	for x_h in objs:
		var t_h := str((x_h as Dictionary).get("type", ""))
		if t_h == "carved" or t_h == "text" or t_h == "baked":
			hv += 1
	var cur_c: Dictionary = IO.opt2_cost(_data["objects"] as Array, _data.get("parts", {}) as Dictionary)
	if not IO.opt2_can_add(cur_c, objs.size() - hv, hv):
		_say(I18nScript.t("Map budget exhausted: paste will not fit"))
		return
	_opt2_undo_group_begin(label)
	_opt2_paste_core(objs, label, wrap, gnames, at)
	_opt2_undo_group_end()

func _has_object_of_type(obj_type: String) -> bool:
	for item in (_data.get("objects", []) as Array):
		if item is Dictionary and str((item as Dictionary).get("type", "")) == obj_type:
			return true
	return false

static func filter_unique_duel_spawns(objs: Array, existing_objs: Array) -> Dictionary:
	var seen_spawns: Dictionary = {}
	for ex in existing_objs:
		if ex is Dictionary:
			var ex_t := str((ex as Dictionary).get("type", ""))
			if ex_t == "duel_spawn_1" or ex_t == "duel_spawn_2" or ex_t == "freeze_spawn_blue" or ex_t == "freeze_spawn_orange":
				seen_spawns[ex_t] = true
	var filtered: Array = []
	var skipped: int = 0
	for src in objs:
		if src is Dictionary:
			var st := str((src as Dictionary).get("type", ""))
			if st == "duel_spawn_1" or st == "duel_spawn_2" or st == "freeze_spawn_blue" or st == "freeze_spawn_orange":
				if seen_spawns.has(st):
					skipped += 1
					continue
				seen_spawns[st] = true
		filtered.append(src)
	return {"objs": filtered, "skipped": skipped}

func _opt2_paste_core(objs: Array, label: String, wrap: String = "", gnames: Dictionary = {}, at: Vector3 = Vector3(INF, INF, INF)) -> void:
	if objs.is_empty():
		_say(I18nScript.t("Clipboard is empty"))
		return
	var filt: Dictionary = filter_unique_duel_spawns(objs, _data.get("objects", []) as Array)
	var paste_objs: Array = filt.get("objs", [])
	var skipped_spawns: int = int(filt.get("skipped", 0))
	if skipped_spawns > 0:
		_say(I18nScript.t("Extra duel spawn skipped (only 1 per player allowed)"), 3.5)
	if paste_objs.is_empty():
		return
	if not IO.opt2_no_limit and (_data["objects"] as Array).size() + paste_objs.size() > IO.MAX_OBJECTS:
		_say(I18nScript.t("Too many objects on the map"))
		return
	var nl_p := 0
	for x_p in paste_objs:
		if str((x_p as Dictionary).get("type", "")) == "light" or (x_p as Dictionary).has("lt"):
			nl_p += 1
	if not IO.opt2_no_limit and nl_p > 0 and _count_lights() + nl_p > IO.MAX_LIGHTS:
		_say(I18nScript.t("Light source limit: %d") % IO.MAX_LIGHTS)
		return
	var cpos: Vector2 = get_viewport().get_visible_rect().size * 0.5
	var cfrom: Vector3 = _cam.project_ray_origin(cpos)
	var cdir: Vector3 = _cam.project_ray_normal(cpos)
	var r: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cfrom, cfrom + cdir * REACH))
	var base: Vector3 = cfrom + cdir * 6.0
	if not r.is_empty() and cfrom.distance_to(r["position"] as Vector3) < 6.0:
		base = (r["position"] as Vector3) + (r["normal"] as Vector3)
	if _snap:
		base = base.snapped(Vector3(SNAP, SNAP, SNAP))
	if at.x != INF:
		base = at
	var rel_mn := Vector3.ZERO
	var rel_mx := Vector3.ZERO
	for src_b in paste_objs:
		var rp: Vector3 = IO.vec3((src_b as Dictionary).get("pos"), Vector3.ZERO)
		rel_mn = rel_mn.min(rp)
		rel_mx = rel_mx.max(rp)
	var lo: Vector3 = IO.active_arena_min - rel_mn
	var hi: Vector3 = IO.active_arena_max - rel_mx
	base = base.clamp(lo, Vector3(maxf(lo.x, hi.x), maxf(lo.y, hi.y), maxf(lo.z, hi.z)))
	var made: Array = []
	for src in paste_objs:
		var o: Dictionary = _fast_dup_obj(src as Dictionary)
		var p := base + IO.vec3(o.get("pos"), Vector3.ZERO)
		if at.x == INF and not _obj_ok(o, p):
			_say(I18nScript.t("Cannot paste here: goal/ball zone or arena boundary"))
			return
		o["pos"] = [p.x, p.y, p.z]
		made.append(o)
	_push_undo(label)
	_clear_sel()
	var pat_info: Dictionary = _prepare_pasted_pattern_links(made)
	var gmap := {}
	for o in made:
		var og = o.get("group", [])
		if og is Array and og.size() > 0:
			var ng: Array = []
			for gid in og:
				var gk := str(gid)
				if not gmap.has(gk):
					var nid := _new_gid()
					(_data["groups"] as Dictionary)[nid] = str(gnames.get(gk, _clip_g.get(gk, (_data["groups"] as Dictionary).get(gk, I18nScript.t("Group")))))
					gmap[gk] = nid
				ng.append(gmap[gk])
			o["group"] = ng
	if wrap != "":
		var wid := _new_gid()
		(_data["groups"] as Dictionary)[wid] = wrap
		for o in made:
			var wg: Array = (o.get("group", []) as Array).duplicate()
			wg.insert(0, wid)
			o["group"] = wg
	var total_made := made.size()
	var show_prog := total_made >= 50 or _objs_work_weight(made) >= 150
	if show_prog:
		await _prog_show(I18nScript.t("Placing structure on map"), I18nScript.t("Preparing objects (0 / %d)...") % total_made, 15.0)

	var t_spawn_start := Time.get_ticks_msec()
	for idx_m in range(total_made):
		var o: Dictionary = made[idx_m]
		if show_prog and total_made <= 5:
			await _prog_update_and_present(25.0 + float(idx_m) * 65.0 / float(maxi(total_made, 1)), I18nScript.t("Building and placing (%d / %d)...") % [idx_m + 1, total_made])
		(_data["objects"] as Array).append(o)
		var nd := _spawn_node(o)
		if at.x == INF:
			_selected.append(nd)
			_mark_sel(nd, true)
		if show_prog and (Time.get_ticks_msec() - t_spawn_start >= 8 or idx_m == total_made - 1):
			_prog_update(float(idx_m + 1) * 100.0 / float(total_made), I18nScript.t("Placing objects (%d / %d)...") % [idx_m + 1, total_made])
			await get_tree().process_frame
			t_spawn_start = Time.get_ticks_msec()

	if show_prog:
		_prog_hide()
	_mark_dirty()
	var touched_pids: Array = pat_info.get("touched_pids", [])
	for pat_pid in touched_pids:
		var p_id := int(pat_pid)
		if has_method("_renumber_pattern_steps"):
			call("_renumber_pattern_steps", p_id)
		if has_method("_sync_pattern_panel"):
			call("_sync_pattern_panel", p_id)
	if at.x == INF:
		var attached: Array = pat_info.get("attached_frames", [])
		if attached.size() == 1 and total_made == 1:
			var a0: Dictionary = attached[0]
			_say(I18nScript.t("Checkpoint %d added to Pattern Door #%d") % [int(a0["step"]), int(a0["pid"])])
		elif attached.size() > 0:
			var first_pid: int = int((attached[0] as Dictionary)["pid"])
			var same_door := true
			for a_it in attached:
				if int((a_it as Dictionary)["pid"]) != first_pid:
					same_door = false
					break
			if same_door:
				_say(I18nScript.t("Added checkpoints (%d) to Pattern Door #%d") % [attached.size(), first_pid])
			else:
				_say(I18nScript.t("Added checkpoints to Pattern Doors: %d") % attached.size())
	# Сбросить drag-состояние чтобы следующий клик по кости корректно инициализировал _drag_orig
	_drag_orig.clear()
	_xf_orig.clear()
	_drag_axis = -1
	_xf_pushed = false
	_drag_pushed = false

func _prepare_pasted_pattern_links(made: Array) -> Dictionary:
	var has_pattern := false
	for m_it in made:
		if m_it is Dictionary and str((m_it as Dictionary).get("type", "")).begins_with("pattern_"):
			has_pattern = true
			break
	if not has_pattern:
		return {}
	var next_pid := 1
	var existing_doors: Dictionary = {}
	var max_step_by_pid: Dictionary = {}
	var latest_door_pid := 0
	for item in (_data.get("objects", []) as Array):
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		var ty := str(d.get("type", ""))
		var pid := int(d.get("pattern_id", d.get("sig_id", 0)))
		if d.has("pattern_id") or ty.begins_with("pattern_"):
			next_pid = maxi(next_pid, pid + 1)
		if pid <= 0:
			continue
		if ty.begins_with("pattern_door_"):
			existing_doors[pid] = d
			latest_door_pid = maxi(latest_door_pid, pid)
		elif ty.begins_with("pattern_frame_"):
			max_step_by_pid[pid] = maxi(int(max_step_by_pid.get(pid, 0)), int(d.get("step_index", 0)))
	var door_remap: Dictionary = {}
	var touched_pids: Dictionary = {}
	for m_it in made:
		if not (m_it is Dictionary):
			continue
		var o: Dictionary = m_it as Dictionary
		var ty := str(o.get("type", ""))
		if ty.begins_with("pattern_door_"):
			var orig_pid := int(o.get("pattern_id", o.get("sig_id", 0)))
			var new_pid := next_pid
			next_pid += 1
			if orig_pid > 0 and not door_remap.has(orig_pid):
				door_remap[orig_pid] = new_pid
			o["pattern_id"] = new_pid
			o["sig_id"] = new_pid
			touched_pids[new_pid] = true
	var attach_by_pid: Dictionary = {}
	for m_it in made:
		if not (m_it is Dictionary):
			continue
		var o: Dictionary = m_it as Dictionary
		var ty := str(o.get("type", ""))
		if not ty.begins_with("pattern_frame_"):
			continue
		var orig_pid := int(o.get("pattern_id", o.get("sig_id", 0)))
		if door_remap.has(orig_pid):
			var cloned_pid := int(door_remap[orig_pid])
			o["pattern_id"] = cloned_pid
			o["sig_id"] = cloned_pid
			touched_pids[cloned_pid] = true
			continue
		var target_pid := orig_pid
		if not existing_doors.has(target_pid) and not max_step_by_pid.has(target_pid):
			if latest_door_pid > 0:
				target_pid = latest_door_pid
			else:
				target_pid = maxi(orig_pid, 1)
		if not attach_by_pid.has(target_pid):
			attach_by_pid[target_pid] = []
		(attach_by_pid[target_pid] as Array).append(o)
	var attached_frames: Array = []
	for pid_key in attach_by_pid.keys():
		var target_pid := int(pid_key)
		var group_frames: Array = attach_by_pid[pid_key] as Array
		group_frames.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("step_index", 1)) < int(b.get("step_index", 1))
		)
		var d_ref: Dictionary = existing_doors.get(target_pid, {})
		for fr_obj in group_frames:
			var o: Dictionary = fr_obj as Dictionary
			var next_step := int(max_step_by_pid.get(target_pid, 0)) + 1
			max_step_by_pid[target_pid] = next_step
			o["pattern_id"] = target_pid
			o["sig_id"] = target_pid
			o["step_index"] = next_step
			if not d_ref.is_empty():
				if d_ref.has("sig_delay"):
					o["sig_delay"] = d_ref["sig_delay"]
				if d_ref.has("pattern_timeout"):
					o["pattern_timeout"] = d_ref["pattern_timeout"]
				if d_ref.has("plasma_alpha") or d_ref.has("alpha"):
					var pa: float = float(d_ref.get("plasma_alpha", d_ref.get("alpha", 0.4)))
					o["plasma_alpha"] = pa
					o["alpha"] = pa
				if d_ref.has("show_line"):
					o["show_line"] = bool(d_ref.get("show_line", true))
				if d_ref.has("show_frames"):
					o["show_frames"] = bool(d_ref.get("show_frames", true))
			o.erase("frame_hidden")
			attached_frames.append({"pid": target_pid, "step": next_step})
		touched_pids[target_pid] = true
	return {"touched_pids": touched_pids.keys(), "attached_frames": attached_frames}

func _copy_sel() -> void:
	if _selected.is_empty():
		_say(I18nScript.t("Select objects first"))
		return
	if _is_bounds_selected():
		_say(I18nScript.t("The main 3D zone cannot be copied (only one zone per map is allowed)"), 2.5)
		return
	_clip = _sel_objects_rel()
	_clip_g = {}
	for co in _clip:
		for gid in (co as Dictionary).get("group", []):
			_clip_g[str(gid)] = str((_data["groups"] as Dictionary).get(str(gid), I18nScript.t("Group")))
	_say(I18nScript.t("Copied objects: %d") % _clip.size())

func _sel_objects_rel() -> Array:
	var c := _sel_center()
	var out: Array = []
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = _fast_dup_obj(_data["objects"][i] as Dictionary)
		o.erase("hid")
		var p := IO.vec3(o.get("pos"), Vector3.ZERO) - c
		o["pos"] = [p.x, p.y, p.z]
		out.append(o)
	return out

func _sel_center() -> Vector3:
	var c := Vector3.ZERO
	var cnt := 0
	for n in _selected:
		if is_instance_valid(n):
			c += (n as Node3D).position
			cnt += 1
	return c / float(maxi(cnt, 1))

func _rotate_sel(deg: float) -> void:
	if _selected.is_empty():
		return
	var c := Vector3.ZERO
	for n in _selected:
		c += (n as Node3D).position
	c /= float(_selected.size())
	var q := Basis(Vector3.UP, deg_to_rad(deg))
	var np: Array = []
	for n in _selected:
		var p := c + q * ((n as Node3D).position - c)
		if not _node_ok(n as Node3D, p, q * (n as Node3D).basis):
			return
		np.append(p)
	var jr := not _sel_cutters_only()
	if jr:
		var ri: Array = []
		for n0 in _selected:
			var i0: int = _node_idx.get(n0, -1)
			if i0 >= 0:
				ri.append(i0)
		_opt2_undo_begin(ri)
	for j in range(_selected.size()):
		var n3 := _selected[j] as Node3D
		var i: int = _node_idx.get(n3, -1)
		if i >= 0:
			n3.position = np[j]
			n3.basis = q * n3.basis
			var r := n3.rotation_degrees
			var o: Dictionary = _data["objects"][i]
			o["pos"] = [n3.position.x, n3.position.y, n3.position.z]
			o["rot"] = [r.x, r.y, r.z]
		elif n3.has_meta("match_entity"):
			var me: String = str(n3.get_meta("match_entity"))
			if me == "map_bounds":
				if _is_duel_shrink_active():
					_say(I18nScript.t("The shrinking sphere is perfectly round — rotation is not needed"), 2.0)
					continue
				var b := _ensure_bounds_dict()
				var sh := str(b.get("shape", IO.BOUNDS_SHAPE_BOX))
				n3.position = np[j]
				if sh == IO.BOUNDS_SHAPE_CYLINDER:
					var new_yaw_b: float = (q * n3.basis).get_euler().y
					n3.rotation = Vector3(0.0, new_yaw_b, 0.0)
					b["rot"] = [0.0, rad_to_deg(new_yaw_b), 0.0]
				else:
					n3.basis = (q * n3.basis).orthonormalized()
					var rb := n3.rotation_degrees
					b["rot"] = [rb.x, rb.y, rb.z]
				b["pos"] = [np[j].x, np[j].y, np[j].z]
				_apply_bounds_data_live(true)
			elif me.begins_with("goal_"):
				var team := me.trim_prefix("goal_")
				var cur_yaw: float = (q * n3.basis).get_euler().y
				var cur_a := _get_arena()
				var cur_sz = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(60.0, 25.0, 100.0)
				var clamped_pos = _clamp_goal_pos(np[j], rad_to_deg(cur_yaw), cur_sz)
				n3.position = clamped_pos
				n3.rotation = Vector3(0.0, cur_yaw, 0.0)
				if not (_data.get("goals") is Dictionary):
					_data["goals"] = {}
				_data["goals"][team] = {
					"pos": [clamped_pos.x, clamped_pos.y, clamped_pos.z],
					"yaw": rad_to_deg(cur_yaw)
				}
				var gr = get_node_or_null("/root/GameRules")
				if gr and gr.has_method("register_goal_pocket"):
					gr.register_goal_pocket(team, n3.global_transform, Vector3(3.2, 3.2, 1.8))
			elif me.begins_with("ball_"):
				var cur_a := _get_arena()
				var cur_sz = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(60.0, 25.0, 100.0)
				var bp = np[j]
				bp.x = clampf(bp.x, -cur_sz.x * 0.5 + 0.5, cur_sz.x * 0.5 - 0.5)
				bp.y = clampf(bp.y, 0.5, cur_sz.y - 0.5)
				bp.z = clampf(bp.z, -cur_sz.z * 0.5 + 0.5, cur_sz.z * 0.5 - 0.5)
				n3.position = bp
				var bkey := me.trim_prefix("ball_")
				if not (_data.get("ball_spawns") is Dictionary):
					_data["ball_spawns"] = {}
				_data["ball_spawns"][bkey] = [bp.x, bp.y, bp.z]
				if is_instance_valid(cur_a) and "ball_spawns" in cur_a:
					cur_a.ball_spawns[bkey] = bp
			elif me == "sprint_finish":
				n3.position = np[j]
				n3.basis = q * n3.basis
				_sprint_pos_b = n3.position
				_sprint_rot_b = n3.rotation_degrees
				_sprint_save_current_run()
				_sprint_update_path_line()
				_update_sprint_tab_ui()
			elif me == "sprint_start":
				n3.position = np[j]
				var new_b := q * n3.basis
				var new_yaw := new_b.get_euler().y
				n3.rotation = Vector3(0.0, new_yaw, 0.0)
				_sprint_yaw_a = new_yaw
				_sprint_has_yaw_a = true
				_sprint_pos_a = n3.position
				_sprint_save_current_run()
				_sprint_update_path_line()
				_update_sprint_tab_ui()
	var cur_a_sync1 := _get_arena()
	if is_instance_valid(cur_a_sync1) and cur_a_sync1.has_method("sync_keep_out_zones"):
		cur_a_sync1.sync_keep_out_zones()
	_mark_dirty()
	if jr:
		_opt2_undo_commit(I18nScript.t("Rotate selection"))

func _move_sel_key(k: int) -> void:
	if _selected.is_empty():
		return
	var f := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var fa := Vector3(signf(f.x), 0.0, 0.0) if absf(f.x) > absf(f.z) else Vector3(0.0, 0.0, signf(f.z))
	var ra := Vector3(-fa.z, 0.0, fa.x)
	var d := Vector3.ZERO
	if k == int(_keys["mv_fwd"]):
		d = fa
	elif k == int(_keys["mv_back"]):
		d = -fa
	elif k == int(_keys["mv_right"]):
		d = ra
	elif k == int(_keys["mv_left"]):
		d = -ra
	elif k == int(_keys["mv_up"]):
		d = Vector3.UP
	elif k == int(_keys["mv_down"]):
		d = Vector3.DOWN
	else:
		return
	_move_sel(d * _zoom_step())

func _move_sel(d: Vector3) -> void:
	var g_ok := _is_bounds_selected()
	if not g_ok:
		var gb := _sel_box()
		if gb.size != Vector3.ZERO:
			g_ok = _opt_grp_ok(gb.position + d, gb.position + gb.size + d, Basis.IDENTITY)
	if not g_ok:
		for n in _selected:
			if not _node_ok(n as Node3D, (n as Node3D).position + d, (n as Node3D).basis):
				return
	var mi: Array = []
	for n0 in _selected:
		var i0: int = _node_idx.get(n0, -1)
		if i0 >= 0:
			mi.append(i0)
	_opt2_undo_begin(mi)
	for n in _selected:
		var n3 := n as Node3D
		var i: int = _node_idx.get(n3, -1)
		var p: Vector3 = n3.position + d
		if i >= 0:
			n3.position = p
			(_data["objects"][i] as Dictionary)["pos"] = [p.x, p.y, p.z]
		elif n3.has_meta("match_entity"):
			var me: String = str(n3.get_meta("match_entity"))
			n3.position = p
			if me == "map_bounds":
				p.x = clampf(p.x, -100000.0, 100000.0)
				p.y = clampf(p.y, -100000.0, 100000.0)
				p.z = clampf(p.z, -100000.0, 100000.0)
				n3.position = p
				var b := _ensure_bounds_dict()
				b["pos"] = [p.x, p.y, p.z]
				_apply_bounds_data_live(true)
			elif me.begins_with("goal_"):
				var team := me.trim_prefix("goal_")
				var cur_a := _get_arena()
				var cur_sz = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(60.0, 25.0, 100.0)
				p = _clamp_goal_pos(p, n3.rotation_degrees.y, cur_sz)
				n3.position = p
				if not (_data.get("goals") is Dictionary):
					_data["goals"] = {}
				_data["goals"][team] = {
					"pos": [p.x, p.y, p.z],
					"yaw": n3.rotation_degrees.y
				}
				var gr = get_node_or_null("/root/GameRules")
				if gr and gr.has_method("register_goal_pocket"):
					gr.register_goal_pocket(team, n3.global_transform, Vector3(3.2, 3.2, 1.8))
			elif me.begins_with("ball_"):
				var cur_a := _get_arena()
				var cur_sz = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(60.0, 25.0, 100.0)
				p.x = clampf(p.x, -cur_sz.x * 0.5 + 0.5, cur_sz.x * 0.5 - 0.5)
				p.y = clampf(p.y, 0.5, cur_sz.y - 0.5)
				p.z = clampf(p.z, -cur_sz.z * 0.5 + 0.5, cur_sz.z * 0.5 - 0.5)
				n3.position = p
				var bkey := me.trim_prefix("ball_")
				if not (_data.get("ball_spawns") is Dictionary):
					_data["ball_spawns"] = {}
				_data["ball_spawns"][bkey] = [p.x, p.y, p.z]
				if is_instance_valid(cur_a) and "ball_spawns" in cur_a:
					cur_a.ball_spawns[bkey] = p
			elif me == "sprint_finish":
				var cur_a := _get_arena()
				var is_open_w: bool = is_instance_valid(cur_a) and "world_mode" in cur_a and str(cur_a.world_mode) == IO.WORLD_MODE_OPEN
				if not is_open_w:
					var cur_sz = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(100.0, 100.0, 100.0)
					p.x = clampf(p.x, -cur_sz.x * 0.5 + 1.0, cur_sz.x * 0.5 - 1.0)
					p.y = clampf(p.y, 0.8, cur_sz.y - 1.0)
					p.z = clampf(p.z, -cur_sz.z * 0.5 + 1.0, cur_sz.z * 0.5 - 1.0)
				else:
					p.y = maxf(p.y, 0.8)
				n3.position = p
				_sprint_pos_b = p
				_sprint_save_current_run()
			elif me == "sprint_start":
				var cur_a := _get_arena()
				var is_open_w: bool = is_instance_valid(cur_a) and "world_mode" in cur_a and str(cur_a.world_mode) == IO.WORLD_MODE_OPEN
				if not is_open_w:
					var cur_sz = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(100.0, 100.0, 100.0)
					p.x = clampf(p.x, -cur_sz.x * 0.5 + 1.0, cur_sz.x * 0.5 - 1.0)
					p.y = clampf(p.y, 0.8, cur_sz.y - 1.0)
					p.z = clampf(p.z, -cur_sz.z * 0.5 + 1.0, cur_sz.z * 0.5 - 1.0)
				else:
					p.y = maxf(p.y, 0.8)
				n3.position = p
				_sprint_pos_a = p
				_sprint_save_current_run()
	_opt_box_dirty()
	var cur_a_sync2 := _get_arena()
	if is_instance_valid(cur_a_sync2) and cur_a_sync2.has_method("sync_keep_out_zones"):
		cur_a_sync2.sync_keep_out_zones()
	_mark_dirty()
	_opt2_undo_commit(I18nScript.t("Move selection"))

func _delete_selected() -> void:
	if _selected.is_empty():
		return
	var gone: Array = []
	var has_protected_sprint := false
	var has_protected_bounds := false
	for n in _selected:
		var k: int = _node_idx.get(n, -1)
		if k >= 0:
			gone.append(k)
		elif is_instance_valid(n):
			var me: String = str(n.get_meta("match_entity", ""))
			if me.begins_with("sprint_"):
				has_protected_sprint = true
			elif me == "map_bounds":
				has_protected_bounds = true
			else:
				_mark_sel(n, false)
	if gone.is_empty():
		if has_protected_bounds:
			_say(I18nScript.t("The main 3D zone cannot be deleted (disable it in the \"Arena\" tab)"), 2.5)
		elif has_protected_sprint:
			_say(I18nScript.t("Sprint points cannot be deleted"), 2.0)
		return
	_opt2_undo_group_begin(I18nScript.t("Delete selection", &"ed_undo"))
	_remove_many(gone)
	_selected.clear()
	_sel_target_lum = 0.0
	_sel_lum_dirty = false
	_opt2_undo_group_end()

func _paint_selected() -> void:
	if _selected.is_empty():
		return
	var pi: Array = []
	for n0 in _selected:
		var k0: int = _node_idx.get(n0, -1)
		if k0 >= 0:
			pi.append(k0)
	if _selected.size() > 100:
		_say(I18nScript.t("Painting %d objects...") % _selected.size(), 1.0)
		await get_tree().process_frame
	_opt2_undo_begin(pi)
	for n in _selected:
		_paint_node(n)
	_push_recent(_sel_color)
	_mark_dirty()
	_opt2_undo_commit(I18nScript.t("Paint selection", &"ed_undo"))

func _paint_target() -> void:
	var r := _ray()
	if r.is_empty():
		return
	var n = r["collider"]
	if _node_idx.get(n, -1) < 0:
		return
	_push_undo(I18nScript.t("Paint"))
	if _selected.has(n):
		for s in _selected:
			_paint_node(s)
	else:
		_paint_node(n)
	_push_recent(_sel_color)
	_mark_dirty()

func _paint_node(n: Node) -> void:
	var i: int = _node_idx.get(n, -1)
	if i < 0:
		return
	var od: Dictionary = _data["objects"][i]
	var od_type := str(od.get("type", ""))
	if od_type == "duel_zone_box" or od_type == "duel_spawn_1" or od_type == "duel_spawn_2" or od_type == "freeze_spawn_blue" or od_type == "freeze_spawn_orange":
		return
	var c := _sel_color
	var want_glass := _sel_glass and IO.is_glass_supported_type(od_type)
	var was_glass := IO.is_glass_of(od)
	if want_glass:
		c.a = clampf(c.a, GLASS_A_MIN, GLASS_A_MAX)
	if od_type == "baked":
		var bmi := n.get_child(0) as MeshInstance3D
		var bam := bmi.mesh as ArrayMesh
		if bam == null or bam.get_surface_count() == 0:
			return
		var barr := bam.surface_get_arrays(0)
		var bcc := PackedColorArray()
		bcc.resize((barr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		bcc.fill(c)
		barr[Mesh.ARRAY_COLOR] = bcc
		bam.clear_surfaces()
		bam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, barr)
		var bmat := bmi.material_override as StandardMaterial3D
		if bmat != null:
			bmat = bmat.duplicate() as StandardMaterial3D
			bmi.material_override = bmat
			bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if (c.a < 0.999 or want_glass) else BaseMaterial3D.TRANSPARENCY_DISABLED
			if want_glass:
				bmat.roughness = IO.GLASS_ROUGHNESS
				bmat.metallic = IO.GLASS_METALLIC
				bmat.metallic_specular = IO.GLASS_SPECULAR
				bmat.next_pass = null
			elif was_glass:
				IO._tex_surface(bmat, IO.tex_of(od), IO.is_gloss_of(od))
		for bp in od.get("parts", []):
			if bp is Dictionary:
				var bpd := bp as Dictionary
				bpd["color"] = [c.r, c.g, c.b, c.a]
				if want_glass:
					bpd["glass"] = true
				elif c.a >= 0.999:
					bpd.erase("glass")
		od["color"] = [c.r, c.g, c.b, c.a]
		if want_glass:
			od["glass"] = true
		elif c.a >= 0.999:
			od.erase("glass")
		if bmi.material_override is ShaderMaterial:
			if bool((bmi.material_override as ShaderMaterial).get_meta("is_paint_layered", false)):
				IO.apply_painted_material_to_mesh(bmi, od, IO.vec3(od.get("scale"), Vector3.ONE), "baked", c, false, (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS, false, null, true)
			elif bool((bmi.material_override as ShaderMaterial).get_meta("is_lib_tex", false)):
				var bsm := (bmi.material_override as ShaderMaterial).duplicate() as ShaderMaterial
				var bl_tint: Color = c if bool(od.get("tex_tint", false)) else Color(1.0, 1.0, 1.0, c.a)
				bsm.set_shader_parameter("tint_color", bl_tint)
				bmi.material_override = bsm
		_invalidate_obj_lum(n)
		return
	var mi := n.get_child(0) as MeshInstance3D
	var m := mi.material_override as StandardMaterial3D
	if m != null:
		m = m.duplicate() as StandardMaterial3D
		mi.material_override = m
	elif mi.material_override is ShaderMaterial:
		var sm := (mi.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		if bool(sm.get_meta("is_paint_layered", false)):
			od["color"] = [c.r, c.g, c.b, c.a]
			IO.apply_painted_material_to_mesh(mi, od, IO.vec3(od.get("scale"), Vector3.ONE), od_type, c, false, (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS, false, null, true)
			if bool(od.get("hid", false)):
				_apply_hid(i)
			_invalidate_obj_lum(n)
			return
		elif bool(sm.get_meta("is_lib_tex", false)):
			var l_tint: Color = c if bool(od.get("tex_tint", false)) else Color(1.0, 1.0, 1.0, c.a)
			var ltid: String = IO.lib_tex_of(od)
			if ltid != "" and c.a < 0.999:
				var l_sc: float = clampf(float(od.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
				var l_rand: bool = bool(od.get("tex_random", true))
				var alpha_sm := TextureLib.get_object_material(ltid, l_tint, l_sc, IO.is_gloss_of(od), clampf(float(od.get("glow", 0.0)), 0.0, 100.0), true, od_type == "carved", false, false, l_rand, IO.tex_rot_of(od), true)
				if alpha_sm != null:
					sm = alpha_sm
			else:
				sm.set_shader_parameter("tint_color", l_tint)
		else:
			sm.set_shader_parameter("door_color", Vector3(c.r, c.g, c.b))
		mi.material_override = sm
	od["color"] = [c.r, c.g, c.b, c.a]
	if want_glass:
		od["glass"] = true
	elif c.a >= 0.999:
		od.erase("glass")
	if want_glass:
		var gm := IO.get_glass_material(c, od_type == "inst", false).duplicate() as StandardMaterial3D
		mi.material_override = gm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m = gm
	elif IO.has_own_paint_data(od) and m != null:
		IO._apply_painted_tex(mi, m, od, IO.vec3(od.get("scale"), Vector3.ONE), str(od.get("type", "block")), (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS)
	elif m != null:
		m.albedo_color = c
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if c.a < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
		if was_glass and od_type != "inst":
			IO.apply_tex(m, IO.tex_of(od), c, (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS, mi.mesh, IO.is_gloss_of(od))
		elif m.next_pass is ShaderMaterial:
			(m.next_pass as ShaderMaterial).set_shader_parameter("line_color", IO.grid_tint(c))
	if not _selected.has(n) and m != null:
		_glow_restore(n, m)
	var ln := n.get_node_or_null("Light")
	if ln is Light3D:
		(ln as Light3D).light_color = Color(c.r, c.g, c.b)
		if str(od.get("type", "")) == "light" and m != null:
			m.albedo_color = Color(c.r, c.g, c.b, 0.4)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if bool(od.get("hid", false)):
		_apply_hid(i)
	_invalidate_obj_lum(n)

func _right_select() -> void:
	var hi := _opt2_ray_resolve()
	var hn = null
	if hi >= 0 and hi < _nodes.size():
		hn = _nodes[hi]
	if hn != null and _selected.has(hn):
		_mark_sel(hn, false)
		_selected.erase(hn)
	else:
		_clear_sel()

func _light_edit(kind: int, x: float) -> void:
	var idx := _sel_lights()
	if idx.is_empty():
		return
	for i in idx:
		var o: Dictionary = _data["objects"][i]
		if kind == 3:
			o["energy"] = x
		elif kind == 4:
			o["range"] = x
		elif kind == 6:
			o["lmode"] = int(x)
		else:
			o["focus"] = x
		_lamp_refresh(i)
	_mark_dirty()

func _lamp_refresh(i: int) -> void:
	var n := _nodes[i] as Node
	var old := n.get_node_or_null("Light")
	if old != null:
		n.remove_child(old)
		old.queue_free()
	var o: Dictionary = _data["objects"][i]
	if str(o.get("type", "")) == "light" or o.has("lt"):
		n.add_child(IO.make_lamp(o, IO.to_color(o.get("color")), true))

func _aim_start() -> void:
	var ok := false
	for i in _sel_lights():
		var od: Dictionary = _data["objects"][i]
		if str(od.get("type", "")) == "light" and int(od.get("lmode", 0)) == 1:
			ok = true
	if not ok:
		_say(I18nScript.t("Select light sources in \"Spot\" mode"))
		return
	_aim_pick = true
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	_say(I18nScript.t("LMB — shared target point, RMB — cancel"), 2.0)

func _aim_apply() -> void:
	var hit := _ray()
	if hit.is_empty():
		_say(I18nScript.t("No surface under cursor"))
		return
	var tp: Vector3 = hit["position"]
	_push_undo(I18nScript.t("Aim light"))
	for i in _sel_lights():
		var o: Dictionary = _data["objects"][i]
		if str(o.get("type", "")) != "light" or int(o.get("lmode", 0)) != 1:
			continue
		var n3 := _nodes[i] as Node3D
		var d := tp - n3.position
		if d.length() < 0.01:
			continue
		d = d.normalized()
		var up := Vector3.UP if absf(d.y) < 0.99 else Vector3.RIGHT
		n3.basis = Basis.looking_at(d, up) * Basis(Vector3.RIGHT, deg_to_rad(90.0))
		var rr := n3.rotation_degrees
		o["rot"] = [rr.x, rr.y, rr.z]
	_mark_dirty()

func _lt_toggle_sel() -> void:
	var on_t := true
	for n0 in _selected:
		var k0: int = _node_idx.get(n0, -1)
		if k0 >= 0 and (_data["objects"][k0] as Dictionary).has("lt"):
			on_t = false
			break
	_lt_set_sel(on_t)

func _lt_set_sel(on: bool) -> void:
	var idx: Array = []
	for n in _selected:
		var k: int = _node_idx.get(n, -1)
		if k < 0:
			continue
		if ["light", "baked", "drone", "text", "carved"].has(str((_data["objects"][k] as Dictionary).get("type", ""))):
			continue
		idx.append(k)
	if idx.is_empty():
		_say(I18nScript.t("Select shapes"))
		_lt_ui_sync()
		return
	_push_undo(I18nScript.t("Light at shape"))
	var left: int = IO.MAX_LIGHTS - _count_lights()
	var full := false
	for i in idx:
		var o: Dictionary = _data["objects"][i]
		if on:
			if o.has("lt"):
				continue
			if left <= 0:
				full = true
				continue
			left -= 1
			o["lt"] = 1
			o["energy"] = _sel_energy
			o["range"] = _sel_range
			o["lmode"] = 0
			o["focus"] = _sel_focus
		else:
			for key in ["lt", "energy", "range", "lmode", "focus", "dir"]:
				o.erase(key)
		_lamp_refresh(i)
	if full:
		_say(I18nScript.t("Light source limit: %d") % IO.MAX_LIGHTS)
	_mark_dirty()
	_lt_ui_sync()

func _lt_dir_set_sel(on: bool) -> void:
	var idx: Array = _sel_lights()
	if idx.is_empty():
		_say(I18nScript.t("Make the object emissive first"))
		_lt_ui_sync()
		return
	_push_undo(I18nScript.t("Offset light"))
	for i in idx:
		var o: Dictionary = _data["objects"][i]
		o["lmode"] = 1 if on else 0
		if on:
			o["focus"] = _sel_focus
			if not o.has("dir"):
				o["dir"] = [0.0, -1.0, 0.0]
		_lamp_refresh(i)
	_mark_dirty()
	_lt_ui_sync()

func _lt_ui_sync() -> void:
	if _lt_on_cb == null or _lt_dir_cb == null:
		return
	var any_shape := false
	var any_tog := false
	var any_lit := false
	var all_lit := true
	var all_dir := true
	for n in _selected:
		var k: int = _node_idx.get(n, -1)
		if k < 0:
			continue
		var o: Dictionary = _data["objects"][k]
		var ty := str(o.get("type", ""))
		if ["baked", "drone", "text", "carved"].has(ty):
			continue
		any_shape = true
		if ty != "light":
			any_tog = true
		if ty == "light" or o.has("lt"):
			any_lit = true
			if int(o.get("lmode", 0)) != 1:
				all_dir = false
		else:
			all_lit = false
	_lt_on_cb.disabled = not any_tog
	_lt_on_cb.set_pressed_no_signal(any_shape and all_lit)
	_lt_dir_cb.disabled = not any_lit
	_lt_dir_cb.set_pressed_no_signal(any_lit and all_dir)
	if _lt_focus_row != null:
		_lt_focus_row.visible = any_lit and all_dir

func _light_undo() -> void:
	if not _sel_lights().is_empty():
		_push_undo(I18nScript.t("Light settings"))

func _sel_lights() -> Array:
	var out: Array = []
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i >= 0 and (str((_data["objects"][i] as Dictionary).get("type", "")) == "light" or (_data["objects"][i] as Dictionary).has("lt")):
			out.append(i)
	return out

func _count_lights() -> int:
	var c := 0
	for o in _data["objects"]:
		if str((o as Dictionary).get("type", "")) == "light" or (o as Dictionary).has("lt"):
			c += 1
	return c

func _ungroup_sel() -> void:
	var roots := {}
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i >= 0 and _grp_root(i) != "":
			roots[_grp_root(i)] = true
	if roots.is_empty():
		_say(I18nScript.t("No groups in selection"))
		return
	var objs_u: Array = _data["objects"]
	var ug: Array = []
	for ui in range(objs_u.size()):
		var gu = (objs_u[ui] as Dictionary).get("group", [])
		if gu is Array and gu.size() > 0 and roots.has(str(gu[0])):
			ug.append(ui)
	_opt2_undo_begin(ug)
	for ui2 in ug:
		var o: Dictionary = objs_u[ui2]
		var rest: Array = (o["group"] as Array).slice(1)
		if rest.is_empty():
			o.erase("group")
		else:
			o["group"] = rest
	for k in roots:
		(_data["groups"] as Dictionary).erase(k)
	_mark_dirty()
	_refresh_layers()
	_opt2_undo_commit(I18nScript.t("Ungroup", &"ed_undo_ungroup"))

func _group_sel() -> void:
	if _selected.size() < 2:
		_say(I18nScript.t("Select at least 2 objects"))
		return
	var gi: Array = []
	for n0 in _selected:
		var k0: int = _node_idx.get(n0, -1)
		if k0 >= 0:
			gi.append(k0)
	_opt2_undo_begin(gi)
	var gid := _new_gid()
	(_data["groups"] as Dictionary)[gid] = I18nScript.t("Group")
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = _data["objects"][i]
		var g: Array = (o.get("group", []) as Array).duplicate()
		g.insert(0, gid)
		o["group"] = g
	_mark_dirty()
	_refresh_layers()
	_opt2_undo_commit(I18nScript.t("Group", &"ed_undo_group"))

func _new_gid() -> String:
	var gs: Dictionary = _data["groups"]
	var i := gs.size() + 1
	while gs.has("g%d" % i):
		i += 1
	return "g%d" % i

func _sel_members(n: Node, whole: bool) -> Array:
	var i: int = _node_idx.get(n, -1)
	if i < 0:
		return []
	var rt: String = _grp_root(i) if whole else ""
	if rt == "":
		return [n]
	var out: Array = []
	for k in range(_nodes.size()):
		if _grp_root(k) == rt:
			var mk = _nodes[k]
			if mk == null:
				mk = _opt_thaw(k)
			if mk != null:
				out.append(mk)
	return out

func _grp_root(i: int) -> String:
	var g = (_data["objects"][i] as Dictionary).get("group", [])
	if g is Array and g.size() > 0:
		return str(g[0])
	return ""

func _qs_step() -> void:
	if not Input.is_key_pressed(KEY_CTRL):
		return
	var r := _ray()
	if r.is_empty():
		return
	for m in _sel_members(r["collider"], not Input.is_key_pressed(KEY_ALT)):
		if not _selected.has(m):
			_selected.append(m)
			_mark_sel(m, true)

func _toggle_select() -> void:
	if _cut_mode:
		return
	var ctrl := Input.is_key_pressed(KEY_CTRL)
	if not ctrl and (_tool == TOOL.BUILD or _tool == TOOL.PLASTIC):
		return
	var hi := _opt2_ray_resolve()
	if hi < 0:
		if not ctrl and _tool == TOOL.SELECT:
			_clear_sel()
		return
	var n = _opt2_node_of(hi)
	if n == null:
		if not ctrl and _tool == TOOL.SELECT:
			_clear_sel()
		return
	var mem := _sel_members(n, not Input.is_key_pressed(KEY_ALT))
	if mem.is_empty():
		return
	if ctrl:
		for s_i in range(_selected.size() - 1, -1, -1):
			if _is_bounds_node(_selected[s_i]):
				_mark_sel(_selected[s_i], false)
				_selected.remove_at(s_i)
	var cur: Dictionary = {}
	for s in _selected:
		cur[s] = true
	var on: bool = not cur.has(n)
	if not ctrl:
		_clear_sel()
		cur.clear()
		on = true
	if on:
		for m in mem:
			if not cur.has(m):
				cur[m] = true
				_selected.append(m)
				_mark_sel(m, true)
	else:
		var drop: Dictionary = {}
		for m2 in mem:
			if cur.has(m2):
				drop[m2] = true
				_mark_sel(m2, false)
				_opt_refreeze_later(m2)
		var keep: Array = []
		for s2 in _selected:
			if not drop.has(s2):
				keep.append(s2)
		_selected.clear()
		_selected.append_array(keep)
	_qs_drag = on and (_tool == TOOL.SELECT or _tool == TOOL.RULER) and ctrl
	_update_bake_suggestion()

func _clear_sel() -> void:
	if _cut_mode and _cut_node != null and is_instance_valid(_cut_node):
		return
	var had_sprint := _is_sprint_selected()
	for n in _selected:
		if is_instance_valid(n):
			_mark_sel(n, false)
			_opt_refreeze_later(n)
	_selected.clear()
	_sel_target_lum = 0.0
	_sel_lum_dirty = false
	_update_bake_suggestion()
	if had_sprint and _tool != TOOL.SPRINT:
		if is_instance_valid(_sprint_panel_left): _sprint_panel_left.visible = false
		if is_instance_valid(_sprint_panel_right): _sprint_panel_right.visible = false
	_sync_sprint_markers_visibility()

func _opt_idx_of_ray(r: Dictionary) -> int:
	var c = r.get("collider")
	var cur: Node = c
	while cur != null and cur != self and cur != get_tree().root:
		if _node_idx.has(cur):
			return int(_node_idx[cur])
		cur = cur.get_parent()
	if _frozen_by_shape.is_empty() or not r.has("rid") or not r.has("shape"):
		return -1
	var key := Vector2i(int((r["rid"] as RID).get_id()), int(r["shape"]))
	return int(_frozen_by_shape.get(key, -1))

func _opt_ray_node(r: Dictionary) -> Node:
	var i := _opt_idx_of_ray(r)
	if i < 0:
		return null
	return _opt_thaw(i)

const OPT2_PICK_MIN := 400
const OPT2_PICK_CELL := 4.0
const OPT2_PICK_BIG := 64
const OPT2_PICK_LIVE := 256
var _opt2_pk_cells: Dictionary = {}
var _opt2_pk_big: Array = []
var _opt2_pk_odd: Array = []
var _opt2_pk_xf: Array = []
var _opt2_pk_box: Array = []
var _opt2_pk_seen: PackedInt32Array = PackedInt32Array()
var _opt2_pk_gen := 0
var _opt2_pk_sig: Array = []
var _opt2_pk_cand: Array = []
var _opt2_pk_t := 0
var _opt2_pk_live: Dictionary = {}
var _opt2_pk_b_on := false
var _opt2_pk_b_i := 0
var _opt2_pk_b_sig: Array = []
var _opt2_pk_b_cells: Dictionary = {}
var _opt2_pk_b_big: Array = []
var _opt2_pk_b_odd: Array = []
var _opt2_pk_b_xf: Array = []
var _opt2_pk_b_box: Array = []

func _opt2_pk_sig_now() -> Array:
	return [(_data["objects"] as Array).size(), _undo.size(), _redo.size()]

func _opt2_pk_entry(o: Dictionary) -> Array:
	var p := IO.vec3(o.get("pos"), Vector3.ZERO)
	var xf := Transform3D(Basis.from_euler(IO.vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0)), p)
	var ty := str(o.get("type", "block"))
	var k := IO.vec3(o.get("scale"), Vector3.ONE)
	var lb := AABB()
	var good := false
	if ty == "baked":
		var bb := _tpl_bounds(o.get("parts", []))
		var half := (bb.size * 0.5 * k).abs()
		lb = AABB(bb.get_center() * k - half, half * 2.0)
		good = true
	elif ty == "inst":
		var pid := str(o.get("part", ""))
		if PartLib.has_part(pid):
			var pbb: AABB = PartLib.get_part(pid).get("bb", AABB(-Vector3(0.5, 0.5, 0.5), Vector3.ONE))
			var half := (pbb.size * 0.5 * k).abs()
			lb = AABB(pbb.get_center() * k - half, half * 2.0)
			good = true
	elif ty == "carved":
		var cv_pts := IO.opt2_carved_verts(o)
		if cv_pts.size() >= 3:
			var cmn := cv_pts[0]
			var cmx := cv_pts[0]
			for cvi in range(1, cv_pts.size()):
				cmn = cmn.min(cv_pts[cvi])
				cmx = cmx.max(cv_pts[cvi])
			lb = AABB(cmn, (cmx - cmn).max(Vector3(0.05, 0.05, 0.05)))
			good = true
	elif ty == "text":
		lb = IO.make_text_mesh(o).get_aabb()
		good = true
	elif SHAPES.has(ty) and ty != "light" and ty != "drone":
		lb = _opt_mesh_aabb(ty, k)
		good = true
	if good and lb.size.length_squared() < 0.000001:
		good = false
	if not good:
		var hs := k.abs() * 0.5 + Vector3(0.1, 0.1, 0.1)
		lb = AABB(-hs, hs * 2.0)
	return [xf, lb.grow(0.02), not good]

func _opt2_pk_moved(i: int) -> bool:
	var objs: Array = _data["objects"]
	if i < 0 or i >= objs.size() or i >= _opt2_pk_xf.size():
		return true
	var e := _opt2_pk_entry(objs[i])
	return e[0] != _opt2_pk_xf[i] or e[1] != _opt2_pk_box[i]

func _opt2_pk_begin(sg: Array) -> void:
	var n := (_data["objects"] as Array).size()
	_opt2_pk_b_on = true
	_opt2_pk_b_sig = sg
	_opt2_pk_b_i = 0
	_opt2_pk_b_cells = {}
	_opt2_pk_b_big = []
	_opt2_pk_b_odd = []
	_opt2_pk_b_xf = []
	_opt2_pk_b_box = []
	_opt2_pk_b_xf.resize(n)
	_opt2_pk_b_box.resize(n)

func _opt2_pk_add(i: int, o: Dictionary) -> void:
	var e := _opt2_pk_entry(o)
	var xf: Transform3D = e[0]
	var box: AABB = e[1]
	_opt2_pk_b_xf[i] = xf
	_opt2_pk_b_box[i] = box
	if bool(e[2]):
		_opt2_pk_b_odd.append(i)
	var wb: AABB = xf * box
	var c := OPT2_PICK_CELL
	var lo := Vector3i(floori(wb.position.x / c), floori(wb.position.y / c), floori(wb.position.z / c))
	var hi := Vector3i(floori(wb.end.x / c), floori(wb.end.y / c), floori(wb.end.z / c))
	var cnt := (hi.x - lo.x + 1) * (hi.y - lo.y + 1) * (hi.z - lo.z + 1)
	if cnt > OPT2_PICK_BIG:
		_opt2_pk_b_big.append(i)
		return
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var key := Vector3i(x, y, z)
				var arr: Array = _opt2_pk_b_cells.get(key, [])
				arr.append(i)
				_opt2_pk_b_cells[key] = arr

func _opt2_pk_pump(budget_us: int) -> void:
	var objs: Array = _data["objects"]
	var n := objs.size()
	var t0 := Time.get_ticks_usec()
	while _opt2_pk_b_i < n:
		_opt2_pk_add(_opt2_pk_b_i, objs[_opt2_pk_b_i])
		_opt2_pk_b_i += 1
		if (_opt2_pk_b_i & 31) == 0 and Time.get_ticks_usec() - t0 > budget_us:
			return
	_opt2_pk_cells = _opt2_pk_b_cells
	_opt2_pk_big = _opt2_pk_b_big
	_opt2_pk_odd = _opt2_pk_b_odd
	_opt2_pk_xf = _opt2_pk_b_xf
	_opt2_pk_box = _opt2_pk_b_box
	_opt2_pk_b_cells = {}
	_opt2_pk_seen = PackedInt32Array()
	_opt2_pk_seen.resize(n)
	_opt2_pk_gen = 0
	_opt2_pk_sig = _opt2_pk_b_sig
	_opt2_pk_b_on = false

func _opt2_pk_tick() -> void:
	if (_data.get("objects", []) as Array).size() < OPT2_PICK_MIN or _selected.size() > OPT2_PICK_LIVE:
		return
	var sg := _opt2_pk_sig_now()
	if _opt2_pk_b_on:
		if sg == _opt2_pk_b_sig:
			_opt2_pk_pump(3000)
			return
		_opt2_pk_b_on = false
	if sg == _opt2_pk_sig:
		return
	var now := Time.get_ticks_msec()
	if sg != _opt2_pk_cand:
		_opt2_pk_cand = sg
		_opt2_pk_t = now
		return
	if now - _opt2_pk_t >= 400:
		_opt2_pk_begin(sg)

func _opt2_pk_live_refresh() -> bool:
	if _selected.size() > OPT2_PICK_LIVE:
		_opt2_pk_live = {}
		_opt2_pk_sig = []
		return false
	var now: Dictionary = {}
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i >= 0:
			now[i] = true
	for li in _opt2_pk_live.keys():
		if not now.has(li) and _opt2_pk_moved(int(li)):
			_opt2_pk_sig = []
	_opt2_pk_live = now
	return true

func _opt2_pk_ok() -> bool:
	if _opt2_pk_sig.is_empty() or (_data["objects"] as Array).size() < OPT2_PICK_MIN:
		return false
	if not _opt2_pk_live_refresh():
		return false
	return not _opt2_pk_sig.is_empty() and _opt2_pk_sig == _opt2_pk_sig_now()

func _opt2_pk_hit(xf: Transform3D, bx: AABB, from: Vector3, dir: Vector3, tmax: float) -> float:
	var inv := xf.affine_inverse()
	var o := inv * from
	var d := inv.basis * dir
	var lo := bx.position
	var hi := bx.end
	var t0 := -INF
	var t1 := tmax
	for a in range(3):
		var da: float = d[a]
		if absf(da) < 0.000000001:
			if o[a] < lo[a] or o[a] > hi[a]:
				return -1.0
		else:
			var ta: float = (lo[a] - o[a]) / da
			var tb: float = (hi[a] - o[a]) / da
			if ta > tb:
				var tt := ta
				ta = tb
				tb = tt
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1 or t1 < 0.0:
				return -1.0
	if t0 >= 0.0:
		return t0
	return t1 if t1 <= tmax else -1.0

func _opt2_pk_cast(from: Vector3, dir: Vector3, maxd: float) -> int:
	var objs: Array = _data["objects"]
	_opt2_pk_gen += 1
	if _opt2_pk_gen > 2000000000:
		_opt2_pk_seen.fill(0)
		_opt2_pk_gen = 1
	var best := -1
	var best_t := maxd
	for li in _opt2_pk_live.keys():
		_opt2_pk_seen[int(li)] = _opt2_pk_gen
		var e := _opt2_pk_entry(objs[int(li)])
		var t2 := _opt2_pk_hit(e[0], e[1], from, dir, best_t)
		if t2 >= 0.0:
			best_t = t2
			best = int(li)
	for bi in _opt2_pk_big:
		if _opt2_pk_seen[int(bi)] == _opt2_pk_gen:
			continue
		_opt2_pk_seen[int(bi)] = _opt2_pk_gen
		var t3 := _opt2_pk_hit(_opt2_pk_xf[int(bi)], _opt2_pk_box[int(bi)], from, dir, best_t)
		if t3 >= 0.0:
			best_t = t3
			best = int(bi)
	var cs := OPT2_PICK_CELL
	var c := [0, 0, 0]
	var st := [0, 0, 0]
	var tm := [INF, INF, INF]
	var td := [INF, INF, INF]
	for a in range(3):
		c[a] = floori(from[a] / cs)
		var d: float = dir[a]
		if d > 0.000000001:
			st[a] = 1
			tm[a] = ((c[a] + 1) * cs - from[a]) / d
			td[a] = cs / d
		elif d < -0.000000001:
			st[a] = -1
			tm[a] = (c[a] * cs - from[a]) / d
			td[a] = -cs / d
	var guard := 0
	while guard < 256:
		guard += 1
		var lst = _opt2_pk_cells.get(Vector3i(c[0], c[1], c[2]))
		if lst != null:
			for i in (lst as Array):
				if _opt2_pk_seen[int(i)] == _opt2_pk_gen:
					continue
				_opt2_pk_seen[int(i)] = _opt2_pk_gen
				var t := _opt2_pk_hit(_opt2_pk_xf[int(i)], _opt2_pk_box[int(i)], from, dir, best_t)
				if t >= 0.0:
					best_t = t
					best = int(i)
		var ax := 0
		if tm[1] < tm[ax]:
			ax = 1
		if tm[2] < tm[ax]:
			ax = 2
		if tm[ax] > best_t:
			break
		c[ax] += st[ax]
		tm[ax] += td[ax]
	if best < 0:
		return -2 if _opt2_pk_odd.size() > 0 else -1
	if not _opt2_pk_live.has(best) and _opt2_pk_moved(best):
		_opt2_pk_sig = []
		return -2
	return best

func _opt2_ray_idx() -> int:
	if not _opt2_pk_ok():
		return -2
	Opt2Prof.b("ray.pick")
	var res := _opt2_pk_cast(_cam.project_ray_origin(_mpos()), _cam.project_ray_normal(_mpos()), REACH)
	Opt2Prof.e("ray.pick")
	return res

func _opt2_ray_resolve() -> int:
	var i := _opt2_ray_idx()
	if i != -2:
		return i
	var r := _ray()
	if r.is_empty():
		return -1
	return _opt_idx_of_ray(r)

func _opt2_node_of(i: int) -> Node:
	if i < 0 or i >= _nodes.size():
		return null
	return _opt_thaw(i)

func _opt_thaw(i: int) -> Node3D:
	if i < 0 or i >= _nodes.size():
		return null
	if _nodes[i] != null:
		return _nodes[i] as Node3D
	Opt2Prof.b("freeze.thaw")
	var n := _opt_spawn_at(i)
	var fr = _frozen.get(i)
	if fr != null:
		IO.opt_chunk_set_live(fr["chunk"], int(fr["shape_idx"]), false)
	Opt2Prof.e("freeze.thaw")
	return n

func _opt_refreeze(i: int) -> bool:
	Opt2Prof.b("freeze.refreeze")
	var ok := _opt2_refreeze_do(i)
	Opt2Prof.e("freeze.refreeze")
	return ok

func _opt2_refreeze_do(i: int) -> bool:
	var n = _nodes[i]
	var fr = _frozen.get(i)
	if n == null or fr == null:
		return false
	var o: Dictionary = (_data["objects"] as Array)[i]
	if bool(o.get("hid", false)):
		return false
	if not IO.opt_chunk_refresh(fr["chunk"], int(fr["shape_idx"]), o):
		return false
	if str(fr.get("kind", "mm")) == "rid":
		var rch: Dictionary = fr["chunk"]
		var rbd: RID = rch["body"]
		if rbd.is_valid():
			for si in range(int(rch["nsh"])):
				_frozen_by_shape[Vector2i(int(rbd.get_id()), si)] = i
	_node_idx.erase(n)
	if _del_hover == n:
		_del_hover = null
	_nodes[i] = null
	(n as Node).queue_free()
	return true

func _opt_refreeze_later(n) -> void:
	if _frozen.is_empty() or not is_instance_valid(n):
		return
	if not _frozen.has(_node_idx.get(n, -1)):
		return
	_opt_rf_queue.append(n)
	if not _opt_rf_sched:
		_opt_rf_sched = true
		get_tree().create_timer(0.3).timeout.connect(_opt_refreeze_flush)

func _opt_refreeze_flush() -> void:
	_opt_rf_sched = false
	if _opt_rf_queue.is_empty():
		return
	if Time.get_ticks_msec() - _opt_bs_t < 400:
		_opt_rf_sched = true
		get_tree().create_timer(0.3).timeout.connect(_opt_refreeze_flush)
		return
	var selset := {}
	for s in _selected:
		selset[s] = true
	var t0 := Time.get_ticks_usec()
	while not _opt_rf_queue.is_empty() and Time.get_ticks_usec() - t0 < 6000:
		var n = _opt_rf_queue.pop_back()
		if not is_instance_valid(n) or selset.has(n):
			continue
		var i: int = _node_idx.get(n, -1)
		if i >= 0:
			_opt_refreeze(i)
	if not _opt_rf_queue.is_empty():
		_opt_rf_sched = true
		get_tree().create_timer(0.05).timeout.connect(_opt_refreeze_flush)

func _opt_frozen_drop(i: int) -> void:
	if not _frozen.has(i):
		return
	var fr: Dictionary = _frozen[i]
	IO.opt_chunk_set_live(fr["chunk"], int(fr["shape_idx"]), false)
	if str(fr.get("kind", "mm")) == "rid":
		var dch: Dictionary = fr["chunk"]
		var dbd: RID = dch["body"]
		for si in range(int(dch["nsh"])):
			_frozen_by_shape.erase(Vector2i(int(dbd.get_id()), si))
		IO.opt2_rid_free(dch)
	_frozen.erase(i)

func _opt_remap_frozen(gone: Dictionary) -> void:
	if _frozen.is_empty():
		return
	var gl: Array = gone.keys()
	gl.sort()
	var nf := {}
	for k in _frozen:
		var ki := int(k)
		if gone.has(ki):
			var fg: Dictionary = _frozen[k]
			if str(fg.get("kind", "mm")) == "rid":
				IO.opt2_rid_free(fg["chunk"])
			continue
		nf[ki - gl.bsearch(ki)] = _frozen[k]
	var ns := {}
	for key in _frozen_by_shape:
		var v := int(_frozen_by_shape[key])
		if gone.has(v):
			continue
		ns[key] = v - gl.bsearch(v)
	_frozen = nf
	_frozen_by_shape = ns

func _opt_shift_frozen(p: int, oe: int, delta: int) -> void:
	if _frozen.is_empty():
		return
	var nf := {}
	for k in _frozen:
		var ki := int(k)
		if ki < p:
			nf[ki] = _frozen[k]
		elif ki >= oe:
			nf[ki + delta] = _frozen[k]
	var ns := {}
	for key in _frozen_by_shape:
		var v := int(_frozen_by_shape[key])
		if v < p:
			ns[key] = v
		elif v >= oe:
			ns[key] = v + delta
	_frozen = nf
	_frozen_by_shape = ns

func _opt_apply_diff(old: Array, objs: Array) -> bool:
	var no := old.size()
	var nn := objs.size()
	if no == 0 or nn == 0 or _nodes.size() != no:
		return false
	if no == nn:
		var ch: Array = []
		for i in range(nn):
			if not (old[i] == objs[i]):
				ch.append(i)
				if ch.size() > 400:
					return false
		_clear_sel()
		_data["objects"] = objs
		for c in ch:
			var n = _nodes[c]
			if n != null:
				_node_idx.erase(n)
				(n as Node).queue_free()
				_nodes[c] = null
			if _frozen.has(c):
				var fr: Dictionary = _frozen[c]
				IO.opt_chunk_set_live(fr["chunk"], int(fr["shape_idx"]), false)
			_opt_refreeze_later(_opt_spawn_at(c))
		_mark_dirty()
		_refresh_layers()
		return true
	var lim := mini(no, nn)
	var p := 0
	while p < lim and old[p] == objs[p]:
		p += 1
	var s := 0
	while s < lim - p and old[no - 1 - s] == objs[nn - 1 - s]:
		s += 1
	var oe := no - s
	var ne := nn - s
	if (oe - p) + (ne - p) > 400:
		return false
	_clear_sel()
	for i in range(p, oe):
		var n2 = _nodes[i]
		if n2 != null:
			_node_idx.erase(n2)
			(n2 as Node).queue_free()
		_opt_frozen_drop(i)
	var mid: Array = []
	mid.resize(ne - p)
	_nodes = _nodes.slice(0, p) + mid + _nodes.slice(oe)
	_opt_shift_frozen(p, oe, ne - oe)
	_data["objects"] = objs
	for j in range(ne, _nodes.size()):
		var nj = _nodes[j]
		if nj != null:
			_node_idx[nj] = j
	for k in range(p, ne):
		_opt_spawn_at(k)
	_mark_dirty()
	_refresh_layers()
	return true


var _sel_overlay_mat: ShaderMaterial = null
var _obj_lum_cache: Dictionary = {}
var _sel_target_lum: float = 0.0
var _sel_current_lum: float = 0.0
var _sel_lum_dirty: bool = false
var _sel_lum_last_calc_ms: int = 0

func _invalidate_obj_lum(n: Node) -> void:
	if is_instance_valid(n):
		var nid := n.get_instance_id()
		if _obj_lum_cache.has(nid):
			(_obj_lum_cache[nid] as Dictionary)["dirty"] = true
		if _selected.has(n):
			_request_recalc_sel_luminance(false)

func _calc_node_luminance(n: Node) -> Dictionary:
	if not is_instance_valid(n):
		return {"lum": 0.5, "weight": 1.0}
	var i: int = _node_idx.get(n, -1)
	if i < 0 or i >= (_data["objects"] as Array).size():
		if n.get_child_count() > 0 and n.get_child(0) is MeshInstance3D:
			var mi := n.get_child(0) as MeshInstance3D
			if mi.material_override is StandardMaterial3D:
				var m := mi.material_override as StandardMaterial3D
				return {"lum": m.albedo_color.get_luminance(), "weight": 64.0}
		return {"lum": 0.5, "weight": 64.0}
	
	var o: Dictionary = _data["objects"][i]
	var o_type := str(o.get("type", "block"))
	
	if o_type == "baked" and o.get("parts") is Array and not (o["parts"] as Array).is_empty():
		var b_weight := 0.0
		var b_lum := 0.0
		for p in o["parts"]:
			if p is Dictionary:
				var pd := p as Dictionary
				var p_col = IO.to_color(pd.get("color", Color.WHITE))
				var p_s: Vector3 = IO.vec3(pd.get("scale"), Vector3.ONE)
				var p_w: float = maxf(1.0, 2.0 * (p_s.x * p_s.y + p_s.x * p_s.z + p_s.y * p_s.z) * 64.0)
				b_lum += p_col.get_luminance() * p_w
				b_weight += p_w
		if b_weight > 0.0:
			return {"lum": b_lum / b_weight, "weight": b_weight}
	
	var base_col = IO.to_color(o.get("color", Color.WHITE))
	var base_lum: float = base_col.get_luminance()
	var s: Vector3 = IO.vec3(o.get("scale"), Vector3.ONE)
	var area: float = 2.0 * (s.x * s.y + s.x * s.z + s.y * s.z)
	var base_weight: float = maxf(16.0, area * 64.0)
	
	var paint_b64_lum: String = IO.get_paint_b64(o)
	if not paint_b64_lum.is_empty():
		var img: Image = IO.get_cached_paint_image(paint_b64_lum)
		if img != null:
			var w := img.get_width()
			var h := img.get_height()
			var total_px := w * h
			var step := maxi(1, total_px / 256)
			var sum_lum := 0.0
			var samples := 0
			var idx := 0
			while idx < total_px:
				var px := idx % w
				var py := idx / w
				var c := img.get_pixel(px, py)
				if c.a > 0.02:
					sum_lum += c.get_luminance()
				else:
					sum_lum += base_lum
				samples += 1
				idx += step
			var avg_lum: float = sum_lum / float(maxi(1, samples))
			var p_weight: float = maxf(base_weight, float(total_px))
			return {"lum": avg_lum, "weight": p_weight}
	
	return {"lum": base_lum, "weight": base_weight}

func _get_obj_luminance_cached(n: Node) -> Dictionary:
	if not is_instance_valid(n):
		return {"lum": 0.5, "weight": 1.0}
	var nid: int = n.get_instance_id()
	var i: int = _node_idx.get(n, -1)
	var o: Dictionary = _data["objects"][i] if (i >= 0 and i < (_data["objects"] as Array).size()) else {}
	var col_raw = o.get("color")
	var paint_raw: String = IO.get_paint_b64(o)
	var paint_h := 0
	if not paint_raw.is_empty():
		paint_h = paint_raw.length() ^ (hash(paint_raw.left(64)) * 31) ^ (hash(paint_raw.right(64)) * 17)
	var cur_hash: int = hash(col_raw) ^ paint_h
	
	if _obj_lum_cache.has(nid):
		var entry: Dictionary = _obj_lum_cache[nid]
		if int(entry.get("hash", 0)) == cur_hash and not bool(entry.get("dirty", false)):
			return entry
	
	var res := _calc_node_luminance(n)
	res["hash"] = cur_hash
	res["dirty"] = false
	_obj_lum_cache[nid] = res
	return res

func _request_recalc_sel_luminance(immediate: bool = false) -> void:
	_sel_lum_dirty = true
	var now := Time.get_ticks_msec()
	if immediate or (now - _sel_lum_last_calc_ms >= 200):
		_recalc_selection_luminance()

func _recalc_selection_luminance() -> void:
	_sel_lum_dirty = false
	_sel_lum_last_calc_ms = Time.get_ticks_msec()
	if _selected.is_empty():
		_sel_target_lum = 0.0
		return
	var total_w := 0.0
	var total_lum_w := 0.0
	for n in _selected:
		if is_instance_valid(n):
			var data := _get_obj_luminance_cached(n)
			var w: float = maxf(float(data.get("weight", 1.0)), 1.0)
			var l: float = clampf(float(data.get("lum", 0.5)), 0.0, 1.0)
			total_lum_w += l * w
			total_w += w
	if total_w > 0.0:
		_sel_target_lum = clampf(total_lum_w / total_w, 0.0, 1.0)
	else:
		_sel_target_lum = 0.5

func _sel_lum_process(delta: float) -> void:
	if _sel_lum_dirty:
		var now := Time.get_ticks_msec()
		if now - _sel_lum_last_calc_ms >= 200:
			_recalc_selection_luminance()
	if absf(_sel_current_lum - _sel_target_lum) > 0.001:
		_sel_current_lum = move_toward(_sel_current_lum, _sel_target_lum, delta * 3.5)
		if _sel_overlay_mat != null:
			_sel_overlay_mat.set_shader_parameter("target_luminance", _sel_current_lum)

func _get_sel_overlay_mat() -> ShaderMaterial:
	if _sel_overlay_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;

uniform float target_luminance : hint_range(0.0, 1.0) = 0.0;
uniform float adapt_threshold_low : hint_range(0.0, 1.0) = 0.25;
uniform float adapt_threshold_high : hint_range(0.0, 1.0) = 0.70;
uniform float adapt_strength : hint_range(0.0, 2.0) = 1.0;

uniform vec4 sel_color : source_color = vec4(1.0, 0.85, 0.2, 1.0);
uniform float brightness : hint_range(0.0, 3.0) = 0.85;
uniform float base_glow : hint_range(0.0, 1.0) = 0.16;
uniform float flow_speed : hint_range(0.0, 2.0) = 0.55;
uniform float pattern_scale : hint_range(0.05, 5.0) = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_norm;

vec3 fluid_current3(vec3 p, float t) {
	return vec3(
		sin(p.y * 1.35 + p.z * 0.75 + t * 0.72) * 0.52 + cos(p.x * 1.10 - p.z * 0.65 - t * 0.54) * 0.48,
		cos(p.z * 1.42 + p.x * 0.70 + t * 0.61) * 0.52 + sin(p.y * 1.25 - p.x * 0.60 - t * 0.81) * 0.48,
		sin(p.x * 1.30 + p.y * 0.80 - t * 0.67) * 0.52 + cos(p.z * 1.18 + p.y * 0.55 + t * 0.76) * 0.48
	);
}

vec3 sample_plasma(float t, vec3 c0, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	t = clamp(t, 0.0, 1.0);
	if (t < 0.28) {
		return mix(c0, c1, smoothstep(0.0, 0.28, t));
	} else if (t < 0.58) {
		return mix(c1, c2, smoothstep(0.28, 0.58, t));
	} else if (t < 0.82) {
		return mix(c2, c3, smoothstep(0.58, 0.82, t));
	}
	return mix(c3, c4, smoothstep(0.82, 1.0, t));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = MODEL_NORMAL_MATRIX * NORMAL;
	float wn_len = length(wn);
	v_world_norm = (wn_len > 1e-5) ? (wn / wn_len) : vec3(0.0, 1.0, 0.0);
}

void fragment() {
	// 3D-версия плазменного шейдера зоны: идентичные завихрения и каустики без швов/растяжений на любых формах.
	float t = TIME * flow_speed;
	vec3 p1 = v_world_pos * (pattern_scale * 0.85);
	vec3 q1 = fluid_current3(p1, t * 0.80);
	vec3 p2 = (p1 + q1 * 1.15).yzx;
	vec3 q2 = fluid_current3(p2 * 1.25, t * 1.05 + 1.4);
	vec3 p3 = (p2 + q2 * 0.95).zxy;

	float ph1 = p3.x * 2.1 + p3.y * 1.6 + t * 1.15;
	float ph2 = p3.y * 2.2 - p3.z * 1.7 - t * 0.95;
	float ph3 = (q1.x + q2.y + q1.z) * 2.6 + t * 1.35;

	float fw1 = fwidth(ph1);
	float fw2 = fwidth(ph2);
	float fw3 = fwidth(ph3);

	float h1 = sin(ph1) * exp(-0.14 * fw1 * fw1) * 0.5 + 0.5;
	float h2 = cos(ph2) * exp(-0.14 * fw2 * fw2) * 0.5 + 0.5;
	float h3 = sin(ph3) * exp(-0.14 * fw3 * fw3) * 0.5 + 0.5;
	float fluid_val = h1 * 0.46 + h2 * 0.36 + h3 * 0.18;

	float ca_ph = p3.x * 3.0 + q2.x * 2.0 + t * 0.9;
	float cb_ph = p3.y * 3.0 + q1.y * 2.0 - t * 0.9;
	float fwa = fwidth(ca_ph);
	float fwb = fwidth(cb_ph);
	float caust_a = sin(ca_ph) * exp(-0.14 * fwa * fwa);
	float caust_b = cos(cb_ph) * exp(-0.14 * fwb * fwb);
	float caustics = pow(clamp(caust_a * caust_b * 0.5 + 0.5, 0.0, 1.0), 2.2) * 0.35;

	float plasma_intensity = clamp(fluid_val * 0.82 + caustics, 0.0, 1.0);

	float lum_factor = clamp(smoothstep(adapt_threshold_low, adapt_threshold_high, target_luminance) * adapt_strength, 0.0, 1.0);
	vec3 sc = sel_color.rgb;
	vec3 c0 = mix(sc * 0.24, sc * 0.16, lum_factor);
	vec3 c1 = mix(sc * 0.48, sc * 0.34, lum_factor);
	vec3 c2 = mix(sc * 0.85, sc * 0.65, lum_factor);
	vec3 c3 = mix(mix(sc, vec3(1.0), 0.28), mix(sc, vec3(1.0), 0.12), lum_factor);
	vec3 c4 = mix(mix(sc, vec3(1.0), 0.72), mix(sc, vec3(1.0), 0.40), lum_factor);

	vec3 plasma_col = sample_plasma(plasma_intensity, c0, c1, c2, c3, c4);
	float facet = dot(v_world_norm, normalize(vec3(0.4, 0.85, 0.35))) * 0.06;
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.6);

	// brightness усиливает именно яркость/свечение плазмы, а прозрачность держит в комфортном диапазоне
	float glow_boost = (0.75 + brightness * 0.75) * mix(1.05, 0.90, lum_factor);
	float op_scale = mix(0.65, 1.12, clamp(brightness * 0.35, 0.0, 1.0));
	float a_base = mix(base_glow, base_glow * 1.25, lum_factor);
	float alpha = clamp((a_base + plasma_intensity * 0.30 + fresnel * 0.28) * op_scale, 0.08, 0.78);

	ALBEDO = clamp(plasma_col * glow_boost + sc * facet, vec3(0.0), vec3(4.0));
	ALPHA = alpha;
}
"""
		_sel_overlay_mat = ShaderMaterial.new()
		_sel_overlay_mat.shader = sh
		_sel_overlay_mat.set_shader_parameter("target_luminance", _sel_current_lum)
		_update_sel_overlay_params()
	return _sel_overlay_mat

func _update_sel_overlay_params() -> void:
	if _sel_overlay_mat != null:
		var br: float = clampf(0.35 + _sel_glow * 1.6, 0.1, 3.0)
		_sel_overlay_mat.set_shader_parameter("brightness", br)
		_sel_overlay_mat.set_shader_parameter("sel_color", _sel_glow_col)
		_sel_overlay_mat.set_shader_parameter("pattern_scale", clampf(_sel_glow_scale, 0.05, 5.0))
	for b in _layer_sel_btns:
		if is_instance_valid(b) and b.has_meta("sb"):
			var sb: Variant = b.get_meta("sb")
			if sb is StyleBoxFlat:
				(sb as StyleBoxFlat).border_color = _sel_glow_col

func _set_sel_overlay_recursive(node: Node, ov: ShaderMaterial, is_duel_zone_marker: bool, on: bool) -> void:
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		if node.name != "cutter_wireframe":
			(node as GeometryInstance3D).material_overlay = ov
			if is_duel_zone_marker and node is MeshInstance3D and (node as MeshInstance3D).material_override is StandardMaterial3D:
				var dz_mat := (node as MeshInstance3D).material_override as StandardMaterial3D
				dz_mat.albedo_color = Color(0.35, 0.85, 1.0, 0.45) if on else Color(0.10, 0.35, 0.95, 0.24)
	for ch in node.get_children():
		_set_sel_overlay_recursive(ch, ov, is_duel_zone_marker, on)

func _mark_sel(n: Node, on: bool) -> void:
	if not is_instance_valid(n):
		return
	if _is_bounds_node(n):
		n.set_meta("bounds_selected", on)
		var wf := n.get_node_or_null("Wireframe") as MeshInstance3D
		if wf != null and wf.material_override is ShaderMaterial:
			var sm := wf.material_override as ShaderMaterial
			sm.set_shader_parameter("core_color", Color(1.0, 0.88, 0.12, 1.0) if on else Color(0.12, 0.78, 1.0, 0.96))
			sm.set_shader_parameter("half_width_px", 3.2 if on else 2.4)
		var sh_mi := n.get_node_or_null("ShellPreview") as MeshInstance3D
		if sh_mi != null and sh_mi.material_override is StandardMaterial3D:
			(sh_mi.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.88, 0.12, 0.085) if on else Color(0.12, 0.78, 1.0, 0.04)
		return
	if _cut_mode and n == _cut_node:
		return
	var ov: ShaderMaterial = _get_sel_overlay_mat() if on else null
	var is_duel_zone_marker: bool = (n.name == "DuelMarker_duel_zone_box")
	_set_sel_overlay_recursive(n, ov, is_duel_zone_marker, on)
	_request_recalc_sel_luminance(false)

func _update_bake_suggestion() -> void:
	if _opt_suggest_btn == null:
		return
	var bakeable_cnt := 0
	var total_parts := 0
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i >= 0 and i < (_data["objects"] as Array).size():
			var o: Dictionary = _data["objects"][i]
			var ot := str(o.get("type", ""))
			if ot != "drone" and ot != "spawn" and ot != "light" and ot != "text":
				bakeable_cnt += 1
				if ot == "baked":
					var parr = o.get("parts", [])
					total_parts += parr.size() if parr is Array else 1
				elif _opt2_is_inst(o):
					_opt2_parts_ensure()
					var ex := PartLib.expand(str(o.get("part", "")))
					total_parts += ex.size() if not ex.is_empty() else 1
				else:
					total_parts += 1
	if bakeable_cnt >= 2 and (bakeable_cnt >= 15 or total_parts >= 15):
		_opt_suggest_btn.visible = true
		_opt_suggest_btn.text = I18nScript.t("Bake (%d) for +FPS") % bakeable_cnt
		UIIcons.set_button_icon(_opt_suggest_btn, "bulb", 14)
		if total_parts > bakeable_cnt:
			_opt_suggest_btn.tooltip_text = I18nScript.t("Selected %d objects (%d parts total). Click to bake them into a single mesh (Ctrl+B) and relieve the GPU.") % [bakeable_cnt, total_parts]
		else:
			_opt_suggest_btn.tooltip_text = I18nScript.t("Selected %d separate parts. Click to bake them into a single mesh (Ctrl+B) and relieve the GPU.") % bakeable_cnt
	else:
		_opt_suggest_btn.visible = false

func _apply_objs_batch() -> void:
	var batch := 200
	while batch > 0 and not _apply_objs_pending.is_empty():
		var k: int = int(_apply_objs_pending.pop_front())
		if k >= 0 and k < _nodes.size() and _nodes[k] == null and not _frozen.has(k):
			_opt_spawn_at(k)
		batch -= 1
	if not _apply_objs_pending.is_empty():
		call_deferred("_apply_objs_batch")

func _apply_objects(objs: Array) -> void:
	_apply_objs_pending = []
	if _opt_apply_diff(_data["objects"] as Array, objs):
		return
	_selected.clear()
	_sel_target_lum = 0.0
	_sel_lum_dirty = false
	_opt_rf_queue.clear()
	for n in _nodes:
		if n != null:
			(n as Node).queue_free()
	_nodes.clear()
	_node_idx.clear()
	_data["objects"] = objs
	_nodes.resize(objs.size())
	_opt_freeze_all(objs)
	_mark_dirty()
	_refresh_layers()
	var pend: Array = []
	for i in range(objs.size()):
		if not _frozen.has(i):
			pend.append(i)
	_apply_objs_pending = pend
	_apply_objs_batch()

func _apply_snap(s: Dictionary) -> void:
	_data["groups"] = s["g"]
	if s.has("b") and s["b"] is Dictionary:
		_data["bounds"] = (s["b"] as Dictionary).duplicate(true)
		_apply_bounds_data_live(true)
	if s.has("d") and s["d"] is Array:
		var d_arr: Array = (s["d"] as Array).duplicate(true)
		if d_arr.is_empty():
			_data.erase("decals")
		else:
			_data["decals"] = d_arr
		_rebuild_editor_decals()
	_apply_objects(s["o"])

func _snap_state() -> Dictionary:
	var objs: Array = []
	for x in (_data["objects"] as Array):
		var xd: Dictionary = x
		if bool(xd.get("cutter", false)):
			continue
		objs.append(_fast_dup_obj(xd))
	var d_copy: Array = (_data["decals"] as Array).duplicate(true) if _data.get("decals") is Array else []
	return {"o": objs, "g": (_data["groups"] as Dictionary).duplicate(true), "b": IO.get_bounds(_data).duplicate(true), "d": d_copy}

func _redo_step() -> void:
	_opt2_ju_settle()
	if _redo.is_empty():
		return
	Opt2Prof.b("undo.step")
	var st: Dictionary = _redo.pop_back()
	_undo.append(st)
	_undo_names.append(_redo_names.pop_back())
	_opt2_step_apply(st, false)
	_opt2_undo_trim()
	Opt2Prof.e("undo.step")
	if not _opt2_hist_mute:
		_refresh_history()
	if has_method("_sync_pattern_panel_after_undo"):
		call_deferred("_sync_pattern_panel_after_undo")

func _undo_step() -> void:
	_opt2_ju_settle()
	if _undo.is_empty():
		return
	Opt2Prof.b("undo.step")
	var st: Dictionary = _undo.pop_back()
	_redo.append(st)
	_redo_names.append(_undo_names.pop_back())
	_opt2_step_apply(st, true)
	Opt2Prof.e("undo.step")
	if not _opt2_hist_mute:
		_refresh_history()
	if has_method("_sync_pattern_panel_after_undo"):
		call_deferred("_sync_pattern_panel_after_undo")

func _push_undo(label: String = "") -> void:
	if label.is_empty():
		label = I18nScript.t("Change")
	if _opt2_ju_group > 0:
		return
	if not _opt2_ju_defer.is_empty():
		var di: Array = _opt2_ju_defer
		_opt2_ju_defer = []
		_opt2_ju_lbl = label
		_opt2_undo_begin(di)
		return
	if not _opt2_ju.is_empty():
		_opt2_undo_commit(_opt2_ju_lbl)
	var n: int = (_data["objects"] as Array).size()
	if n > OPT2_UNDO_SNAP_MAX:
		_undo.clear()
		_undo_names.clear()
		_redo.clear()
		_redo_names.clear()
		_refresh_history()
		return
	_undo.append({"x": _snap_state(), "c": n})
	_undo_names.append(label)
	_redo.clear()
	_redo_names.clear()
	_opt2_undo_trim()
	_refresh_history()

func _undo_cap() -> int:
	var tot := 0
	var k := 0
	var i := _undo.size() - 1
	while i >= 0 and k < UNDO_MAX:
		tot += int((_undo[i] as Dictionary).get("c", 1))
		if tot > OPT2_UNDO_BUDGET and k > 0:
			break
		k += 1
		i -= 1
	return maxi(k, 1)

func _opt2_undo_trim() -> void:
	var cap := _undo_cap()
	while _undo.size() > cap:
		_undo.pop_front()
		_undo_names.pop_front()

func _opt2_w(o: Dictionary) -> int:
	var w := 1
	var v = o.get("v")
	if v is Array or v is PackedVector3Array or v is PackedFloat32Array:
		w += v.size() >> 8
	var pr = o.get("parts")
	if pr is Array:
		w += pr.size()
	var p_b64 := IO.get_paint_b64(o)
	if not p_b64.is_empty():
		w += 4 + (p_b64.length() >> 12)
	return w

func _opt2_copy(xd: Dictionary) -> Dictionary:
	return _fast_dup_obj(xd)

func _opt2_ju_open() -> Dictionary:
	if _opt2_ju.is_empty():
		var d_copy: Array = (_data["decals"] as Array).duplicate(true) if _data.get("decals") is Array else []
		_opt2_ju = {"pend": {}, "ops": [], "n": (_data["objects"] as Array).size(), "g": (_data["groups"] as Dictionary).duplicate(true), "b": IO.get_bounds(_data).duplicate(true), "d": d_copy, "c": 0}
	return _opt2_ju

func _opt2_undo_begin(idxs: Array) -> void:
	Opt2Prof.b("undo.begin")
	var ju := _opt2_ju_open()
	if not ju.has("snap"):
		var objs: Array = _data["objects"]
		if objs.size() != int(ju["n"]):
			_opt2_ju_flush()
		var pend: Dictionary = ju["pend"]
		var lim := int(ju["n"])
		for k in idxs:
			var i := int(k)
			if i >= 0 and i < lim and not pend.has(i):
				pend[i] = _opt2_copy(objs[i])
	Opt2Prof.e("undo.begin")

func _opt2_undo_defer(idxs: Array) -> void:
	if not _opt2_ju.is_empty() and _opt2_ju_group == 0:
		_opt2_undo_commit(_opt2_ju_lbl)
	_opt2_ju_defer = idxs

func _opt2_ju_flush() -> void:
	if _opt2_ju.is_empty() or _opt2_ju.has("snap"):
		return
	var objs: Array = _data["objects"]
	var ops: Array = _opt2_ju["ops"]
	var pend: Dictionary = _opt2_ju["pend"]
	var cost := int(_opt2_ju["c"])
	if not pend.is_empty():
		var ch: Array = []
		for k in pend:
			if int(k) < objs.size() and not (pend[k] == objs[int(k)]):
				ch.append(int(k))
		ch.sort()
		var s := 0
		while s < ch.size():
			var e := s
			while e + 1 < ch.size() and int(ch[e + 1]) == int(ch[e]) + 1:
				e += 1
			var a: Array = []
			for q in range(s, e + 1):
				var cp: Dictionary = pend[ch[q]]
				a.append(cp)
				cost += _opt2_w(cp)
			ops.append({"k": "r", "p": int(ch[s]), "a": a})
			s = e + 1
		pend.clear()
	var n0 := int(_opt2_ju["n"])
	if objs.size() > n0:
		var ix: Array = []
		for j in range(n0, objs.size()):
			ix.append(j)
		ops.append({"k": "s", "ix": ix, "o": [], "in": true})
		cost += ix.size()
		_opt2_ju["n"] = objs.size()
	_opt2_ju["c"] = cost

func _opt2_ju_rec_del(ix: Array) -> void:
	_opt2_ju_flush()
	var objs: Array = _data["objects"]
	var ks: Array = []
	var held: Array = []
	var cost := int(_opt2_ju["c"])
	for k in ix:
		var i := int(k)
		if i >= 0 and i < objs.size():
			ks.append(i)
			held.append(objs[i])
			cost += _opt2_w(objs[i])
	if ks.is_empty():
		return
	(_opt2_ju["ops"] as Array).append({"k": "s", "ix": ks, "o": held, "in": false})
	_opt2_ju["c"] = cost
	_opt2_ju["n"] = objs.size() - ks.size()

func _opt2_undo_commit(label: String) -> void:
	if _opt2_ju_group > 0:
		_opt2_ju_flush()
		return
	_opt2_ju_defer = []
	if _opt2_ju.is_empty():
		return
	Opt2Prof.b("undo.commit")
	_opt2_ju_flush()
	var ju: Dictionary = _opt2_ju
	_opt2_ju = {}
	var st: Dictionary = {}
	if ju.has("snap"):
		st = {"x": ju["snap"], "c": ((ju["snap"] as Dictionary)["o"] as Array).size()}
	else:
		var same_g: bool = (ju["g"] as Dictionary) == (_data["groups"] as Dictionary)
		var cur_b: Dictionary = IO.get_bounds(_data)
		var ju_b: Dictionary = ju.get("b", {}) as Dictionary
		var same_b: bool = ju_b == cur_b
		var cur_d: Array = _data["decals"] as Array if _data.get("decals") is Array else []
		var ju_d: Array = ju.get("d", []) as Array
		var same_d: bool = ju_d == cur_d
		if (ju["ops"] as Array).is_empty() and same_g and same_b and same_d:
			Opt2Prof.e("undo.commit")
			return
		st = {"ops": ju["ops"], "c": int(ju["c"]) + 1}
		if not same_g:
			st["g"] = ju["g"]
		if not same_b:
			st["b"] = ju_b.duplicate(true)
		if not same_d:
			st["d"] = ju_d.duplicate(true)
	_undo.append(st)
	_undo_names.append(label)
	_redo.clear()
	_redo_names.clear()
	_opt2_undo_trim()
	Opt2Prof.e("undo.commit")
	if not _opt2_hist_mute:
		_refresh_history()

func _opt2_undo_group_begin(label: String) -> void:
	if _opt2_ju_group == 0:
		_opt2_ju_glabel = label
		_opt2_ju_open()
	_opt2_ju_group += 1

func _opt2_undo_group_end() -> void:
	if _opt2_ju_group == 0:
		return
	_opt2_ju_group -= 1
	if _opt2_ju_group == 0:
		_opt2_undo_commit(_opt2_ju_glabel)

func _opt2_ju_settle() -> void:
	_opt2_ju_defer = []
	if not _opt2_ju.is_empty():
		_opt2_ju_group = 0
		_opt2_undo_commit(_opt2_ju_lbl)

func _opt2_step_apply(st: Dictionary, undo: bool) -> void:
	if st.has("x"):
		var cur: Dictionary = _snap_state()
		var other: Dictionary = st["x"]
		st["x"] = cur
		_apply_snap(other)
		return
	_clear_sel()
	var ops: Array = (st["ops"] as Array).duplicate()
	if undo:
		ops.reverse()
	for op in ops:
		var objs: Array = _data["objects"]
		if str(op["k"]) == "r":
			var p: int = op["p"]
			var a: Array = op["a"]
			if p < 0 or p + a.size() > objs.size():
				continue
			for j in range(a.size()):
				var cur_o = objs[p + j]
				objs[p + j] = a[j]
				a[j] = cur_o
				_opt2_respawn(p + j)
		elif bool(op["in"]):
			var ix: Array = op["ix"]
			if ix.is_empty() or int(ix[ix.size() - 1]) >= objs.size():
				continue
			var held: Array = []
			for k in ix:
				held.append(objs[int(k)])
			op["o"] = held
			op["in"] = false
			_remove_many(ix)
		else:
			op["in"] = true
			_opt2_insert_set(op["ix"], op["o"])
	if st.has("g"):
		var gcur = _data["groups"]
		_data["groups"] = st["g"]
		st["g"] = gcur
	if st.has("b") and st["b"] is Dictionary:
		var bcur: Dictionary = IO.get_bounds(_data).duplicate(true)
		_data["bounds"] = (st["b"] as Dictionary).duplicate(true)
		st["b"] = bcur
		_apply_bounds_data_live(true)
	if st.has("d") and st["d"] is Array:
		var dcur: Array = (_data["decals"] as Array).duplicate(true) if _data.get("decals") is Array else []
		var dnext: Array = (st["d"] as Array).duplicate(true)
		if dnext.is_empty():
			_data.erase("decals")
		else:
			_data["decals"] = dnext
		st["d"] = dcur
		_rebuild_editor_decals()
	_mark_dirty()
	_refresh_layers()
	var pend: Array = []
	for i in range(_nodes.size()):
		if _nodes[i] == null and not _frozen.has(i):
			pend.append(i)
	_apply_objs_pending = pend
	_apply_objs_batch()

func _opt2_respawn(k: int) -> void:
	var n = _nodes[k]
	if n != null:
		_node_idx.erase(n)
		if _del_hover == n:
			_del_hover = null
		(n as Node).queue_free()
		_nodes[k] = null
	var fr = _frozen.get(k)
	if fr != null:
		if IO.opt_chunk_refresh(fr["chunk"], int(fr["shape_idx"]), (_data["objects"] as Array)[k]):
			return
		IO.opt_chunk_set_live(fr["chunk"], int(fr["shape_idx"]), false)
		_opt_refreeze_later(_opt_spawn_at(k))

func _opt2_insert_set(ix: Array, add: Array) -> void:
	var runs: Array = []
	var s := 0
	while s < ix.size():
		var e := s
		while e + 1 < ix.size() and int(ix[e + 1]) == int(ix[e]) + 1:
			e += 1
		runs.append([int(ix[s]), e - s + 1, s])
		s = e + 1
	var objs: Array = _data["objects"]
	if runs.size() > 32 or ix.size() > 400:
		var merged: Array = []
		var oi := 0
		var ai := 0
		for pos in range(objs.size() + ix.size()):
			if ai < ix.size() and int(ix[ai]) == pos:
				merged.append(add[ai])
				ai += 1
			elif oi < objs.size():
				merged.append(objs[oi])
				oi += 1
		_apply_objects(merged)
		return
	for r in runs:
		var p: int = r[0]
		var ln: int = r[1]
		var off: int = r[2]
		var mid: Array = []
		mid.resize(ln)
		_data["objects"] = (_data["objects"] as Array).slice(0, p) + add.slice(off, off + ln) + (_data["objects"] as Array).slice(p)
		_nodes = _nodes.slice(0, p) + mid + _nodes.slice(p)
		_opt_shift_frozen(p, p, ln)
		for j in range(p + ln, _nodes.size()):
			var nj = _nodes[j]
			if nj != null:
				_node_idx[nj] = j


func _clear_all() -> void:
	_opt2_undo_group_begin(I18nScript.t("Clear map", &"ed_undo"))
	if not _opt2_ju.has("snap"):
		var all_i: Array = []
		for i_a in range((_data["objects"] as Array).size()):
			all_i.append(i_a)
		_opt2_ju_rec_del(all_i)
	_selected.clear()
	_sel_target_lum = 0.0
	_sel_lum_dirty = false
	_apply_objs_pending = []
	_opt_rf_queue.clear()
	for n in _nodes:
		if n != null:
			(n as Node).queue_free()
	_nodes.clear()
	_node_idx.clear()
	(_data["objects"] as Array).clear()
	_data.erase("decals")
	_rebuild_editor_decals()
	_opt_freeze_all([])
	_mark_dirty()
	_opt2_undo_group_end()

func _remove_at(idx: int) -> void:
	if not _opt2_ju.is_empty() and not _opt2_ju.has("snap"):
		_opt2_ju_rec_del([idx])
	var n = _nodes[idx]
	if n != null:
		_node_idx.erase(n)
		if _del_hover == n:
			_del_hover = null
		_selected.erase(n)
		(n as Node).queue_free()
	_opt_frozen_drop(idx)
	_nodes.remove_at(idx)
	(_data["objects"] as Array).remove_at(idx)
	for j in range(idx, _nodes.size()):
		if _nodes[j] != null:
			_node_idx[_nodes[j]] = j
	_opt_remap_frozen({idx: true})
	_mark_dirty()

func _cuts_enclose(cuts: Array, ab: AABB) -> bool:
	for c in cuts:
		if (c[2] as AABB).encloses(ab):
			return true
	return false



func _sel_cutters_only() -> bool:
	return false

func _tex_apply_selected() -> void:
	if _selected.is_empty() or _sel_cutters_only():
		return
	_push_undo(I18nScript.t("Texture"))
	for n in _selected.duplicate():
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = _data["objects"][i]
		if str(o.get("type", "")) == "light":
			continue
		o["tex"] = _sel_tex
		o["gloss"] = (_sel_tex == 1)
		if IO.has_own_paint_data(o):
			if _sel_tex == 4:
				o["keep_grid"] = true
			elif _sel_tex == 0:
				o["keep_grid"] = false
		for bp in o.get("parts", []):
			(bp as Dictionary)["tex"] = _sel_tex
			(bp as Dictionary)["gloss"] = (_sel_tex == 1)
		var tty := str(o.get("type", ""))
		var use_grid_flag: bool = (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS
		if tty != "drone" and (n as Node3D).get_child_count() > 0 and ((n as Node3D).get_child(0) is MeshInstance3D):
			var tmi := (n as Node3D).get_child(0) as MeshInstance3D
			if tmi.mesh != null and tmi.material_override is ShaderMaterial:
				var sm_cur := tmi.material_override as ShaderMaterial
				if bool(sm_cur.get_meta("is_lib_tex", false)):
					var sm := sm_cur.duplicate() as ShaderMaterial
					sm.set_shader_parameter("roughness_val", 0.12 if _sel_tex == 1 else 0.82)
					sm.set_shader_parameter("metallic_val", 0.15 if _sel_tex == 1 else 0.0)
					tmi.material_override = sm
					continue
				if bool(sm_cur.get_meta("is_paint_layered", false)):
					var sm_lp := sm_cur.duplicate() as ShaderMaterial
					sm_lp.set_shader_parameter("roughness_val", 0.12 if _sel_tex == 1 else 0.82)
					sm_lp.set_shader_parameter("metallic_val", 0.15 if _sel_tex == 1 else 0.0)
					sm_lp.set_shader_parameter("base_specular", 0.85 if _sel_tex == 1 else 0.5)
					sm_lp.set_shader_parameter("paint_roughness", 0.16 if _sel_tex == 1 else 0.88)
					sm_lp.set_shader_parameter("paint_specular", 0.75 if _sel_tex == 1 else 0.12)
					tmi.material_override = sm_lp
					continue
			if tmi.mesh != null and tmi.material_override is StandardMaterial3D:
				var tmat := (tmi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
				tmi.material_override = tmat
				if tty == "baked":
					IO._tex_surface(tmat, _sel_tex, _sel_tex == 1)
					if _sel_tex == 4 and use_grid_flag:
						var vsm := IO.grid_material_vc(_sel_tex)
						IO._fit_shell(vsm, tmi.mesh.get_aabb())
						tmat.next_pass = vsm
					else:
						tmat.next_pass = null
				elif IO.has_own_paint_data(o):
					IO._apply_painted_tex(tmi, tmat, o, IO.vec3(o.get("scale"), Vector3.ONE), tty, use_grid_flag)
				else:
					IO.apply_tex(tmat, _sel_tex, IO.to_color(o.get("color")), use_grid_flag, tmi.mesh, _sel_tex == 1)
				continue
		var old := n as Node3D
		var nn: Node3D = IO.build_object(o, true, false, use_grid_flag, true)
		add_child(nn)
		_nodes[i] = nn
		_node_idx.erase(old)
		_node_idx[nn] = i
		if bool(o.get("hid", false)):
			_apply_hid(i)
		var si := _selected.find(old)
		if si >= 0:
			_selected[si] = nn
		old.queue_free()
		_mark_sel(nn, true)
	_mark_dirty()

func _apply_lib_tex_to_selected(tex_id: String, tex_scale: float = -1.0, tex_tint_val: Variant = null, push_undo_step: bool = true, tex_rand_val: Variant = null, tex_rot_val: Variant = null) -> bool:
	var clean_id: String = tex_id.strip_edges().to_lower()
	if not clean_id.is_empty() and not TextureLib.id_ok(clean_id):
		return false
	var eff_scale: float = clampf(tex_scale if tex_scale > 0.0 else _sel_tex_scale, 0.05, 10.0)
	var eff_tint: bool = bool(tex_tint_val) if tex_tint_val != null else _sel_tex_tint
	var eff_rand: bool = bool(tex_rand_val) if tex_rand_val != null else _sel_tex_random
	var raw_rot: float = float(tex_rot_val) if tex_rot_val != null else _sel_tex_rot
	var eff_rot: float = fposmod(raw_rot, 360.0)
	if eff_rot >= 359.99 or eff_rot < 0.01:
		eff_rot = 0.0
	if _selected.is_empty() or _sel_cutters_only():
		if not clean_id.is_empty():
			TextureLib.ensure_embedded(_data, clean_id)
		_sel_tex_id = clean_id
		_sel_tex_scale = eff_scale
		_sel_tex_rot = eff_rot
		_sel_tex_tint = eff_tint
		_sel_tex_random = eff_rand
		_rebuild_ghost()
		_sync_obj_tex_panel()
		return true

	var targets: Array = []
	var skipped_painted: int = 0
	if not clean_id.is_empty():
		for n_chk in _selected:
			var idx_chk: int = _node_idx.get(n_chk, -1)
			if idx_chk < 0:
				continue
			var o_chk: Dictionary = _data["objects"][idx_chk]
			var tty_chk := str(o_chk.get("type", ""))
			if tty_chk == "light" or tty_chk == "drone" or tty_chk.begins_with("duel_") or tty_chk.begins_with("gate_") or tty_chk.begins_with("sig_") or tty_chk.begins_with("pattern_") or tty_chk.begins_with("oneway_"):
				continue
			var is_painted: bool = IO.is_obj_painted(o_chk)
			var is_layered: bool = IO.is_paint_layered(o_chk)
			var already_same_override: bool = bool(o_chk.get("tex_override_paint", false)) and (IO.lib_tex_of(o_chk) == clean_id)
			if is_painted and not is_layered and not _tex_allow_override_paint and not already_same_override:
				skipped_painted += 1
				continue
			targets.append(n_chk)
		if targets.is_empty() and skipped_painted > 0:
			var msg := I18nScript.t("This object is already painted. To apply a texture over the paint/photo, enable the \"Over paint\" toggle.")
			_say(msg, 4.5)
			if _tex_lib_warn_lbl != null:
				_tex_lib_warn_lbl.text = "⚠ " + msg
				_tex_lib_warn_lbl.visible = true
			return false

	if _tex_lib_warn_lbl != null:
		_tex_lib_warn_lbl.visible = false
	if not clean_id.is_empty():
		TextureLib.ensure_embedded(_data, clean_id)
	_sel_tex_id = clean_id
	_sel_tex_scale = eff_scale
	_sel_tex_rot = eff_rot
	_sel_tex_tint = eff_tint
	_sel_tex_random = eff_rand
	if push_undo_step:
		_push_undo(I18nScript.t("Library texture") if not clean_id.is_empty() else I18nScript.t("Reset texture"))
	var use_grid_flag: bool = (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS
	var work_nodes: Array = _selected.duplicate() if clean_id.is_empty() else targets
	for n in work_nodes:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = _data["objects"][i]
		var tty := str(o.get("type", ""))
		if tty == "light" or tty == "drone" or tty.begins_with("duel_") or tty.begins_with("gate_") or tty.begins_with("sig_") or tty.begins_with("pattern_") or tty.begins_with("oneway_"):
			continue
		if clean_id.is_empty():
			o.erase("tex_id")
			o.erase("tex_scale")
			o.erase("tex_rot")
			o.erase("tex_tint")
			o.erase("tex_random")
			o.erase("tex_override_paint")
		else:
			o["tex_id"] = clean_id
			o["tex_scale"] = eff_scale
			if eff_rot > 0.01:
				o["tex_rot"] = eff_rot
			else:
				o.erase("tex_rot")
			o["tex_tint"] = eff_tint
			o["tex_random"] = eff_rand
			if IO.is_paint_layered(o):
				o.erase("tex_override_paint")
			elif IO.is_obj_painted(o):
				o["tex_override_paint"] = true
			else:
				o.erase("tex_override_paint")
		var ocol: Color = IO.to_color(o.get("color"))
		if IO.is_paint_layered(o) and IO.has_own_paint_data(o) and (n as Node3D).get_child_count() > 0 and ((n as Node3D).get_child(0) is MeshInstance3D):
			var tmi_lp := (n as Node3D).get_child(0) as MeshInstance3D
			IO.apply_painted_material_to_mesh(tmi_lp, o, IO.vec3(o.get("scale"), Vector3.ONE), tty, ocol, false, use_grid_flag, false, null, true)
			continue
		if not clean_id.is_empty() and (n as Node3D).get_child_count() > 0 and ((n as Node3D).get_child(0) is MeshInstance3D):
			var tmi := (n as Node3D).get_child(0) as MeshInstance3D
			if tmi.visible and tmi.material_override is ShaderMaterial and bool((tmi.material_override as ShaderMaterial).get_meta("is_lib_tex", false)):
				var l_tint: Color = ocol if eff_tint else Color(1.0, 1.0, 1.0, ocol.a)
				var new_smat := TextureLib.get_object_material(clean_id, l_tint, eff_scale, IO.is_gloss_of(o), clampf(float(o.get("glow", 0.0)), 0.0, 100.0), ocol.a < 0.999, tty == "carved", false, false, eff_rand, eff_rot, true)
				if new_smat != null:
					tmi.material_override = new_smat
					continue
		var old := n as Node3D
		var nn: Node3D = IO.build_object(o, true, false, use_grid_flag, true)
		add_child(nn)
		_nodes[i] = nn
		_node_idx.erase(old)
		_node_idx[nn] = i
		if bool(o.get("hid", false)):
			_apply_hid(i)
		var si := _selected.find(old)
		if si >= 0:
			_selected[si] = nn
		old.queue_free()
		_mark_sel(nn, true)
	if skipped_painted > 0:
		_say(I18nScript.t("Texture applied (%d). Skipped painted: %d — enable the \"Over paint\" toggle") % [targets.size(), skipped_painted], 4.5)
	_mark_dirty()
	_rebuild_ghost()
	_sync_obj_tex_panel()
	return true

func _tex_sync_from_sel() -> void:
	if _selected.is_empty():
		_sync_obj_tex_panel()
		return
	var found_lib_tid := ""
	var found_lib := false
	var lib_scale := 0.5
	var lib_rot := 0.0
	var lib_tint := false
	var lib_rand := true
	for n_sel in _selected:
		var idx_s: int = _node_idx.get(n_sel, -1)
		if idx_s < 0:
			continue
		var os: Dictionary = _data["objects"][idx_s]
		var ltid: String = IO.lib_tex_of(os)
		if not ltid.is_empty():
			found_lib_tid = ltid
			lib_scale = clampf(float(os.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
			lib_rot = IO.tex_rot_of(os)
			lib_tint = bool(os.get("tex_tint", false))
			lib_rand = bool(os.get("tex_random", true))
			found_lib = true
			break
	if found_lib:
		_sel_tex_id = found_lib_tid
		_sel_tex_scale = lib_scale
		_sel_tex_rot = lib_rot
		_sel_tex_tint = lib_tint
		_sel_tex_random = lib_rand
	else:
		_sel_tex_id = ""
	_sync_obj_tex_panel()
	if _tex_ob == null:
		return
	var texs := {}
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = _data["objects"][i]
		var ps: Array = o.get("parts", [])
		if ps.is_empty():
			var eff_tx := 1 if IO.is_gloss_of(o) else IO.tex_of(o)
			texs[eff_tx] = true
		else:
			for p in ps:
				var pd := p as Dictionary
				var eff_ptx := 1 if IO.is_gloss_of(pd) else IO.tex_of(pd)
				texs[eff_ptx] = true
	if texs.is_empty():
		return
	var t: int = int(texs.keys()[0]) if texs.size() == 1 else 4
	if t == _sel_tex:
		return
	_sel_tex = t
	var ui_idx := 1
	for ui_i in range(IO.UI_TEX_OPTIONS.size()):
		if int(IO.UI_TEX_OPTIONS[ui_i]["id"]) == t:
			ui_idx = ui_i
			break
	_tex_ob.select(ui_idx)
	_rebuild_ghost()

func _has_glow(n: Node) -> bool:
	var i: int = _node_idx.get(n, -1)
	return i >= 0 and float((_data["objects"][i] as Dictionary).get("glow", 0.0)) > 0.0

func _glow_restore(n: Node, m: StandardMaterial3D) -> void:
	var i: int = _node_idx.get(n, -1)
	var g := 0.0
	var gc := Color.WHITE
	if i >= 0:
		var od: Dictionary = _data["objects"][i]
		g = float(od.get("glow", 0.0))
		gc = IO.to_color(od.get("color"))
	m.emission_enabled = g > 0.0
	if g > 0.0:
		m.emission = Color(gc.r, gc.g, gc.b)
		m.emission_energy_multiplier = g * 0.16

func _emit_apply_selected() -> void:
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = _data["objects"][i]
		var ty := str(o.get("type", ""))
		if ty == "light" or ty == "drone":
			continue
		if _sel_emit > 0.0:
			o["glow"] = _sel_emit
		else:
			o.erase("glow")
		if ty == "baked":
			for bp in o.get("parts", []):
				if bp is Dictionary:
					if _sel_emit > 0.0:
						bp["glow"] = _sel_emit
					else:
						bp.erase("glow")
		if (n as Node).get_child_count() > 0 and ((n as Node).get_child(0) is MeshInstance3D):
			var mi := (n as Node).get_child(0) as MeshInstance3D
			if mi.material_override is StandardMaterial3D:
				var gm_dup := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
				_glow_restore(n, gm_dup)
				mi.material_override = gm_dup
			elif mi.material_override is ShaderMaterial:
				var sm_g := mi.material_override as ShaderMaterial
				if bool(sm_g.get_meta("is_lib_tex", false)) or bool(sm_g.get_meta("is_paint_layered", false)):
					var sm := sm_g.duplicate() as ShaderMaterial
					sm.set_shader_parameter("glow_strength", _sel_emit)
					mi.material_override = sm
		_mark_sel(n, true)
	_mark_dirty()

func _emit_sync_from_sel() -> void:
	_lt_ui_sync()
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = _data["objects"][i]
		if str(o.get("type", "")) == "light" or o.has("lt"):
			_sel_energy = float(o.get("energy", 2.0))
			_sel_range = float(o.get("range", 8.0))
			_sel_lmode = int(o.get("lmode", 0))
			_sel_focus = float(o.get("focus", 45.0))
			if _lt_mode_ob != null:
				_lt_mode_ob.select(_sel_lmode)
		if str(o.get("type", "")) != "light":
			_sel_emit = float(o.get("glow", 0.0))
		_sync_sliders()
		return


func _glass_apply_selected(on: bool, alpha: float = -1.0, push_undo_step: bool = true) -> void:
	if _selected.is_empty() or _sel_cutters_only():
		return
	var targets: Array = []
	for n in _selected:
		var idx: int = _node_idx.get(n, -1)
		if idx < 0:
			continue
		var od_chk: Dictionary = _data["objects"][idx]
		var ty_chk := str(od_chk.get("type", "block"))
		if IO.is_glass_supported_type(ty_chk):
			targets.append(n)
	if targets.is_empty():
		_say(I18nScript.t("Glass cannot be enabled for this object"), 2.0)
		return
	if push_undo_step:
		_push_undo(I18nScript.t("Glass: on") if on else I18nScript.t("Glass: off"))
	var use_grid_flag: bool = (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS
	var a_val: float = clampf(alpha if alpha > 0.0 else (_sel_color.a if _sel_color.a < 0.999 else IO.GLASS_DEFAULT_ALPHA), GLASS_A_MIN, GLASS_A_MAX)
	for n in targets:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var od: Dictionary = _data["objects"][i]
		var ty := str(od.get("type", "block"))
		var oc: Color = IO.to_color(od.get("color")) if od.has("color") else (Color.WHITE if ty == "inst" else IO.to_color(null))
		if on:
			od["glass"] = true
			od["color"] = [oc.r, oc.g, oc.b, a_val]
			if ty == "baked":
				for bp in od.get("parts", []):
					if bp is Dictionary:
						var bpd := bp as Dictionary
						var bc := IO.to_color(bpd.get("color"))
						bpd["glass"] = true
						bpd["color"] = [bc.r, bc.g, bc.b, a_val]
		else:
			od.erase("glass")
			od["color"] = [oc.r, oc.g, oc.b, 1.0]
			if ty == "baked":
				for bp in od.get("parts", []):
					if bp is Dictionary:
						var bpd := bp as Dictionary
						var bc := IO.to_color(bpd.get("color"))
						bpd.erase("glass")
						bpd["color"] = [bc.r, bc.g, bc.b, 1.0]
		var old := n as Node3D
		var nn: Node3D = IO.build_object(od, true, false, use_grid_flag, true)
		add_child(nn)
		_nodes[i] = nn
		_node_idx.erase(old)
		_node_idx[nn] = i
		if bool(od.get("hid", false)):
			_apply_hid(i)
		var si := _selected.find(old)
		if si >= 0:
			_selected[si] = nn
		old.queue_free()
		_mark_sel(nn, true)
		_invalidate_obj_lum(nn)
	_mark_dirty()
	_rebuild_ghost()

func _glass_sync_from_sel() -> void:
	if _selected.is_empty():
		_glass_sync()
		return
	for n in _selected:
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = _data["objects"][i]
		var ty := str(o.get("type", "block"))
		if not IO.is_glass_supported_type(ty):
			continue
		var is_g := IO.is_glass_of(o)
		_sel_glass = is_g
		if is_g:
			var gc := IO.glass_color_of(o)
			_sel_color = Color(_sel_color.r, _sel_color.g, _sel_color.b, clampf(gc.a, GLASS_A_MIN, GLASS_A_MAX))
		else:
			_sel_color = Color(_sel_color.r, _sel_color.g, _sel_color.b, 1.0)
		if _picker != null:
			_picker.color = _sel_color
		_glass_sync()
		return
	_glass_sync()

func _open_pixel_painter() -> void:
	var target_nodes: Array[Node] = []
	var target_objs: Array[Dictionary] = []
	var target_indices: Array = []
	var skipped_glass: int = 0
	for sel_node in _selected:
		var idx: int = _node_idx.get(sel_node, -1)
		if idx < 0:
			continue
		var obj_dict: Dictionary = _data["objects"][idx]
		var pp_ty := str(obj_dict.get("type", ""))
		if pp_ty == "light" or IO.is_freeze_spawn_type(pp_ty) or pp_ty == "duel_spawn_1" or pp_ty == "duel_spawn_2" or pp_ty == "duel_zone_box":
			continue
		var is_all_glass_obj: bool = IO.is_glass_of(obj_dict)
		if not is_all_glass_obj and pp_ty == "baked":
			is_all_glass_obj = IO._parts_all_glass(obj_dict.get("parts", []))
		elif not is_all_glass_obj and pp_ty == "inst":
			is_all_glass_obj = PartLib.is_all_glass(str(obj_dict.get("part", "")))
		if is_all_glass_obj:
			skipped_glass += 1
			continue
		target_nodes.append(sel_node)
		target_objs.append(obj_dict)
		target_indices.append(idx)
	if target_nodes.is_empty():
		if skipped_glass > 0:
			_say(I18nScript.t("Glass cannot be painted in the Paint Shop — adjust color and opacity in the right panel"), 3.5)
		else:
			_say(I18nScript.t("Select an object for the Paint Shop first"), 2.0)
		return
	if skipped_glass > 0:
		_say(I18nScript.t("Glass objects (%d) skipped — glass cannot be painted in the Paint Shop") % skipped_glass, 3.0)
	if target_nodes.size() > 8:
		_say(I18nScript.t("Too many objects (%d) for the Paint Shop. Select up to 8 objects or use the palette!") % target_nodes.size(), 3.5)
		return

	_ui_mode = UI.PAINT
	var pp := PixelPainter.new()
	_ui_layer.add_child(pp)
	_pixel_painter = pp
	pp.setup_multi(target_nodes, target_objs, _data)

	var apply_item = func(n: Node, o: Dictionary, d_res: Dictionary):
		var t_pos: int = target_objs.find(o)
		if t_pos >= 0 and t_pos < target_indices.size():
			var idx_cur: int = int(target_indices[t_pos])
			if idx_cur >= 0 and idx_cur < _nodes.size() and is_instance_valid(_nodes[idx_cur]):
				n = _nodes[idx_cur]
		var png_b64: String = str(d_res.get("png", ""))
		var paint_key: String = str(d_res.get("paint_key", "paint_png"))
		var is_box: bool = bool(d_res.get("is_box", true))
		var paint_size: Vector3 = d_res.get("paint_size", Vector3.ZERO)
		var flat_uvs: PackedFloat32Array = d_res.get("flat_uvs", PackedFloat32Array())
		var keep_grid: bool = bool(d_res.get("keep_grid", false))
		var gloss: bool = bool(d_res.get("gloss", false))
		var density: float = float(d_res.get("density", 16.0))
		if paint_key == "paint_webp":
			o["paint_webp"] = str(d_res.get("paint_webp", png_b64))
			o.erase("paint_png")
		else:
			o["paint_png"] = png_b64
			o.erase("paint_webp")
		var glow_webp: String = str(d_res.get("paint_glow_webp", ""))
		if not glow_webp.is_empty():
			o["paint_glow_webp"] = glow_webp
		else:
			o.erase("paint_glow_webp")
		_invalidate_obj_lum(n)
		o["paint_unwrapped"] = true
		o["paint_box"] = is_box
		o["paint_v"] = int(d_res.get("paint_v", 4))
		o["paint_filter"] = str(d_res.get("paint_filter", "linear"))
		o["paint_layered"] = bool(d_res.get("paint_layered", true))
		o["paint_max_dim"] = int(d_res.get("paint_max_dim", 512))
		o.erase("tex_override_paint")
		o["keep_grid"] = keep_grid
		o["gloss"] = gloss
		if density > 0.0:
			o["paint_density"] = density
		if gloss:
			o["tex"] = 1
		elif keep_grid:
			o["tex"] = 4
		else:
			o["tex"] = 0
		var s_vec := IO.vec3(o.get("scale"), Vector3.ONE)
		var o_type := str(o.get("type", "block"))
		var bsz := PixelPainter.get_box_size(o_type, s_vec)
		var target_ps := bsz if paint_size.length_squared() < 0.001 else paint_size
		o["paint_size"] = [target_ps.x, target_ps.y, target_ps.z]
		if flat_uvs.size() > 0:
			o["paint_uv"] = flat_uvs
		else:
			o.erase("paint_uv")

		var mi: MeshInstance3D = null
		if n.get_child_count() > 0 and n.get_child(0) is MeshInstance3D:
			mi = n.get_child(0) as MeshInstance3D

		if mi != null:
			if o_type == "baked":
				for ch in (n as Node).get_children():
					if ch != mi and (ch is MeshInstance3D or (ch is Node3D and not (ch is CollisionShape3D))):
						ch.queue_free()
			var applied_mat: Material = IO.apply_painted_material_to_mesh(mi, o, s_vec, o_type, IO.to_color(o.get("color")), false, (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS, false, null, true)
			if not _selected.has(n) and applied_mat is StandardMaterial3D:
				_glow_restore(n, applied_mat as StandardMaterial3D)
			elif _selected.has(n):
				_mark_sel(n, true)

	var pp_state := {"has_changes": false, "base": false, "paint": false, "decals": false}

	pp.base_materials_applied.connect(func(updates: Array, added_textures: Dictionary):
		if not pp_state["has_changes"]:
			_opt2_undo_group_begin(I18nScript.t("Paint Shop"))
		pp_state["has_changes"] = true
		pp_state["base"] = true
		_opt2_undo_begin(target_indices)
		if added_textures is Dictionary and not added_textures.is_empty():
			var tdict: Dictionary = IO.opt2_ensure_textures(_data)
			for tk in added_textures:
				var cln_rec: Dictionary = TextureLib.clean_rec(added_textures[tk])
				if not cln_rec.is_empty() and (tdict.has(str(cln_rec["id"])) or tdict.size() < TextureLib.MAX_TEXTURES):
					tdict[str(cln_rec["id"])] = cln_rec
			TextureLib.set_textures(tdict)
		var use_grid_flag: bool = (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS
		for raw_upd in updates:
			if not (raw_upd is Dictionary):
				continue
			var upd := raw_upd as Dictionary
			var o_ref = upd.get("obj")
			var t_pos: int = target_objs.find(o_ref)
			var obj_idx: int = int(target_indices[t_pos]) if (t_pos >= 0 and t_pos < target_indices.size()) else int(_node_idx.get(upd.get("node"), -1))
			if obj_idx < 0 or obj_idx >= (_data["objects"] as Array).size():
				continue
			var o: Dictionary = _data["objects"][obj_idx]
			var cur_n: Node = _nodes[obj_idx] if obj_idx < _nodes.size() else (upd.get("node") as Node)
			var clean_tid: String = str(upd.get("tex_id", "")).strip_edges().to_lower()
			if not clean_tid.is_empty() and not TextureLib.id_ok(clean_tid):
				clean_tid = ""
			if clean_tid.is_empty():
				o.erase("tex_id")
				o.erase("tex_scale")
				o.erase("tex_rot")
				o.erase("tex_tint")
				o.erase("tex_random")
				o.erase("tex_override_paint")
			else:
				TextureLib.ensure_embedded(_data, clean_tid)
				o["tex_id"] = clean_tid
				o["tex_scale"] = clampf(float(upd.get("tex_scale", TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
				var upd_rot: float = fposmod(float(upd.get("tex_rot", 0.0)), 360.0)
				if upd_rot >= 359.99 or upd_rot < 0.01:
					o.erase("tex_rot")
				else:
					o["tex_rot"] = upd_rot
				o["tex_tint"] = bool(upd.get("tex_tint", false))
				o["tex_random"] = bool(upd.get("tex_random", true))
				o.erase("tex_override_paint")
			if upd.has("color") and upd["color"] is Color:
				var c: Color = upd["color"]
				o["color"] = [c.r, c.g, c.b, c.a]
			var u_gloss: bool = bool(upd.get("gloss", false))
			var u_keep_grid: bool = bool(upd.get("keep_grid", false))
			o["gloss"] = u_gloss
			o["keep_grid"] = u_keep_grid
			if u_gloss:
				o["tex"] = 1
			elif u_keep_grid:
				o["tex"] = 4
			else:
				o["tex"] = 0
			if cur_n != null and is_instance_valid(cur_n):
				_invalidate_obj_lum(cur_n)
			if bool(upd.get("has_pending_paint", false)):
				continue
			if cur_n == null or not is_instance_valid(cur_n):
				continue
			var o_type := str(o.get("type", "block"))
			var o_scale := IO.vec3(o.get("scale"), Vector3.ONE)
			var o_col := IO.to_color(o.get("color"))
			if IO.is_paint_layered(o) and IO.has_own_paint_data(o) and cur_n.get_child_count() > 0 and cur_n.get_child(0) is MeshInstance3D:
				var mi_lp := cur_n.get_child(0) as MeshInstance3D
				IO.apply_painted_material_to_mesh(mi_lp, o, o_scale, o_type, o_col, false, use_grid_flag, false, null, true)
				continue
			var old := cur_n as Node3D
			var nn: Node3D = IO.build_object(o, true, false, use_grid_flag, true)
			add_child(nn)
			_nodes[obj_idx] = nn
			_node_idx.erase(old)
			_node_idx[nn] = obj_idx
			if bool(o.get("hid", false)):
				_apply_hid(obj_idx)
			var si := _selected.find(old)
			if si >= 0:
				_selected[si] = nn
			old.queue_free()
			_mark_sel(nn, true)
	)

	pp.multi_applied.connect(func(results: Array):
		if not pp_state["has_changes"]:
			_opt2_undo_group_begin(I18nScript.t("Paint Shop"))
		pp_state["has_changes"] = true
		pp_state["paint"] = true
		_opt2_undo_begin(target_indices)
		for res in results:
			var d_res: Dictionary = res
			apply_item.call(d_res["node"], d_res["obj"], d_res)
	)

	pp.decals_applied.connect(func(decals_arr: Array, added_textures: Dictionary):
		if not pp_state["has_changes"]:
			_opt2_undo_group_begin(I18nScript.t("Paint Shop"))
		pp_state["has_changes"] = true
		pp_state["decals"] = true
		if added_textures is Dictionary and not added_textures.is_empty():
			var tdict: Dictionary = IO.opt2_ensure_textures(_data)
			for tk in added_textures:
				var cln_rec: Dictionary = TextureLib.clean_rec(added_textures[tk])
				if not cln_rec.is_empty() and (tdict.has(str(cln_rec["id"])) or tdict.size() < TextureLib.MAX_TEXTURES):
					tdict[str(cln_rec["id"])] = cln_rec
			TextureLib.set_textures(tdict)
		var cln_decals: Array = IO.clean_decals_array(decals_arr)
		if cln_decals.is_empty():
			_data.erase("decals")
		else:
			_data["decals"] = cln_decals
		_rebuild_editor_decals()
	)

	pp.closed.connect(func():
		if pp_state["has_changes"]:
			if pp_state["decals"] and not pp_state["paint"] and not pp_state["base"]:
				_opt2_ju_glabel = I18nScript.t("Decals")
			else:
				_opt2_ju_glabel = I18nScript.t("Paint Shop")
			_opt2_undo_group_end()
			_tex_sync_from_sel()
			_mark_dirty()
		_ui_mode = UI.NONE
		_pixel_painter = null
	)

func _build_cutter_edges(m: Mesh) -> ArrayMesh:
	if m == null:
		return ArrayMesh.new()
	var f: PackedVector3Array = m.get_faces()
	var vs := PackedVector3Array()
	var is_smooth_solid: bool = (m is SphereMesh and not (m as SphereMesh).is_hemisphere) or (m is CapsuleMesh) or (m is TorusMesh)

	if not is_smooth_solid:
		var edges := {}
		for t in range(0, f.size() - 2, 3):
			var tri: Array = [f[t], f[t + 1], f[t + 2]]
			var nn_raw: Vector3 = (f[t + 1] - f[t]).cross(f[t + 2] - f[t])
			var has_nn: bool = nn_raw.length_squared() > 1e-8
			var nn: Vector3 = nn_raw.normalized() if has_nn else Vector3.ZERO
			for e in range(3):
				var p0: Vector3 = tri[e]
				var p1: Vector3 = tri[(e + 1) % 3]
				var k0 := Vector3i(roundi(p0.x * 1000.0), roundi(p0.y * 1000.0), roundi(p0.z * 1000.0))
				var k1 := Vector3i(roundi(p1.x * 1000.0), roundi(p1.y * 1000.0), roundi(p1.z * 1000.0))
				var key: String = ("%s|%s" % [k0, k1]) if k0 < k1 else ("%s|%s" % [k1, k0])
				if not edges.has(key):
					edges[key] = [p0, p1, []]
				if has_nn:
					(edges[key][2] as Array).append(nn)
		for ek in edges:
			var ns: Array = edges[ek][2]
			if ns.is_empty():
				continue
			var hard := ns.size() < 2
			if not hard:
				var n0 := ns[0] as Vector3
				for ni in range(1, ns.size()):
					if n0.dot(ns[ni] as Vector3) < 0.80:
						hard = true
						break
			if hard:
				vs.append(edges[ek][0])
				vs.append(edges[ek][1])

	# Для гладких фигур без жёстких рёбер (сфера, капсула, тор) или с одними горизонтальными торцами (цилиндр, конус, полусфера)
	# добавляем только чистые центральные сечения, без лишней сетки и без попадания в вершины регулярных мешей
	var slice_axes: Array[int] = []
	if vs.is_empty():
		slice_axes = [0, 1, 2]
	else:
		var has_non_horiz := false
		for i in range(0, vs.size(), 2):
			if absf((vs[i + 1] as Vector3).y - (vs[i] as Vector3).y) > 1e-3:
				has_non_horiz = true
				break
		if not has_non_horiz:
			slice_axes = [0, 2]

	if not slice_axes.is_empty():
		var bb: AABB = m.get_aabb()
		for ax in slice_axes:
			var span_v: float = bb.size[ax]
			if span_v < 0.02:
				continue
			var plane_val: float = bb.position[ax] + span_v * 0.5 + 1e-4
			for t in range(0, f.size() - 2, 3):
				var v0: Vector3 = f[t]
				var v1: Vector3 = f[t + 1]
				var v2: Vector3 = f[t + 2]
				var d0: float = v0[ax] - plane_val
				var d1: float = v1[ax] - plane_val
				var d2: float = v2[ax] - plane_val
				if (d0 > 0.0 and d1 > 0.0 and d2 > 0.0) or (d0 < 0.0 and d1 < 0.0 and d2 < 0.0):
					continue
				var pts: Array[Vector3] = []
				if (d0 >= 0.0) != (d1 >= 0.0) and absf(d0 - d1) > 1e-6:
					pts.append(v0.lerp(v1, clampf(d0 / (d0 - d1), 0.0, 1.0)))
				if (d1 >= 0.0) != (d2 >= 0.0) and absf(d1 - d2) > 1e-6:
					pts.append(v1.lerp(v2, clampf(d1 / (d1 - d2), 0.0, 1.0)))
				if (d2 >= 0.0) != (d0 >= 0.0) and absf(d2 - d0) > 1e-6:
					pts.append(v2.lerp(v0, clampf(d2 / (d2 - d0), 0.0, 1.0)))
				if pts.size() >= 2 and pts[0].distance_squared_to(pts[1]) > 1e-6:
					vs.append(pts[0])
					vs.append(pts[1])

	var am := ArrayMesh.new()
	if vs.size() >= 2:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vs
		am.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	return am

func _collect_cutter_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null and node.name != "cutter_wireframe":
		out.append([(node as MeshInstance3D).mesh, (node as MeshInstance3D).global_transform])
	for ch in node.get_children():
		_collect_cutter_meshes(ch, out)

static func _collect_target_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null and mi.name != "cutter_wireframe" and mi.name != "OptLod":
			out.append([mi.mesh, mi.global_transform])
	for ch in node.get_children():
		_collect_target_meshes(ch, out)

static func _is_csg_basis_unit(b: Basis) -> bool:
	return b.determinant() > 0.0 \
		and absf(b.x.length_squared() - 1.0) <= 1e-4 \
		and absf(b.y.length_squared() - 1.0) <= 1e-4 \
		and absf(b.z.length_squared() - 1.0) <= 1e-4 \
		and absf(b.x.dot(b.y)) <= 1e-4 \
		and absf(b.y.dot(b.z)) <= 1e-4 \
		and absf(b.x.dot(b.z)) <= 1e-4

static func _bake_csg_mesh_1to1(src_mesh: Mesh, world_xf: Transform3D, origin_off: Vector3) -> ArrayMesh:
	var faces := src_mesh.get_faces()
	var n := faces.size()
	if n < 3:
		return ArrayMesh.new()
	var local_xf := Transform3D(world_xf.basis, world_xf.origin - origin_off)
	var flip := local_xf.basis.determinant() < 0.0
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	out_v.resize(n)
	out_n.resize(n)
	var w := 0
	for ti in range(0, n - 2, 3):
		var a := local_xf * faces[ti]
		var b := local_xf * faces[ti + (2 if flip else 1)]
		var c := local_xf * faces[ti + (1 if flip else 2)]
		var fn := (c - a).cross(b - a)
		if fn.length_squared() <= 1e-14:
			continue
		var nn := fn.normalized()
		out_v[w] = a
		out_v[w + 1] = b
		out_v[w + 2] = c
		out_n[w] = nn
		out_n[w + 1] = nn
		out_n[w + 2] = nn
		w += 3
	if w < 3:
		return ArrayMesh.new()
	out_v.resize(w)
	out_n.resize(w)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = out_v
	arr[Mesh.ARRAY_NORMAL] = out_n
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

static func _make_csg_mesh_node(src_mesh: Mesh, world_xf: Transform3D, origin_off: Vector3, op: CSGShape3D.Operation, comb_snap: float) -> CSGMesh3D:
	var csg := CSGMesh3D.new()
	var txf := world_xf
	txf.origin -= origin_off
	if _is_csg_basis_unit(txf.basis):
		csg.mesh = src_mesh
		csg.transform = txf
	else:
		csg.mesh = _bake_csg_mesh_1to1(src_mesh, world_xf, origin_off)
		csg.transform = Transform3D.IDENTITY
	csg.operation = op
	csg.snap = comb_snap
	return csg

func _apply_cutter_material(nd: Node3D) -> void:
	# Простой дизайн как у силуэта сквозных отверстий: полупрозрачная красная заливка + жёлтый каркас
	var surf_mat := StandardMaterial3D.new()
	surf_mat.albedo_color = Color(1.0, 0.25, 0.25, 0.28)
	surf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surf_mat.no_depth_test = true
	surf_mat.render_priority = 10

	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(1.0, 0.9, 0.35, 0.95)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.no_depth_test = true
	line_mat.render_priority = 11

	var mis: Array[MeshInstance3D] = []
	var stack: Array = [nd]
	while not stack.is_empty():
		var curr = stack.pop_back()
		if curr is MeshInstance3D and curr.visible and curr.name != "cutter_wireframe" and curr.name != "OptLod":
			mis.append(curr as MeshInstance3D)
		for c in curr.get_children():
			stack.append(c)

	for mi in mis:
		mi.material_override = surf_mat
		mi.material_overlay = null
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			var em := _build_cutter_edges(mi.mesh)
			var wire := mi.get_node_or_null("cutter_wireframe") as MeshInstance3D
			if em != null and em.get_surface_count() > 0:
				if wire == null:
					wire = MeshInstance3D.new()
					wire.name = "cutter_wireframe"
					mi.add_child(wire)
				wire.mesh = em
				wire.material_override = line_mat
				wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif wire != null:
				wire.queue_free()

func _start_cut_mode(shape_type: String, tpl_data: Dictionary = {}) -> void:
	if _cut_mode:
		_cancel_cut_mode()
	
	# Remember selected target object if any
	_cut_target = null
	_cut_target_idx = -1
	if _selected.size() == 1:
		_cut_target = _selected[0]
		_cut_target_idx = _node_idx.get(_cut_target, -1)
	
	_clear_sel()
	
	var spawn_pos: Vector3 = _cam.global_position - _cam.global_transform.basis.z * 4.0
	if _snap:
		spawn_pos = spawn_pos.snapped(Vector3(SNAP, SNAP, SNAP))
	
	var o: Dictionary
	if shape_type == "template" and tpl_data.has("objects"):
		var tobjs: Array = tpl_data["objects"]
		var parts: Array = []
		for to in tobjs:
			parts.append((to as Dictionary).duplicate(true))
		o = {
			"type": "baked",
			"name": str(tpl_data.get("name", I18nScript.t("Template cutout"))),
			"cutter": true,
			"pos": [spawn_pos.x, spawn_pos.y, spawn_pos.z],
			"rot": [0.0, 0.0, 0.0],
			"scale": [1.0, 1.0, 1.0],
			"color": [1.0, 0.2, 0.2, 1.0],
			"parts": parts
		}
	else:
		o = {
			"type": shape_type,
			"cutter": true,
			"pos": [spawn_pos.x, spawn_pos.y, spawn_pos.z],
			"rot": [0.0, 0.0, 0.0],
			"scale": [1.0, 1.0, 1.0],
			"color": [1.0, 0.2, 0.2, 1.0]
		}
	
	(_data["objects"] as Array).append(o)
	var nd := _spawn_node(o)
	if nd == null:
		_say(I18nScript.t("Failed to create silhouette"))
		return
	
	_apply_cutter_material(nd)
	
	_cut_node = nd
	_cut_mode = true
	if _hole_mode:
		_toggle_hole_mode(0)
	_del_mark(_del_hover, false)
	_del_hover = null
	_cut_overlap_clear()
	_cut_preview_xf = nd.global_transform
	_cut_preview_dirty = true
	_cut_preview_dirty_ms = Time.get_ticks_msec() - 120
	_selected = [nd]
	_mark_sel(nd, true)
	_giz_mode = 1
	if _cut_panel != null:
		_cut_panel.visible = true
	_refresh_hint()
	_say(I18nScript.t("Silhouette ready: move (V), rotate (B), scale (Ctrl+T), then press Enter"), 5.0)

func _cancel_cut_mode() -> void:
	if not _cut_mode:
		return
	_cut_mode = false
	_cut_overlap_clear()
	if _cut_panel != null:
		_cut_panel.visible = false
	_selected.clear()
	_sel_target_lum = 0.0
	_sel_lum_dirty = false
	if _cut_node != null and is_instance_valid(_cut_node):
		var i: int = _nodes.find(_cut_node)
		if i >= 0:
			_remove_at(i)
		elif _node_idx.has(_cut_node):
			_remove_at(_node_idx[_cut_node])
		else:
			_cut_node.queue_free()
	_cut_node = null
	_cut_target = null
	_cut_target_idx = -1
	_refresh_hint()

func _cut_overlap_clear() -> void:
	_cut_preview_dirty = false
	if _cut_overlap_preview != null and is_instance_valid(_cut_overlap_preview):
		_cut_overlap_preview.queue_free()
	_cut_overlap_preview = null

func _cut_overlap_ensure_mats() -> void:
	if _cut_overlap_mat == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.15, 0.78, 1.0, 0.38)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		mat.render_priority = 12
		_cut_overlap_mat = mat
	if _cut_overlap_wire_mat == null:
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.75, 0.97, 1.0, 0.98)
		wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wmat.no_depth_test = true
		wmat.render_priority = 13
		_cut_overlap_wire_mat = wmat

func _cut_overlap_tick() -> void:
	if not _cut_mode or _cut_node == null or not is_instance_valid(_cut_node) or not _cut_node.is_inside_tree():
		if _cut_overlap_preview != null or _cut_preview_dirty:
			_cut_overlap_clear()
		return
	var cur_xf: Transform3D = _cut_node.global_transform
	if not cur_xf.is_equal_approx(_cut_preview_xf):
		_cut_preview_xf = cur_xf
		_cut_preview_dirty = true
		_cut_preview_dirty_ms = Time.get_ticks_msec()
		if _cut_overlap_preview != null and is_instance_valid(_cut_overlap_preview):
			_cut_overlap_preview.visible = false
		return
	if _drag_axis >= 0:
		_cut_preview_dirty = true
		_cut_preview_dirty_ms = Time.get_ticks_msec()
		if _cut_overlap_preview != null and is_instance_valid(_cut_overlap_preview):
			_cut_overlap_preview.visible = false
		return
	if _cut_preview_dirty and Time.get_ticks_msec() - _cut_preview_dirty_ms >= 110:
		_cut_preview_dirty = false
		_cut_overlap_rebuild()

func _cut_overlap_rebuild() -> void:
	if not _cut_mode or _cut_node == null or not is_instance_valid(_cut_node) or not _cut_node.is_inside_tree():
		_cut_overlap_clear()
		return
	var cutter_items: Array = []
	_collect_cutter_meshes(_cut_node, cutter_items)
	if cutter_items.is_empty():
		_cut_overlap_clear()
		return

	var c_aabb: AABB
	var first_c := true
	for ci in range(cutter_items.size()):
		var cm: Mesh = cutter_items[ci][0]
		var cxf: Transform3D = cutter_items[ci][1]
		var box := _calc_world_aabb(cxf, cm.get_aabb())
		c_aabb = box if first_c else c_aabb.merge(box)
		first_c = false

	var cutter_idx: int = _node_idx.get(_cut_node, -1)
	var total_objs: int = (_data["objects"] as Array).size()
	var target_indices: Array[int] = []
	for i in range(total_objs):
		if i == cutter_idx:
			continue
		if i >= _nodes.size() or _nodes[i] == null or not is_instance_valid(_nodes[i]):
			continue
		var od: Dictionary = _data["objects"][i]
		if bool(od.get("hid", false)) or bool(od.get("cutter", false)):
			continue
		var o_ty := str(od.get("type", ""))
		if o_ty == "light" or o_ty == "drone" or o_ty == "gate_sq" or o_ty == "gate_circle" or o_ty.begins_with("sig_") or o_ty.begins_with("pattern_") or o_ty.begins_with("oneway_") or o_ty.begins_with("duel_"):
			continue
		var bb_info := _obj_world_aabb_by_idx(i)
		if bool(bb_info["ok"]) and c_aabb.intersects(bb_info["aabb"] as AABB):
			target_indices.append(i)
			if target_indices.size() >= 8:
				break

	if _cut_overlap_preview == null or not is_instance_valid(_cut_overlap_preview):
		_cut_overlap_preview = Node3D.new()
		_cut_overlap_preview.name = "CutOverlapPreview"
		add_child(_cut_overlap_preview)
	for ch in _cut_overlap_preview.get_children():
		ch.queue_free()

	if target_indices.is_empty():
		_cut_overlap_preview.visible = false
		return

	_cut_overlap_ensure_mats()
	var origin_off: Vector3 = _cut_node.global_position
	var comb_snap := 0.0008
	var any_mesh := false

	for tidx in target_indices:
		var tn := _nodes[tidx] as Node3D
		var target_items: Array = []
		_collect_target_meshes(tn, target_items)
		if target_items.is_empty():
			continue

		var comb := CSGCombiner3D.new()
		comb.layers = 0
		comb.snap = comb_snap

		for t_item in target_items:
			comb.add_child(_make_csg_mesh_node(t_item[0], t_item[1], origin_off, CSGShape3D.OPERATION_UNION, comb_snap))

		if cutter_items.size() == 1:
			comb.add_child(_make_csg_mesh_node(cutter_items[0][0], cutter_items[0][1], origin_off, CSGShape3D.OPERATION_INTERSECTION, comb_snap))
		else:
			var cut_group := CSGCombiner3D.new()
			cut_group.operation = CSGShape3D.OPERATION_INTERSECTION
			cut_group.snap = comb_snap
			for c_item in cutter_items:
				cut_group.add_child(_make_csg_mesh_node(c_item[0], c_item[1], origin_off, CSGShape3D.OPERATION_UNION, comb_snap))
			comb.add_child(cut_group)

		add_child(comb)
		comb._update_shape()
		var ov_mesh: ArrayMesh = comb.bake_static_mesh()
		comb.queue_free()

		if ov_mesh == null or ov_mesh.get_faces().size() < 3:
			continue

		any_mesh = true
		var mi := MeshInstance3D.new()
		mi.mesh = ov_mesh
		mi.position = origin_off
		mi.material_override = _cut_overlap_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var em := _build_cutter_edges(ov_mesh)
		if em != null and em.get_surface_count() > 0:
			var wire := MeshInstance3D.new()
			wire.mesh = em
			wire.material_override = _cut_overlap_wire_mat
			wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_child(wire)
		_cut_overlap_preview.add_child(mi)

	_cut_overlap_preview.visible = any_mesh

static func _tri_sort_key(a: int, b: int, c: int) -> Vector3i:
	if a > b:
		var t := a
		a = b
		b = t
	if b > c:
		var t2 := b
		b = c
		c = t2
	if a > b:
		var t3 := a
		a = b
		b = t3
	return Vector3i(a, b, c)

static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if float(h[p][0]) <= float(h[i][0]):
			break
		var tmp = h[p]
		h[p] = h[i]
		h[i] = tmp
		i = p

static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var n := h.size()
		var i := 0
		while true:
			var l := (i << 1) + 1
			var r := l + 1
			var sm := i
			if l < n and float(h[l][0]) < float(h[sm][0]):
				sm = l
			if r < n and float(h[r][0]) < float(h[sm][0]):
				sm = r
			if sm == i:
				break
			var tmp = h[i]
			h[i] = h[sm]
			h[sm] = tmp
			i = sm
	return top

static func _try_push_collapse(u: int, v: int, verts: Array[Vector3], tri_alive: PackedByteArray, tri_norms: Array[Vector3], v_tris: Array, v_ver: PackedInt32Array, heap: Array, inv_diag: float = 1.0) -> void:
	var pu := verts[u]
	var pv := verts[v]
	var edge_len := pu.distance_to(pv)
	var max_pdist := 0.0
	var is_sharp := false
	var norms_u: Array[Vector3] = []
	for ti in (v_tris[u] as Array):
		if tri_alive[ti] == 0:
			continue
		var tn := tri_norms[ti]
		var d := absf((pv - pu).dot(tn))
		if d > max_pdist:
			max_pdist = d
		if tn.length_squared() > 0.5:
			for prev_n in norms_u:
				if prev_n.dot(tn) < 0.55:
					is_sharp = true
					break
			norms_u.append(tn)
	var rel_len := edge_len * inv_diag
	var rel_pdist := max_pdist / maxf(edge_len, 0.001)
	var cost: float
	if max_pdist <= 0.00015 and rel_pdist <= 0.005:
		cost = max_pdist * 10.0 + rel_len * 0.0008
	else:
		var feature_mul := 4.0 if is_sharp else 1.0
		cost = 0.05 + (rel_pdist * 10.0 + max_pdist * 2.0) * feature_mul + rel_len * 0.05
	_heap_push(heap, [cost, u, v, v_ver[u], v_ver[v]])

static func _can_collapse(u: int, v: int, verts: Array[Vector3], tris: Array[Vector3i], tri_alive: PackedByteArray, tri_norms: Array[Vector3], v_tris: Array, min_dot: float) -> bool:
	var u_neighbors := {}
	var shared_edge_thirds := {}
	var shared_edge_tris := 0
	var u_edge_cnt := {}
	var v_edge_cnt := {}
	for ti in (v_tris[u] as Array):
		if tri_alive[ti] == 0:
			continue
		var tr := tris[ti]
		if tr.x == v or tr.y == v or tr.z == v:
			shared_edge_tris += 1
			var third := tr.x if (tr.x != u and tr.x != v) else (tr.y if (tr.y != u and tr.y != v) else tr.z)
			shared_edge_thirds[third] = true
		else:
			for wi in [tr.x, tr.y, tr.z]:
				var w_id: int = int(wi)
				if w_id != u:
					u_neighbors[w_id] = true
					u_edge_cnt[w_id] = int(u_edge_cnt.get(w_id, 0)) + 1
			var nx := v if tr.x == u else tr.x
			var ny := v if tr.y == u else tr.y
			var nz := v if tr.z == u else tr.z
			var new_cross := (verts[nz] - verts[nx]).cross(verts[ny] - verts[nx])
			var len2 := new_cross.length_squared()
			if tri_norms[ti].length_squared() > 0.5:
				if len2 < 1e-14:
					return false
				var new_n := new_cross / sqrt(len2)
				if new_n.dot(tri_norms[ti]) < min_dot:
					return false
	if shared_edge_tris != 2:
		return false
	# Условие линка, сохранение степени рёбер замкнутого 2-многообразия и запрет дубликата треугольника
	var v_tris_set := {}
	for ti in (v_tris[v] as Array):
		if tri_alive[ti] == 0:
			continue
		var tr := tris[ti]
		v_tris_set[_tri_sort_key(tr.x, tr.y, tr.z)] = true
		var has_u := (tr.x == u or tr.y == u or tr.z == u)
		for wi in [tr.x, tr.y, tr.z]:
			var w_id: int = int(wi)
			if w_id != u and w_id != v:
				if not has_u:
					v_edge_cnt[w_id] = int(v_edge_cnt.get(w_id, 0)) + 1
				if u_neighbors.has(w_id) and not shared_edge_thirds.has(w_id):
					return false
	for wk in u_edge_cnt.keys():
		if int(u_edge_cnt[wk]) + int(v_edge_cnt.get(wk, 0)) != 2:
			return false
	for sk in shared_edge_thirds.keys():
		if int(u_edge_cnt.get(sk, 0)) + int(v_edge_cnt.get(sk, 0)) != 2:
			return false
	for ti in (v_tris[u] as Array):
		if tri_alive[ti] == 0:
			continue
		var tr := tris[ti]
		if tr.x == v or tr.y == v or tr.z == v:
			continue
		var nx := v if tr.x == u else tr.x
		var ny := v if tr.y == u else tr.y
		var nz := v if tr.z == u else tr.z
		if v_tris_set.has(_tri_sort_key(nx, ny, nz)):
			return false
	return true

static func _run_collapse_pass(verts: Array[Vector3], tris: Array[Vector3i], tri_alive: PackedByteArray, tri_norms: Array[Vector3], v_tris: Array, v_ver: PackedInt32Array, live_tris: int, max_tris: int, max_clean_cost: float, relaxed_dot: float, inv_diag: float = 1.0, clean_min_dot: float = 0.995) -> int:
	var heap: Array = []
	var seen_edges := {}
	for ti in range(tris.size()):
		if tri_alive[ti] == 0:
			continue
		var tr := tris[ti]
		for pr in [[tr.x, tr.y], [tr.y, tr.z], [tr.z, tr.x]]:
			var a: int = pr[0]
			var b: int = pr[1]
			var ek := Vector2i(mini(a, b), maxi(a, b))
			if seen_edges.has(ek):
				continue
			seen_edges[ek] = true
			_try_push_collapse(a, b, verts, tri_alive, tri_norms, v_tris, v_ver, heap, inv_diag)
			_try_push_collapse(b, a, verts, tri_alive, tri_norms, v_tris, v_ver, heap, inv_diag)
	while not heap.is_empty():
		var top: Array = _heap_pop(heap)
		var cost: float = float(top[0])
		if live_tris <= max_tris and cost > max_clean_cost:
			break
		var u: int = int(top[1])
		var v: int = int(top[2])
		if u == v or v_ver[u] != int(top[3]) or v_ver[v] != int(top[4]):
			continue
		if (v_tris[u] as Array).is_empty() or (v_tris[v] as Array).is_empty():
			continue
		var min_dot := clean_min_dot if cost <= max_clean_cost else relaxed_dot
		if not _can_collapse(u, v, verts, tris, tri_alive, tri_norms, v_tris, min_dot):
			continue
		var u_list: Array = v_tris[u]
		var v_list: Array = v_tris[v]
		var affected_verts := {v: true}
		for ti in u_list:
			if tri_alive[ti] == 0:
				continue
			var tr := tris[ti]
			affected_verts[tr.x] = true
			affected_verts[tr.y] = true
			affected_verts[tr.z] = true
			if tr.x == v or tr.y == v or tr.z == v:
				tri_alive[ti] = 0
				live_tris -= 1
			else:
				var nx := v if tr.x == u else tr.x
				var ny := v if tr.y == u else tr.y
				var nz := v if tr.z == u else tr.z
				tris[ti] = Vector3i(nx, ny, nz)
				var nrm := (verts[nz] - verts[nx]).cross(verts[ny] - verts[nx])
				var nl := nrm.length()
				tri_norms[ti] = (nrm / nl) if nl > 1e-12 else Vector3.ZERO
				v_list.append(ti)
		u_list.clear()
		affected_verts.erase(u)
		var clean_vl: Array = []
		for ti in v_list:
			if tri_alive[ti] == 1:
				clean_vl.append(ti)
		v_tris[v] = clean_vl
		for av in affected_verts.keys():
			v_ver[int(av)] += 1
		v_ver[u] += 1
		var neighbor_verts := {}
		for ti in clean_vl:
			var tr := tris[ti]
			neighbor_verts[tr.x] = true
			neighbor_verts[tr.y] = true
			neighbor_verts[tr.z] = true
		neighbor_verts.erase(v)
		for nv_k in neighbor_verts.keys():
			var nv: int = int(nv_k)
			_try_push_collapse(v, nv, verts, tri_alive, tri_norms, v_tris, v_ver, heap, inv_diag)
			_try_push_collapse(nv, v, verts, tri_alive, tri_norms, v_tris, v_ver, heap, inv_diag)
	return live_tris

static func _simplify_carved_faces(fcs: PackedVector3Array, max_tris: int = 1000, min_size: float = 0.11) -> PackedVector3Array:
	if fcs.size() < 3:
		return PackedVector3Array()
	# 1. Сварка вершин (0.1 мм) без удаления узких стыковочных треугольников, чтобы не рвать замкнутость
	var v_map := {}
	var verts: Array[Vector3] = []
	var tris: Array[Vector3i] = []
	var face_set := {}
	for t in range(0, fcs.size() - 2, 3):
		var idx: Array[int] = [0, 0, 0]
		for j in range(3):
			var p := fcs[t + j]
			var k := Vector3i(roundi(p.x * 10000.0), roundi(p.y * 10000.0), roundi(p.z * 10000.0))
			if v_map.has(k):
				idx[j] = int(v_map[k])
			else:
				var vi := verts.size()
				verts.append(p)
				v_map[k] = vi
				idx[j] = vi
		var i0 := idx[0]
		var i1 := idx[1]
		var i2 := idx[2]
		if i0 == i1 or i1 == i2 or i2 == i0:
			continue
		var fk := _tri_sort_key(i0, i1, i2)
		if face_set.has(fk):
			continue
		face_set[fk] = true
		tris.append(Vector3i(i0, i1, i2))
	if tris.is_empty():
		return PackedVector3Array()
	# 2. Топологически безопасное упрощение: сначала чистка копланарных микро-рёбер, затем добор до max_tris
	var n_verts := verts.size()
	var n_tris := tris.size()
	var v_tris: Array = []
	v_tris.resize(n_verts)
	for vi in range(n_verts):
		v_tris[vi] = []
	var tri_alive := PackedByteArray()
	tri_alive.resize(n_tris)
	tri_alive.fill(1)
	var tri_norms: Array[Vector3] = []
	tri_norms.resize(n_tris)
	for ti in range(n_tris):
		var tr := tris[ti]
		(v_tris[tr.x] as Array).append(ti)
		(v_tris[tr.y] as Array).append(ti)
		(v_tris[tr.z] as Array).append(ti)
		var nrm := (verts[tr.z] - verts[tr.x]).cross(verts[tr.y] - verts[tr.x])
		var nl := nrm.length()
		tri_norms[ti] = (nrm / nl) if nl > 1e-12 else Vector3.ZERO
	var v_ver := PackedInt32Array()
	v_ver.resize(n_verts)
	v_ver.fill(0)
	var bb_min := verts[0]
	var bb_max := verts[0]
	for p_v in verts:
		bb_min = bb_min.min(p_v)
		bb_max = bb_max.max(p_v)
	var inv_diag := 1.0 / maxf((bb_max - bb_min).length(), 1.0)
	var live_tris := _run_collapse_pass(verts, tris, tri_alive, tri_norms, v_tris, v_ver, n_tris, max_tris, 0.005, 0.85, inv_diag, 0.999)
	if live_tris > max_tris:
		live_tris = _run_collapse_pass(verts, tris, tri_alive, tri_norms, v_tris, v_ver, live_tris, max_tris, 0.005, 0.55, inv_diag, 0.999)
	if live_tris > max_tris:
		live_tris = _run_collapse_pass(verts, tris, tri_alive, tri_norms, v_tris, v_ver, live_tris, max_tris, 0.005, 0.15, inv_diag, 0.999)
	if live_tris > max_tris:
		live_tris = _run_collapse_pass(verts, tris, tri_alive, tri_norms, v_tris, v_ver, live_tris, max_tris, 0.005, -0.5, inv_diag, 0.999)
	# 3. Отсев микро-островков по точным индексам вершин (не удаляем узкие стыковочные треугольники, чтобы не рвать замкнутость)
	var live_indices: Array[int] = []
	for ti in range(n_tris):
		if tri_alive[ti] == 1:
			live_indices.append(ti)
	if live_indices.size() > 1:
		var visited := {}
		var comps := []
		for ti in live_indices:
			if visited.has(ti):
				continue
			visited[ti] = true
			var comp := [ti]
			var q := [ti]
			var qi := 0
			while qi < q.size():
				var ct: int = q[qi]
				qi += 1
				var tr := tris[ct]
				for vi in [tr.x, tr.y, tr.z]:
					for nti in (v_tris[vi] as Array):
						if tri_alive[nti] == 1 and not visited.has(nti):
							visited[nti] = true
							q.append(nti)
							comp.append(nti)
			comps.append(comp)
		if comps.size() > 1:
			var kept: Array[int] = []
			var best_comp: Array = comps[0]
			var best_sz := -1.0
			for comp in comps:
				var cmin := Vector3(INF, INF, INF)
				var cmax := Vector3(-INF, -INF, -INF)
				for cti in comp:
					var tr := tris[cti]
					for vi in [tr.x, tr.y, tr.z]:
						cmin = cmin.min(verts[vi])
						cmax = cmax.max(verts[vi])
				var sz := cmax - cmin
				var md := maxf(sz.x, maxf(sz.y, sz.z))
				if md > best_sz:
					best_sz = md
					best_comp = comp
				if md >= min_size:
					for cti in comp:
						kept.append(int(cti))
			if kept.is_empty():
				for cti in best_comp:
					kept.append(int(cti))
			live_indices = kept
	if live_indices.size() > max_tris:
		var scored := []
		scored.resize(live_indices.size())
		for i in range(live_indices.size()):
			var ti := live_indices[i]
			var tr := tris[ti]
			var area2 := (verts[tr.y] - verts[tr.x]).cross(verts[tr.z] - verts[tr.x]).length_squared()
			scored[i] = [area2, ti]
		scored.sort_custom(func(a, b): return a[0] > b[0])
		live_indices.clear()
		for i in range(max_tris):
			live_indices.append(int(scored[i][1]))
	var out := PackedVector3Array()
	out.resize(live_indices.size() * 3)
	var w := 0
	for ti in live_indices:
		var tr := tris[ti]
		out[w] = verts[tr.x]
		out[w + 1] = verts[tr.y]
		out[w + 2] = verts[tr.z]
		w += 3
	return out

func _calc_world_aabb(xf: Transform3D, local_aabb: AABB) -> AABB:
	var corners := [
		Vector3(local_aabb.position.x, local_aabb.position.y, local_aabb.position.z),
		Vector3(local_aabb.end.x, local_aabb.position.y, local_aabb.position.z),
		Vector3(local_aabb.position.x, local_aabb.end.y, local_aabb.position.z),
		Vector3(local_aabb.end.x, local_aabb.end.y, local_aabb.position.z),
		Vector3(local_aabb.position.x, local_aabb.position.y, local_aabb.end.z),
		Vector3(local_aabb.end.x, local_aabb.position.y, local_aabb.end.z),
		Vector3(local_aabb.position.x, local_aabb.end.y, local_aabb.end.z),
		Vector3(local_aabb.end.x, local_aabb.end.y, local_aabb.end.z)
	]
	var res := AABB(xf * corners[0], Vector3.ZERO)
	for idx in range(1, 8):
		res = res.expand(xf * corners[idx])
	return res

func _apply_cut_mode() -> void:
	if _cut_busy:
		return
	if not _cut_mode or _cut_node == null or not is_instance_valid(_cut_node):
		_cancel_cut_mode()
		return
	
	var cutter_node := _cut_node
	var cutter_idx: int = _nodes.find(cutter_node)
	if cutter_idx < 0 and _node_idx.has(cutter_node):
		cutter_idx = _node_idx[cutter_node]
	
	var cutter_items: Array = []
	_collect_cutter_meshes(cutter_node, cutter_items)
	
	if cutter_items.is_empty():
		_say(I18nScript.t("Error: silhouette contains no mesh"))
		_cancel_cut_mode()
		return
	
	var c_aabb: AABB
	var first_c := true
	for ci in range(cutter_items.size()):
		var cm: Mesh = cutter_items[ci][0]
		var cxf: Transform3D = cutter_items[ci][1]
		var box := _calc_world_aabb(cxf, cm.get_aabb())
		c_aabb = box if first_c else c_aabb.merge(box)
		first_c = false
	
	var target_indices: Array = []
	var total_objs: int = (_data["objects"] as Array).size()
	for i in range(total_objs):
		if i == cutter_idx:
			continue
		var od: Dictionary = _data["objects"][i]
		var o_ty := str(od.get("type", ""))
		if o_ty == "light" or o_ty == "drone" or o_ty == "gate_sq" or o_ty == "gate_circle" or o_ty.begins_with("sig_") or o_ty.begins_with("pattern_") or o_ty.begins_with("oneway_") or IO.is_freeze_spawn_type(o_ty) or o_ty == "duel_spawn_1" or o_ty == "duel_spawn_2" or o_ty == "duel_zone_box" or bool(od.get("cutter", false)):
			continue
		var bb_info := _obj_world_aabb_by_idx(i)
		if bool(bb_info["ok"]) and c_aabb.intersects(bb_info["aabb"] as AABB):
			target_indices.append(i)
	
	if target_indices.is_empty():
		_say(I18nScript.t("Silhouette does not intersect any object to cut!"), 3.0)
		return
	
	_cut_busy = true
	await _prog_show(I18nScript.t("Custom cutout"), I18nScript.t("Processing geometry..."), 15.0)
	
	_push_undo(I18nScript.t("Custom cutout"))
	
	var rem_indices: Array = []
	var new_carved_objs: Array = []
	var total_t: int = target_indices.size()
	
	for ti_idx in range(total_t):
		var tidx: int = target_indices[ti_idx]
		if total_t > 1:
			await _prog_update_and_present(15.0 + 75.0 * (float(ti_idx) / float(total_t)), I18nScript.t("Processing geometry (%d/%d)...") % [ti_idx + 1, total_t])
		var tn: Node3D = _nodes[tidx] if (tidx < _nodes.size() and _nodes[tidx] != null) else _opt_thaw(tidx)
		if tn == null or not is_instance_valid(tn) or tn.get_child_count() == 0:
			continue
		var tod: Dictionary = _data["objects"][tidx]
		var tmi := tn.get_child(0) as MeshInstance3D
		var target_items: Array = []
		_collect_target_meshes(tn, target_items)
		if target_items.is_empty():
			if tmi == null or tmi.mesh == null:
				continue
			target_items.append([tmi.mesh, tmi.global_transform])
		
		var origin_off: Vector3 = tn.global_position
		var comb_snap := 0.0008
		var comb := CSGCombiner3D.new()
		comb.layers = 0
		comb.snap = comb_snap
		
		for t_item in target_items:
			comb.add_child(_make_csg_mesh_node(t_item[0], t_item[1], origin_off, CSGShape3D.OPERATION_UNION, comb_snap))
		
		for c_item in cutter_items:
			comb.add_child(_make_csg_mesh_node(c_item[0], c_item[1], origin_off, CSGShape3D.OPERATION_SUBTRACTION, comb_snap))
		
		add_child(comb)
		comb._update_shape()
		var raw_res: ArrayMesh = comb.bake_static_mesh()
		comb.queue_free()
		if DisplayServer.get_name() != "headless":
			await get_tree().process_frame
			if not is_inside_tree():
				_prog_hide()
				_cut_busy = false
				return
		
		if raw_res == null or raw_res.get_faces().size() < 3:
			rem_indices.append(tidx)
			continue
		
		var fcs := raw_res.get_faces()
		var opt_fcs := _simplify_carved_faces(fcs, IO.OPT2_BIG_COLL_MAX_TRIS, IO.MIN_MAP_OBJECT_SIZE)
		
		if opt_fcs.size() < 3:
			rem_indices.append(tidx)
			continue
		
		var bmin := Vector3(INF, INF, INF)
		var bmax := Vector3(-INF, -INF, -INF)
		for v in opt_fcs:
			var wv := v + origin_off
			bmin = bmin.min(wv)
			bmax = bmax.max(wv)
		var ctr := (bmin + bmax) * 0.5
		var sz := bmax - bmin
		
		if maxf(sz.x, maxf(sz.y, sz.z)) < IO.MIN_MAP_OBJECT_SIZE:
			rem_indices.append(tidx)
			continue
		
		var flat := PackedFloat32Array()
		var local_opt_fcs := PackedVector3Array()
		flat.resize(opt_fcs.size() * 3)
		local_opt_fcs.resize(opt_fcs.size())
		var w := 0
		var v_out := 0
		for t_i in range(0, opt_fcs.size() - 2, 3):
			var p0 := opt_fcs[t_i] + origin_off - ctr
			var p1 := opt_fcs[t_i + 1] + origin_off - ctr
			var p2 := opt_fcs[t_i + 2] + origin_off - ctr
			var lv0 := Vector3(snappedf(p0.x, 0.00001), snappedf(p0.y, 0.00001), snappedf(p0.z, 0.00001))
			var lv1 := Vector3(snappedf(p1.x, 0.00001), snappedf(p1.y, 0.00001), snappedf(p1.z, 0.00001))
			var lv2 := Vector3(snappedf(p2.x, 0.00001), snappedf(p2.y, 0.00001), snappedf(p2.z, 0.00001))
			if lv0 == lv1 or lv1 == lv2 or lv2 == lv0:
				continue
			local_opt_fcs[v_out] = lv0
			local_opt_fcs[v_out + 1] = lv1
			local_opt_fcs[v_out + 2] = lv2
			v_out += 3
			flat[w] = lv0.x; flat[w + 1] = lv0.y; flat[w + 2] = lv0.z
			flat[w + 3] = lv1.x; flat[w + 4] = lv1.y; flat[w + 5] = lv1.z
			flat[w + 6] = lv2.x; flat[w + 7] = lv2.y; flat[w + 8] = lv2.z
			w += 9
		local_opt_fcs.resize(v_out)
		flat.resize(w)
		if v_out < 3:
			rem_indices.append(tidx)
			continue
		
		var nd: Dictionary = {
			"type": "carved",
			"pos": [ctr.x, ctr.y, ctr.z],
			"rot": [0.0, 0.0, 0.0],
			"scale": [1.0, 1.0, 1.0],
			"color": tod.get("color", [0.72, 0.72, 0.74, 1.0]),
			"v": flat,
			"tex": IO.tex_of(tod),
			"gloss": IO.is_gloss_of(tod),
			"keep_grid": bool(tod.get("keep_grid", false)),
			"glow": float(tod.get("glow", 0.0))
		}
		if tod.has("tex_id") and str(tod.get("tex_id", "")) != "":
			nd["tex_id"] = str(tod["tex_id"])
			if tod.has("tex_scale"):
				nd["tex_scale"] = float(tod["tex_scale"])
			if tod.has("tex_rot"):
				nd["tex_rot"] = float(tod["tex_rot"])
			if tod.has("tex_tint"):
				nd["tex_tint"] = bool(tod["tex_tint"])
			if tod.has("tex_random"):
				nd["tex_random"] = bool(tod["tex_random"])
			if tod.has("tex_override_paint"):
				nd["tex_override_paint"] = bool(tod["tex_override_paint"])
		if tmi != null and IO.has_own_paint_data(tod):
			var soup := PixelPainter.extract_object_paint_soup(tod, tmi)
			var old_local_verts: PackedVector3Array = soup["verts"]
			var old_uvs: PackedVector2Array = soup["uvs"]
			if old_local_verts.size() >= 3 and old_uvs.size() == old_local_verts.size():
				var old_world_verts := PackedVector3Array()
				old_world_verts.resize(old_local_verts.size())
				var gxf := tmi.global_transform
				for ovi in range(old_local_verts.size()):
					old_world_verts[ovi] = gxf * old_local_verts[ovi]
				if tod.has("paint_webp") and str(tod.get("paint_webp", "")) != "":
					nd["paint_webp"] = str(tod["paint_webp"])
				if tod.has("paint_png") and str(tod.get("paint_png", "")) != "":
					nd["paint_png"] = str(tod["paint_png"])
				if tod.has("paint_glow_webp") and str(tod.get("paint_glow_webp", "")) != "":
					nd["paint_glow_webp"] = str(tod["paint_glow_webp"])
				if tod.has("paint_filter"):
					nd["paint_filter"] = str(tod["paint_filter"])
				if tod.has("paint_layered"):
					nd["paint_layered"] = bool(tod["paint_layered"])
				if tod.has("paint_max_dim"):
					nd["paint_max_dim"] = int(tod["paint_max_dim"])
				if tod.has("paint_v"):
					nd["paint_v"] = int(tod["paint_v"])
				PixelPainter.reunwrap_and_remap_paint(nd, local_opt_fcs, PackedVector2Array(), old_world_verts, old_uvs, ctr)
		if tod.has("name"):
			nd["name"] = str(tod["name"])
		if tod.has("group"):
			nd["group"] = (tod["group"] as Array).duplicate()
		if tod.has("layer"):
			nd["layer"] = tod["layer"]
		
		rem_indices.append(tidx)
		new_carved_objs.append(nd)
	
	if cutter_idx >= 0 and not rem_indices.has(cutter_idx):
		rem_indices.append(cutter_idx)
	
	_cut_mode = false
	_cut_overlap_clear()
	if _cut_panel != null:
		_cut_panel.visible = false
	_cut_node = null
	_cut_target = null
	_cut_target_idx = -1
	_selected.clear()
	_sel_target_lum = 0.0
	_sel_lum_dirty = false
	
	_remove_many(rem_indices)
	
	var created_nodes: Array = []
	for cobj in new_carved_objs:
		(_data["objects"] as Array).append(cobj)
		var cnode := _spawn_node(cobj)
		if cnode != null:
			created_nodes.append(cnode)
	
	_mark_dirty()
	_refresh_layers()
	
	for cn in created_nodes:
		if is_instance_valid(cn):
			_selected.append(cn)
			_mark_sel(cn, true)
	
	_prog_update(100.0, I18nScript.t("Done!"))
	_prog_hide()
	_cut_busy = false
	_refresh_hint()
	_say(I18nScript.t("Cut complete! Polygons optimized: %d object(s)") % new_carved_objs.size(), 3.5)

# ==============================================================================
# Режим сквозных отверстий (Этап 1: генератор форм и CSG-пробивка)
# ==============================================================================

static func _hole_profile_2d(shape_id: String, radius: float) -> PackedVector2Array:
	var r := maxf(radius, 0.05)
	var pts := PackedVector2Array()
	match shape_id:
		"square":
			var h := r * 0.85
			pts = PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
		"rect":
			var hx := r
			var hy := r * 0.58
			pts = PackedVector2Array([Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)])
		"triangle":
			for i in range(3):
				var a := PI * 0.5 + float(i) * (TAU / 3.0)
				pts.append(Vector2(cos(a) * r, sin(a) * r))
		"diamond":
			pts = PackedVector2Array([Vector2(0.0, -r), Vector2(r * 0.72, 0.0), Vector2(0.0, r), Vector2(-r * 0.72, 0.0)])
		"hex":
			for i in range(6):
				var a := float(i) * (TAU / 6.0)
				pts.append(Vector2(cos(a) * r, sin(a) * r))
		"oct":
			for i in range(8):
				var a := float(i) * (TAU / 8.0) + (PI / 8.0)
				pts.append(Vector2(cos(a) * r, sin(a) * r))
		"oval":
			for i in range(10):
				var a := float(i) * (TAU / 10.0)
				pts.append(Vector2(cos(a) * r * 1.15, sin(a) * r * 0.65))
		"arch":
			var w := r * 0.85
			var bot := -r * 0.85
			pts.append(Vector2(-w, bot))
			pts.append(Vector2(w, bot))
			for i in range(7):
				var a := float(i) * (PI / 6.0)
				pts.append(Vector2(cos(a) * w, sin(a) * w))
		"trapezoid":
			pts = PackedVector2Array([
				Vector2(-r, -r * 0.75),
				Vector2(r, -r * 0.75),
				Vector2(r * 0.55, r * 0.75),
				Vector2(-r * 0.55, r * 0.75)
			])
		"cross":
			var t := r * 0.36
			pts = PackedVector2Array([
				Vector2(-t, -r), Vector2(t, -r), Vector2(t, -t),
				Vector2(r, -t), Vector2(r, t), Vector2(t, t),
				Vector2(t, r), Vector2(-t, r), Vector2(-t, t),
				Vector2(-r, t), Vector2(-r, -t), Vector2(-t, -t)
			])
		"star":
			var ri := r * 0.44
			for i in range(10):
				var a := PI * 0.5 + float(i) * (TAU / 10.0)
				var rad := r if (i % 2 == 0) else ri
				pts.append(Vector2(cos(a) * rad, sin(a) * rad))
		_:
			# "circle" — ровный 16-угольник
			for i in range(16):
				var a := float(i) * (TAU / 16.0)
				pts.append(Vector2(cos(a) * r, sin(a) * r))
	return pts

static func _append_oriented_tri(verts: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, desired_dir: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.dot(desired_dir) < 0.0:
		verts.append(a); verts.append(c); verts.append(b)
	else:
		verts.append(a); verts.append(b); verts.append(c)

static func _build_hole_cutter_mesh(shape_id: String, radius: float, depth: float) -> ArrayMesh:
	var pts := _hole_profile_2d(shape_id, radius)
	var n := pts.size()
	if n < 3:
		return ArrayMesh.new()
	var hd := maxf(depth, 0.2) * 0.5
	var tris := Geometry2D.triangulate_polygon(pts)
	var verts := PackedVector3Array()
	# Передняя (+Z) и задняя (-Z) крышки
	for ti in range(0, tris.size() - 2, 3):
		var p0 := pts[tris[ti]]
		var p1 := pts[tris[ti + 1]]
		var p2 := pts[tris[ti + 2]]
		_append_oriented_tri(verts, Vector3(p0.x, p0.y, hd), Vector3(p1.x, p1.y, hd), Vector3(p2.x, p2.y, hd), Vector3(0.0, 0.0, 1.0))
		_append_oriented_tri(verts, Vector3(p0.x, p0.y, -hd), Vector3(p1.x, p1.y, -hd), Vector3(p2.x, p2.y, -hd), Vector3(0.0, 0.0, -1.0))
	# Боковые стенки по контуру
	for i in range(n):
		var p0 := pts[i]
		var p1 := pts[(i + 1) % n]
		var edge := p1 - p0
		var out_dir := Vector3(edge.y, -edge.x, 0.0)
		var f0 := Vector3(p0.x, p0.y, hd)
		var f1 := Vector3(p1.x, p1.y, hd)
		var b0 := Vector3(p0.x, p0.y, -hd)
		var b1 := Vector3(p1.x, p1.y, -hd)
		_append_oriented_tri(verts, f0, b0, b1, out_dir)
		_append_oriented_tri(verts, f0, b1, f1, out_dir)
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for ti in range(0, verts.size() - 2, 3):
		var va := verts[ti]
		var vb := verts[ti + 1]
		var vc := verts[ti + 2]
		var fn := (vc - va).cross(vb - va)
		var nn := fn.normalized() if fn.length_squared() > 1e-12 else Vector3.UP
		normals[ti] = nn
		normals[ti + 1] = nn
		normals[ti + 2] = nn
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

static func _hole_basis_from_normal(normal: Vector3, angle_deg: float) -> Basis:
	var z_axis := -normal.normalized()
	if z_axis.length_squared() < 1e-8:
		z_axis = Vector3.FORWARD
	var ref_up := Vector3.UP if absf(z_axis.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var x_axis := ref_up.cross(z_axis).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	var base_b := Basis(x_axis, y_axis, z_axis).orthonormalized()
	return base_b.rotated(z_axis, deg_to_rad(angle_deg))

func _hole_effective_normal(hit_normal: Vector3) -> Vector3:
	if _hole_view_dir and _cam != null and is_instance_valid(_cam):
		var cam_back := _cam.global_transform.basis.z.normalized()
		if cam_back.length_squared() >= 1e-8:
			return cam_back
	return hit_normal

func _obj_world_aabb_by_idx(i: int) -> Dictionary:
	var od: Dictionary = _data["objects"][i]
	var o_ty := str(od.get("type", ""))
	if i < _nodes.size() and _nodes[i] != null and is_instance_valid(_nodes[i]):
		var n0 := _nodes[i] as Node3D
		var items: Array = []
		_collect_target_meshes(n0, items)
		if not items.is_empty():
			var merged := AABB()
			var first := true
			for item in items:
				var m: Mesh = item[0] as Mesh
				var m_xf: Transform3D = item[1]
				var box := _calc_world_aabb(m_xf, m.get_aabb())
				merged = box if first else merged.merge(box)
				first = false
			return {"ok": true, "aabb": merged}
		if n0.get_child_count() > 0 and (n0.get_child(0) is MeshInstance3D):
			var mi := n0.get_child(0) as MeshInstance3D
			if mi.mesh != null:
				return {"ok": true, "aabb": _calc_world_aabb(mi.global_transform, mi.mesh.get_aabb())}
	var ok := IO.vec3(od.get("scale"), Vector3.ONE)
	var ob := Basis.from_euler(IO.vec3(od.get("rot"), Vector3.ZERO) * (PI / 180.0))
	var op := IO.vec3(od.get("pos"), Vector3.ZERO)
	var oxf := Transform3D(ob, op)
	var local_bb: AABB
	if o_ty == "baked":
		local_bb = _tpl_bounds(od.get("parts", []))
		local_bb = AABB(local_bb.position * ok, local_bb.size * ok)
	elif o_ty == "inst":
		var pid := str(od.get("part", ""))
		if PartLib.has_part(pid):
			var pbb: AABB = PartLib.get_part(pid).get("bb", AABB(-Vector3(0.5, 0.5, 0.5), Vector3.ONE))
			local_bb = AABB(pbb.position * ok, pbb.size * ok)
		else:
			local_bb = AABB(-ok * 0.5, ok)
	elif o_ty == "text":
		local_bb = IO.make_text_mesh(od).get_aabb()
	elif o_ty == "carved":
		var farr: PackedFloat32Array = od.get("v", PackedFloat32Array())
		if farr.size() < 3:
			return {"ok": false, "aabb": AABB()}
		var bmin := Vector3(INF, INF, INF)
		var bmax := Vector3(-INF, -INF, -INF)
		for vi in range(0, farr.size() - 2, 3):
			var v := Vector3(farr[vi], farr[vi + 1], farr[vi + 2])
			bmin = bmin.min(v)
			bmax = bmax.max(v)
		local_bb = AABB(bmin * ok, (bmax - bmin) * ok)
	else:
		local_bb = _opt_mesh_aabb(o_ty, ok)
	return {"ok": true, "aabb": _calc_world_aabb(oxf, local_bb)}

static func _is_hole_target_type(o_ty: String, od: Dictionary) -> bool:
	if o_ty == "light" or o_ty == "drone" or o_ty == "gate_sq" or o_ty == "gate_circle":
		return false
	if o_ty.begins_with("sig_") or o_ty.begins_with("pattern_") or o_ty.begins_with("oneway_"):
		return false
	if IO.is_freeze_spawn_type(o_ty) or o_ty == "duel_spawn_1" or o_ty == "duel_spawn_2" or o_ty == "duel_zone_box":
		return false
	if bool(od.get("cutter", false)):
		return false
	return true

func _punch_hole_at(hit_node: Node3D, hit_pos: Vector3, hit_normal: Vector3, shape_id: String, radius: float, angle_deg: float) -> bool:
	if _cut_busy or hit_node == null or not is_instance_valid(hit_node):
		return false
	var hit_idx: int = _node_idx.get(hit_node, -1)
	if hit_idx < 0:
		return false
	var total_objs: int = (_data["objects"] as Array).size()
	if hit_idx >= total_objs:
		return false
	var hit_od: Dictionary = _data["objects"][hit_idx]
	if not _is_hole_target_type(str(hit_od.get("type", "")), hit_od):
		return false

	# Собираем кандидатов: если объект в группе или в текущем выделении — пробиваем все пересекаемые объекты группы/выделения
	var cand_indices: Array[int] = []
	var rt: String = _grp_root(hit_idx)
	if rt != "":
		for k in range(total_objs):
			if _grp_root(k) == rt:
				cand_indices.append(k)
	elif _selected.has(hit_node) and _selected.size() > 1:
		for sn in _selected:
			if is_instance_valid(sn):
				var si: int = _node_idx.get(sn, -1)
				if si >= 0 and si < total_objs and not cand_indices.has(si):
					cand_indices.append(si)
	if cand_indices.is_empty():
		cand_indices.append(hit_idx)

	var eff_normal := _hole_effective_normal(hit_normal)
	var dir := -eff_normal.normalized()
	if dir.length_squared() < 1e-8:
		dir = Vector3.FORWARD

	# Вычисляем суммарную глубину сквозного канала по проекции AABB кандидатов на луч
	var t_min := INF
	var t_max := -INF
	var valid_cands: Array[int] = []
	var cand_aabbs := {}
	for ci in cand_indices:
		var od_c: Dictionary = _data["objects"][ci]
		if not _is_hole_target_type(str(od_c.get("type", "")), od_c):
			continue
		var bb_info := _obj_world_aabb_by_idx(ci)
		if not bool(bb_info["ok"]):
			continue
		var bb: AABB = bb_info["aabb"]
		cand_aabbs[ci] = bb
		valid_cands.append(ci)
		for corner_i in range(8):
			var c_pt := bb.get_endpoint(corner_i)
			var t_val := (c_pt - hit_pos).dot(dir)
			t_min = minf(t_min, t_val)
			t_max = maxf(t_max, t_val)

	if valid_cands.is_empty():
		return false

	var depth := maxf(2.0, (t_max - t_min) + 1.0)
	var center_t := (t_min + t_max) * 0.5
	var cutter_pos := hit_pos + dir * center_t
	var cutter_basis := _hole_basis_from_normal(eff_normal, angle_deg)
	var cutter_xf := Transform3D(cutter_basis, cutter_pos)
	var cutter_mesh := _build_hole_cutter_mesh(shape_id, radius, depth)
	if cutter_mesh.get_faces().size() < 3:
		return false

	var inv_cxf := cutter_xf.affine_inverse()
	var cutter_local_bb := AABB(Vector3(-radius * 1.2, -radius * 1.2, -depth * 0.5), Vector3(radius * 2.4, radius * 2.4, depth))
	var target_indices: Array[int] = []
	for ci in valid_cands:
		var bb: AABB = cand_aabbs[ci]
		var bb_in_cutter := _calc_world_aabb(inv_cxf, bb)
		if cutter_local_bb.intersects(bb_in_cutter):
			target_indices.append(ci)

	if target_indices.is_empty():
		return false

	var was_selected := {}
	for tidx in target_indices:
		if tidx < _nodes.size() and _nodes[tidx] != null and _selected.has(_nodes[tidx]):
			was_selected[tidx] = true

	_cut_busy = true
	await _prog_show(I18nScript.t("Punching hole"), I18nScript.t("Processing geometry..."), 15.0)

	_push_undo(I18nScript.t("Through hole"))

	var rem_indices: Array = []
	var new_carved_objs: Array = []
	var new_sel_flags: Array[bool] = []
	var comb_snap := 0.0008
	var total_h: int = target_indices.size()

	for hi_idx in range(total_h):
		var tidx: int = target_indices[hi_idx]
		if total_h > 1:
			await _prog_update_and_present(15.0 + 75.0 * (float(hi_idx) / float(total_h)), I18nScript.t("Processing geometry (%d/%d)...") % [hi_idx + 1, total_h])
		var tn: Node3D = _nodes[tidx] if (tidx < _nodes.size() and _nodes[tidx] != null) else _opt_thaw(tidx)
		if tn == null or not is_instance_valid(tn) or tn.get_child_count() == 0:
			continue
		var tod: Dictionary = _data["objects"][tidx]
		var tmi := tn.get_child(0) as MeshInstance3D
		var target_items: Array = []
		_collect_target_meshes(tn, target_items)
		if target_items.is_empty():
			if tmi == null or tmi.mesh == null:
				continue
			target_items.append([tmi.mesh, tmi.global_transform])

		var origin_off: Vector3 = hit_pos
		var comb := CSGCombiner3D.new()
		comb.layers = 0
		comb.snap = comb_snap

		for t_item in target_items:
			comb.add_child(_make_csg_mesh_node(t_item[0], t_item[1], origin_off, CSGShape3D.OPERATION_UNION, comb_snap))

		comb.add_child(_make_csg_mesh_node(cutter_mesh, cutter_xf, origin_off, CSGShape3D.OPERATION_SUBTRACTION, comb_snap))

		add_child(comb)
		comb._update_shape()
		var raw_res: ArrayMesh = comb.bake_static_mesh()
		comb.queue_free()
		if DisplayServer.get_name() != "headless":
			await get_tree().process_frame
			if not is_inside_tree():
				_prog_hide()
				_cut_busy = false
				return false

		if raw_res == null or raw_res.get_faces().size() < 3:
			rem_indices.append(tidx)
			continue

		var fcs := raw_res.get_faces()
		var opt_fcs := _simplify_carved_faces(fcs, IO.OPT2_BIG_COLL_MAX_TRIS, IO.MIN_MAP_OBJECT_SIZE)
		if opt_fcs.size() < 3:
			rem_indices.append(tidx)
			continue

		var bmin := Vector3(INF, INF, INF)
		var bmax := Vector3(-INF, -INF, -INF)
		for v in opt_fcs:
			var wv := v + origin_off
			bmin = bmin.min(wv)
			bmax = bmax.max(wv)
		var ctr := (bmin + bmax) * 0.5
		var sz := bmax - bmin
		if maxf(sz.x, maxf(sz.y, sz.z)) < IO.MIN_MAP_OBJECT_SIZE:
			rem_indices.append(tidx)
			continue

		var flat := PackedFloat32Array()
		var local_opt_fcs := PackedVector3Array()
		flat.resize(opt_fcs.size() * 3)
		local_opt_fcs.resize(opt_fcs.size())
		var w := 0
		var v_out := 0
		for t_i in range(0, opt_fcs.size() - 2, 3):
			var p0 := opt_fcs[t_i] + origin_off - ctr
			var p1 := opt_fcs[t_i + 1] + origin_off - ctr
			var p2 := opt_fcs[t_i + 2] + origin_off - ctr
			var lv0 := Vector3(snappedf(p0.x, 0.00001), snappedf(p0.y, 0.00001), snappedf(p0.z, 0.00001))
			var lv1 := Vector3(snappedf(p1.x, 0.00001), snappedf(p1.y, 0.00001), snappedf(p1.z, 0.00001))
			var lv2 := Vector3(snappedf(p2.x, 0.00001), snappedf(p2.y, 0.00001), snappedf(p2.z, 0.00001))
			if lv0 == lv1 or lv1 == lv2 or lv2 == lv0:
				continue
			local_opt_fcs[v_out] = lv0
			local_opt_fcs[v_out + 1] = lv1
			local_opt_fcs[v_out + 2] = lv2
			v_out += 3
			flat[w] = lv0.x; flat[w + 1] = lv0.y; flat[w + 2] = lv0.z
			flat[w + 3] = lv1.x; flat[w + 4] = lv1.y; flat[w + 5] = lv1.z
			flat[w + 6] = lv2.x; flat[w + 7] = lv2.y; flat[w + 8] = lv2.z
			w += 9
		local_opt_fcs.resize(v_out)
		flat.resize(w)
		if v_out < 3:
			rem_indices.append(tidx)
			continue

		var nd: Dictionary = {
			"type": "carved",
			"pos": [ctr.x, ctr.y, ctr.z],
			"rot": [0.0, 0.0, 0.0],
			"scale": [1.0, 1.0, 1.0],
			"color": tod.get("color", [0.72, 0.72, 0.74, 1.0]),
			"v": flat,
			"tex": IO.tex_of(tod),
			"gloss": IO.is_gloss_of(tod),
			"keep_grid": bool(tod.get("keep_grid", false)),
			"glow": float(tod.get("glow", 0.0))
		}
		if tod.has("tex_id") and str(tod.get("tex_id", "")) != "":
			nd["tex_id"] = str(tod["tex_id"])
			if tod.has("tex_scale"):
				nd["tex_scale"] = float(tod["tex_scale"])
			if tod.has("tex_rot"):
				nd["tex_rot"] = float(tod["tex_rot"])
			if tod.has("tex_tint"):
				nd["tex_tint"] = bool(tod["tex_tint"])
			if tod.has("tex_random"):
				nd["tex_random"] = bool(tod["tex_random"])
			if tod.has("tex_override_paint"):
				nd["tex_override_paint"] = bool(tod["tex_override_paint"])
		if tmi != null and IO.has_own_paint_data(tod):
			var soup := PixelPainter.extract_object_paint_soup(tod, tmi)
			var old_local_verts: PackedVector3Array = soup["verts"]
			var old_uvs: PackedVector2Array = soup["uvs"]
			if old_local_verts.size() >= 3 and old_uvs.size() == old_local_verts.size():
				var old_world_verts := PackedVector3Array()
				old_world_verts.resize(old_local_verts.size())
				var gxf := tmi.global_transform
				for ovi in range(old_local_verts.size()):
					old_world_verts[ovi] = gxf * old_local_verts[ovi]
				if tod.has("paint_webp") and str(tod.get("paint_webp", "")) != "":
					nd["paint_webp"] = str(tod["paint_webp"])
				if tod.has("paint_png") and str(tod.get("paint_png", "")) != "":
					nd["paint_png"] = str(tod["paint_png"])
				if tod.has("paint_glow_webp") and str(tod.get("paint_glow_webp", "")) != "":
					nd["paint_glow_webp"] = str(tod["paint_glow_webp"])
				if tod.has("paint_filter"):
					nd["paint_filter"] = str(tod["paint_filter"])
				if tod.has("paint_layered"):
					nd["paint_layered"] = bool(tod["paint_layered"])
				if tod.has("paint_max_dim"):
					nd["paint_max_dim"] = int(tod["paint_max_dim"])
				if tod.has("paint_v"):
					nd["paint_v"] = int(tod["paint_v"])
				PixelPainter.reunwrap_and_remap_paint(nd, local_opt_fcs, PackedVector2Array(), old_world_verts, old_uvs, ctr)
		if tod.has("name"):
			nd["name"] = str(tod["name"])
		if tod.has("group"):
			nd["group"] = (tod["group"] as Array).duplicate()
		if tod.has("layer"):
			nd["layer"] = tod["layer"]

		rem_indices.append(tidx)
		new_carved_objs.append(nd)
		new_sel_flags.append(was_selected.has(tidx))

	if rem_indices.is_empty():
		_prog_hide()
		_cut_busy = false
		return false

	# Снимаем старое выделение с удаляемых узлов
	for tidx in rem_indices:
		if tidx < _nodes.size() and _nodes[tidx] != null and _selected.has(_nodes[tidx]):
			_mark_sel(_nodes[tidx], false)
			_selected.erase(_nodes[tidx])

	_remove_many(rem_indices)

	for ci in range(new_carved_objs.size()):
		var cobj: Dictionary = new_carved_objs[ci]
		(_data["objects"] as Array).append(cobj)
		var cnode := _spawn_node(cobj)
		if cnode != null and new_sel_flags[ci]:
			_selected.append(cnode)
			_mark_sel(cnode, true)

	_mark_dirty()
	_refresh_layers()
	_prog_update(100.0, I18nScript.t("Done!"))
	_prog_hide()
	_cut_busy = false
	return true

func _hole_ensure_preview() -> void:
	if _hole_preview != null and is_instance_valid(_hole_preview):
		return
	_hole_preview = MeshInstance3D.new()
	_hole_preview.name = "HolePreview"
	_hole_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.25, 0.25, 0.28)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.render_priority = 10
	_hole_preview.material_override = mat
	var wire := MeshInstance3D.new()
	wire.name = "HolePreviewWire"
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(1.0, 0.9, 0.35, 0.95)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.no_depth_test = true
	wmat.render_priority = 11
	wire.material_override = wmat
	_hole_preview.add_child(wire)
	_hole_preview.visible = false
	add_child(_hole_preview)

static func _build_hole_wire_mesh(shape_id: String, radius: float, depth: float) -> ArrayMesh:
	var pts := _hole_profile_2d(shape_id, radius)
	var n := pts.size()
	if n < 3:
		return ArrayMesh.new()
	var hd := maxf(depth, 0.2) * 0.5
	var lines := PackedVector3Array()
	for i in range(n):
		var p0 := pts[i]
		var p1 := pts[(i + 1) % n]
		# Передний контур
		lines.append(Vector3(p0.x, p0.y, hd))
		lines.append(Vector3(p1.x, p1.y, hd))
		# Задний контур
		lines.append(Vector3(p0.x, p0.y, -hd))
		lines.append(Vector3(p1.x, p1.y, -hd))
		# Продольное ребро
		lines.append(Vector3(p0.x, p0.y, hd))
		lines.append(Vector3(p0.x, p0.y, -hd))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = lines
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	return am

func _hole_hide_preview() -> void:
	if _hole_preview != null and is_instance_valid(_hole_preview):
		_hole_preview.visible = false

func _hole_update_preview_mesh() -> void:
	_hole_ensure_preview()
	if _hole_preview_shape == _hole_shape and is_equal_approx(_hole_preview_radius, _hole_radius) and _hole_preview.mesh != null:
		return
	_hole_preview_shape = _hole_shape
	_hole_preview_radius = _hole_radius
	_hole_preview.mesh = _build_hole_cutter_mesh(_hole_shape, _hole_radius, 1.0)
	var wire := _hole_preview.get_node_or_null("HolePreviewWire") as MeshInstance3D
	if wire != null:
		wire.mesh = _build_hole_wire_mesh(_hole_shape, _hole_radius, 1.0)

func _hole_preview_update() -> void:
	if _tool != TOOL.DELETE or not _hole_mode or (_ui_mode != UI.NONE and _ui_mode != UI.LAYERS) or _rmb:
		_hole_hide_preview()
		return
	var r := _ray()
	if r.is_empty():
		_hole_hide_preview()
		return
	var hi := _opt2_ray_resolve()
	if hi < 0 or hi >= (_data["objects"] as Array).size():
		_hole_hide_preview()
		return
	var od: Dictionary = _data["objects"][hi]
	if not _is_hole_target_type(str(od.get("type", "")), od):
		_hole_hide_preview()
		return
	_hole_update_preview_mesh()
	var hit_pos: Vector3 = r["position"]
	var eff_nrm := _hole_effective_normal(r["normal"])
	var dir := -eff_nrm.normalized()
	if dir.length_squared() < 1e-8:
		dir = Vector3.FORWARD

	# Вычисляем сквозную глубину по AABB объекта (или группы/выделения), чтобы силуэт выходил с обеих сторон
	var total_objs: int = (_data["objects"] as Array).size()
	var cand_indices: Array[int] = []
	var rt: String = _grp_root(hi)
	if rt != "":
		for k in range(total_objs):
			if _grp_root(k) == rt:
				cand_indices.append(k)
	elif hi < _nodes.size() and _nodes[hi] != null and _selected.has(_nodes[hi]) and _selected.size() > 1:
		for sn in _selected:
			if is_instance_valid(sn):
				var si: int = _node_idx.get(sn, -1)
				if si >= 0 and si < total_objs and not cand_indices.has(si):
					cand_indices.append(si)
	if cand_indices.is_empty():
		cand_indices.append(hi)

	var t_max := 0.5
	for ci in cand_indices:
		var bb_info := _obj_world_aabb_by_idx(ci)
		if not bool(bb_info["ok"]):
			continue
		var bb: AABB = bb_info["aabb"]
		for corner_i in range(8):
			var t_val := (bb.get_endpoint(corner_i) - hit_pos).dot(dir)
			t_max = maxf(t_max, t_val)

	# Начало силуэта — у самой точки входа (+0.12 м наружу), конец — реальный выход из целевой материи по обратному лучу (+0.12 м наружу)
	var t_start := -0.12
	var t_end := 0.6
	var space := get_world_3d().direct_space_state
	var ray_cur := hit_pos + dir * (t_max + 0.5)
	var ray_to := hit_pos + dir * 0.01
	for _step in range(12):
		if ray_cur.distance_squared_to(ray_to) < 1e-4:
			break
		var bq := PhysicsRayQueryParameters3D.create(ray_cur, ray_to)
		var br := space.intersect_ray(bq)
		if br.is_empty():
			break
		var br_pos: Vector3 = br["position"]
		var br_idx := _opt_idx_of_ray(br)
		if br_idx >= 0 and cand_indices.has(br_idx):
			var back_t: float = (br_pos - hit_pos).dot(dir)
			if back_t > 0.02:
				t_end = back_t + 0.12
			break
		# Проходим сквозь чужие объекты (пол, соседние стены) на 2 см ближе к точке входа
		ray_cur = br_pos + (ray_to - ray_cur).normalized() * 0.02

	var depth := maxf(0.35, t_end - t_start)
	var center_pos := hit_pos + dir * ((t_start + t_end) * 0.5)

	var b := _hole_basis_from_normal(eff_nrm, _hole_angle).scaled_local(Vector3(1.0, 1.0, depth))
	_hole_preview.global_transform = Transform3D(b, center_pos)
	_hole_preview.visible = true

func _hole_wheel(up: bool) -> void:
	_hole_radius = clampf(_hole_radius * (1.12 if up else 1.0 / 1.12), 0.1, 15.0)
	_hole_preview_radius = -1.0
	_hole_preview_update()
	_say(I18nScript.t("Hole diameter: %.2f m") % (_hole_radius * 2.0), 1.0)

func _hole_click() -> void:
	if _cut_busy:
		return
	var r := _ray()
	if r.is_empty():
		return
	var hi := _opt2_ray_resolve()
	if hi < 0:
		return
	var hn := _opt2_node_of(hi) as Node3D
	if hn == null:
		return
	if await _punch_hole_at(hn, r["position"], r["normal"], _hole_shape, _hole_radius, _hole_angle):
		_hole_preview_update()
		_say(I18nScript.t("Hole punched!"), 1.5)

func _toggle_hole_mode(force_state: int = -1) -> void:
	var next := (not _hole_mode) if force_state < 0 else (force_state != 0)
	if next == _hole_mode:
		return
	_hole_mode = next
	if not _hole_mode:
		_hole_hide_preview()
	else:
		_del_mark(_del_hover, false)
		_del_hover = null
	if _hole_panel != null and is_instance_valid(_hole_panel):
		_hole_panel.visible = _hole_mode and _tool == TOOL.DELETE and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS)
	if _hole_toggle_btn != null and is_instance_valid(_hole_toggle_btn):
		_hole_toggle_btn.button_pressed = _hole_mode
		_hole_toggle_btn.theme_type_variation = &"ButtonDanger" if _hole_mode else &"ButtonSecondary"
	_refresh_hint()
	if force_state < 0:
		_say(I18nScript.t("Hole mode: ON (LMB — punch, Wheel — size)") if _hole_mode else I18nScript.t("Hole mode: OFF"), 2.0)
