extends "res://scripts/maps/editor/editor_ui_misc.gd"

func _fly_unbake() -> void:
	if _fly_root != null:
		_fly_root.queue_free()
		_fly_root = null
	for mn in _frozen_res.get("nodes", []):
		if is_instance_valid(mn):
			(mn as Node3D).visible = true
	var sp_restore: RID = get_world_3d().space
	for rbd in _frozen_res.get("rids", []):
		if (rbd as RID).is_valid():
			PhysicsServer3D.body_set_space(rbd as RID, sp_restore)
			PhysicsServer3D.body_set_collision_layer(rbd as RID, 1)
	for fi in _frozen:
		var fr: Dictionary = _frozen[fi]
		IO.opt_chunk_set_live(fr["chunk"] as Dictionary, int(fr["shape_idx"]), true)
	for i in range(_nodes.size()):
		var n := _nodes[i] as Node3D
		if n == null:
			continue
		if n.get_parent() == null:
			add_child(n)
		n.visible = true
		if n is CollisionObject3D:
			(n as CollisionObject3D).collision_layer = 1
	if has_method("_update_pattern_frames_visibility"):
		call("_update_pattern_frames_visibility")

func _fly_bake() -> void:
	_fly_root = Node3D.new()
	add_child(_fly_root)
	IO.build_all(_fly_root, _data["objects"], true)
	for mn in _frozen_res.get("nodes", []):
		if is_instance_valid(mn):
			(mn as Node3D).visible = false
	for rbd in _frozen_res.get("rids", []):
		if (rbd as RID).is_valid():
			PhysicsServer3D.body_set_collision_layer(rbd as RID, 0)
			PhysicsServer3D.body_set_space(rbd as RID, RID())
	for c in _frozen_res.get("rid_chunks", []):
		for ri in (c as Dictionary).get("r_insts", []):
			RenderingServer.instance_set_visible(ri as RID, false)
	for i in range(_nodes.size()):
		if str((_data["objects"][i] as Dictionary).get("type", "")) == "light":
			continue
		var n := _nodes[i] as Node3D
		if n == null:
			continue
		n.visible = false
		if n is CollisionObject3D:
			(n as CollisionObject3D).collision_layer = 0
		if n.get_parent() == self:
			remove_child(n)

func _fly_bake_async() -> bool:
	_fly_root = Node3D.new()
	add_child(_fly_root)
	var ok: bool = await IO.build_all_async(_fly_root, _data["objects"], get_tree(), true, false, func(ratio: float, step_txt: String) -> void:
		_prog_update(25.0 + ratio * 55.0, step_txt)
	)
	if not ok or not is_inside_tree():
		if is_instance_valid(_fly_root):
			_fly_root.queue_free()
		_fly_root = null
		return false
	for mn in _frozen_res.get("nodes", []):
		if is_instance_valid(mn):
			(mn as Node3D).visible = false
	for rbd in _frozen_res.get("rids", []):
		if (rbd as RID).is_valid():
			PhysicsServer3D.body_set_collision_layer(rbd as RID, 0)
			PhysicsServer3D.body_set_space(rbd as RID, RID())
	for c in _frozen_res.get("rid_chunks", []):
		for ri in (c as Dictionary).get("r_insts", []):
			RenderingServer.instance_set_visible(ri as RID, false)
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var slice_t: int = Time.get_ticks_usec()
	for i in range(_nodes.size()):
		if str((_data["objects"][i] as Dictionary).get("type", "")) == "light":
			continue
		var n := _nodes[i] as Node3D
		if n == null:
			continue
		n.visible = false
		if n is CollisionObject3D:
			(n as CollisionObject3D).collision_layer = 0
		if n.get_parent() == self:
			remove_child(n)
		if not is_headless and _nodes.size() > 200 and (i & 31) == 31 and Time.get_ticks_usec() - slice_t >= 8000:
			await get_tree().process_frame
			if not is_inside_tree():
				return false
			slice_t = Time.get_ticks_usec()
	return true

func _giz_set(m: int) -> void:
	var was_open := _giz_open and _tool == TOOL.MOVE
	_giz_mode = m
	_set_tool(TOOL.MOVE)
	_giz_open = was_open

func _zoom_step() -> float:
	return maxf(0.001, _cam.global_position.distance_to(_sel_center()) * 0.02)

func _giz_scale(c: Vector3) -> float:
	return maxf(0.01, _cam.global_position.distance_to(c) * 0.1)

func _ring_angle(o: Vector3, d: Vector3, c: Vector3, ax: Vector3) -> float:
	var den := d.dot(ax)
	if absf(den) < 0.0001:
		return INF
	var t := (c - o).dot(ax) / den
	if t < 0.0:
		return INF
	var v := o + d * t - c
	var bu := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	return atan2(v.dot(ax.cross(bu)), v.dot(bu))

func _axis_t(o: Vector3, d: Vector3, c: Vector3, ax: Vector3) -> float:
	var w := o - c
	var b := ax.dot(d)
	var den := 1.0 - b * b
	if den < 0.0001:
		return INF
	return (ax.dot(w) - b * d.dot(w)) / den

func _rmb_action() -> void:
	if _tool == TOOL.SELECT or _tool == TOOL.MOVE or _tool == TOOL.SCALE:
		_right_select()
	elif _tool == TOOL.RULER:
		_ruler_clear()

func _rmb_end() -> void:
	_rmb = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_viewport():
		get_viewport().warp_mouse(_rmb_pos)
	if (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS) and _rmb_moved < 6.0 and Time.get_ticks_msec() - _rmb_t < 250:
		_mp_ovr = _rmb_pos
		_rmb_action()
		_mp_ovr = Vector2(-1.0, -1.0)

func _rmb_begin() -> void:
	_rmb = true
	_rmb_pos = get_viewport().get_mouse_position()
	_rmb_t = Time.get_ticks_msec()
	get_viewport().gui_release_focus()
	_rmb_moved = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _is_goal_selected() -> bool:
	if _selected.size() == 1 and is_instance_valid(_selected[0]):
		var m = (_selected[0] as Node).get_meta("match_entity", "")
		return str(m).begins_with("goal_")
	return false

func _is_ball_selected() -> bool:
	if _selected.size() == 1 and is_instance_valid(_selected[0]):
		var m = (_selected[0] as Node).get_meta("match_entity", "")
		return str(m).begins_with("ball_")
	return false

func _has_match_entity(me_name: String) -> bool:
	for n in _selected:
		if is_instance_valid(n) and str((n as Node).get_meta("match_entity", "")) == me_name:
			return true
	return false

func _is_sprint_start_selected() -> bool:
	return _has_match_entity("sprint_start")

func _is_sprint_finish_selected() -> bool:
	return _has_match_entity("sprint_finish")

func _is_freeze_spawn_selected() -> bool:
	for n in _selected:
		if not is_instance_valid(n):
			continue
		var idx: int = _node_idx.get(n, -1)
		if idx >= 0 and idx < (_data.get("objects", []) as Array).size():
			var od_type := str((_data["objects"][idx] as Dictionary).get("type", ""))
			if od_type == "freeze_spawn_blue" or od_type == "freeze_spawn_orange":
				return true
	return false

func _is_duel_spawn_selected() -> bool:
	for n in _selected:
		if not is_instance_valid(n):
			continue
		var idx: int = _node_idx.get(n, -1)
		if idx >= 0 and idx < (_data.get("objects", []) as Array).size():
			var od_type := str((_data["objects"][idx] as Dictionary).get("type", ""))
			if od_type == "duel_spawn_1" or od_type == "duel_spawn_2" or od_type == "freeze_spawn_blue" or od_type == "freeze_spawn_orange":
				return true
	return false

func _drag_apply_rot(ax: Vector3, deg: float) -> void:
	if deg == 0.0:
		return
	var q := Basis(ax, deg_to_rad(deg))
	var np: Array = []
	for e in _drag_orig:
		var p: Vector3 = _drag_center + q * ((e["pos"] as Vector3) - _drag_center)
		if not _node_ok(e["n"], p, q * (e["basis"] as Basis)) and _node_ok(e["n"], e["pos"], e["basis"]):
			return
		np.append(p)
	if not _drag_pushed:
		_drag_pushed = true
		if not _sel_cutters_only():
			_push_undo(I18nScript.t("Rotate", &"ed_rot_mode"))
	for j in range(_drag_orig.size()):
		var e: Dictionary = _drag_orig[j]
		var n3: Node3D = e["n"]
		var i: int = _node_idx.get(n3, -1)
		if i >= 0:
			var o: Dictionary = _data["objects"][i]
			var od_type := str(o.get("type", ""))
			if od_type == "duel_spawn_1" or od_type == "duel_spawn_2" or od_type == "freeze_spawn_blue" or od_type == "freeze_spawn_orange":
				if absf(ax.y) > 0.9:
					var new_yaw_ds: float = (q * (e["basis"] as Basis)).get_euler().y
					n3.position = np[j]
					n3.rotation = Vector3(0.0, new_yaw_ds, 0.0)
					o["pos"] = [n3.position.x, n3.position.y, n3.position.z]
					o["rot"] = [0.0, rad_to_deg(new_yaw_ds), 0.0]
			else:
				n3.position = np[j]
				n3.basis = q * (e["basis"] as Basis)
				var r := n3.rotation_degrees
				o["pos"] = [n3.position.x, n3.position.y, n3.position.z]
				o["rot"] = [r.x, r.y, r.z]
		elif n3.has_meta("match_entity"):
			var me: String = str(n3.get_meta("match_entity"))
			if me == "map_bounds":
				if _is_duel_shrink_active():
					continue
				var b := _ensure_bounds_dict()
				var sh := str(b.get("shape", IO.BOUNDS_SHAPE_BOX))
				if sh == IO.BOUNDS_SHAPE_CYLINDER:
					if absf(ax.y) > 0.9:
						var new_yaw_c: float = (q * (e["basis"] as Basis)).get_euler().y
						n3.position = np[j]
						n3.rotation = Vector3(0.0, new_yaw_c, 0.0)
						b["pos"] = [np[j].x, np[j].y, np[j].z]
						b["rot"] = [0.0, rad_to_deg(new_yaw_c), 0.0]
						_apply_bounds_data_live(true)
				else:
					n3.position = np[j]
					n3.basis = (q * (e["basis"] as Basis)).orthonormalized()
					var rb := n3.rotation_degrees
					b["pos"] = [np[j].x, np[j].y, np[j].z]
					b["rot"] = [rb.x, rb.y, rb.z]
					_apply_bounds_data_live(true)
			elif me.begins_with("goal_"):
				var team := me.trim_prefix("goal_")
				var cur_yaw: float = (q * (e["basis"] as Basis)).get_euler().y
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
				n3.basis = q * (e["basis"] as Basis)
				_sprint_pos_b = n3.position
				_sprint_rot_b = n3.rotation_degrees
				_sprint_save_current_run()
				_sprint_update_path_line()
				_update_sprint_tab_ui()
			elif me == "sprint_start":
				n3.position = np[j]
				if absf(ax.y) > 0.9:
					var new_b := q * (e["basis"] as Basis)
					var new_yaw := new_b.get_euler().y
					n3.rotation = Vector3(0.0, new_yaw, 0.0)
					_sprint_yaw_a = new_yaw
					_sprint_has_yaw_a = true
				_sprint_pos_a = n3.position
				_sprint_save_current_run()
				_sprint_update_path_line()
				_update_sprint_tab_ui()
	var cur_a_sync := _get_arena()
	if is_instance_valid(cur_a_sync) and cur_a_sync.has_method("sync_keep_out_zones"):
		cur_a_sync.sync_keep_out_zones()
	_mark_dirty()

func _drag_can_move(d: Vector3) -> bool:
	for e in _drag_orig:
		if not _node_ok(e["n"], (e["pos"] as Vector3) + d, e["basis"]) and _node_ok(e["n"], e["pos"], e["basis"]):
			return false
	return true

func _drag_slide_axis(base_d: Vector3, ax: Vector3, amount: float) -> float:
	if absf(amount) < 0.0001:
		return 0.0
	if _drag_can_move(base_d + ax * amount):
		return amount
	var lo := 0.0
	var hi := amount
	for _it in range(10):
		var mid := (lo + hi) * 0.5
		if _drag_can_move(base_d + ax * mid):
			lo = mid
		else:
			hi = mid
	if _snap:
		var snapped_lo := signf(lo) * floorf(absf(lo) / SNAP) * SNAP
		if _drag_can_move(base_d + ax * snapped_lo):
			return snapped_lo
		return 0.0
	return lo

func _drag_apply_move(d: Vector3) -> void:
	if d == Vector3.ZERO and not _drag_pushed:
		return
	if not _drag_can_move(d):
		return
	if not _drag_pushed:
		_drag_pushed = true
		_push_undo(I18nScript.t("Move", &"ed_undo_move"))
	for e in _drag_orig:
		var n3: Node3D = e["n"]
		var i: int = _node_idx.get(n3, -1)
		var p: Vector3 = (e["pos"] as Vector3) + d
		if i >= 0:
			n3.position = p
			(_data["objects"][i] as Dictionary)["pos"] = [p.x, p.y, p.z]
		elif n3.has_meta("match_entity"):
			var me: String = str(n3.get_meta("match_entity"))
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
				_sprint_update_path_line()
				_update_sprint_tab_ui()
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
				_sprint_update_path_line()
				_update_sprint_tab_ui()
	var cur_a_sync := _get_arena()
	if is_instance_valid(cur_a_sync) and cur_a_sync.has_method("sync_keep_out_zones"):
		cur_a_sync.sync_keep_out_zones()
	_mark_dirty()

func _drag_update() -> void:
	if _drag_axis == 4:
		_xf_update()
		return
	if _drag_axis == 3:
		var fo := _cam.project_ray_origin(_mpos())
		var fd := _cam.project_ray_normal(_mpos())
		var cf: Vector3 = -_cam.global_transform.basis.z
		var fp := _ray_plane(fo, fd, _drag_center + cf * _drag_depth, cf)
		var dl := fp - _drag_free_pt
		if _snap:
			dl = dl.snapped(Vector3(SNAP, SNAP, SNAP))
		_drag_apply_move(dl)
		return
	if _drag_axis >= 5 and _drag_axis <= 7:
		var pl_i := _drag_axis - 5
		var nrm: Vector3 = (_drag_gb * AXES[pl_i]).normalized()
		var u_ax: Vector3 = (_drag_gb * AXES[(pl_i + 1) % 3]).normalized()
		var v_ax: Vector3 = (_drag_gb * AXES[(pl_i + 2) % 3]).normalized()
		var po := _cam.project_ray_origin(_mpos())
		var pd := _cam.project_ray_normal(_mpos())
		var den := pd.dot(nrm)
		if absf(den) < GIZ_PLANE_RAY_DOT:
			return
		var t := (_drag_center - po).dot(nrm) / den
		var max_reach := clampf(_cam.global_position.distance_to(_drag_center) * 6.0, 50.0, REACH)
		if t <= 0.0 or t > max_reach * 2.0:
			return
		var pt := po + pd * t
		var raw_dl := pt - _drag_free_pt
		var du := clampf(raw_dl.dot(u_ax), -max_reach, max_reach)
		var dv := clampf(raw_dl.dot(v_ax), -max_reach, max_reach)
		if _snap:
			du = snappedf(du, SNAP)
			dv = snappedf(dv, SNAP)
		var dl := u_ax * du + v_ax * dv
		if not _drag_can_move(dl):
			var ok_u := _drag_slide_axis(Vector3.ZERO, u_ax, du)
			var ok_v := _drag_slide_axis(u_ax * ok_u, v_ax, dv)
			dl = u_ax * ok_u + v_ax * ok_v
		_drag_apply_move(dl)
		return
	var ax: Vector3 = _drag_gb * AXES[_drag_axis]
	var o := _cam.project_ray_origin(_mpos())
	var d := _cam.project_ray_normal(_mpos())
	if _giz_mode == 1:
		var t := _axis_t(o, d, _drag_center, ax)
		if t == INF:
			return
		_drag_apply_move(ax * (t - _drag_t0))
	else:
		var a := _ring_angle(o, d, _drag_center, ax)
		if a == INF:
			return
		_drag_acc += rad_to_deg(wrapf(a - _drag_t0, -PI, PI))
		_drag_t0 = a
		_drag_apply_rot(ax, snappedf(_drag_acc, 90.0 if _rot_axis else 1.0))

func _drag_start(ax_i: int, pt: Vector3) -> void:
	_drag_axis = ax_i
	_drag_acc = 0.0
	_drag_pushed = false
	_drag_center = _sel_center()
	_drag_orig.clear()
	var _di: Array = []
	for n in _selected:
		var n3 := n as Node3D
		_drag_orig.append({"n": n3, "pos": n3.position, "basis": n3.basis})
		var idx: int = _node_idx.get(n3, -1)
		if idx >= 0:
			_di.append(idx)
	if not _di.is_empty():
		_opt2_undo_defer(_di)
	elif _is_bounds_selected():
		_opt2_undo_defer([-1])
	_drag_gb = _giz_basis()
	var o := _cam.project_ray_origin(_mpos())
	var d := _cam.project_ray_normal(_mpos())
	if ax_i >= 5 and ax_i <= 7:
		var pl_i := ax_i - 5
		var nrm: Vector3 = (_drag_gb * AXES[pl_i]).normalized()
		var den := d.dot(nrm)
		var hit_pt := pt
		if absf(den) >= GIZ_PLANE_RAY_DOT:
			var t := (_drag_center - o).dot(nrm) / den
			if t > 0.0:
				hit_pt = o + d * t
		_drag_free_pt = hit_pt
		return
	var ax: Vector3 = _drag_gb * AXES[ax_i]
	var t0 := _axis_t(o, d, _drag_center, ax) if _giz_mode == 1 else _ring_angle(o, d, _drag_center, ax)
	_drag_t0 = 0.0 if t0 == INF else t0

func _bone_drag_start() -> void:
	_drag_depth = 0.0
	_drag_axis = 3
	_drag_acc = 0.0
	_drag_pushed = false
	_drag_center = _sel_center()
	_drag_gb = Basis.IDENTITY
	_drag_orig.clear()
	var _bdi: Array = []
	for n in _selected:
		var n3 := n as Node3D
		_drag_orig.append({"n": n3, "pos": n3.position, "basis": n3.basis})
		var idx: int = _node_idx.get(n3, -1)
		if idx >= 0:
			_bdi.append(idx)
	if not _bdi.is_empty():
		_opt2_undo_defer(_bdi)
	elif _is_bounds_selected():
		_opt2_undo_defer([-1])
	_drag_free_pt = _ray_plane(_cam.project_ray_origin(_mpos()), _cam.project_ray_normal(_mpos()), _drag_center, -_cam.global_transform.basis.z)

func _ray_plane(o: Vector3, d: Vector3, c: Vector3, nrm: Vector3) -> Vector3:
	var den := d.dot(nrm)
	if absf(den) < 0.0001:
		return c
	return o + d * ((c - o).dot(nrm) / den)

func _giz_basis() -> Basis:
	if _giz_world or _selected.is_empty() or (_rot_axis and _giz_mode == 2):
		return Basis.IDENTITY
	var n0 = _selected[0]
	if is_instance_valid(n0) and n0 is Node3D and (n0 as Node3D).is_inside_tree():
		return (n0 as Node3D).global_transform.basis.orthonormalized()
	return Basis.IDENTITY

func _move_click() -> void:
	if _lt_open and _tool == TOOL.SELECT and _ld_pick():
		_ld_start()
		return
	if _tool == TOOL.SCALE:
		if _is_goal_selected() or _is_ball_selected() or _is_freeze_spawn_selected():
			_say(I18nScript.t("This arena element cannot be scaled"))
			return
		if not _selected.is_empty() and not _is_sprint_start_selected():
			if _df_on:
				_df_press()
				return
			var xh := _xf_pick()
			if xh != Vector3.ZERO:
				_xf_start(xh)
				return
	elif not _selected.is_empty():
		var g := _giz_pick()
		if g.has("bone"):
			_bone_drag_start()
			return
		if g.has("axis"):
			_drag_start(int(g["axis"]), g["point"])
			return
	var me_hit := _pick_match_entity()
	if me_hit != null:
		_clear_sel()
		_selected.append(me_hit)
		_mark_sel(me_hit, true)
		_giz_open = true
		_update_bake_suggestion()
		return
	if _opt2_ray_resolve() < 0:
		var bw := _pick_bounds_wireframe()
		if bw != null:
			_clear_sel()
			_selected.append(bw)
			_mark_sel(bw, true)
			_giz_open = true
			_opt_box_dirty()
			_update_bake_suggestion()
			return
	_toggle_select()

func _dist_point_to_seg_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _pick_bounds_wireframe() -> Node3D:
	if _hide_bounds_contour or not is_instance_valid(_cam):
		return null
	var ob := _get_bounds_node()
	if not is_instance_valid(ob) or not ob.visible or not ob.has_meta("wire_segments"):
		return null
	var segs: PackedVector3Array = ob.get_meta("wire_segments") as PackedVector3Array
	if segs.size() < 2:
		return null
	var xf: Transform3D = ob.global_transform
	var cam_pos: Vector3 = _cam.global_position
	var cam_fwd: Vector3 = -_cam.global_transform.basis.z
	var m := _mpos()
	var best := 12.0
	var hit := false
	for i in range(0, segs.size() - 1, 2):
		var wa: Vector3 = xf * segs[i]
		var wb: Vector3 = xf * segs[i + 1]
		var da: float = (wa - cam_pos).dot(cam_fwd)
		var db: float = (wb - cam_pos).dot(cam_fwd)
		if da <= 0.2 and db <= 0.2:
			continue
		if da <= 0.2:
			var t_a: float = (0.2 - da) / maxf(db - da, 0.0001)
			wa = wa.lerp(wb, clampf(t_a, 0.0, 1.0))
		elif db <= 0.2:
			var t_b: float = (0.2 - db) / maxf(da - db, 0.0001)
			wb = wb.lerp(wa, clampf(t_b, 0.0, 1.0))
		var sa: Vector2 = _cam.unproject_position(wa)
		var sb: Vector2 = _cam.unproject_position(wb)
		var dist := _dist_point_to_seg_2d(m, sa, sb)
		if dist < best:
			best = dist
			hit = true
	return ob if hit else null

func _pick_match_entity() -> Node3D:
	var r := _ray(true)
	if r.is_empty():
		return null
	var col = r.get("collider")
	if not is_instance_valid(col):
		return null
	var cur: Node = col
	while cur != null and cur != self and cur != get_tree().root:
		if cur.has_meta("match_entity"):
			return cur as Node3D
		cur = cur.get_parent()
	return null

func _giz_pick() -> Dictionary:
	var c := _sel_center()
	var s := _giz_scale(c)
	var o := _cam.project_ray_origin(_mpos())
	var d := _cam.project_ray_normal(_mpos())
	if _giz_open:
		var gb := _giz_basis()
		var best_t := INF
		var best := {}
		for i in range(3):
			if _is_bounds_selected() and _is_duel_shrink_active() and _giz_mode == 2:
				continue
			if (_is_goal_selected() or _is_sprint_start_selected() or _is_cylinder_bounds_selected() or _is_duel_spawn_selected()) and _giz_mode == 2 and i != 1:
				continue
			var ax: Vector3 = gb * AXES[i]
			if _giz_mode == 1:
				var sg := _ray_seg(o, d, c, c + ax * s)
				if sg.x < 0.15 * s and sg.y < best_t:
					best_t = sg.y
					best = {"axis": i, "point": c + ax * s * 0.5}
			else:
				var den := d.dot(ax)
				if absf(den) > 0.0001:
					var t := (c - o).dot(ax) / den
					if t > 0.0 and t < best_t:
						var p := o + d * t
						if absf(p.distance_to(c) - 0.9 * s) < 0.15 * s:
							best_t = t
							best = {"axis": i, "point": p}
		if not best.is_empty():
			return best
		if _giz_mode == 1:
			var cam_fwd: Vector3 = -_cam.global_transform.basis.z
			var best_pt := INF
			var best_pl := {}
			for p_i in range(3):
				var nrm: Vector3 = (gb * AXES[p_i]).normalized()
				if absf(cam_fwd.dot(nrm)) < GIZ_PLANE_VIS_DOT:
					continue
				var den := d.dot(nrm)
				if absf(den) < GIZ_PLANE_RAY_DOT:
					continue
				var t := (c - o).dot(nrm) / den
				if t <= 0.0 or t >= best_pt:
					continue
				var p := o + d * t
				var rel := p - c
				var u_ax: Vector3 = (gb * AXES[(p_i + 1) % 3]).normalized()
				var v_ax: Vector3 = (gb * AXES[(p_i + 2) % 3]).normalized()
				var u := rel.dot(u_ax) / s
				var v := rel.dot(v_ax) / s
				if u >= GIZ_PLANE_MIN and u <= GIZ_PLANE_MAX and v >= GIZ_PLANE_MIN and v <= GIZ_PLANE_MAX:
					best_pt = t
					best_pl = {"axis": 5 + p_i, "point": p}
			if not best_pl.is_empty():
				return best_pl
	if not _cut_mode:
		var sp: Vector3 = c + _cam.global_transform.basis.x * 1.3 * s
		if _ray_sphere(o, d, sp, 0.25 * s) >= 0.0:
			return {"bone": true}
	return {}

func _ray_seg(o: Vector3, d: Vector3, a: Vector3, b: Vector3) -> Vector2:
	var u := b - a
	var w0 := a - o
	var uu := u.dot(u)
	var ud := u.dot(d)
	var den := uu - ud * ud
	var sp := 0.0
	if den > 0.000001:
		sp = clampf((ud * d.dot(w0) - u.dot(w0)) / den, 0.0, 1.0)
	var pt := a + u * sp
	var t := maxf(0.0, d.dot(pt - o))
	return Vector2(pt.distance_to(o + d * t), t)

func _ray_sphere(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var m := o - c
	var b := m.dot(d)
	var disc := b * b - (m.dot(m) - r * r)
	if disc < 0.0:
		return -1.0
	var sq := sqrt(disc)
	var t := -b - sq
	if t < 0.0:
		t = -b + sq
	return t

func _update_gizmo() -> void:
	if _giz == null:
		_build_gizmo()
	var vis := (_tool == TOOL.SELECT or _tool == TOOL.MOVE or (_cut_mode and _tool != TOOL.SCALE) or (_tool == TOOL.SPRINT and _is_sprint_selected())) and not _selected.is_empty() and not _bs_on and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS)
	_giz.visible = vis
	_giz_side.visible = vis and not _cut_mode
	if _selected.is_empty():
		_giz_open = false
	if not vis:
		return
	_giz_open = true
	var c := _sel_center()
	var s := _giz_scale(c)
	var gb := _giz_basis()
	var cam_fwd: Vector3 = -_cam.global_transform.basis.z
	_giz.position = c
	_giz.basis = gb.scaled(Vector3.ONE * s)
	for i in range(3):
		var arr_vis: bool = _giz_open and _giz_mode == 1
		var rng_vis: bool = _giz_open and _giz_mode == 2
		if _is_bounds_selected() and _is_duel_shrink_active():
			rng_vis = false
		if (_is_goal_selected() or _is_sprint_start_selected() or _is_cylinder_bounds_selected() or _is_duel_spawn_selected()) and i != 1:
			rng_vis = false
		(_giz_parts["arrow%d" % i] as Node3D).visible = arr_vis
		(_giz_parts["ring%d" % i] as Node3D).visible = rng_vis
		var nrm: Vector3 = (gb * AXES[i]).normalized()
		var pl_vis: bool = arr_vis and (absf(cam_fwd.dot(nrm)) >= GIZ_PLANE_VIS_DOT or _drag_axis == 5 + i)
		(_giz_parts["plane%d" % i] as Node3D).visible = pl_vis
	_giz_side.position = c + _cam.global_transform.basis.x * 1.3 * s
	_giz_side.scale = Vector3.ONE * s

func _giz_hover_update() -> void:
	if _giz == null or not _giz.visible or _giz_mode != 1 or _cam == null:
		if _giz_hover_axis != -1 or _giz_last_hover_vis != -1 or _giz_last_drag_vis != _drag_axis:
			_giz_hover_axis = -1
			_giz_last_hover_vis = -1
			_giz_last_drag_vis = _drag_axis
			_giz_apply_visuals()
		return
	var next_hover: int = -1
	if _drag_axis >= 0:
		next_hover = _drag_axis
	elif _rmb:
		next_hover = -1
	else:
		var hovered_ui := false
		if _mp_ovr.x < 0.0 and get_viewport() != null and get_viewport().gui_get_hovered_control() != null:
			hovered_ui = true
		if hovered_ui:
			next_hover = -1
		else:
			var g := _giz_pick()
			next_hover = int(g["axis"]) if g.has("axis") else -1
	_giz_hover_axis = next_hover
	if next_hover != _giz_last_hover_vis or _drag_axis != _giz_last_drag_vis:
		_giz_last_hover_vis = next_hover
		_giz_last_drag_vis = _drag_axis
		_giz_apply_visuals()

func _giz_apply_visuals() -> void:
	if _giz == null or _giz_parts.is_empty():
		return
	for i in range(3):
		var base: Color = AXIS_COLS[i]
		var arr_hl: bool = (_drag_axis == i) or (_drag_axis < 0 and _giz_hover_axis == i)
		var arr_col: Color = base.lerp(Color.WHITE, 0.35) if arr_hl else base
		var arr_meshes: Array = _giz_parts.get("arrow_meshes%d" % i, [])
		for mi in arr_meshes:
			if is_instance_valid(mi):
				var am := (mi as MeshInstance3D).material_override as StandardMaterial3D
				if am != null:
					am.albedo_color = arr_col
		var pl_id := 5 + i
		var fill_mi = _giz_parts.get("plane_fill%d" % i)
		var frame_mi = _giz_parts.get("plane_frame%d" % i)
		var fill_col := Color(base.r, base.g, base.b, 0.26)
		var frame_col := Color(base.r, base.g, base.b, 0.85)
		if _drag_axis == pl_id:
			var active_fill := base.lerp(Color.WHITE, 0.35)
			fill_col = Color(active_fill.r, active_fill.g, active_fill.b, 0.72)
			frame_col = Color(1.0, 1.0, 1.0, 1.0)
		elif _drag_axis < 0 and _giz_hover_axis == pl_id:
			var hover_fill := base.lerp(Color.WHITE, 0.25)
			var hover_frame := base.lerp(Color.WHITE, 0.55)
			fill_col = Color(hover_fill.r, hover_fill.g, hover_fill.b, 0.55)
			frame_col = Color(hover_frame.r, hover_frame.g, hover_frame.b, 1.0)
		if is_instance_valid(fill_mi):
			var fm := (fill_mi as MeshInstance3D).material_override as StandardMaterial3D
			if fm != null:
				fm.albedo_color = fill_col
		if is_instance_valid(frame_mi):
			var frm := (frame_mi as MeshInstance3D).material_override as StandardMaterial3D
			if frm != null:
				frm.albedo_color = frame_col

func _build_gizmo() -> void:
	_giz = Node3D.new()
	_giz.visible = false
	add_child(_giz)
	var bo := SphereMesh.new()
	bo.radius = 0.21
	bo.height = 0.42
	var bm := SphereMesh.new()
	bm.radius = 0.16
	bm.height = 0.32
	_giz_side = Node3D.new()
	_giz_side.visible = false
	add_child(_giz_side)
	var side_out := _giz_mesh(bo, Color(0.0, 0.0, 0.0))
	(side_out.material_override as StandardMaterial3D).render_priority = 99
	_giz_side.add_child(side_out)
	_giz_side.add_child(_giz_mesh(bm, Color(0.2, 0.95, 1.0)))
	var plane_sz := GIZ_PLANE_MAX - GIZ_PLANE_MIN
	var plane_mid := (GIZ_PLANE_MIN + GIZ_PLANE_MAX) * 0.5
	var plane_half := plane_sz * 0.5
	for i in range(3):
		var arrow := Node3D.new()
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.02
		shaft.bottom_radius = 0.02
		shaft.height = 0.8
		var sm := _giz_mesh(shaft, AXIS_COLS[i])
		sm.position = Vector3(0.0, 0.4, 0.0)
		arrow.add_child(sm)
		var tip := CylinderMesh.new()
		tip.top_radius = 0.0
		tip.bottom_radius = 0.07
		tip.height = 0.2
		var tm := _giz_mesh(tip, AXIS_COLS[i])
		tm.position = Vector3(0.0, 0.9, 0.0)
		arrow.add_child(tm)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.87
		ring.outer_radius = 0.93
		var rm := _giz_mesh(ring, AXIS_COLS[i])
		if i == 0:
			arrow.rotation_degrees = Vector3(0.0, 0.0, -90.0)
			rm.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		elif i == 2:
			arrow.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			rm.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_giz.add_child(arrow)
		_giz.add_child(rm)
		_giz_parts["arrow%d" % i] = arrow
		_giz_parts["arrow_meshes%d" % i] = [sm, tm]
		_giz_parts["ring%d" % i] = rm
		var plane_node := Node3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(plane_sz, plane_sz)
		var fill_mi := _giz_plane_fill_mesh(qm, AXIS_COLS[i])
		var frame_mi := _giz_plane_frame_mesh(_giz_plane_border_mesh(plane_half), AXIS_COLS[i])
		plane_node.add_child(fill_mi)
		plane_node.add_child(frame_mi)
		if i == 0:
			plane_node.position = Vector3(0.0, plane_mid, plane_mid)
			plane_node.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		elif i == 1:
			plane_node.position = Vector3(plane_mid, 0.0, plane_mid)
			plane_node.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		else:
			plane_node.position = Vector3(plane_mid, plane_mid, 0.0)
		_giz.add_child(plane_node)
		_giz_parts["plane%d" % i] = plane_node
		_giz_parts["plane_fill%d" % i] = fill_mi
		_giz_parts["plane_frame%d" % i] = frame_mi

func _giz_mesh(mesh: Mesh, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.ignore_occlusion_culling = true
	mi.extra_cull_margin = 64.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.no_depth_test = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 100
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _giz_plane_fill_mesh(mesh: Mesh, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.ignore_occlusion_culling = true
	mi.extra_cull_margin = 64.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r, col.g, col.b, 0.26)
	m.no_depth_test = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 98
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _giz_plane_frame_mesh(mesh: Mesh, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.ignore_occlusion_culling = true
	mi.extra_cull_margin = 64.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col.r, col.g, col.b, 0.85)
	m.no_depth_test = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 99
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _giz_plane_border_mesh(half: float) -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(-half, -half, 0.0), Vector3(half, -half, 0.0),
		Vector3(half, -half, 0.0), Vector3(half, half, 0.0),
		Vector3(half, half, 0.0), Vector3(-half, half, 0.0),
		Vector3(-half, half, 0.0), Vector3(-half, -half, 0.0),
	])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	return am

func _fly_stop() -> void:
	var dss = get_node_or_null("/root/DroneStateSync")
	if dss and dss.has_method("set_local_drone"):
		dss.set_local_drone(null)
	if is_instance_valid(_drone):
		var t: Transform3D = _drone.global_transform
		_cam.global_position = t.origin
		_yaw = t.basis.get_euler().y
		_pitch = 0.0
		_cam.rotation = Vector3(_pitch, _yaw, 0.0)
		_drone.queue_free()
	_drone = null
	_flying = false
	_fly_unbake()
	get_tree().call_group("light_sphere", "show")
	_cam.make_current()
	var ts = get_node_or_null("/root/TeamScoreManager")
	if ts and ts.has_method("reset_match"):
		ts.reset_match()
	var gr_stop = get_node_or_null("/root/GameRules")
	if gr_stop and has_meta("_saved_play_mode"):
		gr_stop.play_mode = int(get_meta("_saved_play_mode"))
		remove_meta("_saved_play_mode")
	_ui_layer.visible = true
	_set_ui(UI.NONE)
	if _tool == TOOL.SPRINT:
		_sprint_update_path_line()
	_sync_sprint_markers_visibility()

func _fly_start() -> void:
	if _flying:
		return
	_ruler_cleanup()
	_clear_sel()
	_set_ui(UI.NONE)
	if has_method("_close_duel_zone_dialog"):
		call("_close_duel_zone_dialog")
	var cur_a = _get_arena()
	var is_open_world: bool = is_instance_valid(cur_a) and "world_mode" in cur_a and str(cur_a.world_mode) == IO.WORLD_MODE_OPEN
	if is_open_world:
		IO.set_active_arena_bounds_dict(cur_a.get_bounds_dict())
	elif is_instance_valid(cur_a) and "arena_size" in cur_a:
		IO.set_active_arena_size(cur_a.arena_size)
	var p := _cam.global_position
	if is_open_world:
		if p.y < 0.44:
			_say(I18nScript.t("Cannot fly: point is under the map"))
			return
	elif not IO.can_place(p, Vector3(0.44, 0.44, 0.44)):
		_say(I18nScript.t("Cannot fly: point is in the goal/ball zone or outside the arena"))
		return
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = 1
	if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
		_say(I18nScript.t("Cannot fly: an object is too close, the drone would get stuck"))
		return

	if is_instance_valid(_sprint_marker_a): _sprint_marker_a.visible = false
	if is_instance_valid(_sprint_marker_b): _sprint_marker_b.visible = false
	if is_instance_valid(_sprint_path_line): _sprint_path_line.visible = false

	await _prog_show(I18nScript.t("Preparing flight"), I18nScript.t("Optimizing and baking geometry..."), 15.0)
	var bake_ok: bool = await _fly_bake_async()
	if not bake_ok or not is_inside_tree():
		_prog_hide()
		return

	await _prog_update_and_present(85.0, I18nScript.t("Initializing drone physics and systems..."))

	var gr_fly = get_node_or_null("/root/GameRules")
	if gr_fly:
		set_meta("_saved_play_mode", int(gr_fly.play_mode))
		var fly_mt: String = IO.get_map_type(_data)
		if fly_mt == IO.MAP_TYPE_DUEL:
			gr_fly.play_mode = gr_fly.PlayMode.DUEL
		elif fly_mt == IO.MAP_TYPE_FREEZE or fly_mt == IO.MAP_TYPE_FREE_FLIGHT:
			gr_fly.play_mode = gr_fly.PlayMode.FREE_FLIGHT
		else:
			gr_fly.play_mode = gr_fly.PlayMode.FOOTBALL
	var host: Node = get_node_or_null("TestArena")
	if host == null:
		host = self
	var t := Transform3D(Basis(Vector3.UP, _yaw), p)
	var drone_ps: PackedScene = (await LoadingOverlayScript.load_resource_threaded("res://scenes/player_drone.tscn", I18nScript.t("Loading drone model"), 85.0, 94.0)) as PackedScene
	if drone_ps == null or not is_inside_tree():
		_prog_hide()
		return
	_drone = drone_ps.instantiate()
	_drone.name = "PlayerDrone"
	_drone.set("force_infinite_hp", true)
	_drone.set("simple_flight_hud", true)
	_drone.set("simple_flight_exit_hint", I18nScript.t("[%s] / Esc — return to editor") % _kn("fly"))
	_drone.set_meta("demo_record_context", "editor_test")
	host.add_child(_drone)
	_drone.set("spawn_transform", t)
	if _drone.has_method("_apply_spawn_pose"):
		_drone._apply_spawn_pose(t)
	else:
		_drone.global_transform = t
	_drone.set("velocity", Vector3.ZERO)
	var ts = get_node_or_null("/root/TeamScoreManager")
	if ts:
		ts.is_match_active = false
	(_drone.get_node("Camera3D") as Camera3D).make_current()
	if _giz_side:
		_giz_side.visible = false
	_flying = true
	_ui_layer.visible = false
	if _ghost:
		_ghost.visible = false
	if _giz:
		_giz.visible = false
	if _xf:
		_xf.visible = false
	if _df_root:
		_df_root.visible = false
	if _pl_root:
		_pl_root.visible = false
	if _ld_root:
		_ld_root.visible = false

	_prog_update(100.0, I18nScript.t("Done!"))
	_prog_hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_say(I18nScript.t("Flight: [%s] or Esc — return to editor") % _kn("fly"), 6.0)

func _rot_end() -> void:
	_rot_hold = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_viewport():
		get_viewport().warp_mouse(_rot_mpos)
	if _rot_sel:
		if _rot_dirty:
			_rot_dirty = false
			_rot_sel_apply()
		_rot_sel = false
		_rot_orig.clear()
		return
	if _rot_moved:
		if _rot_axis:
			_sel_rot = Vector3(snappedf(_sel_rot.x, 90.0), snappedf(_sel_rot.y, 90.0), snappedf(_sel_rot.z, 90.0))
		elif _snap:
			_sel_rot = Vector3(snappedf(_sel_rot.x, 5.0), snappedf(_sel_rot.y, 5.0), snappedf(_sel_rot.z, 5.0))
	else:
		_sel_rot.y = fmod(_sel_rot.y + (90.0 if _rot_axis else 15.0), 360.0)
	if _sel_type == "duel_spawn_1" or _sel_type == "duel_spawn_2" or _sel_type == "freeze_spawn_blue" or _sel_type == "freeze_spawn_orange":
		_sel_rot.x = 0.0
		_sel_rot.z = 0.0
	_sync_sliders()
	_ghost_pose()

func _rot_move(rel: Vector2) -> void:
	_rot_moved = true
	if _rot_sel:
		_rot_acc += rel * 0.4
		_rot_dirty = true
		return
	_sel_rot.y = fposmod(_sel_rot.y + rel.x * 0.4, 360.0)
	if _sel_type == "duel_spawn_1" or _sel_type == "duel_spawn_2" or _sel_type == "freeze_spawn_blue" or _sel_type == "freeze_spawn_orange":
		_sel_rot.x = 0.0
		_sel_rot.z = 0.0
	else:
		_sel_rot.x = fposmod(_sel_rot.x + rel.y * 0.4, 360.0)
	_sync_sliders()
	_ghost_pose()

func _rot_begin() -> void:
	_rot_hold = true
	_rot_moved = false
	_rot_hold_pos = _target_pos()
	_rot_mpos = get_viewport().get_mouse_position()
	_rot_sel = (_tool == TOOL.SELECT or _tool == TOOL.MOVE or _cut_mode) and not _selected.is_empty()
	if _rot_sel:
		_rot_acc = Vector2.ZERO
		_rot_pushed = false
		_rot_center = _sel_center()
		_rot_orig.clear()
		var _ri: Array = []
		for n in _selected:
			var n3 := n as Node3D
			_rot_orig.append({"n": n3, "pos": n3.position, "basis": n3.basis})
			var idx: int = _node_idx.get(n3, -1)
			if idx >= 0:
				_ri.append(idx)
		if not _ri.is_empty():
			_opt2_undo_defer(_ri)
		elif _is_bounds_selected():
			_opt2_undo_defer([-1])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
