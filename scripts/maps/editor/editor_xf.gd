extends "res://scripts/maps/editor/editor_giz.gd"

func _bs_delete() -> void:
	var box := _bs_box.grow(0.001)
	var boxes: Array = _opt_bs_build(_data["objects"] as Array)
	var gone: Array = []
	var gone_nodes: Array = []
	var gset := {}
	for i in range(_nodes.size()):
		var n0 = _nodes[i]
		if n0 == null:
			if _frozen.has(i) and box.encloses(boxes[i] as AABB):
				gone.append(i)
		elif _bs_inside(n0 as Node3D, box):
			gone.append(i)
			gone_nodes.append(n0)
			gset[n0] = true
	var keep: Array = _selected.filter(func(n): return not gset.has(n))
	_selected = gone_nodes
	_bs_end()
	if gone.is_empty():
		_selected = keep
		return
	_push_undo(I18nScript.t("Delete selection", &"ed_undo"))
	_remove_many(gone)
	_selected = keep

func _bs_cancel() -> void:
	for n in _bs_in:
		_selected.erase(n)
		_mark_sel(n, false)
	_bs_end()

func _bs_live() -> void:
	var box := _bs_box.grow(0.001)
	var objs: Array = _data["objects"]
	var now_ms := Time.get_ticks_msec()
	if _opt_bs_boxes.size() != objs.size() or now_ms - _opt_bs_t > 400:
		_opt_bs_boxes = _opt_bs_build(objs)
	_opt_bs_t = now_ms
	var t0 := Time.get_ticks_usec()
	var more := false
	for i in range(_nodes.size()):
		var n0 = _nodes[i]
		var fresh := false
		if n0 == null:
			if not _frozen.has(i) or not box.intersects((_opt_bs_boxes[i] as AABB).grow(0.25)):
				continue
			if Time.get_ticks_usec() - t0 > 6000:
				more = true
				continue
			n0 = _opt_thaw(i)
			if n0 == null:
				continue
			fresh = true
		var n := n0 as Node3D
		var inside := _bs_inside(n, box)
		var was := _bs_in.has(n)
		if inside and not was and not _selected.has(n):
			_bs_in.append(n)
			_selected.append(n)
			_mark_sel(n, true)
		elif was and not inside:
			_bs_in.erase(n)
			_selected.erase(n)
			_mark_sel(n, false)
			_opt_refreeze_later(n)
		elif fresh and not inside:
			_opt_refreeze_later(n)
	if more and not _opt_bs_more:
		_opt_bs_more = true
		get_tree().create_timer(0.03).timeout.connect(_opt_bs_drain)

func _opt_bs_drain() -> void:
	_opt_bs_more = false
	_bs_live()

func _opt_bs_build(objs: Array) -> Array:
	var out: Array = []
	out.resize(objs.size())
	for i in range(objs.size()):
		if i < _nodes.size() and _nodes[i] == null:
			out[i] = _opt_obj_aabb(objs[i] as Dictionary)
		else:
			out[i] = AABB()
	return out

func _opt_obj_aabb(o: Dictionary) -> AABB:
	var p := IO.vec3(o.get("pos"), Vector3.ZERO)
	var sc := IO.vec3(o.get("scale"), Vector3.ONE).abs()
	var hs := sc * 0.5
	var ty := str(o.get("type", "block"))
	var center_off := Vector3.ZERO
	if ty == "baked":
		var bb := _tpl_bounds(o.get("parts", []))
		hs = bb.size * 0.5 * sc
		center_off = bb.get_center() * sc
	elif ty == "inst":
		var pid := str(o.get("part", ""))
		if PartLib.has_part(pid):
			var pbb: AABB = PartLib.get_part(pid).get("bb", AABB(-Vector3(0.5, 0.5, 0.5), Vector3.ONE))
			hs = pbb.size * 0.5 * sc
			center_off = pbb.get_center() * sc
	var rb := Basis.from_euler(IO.vec3(o.get("rot"), Vector3.ZERO) * (PI / 180.0))
	var h := Vector3(
		absf(rb.x.x) * hs.x + absf(rb.y.x) * hs.y + absf(rb.z.x) * hs.z,
		absf(rb.x.y) * hs.x + absf(rb.y.y) * hs.y + absf(rb.z.y) * hs.z,
		absf(rb.x.z) * hs.x + absf(rb.y.z) * hs.y + absf(rb.z.z) * hs.z)
	var ctr := p + rb * center_off
	return AABB(ctr - h, h * 2.0)

func _bs_inside(n: Node3D, box: AABB) -> bool:
	if not is_instance_valid(n) or not n.visible:
		return false
	if n.get_child_count() == 0 or not (n.get_child(0) is MeshInstance3D):
		return false
	var bb: AABB = n.global_transform * (n.get_child(0) as MeshInstance3D).mesh.get_aabb()
	return box.encloses(bb)

func _bs_bone_pos() -> Vector3:
	var c := _bs_box.get_center()
	var cx := _cam.global_transform.basis.x
	var ext := (absf(cx.x) * _bs_box.size.x + absf(cx.y) * _bs_box.size.y + absf(cx.z) * _bs_box.size.z) * 0.5
	return c + cx * (ext + 1.3 * _giz_scale(c))

func _bs_end() -> void:
	_bs_on = false
	_bs_drag = -1
	if _bs_root != null:
		_bs_root.queue_free()
		_bs_root = null
	_bs_hs.clear()
	_bs_mesh = null
	_bs_lines = null
	_bs_bone = null
	_bs_in.clear()
	_bs_last = AABB()

func _bs_apply() -> void:
	var box := _bs_box.grow(0.001)
	var cnt := 0
	for n0 in _nodes:
		var n := n0 as Node3D
		if not is_instance_valid(n) or not n.visible or _selected.has(n):
			continue
		if n.get_child_count() == 0 or not (n.get_child(0) is MeshInstance3D):
			continue
		var bb: AABB = n.global_transform * (n.get_child(0) as MeshInstance3D).mesh.get_aabb()
		if box.encloses(bb):
			_selected.append(n)
			_mark_sel(n, true)
			cnt += 1
	var bs_n := _bs_in.size()
	_bs_end()
	_update_bake_suggestion()
	_say(I18nScript.t("Selected objects: %d") % bs_n)

func _bs_update() -> void:
	if _bs_drag == 6:
		var bo := _cam.project_ray_origin(_mpos())
		var bd := _cam.project_ray_normal(_mpos())
		var bh := _ray_plane(bo, bd, _bs_c0, -_cam.global_transform.basis.z)
		var bdl := bh - _bs_f0
		if _snap:
			bdl = bdl.snapped(Vector3(SNAP, SNAP, SNAP))
		_bs_box = AABB(_bs_p0 + bdl, _bs_box.size)
		return
	var a := floori(_bs_drag / 2.0)
	var o := _cam.project_ray_origin(_mpos())
	var d := _cam.project_ray_normal(_mpos())
	var t := _axis_t(o, d, _bs_c0, AXES[a])
	if t == INF:
		return
	var v: float = _bs_c0[a] + t
	if _snap:
		v = snappedf(v, SNAP)
	var lo: float = _bs_box.position[a]
	var hi: float = lo + _bs_box.size[a]
	if _bs_drag % 2 == 0:
		hi = maxf(v, lo + SNAP)
	else:
		lo = minf(v, hi - SNAP)
	var p := _bs_box.position
	var s := _bs_box.size
	p[a] = lo
	s[a] = hi - lo
	_bs_box = AABB(p, s)

func _bs_depth_step(d: float) -> void:
	var f := -_cam.global_transform.basis.z
	var o := _cam.project_ray_origin(_mpos())
	var rd := _cam.project_ray_normal(_mpos())
	_bs_p0 += f * d
	_bs_c0 += f * d
	_bs_f0 = _ray_plane(o, rd, _bs_c0, -f)
	_bs_update()

func _bs_press() -> void:
	var o := _cam.project_ray_origin(_mpos())
	var d := _cam.project_ray_normal(_mpos())
	var bpc := _bs_box.get_center()
	if _ray_sphere(o, d, _bs_bone_pos(), 0.25 * _giz_scale(bpc)) >= 0.0:
		_bs_drag = 6
		_bs_c0 = bpc
		_bs_p0 = _bs_box.position
		_bs_f0 = _ray_plane(o, d, bpc, -_cam.global_transform.basis.z)
		return
	var best := INF
	_bs_drag = -1
	for f in range(6):
		var hn := _bs_hs[f] as Node3D
		var t := _ray_sphere(o, d, hn.position, 0.3 * hn.scale.x)
		if t >= 0.0 and t < best:
			best = t
			_bs_drag = f
	_bs_c0 = _bs_box.get_center()

func _bs_refresh() -> void:
	if _bs_root == null:
		return
	var c := _bs_box.get_center()
	_bs_mesh.position = c
	_bs_mesh.scale = _bs_box.size
	_bs_lines.position = c
	_bs_lines.scale = _bs_box.size
	for f in range(6):
		var a := floori(f / 2.0)
		var sg := 1.0 if f % 2 == 0 else -1.0
		var hn := _bs_hs[f] as Node3D
		hn.position = c + AXES[a] * sg * _bs_box.size[a] * 0.5
		hn.scale = Vector3.ONE * clampf(_cam.global_position.distance_to(hn.position) * 0.04, 1.0, 6.0)
	_bs_bone.position = _bs_bone_pos()
	_bs_bone.scale = Vector3.ONE * _giz_scale(c)
	if _bs_box != _bs_last:
		_bs_last = _bs_box
		_bs_live()

func _update_bs_appearance() -> void:
	if _bs_mesh != null and is_instance_valid(_bs_mesh) and _bs_mesh.material_override is StandardMaterial3D:
		(_bs_mesh.material_override as StandardMaterial3D).albedo_color = Color(_bs_color.r, _bs_color.g, _bs_color.b, _bs_alpha)
	if _bs_lines != null and is_instance_valid(_bs_lines) and _bs_lines.material_override is StandardMaterial3D:
		var line_a: float = clampf(_bs_alpha + 0.32, 0.25, 0.95)
		(_bs_lines.material_override as StandardMaterial3D).albedo_color = Color(_bs_color.r, _bs_color.g, _bs_color.b, line_a)

func _bs_start() -> void:
	_set_tool(TOOL.SELECT)
	var cen := get_viewport().get_visible_rect().size * 0.5
	var ro := _cam.project_ray_origin(cen)
	var rd := _cam.project_ray_normal(cen)
	var rq := PhysicsRayQueryParameters3D.create(ro, ro + rd * REACH)
	var rh := get_world_3d().direct_space_state.intersect_ray(rq)
	var c: Vector3 = (rh["position"] as Vector3) if not rh.is_empty() else ro + rd * 8.0
	if _snap:
		c = c.snapped(Vector3(SNAP, SNAP, SNAP))
	_bs_in.clear()
	_bs_last = AABB()
	_bs_box = AABB(c - Vector3(2.0, 2.0, 2.0), Vector3(4.0, 4.0, 4.0))
	_bs_root = Node3D.new()
	add_child(_bs_root)
	_bs_mesh = MeshInstance3D.new()
	_bs_mesh.ignore_occlusion_culling = true
	_bs_mesh.extra_cull_margin = 64.0
	_bs_mesh.mesh = BoxMesh.new()
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bs_mesh.material_override = bm
	_bs_root.add_child(_bs_mesh)
	_bs_hs.clear()
	for f in range(6):
		var h := MeshInstance3D.new()
		h.ignore_occlusion_culling = true
		h.extra_cull_margin = 64.0
		var sm := SphereMesh.new()
		sm.radius = 0.25
		sm.height = 0.5
		h.mesh = sm
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.no_depth_test = true
		hm.albedo_color = AXIS_COLS[floori(f / 2.0)]
		h.material_override = hm
		_bs_root.add_child(h)
		_bs_hs.append(h)
	var lv: PackedVector3Array = PackedVector3Array()
	for a in range(3):
		var b := (a + 1) % 3
		var cx := (a + 2) % 3
		for sb in [-0.5, 0.5]:
			for sc in [-0.5, 0.5]:
				var p0 := Vector3.ZERO
				p0[a] = -0.5
				p0[b] = sb
				p0[cx] = sc
				var p1 := p0
				p1[a] = 0.5
				lv.append(p0)
				lv.append(p1)
	var la: Array = []
	la.resize(Mesh.ARRAY_MAX)
	la[Mesh.ARRAY_VERTEX] = lv
	var lmesh := ArrayMesh.new()
	lmesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, la)
	_bs_lines = MeshInstance3D.new()
	_bs_lines.ignore_occlusion_culling = true
	_bs_lines.extra_cull_margin = 64.0
	_bs_lines.mesh = lmesh
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bs_lines.material_override = lmat
	_update_bs_appearance()
	_bs_root.add_child(_bs_lines)
	_bs_bone = Node3D.new()
	var bo_a := SphereMesh.new()
	bo_a.radius = 0.21
	bo_a.height = 0.42
	var bo_b := SphereMesh.new()
	bo_b.radius = 0.16
	bo_b.height = 0.32
	var bo_o := _giz_mesh(bo_a, Color(0.0, 0.0, 0.0))
	(bo_o.material_override as StandardMaterial3D).render_priority = 99
	_bs_bone.add_child(bo_o)
	_bs_bone.add_child(_giz_mesh(bo_b, Color(0.2, 0.95, 1.0)))
	_bs_root.add_child(_bs_bone)
	_bs_on = true
	_bs_refresh()
	_say(I18nScript.t("Box: face balls — resize, side handle — move. Enter / [%s] — done, [%s] — cancel, [%s] — delete inside box") % [_kn("box_sel"), _kn("deselect"), _kn("delete_sel")], 5.0)

func _cancel_mode() -> void:
	if _tool == TOOL.BUILD:
		_select_type("nothing")
	elif _tool == TOOL.RULER:
		if _ruler_state != 0:
			_ruler_clear()
		else:
			_set_tool(TOOL.SELECT)
	elif _tool != TOOL.SELECT:
		_set_tool(TOOL.SELECT)
	else:
		_clear_sel()

func _toggle_tool(t: int) -> void:
	if _tool == t and t != TOOL.SELECT:
		_set_tool(TOOL.SELECT)
	else:
		_set_tool(t)

func _opt_set_coll(n: Variant, on: bool) -> void:
	if not is_instance_valid(n):
		return
	var nd := n as Node
	if nd == null:
		return
	var shapes := nd.find_children("*", "CollisionShape3D", true, false)
	if nd is CollisionShape3D:
		shapes.append(nd)
	for ch in shapes:
		var cs := ch as CollisionShape3D
		if cs == null:
			continue
		if on:
			if cs.has_meta("opt_cd"):
				cs.remove_meta("opt_cd")
				cs.disabled = false
		elif not cs.disabled:
			cs.set_meta("opt_cd", true)
			cs.disabled = true

func _opt_shape_for(ty: String, mesh: Mesh, sc: Vector3) -> Shape3D:
	if ty == "text" or ty == "pipe":
		var ct := ConcavePolygonShape3D.new()
		ct.set_faces(mesh.get_faces())
		ct.backface_collision = true
		return ct
	if ty == "block" or ty == "slab" or ty == "wall" or ty == "beam":
		if _opt_fs_cache.size() > OPT_CACHE_MAX:
			_opt_fs_cache.clear()
		return IO._fast_shape(ty, sc, _opt_fs_cache)
	var key := "%s|%.4f|%.4f|%.4f" % [ty, sc.x, sc.y, sc.z]
	if _opt_cvx_cache.has(key):
		return _opt_cvx_cache[key]
	if _opt_cvx_cache.size() > OPT_CACHE_MAX:
		_opt_cvx_cache.clear()
	var sh: Shape3D
	if ty == "ring":
		var cc := ConcavePolygonShape3D.new()
		cc.set_faces(mesh.get_faces())
		cc.backface_collision = true
		sh = cc
	elif ty == "carved":
		var faces := mesh.get_faces()
		var tri_cnt := int(faces.size() / 3)
		var aabb := mesh.get_aabb()
		var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		if max_dim > IO.DRONE_COLL_SIZE or tri_cnt <= IO.OPT2_CARVED_EXACT_MAX_TRIS:
			var cc := ConcavePolygonShape3D.new()
			cc.set_faces(faces)
			cc.backface_collision = true
			return cc
		else:
			return mesh.create_convex_shape()
	else:
		sh = mesh.create_convex_shape()
	_opt_cvx_cache[key] = sh
	return sh

func _opt_rebuild(old: Node3D) -> void:
	var i: int = _node_idx.get(old, -1)
	if i < 0 or i >= _nodes.size() or _nodes[i] != old:
		return
	var nn: Node3D = IO.build_object(_data["objects"][i], true, false, true, true)
	add_child(nn)
	_nodes[i] = nn
	_node_idx.erase(old)
	_node_idx[nn] = i
	if bool((_data["objects"][i] as Dictionary).get("hid", false)):
		_apply_hid(i)
	var si := _selected.find(old)
	if si >= 0:
		_selected[si] = nn
	if _cut_mode and old == _cut_node:
		_cut_node = nn
		_apply_cutter_material(nn)
		_cut_preview_dirty = true
		_cut_preview_dirty_ms = Time.get_ticks_msec()
	old.queue_free()
	if si >= 0:
		_mark_sel(nn, true)

func _opt_pump(force: bool = false) -> void:
	if _opt_q.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	while _opt_q_pos < _opt_q.size():
		var old: Variant = _opt_q[_opt_q_pos]
		_opt_q_pos += 1
		if is_instance_valid(old):
			_opt_rebuild(old as Node3D)
		if not force and Time.get_ticks_usec() - t0 > OPT_PUMP_US:
			break
	if _opt_q_pos >= _opt_q.size():
		_opt_q.clear()
		_opt_q_pos = 0
	_opt_box_dirty()

func _xf_commit() -> void:
	_drag_axis = -1
	_opt_xf_live = false
	_opt_box_dirty()
	_opt2_pk_sig = []
	_opt2_pk_live.clear()
	if not _xf_pushed:
		_opt2_ju_defer = []
		for e0 in _xf_orig:
			_opt_set_coll(e0["n"], true)
		return
	_xf_pushed = false
	_opt2_undo_commit(_opt2_ju_lbl)
	for e in _xf_orig:
		var i: int = e["i"]
		if i == -998:
			_apply_bounds_data_live(true)
			_opt_box_dirty()
			continue
		if i == -999:
			_sprint_rebuild_finish_marker()
			_sprint_save_current_run()
			_opt_box_dirty()
			continue
		if i < 0:
			continue
		if i >= _nodes.size() or _nodes[i] != e["n"]:
			_opt_set_coll(e["n"], true)
			continue
		var oty := str((_data["objects"][i] as Dictionary).get("type", "block"))
		if oty == "light" or oty == "drone" or IO.is_freeze_spawn_type(oty):
			continue
		var n_in := _nodes[i] as Node3D
		if oty != "baked" and oty != "inst" and oty != "freeze_spawn_blue" and oty != "freeze_spawn_orange":
			var mi_in := n_in.get_child(0) as MeshInstance3D if n_in.get_child_count() > 0 and n_in.get_child(0) is MeshInstance3D else null
			var cs_in := n_in.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if cs_in == null:
				for ch in n_in.get_children():
					if ch is CollisionShape3D:
						cs_in = ch as CollisionShape3D
						break
			if mi_in != null and cs_in != null:
				var od_in: Dictionary = _data["objects"][i]
				var sc_in: Vector3 = IO.vec3(od_in.get("scale"), Vector3.ONE)
				var has_paint_in: bool = IO.has_own_paint_data(od_in)
				var use_grid_in: bool = (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS
				n_in.scale = Vector3.ONE
				if oty == "carved":
					var vs_in := IO.opt2_flat_to_soup(od_in.get("v"))
					var orig_sc_v: Vector3 = e.get("scale", sc_in)
					for vi in range(vs_in.size()):
						vs_in[vi] *= sc_in
					od_in["v"] = IO.opt2_soup_to_flat(vs_in)
					od_in["scale"] = [1.0, 1.0, 1.0]
					if has_paint_in:
						var old_c_uvs := PixelPainter.from_flat_uv(od_in.get("paint_uv", []))
						if (sc_in - Vector3.ONE).length_squared() > 0.0001 or (sc_in - orig_sc_v).length_squared() > 0.0001 or old_c_uvs.size() != vs_in.size():
							if old_c_uvs.size() == vs_in.size():
								PixelPainter.reunwrap_and_remap_paint(od_in, vs_in, old_c_uvs)
							else:
								var soup_c := PixelPainter.extract_object_paint_soup(od_in, mi_in)
								var old_cv: PackedVector3Array = soup_c["verts"]
								var old_cuv: PackedVector2Array = soup_c["uvs"]
								if old_cuv.size() == vs_in.size():
									PixelPainter.reunwrap_and_remap_paint(od_in, vs_in, old_cuv)
								elif old_cv.size() >= 3 and old_cuv.size() == old_cv.size():
									PixelPainter.reunwrap_and_remap_paint(od_in, vs_in, PackedVector2Array(), old_cv, old_cuv, Vector3.ZERO, true)
								else:
									PixelPainter.reunwrap_and_remap_paint(od_in, vs_in, old_c_uvs)
						mi_in.mesh = IO.make_carved_mesh(od_in["v"], od_in.get("paint_uv", []))
					else:
						od_in.erase("paint_uv")
						if vs_in.size() >= 3:
							var tmp_arr := []
							tmp_arr.resize(Mesh.ARRAY_MAX)
							tmp_arr[Mesh.ARRAY_VERTEX] = vs_in
							var tmp_m := ArrayMesh.new()
							tmp_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp_arr)
							var unwrap_res := PixelPainter.unwrap_mesh_charts(tmp_m)
							var unwrapped_uvs: PackedVector2Array = unwrap_res.get("uvs", PackedVector2Array())
							if unwrapped_uvs.size() == vs_in.size():
								od_in["paint_uv"] = PixelPainter.to_flat_uv(unwrapped_uvs)
								od_in["paint_box"] = false
								od_in["paint_unwrapped"] = true
								od_in["paint_v"] = 2
						mi_in.mesh = IO.make_carved_mesh(od_in["v"], od_in.get("paint_uv", []))
					sc_in = Vector3.ONE
				elif has_paint_in:
					if PixelPainter.is_box_type(oty):
						var bsz := PixelPainter.get_box_size(oty, sc_in)
						var orig_sc_v: Vector3 = e.get("scale", sc_in)
						var old_bsz := PixelPainter.get_box_size(oty, orig_sc_v)
						var psz := old_bsz
						if od_in.has("paint_size"):
							var stored_ps := IO.vec3(od_in["paint_size"], old_bsz)
							if (stored_ps - bsz).length_squared() > 0.0001:
								psz = stored_ps
						if (bsz - psz).length_squared() > 0.0001:
							PixelPainter.resample_painted_object(od_in, bsz, psz)
						var pv_in := int(od_in.get("paint_v", 2))
						var pv_pad := PixelPainter.box_pad_for_paint_v(pv_in)
						var is_smart_in := pv_in >= 4
						var max_d_in := int(od_in.get("paint_max_dim", PixelPainter.calc_smart_canvas_max_dim(bsz))) if is_smart_in else 2048
						mi_in.mesh = PixelPainter.create_unwrapped_box_mesh(bsz, bsz, pv_pad, max_d_in, is_smart_in)
					else:
						var old_m_uvs := PixelPainter.from_flat_uv(od_in.get("paint_uv", []))
						var base_m: Mesh = IO.make_text_mesh(od_in) if oty == "text" else (IO.make_pipe_mesh(sc_in, IO.pipe_wall_of(od_in)) if oty == "pipe" else IO.make_mesh(oty, sc_in))
						var faces_m := base_m.get_faces()
						var orig_sc_v: Vector3 = e.get("scale", sc_in)
						if ((sc_in - orig_sc_v).length_squared() > 0.0001 and faces_m.size() >= 3) or (old_m_uvs.size() != faces_m.size() and faces_m.size() >= 3):
							var prev_m: Mesh = mi_in.mesh
							var prev_faces := prev_m.get_faces() if prev_m != null else PackedVector3Array()
							if old_m_uvs.size() == faces_m.size():
								PixelPainter.reunwrap_and_remap_paint(od_in, faces_m, old_m_uvs)
							else:
								var prev_uvs := old_m_uvs
								if prev_uvs.size() != prev_faces.size():
									var soup_m := PixelPainter.extract_object_paint_soup(od_in, mi_in)
									if (soup_m["verts"] as PackedVector3Array).size() >= 3 and (soup_m["uvs"] as PackedVector2Array).size() == (soup_m["verts"] as PackedVector3Array).size():
										prev_faces = soup_m["verts"]
										prev_uvs = soup_m["uvs"]
								PixelPainter.reunwrap_and_remap_paint(od_in, faces_m, PackedVector2Array(), prev_faces, prev_uvs, Vector3.ZERO, true)
						mi_in.mesh = PixelPainter.create_unwrapped_complex_mesh(oty, sc_in, od_in.get("paint_uv", []), od_in)
				else:
					mi_in.mesh = IO.make_text_mesh(od_in) if oty == "text" else (IO.make_pipe_mesh(sc_in, IO.pipe_wall_of(od_in)) if oty == "pipe" else IO.make_mesh(oty, sc_in))
				for ch in n_in.get_children():
					if ch is OccluderInstance3D:
						ch.queue_free()
				if oty == "gate_sq" or oty == "gate_circle" or oty.begins_with("sig_") or oty.begins_with("pattern_") or oty.begins_with("oneway_") or oty.begins_with("duel_role_door_"):
					IO.update_airlock_labels(n_in, sc_in)
				if oty == "carved":
					for ch in n_in.get_children():
						if ch is CollisionShape3D and ch != cs_in:
							n_in.remove_child(ch)
							ch.queue_free()
				cs_in.shape = _opt_shape_for(oty, mi_in.mesh, sc_in)
				_opt_set_coll(n_in, true)
				if (_cut_mode and n_in == _cut_node) or bool(od_in.get("cutter", false)):
					_apply_cutter_material(n_in)
					_cut_preview_dirty = true
					_cut_preview_dirty_ms = Time.get_ticks_msec()
					continue
				if has_paint_in and IO.is_paint_layered(od_in):
					IO.apply_painted_material_to_mesh(mi_in, od_in, sc_in, oty, IO.to_color(od_in.get("color")), false, use_grid_in, false)
					if _selected.has(n_in):
						_mark_sel(n_in, true)
					continue
				var mt_in := mi_in.material_override as StandardMaterial3D
				if mt_in != null:
					mt_in = mt_in.duplicate() as StandardMaterial3D
					mi_in.material_override = mt_in
					if has_paint_in:
						IO._apply_painted_tex(mi_in, mt_in, od_in, sc_in, oty, use_grid_in)
					else:
						IO.apply_tex(mt_in, IO.tex_of(od_in), IO.to_color(od_in.get("color")), use_grid_in, mi_in.mesh, IO.is_gloss_of(od_in))
					if _selected.has(n_in):
						_mark_sel(n_in, true)
					else:
						_glow_restore(n_in, mt_in)
				continue
		_opt_rebuild(e["n"])
	_xf_orig.clear()
	_opt2_pk_sig = []
	_opt2_pk_live.clear()
	_mark_dirty()

func _xf_apply(s: Vector3, anc: Vector3) -> void:
	var min_sel_scale := Vector3(0.005, 0.005, 0.005)
	for e_check in _xf_orig:
		if int(e_check["i"]) < 0:
			continue
		var o_chk: Dictionary = _data["objects"][int(e_check["i"])]
		var ty_chk := str(o_chk.get("type", "block"))
		var is_gate := (ty_chk == "gate_sq" or ty_chk == "gate_circle" or ty_chk.begins_with("sig_") or ty_chk.begins_with("pattern_") or ty_chk.begins_with("oneway_"))
		var is_thin := (ty_chk == "slab" or ty_chk == "wall" or ty_chk == "tile" or ty_chk == "beam")
		var min_th := IO.MIN_MAP_OBJECT_THICKNESS if is_thin else IO.MIN_MAP_OBJECT_SIZE
		var obj_sz: Vector3 = IO.base_size_for_type(ty_chk) * (e_check["scale"] as Vector3).abs()
		if ty_chk == "carved" or ty_chk == "baked" or ty_chk == "inst":
			var bbx: AABB = e_check.get("bb", AABB())
			if bbx.size.length() > 0.01:
				obj_sz = bbx.size * (e_check["scale"] as Vector3).abs()
		if is_gate:
			var bl_chk: Basis = _xf_fb.transposed() * (e_check["basis"] as Basis)
			var gate_mins := Vector3(IO.DRONE_COLL_SIZE, IO.DRONE_COLL_SIZE, IO.MIN_GATE_THICKNESS)
			for a in range(3):
				var ax_w := Vector3(absf(bl_chk.x[a]), absf(bl_chk.y[a]), absf(bl_chk.z[a]))
				var denom := obj_sz.x * ax_w.x + obj_sz.y * ax_w.y + obj_sz.z * ax_w.z
				var req_min := gate_mins.x * ax_w.x + gate_mins.y * ax_w.y + gate_mins.z * ax_w.z
				var min_k := req_min / maxf(denom, 0.001)
				min_sel_scale[a] = maxf(min_sel_scale[a], min_k)
		else:
			for a in range(3):
				var min_k := min_th / maxf(obj_sz[a], 0.001)
				min_sel_scale[a] = maxf(min_sel_scale[a], min_k)
		if ty_chk == "baked" and o_chk.has("parts"):
			var sc0_b: Vector3 = e_check["scale"]
			var min_sc: float = IO.get_parts_min_scale(o_chk.get("parts", []))
			var min_k_b := min_sc / maxf(maxf(sc0_b.x, maxf(sc0_b.y, sc0_b.z)), 0.001)
			min_sel_scale = min_sel_scale.max(Vector3(min_k_b, min_k_b, min_k_b))
		elif ty_chk == "inst":
			var p_part: Dictionary = PartLib.get_part(str(o_chk.get("part", "")))
			if p_part.has("objs"):
				var sc0_i: Vector3 = e_check["scale"]
				var min_sc: float = IO.get_parts_min_scale(p_part.get("objs", []))
				var min_k_i := min_sc / maxf(maxf(sc0_i.x, maxf(sc0_i.y, sc0_i.z)), 0.001)
				min_sel_scale = min_sel_scale.max(Vector3(min_k_i, min_k_i, min_k_i))
	s.x = maxf(s.x, min_sel_scale.x)
	s.y = maxf(s.y, min_sel_scale.y)
	s.z = maxf(s.z, min_sel_scale.z)
	var np: Array = []
	var g_anc: Vector3 = _xf_fb.transposed() * anc
	var g_lo: Vector3 = g_anc + s * (_xf_box0.position - g_anc)
	var g_hi: Vector3 = g_anc + s * (_xf_box0.position + _xf_box0.size - g_anc)
	var g_ok := _opt_grp_ok(g_lo, g_hi, _xf_fb)
	for e in _xf_orig:
		var p: Vector3 = anc + _xf_fb * (s * (_xf_fb.transposed() * ((e["pos"] as Vector3) - anc)))
		if not g_ok and int(e["i"]) != -998:
			var b0: Basis = e["basis"]
			var bl: Basis = _xf_fb.transposed() * b0
			var rt := Vector3(
				Vector3(s.x * bl.x.x, s.y * bl.x.y, s.z * bl.x.z).length(),
				Vector3(s.x * bl.y.x, s.y * bl.y.y, s.z * bl.y.z).length(),
				Vector3(s.x * bl.z.x, s.y * bl.z.y, s.z * bl.z.z).length())
			var bbx: AABB = e["bb"]
			if not IO.can_place_box(p, b0, bbx.size * 0.5 * rt, bbx.get_center() * rt) and IO.can_place_box(e["pos"], b0, bbx.size * 0.5, bbx.get_center()):
				return
		np.append(p)
	if not _xf_pushed:
		_xf_pushed = true
		_push_undo(I18nScript.t("Transform"))
	for j in range(_xf_orig.size()):
		var e: Dictionary = _xf_orig[j]
		var n3: Node3D = e["n"]
		if int(e["i"]) == -998:
			if _is_duel_shrink_active():
				var r0_base: float = maxf((e["scale"] as Vector3).x * 0.5, IO.DUEL_SHRINK_R0_MIN)
				var new_r0: float = clampf(r0_base * s.x, IO.DUEL_SHRINK_R0_MIN, IO.DUEL_SHRINK_R0_MAX)
				var s_eff_shr: float = new_r0 / r0_base
				var ctr0_w: Vector3 = e["pos"]
				n3.position = ctr0_w
				var b_dict := _ensure_bounds_dict()
				b_dict["pos"] = [ctr0_w.x, ctr0_w.y, ctr0_w.z]
				b_dict["shrink_r0"] = new_r0
				if float(b_dict.get("shrink_r_min", 0.0)) > new_r0:
					b_dict["shrink_r_min"] = new_r0
				var bc_shr: Vector3 = _xf_box0.get_center()
				var bh_shr: Vector3 = _xf_box0.size * 0.5 * s_eff_shr
				g_lo = bc_shr - bh_shr
				g_hi = bc_shr + bh_shr
				_apply_bounds_data_live(true)
				continue
			var sc0_b: Vector3 = e["scale"]
			var b_rot_chk: Basis = _xf_fb.transposed() * (e["basis"] as Basis)
			var ns_b := Vector3(
				sc0_b.x * Vector3(s.x * b_rot_chk.x.x, s.y * b_rot_chk.x.y, s.z * b_rot_chk.x.z).length(),
				sc0_b.y * Vector3(s.x * b_rot_chk.y.x, s.y * b_rot_chk.y.y, s.z * b_rot_chk.y.z).length(),
				sc0_b.z * Vector3(s.x * b_rot_chk.z.x, s.y * b_rot_chk.z.y, s.z * b_rot_chk.z.z).length()
			)
			ns_b.x = clampf(ns_b.x, IO.BOUNDS_MIN_SIZE.x, IO.BOUNDS_MAX_SIZE.x)
			ns_b.y = clampf(ns_b.y, IO.BOUNDS_MIN_SIZE.y, IO.BOUNDS_MAX_SIZE.y)
			ns_b.z = clampf(ns_b.z, IO.BOUNDS_MIN_SIZE.z, IO.BOUNDS_MAX_SIZE.z)
			var s_eff := Vector3(
				ns_b.x / maxf(sc0_b.x, 0.001),
				ns_b.y / maxf(sc0_b.y, 0.001),
				ns_b.z / maxf(sc0_b.z, 0.001)
			)
			var p2_b: Vector3 = anc + _xf_fb * (s_eff * (_xf_fb.transposed() * ((e["pos"] as Vector3) - anc)))
			p2_b.x = clampf(p2_b.x, -100000.0, 100000.0)
			p2_b.y = clampf(p2_b.y, -100000.0, 100000.0)
			p2_b.z = clampf(p2_b.z, -100000.0, 100000.0)
			n3.position = p2_b
			var b_dict := _ensure_bounds_dict()
			b_dict["pos"] = [p2_b.x, p2_b.y, p2_b.z]
			b_dict["size"] = [ns_b.x, ns_b.y, ns_b.z]
			g_lo = g_anc + s_eff * (_xf_box0.position - g_anc)
			g_hi = g_anc + s_eff * (_xf_box0.position + _xf_box0.size - g_anc)
			_apply_bounds_data_live(true)
			continue
		if int(e["i"]) < 0:
			var b_sp: Basis = _xf_fb.transposed() * (e["basis"] as Basis)
			var sc0_sp: Vector3 = e["scale"]
			var ns_sp := Vector3(
				sc0_sp.x * Vector3(s.x * b_sp.x.x, s.y * b_sp.x.y, s.z * b_sp.x.z).length(),
				sc0_sp.y * Vector3(s.x * b_sp.y.x, s.y * b_sp.y.y, s.z * b_sp.y.z).length(),
				sc0_sp.z * Vector3(s.x * b_sp.z.x, s.y * b_sp.z.y, s.z * b_sp.z.z).length()
			)
			ns_sp.x = maxf(ns_sp.x, 0.2)
			ns_sp.y = maxf(ns_sp.y, 0.2)
			ns_sp.z = maxf(ns_sp.z, 0.2)
			var p2: Vector3 = np[j]
			n3.position = p2
			_sprint_pos_b = p2
			_sprint_scale_b = ns_sp
			_sprint_update_finish_live(ns_sp)
			_sprint_update_path_line()
			_update_sprint_tab_ui()
			continue
		var o: Dictionary = _data["objects"][int(e["i"])]
		var b: Basis = _xf_fb.transposed() * (e["basis"] as Basis)
		var sc0: Vector3 = e["scale"]
		# Применяем scale только по активным осям; нулевые компоненты _xf_d оставляем нетронутыми
		var ns := Vector3(
			sc0.x * Vector3(s.x * b.x.x, s.y * b.x.y, s.z * b.x.z).length(),
			sc0.y * Vector3(s.x * b.y.x, s.y * b.y.y, s.z * b.y.z).length(),
			sc0.z * Vector3(s.x * b.z.x, s.y * b.z.y, s.z * b.z.z).length()
		)
		var ty := str(o.get("type", "block"))
		if ty == "baked" and o.has("parts"):
			var min_sc: float = IO.get_parts_min_scale(o.get("parts", []))
			ns = ns.max(Vector3.ONE * min_sc)
		elif ty == "carved":
			var bbx: AABB = e.get("bb", AABB())
			var c_sz := (bbx.size * ns).abs() if bbx.size.length() > 0.01 else (Vector3(2.0, 2.0, 2.0) * ns).abs()
			c_sz.x = maxf(c_sz.x, IO.MIN_MAP_OBJECT_SIZE)
			c_sz.y = maxf(c_sz.y, IO.MIN_MAP_OBJECT_SIZE)
			c_sz.z = maxf(c_sz.z, IO.MIN_MAP_OBJECT_SIZE)
			var base_c := bbx.size if bbx.size.length() > 0.01 else Vector3(2.0, 2.0, 2.0)
			ns = c_sz / base_c
		else:
			ns = IO.clamp_obj_scale(ty, ns)
		var p2: Vector3 = np[j]
		n3.position = p2
		o["pos"] = [p2.x, p2.y, p2.z]
		if ty == "baked" or ty == "carved":
			o["scale"] = [ns.x, ns.y, ns.z]
			n3.scale = ns / sc0
		elif ty == "freeze_spawn_blue" or ty == "freeze_spawn_orange":
			o["scale"] = [1.0, 1.0, 1.0]
			n3.scale = Vector3.ONE
		elif ty != "light" and ty != "drone":
			o["scale"] = [ns.x, ns.y, ns.z]
			n3.scale = ns / sc0.max(Vector3(0.0001, 0.0001, 0.0001))
	_opt_xf_s = s
	_opt_xf_live_box = AABB(g_lo.min(g_hi), (g_hi - g_lo).abs())
	_opt_xf_live = true
	_mark_dirty()

func _xf_update() -> void:
	var o := _cam.project_ray_origin(_mpos())
	var rd := _cam.project_ray_normal(_mpos())
	var sz := _xf_box0.size
	var cnt := int(absf(_xf_d.x) + absf(_xf_d.y) + absf(_xf_d.z))
	var s := Vector3.ONE
	if cnt == 1:
		var ai := 0 if _xf_d.x != 0.0 else (1 if _xf_d.y != 0.0 else 2)
		var t := _axis_t(o, rd, _xf_hp0, _xf_fb * AXES[ai])
		if t == INF:
			return
		s[ai] = 1.0 + (t - _drag_t0) * _xf_d[ai] / maxf(sz[ai], 0.01)
	else:
		var disp: Vector3 = _xf_fb.transposed() * (_ray_plane(o, rd, _xf_hp0, _xf_nrm) - _drag_free_pt)
		if cnt == 2:
			for a in range(3):
				if _xf_d[a] != 0.0:
					s[a] = 1.0 + disp[a] * _xf_d[a] / maxf(sz[a], 0.01)
		else:
			var v0 := Vector3(_xf_d.x * sz.x, _xf_d.y * sz.y, _xf_d.z * sz.z)
			var k := 1.0 + disp.dot(v0) / maxf(v0.length_squared(), 0.0001)
			s = Vector3(k, k, k)
	s = s.max(Vector3(0.005, 0.005, 0.005))
	var has_gate := false
	var has_thin := false
	for e_u in _xf_orig:
		var idx_u: int = int(e_u["i"])
		if idx_u < 0 or idx_u >= (_data["objects"] as Array).size():
			continue
		var ty_u := str((_data["objects"][idx_u] as Dictionary).get("type", ""))
		if ty_u == "gate_sq" or ty_u == "gate_circle" or ty_u.begins_with("sig_") or ty_u.begins_with("pattern_") or ty_u.begins_with("oneway_"):
			has_gate = true
		elif ty_u == "slab" or ty_u == "wall" or ty_u == "tile" or ty_u == "beam":
			has_thin = true
	var is_bounds_xf := _is_bounds_selected()
	var is_shrink_xf := is_bounds_xf and _is_duel_shrink_active()
	if is_shrink_xf:
		var s_sum: float = 0.0
		var s_cnt: int = 0
		for a in range(3):
			if _xf_d[a] != 0.0:
				s_sum += s[a]
				s_cnt += 1
		var s_avg: float = s_sum / float(maxi(s_cnt, 1))
		var k_shr: float = 1.0 + (s_avg - 1.0) * 2.0
		var r0_old: float = maxf(sz.x * 0.5, 0.01)
		var r0_new: float = r0_old * k_shr
		if _snap:
			r0_new = snappedf(r0_new, SNAP)
		r0_new = clampf(r0_new, IO.DUEL_SHRINK_R0_MIN, IO.DUEL_SHRINK_R0_MAX)
		var k_uni: float = r0_new / r0_old
		s = Vector3(k_uni, k_uni, k_uni)
	elif is_bounds_xf:
		for a in range(3):
			var min_k_b := IO.BOUNDS_MIN_SIZE[a] / maxf(sz[a], 0.01)
			var max_k_b := IO.BOUNDS_MAX_SIZE[a] / maxf(sz[a], 0.01)
			s[a] = clampf(s[a], min_k_b, max_k_b)
	else:
		for a in range(3):
			var min_sz: float = IO.MIN_GATE_THICKNESS if has_gate else (IO.MIN_MAP_OBJECT_THICKNESS if (has_thin or sz[a] < IO.MIN_MAP_OBJECT_SIZE) else IO.MIN_MAP_OBJECT_SIZE)
			s[a] = maxf(s[a], min_sz / maxf(sz[a], 0.01))
	if _snap and not is_shrink_xf:
		if cnt == 3:
			var mxa := maxf(sz.x, maxf(sz.y, sz.z))
			var tg := mxa * s.x
			var kk := (snappedf(tg, SNAP) if tg >= SNAP else maxf(tg, 0.005)) / maxf(mxa, 0.01)
			s = Vector3(kk, kk, kk)
		else:
			for a in range(3):
				if _xf_d[a] != 0.0:
					var ta: float = sz[a] * s[a]
					s[a] = (snappedf(ta, SNAP) if ta >= SNAP else maxf(ta, 0.005)) / maxf(sz[a], 0.01)
	var half := sz * 0.5
	var anc: Vector3 = (_xf_fb * _xf_box0.get_center()) if is_shrink_xf else (_xf_fb * (_xf_box0.get_center() - Vector3(_xf_d.x * half.x, _xf_d.y * half.y, _xf_d.z * half.z)))
	if _opt_xf_live and s.is_equal_approx(_opt_xf_s):
		return
	_xf_apply(s, anc)

func _xf_start(d: Vector3) -> void:
	_opt_pump(true)
	_opt_xf_live = false
	_opt_box_dirty()
	_xf_d = d
	_drag_axis = 4
	_xf_pushed = false
	_xf_box0 = _sel_box_f()
	_xf_orig.clear()
	for n in _selected:
		var n3 := n as Node3D
		var i: int = _node_idx.get(n3, -1)
		if i < 0:
			if n3.has_meta("match_entity") and str(n3.get_meta("match_entity")) == "sprint_finish":
				var bb0 := AABB()
				for ch in n3.get_children():
					if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
						bb0 = (ch as MeshInstance3D).mesh.get_aabb()
						break
				_xf_orig.append({"n": n3, "i": -999, "pos": n3.position, "basis": n3.basis, "scale": _sprint_scale_b, "bb": bb0})
			elif _is_bounds_node(n3):
				var b_sz := _get_bounds_size()
				_xf_orig.append({"n": n3, "i": -998, "pos": n3.position, "basis": n3.basis.orthonormalized(), "scale": b_sz, "bb": AABB(-b_sz * 0.5, b_sz)})
			continue
		var od: Dictionary = _data["objects"][i]
		var oty0 := str(od.get("type", "block"))
		if IO.is_freeze_spawn_type(oty0):
			continue
		if oty0 != "light" and oty0 != "drone":
			_opt_set_coll(n3, false)
		var bb0 := AABB()
		for ch in n3.get_children():
			if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
				bb0 = (ch as MeshInstance3D).mesh.get_aabb()
				break
		_xf_orig.append({"n": n3, "i": i, "pos": n3.position, "basis": n3.basis, "scale": IO.vec3(od.get("scale"), Vector3.ONE), "bb": bb0})
	var xi: Array = []
	for e1 in _xf_orig:
		xi.append(int(e1["i"]))
	_opt2_undo_defer(xi)
	var half0 := _xf_box0.size * 0.5
	_xf_hp0 = _xf_fb * (_xf_box0.get_center() + Vector3(d.x * half0.x, d.y * half0.y, d.z * half0.z))
	var o := _cam.project_ray_origin(_mpos())
	var rd := _cam.project_ray_normal(_mpos())
	_xf_nrm = -_cam.global_transform.basis.z
	if absf(d.x) + absf(d.y) + absf(d.z) == 2.0:
		var pn: Vector3 = _xf_fb * AXES[0 if d.x == 0.0 else (1 if d.y == 0.0 else 2)]
		if absf(pn.dot(rd)) > 0.2:
			_xf_nrm = pn
	_drag_free_pt = _ray_plane(o, rd, _xf_hp0, _xf_nrm)
	_drag_t0 = 0.0
	if absf(d.x) + absf(d.y) + absf(d.z) == 1.0:
		var ai := 0 if d.x != 0.0 else (1 if d.y != 0.0 else 2)
		var t0 := _axis_t(o, rd, _xf_hp0, _xf_fb * AXES[ai])
		_drag_t0 = 0.0 if t0 == INF else t0

func _xf_pick() -> Vector3:
	var bx := _sel_box_f()
	var ctr := bx.get_center()
	var half := bx.size * 0.5
	var m := _mpos()
	var best := 18.0
	var out := Vector3.ZERO
	for it in _xf_hs:
		var d: Vector3 = it["d"]
		var wp: Vector3 = _xf_fb * (ctr + Vector3(d.x * half.x, d.y * half.y, d.z * half.z))
		if _cam.is_position_behind(wp):
			continue
		var sd := _cam.unproject_position(wp).distance_to(m)
		if absf(d.x) + absf(d.y) + absf(d.z) == 1.0:
			sd -= 5.0
		if sd < best:
			best = sd
			out = d
	return out

func _xf_refresh() -> void:
	_opt_pump()
	if _xf == null:
		_xf_build()
	var vis := _tool == TOOL.SCALE and not _df_on and not _selected.is_empty() and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS) and not _is_sprint_start_selected() and not _is_freeze_spawn_selected()
	_xf.visible = vis
	if not vis:
		if _xf_pushed and _drag_axis != 4:
			_xf_commit()
		return
	var bx := _sel_box_f()
	var ctr := bx.get_center()
	var half := bx.size * 0.5
	var mn := bx.position
	var mx := bx.position + bx.size
	if (not _xf_lines_valid) or _xf_fb != _xf_last_fb or mn != _xf_last_mn or mx != _xf_last_mx:
		_xf_lines_valid = true
		_xf_last_fb = _xf_fb
		_xf_last_mn = mn
		_xf_last_mx = mx
		_xf_lines.transform = Transform3D(_xf_fb, Vector3.ZERO)
		var im := _xf_lines.mesh as ImmediateMesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		for i in range(8):
			var pa := Vector3(mn.x if (i & 1) == 0 else mx.x, mn.y if (i & 2) == 0 else mx.y, mn.z if (i & 4) == 0 else mx.z)
			for bit in [1, 2, 4]:
				if (i & bit) == 0:
					var j: int = i | bit
					var pb := Vector3(mn.x if (j & 1) == 0 else mx.x, mn.y if (j & 2) == 0 else mx.y, mn.z if (j & 4) == 0 else mx.z)
					im.surface_add_vertex(pa)
					im.surface_add_vertex(pb)
		im.surface_end()
	var hv := _xf_d if _drag_axis == 4 else _xf_pick()
	var cw: Vector3 = _xf_fb * ctr
	var cd := maxf(_cam.global_position.distance_to(cw), 0.01)
	var bd := maxf(bx.size.length(), 0.01)
	var min_hsz := cd * 0.015
	var hsz := maxf(min_hsz, clampf(cd * 0.025, bd * 0.006, bd * 0.15))
	var fade := clampf((bd / cd) / 0.08, 0.5, 1.0)
	var cdir := (_cam.global_position - cw) / cd
	var is_bounds_xf_r := _is_bounds_selected()
	for it in _xf_hs:
		var d: Vector3 = it["d"]
		var hmi := it["mi"] as MeshInstance3D
		var corner := absf(d.x) + absf(d.y) + absf(d.z) == 3.0
		hmi.position = _xf_fb * (ctr + Vector3(d.x * half.x, d.y * half.y, d.z * half.z))
		var h_scale: float = hsz
		if is_bounds_xf_r:
			var h_dist := maxf(_cam.global_position.distance_to(hmi.position), 1.0)
			h_scale = clampf(h_dist * 0.022, 0.35, 45.0)
		hmi.scale = Vector3.ONE * h_scale * (1.4 if corner else 1.0)
		var al := lerpf(0.6, 1.0, fade)
		if (_xf_fb * d).normalized().dot(cdir) < -0.2:
			al *= 0.7
		var hc: Color = Color(1.0, 0.9, 0.2) if d == hv else (Color(0.85, 0.58, 1.0) if corner else Color(1.0, 1.0, 1.0))
		hc.a = 1.0 if d == hv else al
		(hmi.material_override as StandardMaterial3D).albedo_color = hc
		((hmi.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(0.0, 0.0, 0.0, hc.a * 0.9)

func _xf_build() -> void:
	_xf = Node3D.new()
	_xf.visible = false
	add_child(_xf)
	_xf_lines = _giz_mesh(ImmediateMesh.new(), Color(0.85, 0.58, 1.0))
	_xf.add_child(_xf_lines)
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				var d := Vector3(x, y, z)
				if d == Vector3.ZERO:
					continue
				var bm := BoxMesh.new()
				bm.size = Vector3.ONE
				var hm := _giz_mesh(bm, Color(1.0, 1.0, 1.0))
				(hm.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				var ho := _giz_mesh(bm, Color(0.0, 0.0, 0.0, 0.9))
				(ho.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				(ho.material_override as StandardMaterial3D).render_priority = 99
				ho.scale = Vector3.ONE * 1.45
				hm.add_child(ho)
				_xf.add_child(hm)
				_xf_hs.append({"d": d, "mi": hm})

func _df_key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 500.0), roundi(p.y * 500.0), roundi(p.z * 500.0))

const _CG = preload("res://scripts/maps/cage_deform.gd")
const CG_SHADER = preload("res://shaders/cage_deform.gdshader")
const CG_BUDGET_US := 6000
const CG_OBJ_MAX_TRIS := 1000

var _cg_on := false
var _cg_busy := false
var _cg_box := AABB()
var _cg_pts := PackedVector3Array()
var _cg_pts0 := PackedVector3Array()
var _cg_nodes: Array = []
var _cg_mats: Array = []
var _cg_mat: ShaderMaterial = null
var _cg_a := -1
var _cg_p0 := Vector3.ZERO
var _cg_f0 := Vector3.ZERO
var _cg_n := Vector3.UP
var _cg_depth := 0.0

func _cg_deformable(ty: String) -> bool:
	return ty != "light" and ty != "drone" and ty != "text" and ty != "baked" and ty != "gate_sq" and ty != "gate_circle" and not ty.begins_with("sig_") and not ty.begins_with("pattern_") and not ty.begins_with("oneway_")

func _cg_fix_box(box: AABB) -> AABB:
	var sz := box.size.max(Vector3(0.05, 0.05, 0.05))
	return AABB(box.get_center() - sz * 0.5, sz)

func _cg_push_uniforms() -> void:
	_cg_mat.set_shader_parameter("cage", _cg_pts)
	_cg_mat.set_shader_parameter("box_min", _cg_box.position)
	_cg_mat.set_shader_parameter("box_size", _cg_box.size)
	for e in _cg_mats:
		if e.size() > 4 and e[4] is ShaderMaterial:
			var sm := e[4] as ShaderMaterial
			sm.set_shader_parameter("cage", _cg_pts)
			sm.set_shader_parameter("box_min", _cg_box.position)
			sm.set_shader_parameter("box_size", _cg_box.size)

func _cg_prep() -> void:
	_cg_mats.clear()
	if _cg_mat == null:
		_cg_mat = ShaderMaterial.new()
		_cg_mat.shader = CG_SHADER
	_cg_push_uniforms()
	for n in _cg_nodes:
		if not is_instance_valid(n):
			continue
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		var o: Dictionary = (_data["objects"] as Array)[i]
		if not _cg_deformable(str(o.get("type", "block"))):
			continue
		var col: Color = IO.to_color(o.get("color"))
		var paint_b64_cg: String = IO.get_paint_b64(o)
		var paint_tex: ImageTexture = IO.get_cached_composited_paint_tex(paint_b64_cg, col) if not paint_b64_cg.is_empty() else null
		for c in (n as Node).get_children():
			if c is MeshInstance3D:
				var mi := c as MeshInstance3D
				var orig_mesh: Mesh = mi.mesh
				var orig_mat: Material = mi.material_override
				var orig_margin := mi.extra_cull_margin
				var use_mat: ShaderMaterial = _cg_mat
				var sub_uvs := PackedVector2Array()
				if orig_mesh != null:
					var fc := orig_mesh.get_faces()
					var orig_uvs := PackedVector2Array()
					if paint_tex != null:
						var soup := PixelPainter.extract_object_paint_soup(o, mi)
						var s_fc: PackedVector3Array = soup["verts"]
						var s_uv: PackedVector2Array = soup["uvs"]
						if s_fc.size() >= 3 and s_uv.size() == s_fc.size():
							fc = s_fc
							orig_uvs = s_uv
					if fc.size() >= 3:
						var sub: PackedVector3Array
						if int(fc.size() / 3) < 200:
							if orig_uvs.size() == fc.size():
								var sub_res := _CG.subdivide_with_uv(fc, orig_uvs, 0.5, CG_OBJ_MAX_TRIS)
								sub = sub_res[0]
								sub_uvs = sub_res[1]
							else:
								sub = _CG.subdivide(fc, 0.5, CG_OBJ_MAX_TRIS)
						else:
							sub = fc
							sub_uvs = orig_uvs
						var arr: Array = []
						arr.resize(Mesh.ARRAY_MAX)
						arr[Mesh.ARRAY_VERTEX] = sub
						var norms := PackedVector3Array()
						norms.resize(sub.size())
						var cols := PackedColorArray()
						cols.resize(sub.size())
						for ti in range(int(sub.size() / 3)):
							var v0 := sub[ti * 3]
							var v1 := sub[ti * 3 + 1]
							var v2 := sub[ti * 3 + 2]
							var fn := (v1 - v0).cross(v2 - v0).normalized()
							norms[ti * 3] = fn
							norms[ti * 3 + 1] = fn
							norms[ti * 3 + 2] = fn
							cols[ti * 3] = Color(1.0, 0.0, 0.0, 1.0)
							cols[ti * 3 + 1] = Color(0.0, 1.0, 0.0, 1.0)
							cols[ti * 3 + 2] = Color(0.0, 0.0, 1.0, 1.0)
						arr[Mesh.ARRAY_NORMAL] = norms
						arr[Mesh.ARRAY_COLOR] = cols
						if sub_uvs.size() == sub.size():
							arr[Mesh.ARRAY_TEX_UV] = sub_uvs
							if paint_tex != null:
								use_mat = _cg_mat.duplicate() as ShaderMaterial
								use_mat.set_shader_parameter("use_paint_tex", true)
								use_mat.set_shader_parameter("paint_tex", paint_tex)
						var sub_mesh := ArrayMesh.new()
						sub_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
						mi.mesh = sub_mesh
				_cg_mats.append([mi, orig_mat, orig_margin, orig_mesh, use_mat if use_mat != _cg_mat else null])
				mi.material_override = use_mat
				mi.extra_cull_margin = 64.0
				mi.set_instance_shader_parameter("tint", col)

func _cg_restore() -> void:
	for e in _cg_mats:
		var mi = e[0]
		if is_instance_valid(mi):
			(mi as MeshInstance3D).material_override = e[1]
			(mi as MeshInstance3D).extra_cull_margin = float(e[2])
			if e.size() > 3 and e[3] != null:
				(mi as MeshInstance3D).mesh = e[3]
	_cg_mats.clear()

func _cg_reset(box: AABB) -> void:
	_cg_box = _cg_fix_box(box)
	_cg_pts0 = _CG.lattice(_cg_box)
	_cg_pts = _cg_pts0.duplicate()
	_cg_prep()

func _cg_start() -> void:
	if _cg_busy:
		return
	if _is_bounds_selected():
		_say(I18nScript.t("Deformation is unavailable for the 3D map bounds zone"), 2.5)
		return
	if _is_freeze_spawn_selected():
		_say(I18nScript.t("Deformation is unavailable for the spawn platform"), 2.5)
		return
	var has_tpl := false
	for n in _selected:
		var kb: int = _node_idx.get(n, -1)
		if kb >= 0:
			var ob: Dictionary = _data["objects"][kb]
			if str(ob.get("type", "")) == "baked" or _opt2_is_inst(ob):
				has_tpl = true
				break
	if has_tpl:
		_unbake_sel(true)
	var cnt := 0
	for n in _selected:
		if is_instance_valid(n) and int(_node_idx.get(n, -1)) >= 0:
			cnt += 1
	if cnt < 1:
		_say(I18nScript.t("Select an object first"), 2.0)
		return
	var box := _sel_box()
	if box.size.length() < 0.001:
		return
	_df_refresh()
	_cg_nodes = _selected.duplicate()
	_cg_a = -1
	_cg_reset(box)
	_cg_on = true
	_df_on = true
	_df_i = -1
	_df_drag = false
	_say(I18nScript.t("Lattice: drag node with LMB, wheel while dragging — depth, U — exit"), 5.0)

func _cg_exit() -> void:
	if _cg_busy:
		return
	_cg_restore()
	_cg_on = false
	_df_on = false
	_df_drag = false
	_cg_a = -1
	_cg_nodes.clear()
	if _df_root != null:
		_df_root.visible = false

func _cg_pick() -> int:
	var m := _mpos()
	var best := 24.0
	var out := -1
	for j in range(_CG.NP):
		if j == 13:
			continue
		var wp := _cg_pts[j]
		if _cam.is_position_behind(wp):
			continue
		var sd := _cam.unproject_position(wp).distance_to(m)
		if sd < best:
			best = sd
			out = j
	return out

func _cg_press() -> void:
	if _cg_busy:
		return
	var j := _cg_pick()
	if j < 0:
		return
	_cg_a = j
	_df_drag = true
	_cg_p0 = _cg_pts[j]
	_cg_depth = 0.0
	_cg_n = -_cam.global_transform.basis.z
	_cg_f0 = _ray_plane(_cam.project_ray_origin(_mpos()), _cam.project_ray_normal(_mpos()), _cg_p0, _cg_n)

func _cg_update() -> void:
	if _cg_a < 0 or _cg_busy:
		return
	Opt2Prof.b("cg.drag")
	var h := _ray_plane(_cam.project_ray_origin(_mpos()), _cam.project_ray_normal(_mpos()), _cg_p0, _cg_n)
	var d := h - _cg_f0 + _cg_n * _cg_depth
	if _snap:
		d = d.snapped(Vector3(SNAP, SNAP, SNAP))
	if d.length() <= 40.0:
		_cg_pts[_cg_a] = _cg_p0 + d
		_cg_mat.set_shader_parameter("cage", _cg_pts)
		for e in _cg_mats:
			if e.size() > 4 and e[4] is ShaderMaterial:
				(e[4] as ShaderMaterial).set_shader_parameter("cage", _cg_pts)
	Opt2Prof.e("cg.drag")

func _cg_wheel(up: bool) -> void:
	if _cg_a < 0:
		return
	_cg_depth += 0.25 if up else -0.25
	_cg_update()

func _cg_end() -> void:
	if _cg_a < 0:
		return
	_cg_a = -1
	_df_drag = false
	if _CG.is_identity(_cg_pts, _cg_pts0):
		return
	_cg_bake()

func _cg_rebuild(i: int) -> void:
	var old := _nodes[i] as Node3D
	var nn: Node3D = IO.build_object((_data["objects"] as Array)[i], true, false, true, true)
	add_child(nn)
	_nodes[i] = nn
	_node_idx.erase(old)
	_node_idx[nn] = i
	if bool(((_data["objects"] as Array)[i] as Dictionary).get("hid", false)):
		_apply_hid(i)
	var si := _selected.find(old)
	if si >= 0:
		_selected[si] = nn
	old.queue_free()
	_mark_sel(nn, true)

func _cg_bake_one(i: int, n: Node3D, box: AABB, cage: PackedVector3Array, max_edge: float) -> void:
	var o: Dictionary = (_data["objects"] as Array)[i]
	var ty := str(o.get("type", "block"))
	var xf := n.global_transform
	if not _cg_deformable(ty):
		var np := _CG.deform_point(xf.origin, box, cage)
		o["pos"] = [np.x, np.y, np.z]
		n.position = np
		return
	var mi := n.get_child(0) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	var has_paint: bool = o.has("paint_png") and str(o.get("paint_png", "")) != ""
	var fc: PackedVector3Array
	var orig_uvs := PackedVector2Array()
	if has_paint:
		var soup := PixelPainter.extract_object_paint_soup(o, mi)
		fc = soup["verts"]
		orig_uvs = soup["uvs"]
	else:
		fc = mi.mesh.get_faces()
	if fc.size() < 3:
		return
	var sub_res := _CG.subdivide_with_uv(xf * fc, orig_uvs, max_edge, CG_OBJ_MAX_TRIS)
	var w: PackedVector3Array = sub_res[0]
	var new_uvs: PackedVector2Array = sub_res[1]
	w = _CG.deform_soup(w, box, cage)
	var mn := w[0]
	var mx := w[0]
	for p in w:
		mn = mn.min(p)
		mx = mx.max(p)
	var sz := mx - mn
	if maxf(sz.x, maxf(sz.y, sz.z)) < IO.MIN_MAP_OBJECT_SIZE or minf(sz.x, minf(sz.y, sz.z)) < IO.MIN_MAP_OBJECT_THICKNESS:
		var k := 1.0
		var max_d := maxf(sz.x, maxf(sz.y, sz.z))
		if max_d < IO.MIN_MAP_OBJECT_SIZE:
			k = maxf(k, IO.MIN_MAP_OBJECT_SIZE / maxf(max_d, 0.001))
		var ctr0 := (mn + mx) * 0.5
		for idx in range(w.size()):
			var p2 := w[idx]
			var d_rel := p2 - ctr0
			for ax in range(3):
				if sz[ax] < IO.MIN_MAP_OBJECT_THICKNESS:
					d_rel[ax] *= IO.MIN_MAP_OBJECT_THICKNESS / maxf(sz[ax], 0.001)
				else:
					d_rel[ax] *= k
			w[idx] = ctr0 + d_rel
		mn = w[0]
		mx = w[0]
		for p in w:
			mn = mn.min(p)
			mx = mx.max(p)
	var ctr := (mn + mx) * 0.5
	o["type"] = "carved"
	o["pos"] = [ctr.x, ctr.y, ctr.z]
	o["rot"] = [0.0, 0.0, 0.0]
	o["scale"] = [1.0, 1.0, 1.0]
	var flat_v := _CG.to_flat(w, ctr)
	o["v"] = flat_v
	var local_verts := PackedVector3Array()
	local_verts.resize(w.size())
	for vi in range(w.size()):
		var lv := w[vi] - ctr
		local_verts[vi] = Vector3(
			snappedf(lv.x, 0.001),
			snappedf(lv.y, 0.001),
			snappedf(lv.z, 0.001)
		)
	if has_paint and new_uvs.size() == local_verts.size() and local_verts.size() > 0:
		PixelPainter.reunwrap_and_remap_paint(o, local_verts, new_uvs)
	else:
		o.erase("paint_uv")
		if local_verts.size() >= 3:
			var tmp_arr := []
			tmp_arr.resize(Mesh.ARRAY_MAX)
			tmp_arr[Mesh.ARRAY_VERTEX] = local_verts
			var tmp_m := ArrayMesh.new()
			tmp_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp_arr)
			var unwrap_res := PixelPainter.unwrap_mesh_charts(tmp_m)
			var unwrapped_uvs: PackedVector2Array = unwrap_res.get("uvs", PackedVector2Array())
			if unwrapped_uvs.size() == local_verts.size():
				o["paint_uv"] = PixelPainter.to_flat_uv(unwrapped_uvs)
				o["paint_box"] = false
				o["paint_unwrapped"] = true
				o["paint_v"] = 2
				o["paint_size"] = [sz.x, sz.y, sz.z]
	_cg_rebuild(i)

func _cg_bake() -> void:
	if _cg_busy:
		return
	_cg_busy = true
	var box := _cg_box
	var cage := _cg_pts.duplicate()
	var jobs: Array = []
	var idxs: Array = []
	for n in _cg_nodes:
		if not is_instance_valid(n):
			continue
		var i: int = _node_idx.get(n, -1)
		if i < 0:
			continue
		jobs.append([i, n])
		idxs.append(i)
	if jobs.is_empty():
		_cg_busy = false
		return
	_opt2_undo_begin(idxs)
	_cg_restore()
	var max_edge := maxf(maxf(box.size.x, maxf(box.size.y, box.size.z)) / 6.0, 0.05)
	var total := jobs.size()
	var done := 0
	Opt2Prof.b("cg.bake")
	var t0 := Time.get_ticks_usec()
	for jb in jobs:
		var j: int = jb[0]
		var nd = jb[1]
		if is_instance_valid(nd) and j < _nodes.size() and _nodes[j] == nd:
			_cg_bake_one(j, nd as Node3D, box, cage, max_edge)
		done += 1
		if Time.get_ticks_usec() - t0 > CG_BUDGET_US:
			Opt2Prof.e("cg.bake")
			_say(I18nScript.t("Deformation: %d / %d") % [done, total], 0.6)
			await get_tree().process_frame
			Opt2Prof.b("cg.bake")
			t0 = Time.get_ticks_usec()
	Opt2Prof.e("cg.bake")
	_opt2_undo_commit(I18nScript.t("Deformation"))
	_mark_dirty()
	_cg_nodes = _selected.duplicate()
	if _cg_nodes.size() >= 1:
		_cg_reset(_sel_box())
	_cg_busy = false
	_say(I18nScript.t("Deformation complete"), 1.5)

func _cg_eval_q(q: Vector3) -> Vector3:
	var ux := 1.0 - q.x
	var uy := 1.0 - q.y
	var uz := 1.0 - q.z
	var bx := Vector3(ux * ux, 2.0 * q.x * ux, q.x * q.x)
	var by := Vector3(uy * uy, 2.0 * q.y * uy, q.y * q.y)
	var bz := Vector3(uz * uz, 2.0 * q.z * uz, q.z * q.z)
	var r := Vector3.ZERO
	for i in range(3):
		for j in range(3):
			var wij: float = bx[i] * by[j]
			var b := i * 9 + j * 3
			r += _cg_pts[b] * (wij * bz.x) + _cg_pts[b + 1] * (wij * bz.y) + _cg_pts[b + 2] * (wij * bz.z)
	return r

func _cg_draw_lines(mi: MeshInstance3D) -> void:
	var im := mi.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	const SEGS := 6
	const STEP := 1.0 / float(SEGS)
	for j in range(3):
		for k in range(3):
			var qy := float(j) * 0.5
			var qz := float(k) * 0.5
			var prev := _cg_eval_q(Vector3(0.0, qy, qz))
			for s in range(1, SEGS + 1):
				var curr := _cg_eval_q(Vector3(float(s) * STEP, qy, qz))
				im.surface_add_vertex(prev)
				im.surface_add_vertex(curr)
				prev = curr
	for i in range(3):
		for k in range(3):
			var qx := float(i) * 0.5
			var qz := float(k) * 0.5
			var prev := _cg_eval_q(Vector3(qx, 0.0, qz))
			for s in range(1, SEGS + 1):
				var curr := _cg_eval_q(Vector3(qx, float(s) * STEP, qz))
				im.surface_add_vertex(prev)
				im.surface_add_vertex(curr)
				prev = curr
	for i in range(3):
		for j in range(3):
			var qx := float(i) * 0.5
			var qy := float(j) * 0.5
			var prev := _cg_eval_q(Vector3(qx, qy, 0.0))
			for s in range(1, SEGS + 1):
				var curr := _cg_eval_q(Vector3(qx, qy, float(s) * STEP))
				im.surface_add_vertex(prev)
				im.surface_add_vertex(curr)
				prev = curr
	im.surface_end()

func _cg_refresh() -> void:
	if _flying or not _cg_on:
		if _df_root != null:
			_df_root.visible = false
		return
	_df_build_root()
	if not _cg_busy:
		var ns := _selected.size()
		if ns < 1 or ns != _cg_nodes.size() or _selected[0] != _cg_nodes[0] or _selected[ns - 1] != _cg_nodes[ns - 1]:
			_cg_exit()
			return
	_df_root.visible = true
	var hv := _cg_a
	if not _df_drag:
		hv = -1 if _cg_busy else _cg_pick()
	var vp: Array = []
	var ap: Array = []
	for j in range(_CG.NP):
		if j == 13:
			continue
		if j == hv:
			ap.append(_cg_pts[j])
		else:
			vp.append(_cg_pts[j])
	var cd := maxf(_cam.global_position.distance_to(_cg_box.get_center()), 0.5)
	var s := cd * 0.022
	_cg_draw_lines(_df_fl)
	var all_pts: Array = []
	all_pts.append_array(vp)
	all_pts.append_array(ap)
	if _df_ol != null:
		_df_draw(_df_ol, all_pts, s * 1.35)
	_df_draw(_df_vl, vp, s)
	_df_draw(_df_al, ap, s * 1.25)

func _df_store() -> void:
	var o: Dictionary = _data["objects"][_df_i]
	var flat := PackedFloat32Array()
	var local_verts := PackedVector3Array()
	flat.resize(_df_w.size() * 3)
	local_verts.resize(_df_w.size())
	for k in range(_df_w.size()):
		var lv := Vector3(
			snappedf(_df_w[k].x - _df_ctr.x, 0.001),
			snappedf(_df_w[k].y - _df_ctr.y, 0.001),
			snappedf(_df_w[k].z - _df_ctr.z, 0.001)
		)
		local_verts[k] = lv
		flat[k * 3] = lv.x
		flat[k * 3 + 1] = lv.y
		flat[k * 3 + 2] = lv.z
	o["type"] = "carved"
	o["pos"] = [_df_ctr.x, _df_ctr.y, _df_ctr.z]
	o["rot"] = [0.0, 0.0, 0.0]
	o["scale"] = [1.0, 1.0, 1.0]
	o["v"] = flat
	if o.has("paint_png") and str(o.get("paint_png", "")) != "" and local_verts.size() > 0:
		var prev_uvs := _df_uvs
		if prev_uvs.size() != local_verts.size() and o.has("paint_uv"):
			prev_uvs = PixelPainter.from_flat_uv(o.get("paint_uv", []))
		PixelPainter.reunwrap_and_remap_paint(o, local_verts, prev_uvs)
	else:
		o.erase("paint_uv")
		if local_verts.size() >= 3:
			var tmp_arr := []
			tmp_arr.resize(Mesh.ARRAY_MAX)
			tmp_arr[Mesh.ARRAY_VERTEX] = local_verts
			var tmp_m := ArrayMesh.new()
			tmp_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp_arr)
			var unwrap_res := PixelPainter.unwrap_mesh_charts(tmp_m)
			var unwrapped_uvs: PackedVector2Array = unwrap_res.get("uvs", PackedVector2Array())
			if unwrapped_uvs.size() == local_verts.size():
				o["paint_uv"] = PixelPainter.to_flat_uv(unwrapped_uvs)
				o["paint_box"] = false
				o["paint_unwrapped"] = true
				o["paint_v"] = 2
				var d_min := local_verts[0]
				var d_max := local_verts[0]
				for lv_p in local_verts:
					d_min = d_min.min(lv_p)
					d_max = d_max.max(lv_p)
				var d_sz := d_max - d_min
				o["paint_size"] = [d_sz.x, d_sz.y, d_sz.z]

func _df_rebuild() -> void:
	var i := _df_i
	var old := _nodes[i] as Node3D
	var nn: Node3D = IO.build_object(_data["objects"][i], true, false, true, true)
	add_child(nn)
	_nodes[i] = nn
	_node_idx.erase(old)
	_node_idx[nn] = i
	if bool((_data["objects"][i] as Dictionary).get("hid", false)):
		_apply_hid(i)
	var si := _selected.find(old)
	if si >= 0:
		_selected[si] = nn
	if _cut_mode and old == _cut_node:
		_cut_node = nn
		_apply_cutter_material(nn)
		_cut_preview_dirty = true
		_cut_preview_dirty_ms = Time.get_ticks_msec()
	old.queue_free()
	_mark_sel(nn, true)
	_mark_dirty()

func _df_mesh() -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	vs.resize(_df_w.size())
	ns.resize(_df_w.size())
	for t in range(int(_df_w.size() / 3)):
		var a := _df_w[t * 3] - _df_ctr
		var b := _df_w[t * 3 + 1] - _df_ctr
		var c := _df_w[t * 3 + 2] - _df_ctr
		var nn := Plane(a, b, c).normal
		vs[t * 3] = a
		vs[t * 3 + 1] = b
		vs[t * 3 + 2] = c
		ns[t * 3] = nn
		ns[t * 3 + 1] = nn
		ns[t * 3 + 2] = nn
	var tn: int = int(_df_w.size() / 3)
	if tn > 12:
		var norm_map := {}
		for t in range(tn):
			var a := vs[t * 3]
			var b := vs[t * 3 + 1]
			var c := vs[t * 3 + 2]
			var fn := (c - a).cross(b - a)
			if fn.length_squared() > 1e-12:
				fn = fn.normalized()
				norm_map[a] = norm_map.get(a, Vector3.ZERO) + fn
				norm_map[b] = norm_map.get(b, Vector3.ZERO) + fn
				norm_map[c] = norm_map.get(c, Vector3.ZERO) + fn
		for i in range(vs.size()):
			var vn: Vector3 = norm_map.get(vs[i], ns[i])
			if vn.length_squared() > 1e-12:
				ns[i] = vn.normalized()
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	if _df_uvs.size() == vs.size():
		arr[Mesh.ARRAY_TEX_UV] = _df_uvs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _df_build() -> void:
	_df_h.clear()
	var fcl := {}
	for t in range(int(_df_w.size() / 3)):
		var a := _df_w[t * 3]
		var b := _df_w[t * 3 + 1]
		var c := _df_w[t * 3 + 2]
		var cr := (b - a).cross(c - a)
		var ar := cr.length() * 0.5
		if ar < 0.00001:
			continue
		var nn := cr.normalized()
		var fk := "%d|%d|%d|%d" % [roundi(nn.x * 20.0), roundi(nn.y * 20.0), roundi(nn.z * 20.0), roundi(nn.dot(a) * 10.0)]
		if not fcl.has(fk):
			fcl[fk] = {"ar": 0.0, "ps": {}}
		var e: Dictionary = fcl[fk]
		e["ar"] = float(e["ar"]) + ar
		var ps: Dictionary = e["ps"]
		ps[_df_key(a)] = a
		ps[_df_key(b)] = b
		ps[_df_key(c)] = c
	var cl: Array = fcl.values()
	cl.sort_custom(func(x, y): return float(x["ar"]) > float(y["ar"]))
	for ci in range(mini(cl.size(), 120)):
		var ps2: Dictionary = (cl[ci] as Dictionary)["ps"]
		var sum := Vector3.ZERO
		var ks := {}
		for kk in ps2:
			sum += ps2[kk]
			ks[kk] = true
		_df_h.append({"k": 1, "p": sum / float(ps2.size()), "ks": ks})
	var seen := {}
	for p in _df_w:
		var key := _df_key(p)
		if seen.has(key):
			continue
		seen[key] = true
		_df_h.append({"k": 0, "p": p, "ks": {key: true}})
		if seen.size() >= 300:
			break
	var emap := {}
	for t2 in range(int(_df_w.size() / 3)):
		var tv: Array = [_df_w[t2 * 3], _df_w[t2 * 3 + 1], _df_w[t2 * 3 + 2]]
		var tn: Vector3 = Plane(tv[0], tv[1], tv[2]).normal
		for e2 in range(3):
			var pa: Vector3 = tv[e2]
			var pb: Vector3 = tv[(e2 + 1) % 3]
			var ka := _df_key(pa)
			var kb := _df_key(pb)
			if ka == kb:
				continue
			var ek: String = ("%s|%s" % [ka, kb]) if ka < kb else ("%s|%s" % [kb, ka])
			if not emap.has(ek):
				emap[ek] = {"a": pa, "b": pb, "ka": ka, "kb": kb, "ns": []}
			((emap[ek] as Dictionary)["ns"] as Array).append(tn)
	for ek2 in emap:
		var ed: Dictionary = emap[ek2]
		var nl: Array = ed["ns"]
		if nl.size() >= 2 and (nl[0] as Vector3).dot(nl[1] as Vector3) > 0.9:
			continue
		_df_h.append({"k": 2, "p": ((ed["a"] as Vector3) + (ed["b"] as Vector3)) * 0.5, "ks": {ed["ka"]: true, ed["kb"]: true}})
		if _df_h.size() > 700:
			break

func _df_toggle() -> void:
	if _cg_on:
		if _cg_busy:
			return
		_cg_exit()
		_say(I18nScript.t("Deformation off"), 1.5)
		return
	if _df_on:
		_df_exit()
		_say(I18nScript.t("Deformation off"), 1.5)
		return
	if _selected.is_empty():
		_say(I18nScript.t("Select an object first"), 2.0)
		return
	if _is_sprint_start_selected() or _is_sprint_finish_selected():
		_say(I18nScript.t("Sprint points cannot be deformed"), 2.0)
		return
	if _is_bounds_selected():
		_say(I18nScript.t("Deformation is unavailable for the 3D map bounds zone"), 2.5)
		return
	if _is_freeze_spawn_selected():
		_say(I18nScript.t("Deformation is unavailable for the spawn platform"), 2.5)
		return
	_cg_start()

func _df_exit() -> void:
	if _cg_on:
		_cg_exit()
		return
	_df_on = false
	_df_drag = false
	_df_pushed = false
	_df_a = -1
	_df_i = -1
	_df_h.clear()
	_df_w = PackedVector3Array()
	if _df_root != null:
		_df_root.visible = false

func _df_pick() -> int:
	var m := _mpos()
	var best := 22.0
	var out := -1
	for j in range(_df_h.size()):
		var h: Dictionary = _df_h[j]
		var wp: Vector3 = h["p"]
		if _cam.is_position_behind(wp):
			continue
		var sd := _cam.unproject_position(wp).distance_to(m)
		if int(h["k"]) == 0:
			sd -= 6.0
		elif int(h["k"]) == 2:
			sd -= 3.0
		if sd < best:
			best = sd
			out = j
	return out

func _df_press() -> void:
	if _cg_on:
		_cg_press()
		return
	var j := _df_pick()
	if j < 0:
		return
	var h: Dictionary = _df_h[j]
	_df_a = j
	_df_drag = true
	_df_pushed = false
	_df_orig = _df_w.duplicate()
	_df_set = h["ks"]
	_df_cen = h["p"]
	_df_k = 1.0
	_df_d = Vector3.ZERO
	_df_n = -_cam.global_transform.basis.z
	_df_f0 = _ray_plane(_cam.project_ray_origin(_mpos()), _cam.project_ray_normal(_mpos()), _df_cen, _df_n)

func _df_update() -> void:
	if _cg_on:
		_cg_update()
		return
	if not _df_drag:
		return
	var h := _ray_plane(_cam.project_ray_origin(_mpos()), _cam.project_ray_normal(_mpos()), _df_cen, _df_n)
	var d := h - _df_f0
	if _snap:
		d = d.snapped(Vector3(SNAP, SNAP, SNAP))
	if d.length() > 40.0:
		return
	_df_d = d
	_df_apply()

func _df_wheel(up: bool) -> void:
	if _cg_on:
		_cg_wheel(up)
		return
	if not _df_drag:
		return
	_df_k = clampf(_df_k * (1.1 if up else 1.0 / 1.1), 0.05, 5.0)
	_df_apply()

func _df_apply() -> void:
	if not _df_pushed:
		_df_pushed = true
		_push_undo(I18nScript.t("Deformation"))
	for k in range(_df_orig.size()):
		var p := _df_orig[k]
		if _df_set.has(_df_key(p)):
			_df_w[k] = _df_cen + (p - _df_cen) * _df_k + _df_d
	var n := _nodes[_df_i] as Node3D
	var mi := n.get_child(0) as MeshInstance3D
	if mi != null:
		mi.mesh = _df_mesh()
		if _cut_mode and n == _cut_node:
			var wire := mi.get_node_or_null("cutter_wireframe") as MeshInstance3D
			if wire != null:
				wire.mesh = _build_cutter_edges(mi.mesh)

func _df_end() -> void:
	if _cg_on:
		_cg_end()
		return
	if not _df_drag:
		return
	_df_drag = false
	_df_a = -1
	if _df_pushed:
		_df_pushed = false
		_df_store()
		_df_rebuild()
		_df_build()

func _df_draw(mi: MeshInstance3D, pts: Array, s: float) -> void:
	var im := mi.mesh as ImmediateMesh
	im.clear_surfaces()
	if pts.is_empty():
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in pts:
		var p: Vector3 = item
		var top := p + Vector3(0.0, s, 0.0)
		var bot := p - Vector3(0.0, s, 0.0)
		var e0 := p + Vector3(s, 0.0, 0.0)
		var e1 := p + Vector3(0.0, 0.0, -s)
		var e2 := p - Vector3(s, 0.0, 0.0)
		var e3 := p + Vector3(0.0, 0.0, s)
		im.surface_add_vertex(top)
		im.surface_add_vertex(e0)
		im.surface_add_vertex(e1)
		im.surface_add_vertex(top)
		im.surface_add_vertex(e1)
		im.surface_add_vertex(e2)
		im.surface_add_vertex(top)
		im.surface_add_vertex(e2)
		im.surface_add_vertex(e3)
		im.surface_add_vertex(top)
		im.surface_add_vertex(e3)
		im.surface_add_vertex(e0)
		im.surface_add_vertex(bot)
		im.surface_add_vertex(e1)
		im.surface_add_vertex(e0)
		im.surface_add_vertex(bot)
		im.surface_add_vertex(e2)
		im.surface_add_vertex(e1)
		im.surface_add_vertex(bot)
		im.surface_add_vertex(e3)
		im.surface_add_vertex(e2)
		im.surface_add_vertex(bot)
		im.surface_add_vertex(e0)
		im.surface_add_vertex(e3)
	im.surface_end()

func _df_build_root() -> void:
	if _df_root != null:
		return
	_df_root = Node3D.new()
	add_child(_df_root)
	_df_ol = _giz_mesh(ImmediateMesh.new(), Color(0.04, 0.04, 0.06))
	(_df_ol.material_override as StandardMaterial3D).render_priority = 99
	_df_vl = _giz_mesh(ImmediateMesh.new(), Color(0.3, 0.95, 1.0))
	(_df_vl.material_override as StandardMaterial3D).render_priority = 100
	_df_fl = _giz_mesh(ImmediateMesh.new(), Color(1.0, 0.6, 0.2))
	_df_al = _giz_mesh(ImmediateMesh.new(), Color(1.0, 0.95, 0.2))
	(_df_al.material_override as StandardMaterial3D).render_priority = 100
	_df_root.add_child(_df_ol)
	_df_root.add_child(_df_vl)
	_df_root.add_child(_df_fl)
	_df_root.add_child(_df_al)
	_df_root.visible = false

func _df_refresh() -> void:
	if _flying or not _df_on:
		if _df_root != null:
			_df_root.visible = false
		return
	_df_build_root()
	if _cg_on:
		_cg_refresh()
		return
	var vis := _df_on
	if _df_on and (_selected.size() != 1 or _df_i < 0 or _df_i >= _nodes.size() or _nodes[_df_i] != _selected[0]):
		_df_exit()
		vis = false
	_df_root.visible = vis
	if not vis:
		return
	var hv := _df_a if _df_drag else _df_pick()
	var vp: Array = []
	var fp: Array = []
	var ap: Array = []
	if _df_drag:
		ap.append(_df_cen + _df_d)
	else:
		for j in range(_df_h.size()):
			var h: Dictionary = _df_h[j]
			if j == hv:
				ap.append(h["p"])
			elif int(h["k"]) == 0:
				vp.append(h["p"])
			else:
				fp.append(h["p"])
	var cd := maxf(_cam.global_position.distance_to(_df_ctr), 0.5)
	var s := clampf(cd * 0.012, 0.03, 0.6)
	_df_draw(_df_vl, vp, s)
	_df_draw(_df_fl, fp, s * 1.5)
	_df_draw(_df_al, ap, s * 2.5)

func _pl_t(u: float, v: float) -> float:
	match _pl_shape:
		1:
			return maxf(absf(u), absf(v))
		2:
			return maxf(-v, maxf(0.866 * u + 0.5 * v, -0.866 * u + 0.5 * v)) * 2.0
		3:
			return maxf(absf(v), maxf(absf(0.866 * u + 0.5 * v), absf(0.866 * u - 0.5 * v))) / 0.866
	return sqrt(u * u + v * v)

var _pl_dkey: Array = []
const PL_REFINE_STEP := 0.35

func _pl_w(t: float) -> float:
	if t >= 1.0:
		return 0.0
	match _pl_method:
		1:
			return 1.0 if t < 0.92 else (1.0 - t) / 0.08
		2:
			return 1.0 - t
		3:
			return smoothstep(1.0, 0.45, t)
		4:
			return sin(PI * t)
	var k := 1.0 - t * t
	return k * k

func _pl_axes() -> void:
	var a := _pl_n.cross(Vector3.UP)
	if a.length() < 0.1:
		a = _pl_n.cross(Vector3.RIGHT)
	_pl_tu = a.normalized()
	_pl_tv = _pl_n.cross(_pl_tu)

func _pl_ok(i: int) -> bool:
	var o: Dictionary = _data["objects"][i]
	var ty := str(o.get("type", "block"))
	if ty == "light" or ty == "drone" or ty == "text" or ty == "baked" or ty == "gate_sq" or ty == "gate_circle" or ty.begins_with("sig_") or ty.begins_with("pattern_") or ty.begins_with("oneway_") or IO.is_freeze_spawn_type(ty) or ty == "duel_spawn_1" or ty == "duel_spawn_2" or ty == "duel_zone_box" or o.has("lt"):
		return false
	var nd := _nodes[i] as Node3D
	return nd.get_child_count() > 0 and nd.get_child(0) is MeshInstance3D

func _pl_near(nd: Node3D, c: Vector3) -> bool:
	if nd.get_child_count() > 0 and nd.get_child(0) is MeshInstance3D:
		var mi := nd.get_child(0) as MeshInstance3D
		return (nd.global_transform * mi.get_aabb()).grow(_pl_r * 1.3).has_point(c)
	return nd.global_position.distance_to(c) < _pl_r * 1.3

func _pl_tri(o: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	o.push_back(a)
	o.push_back(b)
	o.push_back(c)

func _pl_refine(w: PackedVector3Array, c: Vector3, r: float) -> PackedVector3Array:
	var el2 := clampf(r * 0.12, 0.05, 0.4) * clampf(r * 0.12, 0.05, 0.4)
	var rr := r * 1.3
	for _pass in range(6):
		if int(w.size() / 3) > 30000:
			break
		var mk := {}
		for t in range(int(w.size() / 3)):
			for e in range(3):
				var a := w[t * 3 + e]
				var b := w[t * 3 + (e + 1) % 3]
				var d2 := a.distance_squared_to(b)
				if d2 > el2 and ((a + b) * 0.5).distance_to(c) < rr + sqrt(d2) * 0.5:
					mk[_df_key((a + b) * 0.5)] = true
		if mk.is_empty():
			break
		var o := PackedVector3Array()
		for t2 in range(int(w.size() / 3)):
			var v: Array[Vector3] = [w[t2 * 3], w[t2 * 3 + 1], w[t2 * 3 + 2]]
			var m: Array[Vector3] = []
			var fl: Array = []
			var cnt := 0
			for e2 in range(3):
				var mid := (v[e2] + v[(e2 + 1) % 3]) * 0.5
				m.append(mid)
				var hit := mk.has(_df_key(mid))
				fl.append(hit)
				if hit:
					cnt += 1
			if cnt == 0:
				_pl_tri(o, v[0], v[1], v[2])
			elif cnt == 3:
				_pl_tri(o, v[0], m[0], m[2])
				_pl_tri(o, m[0], v[1], m[1])
				_pl_tri(o, m[2], m[1], v[2])
				_pl_tri(o, m[0], m[1], m[2])
			elif cnt == 1:
				var k := fl.find(true)
				_pl_tri(o, v[k], m[k], v[(k + 2) % 3])
				_pl_tri(o, m[k], v[(k + 1) % 3], v[(k + 2) % 3])
			else:
				var u := fl.find(false)
				var pa := v[(u + 2) % 3]
				var pb := v[u]
				var pc := v[(u + 1) % 3]
				var pp := m[(u + 2) % 3]
				var pq := m[(u + 1) % 3]
				_pl_tri(o, pa, pp, pq)
				_pl_tri(o, pp, pb, pc)
				_pl_tri(o, pp, pc, pq)
		w = o
	return w

func _pl_prep(i: int) -> void:
	var n := _opt_thaw(i)
	if n == null or n.get_child_count() == 0 or not (n.get_child(0) is MeshInstance3D):
		_pl_st[i] = {}
		return
	var mi := n.get_child(0) as MeshInstance3D
	var orig_mesh := mi.mesh
	var fc: PackedVector3Array = orig_mesh.get_faces()
	if fc.size() < 3:
		_pl_st[i] = {}
		return
	var orig_sc := n.scale
	if not orig_sc.is_equal_approx(Vector3.ONE):
		for k in range(fc.size()):
			fc[k] *= orig_sc
		n.scale = Vector3.ONE
	var od: Dictionary = _data["objects"][i]
	var orig_uvs := PackedVector2Array()
	if od.has("paint_png") and str(od.get("paint_png", "")) != "":
		var soup := PixelPainter.extract_object_paint_soup(od, mi)
		var sv: PackedVector3Array = soup["verts"]
		var suv: PackedVector2Array = soup["uvs"]
		if sv.size() >= 3 and suv.size() == sv.size():
			fc = sv
			if not orig_sc.is_equal_approx(Vector3.ONE):
				for k in range(fc.size()):
					fc[k] *= orig_sc
			orig_uvs = suv
	var sm := SculptMesh.from_soup(fc, 0.001, orig_uvs)
	if sm.tri_count() < 1:
		_pl_st[i] = {}
		_say(I18nScript.t("This object cannot be sculpted"), 2.5)
		return
	var area := sm.surface_area()
	var edge := clampf(sqrt(maxf(area, 0.01) / 1200.0), 0.12, 1.2)
	if sm.tri_count() < 1200:
		sm.tessellate(edge, 2000)
	sm.build_hash(maxf(0.15, _pl_r))
	if sm.capped:
		_say(I18nScript.t("Polygon limit (%d): detail cannot increase further") % SculptMesh.MAX_TRIS, 3.0)
	var am := sm.to_array_mesh()
	var lod := n.get_node_or_null("OptLod")
	if lod != null:
		lod.queue_free()
		mi.visibility_range_end = 0.0
	mi.mesh = am
	var xf := n.global_transform
	_pl_st[i] = {"sm": sm, "am": am, "mi": mi, "xf": xf, "inv": xf.affine_inverse(), "edge": edge, "orig_scale": orig_sc, "orig_mesh": orig_mesh, "orig_verts": sm.verts.duplicate()}

func _pl_coll(_i: int) -> void:
	return

func _pl_press(btn: int) -> void:
	if _is_bounds_selected():
		_say(I18nScript.t("Sculpt is unavailable for the 3D map bounds zone"), 2.5)
		return
	if _is_freeze_spawn_selected():
		_say(I18nScript.t("Sculpt is unavailable for the spawn platform"), 2.5)
		return
	if _pl_mode == 0:
		var has_b := false
		for n in _selected:
			var kb: int = _node_idx.get(n, -1)
			if kb >= 0:
				var ob := _data["objects"][kb] as Dictionary
				if str(ob.get("type", "")) == "baked" or _opt2_is_inst(ob):
					has_b = true
					break
		if has_b:
			_unbake_sel(true)
	var ok := false
	for n2 in _selected:
		var k2: int = _node_idx.get(n2, -1)
		if k2 >= 0:
			var ty2 := str((_data["objects"][k2] as Dictionary).get("type", ""))
			if not IO.is_freeze_spawn_type(ty2) and (_pl_mode == 1 or _pl_ok(k2)):
				ok = true
	if not ok:
		_say(I18nScript.t("Select an object (Select tool, Ctrl+LMB)"), 2.5)
		return
	_pl_drag = true
	_pl_btn = btn
	_pl_sign = 1.0 if btn == MOUSE_BUTTON_RIGHT else -1.0
	_pl_pushed = false
	_pl_st = {}
	_pl_cl = 0.0
	_pl_dt = 0.0

func _pl_step(r: Dictionary, dt: float) -> void:
	if not _selected.has(r["collider"]):
		return
	Opt2Prof.b("pl.step")
	var c: Vector3 = r["position"]
	var ids: Array = []
	for n in _selected:
		var k: int = _node_idx.get(n, -1)
		if k >= 0:
			var ty_s := str((_data["objects"][k] as Dictionary).get("type", ""))
			if not IO.is_freeze_spawn_type(ty_s) and (_pl_mode == 1 or _pl_ok(k)):
				ids.append(k)
	for i in ids:
		var nd := _nodes[i] as Node3D
		if nd == null or not _pl_near(nd, c):
			continue
		if _pl_mode == 1:
			_opt2_undo_begin([i])
			_pl_pushed = true
			var move_amt := (0.05 + _pl_str * 0.05) * dt
			var move_sign := 1.0 if _pl_btn == MOUSE_BUTTON_RIGHT else -1.0
			var np := nd.position + _pl_n * (move_amt * move_sign)
			nd.position = np
			(_data["objects"][i] as Dictionary)["pos"] = [np.x, np.y, np.z]
			_mark_dirty()
			continue
		if not _pl_st.has(i):
			_opt2_undo_begin([i])
			_pl_pushed = true
			_pl_prep(i)
			nd = _nodes[i] as Node3D
		var st: Dictionary = _pl_st[i]
		if st.is_empty():
			continue
		var sm: SculptMesh = st["sm"]
		var inv: Transform3D = st["inv"]
		var edge: float = float(st.get("edge", 0.1))
		var cl: Vector3 = inv * c
		var nl: Vector3 = (inv.basis * _pl_n).normalized()
		var ul: Vector3 = (inv.basis * _pl_tu).normalized()
		var vl: Vector3 = (inv.basis * _pl_tv).normalized()
		var r_eff := maxf(_pl_r, edge * 1.5)

		var eff_mode := _pl_bm
		var is_rmb := _pl_btn == MOUSE_BUTTON_RIGHT
		if eff_mode == 0 and is_rmb:
			eff_mode = 1
		elif eff_mode == 1 and is_rmb:
			eff_mode = 0

		var amt := (0.01 + (_pl_str / 100.0) * 0.12) * 10.0 * dt
		if eff_mode == 2 or eff_mode == 3:
			amt = clampf((_pl_str / 100.0) * 12.0 * dt, 0.04, 0.85)

		var res: Dictionary = sm.apply_brush(cl, r_eff, amt, eff_mode, nl, _pl_shape, _pl_method, ul, vl, true)
		var dirty: PackedInt32Array = res["dirty"]
		if dirty.is_empty():
			continue

		if eff_mode <= 1 and st.has("orig_verts"):
			var ov: PackedVector3Array = st["orig_verts"]
			var max_d := r_eff * 0.85
			for vi in dirty:
				var v_disp: Vector3 = sm.verts[vi] - ov[vi]
				var proj: float = v_disp.dot(nl)
				if absf(proj) > max_d:
					sm.verts[vi] = ov[vi] + (v_disp - nl * proj) + nl * (signf(proj) * max_d)

		sm.update_normals_local(dirty)
		st["dirty"] = true
		var am := sm.to_array_mesh()
		(st["mi"] as MeshInstance3D).mesh = am
		st["am"] = am
	Opt2Prof.e("pl.step")

func _pl_end() -> void:
	if not _pl_drag:
		return
	_pl_drag = false
	Opt2Prof.b("pl.end")
	for i in _pl_st.keys():
		var st: Dictionary = _pl_st[i]
		if st.is_empty():
			continue
		if not st.has("dirty"):
			if st.has("orig_scale"):
				var sc_orig: Vector3 = st["orig_scale"]
				if not sc_orig.is_equal_approx(Vector3.ONE):
					var nd_orig: Node3D = _nodes[i] as Node3D
					if nd_orig != null:
						nd_orig.scale = sc_orig
						if nd_orig.get_child_count() > 0 and nd_orig.get_child(0) is MeshInstance3D:
							(nd_orig.get_child(0) as MeshInstance3D).mesh = st.get("orig_mesh")
			continue
		var soup: PackedVector3Array = (st["sm"] as SculptMesh).to_soup()
		if soup.size() < 3:
			continue
		var soup_uvs: PackedVector2Array = (st["sm"] as SculptMesh).to_soup_uvs()
		var xf: Transform3D = st["xf"]
		var w := PackedVector3Array()
		w.resize(soup.size())
		var mn := xf * soup[0]
		var mx := mn
		for k in range(soup.size()):
			var p := xf * soup[k]
			w[k] = p
			mn = mn.min(p)
			mx = mx.max(p)
		var sz := mx - mn
		var ob_t := str((_data["objects"][i] as Dictionary).get("type", ""))
		var is_thin := ob_t == "slab" or ob_t == "wall" or ob_t == "tile" or ob_t == "beam"
		var min_thick := IO.MIN_MAP_OBJECT_THICKNESS if is_thin else IO.MIN_MAP_OBJECT_SIZE
		if maxf(sz.x, maxf(sz.y, sz.z)) < IO.MIN_MAP_OBJECT_SIZE or minf(sz.x, minf(sz.y, sz.z)) < min_thick:
			var k := 1.0
			var max_d := maxf(sz.x, maxf(sz.y, sz.z))
			if max_d < IO.MIN_MAP_OBJECT_SIZE:
				k = maxf(k, IO.MIN_MAP_OBJECT_SIZE / maxf(max_d, 0.001))
			var ctr0 := (mn + mx) * 0.5
			for idx in range(w.size()):
				var p2 := w[idx]
				var d_rel := p2 - ctr0
				for ax in range(3):
					if sz[ax] < min_thick:
						d_rel[ax] *= min_thick / maxf(sz[ax], 0.001)
					else:
						d_rel[ax] *= k
				w[idx] = ctr0 + d_rel
			mn = w[0]
			mx = w[0]
			for p in w:
				mn = mn.min(p)
				mx = mx.max(p)
		_df_ctr = (mn + mx) * 0.5
		_df_w = w
		_df_uvs = soup_uvs
		_df_i = i
		_df_store()
		_df_rebuild()
	_df_i = -1
	_df_w = PackedVector3Array()
	_df_uvs = PackedVector2Array()
	_pl_st.clear()
	_pl_dkey = []
	if _pl_pushed:
		_pl_pushed = false
		_opt2_undo_commit(I18nScript.t("Sculpt"))
	Opt2Prof.e("pl.end")

func _pl_exit() -> void:
	_pl_end()
	if _pl_root != null:
		_pl_root.visible = false
	if _pl_panel != null:
		_pl_panel.visible = false

func _pl_wheel(up: bool) -> void:
	_pl_r = clampf(_pl_r * (1.1 if up else 1.0 / 1.1), 0.1, 6.0)
	if _pl_size_lbl != null:
		_pl_size_lbl.text = I18nScript.t("Brush size: %.2f") % _pl_r
	var szs = get_meta("pl_size_sl", null)
	if szs != null and is_instance_valid(szs):
		(szs as HSlider).set_value_no_signal(_pl_r)

func _pl_draw(c: Vector3) -> void:
	var r_vis := _pl_r
	for st in _pl_st.values():
		if not st.is_empty() and st.has("edge"):
			r_vis = maxf(r_vis, float(st["edge"]) * 1.5)
	if _pl_ring_ol != null:
		var imo := _pl_ring_ol.mesh as ImmediateMesh
		imo.clear_surfaces()
		imo.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for k in range(73):
			var a := TAU * float(k) / 72.0
			var dx := cos(a)
			var dy := sin(a)
			var s := (r_vis * 1.018) / _pl_t(dx, dy)
			imo.surface_add_vertex(c + _pl_n * 0.029 + _pl_tu * (dx * s) + _pl_tv * (dy * s))
		imo.surface_end()
		imo.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for k in range(73):
			var a := TAU * float(k) / 72.0
			var dx := cos(a)
			var dy := sin(a)
			var s := (r_vis * 0.982) / _pl_t(dx, dy)
			imo.surface_add_vertex(c + _pl_n * 0.029 + _pl_tu * (dx * s) + _pl_tv * (dy * s))
		imo.surface_end()
	(_pl_ring.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.8, 0.2) if _pl_mode == 0 else Color(0.3, 0.9, 1.0)
	var im := _pl_ring.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for k in range(73):
		var a := TAU * float(k) / 72.0
		var dx := cos(a)
		var dy := sin(a)
		var s := r_vis / _pl_t(dx, dy)
		im.surface_add_vertex(c + _pl_n * 0.03 + _pl_tu * (dx * s) + _pl_tv * (dy * s))
	im.surface_end()

func _pl_tick(delta: float) -> void:
	if _pl_root == null:
		_pl_root = Node3D.new()
		add_child(_pl_root)
		_pl_ring_ol = _giz_mesh(ImmediateMesh.new(), Color(0.04, 0.04, 0.06))
		(_pl_ring_ol.material_override as StandardMaterial3D).render_priority = 99
		_pl_root.add_child(_pl_ring_ol)
		_pl_ring = _giz_mesh(ImmediateMesh.new(), Color(1.0, 0.8, 0.2))
		(_pl_ring.material_override as StandardMaterial3D).render_priority = 100
		_pl_root.add_child(_pl_ring)
		_pl_root.visible = false
	var on := _tool == TOOL.PLASTIC
	if _pl_panel != null:
		_pl_panel.visible = on and _ui_mode == UI.NONE
	if _pl_drag and (not on or _flying or not Input.is_mouse_button_pressed(_pl_btn as MouseButton)):
		_pl_end()
	if not on or _flying or _rmb or (_ui_mode != UI.NONE and _ui_mode != UI.LAYERS):
		_pl_root.visible = false
		return
	var rd := _cam.project_ray_normal(_mpos())
	var r := _ray()
	if r.is_empty() or (_ui_hover_c and not _pl_drag):
		_pl_root.visible = false
		return
	var nrm: Vector3 = r["normal"]
	if nrm.dot(rd) > 0.0:
		nrm = -nrm
	_pl_n = (_pl_n.lerp(nrm, 0.35) if _pl_drag else nrm).normalized()
	_pl_axes()
	var c: Vector3 = r["position"]
	_pl_root.visible = true
	var dk: Array = [c, _pl_n, _pl_r, _pl_mode, _pl_shape]
	if dk != _pl_dkey:
		_pl_dkey = dk
		_pl_draw(c)
	if _pl_drag:
		_pl_dt += delta
		if _pl_dt >= 0.033:
			var dt := _pl_dt
			_pl_dt = 0.0
			_pl_step(r, dt)

func _ld_target() -> int:
	for n in _selected:
		if not is_instance_valid(n):
			continue
		var k: int = _node_idx.get(n, -1)
		if k < 0 or k >= _nodes.size():
			continue
		var o: Dictionary = _data["objects"][k]
		if (str(o.get("type", "")) == "light" or o.has("lt")) and int(o.get("lmode", 0)) == 1:
			return k
	return -1

func _ld_dir_world(k: int) -> Vector3:
	var o: Dictionary = _data["objects"][k]
	var d := IO.vec3(o.get("dir"), Vector3(0.0, -1.0, 0.0))
	if d.length() < 0.001:
		d = Vector3(0.0, -1.0, 0.0)
	return ((_nodes[k] as Node3D).global_transform.basis.orthonormalized() * d.normalized()).normalized()

func _ld_len(c: Vector3) -> float:
	return clampf(_cam.global_position.distance_to(c) * 0.3, 1.5, 8.0)

func _ld_build() -> void:
	_ld_root = Node3D.new()
	_ld_root.visible = false
	add_child(_ld_root)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.03
	cm.height = 1.0
	cm.radial_segments = 8
	_ld_shaft = _giz_mesh(cm, Color(0.2, 0.5, 1.0))
	_ld_root.add_child(_ld_shaft)
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	_ld_tip = _giz_mesh(sm, Color(0.2, 0.95, 1.0))
	_ld_root.add_child(_ld_tip)

func _ld_refresh() -> void:
	if _ld_root == null:
		_ld_build()
	var k := -1
	if _lt_open and _tool == TOOL.SELECT and not _bs_on and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS):
		k = _ld_target()
	if k < 0:
		_ld_root.visible = false
		return
	var c := (_nodes[k] as Node3D).global_position
	var dv := _ld_dir_world(k)
	var ln := _ld_len(c)
	var s := clampf(ln * 0.5, 1.0, 4.0)
	_ld_root.visible = true
	_ld_tip.global_position = c + dv * ln
	_ld_tip.scale = Vector3.ONE * s
	_ld_shaft.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dv)) * Basis.from_scale(Vector3(s, ln, s)), c + dv * ln * 0.5)

func _ld_pick() -> bool:
	var k := _ld_target()
	if k < 0:
		return false
	var c := (_nodes[k] as Node3D).global_position
	var dv := _ld_dir_world(k)
	var ln := _ld_len(c)
	var s := clampf(ln * 0.5, 1.0, 4.0)
	var o := _cam.project_ray_origin(_mpos())
	var d := _cam.project_ray_normal(_mpos())
	if _ray_sphere(o, d, c + dv * ln, 0.3 * s) < 0.0:
		return false
	_ld_idx = k
	_ld_plane_p = c + dv * ln
	return true

func _ld_start() -> void:
	_ld_drag = true
	_ld_pushed = false
	_ld_plane_n = -_cam.global_transform.basis.z

func _ld_update() -> void:
	if _ld_idx < 0 or _ld_idx >= _nodes.size():
		return
	var n := _nodes[_ld_idx] as Node3D
	var c := n.global_position
	var h := _ray_plane(_cam.project_ray_origin(_mpos()), _cam.project_ray_normal(_mpos()), _ld_plane_p, _ld_plane_n)
	var w := h - c
	if w.length() < 0.05:
		return
	if not _ld_pushed:
		_ld_pushed = true
		_push_undo(I18nScript.t("Light direction"))
	var ld: Vector3 = (n.global_transform.basis.orthonormalized().inverse() * w.normalized()).normalized()
	var od: Dictionary = _data["objects"][_ld_idx]
	od["dir"] = [snappedf(ld.x, 0.001), snappedf(ld.y, 0.001), snappedf(ld.z, 0.001)]
	_lamp_refresh(_ld_idx)
	_mark_dirty()

func _ld_end() -> void:
	_ld_drag = false
