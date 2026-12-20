extends "res://scripts/maps/editor/editor_ui_build.gd"

const SmartPathLine = preload("res://scripts/maps/smart_path_line.gd")
const PreviewTrashHelper = preload("res://scripts/ui/preview_trash_helper.gd")

var _save_task := -1
var _sel_zone_on := true
var _sel_zone: MeshInstance3D = null
var _preview_vp: SubViewport = null
var _preview_cam: Camera3D = null
var _last_preview_img: Image = null
var _preview_capture_busy: bool = false
var _pending_preview_save: bool = false
var _save_pending_data: Dictionary = {}
var _prev_ui_mode_preview: int = -1



func _ready() -> void:
	IO.set_runtime_game_mode(false)
	set_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)
	get_viewport().use_occlusion_culling = false
	get_tree().set_auto_accept_quit(false)
	_load_prefs(false)
	var is_edit_open: bool = (IO.pending_mode == "edit" and not IO.pending_path.is_empty())
	var open_title: String = I18nScript.t("LOADING MAP INTO EDITOR") if is_edit_open else I18nScript.t("PREPARING EDITOR")
	var open_status: String = I18nScript.t("Reading map file...") if is_edit_open else I18nScript.t("Creating new map...")
	await LoadingOverlayScript.show_and_present(open_title, open_status, 5.0)
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	await _load_pending()
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	await _load_templates_from_disk_async()
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	var is_headless_ed: bool = DisplayServer.get_name() == "headless"
	await LoadingOverlayScript.update_and_present(45.0, I18nScript.t("Preparing arena..."))
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	if IO.get_world_mode(_data) == IO.WORLD_MODE_OPEN:
		_data["bounds"] = IO.get_bounds(_data)
		var raw_objs = _data.get("objects", [])
		if raw_objs is Array:
			var clean_objs: Array = []
			var migrated_dz: bool = false
			for item in (raw_objs as Array):
				if item is Dictionary and str((item as Dictionary).get("type", (item as Dictionary).get("t", ""))) == "duel_zone_box":
					migrated_dz = true
					continue
				clean_objs.append(item)
			if migrated_dz:
				_data["objects"] = clean_objs
				_mark_dirty()
	var arena = ARENA.instantiate()
	arena.editor_mode = true
	arena.custom_mode = true
	var mt: String = IO.get_map_type(_data)
	var is_duel_map: bool = (mt == IO.MAP_TYPE_DUEL)
	var is_freeze_map: bool = (mt == IO.MAP_TYPE_FREEZE)
	IO.active_map_type = mt
	if mt != IO.MAP_TYPE_FOOTBALL:
		IO.active_keep_out = []
	arena.duel_mode = is_duel_map
	arena.freeze_mode = is_freeze_map or (mt == IO.MAP_TYPE_FREE_FLIGHT)
	arena.apply_custom_world_config(_data)
	set("_arena", arena)
	add_child(arena)
	if not is_headless_ed:
		await get_tree().process_frame
		if not is_inside_tree():
			LoadingOverlayScript.hide_loading()
			return
	_update_bounds_visual_visibility()
	if _data.has("arena_themes") and _data["arena_themes"] is Dictionary:
		ArenaThemes.apply_map_themes(arena, _data["arena_themes"])
	_std_light_apply()
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.near = 0.005
	_cam.far = 6000.0
	get_window().files_dropped.connect(_imp_files_dropped)
	_cam.position = Vector3(0.0, 3.0, -20.0)
	_cam.rotation = Vector3(0.0, _yaw, 0.0)
	_load_cam_state()
	add_child(_cam)
	if not is_headless_ed:
		LoadingOverlayScript.update_progress(46.5, I18nScript.t("Building editor interface..."))
		await get_tree().process_frame
		if not is_inside_tree():
			LoadingOverlayScript.hide_loading()
			return
	await _build_ui()
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	if not is_headless_ed:
		LoadingOverlayScript.update_progress(57.5, I18nScript.t("Preparing tools and preview..."))
		await get_tree().process_frame
		if not is_inside_tree():
			LoadingOverlayScript.hide_loading()
			return
	_rebuild_ghost()
	_set_tool(TOOL.SELECT)
	_set_ui(UI.NONE)
	_setup_editor_preview_capture()
	if not is_headless_ed:
		await get_tree().process_frame
		if not is_inside_tree():
			LoadingOverlayScript.hide_loading()
			return
	await _load_spawn_all()
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	call_deferred("_update_door_lines")
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.info(&"MAP", "editor_ready", {"path": _path, "objects": (_data.get("objects", []) as Array).size(), "foreign_locked": _foreign_locked})

func _apply_arena_preset(target_sz: Vector3, name_str: String) -> void:
	var a := _get_arena()
	if not is_instance_valid(a):
		return
	a.set_arena_size(target_sz)
	_data["arena_size"] = [target_sz.x, target_sz.y, target_sz.z]
	_mark_dirty()
	_say(I18nScript.t("Arena size set: %s") % name_str)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_handle_close_request()

func _handle_close_request() -> void:
	_save_cam_state()
	_save_sync_compile()
	_save_in = 0.0
	IO.opt2_dirty = false
	if get_tree():
		get_tree().set_auto_accept_quit(true)
		get_tree().quit()

func _setup_editor_preview_capture() -> void:
	if DisplayServer.get_name() == "headless":
		_last_preview_img = Image.create(480, 270, false, Image.FORMAT_RGB8)
		_last_preview_img.fill(Color(0.12, 0.14, 0.18))
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(480, 270)
	vp.msaa_3d = Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.own_world_3d = false
	vp.world_3d = get_viewport().world_3d
	vp.physics_object_picking = false
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	_preview_vp = vp
	var cam := Camera3D.new()
	cam.far = 400.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vp.add_child(cam)
	_preview_cam = cam

func _store_editor_preview_to_cache(written_d: Dictionary = {}) -> void:
	if _path.is_empty() or _last_preview_img == null or _last_preview_img.is_empty():
		return
	var csha := str(written_d.get("content_sha", _data.get("content_sha", "")))
	if csha.is_empty() and FileAccess.file_exists(_path):
		var meta := ObiContainer.read_file_meta(_path)
		csha = str(meta.get("content_sha", ""))
	if csha.is_empty():
		csha = IO.compute_fallback_content_sha(_path, _data)
	if csha.is_empty():
		return
	_data["content_sha"] = csha
	_data["_content_sha"] = csha
	var dkey := PreviewTrashHelper.cache_key_for_map({"path": _path, "content_sha": csha})
	if not dkey.is_empty():
		PreviewTrashHelper.save_cached_thumb(dkey, _last_preview_img, 0)

func _capture_and_cache_editor_preview(store_immediately: bool = true) -> void:
	if _preview_capture_busy or not is_inside_tree():
		return
	if DisplayServer.get_name() == "headless" or _preview_vp == null or not is_instance_valid(_preview_vp) or _preview_cam == null or not is_instance_valid(_preview_cam):
		if _last_preview_img == null:
			_last_preview_img = Image.create(480, 270, false, Image.FORMAT_RGB8)
			_last_preview_img.fill(Color(0.12, 0.14, 0.18))
		if store_immediately:
			_store_editor_preview_to_cache()
		return
	_preview_capture_busy = true
	var a := _get_arena()
	var a_y: float = a.arena_size.y if is_instance_valid(a) else 25.0
	var y_scale: float = maxf(1.0, a_y / 25.0)
	var v = PreviewTrashHelper.SHOT_VIEWS[0]
	var cpos := Vector3(v[0].x, v[0].y * y_scale, v[0].z)
	var ctarget := Vector3(v[1].x, v[1].y * y_scale * 0.4, v[1].z)
	_preview_cam.look_at_from_position(cpos, ctarget, v[2])
	var prev_vis: Array = []
	for h_node in [_ghost, _giz, _giz_side, _sel_zone, _drone_ref]:
		if is_instance_valid(h_node) and h_node is Node3D:
			var n3 := h_node as Node3D
			prev_vis.append([n3, n3.visible])
			n3.visible = false
	_preview_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var tree := get_tree()
	if tree != null:
		await tree.process_frame
		if is_inside_tree():
			await RenderingServer.frame_post_draw
	for pv in prev_vis:
		var n3 := pv[0] as Node3D
		if is_instance_valid(n3):
			n3.visible = bool(pv[1])
	if is_instance_valid(_preview_vp) and _preview_vp.get_texture() != null:
		var cap := _preview_vp.get_texture().get_image()
		if cap != null and not cap.is_empty():
			_last_preview_img = cap
	_preview_capture_busy = false
	if store_immediately and is_inside_tree():
		_store_editor_preview_to_cache()

func _save_sync_compile() -> void:
	_save_in = 0.0
	if _foreign_locked:
		return
	if _path.is_empty() or not (_data.get("objects") is Array):
		return
	if _save_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_save_task)
		_save_task = -1
	_pending_preview_save = false
	var d: Dictionary = _data.duplicate(false)
	if _data.get("groups") is Dictionary:
		d["groups"] = (_data["groups"] as Dictionary).duplicate(true)
	if _data.get("parts") is Dictionary:
		d["parts"] = (_data["parts"] as Dictionary).duplicate(false)
	if _data.get("decals") is Array:
		d["decals"] = (_data["decals"] as Array).duplicate(true)
	if _data.get("textures") is Dictionary:
		d["textures"] = (_data["textures"] as Dictionary).duplicate(false)
		TextureLib.prune_unused(d)
	var keep: Array = []
	for o in _data["objects"]:
		var od: Dictionary = o
		if not bool(od.get("cutter", false)):
			keep.append(_fast_dup_obj(od))
	d["objects"] = keep
	IO.write_map(_path, d, true, true)
	IO.opt2_dirty = false
	PreviewTrashHelper.touch_recent_map(_path)
	_store_editor_preview_to_cache(d)
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.debug(&"MAP", "editor_save_sync", {"path": _path, "objects": keep.size()})

func _exit_tree() -> void:
	LoadingOverlayScript.hide_loading()
	TextureSpherePreview.cleanup()
	PixelPainter.clear_session_history()
	Engine.time_scale = 1.0
	if _sprint_flying:
		_sprint_stop()
	_ruler_cleanup()
	_save_cam_state()
	get_tree().set_auto_accept_quit(true)
	_save_sync_compile()
	if _save_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_save_task)
		_save_task = -1

func _save_cam_state() -> void:
	if _path.is_empty() or not is_instance_valid(_cam):
		return
	var states: Dictionary = {}
	var raw = IO.pref_get("editor", "cam_states", {})
	if raw is Dictionary:
		states = raw.duplicate()
	states[_path] = {
		"pos": _cam.position,
		"yaw": _yaw,
		"pitch": _pitch
	}
	IO.pref_set("editor", "cam_states", states, true)

func _load_cam_state() -> void:
	if _path.is_empty() or not is_instance_valid(_cam):
		return
	var raw = IO.pref_get("editor", "cam_states", {})
	if not (raw is Dictionary) or not raw.has(_path):
		return
	var st = raw[_path]
	if not (st is Dictionary):
		return
	var pos = st.get("pos", null)
	if pos is Vector3:
		_cam.position = pos
	_yaw = float(st.get("yaw", _yaw))
	_pitch = clampf(float(st.get("pitch", _pitch)), -1.55, 1.55)
	_cam.rotation = Vector3(_pitch, _yaw, 0.0)

func _load_spawn_all() -> void:
	var objs: Array = _data["objects"]
	var total := objs.size()
	if total <= IO.OPT_FREEZE_MIN and _objs_work_weight(objs) < 200:
		for o0 in objs:
			_spawn_node(o0)
		_rebuild_editor_decals()
		_capture_and_cache_editor_preview()
		LoadingOverlayScript.update_progress(100.0, I18nScript.t("Done!"))
		LoadingOverlayScript.hide_loading()
		set_process(true)
		set_process_input(true)
		set_process_unhandled_input(true)
		return
	set_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)
	await LoadingOverlayScript.update_and_present(58.0, I18nScript.t("Preparing objects (0 / %d)...") % total)
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	var fz_ok: bool = await _opt_freeze_all_async(objs)
	if not fz_ok or not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	var t0 := Time.get_ticks_msec()
	for i in range(total):
		var is_hvy: bool = total <= 20 or _objs_work_weight([objs[i]]) >= 100
		if is_hvy:
			LoadingOverlayScript.update_progress(72.0 + float(i) * 26.0 / float(maxi(total, 1)), I18nScript.t("Building objects (%d / %d)...") % [i + 1, total])
			await get_tree().process_frame
			if not is_inside_tree():
				LoadingOverlayScript.hide_loading()
				return
			t0 = Time.get_ticks_msec()
		if _frozen.has(i):
			_nodes.append(null)
		else:
			_spawn_node(objs[i])
		if is_hvy or Time.get_ticks_msec() - t0 >= 6 or i == total - 1:
			LoadingOverlayScript.update_progress(72.0 + float(i + 1) * 26.0 / float(maxi(total, 1)), I18nScript.t("Building objects (%d / %d)...") % [i + 1, total])
			await get_tree().process_frame
			if not is_inside_tree():
				LoadingOverlayScript.hide_loading()
				return
			t0 = Time.get_ticks_msec()
	LoadingOverlayScript.update_progress(100.0, I18nScript.t("Done!"))
	LoadingOverlayScript.hide_loading()
	set_process(true)
	set_process_input(true)
	set_process_unhandled_input(true)
	_rebuild_editor_decals()
	_capture_and_cache_editor_preview()

func _load_pending() -> void:
	AuthorCrypto.get_or_create_key()
	if IO.pending_mode == "edit":
		_path = IO.pending_path
		var read_path: String = _path
		var loaded_res: Variant = await LoadingOverlayScript.run_threaded(
			func() -> Dictionary: return IO.read_map(read_path),
			I18nScript.t("Reading and unpacking map"),
			10.0,
			40.0
		)
		if not is_inside_tree():
			LoadingOverlayScript.hide_loading()
			return
		_data = loaded_res if loaded_res is Dictionary else {}
	if _data.is_empty():
		var creator := I18nScript.t("Pilot")
		var ss = get_node_or_null("/root/SettingsService")
		if ss:
			creator = str(ss.player_name)
		var nm := IO.pending_name
		if nm == "":
			nm = I18nScript.t("New map")
		var wm: String = IO.WORLD_MODE_OPEN
		_data = IO.new_map(nm, creator, IO.pending_map_type, wm)
		_path = IO.unique_path(nm)
		IO.write_map(_path, _data, true, true)
		var r_new := IO.read_map(_path)
		if not r_new.is_empty():
			_data["_sig_status"] = r_new.get("_sig_status", AuthorCrypto.SIG_UNSIGNED)
			_data["_author_id"] = r_new.get("_author_id", "")
			_data["_content_sha"] = r_new.get("_content_sha", "")
		IO.pending_mode = "edit"
	_foreign_locked = IO.is_foreign_protected(_data, AuthorCrypto.get_my_author_id())
	if not _path.is_empty():
		PreviewTrashHelper.touch_recent_map(_path)
	_data["description"] = str(_data.get("description", ""))
	if not (_data.get("groups") is Dictionary):
		_data["groups"] = {}
	_hb_load()
	var keep: Array = []
	for o in _data["objects"]:
		if o is Dictionary and str(o.get("type", "")) != "spawn":
			if o.get("v") is Array:
				o["v"] = PackedFloat32Array(o["v"])
			keep.append(o)
	_data["objects"] = keep
	if _data.get("parts") is Dictionary:
		PartLib.set_parts(_data["parts"])
	IO.opt2_textures_setup(_data)
	if not (_data.get("sprints") is Array):
		var sp_arr: Array = []
		if _data.get("sprint") is Dictionary:
			var old_sp: Dictionary = _data["sprint"]
			sp_arr.append({
				"name": I18nScript.t("Main"),
				"pos_a": old_sp.get("pos_a", [0.0, 2.0, -15.0]),
				"pos_b": old_sp.get("pos_b", [0.0, 5.0, 15.0]),
				"scale_b": old_sp.get("scale_b", [1.0, 1.0, 1.0]),
				"rot_b": old_sp.get("rot_b", [0.0, 0.0, 0.0]),
				"best_time": float(old_sp.get("best_time", -1.0)),
				"attempts": old_sp.get("attempts", [])
			})
		else:
			sp_arr.append({
				"name": I18nScript.t("Main"),
				"pos_a": [0.0, 2.0, -15.0],
				"pos_b": [0.0, 5.0, 15.0],
				"scale_b": [1.0, 1.0, 1.0],
				"rot_b": [0.0, 0.0, 0.0],
				"best_time": -1.0,
				"attempts": []
			})
		_data["sprints"] = sp_arr
	_sprint_cur_idx = 0
	_sprint_load_current_run()

func _opt_freeze_all(objs: Array) -> void:
	if _frozen_res.has("rids"):
		IO.opt2_rid_free_all(_frozen_res)
		for r in _frozen_res["rids"]:
			PhysicsServer3D.free_rid(r)
		(_frozen_res["rids"] as Array).clear()
		for mn in _frozen_res["nodes"]:
			if is_instance_valid(mn):
				(mn as Node).queue_free()
	_frozen_res = {}
	_frozen = {}
	_frozen_by_shape = {}
	if objs.size() <= IO.OPT_FREEZE_MIN:
		return
	Opt2Prof.b("freeze.build")
	var fz: Dictionary = IO.opt_freeze_build(self, objs, {})
	Opt2Prof.e("freeze.build")
	_frozen_res = fz
	_frozen = fz["map"]
	var bs: Dictionary = fz["by_shape"]
	for rid in bs:
		var lst: Array = bs[rid]
		for si in range(lst.size()):
			_frozen_by_shape[Vector2i(int((rid as RID).get_id()), si)] = lst[si]

func _opt_freeze_all_async(objs: Array) -> bool:
	if _frozen_res.has("rids"):
		IO.opt2_rid_free_all(_frozen_res)
		for r in _frozen_res["rids"]:
			PhysicsServer3D.free_rid(r)
		(_frozen_res["rids"] as Array).clear()
		for mn in _frozen_res["nodes"]:
			if is_instance_valid(mn):
				(mn as Node).queue_free()
	_frozen_res = {}
	_frozen = {}
	_frozen_by_shape = {}
	if objs.size() <= IO.OPT_FREEZE_MIN:
		return true
	Opt2Prof.b("freeze.build")
	var fz: Dictionary = await IO.opt_freeze_build_async(self, objs, get_tree(), {}, func(r: float) -> void:
		LoadingOverlayScript.update_progress(58.0 + r * 14.0, I18nScript.t("Optimizing map objects..."))
	)
	Opt2Prof.e("freeze.build")
	if fz.is_empty() or not is_inside_tree():
		return false
	_frozen_res = fz
	_frozen = fz["map"]
	var bs: Dictionary = fz["by_shape"]
	for rid in bs:
		var lst: Array = bs[rid]
		for si in range(lst.size()):
			_frozen_by_shape[Vector2i(int((rid as RID).get_id()), si)] = lst[si]
	return true

func _opt_build_node(o: Dictionary) -> Node3D:
	var n: Node3D = IO.build_object(o, true, false, (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS, true)
	add_child(n)
	return n

func _spawn_node(o: Dictionary) -> Node3D:
	var n: Node3D = _opt_build_node(o)
	var idx: int = _nodes.size()
	_node_idx[n] = idx
	_nodes.append(n)
	if bool(o.get("hid", false)):
		_apply_hid(idx)
	if str(o.get("type", "")).begins_with("pattern_frame_"):
		_apply_pattern_frame_visibility(idx)
	return n

func _get_next_signal_id() -> int:
	var mx := 0
	for item in (_data.get("objects", []) as Array):
		if item is Dictionary and item.has("sig_id"):
			mx = maxi(mx, int(item.get("sig_id", 0)))
	return mx + 1

func _get_next_pattern_id() -> int:
	var mx := 0
	for item in (_data.get("objects", []) as Array):
		if item is Dictionary and (item.has("pattern_id") or str(item.get("type", "")).begins_with("pattern_")):
			mx = maxi(mx, int(item.get("pattern_id", item.get("sig_id", 0))))
	return mx + 1

func _get_next_pattern_step(p_id: int) -> int:
	var mx := 0
	for item in (_data.get("objects", []) as Array):
		if item is Dictionary and int(item.get("pattern_id", item.get("sig_id", 0))) == p_id:
			mx = maxi(mx, int(item.get("step_index", 0)))
	return mx + 1

func _get_active_or_latest_pattern_id() -> int:
	var p_id := _get_next_pattern_id() - 1
	return maxi(p_id, 1)

func _get_next_gate_id() -> int:
	var mx := 0
	for item in (_data.get("objects", []) as Array):
		if item is Dictionary and str(item.get("type", "")).begins_with("gate_"):
			mx = maxi(mx, int(item.get("gate_id", 0)))
	return mx + 1

func _get_next_oneway_id() -> int:
	var mx := 0
	for item in (_data.get("objects", []) as Array):
		if item is Dictionary and str(item.get("type", "")).begins_with("oneway_"):
			mx = maxi(mx, int(item.get("door_id", item.get("sig_id", 0))))
	return mx + 1

func _current_obj(pos: Vector3) -> Dictionary:
	var sc := IO.clamp_obj_scale(_sel_type, _sel_scale)
	var is_g := _sel_glass and IO.is_glass_supported_type(_sel_type)
	var o_a: float = clampf(_sel_color.a, GLASS_A_MIN, GLASS_A_MAX) if is_g else _sel_color.a
	var rot_arr := [0.0, _spawn_dir_norm_deg(_sel_rot.y), 0.0] if _is_spawn_dir_type(_sel_type) else [_sel_rot.x, _sel_rot.y, _sel_rot.z]
	var o := {"type": _sel_type, "pos": [pos.x, pos.y, pos.z], "rot": rot_arr, "scale": [sc.x, sc.y, sc.z], "color": [_sel_color.r, _sel_color.g, _sel_color.b, o_a]}
	if is_g:
		o["glass"] = true
	o["tex"] = _sel_tex
	if not is_g and not _sel_tex_id.is_empty() and _sel_type != "light" and _sel_type != "drone" and not _sel_type.begins_with("duel_") and not _sel_type.begins_with("gate_") and not _sel_type.begins_with("sig_") and not _sel_type.begins_with("pattern_") and not _sel_type.begins_with("oneway_"):
		o["tex_id"] = _sel_tex_id
		o["tex_scale"] = _sel_tex_scale
		if absf(_sel_tex_rot) > 0.01:
			o["tex_rot"] = _sel_tex_rot
		o["tex_tint"] = _sel_tex_tint
		o["tex_random"] = _sel_tex_random
		TextureLib.ensure_embedded(_data, _sel_tex_id)
	if _sel_emit > 0.0 and _sel_type != "light":
		o["glow"] = _sel_emit
	if _sel_type == "light":
		o["energy"] = _sel_energy
		o["range"] = _sel_range
		o["lmode"] = _sel_lmode
		o["focus"] = _sel_focus
	if _sel_type == "text":
		o["text"] = _sel_text
		o["font"] = _sel_font
		o["fsize"] = _sel_fsize
		o["depth"] = _sel_tdepth
	if _sel_type.begins_with("sig_"):
		o["sig_id"] = _get_next_signal_id()
		o["sig_delay"] = 3.0
	elif _sel_type.begins_with("pattern_"):
		var p_id := _get_next_pattern_id()
		o["sig_id"] = p_id
		o["pattern_id"] = p_id
		o["sig_delay"] = 12.0
		o["pattern_timeout"] = 12.0
		o["open_duration"] = 7.0
		o["pattern_open_duration"] = 7.0
		o["plasma_alpha"] = 0.4
		o["alpha"] = 0.4
		o["show_line"] = true
		o["show_frames"] = true
		if _sel_type.begins_with("pattern_frame_"):
			o["step_index"] = 1
	elif _sel_type.begins_with("gate_"):
		var g_id := _get_next_gate_id()
		o["gate_id"] = g_id
		o["sig_id"] = g_id
	elif _sel_type.begins_with("oneway_"):
		var g_id := _get_next_oneway_id()
		o["door_id"] = g_id
		o["sig_id"] = g_id
	return o

func _save_as_own_copy() -> void:
	var creator := I18nScript.t("Pilot")
	var ss = get_node_or_null("/root/SettingsService")
	if ss:
		creator = str(ss.player_name)
	_data["creator"] = creator
	_data["created"] = int(Time.get_unix_time_from_system())
	_data["protected"] = false
	for k in ["_sig_status", "_author_id", "_content_sha", "_protected"]:
		_data.erase(k)
	_path = IO.unique_path(str(_data.get("name", I18nScript.t("Copy", &"ed_copy_name"))))
	IO.pending_path = _path
	_foreign_locked = false
	_save_sync_compile()
	var reloaded := IO.read_map(_path)
	if not reloaded.is_empty():
		_data["_sig_status"] = reloaded.get("_sig_status", AuthorCrypto.SIG_UNSIGNED)
		_data["_author_id"] = reloaded.get("_author_id", "")
		_data["_content_sha"] = reloaded.get("_content_sha", "")
	_refresh_protect_ui()
	_say(I18nScript.t("Saved your own copy of the map (without the original signature)"))
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.info(&"MAP", "editor_save_own_copy", {"path": _path})

func _mark_dirty() -> void:
	if _foreign_locked:
		return
	var objs_arr: Array = _data.get("objects", [])
	var n_obj: int = maxi(objs_arr.size(), _objs_work_weight(objs_arr))
	_save_in = 2.5 if n_obj <= 200 else (4.0 if n_obj <= 5000 else (8.0 if n_obj <= 50000 else 20.0))
	IO.opt2_dirty = true
	call_deferred("_update_door_lines")

func _save() -> void:
	if _foreign_locked:
		_save_in = 0.0
		return
	_save_in = 0.0
	var used := {}
	for uo in _data["objects"]:
		for ug in (uo as Dictionary).get("group", []):
			used[str(ug)] = true
		for up in (uo as Dictionary).get("parts", []):
			for ug2 in (up as Dictionary).get("group", []):
				used[str(ug2)] = true
	for uk in (_data["groups"] as Dictionary).keys():
		if not used.has(uk):
			(_data["groups"] as Dictionary).erase(uk)
	if _data.get("parts") is Dictionary:
		PartLib.prune_unused(_data["parts"] as Dictionary, _data.get("objects", []) as Array)
	var d: Dictionary = _data.duplicate(false)
	if _data.get("groups") is Dictionary:
		d["groups"] = (_data["groups"] as Dictionary).duplicate(true)
	if _data.get("parts") is Dictionary:
		d["parts"] = (_data["parts"] as Dictionary).duplicate(false)
	if _data.get("decals") is Array:
		d["decals"] = (_data["decals"] as Array).duplicate(true)
	if _data.get("textures") is Dictionary:
		d["textures"] = (_data["textures"] as Dictionary).duplicate(false)
		TextureLib.prune_unused(d)
	var keep: Array = []
	for o in _data["objects"]:
		var od: Dictionary = o
		if not bool(od.get("cutter", false)):
			keep.append(_fast_dup_obj(od))
	d["objects"] = keep
	if _save_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_save_task)
	var sp := _path
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.debug(&"MAP", "editor_save_async", {"path": sp, "objects": keep.size()})
	_save_pending_data = d
	_pending_preview_save = true
	PreviewTrashHelper.touch_recent_map(sp)
	_capture_and_cache_editor_preview(false)
	_save_task = WorkerThreadPool.add_task(func(): IO.write_map(sp, d, true, true))

func _process(delta: float) -> void:
	if _save_task >= 0 and WorkerThreadPool.is_task_completed(_save_task):
		WorkerThreadPool.wait_for_task_completion(_save_task)
		_save_task = -1
	if _save_task < 0 and _pending_preview_save and not _preview_capture_busy:
		_pending_preview_save = false
		_store_editor_preview_to_cache(_save_pending_data)
		_save_pending_data = {}
	if _ui_mode != _prev_ui_mode_preview:
		_prev_ui_mode_preview = _ui_mode
		if _ui_mode == UI.MENU:
			_capture_and_cache_editor_preview(false)
	if has_method("_opt_load_tick"):
		call("_opt_load_tick", delta)
	if _save_in > 0.0 and _drag_axis < 0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_save_in -= delta
		if _save_in <= 0.0:
			if _save_task >= 0 and not WorkerThreadPool.is_task_completed(_save_task):
				_save_in = 0.5
			else:
				_save()
	_pulse_t += delta
	_pl_tick(delta)
	if _pick_drag and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_pick_drag = false
	_ui_hover_c = get_viewport().gui_get_hovered_control() != null or (_tex_ob != null and _tex_ob.get_popup().visible)
	var tsg := _sel_sig()
	if tsg != _tex_sig:
		_tex_sig = tsg
		_tex_sync_from_sel()
		_emit_sync_from_sel()
		_glass_sync_from_sel()
	_spawn_dir_sync_ui()
	if _rot_dirty:
		_rot_dirty = false
		_rot_sel_apply()
	var pp_vis_lp: bool = (_pixel_painter != null and is_instance_valid(_pixel_painter) and _pixel_painter.visible)
	var lp_sig: String = "%d|%d|%d|%d|%d|%s|%d|%d|%d|%s" % [
		_ui_mode, _tool, int(_flying), int(_sprint_flying), int(pp_vis_lp),
		_sel_type, int(_lt_open), int(_cut_mode), int(_hole_mode), tsg
	]
	if lp_sig != _left_panels_sig:
		_left_panels_sig = lp_sig
		_sync_left_tool_panels()
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast.visible = false
	if _hover_btn != null and is_instance_valid(_hover_btn) and _hover_vp != null and is_instance_valid(_hover_vp) and is_instance_valid(_hover_pivot):
		_hover_pivot.rotation_degrees.y -= 90.0 * delta
	elif _hover_btn != null and not is_instance_valid(_hover_btn):
		_hover_end()
	if _aim_t > 0.0:
		_aim_t -= delta
	if _cross:
		_cross.visible = (_rmb or _aim_t > 0.0) and not _flying
	_sel_zone_update()
	_sel_lum_process(delta)
	_update_speed_panel()
	if _sprint_flying:
		_hide_drone_ref()
		_sprint_process(delta)
		return
	if _flying:
		_hide_drone_ref()
		return
	if _tool == TOOL.RULER:
		_ruler_process()
	if _duel_zone_preview_sphere != null and is_instance_valid(_duel_zone_preview_sphere):
		if _duel_zone_preview_idx >= 0 and _duel_zone_preview_idx < _nodes.size() and is_instance_valid(_nodes[_duel_zone_preview_idx]) and _nodes[_duel_zone_preview_idx] is Node3D:
			_duel_zone_preview_sphere.global_position = (_nodes[_duel_zone_preview_idx] as Node3D).global_position
		elif _duel_zone_preview_idx >= 0 and _duel_zone_preview_idx < (_data.get("objects", []) as Array).size():
			var d_obj: Dictionary = (_data["objects"] as Array)[_duel_zone_preview_idx]
			_duel_zone_preview_sphere.global_position = IO.vec3(d_obj.get("pos"), _duel_zone_preview_sphere.global_position)
		if _duel_zone_min_preview_sphere != null and is_instance_valid(_duel_zone_min_preview_sphere):
			_duel_zone_min_preview_sphere.global_position = _duel_zone_preview_sphere.global_position
	if _bs_on:
		_bs_refresh()
	_del_hover_update()
	_update_gizmo()
	_giz_hover_update()
	_xf_refresh()
	_df_refresh()
	_ld_refresh()
	if _ui_mode == UI.LAYERS and tsg != _layers_sig:
		_refresh_layers()
	if not _layer_sel_btns.is_empty():
		var lk := clampf((0.05 + _sel_glow * (0.5 + 0.5 * sin(_pulse_t * 7.0))) * 2.0, 0.0, 1.0)
		for lb in _layer_sel_btns:
			if is_instance_valid(lb):
				var lsb := (lb as Button).get_meta("sb") as ChamferStyleBox
				if lsb:
					lsb.fill_color = UITokens.BG_PANEL_ALT.lerp(_sel_glow_col, lk * 0.7)
					lsb.border_color = _sel_glow_col
	if _tex_lib_win != null and _tex_lib_win.visible:
		_hide_drone_ref()
		return
	var menu_live_dock: bool = (_ui_mode == UI.MENU and _menu_is_live_dock())
	if _ui_mode != UI.NONE and _ui_mode != UI.SIZE and _ui_mode != UI.LAYERS and not menu_live_dock:
		_hide_drone_ref()
		return
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var dir := Vector3.ZERO
	if Input.is_key_pressed(_keys["fwd"]):
		dir += fwd
	if Input.is_key_pressed(_keys["back"]):
		dir -= fwd
	if Input.is_key_pressed(_keys["left"]):
		dir -= right
	if Input.is_key_pressed(_keys["right"]):
		dir += right
	if Input.is_key_pressed(_keys["up"]):
		dir += Vector3.UP
	if Input.is_key_pressed(_keys["down"]):
		dir -= Vector3.UP
	var sp := FLY_SPEED * (_move_mult2 if _speed2 else _move_mult)
	var target_vel: Vector3 = Vector3.ZERO
	if dir != Vector3.ZERO and _rmb:
		target_vel = dir.normalized() * sp
	if _cam_smooth_stop:
		if target_vel != Vector3.ZERO:
			_cam_vel = _cam_vel.lerp(target_vel, clampf(delta * 14.0, 0.0, 1.0))
		else:
			_cam_vel = _cam_vel.lerp(Vector3.ZERO, clampf(delta * 7.5, 0.0, 1.0))
			if _cam_vel.length_squared() < 0.005:
				_cam_vel = Vector3.ZERO
	else:
		_cam_vel = target_vel
	if _cam_vel != Vector3.ZERO:
		_cam.global_position += _cam_vel * delta
		if IO.get_world_mode(_data) == IO.WORLD_MODE_OPEN:
			_cam.global_position.y = clampf(_cam.global_position.y, -50.0, 5000.0)
		else:
			_cam.global_position = _cam.global_position.clamp(Vector3(-2500.0, -50.0, -2500.0), Vector3(2500.0, 1200.0, 2500.0))
	if _ghost:
		var shown := _ghost_shown()
		_ghost.visible = shown
		if shown:
			var p := _place_pos()
			_ghost.position = p
			var ok := IO.can_place_box(p, _sel_basis(), _sel_size * 0.5, Vector3.ZERO)
			if ok != _ghost_ok:
				_ghost_ok = ok
				_tint_ghost()
	if menu_live_dock:
		_hide_drone_ref()
	else:
		_update_drone_ref()

func _unhandled_input(event: InputEvent) -> void:
	if _flying:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == int(_keys["fly"]) or event.keycode == KEY_ESCAPE:
				_fly_stop()
				get_viewport().set_input_as_handled()
		return
	if _rot_hold:
		if event is InputEventMouseMotion:
			var rot_mm := event as InputEventMouseMotion
			var rot_rel: Vector2 = rot_mm.screen_relative if rot_mm.screen_relative != Vector2.ZERO else rot_mm.relative
			_rot_move(rot_rel)
			return
		if event is InputEventKey and not event.pressed and event.keycode == int(_keys["rotate"]):
			_rot_end()
			return
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_qs_drag = false
		_paint_drag = false
		_bs_drag = -1
		if _df_drag:
			_df_end()
		if _ld_drag:
			_ld_end()
		if _drag_axis >= 0:
			if _drag_axis == 4:
				_xf_commit()
			elif _drag_pushed:
				_opt2_ju_settle()
			_drag_axis = -1
			_giz_hover_update()
			return
	if event is InputEventMouseMotion and _bs_drag >= 0:
		_bs_update()
		return
	if event is InputEventMouseMotion and _df_drag:
		_df_update()
		return
	if event is InputEventMouseMotion and _ld_drag:
		_ld_update()
		return
	if event is InputEventMouseMotion and _drag_axis >= 0:
		_drag_update()
		return
	if event is InputEventMouseMotion and _tool == TOOL.DELETE and not _hole_mode and not _cut_mode and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS) and not _rmb and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_del_pick(Input.is_key_pressed(KEY_CTRL))
		return
	if event is InputEventMouseMotion and _paint_drag:
		if _tool == TOOL.BRUSH and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS) and not _rmb and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_paint_step()
			return
		_paint_drag = false
	if event is InputEventMouseMotion and _qs_drag:
		if (_tool == TOOL.SELECT or _tool == TOOL.RULER) and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS) and not _rmb and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_qs_step()
			return
		_qs_drag = false
	if _rmb:
		if event is InputEventMouseMotion:
			var rmb_mm := event as InputEventMouseMotion
			var rmb_rel: Vector2 = rmb_mm.screen_relative if rmb_mm.screen_relative != Vector2.ZERO else rmb_mm.relative
			_rmb_moved += rmb_rel.length()
			_look(rmb_rel)
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_rmb_end()
			return
	if _tex_lib_win != null and _tex_lib_win.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_tex_lib_win.visible = false
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and not event.echo:
		if event.pressed:
			_spd_clean = event.keycode == int(_keys["speed"]) and not event.ctrl_pressed
		elif _spd_clean and event.keycode == int(_keys["speed"]):
			_spd_clean = false
			if _ui_mode == UI.NONE or _ui_mode == UI.SIZE or _ui_mode == UI.LAYERS:
				_speed2 = not _speed2
				_say(I18nScript.t("Speed %d") % (2 if _speed2 else 1), 1.0)
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k == KEY_ESCAPE:
			if _ui_mode == UI.NONE and _tool == TOOL.RULER and _ruler_state != 0:
				_ruler_clear()
			elif _ui_mode == UI.DESC:
				_set_ui(UI.MENU)
			else:
				_set_ui(UI.MENU if _ui_mode == UI.NONE else UI.NONE)
		elif k == int(_keys["fly"]) and (_ui_mode == UI.NONE or _ui_mode == UI.SIZE):
			_fly_start()
		elif k == int(_keys["templates"]) and (_ui_mode == UI.NONE or _ui_mode == UI.INV):
			_inv_tabs.current_tab = _tpl_tv.get_index()
			_set_ui(UI.NONE if _ui_mode == UI.INV else UI.INV)
		elif k == int(_keys["inv"]) and (_ui_mode == UI.NONE or _ui_mode == UI.INV or _ui_mode == UI.SIZE or _ui_mode == UI.LAYERS):
			_set_ui(UI.NONE if _ui_mode == UI.INV else UI.INV)
		elif k == int(_keys["color"]) and (_ui_mode == UI.NONE or _ui_mode == UI.SIZE or _ui_mode == UI.LAYERS):
			_toggle_tool(TOOL.BRUSH)
		elif k == int(_keys.get("layers", KEY_L)) and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS):
			_set_ui(UI.NONE if _ui_mode == UI.LAYERS else UI.LAYERS)
		elif _ui_mode == UI.NONE or _ui_mode == UI.SIZE or _ui_mode == UI.LAYERS:
			_hotkey(k, event.ctrl_pressed, event.shift_pressed)
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if _ui_mode == UI.SIZE:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_rmb_begin()
		return
	if _ui_mode == UI.MENU and _menu_is_live_dock():
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var over_menu: bool = _menu != null and _menu.visible and _menu.get_global_rect().has_point(event.position)
			if not _ui_hover_c and not over_menu:
				_rmb_begin()
				get_viewport().set_input_as_handled()
		return
	if _ui_mode != UI.NONE and _ui_mode != UI.LAYERS:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and _tool == TOOL.PLASTIC and not event.ctrl_pressed:
			_pl_press(MOUSE_BUTTON_RIGHT)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_begin()
		else:
			_mouse_button(event)

func _hotkey(k: int, ctrl: bool, shift: bool) -> void:
	if _cut_mode:
		if not ctrl and (k == KEY_ENTER or k == KEY_KP_ENTER):
			_apply_cut_mode()
			return
		if not ctrl and (k == KEY_ESCAPE or k == int(_keys["deselect"])):
			_cancel_cut_mode()
			return
	if not ctrl and k == int(_keys.get("deform", KEY_U)) and _tool == TOOL.SCALE and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS):
		_df_toggle()
		return
	# Удаление выделенного доступно всегда (в т.ч. после снятия рамки)
	if not ctrl and not _bs_on and k == int(_keys["delete_sel"]) and not _selected.is_empty():
		_delete_selected()
		return
	if not ctrl and not _bs_on and _tool == TOOL.DELETE and k == KEY_H and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS):
		_toggle_hole_mode()
		return
	if not ctrl and k == int(_keys["box_sel"]) and (_ui_mode == UI.NONE or _ui_mode == UI.LAYERS):
		if _bs_on:
			_bs_apply()
		else:
			_bs_start()
		return
	if _bs_on and (k == KEY_ENTER or k == KEY_KP_ENTER):
		_bs_apply()
		return
	if _bs_on and k == int(_keys["delete_sel"]):
		_bs_delete()
		return
	if _bs_on and k == int(_keys["deselect"]):
		_bs_cancel()
		return
	if ctrl and k == int(_keys["undo"]):
		_undo_step()
	elif ctrl and (k == int(_keys["redo"]) or k == KEY_Y):
		_redo_step()
	elif ctrl and k == int(_keys.get("copy", KEY_C)):
		_copy_sel()
	elif ctrl and k == int(_keys.get("paste", KEY_V)):
		_paste_objects(_clip, I18nScript.t("Paste", &"ed_undo"))
	elif ctrl and k == int(_keys.get("group", KEY_G)):
		if shift:
			_ungroup_sel()
		else:
			_group_sel()
	elif ctrl and k == int(_keys.get("bake", KEY_B)):
		if shift:
			_unbake_sel()
		else:
			_bake_sel()
	elif ctrl and k == int(_keys.get("quick_scale", KEY_T)):
		_toggle_tool(TOOL.SCALE)
	elif ctrl and k == int(_keys.get("sel_zone", KEY_I)):
		_sel_zone_on = not _sel_zone_on
		_say(I18nScript.t("Selection zone: ") + (I18nScript.t("on") if _sel_zone_on else I18nScript.t("off")))
	elif ctrl and k == int(_keys.get("create_tpl", KEY_M)):
		_tpl_dialog_open()
	elif ctrl and k == int(_keys.get("light_toggle", KEY_J)):
		_lt_toggle_sel()
	elif k == int(_keys["reset_params"]):
		_reset_params()
	elif _ui_mode != UI.NONE and _ui_mode != UI.LAYERS:
		return
	elif k == int(_keys["rotate"]):
		if _tool == TOOL.SELECT or _tool == TOOL.MOVE:
			if _giz_mode == 2 and not _selected.is_empty():
				_rot_begin()
		else:
			_rot_begin()
	elif k == int(_keys["snap"]):
		_snap = not _snap
		_refresh_snap()
	elif k == int(_keys["rot_axis"]):
		_rot_axis_toggle()
	elif k == int(_keys["delete_sel"]):
		if not _selected.is_empty():
			_delete_selected()
		else:
			_say(I18nScript.t("No objects selected"))
	elif k == int(_keys["paint_sel"]):
		_paint_selected()
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		var was_sprint := _is_sprint_selected()
		_drag_axis = -1
		_clear_sel()
		if was_sprint and _tool != TOOL.SPRINT:
			_set_tool(TOOL.SPRINT)
	elif k == int(_keys["deselect"]):
		_cancel_mode()
	elif k == int(_keys["giz_move"]) or k == int(_keys["giz_rot"]):
		_giz_mode = 1 if k == int(_keys["giz_move"]) else 2
		if _cut_mode:
			_giz_open = true
			_say(I18nScript.t("Silhouette mode: ") + (I18nScript.t("move (V)") if _giz_mode == 1 else I18nScript.t("rotate (B)")), 1.5)
		elif _tool == TOOL.SPRINT and _is_sprint_selected():
			_giz_open = true
		else:
			var was_open := _giz_open and _tool == TOOL.MOVE
			_set_tool(TOOL.MOVE)
			_giz_open = was_open
	elif k == int(_keys["giz_axes"]) and _rot_axis:
		_say(I18nScript.t("Turn off J mode to change gizmo axes"), 2.0)
	elif k == int(_keys["giz_axes"]):
		_giz_world = not _giz_world
		_say(I18nScript.t("Gizmo axes: ") + (I18nScript.t("world") if _giz_world else I18nScript.t("object")), 1.0)
	elif k == int(_keys["tool_build"]):
		_set_tool(TOOL.BUILD)
	elif k == int(_keys["tool_brush"]):
		_toggle_tool(TOOL.BRUSH)
	elif k == int(_keys["tool_select"]):
		_set_tool(TOOL.SELECT)
	elif k == int(_keys["tool_move"]):
		_set_tool(TOOL.MOVE)
	elif k == int(_keys["tool_scale"]):
		_set_tool(TOOL.SCALE)
	elif k == int(_keys["tool_delete"]):
		_set_tool(TOOL.DELETE)
	elif k == int(_keys.get("tool_plastic", KEY_I)) and not ctrl:
		_toggle_tool(TOOL.PLASTIC)
	elif k == int(_keys.get("tool_ruler", KEY_F8)) and not ctrl:
		_toggle_tool(TOOL.RULER)
	elif k >= KEY_1 and k <= KEY_9:
		_hb_use(k - KEY_1)
	else:
		_move_sel_key(k)

func _ray(include_areas: bool = false) -> Dictionary:
	var from := _cam.project_ray_origin(_mpos())
	var to := from + _cam.project_ray_normal(_mpos()) * REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	if include_areas:
		q.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(q)

func _target_pos() -> Vector3:
	var r := _ray()
	var p: Vector3
	var keep := Vector3.ZERO
	if r.is_empty():
		var ro := _cam.project_ray_origin(_mpos())
		var rd := _cam.project_ray_normal(_mpos())
		var ground_hit = Plane(Vector3.UP, 0.0).intersects_ray(ro, rd)
		if ground_hit != null:
			var gh: Vector3 = ground_hit
			if gh.x >= IO.active_arena_min.x and gh.x <= IO.active_arena_max.x and gh.z >= IO.active_arena_min.z and gh.z <= IO.active_arena_max.z:
				var n := Vector3.UP
				var ln := _sel_basis().transposed() * (-n)
				var ext := 0.0
				for sp in _sel_pts:
					ext = maxf(ext, ln.dot(sp))
				p = gh + n * ext
				keep.y = 1.0
			else:
				p = ro + rd * 8.0
		else:
			p = ro + rd * 8.0
	else:
		var n: Vector3 = r["normal"]
		var ln := _sel_basis().transposed() * (-n)
		var ext := 0.0
		for sp in _sel_pts:
			ext = maxf(ext, ln.dot(sp))
		p = (r["position"] as Vector3) + n * ext
		if absf(n.x) > 0.98:
			keep.x = 1.0
		if absf(n.y) > 0.98:
			keep.y = 1.0
		if absf(n.z) > 0.98:
			keep.z = 1.0
		if keep == Vector3.ZERO:
			return p
	if _snap:
		var sn := p.snapped(Vector3(SNAP, SNAP, SNAP))
		p = Vector3(p.x if keep.x > 0.0 else sn.x, p.y if keep.y > 0.0 else sn.y, p.z if keep.z > 0.0 else sn.z)
	return p

func _place_pos() -> Vector3:
	if _rot_hold:
		return _rot_hold_pos + _sel_off
	return _target_pos() + _sel_off

func _place() -> void:
	if _sel_type == "nothing":
		return
	if (_sel_type == "duel_spawn_1" or _sel_type == "duel_spawn_2" or _sel_type == "duel_zone_box") and IO.get_map_type(_data) != IO.MAP_TYPE_DUEL:
		_say(I18nScript.t("This object is not valid for this map type (Duel only)"), 3.5)
		return
	if (_sel_type == "duel_spawn_1" or _sel_type == "duel_spawn_2") and _has_object_of_type(_sel_type):
		var who := I18nScript.t("Player 1", &"ed_spawn_of") if _sel_type == "duel_spawn_1" else I18nScript.t("Player 2", &"ed_spawn_of")
		_say(I18nScript.t("%s spawn is already on the map — only 1 allowed") % who, 3.5)
		return
	if (_sel_type == "freeze_spawn_blue" or _sel_type == "freeze_spawn_orange") and IO.get_map_type(_data) != IO.MAP_TYPE_FREEZE:
		_say(I18nScript.t("This object is not valid for this map type (Freeze Tag only)"), 3.5)
		return
	if (_sel_type == "freeze_spawn_blue" or _sel_type == "freeze_spawn_orange") and _has_object_of_type(_sel_type):
		var f_who := I18nScript.t("Blue", &"ed_team_of") if _sel_type == "freeze_spawn_blue" else I18nScript.t("Orange", &"ed_team_of")
		_say(I18nScript.t("%s team spawn is already on the map — only 1 allowed") % f_who, 3.5)
		return
	if _sel_type == "template":
		_place_tpl()
		return
	if not IO.opt2_no_limit and (_data["objects"] as Array).size() >= IO.MAX_OBJECTS:
		return
	if not IO.opt2_no_limit and _sel_type == "light" and _count_lights() >= IO.MAX_LIGHTS:
		_say(I18nScript.t("Light source limit: %d") % IO.MAX_LIGHTS)
		return
	var p := _place_pos()
	if not IO.can_place_box(p, _sel_basis(), _sel_size * 0.5, Vector3.ZERO):
		return
	var o := _current_obj(p)
	var cur0: Dictionary = IO.opt2_current(_data)
	var hv0: int = 1 if IO.opt2_is_heavy(o) else 0
	if not IO.opt2_can_add(cur0, 1 - hv0, hv0):
		_say(I18nScript.t("Map overloaded: load %d%%, limit %d%%. Object not added — remove excess or replace heavy objects. %s") % [int(float(cur0.get("pct", 0.0))), int(IO.OPT2_ADD_BLOCK_PCT), str(cur0.get("top", ""))], 5.0)
		return
	if _recent.is_empty() or not (_recent[0] as Color).is_equal_approx(_sel_color):
		_push_recent(_sel_color)
	if _sel_type == "sig_door_sq" or _sel_type == "sig_door_circle":
		var pair_id := _get_next_signal_id()
		o["sig_id"] = pair_id
		o["sig_delay"] = 3.0
		_push_undo(I18nScript.t("Place: ") + I18nScript.t(str(IO.TYPE_NAMES[_sel_type])))
		(_data["objects"] as Array).append(o)
		_spawn_node(o)
		IO.opt2_bump(o, _data.get("parts", {}))
		
		# Автоматически спавним парную сигнальную рамку рядом
		var f_type := "sig_frame_circle" if _sel_type == "sig_door_circle" else "sig_frame_sq"
		var f_pos := p + _sel_basis() * Vector3(4.5, 0.0, 0.0)
		var sc_f := IO.clamp_obj_scale(f_type, _sel_scale)
		var o_frame := {
			"type": f_type,
			"pos": [f_pos.x, f_pos.y, f_pos.z],
			"rot": [_sel_rot.x, _sel_rot.y, _sel_rot.z],
			"scale": [sc_f.x, sc_f.y, sc_f.z],
			"color": [_sel_color.r, _sel_color.g, _sel_color.b, _sel_color.a],
			"sig_id": pair_id,
			"sig_delay": 3.0
		}
		(_data["objects"] as Array).append(o_frame)
		_spawn_node(o_frame)
		IO.opt2_bump(o_frame, _data.get("parts", {}))
		_mark_dirty()
		_say(I18nScript.t("Created signal link #%d (Door and Frame)") % pair_id)
		call_deferred("_update_door_lines")
		return
	if _sel_type == "pattern_door_sq" or _sel_type == "pattern_door_circle":
		var pair_id := _get_next_pattern_id()
		o["sig_id"] = pair_id
		o["pattern_id"] = pair_id
		o["sig_delay"] = 12.0
		o["pattern_timeout"] = 12.0
		o["open_duration"] = 7.0
		o["pattern_open_duration"] = 7.0
		o["plasma_alpha"] = 0.4
		o["alpha"] = 0.4
		o["show_line"] = true
		o["show_frames"] = true
		_push_undo(I18nScript.t("Place: ") + I18nScript.t(str(IO.TYPE_NAMES[_sel_type])))
		(_data["objects"] as Array).append(o)
		_spawn_node(o)
		IO.opt2_bump(o, _data.get("parts", {}))
		
		# Автоматически спавним первый чекпоинт рядом
		var f_type := "pattern_frame_circle" if _sel_type == "pattern_door_circle" else "pattern_frame_sq"
		var f_pos := p + _sel_basis() * Vector3(4.5, 0.0, 0.0)
		var sc_f := IO.clamp_obj_scale(f_type, _sel_scale)
		var o_frame := {
			"type": f_type,
			"pos": [f_pos.x, f_pos.y, f_pos.z],
			"rot": [_sel_rot.x, _sel_rot.y, _sel_rot.z],
			"scale": [sc_f.x, sc_f.y, sc_f.z],
			"color": [0.15, 0.75, 1.0, 1.0],
			"sig_id": pair_id,
			"pattern_id": pair_id,
			"step_index": 1,
			"sig_delay": 12.0,
			"plasma_alpha": 0.4,
			"alpha": 0.4,
			"show_line": true,
			"show_frames": true
		}
		(_data["objects"] as Array).append(o_frame)
		_spawn_node(o_frame)
		IO.opt2_bump(o_frame, _data.get("parts", {}))
		_mark_dirty()
		_say(I18nScript.t("Created pattern link #%d (Door and Checkpoint 1)") % pair_id)
		call_deferred("_update_door_lines")
		return
	if _sel_type == "pattern_frame_sq" or _sel_type == "pattern_frame_circle":
		var pair_id := _get_active_or_latest_pattern_id()
		var step_idx := _get_next_pattern_step(pair_id)
		o["sig_id"] = pair_id
		o["pattern_id"] = pair_id
		o["step_index"] = step_idx
		o["sig_delay"] = 12.0
		var inherited_alpha: float = 0.4
		var inherited_show_line: bool = true
		var inherited_show_frames: bool = true
		for o_item in (_data.get("objects", []) as Array):
			if (o_item is Dictionary) and int(o_item.get("pattern_id", o_item.get("sig_id", 0))) == pair_id:
				if o_item.has("plasma_alpha") or o_item.has("alpha"):
					inherited_alpha = float(o_item.get("plasma_alpha", o_item.get("alpha", 0.4)))
				if o_item.has("show_line"):
					inherited_show_line = bool(o_item.get("show_line", true))
				if o_item.has("show_frames"):
					inherited_show_frames = bool(o_item.get("show_frames", true))
				if str(o_item.get("type", "")).begins_with("pattern_door_"):
					break
		o["plasma_alpha"] = inherited_alpha
		o["alpha"] = inherited_alpha
		o["show_line"] = inherited_show_line
		o["show_frames"] = inherited_show_frames
		_push_undo(I18nScript.t("Place: ") + I18nScript.t(str(IO.TYPE_NAMES[_sel_type])))
		(_data["objects"] as Array).append(o)
		_spawn_node(o)
		IO.opt2_bump(o, _data.get("parts", {}))
		_mark_dirty()
		_say(I18nScript.t("Created Checkpoint %d for Pattern Door #%d") % [step_idx, pair_id])
		call_deferred("_update_door_lines")
		return
	if _sel_type == "gate_sq" or _sel_type == "gate_circle":
		var g_id := _get_next_gate_id()
		o["gate_id"] = g_id
		o["sig_id"] = g_id
	elif _sel_type == "oneway_door_sq" or _sel_type == "oneway_door_circle":
		var g_id := _get_next_oneway_id()
		o["door_id"] = g_id
		o["sig_id"] = g_id
	elif _sel_type.begins_with("duel_role_door_"):
		var g_id := _get_next_oneway_id()
		o["door_id"] = g_id
		o["sig_id"] = g_id
		o["role_door_team"] = "blue" if _sel_type.contains("_blue_") else "orange"
		o["role_door_cooldown"] = 3.0
	_push_undo(I18nScript.t("Place: ") + I18nScript.t(str(IO.TYPE_NAMES[_sel_type])))
	(_data["objects"] as Array).append(o)
	_spawn_node(o)
	IO.opt2_bump(o, _data.get("parts", {}))
	_mark_dirty()
	call_deferred("_update_door_lines")

func _opt_spawn_at(i: int) -> Node3D:
	var o: Dictionary = (_data["objects"] as Array)[i]
	var n: Node3D = IO.build_object(o, true, false, (_data["objects"] as Array).size() <= IO.GRID_MAX_OBJECTS, true)
	add_child(n)
	_node_idx[n] = i
	_nodes[i] = n
	if bool(o.get("hid", false)):
		_apply_hid(i)
	if str(o.get("type", "")).begins_with("pattern_frame_"):
		_apply_pattern_frame_visibility(i)
	return n

func _delete_target() -> void:
	var idx: int = _opt2_ray_resolve()
	if idx >= 0:
		if _nodes[idx] != null and _selected.has(_nodes[idx]) and _selected.size() > 1:
			_delete_selected()
			return
		_push_undo(I18nScript.t("Delete object"))
		_remove_at(idx)

func _update_sel_zone_appearance() -> void:
	if _sel_zone != null and is_instance_valid(_sel_zone) and _sel_zone.material_override is StandardMaterial3D:
		(_sel_zone.material_override as StandardMaterial3D).albedo_color = Color(_sel_zone_color.r, _sel_zone_color.g, _sel_zone_color.b, _sel_zone_alpha)

func _sel_zone_update() -> void:
	if not _sel_zone_on or _flying or _selected.size() < 2:
		if _sel_zone != null:
			_sel_zone.visible = false
		return
	if _sel_zone != null and _selected.size() > 50 and Engine.get_frames_drawn() % 6 != 0:
		return
	var bb := AABB()
	var first := true
	for n in _selected:
		if not is_instance_valid(n) or n.get_child_count() == 0 or not (n.get_child(0) is MeshInstance3D):
			continue
		var b: AABB = (n as Node3D).global_transform * ((n.get_child(0) as MeshInstance3D).mesh.get_aabb())
		bb = b if first else bb.merge(b)
		first = false
	if first:
		if _sel_zone != null:
			_sel_zone.visible = false
		return
	if _sel_zone == null:
		_sel_zone = MeshInstance3D.new()
		var zbm := BoxMesh.new()
		zbm.size = Vector3.ONE
		_sel_zone.mesh = zbm
		var zm := StandardMaterial3D.new()
		zm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		zm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		zm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_sel_zone.material_override = zm
		_sel_zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_sel_zone)
		_update_sel_zone_appearance()
	_sel_zone.visible = true
	_sel_zone.global_position = bb.get_center()
	_sel_zone.scale = (bb.size + Vector3.ONE * 0.02).max(Vector3(0.01, 0.01, 0.01))

func _get_cur_tpl_min_scale() -> float:
	var tobjs: Array = _tpl_cur.get("objects", [])
	if tobjs.is_empty():
		return 0.05
	return IO.get_parts_min_scale(tobjs)

func _scale_step(f: float, y_only: bool) -> void:
	if _is_goal_selected() or _is_ball_selected():
		_say(I18nScript.t("This arena element cannot be scaled"))
		return
	if _sel_type == "template":
		var mt := _get_cur_tpl_min_scale()
		_tpl_scale = clampf(_tpl_scale * f, mt, 10.0)
		_rebuild_ghost()
		return
	if y_only:
		_sel_scale.y = clampf(_sel_scale.y * f, 0.01, 1000.0)
	else:
		_sel_scale = _sel_scale * f
	_sel_scale = IO.clamp_obj_scale(_sel_type, _sel_scale)
	_sync_sliders()
	_rebuild_ghost()

func _reset_params() -> void:
	_sel_scale = Vector3.ONE
	_sel_rot = Vector3.ZERO
	_sel_off = Vector3.ZERO
	_sync_sliders()
	_rebuild_ghost()

func _select_type(t: String) -> void:
	if t == "duel_zone_box":
		_say(I18nScript.t("Shrinking sphere is configured in Esc → Arena (single map zone)"), 3.5)
		return
	if (t == "duel_spawn_1" or t == "duel_spawn_2") and IO.get_map_type(_data) != IO.MAP_TYPE_DUEL:
		_say(I18nScript.t("This object is not valid for this map type (Duel only)"), 3.5)
		return
	if (t == "freeze_spawn_blue" or t == "freeze_spawn_orange") and IO.get_map_type(_data) != IO.MAP_TYPE_FREEZE:
		_say(I18nScript.t("This object is not valid for this map type (Freeze Tag only)"), 3.5)
		return
	if t == "nothing":
		_lt_open = false
	_hb_active = -1
	_hb_hl()
	if _sel_glass:
		_glass_set(false)
	_sel_type = t
	_sel_scale = Vector3.ONE
	_sel_rot = Vector3(0.0, _spawn_dir_norm_deg(rad_to_deg(_yaw)), 0.0) if _is_spawn_dir_type(t) else Vector3.ZERO
	_sel_off = Vector3.ZERO
	_sync_sliders()
	_set_tool(TOOL.SELECT if t == "nothing" else TOOL.BUILD)
	_refresh_hint()
	_rebuild_ghost()
	_spawn_dir_sync_ui(true)

var _ghost_tpl_mesh_cache: Dictionary = {}

func _rebuild_ghost() -> void:
	var prev_pos := Vector3.ZERO
	var has_prev := false
	if _ghost:
		prev_pos = _ghost.position
		has_prev = true
		_ghost.visible = false
		remove_child(_ghost)
		_ghost.queue_free()
		_ghost = null
	if _cur_color:
		_cur_color.color = _sel_color
	if _sel_type == "nothing":
		if _cur_icon:
			_cur_icon.texture = null
			_cur_name.text = I18nScript.t("Nothing")
		return
	if _sel_type == "template":
		var tobjs: Array = _tpl_cur.get("objects", [])
		var tbx := _tpl_bounds(tobjs)
		var tcenter := tbx.get_center()
		_sel_size = tbx.size * _tpl_scale
		_tpl_rel.clear()
		_sel_pts = PackedVector3Array()
		_ghost = Node3D.new()
		var large_tpl: bool = tobjs.size() > 36
		for src in tobjs:
			var tod: Dictionary = _fast_dup_obj(src as Dictionary)
			var trp := (IO.vec3(tod.get("pos"), Vector3.ZERO) - tcenter) * _tpl_scale
			tod["pos"] = [trp.x, trp.y, trp.z]
			var tsc := IO.vec3(tod.get("scale"), Vector3.ONE) * _tpl_scale
			tod["scale"] = [tsc.x, tsc.y, tsc.z]
			_tpl_rel.append(tod)
			if not large_tpl:
				_add_pts(IO.make_mesh(str(tod.get("type", "block")), tsc), Transform3D(Basis.from_euler(IO.vec3(tod.get("rot"), Vector3.ZERO) * (PI / 180.0)), trp), _sel_pts, _sel_pts.size() < 3000)
				if _ghost.get_child_count() < IO.MAX_OBJECTS:
					var gn := IO.build_object(tod, false, true)
					gn.set_meta("col", IO.to_color(tod.get("color")))
					_ghost.add_child(gn)
		var hs := _sel_size * 0.5
		for cx in [-hs.x, hs.x]:
			for cy in [-hs.y, hs.y]:
				for cz in [-hs.z, hs.z]:
					_sel_pts.append(Vector3(cx, cy, cz))
		if large_tpl:
			var gkey := "%s|%d" % [str(_tpl_cur.get("name", "")), tobjs.size()]
			var b_gn: Node3D
			if _ghost_tpl_mesh_cache.has(gkey):
				b_gn = Node3D.new()
				b_gn.name = "Obj"
				var gmi := MeshInstance3D.new()
				gmi.mesh = _ghost_tpl_mesh_cache[gkey]
				var gmat := StandardMaterial3D.new()
				gmat.vertex_color_use_as_albedo = true
				gmat.vertex_color_is_srgb = true
				gmat.roughness = 0.8
				gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				gmi.material_override = gmat
				b_gn.add_child(gmi)
				b_gn.scale = Vector3.ONE * _tpl_scale
			else:
				b_gn = IO._build_baked({"type": "baked", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "parts": _tpl_rel}, false, true, false)
				if b_gn.get_child_count() > 0 and b_gn.get_child(0) is MeshInstance3D:
					var bmi := b_gn.get_child(0) as MeshInstance3D
					if is_equal_approx(_tpl_scale, 1.0) and bmi.mesh != null:
						if _ghost_tpl_mesh_cache.size() > 32:
							_ghost_tpl_mesh_cache.clear()
						_ghost_tpl_mesh_cache[gkey] = bmi.mesh
					if bmi.material_override is StandardMaterial3D:
						(bmi.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			b_gn.set_meta("col", Color.WHITE)
			_ghost.add_child(b_gn)
		_ghost.basis = Basis.from_euler(Vector3(deg_to_rad(_sel_rot.x), deg_to_rad(_sel_rot.y), deg_to_rad(_sel_rot.z)))
		_ghost.position = prev_pos if has_prev else _place_pos()
		_ghost.visible = _ghost_shown()
		add_child(_ghost)
		_ghost_ok = true
		_tint_ghost()
		if _cur_icon:
			_cur_icon.texture = null
			_cur_name.text = I18nScript.t("Template: ") + str(_tpl_cur.get("name", "")) + (I18nScript.t(" (baked)") if _tpl_baked else "")
		return
	var gmesh: Mesh = IO.make_text_mesh(_current_obj(Vector3.ZERO)) if _sel_type == "text" else IO.make_mesh(_sel_type, _sel_scale)
	_sel_size = gmesh.get_aabb().size
	_sel_pts = PackedVector3Array()
	_add_pts(gmesh, Transform3D.IDENTITY, _sel_pts, true)
	var o := _current_obj(Vector3.ZERO)
	_ghost = IO.build_object(o, false, true)
	_ghost.name = "EditorGhost"
	var shown := _ghost_shown()
	_ghost.visible = shown
	_ghost.scale = Vector3.ONE * 1.01
	_ghost.position = (prev_pos if has_prev else _place_pos()) if shown else Vector3(0.0, -10000.0, 0.0)
	add_child(_ghost)
	_ghost_ok = true
	_tint_ghost()
	if _cur_icon:
		_cur_icon.texture = _icons[_sel_type] as Texture2D
		_cur_name.text = I18nScript.t(str(IO.TYPE_NAMES[_sel_type]))

func _tint_ghost() -> void:
	if _ghost == null:
		return
	if _sel_type == "template":
		var err_col := Color(1.0, 0.15, 0.15, 0.45)
		for gch in _ghost.get_children():
			var mis: Array[MeshInstance3D] = []
			if gch is MeshInstance3D:
				mis.append(gch as MeshInstance3D)
			elif gch is Node3D:
				for sub in (gch as Node3D).get_children():
					if sub is MeshInstance3D:
						mis.append(sub as MeshInstance3D)
			for gmi in mis:
				var gm := gmi.material_override as StandardMaterial3D
				if gm == null:
					continue
				if not _ghost_ok:
					gm.albedo_color = err_col
				elif gm.albedo_texture != null:
					gm.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
				else:
					var gc: Color = (gch.get_meta("col") as Color) if gch.has_meta("col") else Color(0.8, 0.8, 0.85)
					gm.albedo_color = Color(gc.r, gc.g, gc.b, 0.45)
		return
	if _ghost.get_child_count() == 0 or not (_ghost.get_child(0) is MeshInstance3D):
		return
	var gmi := _ghost.get_child(0) as MeshInstance3D
	var c := _sel_color if _ghost_ok else Color(1.0, 0.15, 0.15)
	if _ghost_ok and _sel_type == "duel_zone_box":
		c = Color(0.10, 0.35, 0.95)
	elif _ghost_ok and (_sel_type == "freeze_spawn_blue" or _sel_type == "freeze_spawn_orange"):
		c = Color(0.14, 0.17, 0.22)
	if gmi.material_override is ShaderMaterial:
		var sm := gmi.material_override as ShaderMaterial
		sm.set_shader_parameter("door_color", Vector3(c.r, c.g, c.b))
		sm.set_shader_parameter("alpha", 0.45)
		return
	var m := gmi.material_override as StandardMaterial3D
	if m != null:
		var ga := clampf(_sel_color.a, 0.12, 0.90) if (_ghost_ok and _sel_glass) else 0.45
		m.albedo_color = Color(c.r, c.g, c.b, ga)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

func _exit() -> void:
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.info(&"MAP", "editor_exit", {"path": _path})
	if _sprint_flying:
		_sprint_stop()
	_ruler_cleanup()
	_save_cam_state()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_save_sync_compile()
	get_tree().set_auto_accept_quit(true)
	get_tree().change_scene_to_file(IO.MAIN_MENU)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pick_drag = event.pressed and _color_win.visible and not _color_folded and _color_win.get_global_rect().has_point(event.position)
	if _aim_pick and event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		if event.button_index == MOUSE_BUTTON_LEFT:
			_aim_apply()
		_aim_pick = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		get_viewport().set_input_as_handled()
		return
	if _pipette and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and _pip_img != null:
			var vs := get_viewport().get_visible_rect().size
			var pp := Vector2i(get_viewport().get_mouse_position() * Vector2(_pip_img.get_size()) / vs)
			if Rect2i(Vector2i.ZERO, _pip_img.get_size()).has_point(pp):
				var pc := _pip_img.get_pixelv(pp)
				pc.a = _sel_color.a
				_color_set(pc)
		_pipette = false
		_pip_img = null
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		get_viewport().set_input_as_handled()
		return
	if _rmb and not _flying and not _rot_hold and _drag_axis < 0:
		if event is InputEventMouseMotion:
			var rmb_mm := event as InputEventMouseMotion
			var rmb_rel: Vector2 = rmb_mm.screen_relative if rmb_mm.screen_relative != Vector2.ZERO else rmb_mm.relative
			_rmb_moved += rmb_rel.length()
			_look(rmb_rel)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_rmb_end()
			get_viewport().set_input_as_handled()
			return
	if _rebind_a == "":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode != KEY_ESCAPE:
			_rebind(_rebind_a, int(event.keycode))
		_rebind_a = ""
		_refresh_keys()
		get_viewport().set_input_as_handled()

func _ghost_shown() -> bool:
	return _tool == TOOL.BUILD and (_ui_mode == UI.NONE or _ui_mode == UI.SIZE or _ui_mode == UI.LAYERS)

func _hide_drone_ref() -> void:
	if is_instance_valid(_drone_ref):
		_drone_ref.visible = false

func _ensure_drone_ref() -> void:
	if is_instance_valid(_drone_ref):
		return
	var root := Node3D.new()
	root.name = "DroneSizeRef"
	root.visible = false

	# Силуэт реального 5" FPV-дрона игрока (1:1 с DroneModelBuilder "hybrid")
	var dm := IO.DRONE_BUILDER.build("hybrid")
	dm.name = "Silhouette"
	var sil_mat := StandardMaterial3D.new()
	sil_mat.albedo_color = Color(0.15, 0.92, 1.0, 0.70)
	sil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sil_mat.emission_enabled = true
	sil_mat.emission = Color(0.10, 0.78, 1.0)
	sil_mat.emission_energy_multiplier = 0.9
	sil_mat.roughness = 0.35
	for ch in dm.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		mi.material_override = sil_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for lch in dm.find_children("*", "Label3D", true, false):
		(lch as Label3D).visible = false
	root.add_child(dm)

	add_child(root)
	_drone_ref = root

func _update_drone_ref() -> void:
	if _rebind_a != "" or Input.is_key_pressed(KEY_CTRL):
		_hide_drone_ref()
		return
	var fo: Control = get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit:
		_hide_drone_ref()
		return
	var ref_key: int = int(_keys.get("drone_ref", KEY_Y))
	if not Input.is_key_pressed(ref_key):
		_hide_drone_ref()
		return

	_ensure_drone_ref()
	_drone_ref.visible = true
	_drone_ref.rotation = Vector3(0.0, _yaw, 0.0)

	var r: Dictionary = _ray()
	if not r.is_empty():
		var hit_pos: Vector3 = r["position"]
		var n: Vector3 = (r["normal"] as Vector3).normalized()
		# Смещаем по нормали на габарит модельки дрона, чтобы она стояла ровно на поверхности
		var ext: float = absf(n.x) * 0.18 + (0.025 if n.y >= 0.0 else 0.095) * absf(n.y) + absf(n.z) * 0.18
		_drone_ref.position = hit_pos + n * ext
	else:
		var ro: Vector3 = _cam.project_ray_origin(_mpos())
		var rd: Vector3 = _cam.project_ray_normal(_mpos())
		var ground_hit = Plane(Vector3.UP, 0.0).intersects_ray(ro, rd)
		if ground_hit != null:
			var gh: Vector3 = ground_hit
			if gh.x >= IO.active_arena_min.x and gh.x <= IO.active_arena_max.x and gh.z >= IO.active_arena_min.z and gh.z <= IO.active_arena_max.z:
				_drone_ref.position = gh + Vector3(0.0, 0.025, 0.0)
			else:
				_drone_ref.position = ro + rd * 5.0
		else:
			_drone_ref.position = ro + rd * 5.0

func _set_tool(t: int) -> void:
	if t == TOOL.PLASTIC and _is_bounds_selected():
		_say(I18nScript.t("Sculpt is unavailable for the 3D map bounds zone"), 2.5)
		return
	if (t == TOOL.PLASTIC or t == TOOL.SCALE) and _is_freeze_spawn_selected():
		_say(I18nScript.t("Spawn platform cannot be deformed or scaled — only move and rotate are allowed"), 3.0)
		return
	if t == TOOL.PLASTIC and not _selected.is_empty():
		for sel_n in _selected:
			if is_instance_valid(sel_n) and sel_n.has_meta("match_entity") and str(sel_n.get_meta("match_entity")).begins_with("sprint_"):
				_say(I18nScript.t("Sculpt is unavailable for sprint markers!"))
				return
	if _cut_mode and t != TOOL.SELECT and t != TOOL.MOVE and t != TOOL.SCALE and t != TOOL.DELETE:
		_cancel_cut_mode()
	if t == TOOL.MOVE:
		t = TOOL.SELECT
	if _tool == TOOL.PLASTIC and t != TOOL.PLASTIC:
		_pl_exit()
	if _df_on and t != TOOL.SCALE:
		_df_exit()
	if _tool == TOOL.BRUSH and t != TOOL.BRUSH:
		_push_recent(_sel_color)
	if _tool == TOOL.RULER and t != TOOL.RULER:
		_ruler_cleanup()
	if _bs_on:
		_bs_end()
	if t != TOOL.DELETE and _hole_mode:
		_toggle_hole_mode(0)
	_tool = t
	_del_mark(_del_hover, false)
	_del_hover = null
	for i in range(_hotbar.size()):
		var tb := _hotbar[i] as Button
		var active: bool = int(tb.get_meta("tool")) == t
		tb.theme_type_variation = &"ButtonIconPrimary" if active else &"ButtonIcon"
		tb.modulate = Color.WHITE
		for ch in tb.get_children():
			if ch is ToolIconScript:
				ch.icon_color = UITokens.TEXT_ON_ACCENT if active else UITokens.TEXT_PRIMARY
	if is_instance_valid(_btn_text_tool):
		var txt_act: bool = (t == TOOL.BUILD and _sel_type == "text")
		_btn_text_tool.theme_type_variation = &"ButtonIconPrimary" if txt_act else &"ButtonIcon"
		for ch in _btn_text_tool.get_children():
			if ch is ToolIconScript:
				ch.icon_color = UITokens.TEXT_ON_ACCENT if txt_act else UITokens.TEXT_PRIMARY
	_giz_open = false
	_drag_axis = -1
	if _color_win:
		_color_win.visible = (_ui_mode == UI.NONE or _ui_mode == UI.SIZE or _ui_mode == UI.LAYERS) and t != TOOL.SPRINT and t != TOOL.RULER
	if _cur_box:
		_cur_box.visible = (t != TOOL.BRUSH and t != TOOL.SPRINT and t != TOOL.RULER)
	if t == TOOL.RULER:
		_ruler_last_sel_sig = _sel_sig()
		if not _selected.is_empty():
			_ruler_measure_selection()
		else:
			_ruler_update_panel_ui()
	var sprint_active := (t == TOOL.SPRINT) or _is_sprint_selected()
	if sprint_active:
		_ensure_sprint_markers()
		_sprint_update_right_panel()
		_update_sprint_tab_ui()
		_sprint_update_path_line()
	_sync_sprint_markers_visibility()
	_refresh_hint()
	if _ghost:
		_ghost.visible = _ghost_shown()
	_spawn_dir_sync_ui(true)
	_sync_left_tool_panels()

func _ensure_hover_vp() -> bool:
	if is_instance_valid(_hover_vp) and is_instance_valid(_hover_root) and is_instance_valid(_hover_pivot):
		return true
	if not is_inside_tree():
		return false
	var res := _create_icon_preview_vp(Vector2i(256, 256))
	_hover_vp = res["vp"] as SubViewport
	_hover_pivot = res["rig"] as Node3D
	_hover_root = res["root"] as Node3D
	return is_instance_valid(_hover_vp) and is_instance_valid(_hover_root) and is_instance_valid(_hover_pivot)

func _hover_begin(btn: Button, spec: Dictionary) -> void:
	_hover_end()
	if DisplayServer.get_name() == "headless" or _is_potato_preset():
		return
	if btn == null or not is_instance_valid(btn) or _ui_mode != UI.INV:
		return
	if not _ensure_hover_vp():
		return
	_clear_node_children(_hover_root)
	var nd: Node3D = null
	if str(spec.get("kind", "")) == "shape":
		nd = _build_shape_preview_node(str(spec.get("type", "block")))
	else:
		nd = _build_tpl_preview_node(spec.get("objs", []) as Array)
	if nd != null:
		_hover_root.add_child(nd)
	_hover_pivot.rotation_degrees = Vector3(-20.0, -35.0, 0.0)
	if not btn.has_meta("static_icon"):
		btn.set_meta("static_icon", btn.icon)
	_hover_btn = btn
	btn.icon = _hover_vp.get_texture()
	_hover_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

func _hover_end() -> void:
	if _hover_btn != null and is_instance_valid(_hover_btn) and _hover_btn.has_meta("static_icon"):
		_hover_btn.icon = _hover_btn.get_meta("static_icon") as Texture2D
	_hover_btn = null
	_clear_node_children(_hover_root)
	if _hover_vp != null and is_instance_valid(_hover_vp):
		_hover_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _hover_pivot != null and is_instance_valid(_hover_pivot):
		_hover_pivot.rotation_degrees = Vector3(-20.0, -35.0, 0.0)

func _release_hover_vp() -> void:
	_hover_end()
	if _hover_vp != null and is_instance_valid(_hover_vp):
		_hover_vp.queue_free()
	_hover_vp = null
	_hover_root = null
	_hover_pivot = null

func _look(rel: Vector2) -> void:
	_yaw -= rel.x * MOUSE_SENS * _sens_mult
	_pitch = clampf(_pitch - rel.y * MOUSE_SENS * _sens_mult, -1.55, 1.55)
	_cam.rotation = Vector3(_pitch, _yaw, 0.0)

func _open_sig_delay_dialog(idx: int, obj: Dictionary) -> void:
	var pair_id := int(obj.get("sig_id", 1))
	var cur_delay := float(obj.get("sig_delay", 3.0))
	var cur_close_time := float(obj.get("sig_close_time", 12.0))
	var cur_alpha := float(obj.get("plasma_alpha", obj.get("alpha", 0.4)))
	
	var dlg := ConfirmationDialog.new()
	dlg.title = I18nScript.t("Signal link #%d (Door and Frame)") % pair_id
	dlg.ok_button_text = I18nScript.t("Apply")
	dlg.cancel_button_text = I18nScript.t("Cancel")
	
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	
	var lbl := Label.new()
	lbl.text = I18nScript.t("Delay before closing after frame (sec):")
	vb.add_child(lbl)
	
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	
	var sb := SpinBox.new()
	sb.min_value = 0.5
	sb.max_value = 60.0
	sb.step = 0.1
	sb.value = cur_delay
	sb.suffix = I18nScript.t(" sec")
	sb.custom_minimum_size = Vector2(160, 36)
	hb.add_child(sb)
	vb.add_child(hb)

	var lbl_cl := Label.new()
	lbl_cl.text = I18nScript.t("Delay before reopening (sec):")
	vb.add_child(lbl_cl)

	var sb_cl := SpinBox.new()
	sb_cl.min_value = 1.0
	sb_cl.max_value = 60.0
	sb_cl.step = 0.5
	sb_cl.value = cur_close_time
	sb_cl.suffix = I18nScript.t(" sec")
	sb_cl.custom_minimum_size = Vector2(160, 36)
	vb.add_child(sb_cl)
	
	var lbl_a := Label.new()
	lbl_a.text = I18nScript.t("Plasma opacity (%):")
	vb.add_child(lbl_a)
	
	var hb_a := HBoxContainer.new()
	hb_a.add_theme_constant_override("separation", 8)
	
	var sb_a := SpinBox.new()
	sb_a.min_value = 5.0
	sb_a.max_value = 100.0
	sb_a.step = 5.0
	sb_a.value = clampf(round(cur_alpha * 100.0), 5.0, 100.0)
	sb_a.suffix = " %"
	sb_a.custom_minimum_size = Vector2(160, 36)
	sb_a.value_changed.connect(func(v: float):
		_update_live_signal_plasma_alpha(pair_id, v / 100.0)
	)
	hb_a.add_child(sb_a)
	vb.add_child(hb_a)
	
	dlg.add_child(vb)
	
	dlg.confirmed.connect(func():
		var val: float = float(sb.value)
		var cl_val: float = float(sb_cl.value)
		var a_val: float = float(sb_a.value) / 100.0
		_push_undo(I18nScript.t("Signal link #%d settings") % pair_id)
		for o_item in (_data.get("objects", []) as Array):
			if (o_item is Dictionary) and int(o_item.get("sig_id", 0)) == pair_id:
				o_item["sig_delay"] = val
				o_item["sig_close_time"] = cl_val
				o_item["plasma_alpha"] = a_val
				o_item["alpha"] = a_val
		_update_live_signal_plasma_alpha(pair_id, a_val)
		_mark_dirty()
		_say(I18nScript.t("Signal link #%d settings saved") % pair_id)
		dlg.queue_free()
	)
	dlg.canceled.connect(func():
		_update_live_signal_plasma_alpha(pair_id, cur_alpha)
		dlg.queue_free()
	)
	
	add_child(dlg)
	dlg.popup_centered(Vector2i(420, 280))

func _open_airlock_dialog(idx: int, obj: Dictionary) -> void:
	var g_id := int(obj.get("gate_id", obj.get("sig_id", 1)))
	var cur_arm := float(obj.get("airlock_arm_time", 0.5))
	var cur_close := float(obj.get("airlock_close_time", 12.0))

	var dlg := ConfirmationDialog.new()
	dlg.title = I18nScript.t("Airlock #%d") % g_id
	dlg.ok_button_text = I18nScript.t("Apply")
	dlg.cancel_button_text = I18nScript.t("Cancel")

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)

	var lbl_arm := Label.new()
	lbl_arm.text = I18nScript.t("Delay before closing after touch (sec):")
	vb.add_child(lbl_arm)

	var sb_arm := SpinBox.new()
	sb_arm.min_value = 0.1
	sb_arm.max_value = 30.0
	sb_arm.step = 0.1
	sb_arm.value = cur_arm
	sb_arm.suffix = I18nScript.t(" sec")
	sb_arm.custom_minimum_size = Vector2(160, 36)
	vb.add_child(sb_arm)

	var lbl_cl := Label.new()
	lbl_cl.text = I18nScript.t("Time closed (sec):")
	vb.add_child(lbl_cl)

	var sb_cl := SpinBox.new()
	sb_cl.min_value = 1.0
	sb_cl.max_value = 60.0
	sb_cl.step = 0.5
	sb_cl.value = cur_close
	sb_cl.suffix = I18nScript.t(" sec")
	sb_cl.custom_minimum_size = Vector2(160, 36)
	vb.add_child(sb_cl)

	dlg.add_child(vb)

	dlg.confirmed.connect(func():
		var arm_v: float = float(sb_arm.value)
		var cl_v: float = float(sb_cl.value)
		_push_undo(I18nScript.t("Airlock #%d settings") % g_id)
		obj["airlock_arm_time"] = arm_v
		obj["airlock_close_time"] = cl_v
		_mark_dirty()
		_say(I18nScript.t("Airlock #%d settings saved (delay %.1f s, closed %.1f s)") % [g_id, arm_v, cl_v])
		dlg.queue_free()
	)
	dlg.canceled.connect(func():
		dlg.queue_free()
	)

	add_child(dlg)
	dlg.popup_centered(Vector2i(420, 220))

func _open_role_door_dialog(idx: int, obj: Dictionary) -> void:
	var g_id := int(obj.get("door_id", obj.get("sig_id", 1)))
	var ty := str(obj.get("type", "duel_role_door_orange_sq"))
	var default_role := "blue" if ty.contains("_blue_") else "orange"
	var cur_role := str(obj.get("role_door_team", default_role))
	var cur_cd := float(obj.get("role_door_cooldown", 3.0))

	var dlg := ConfirmationDialog.new()
	dlg.title = I18nScript.t("Role door #%d") % g_id
	dlg.ok_button_text = I18nScript.t("Apply")
	dlg.cancel_button_text = I18nScript.t("Cancel")

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)

	var lbl_role := Label.new()
	lbl_role.text = I18nScript.t("Allowed role:")
	vb.add_child(lbl_role)

	var opt_role := OptionButton.new()
	opt_role.add_item(I18nScript.t("Orange (runner)"), 0)
	opt_role.add_item(I18nScript.t("Blue (chaser)"), 1)
	opt_role.select(1 if cur_role == "blue" else 0)
	opt_role.custom_minimum_size = Vector2(240, 36)
	vb.add_child(opt_role)

	var lbl_cd := Label.new()
	lbl_cd.text = I18nScript.t("Close cooldown after pass (sec):")
	vb.add_child(lbl_cd)

	var sb_cd := SpinBox.new()
	sb_cd.min_value = 0.5
	sb_cd.max_value = 60.0
	sb_cd.step = 0.5
	sb_cd.value = cur_cd
	sb_cd.suffix = I18nScript.t(" sec")
	sb_cd.custom_minimum_size = Vector2(160, 36)
	vb.add_child(sb_cd)

	dlg.add_child(vb)

	dlg.confirmed.connect(func():
		var new_role := "blue" if opt_role.selected == 1 else "orange"
		var cd_v: float = float(sb_cd.value)
		_push_undo(I18nScript.t("Role door #%d settings") % g_id)
		obj["role_door_team"] = new_role
		obj["role_door_cooldown"] = cd_v
		var is_circ := ty.ends_with("_circle")
		if new_role == "blue":
			obj["type"] = "duel_role_door_blue_circle" if is_circ else "duel_role_door_blue_sq"
		else:
			obj["type"] = "duel_role_door_orange_circle" if is_circ else "duel_role_door_orange_sq"
		if idx >= 0 and idx < _nodes.size() and _nodes[idx] != null:
			_opt_rebuild(_nodes[idx])
		_mark_dirty()
		var role_ru := I18nScript.t("Blue", &"ed_role_color") if new_role == "blue" else I18nScript.t("Orange", &"ed_role_color")
		_say(I18nScript.t("Role door #%d: %s, cooldown %.1f s") % [g_id, role_ru, cd_v])
		dlg.queue_free()
	)
	dlg.canceled.connect(func():
		dlg.queue_free()
	)

	add_child(dlg)
	dlg.popup_centered(Vector2i(420, 230))

var _duel_zone_panel: PanelContainer = null
var _duel_zone_preview_sphere: MeshInstance3D = null
var _duel_zone_min_preview_sphere: MeshInstance3D = null
var _duel_zone_preview_idx: int = -1

func _close_duel_zone_dialog() -> void:
	if _duel_zone_panel != null and is_instance_valid(_duel_zone_panel):
		_duel_zone_panel.queue_free()
	_duel_zone_panel = null
	if _duel_zone_preview_sphere != null and is_instance_valid(_duel_zone_preview_sphere):
		_duel_zone_preview_sphere.queue_free()
	_duel_zone_preview_sphere = null
	if _duel_zone_min_preview_sphere != null and is_instance_valid(_duel_zone_min_preview_sphere):
		_duel_zone_min_preview_sphere.queue_free()
	_duel_zone_min_preview_sphere = null
	_duel_zone_preview_idx = -1

func _open_duel_zone_dialog(idx: int, obj: Dictionary) -> void:
	_close_duel_zone_dialog()
	_duel_zone_preview_idx = idx
	var cur_r0: float = float(obj.get("duel_zone_r0", 80.0))
	if cur_r0 <= 0.0:
		cur_r0 = 80.0
	cur_r0 = clampf(cur_r0, 15.0, 400.0)
	var cur_r_min: float = clampf(float(obj.get("duel_zone_r_min", 0.0)), 0.0, cur_r0)

	var center_pos := Vector3.ZERO
	if idx >= 0 and idx < _nodes.size() and is_instance_valid(_nodes[idx]) and _nodes[idx] is Node3D:
		center_pos = (_nodes[idx] as Node3D).global_position
	else:
		center_pos = IO.vec3(obj.get("pos"), Vector3.ZERO)

	# Прозрачная белая сфера, чтобы видеть границы стартовой зоны на карте
	var sph := MeshInstance3D.new()
	sph.name = "DuelZonePreviewSphere"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 40
	sm.rings = 24
	sph.mesh = sm
	sph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.14)
	sph.material_override = mat
	sph.position = center_pos
	sph.scale = Vector3.ONE * cur_r0
	add_child(sph)
	_duel_zone_preview_sphere = sph

	# Прозрачная голубая сфера, чтобы видеть границы минимальной зоны на карте
	var sph_min := MeshInstance3D.new()
	sph_min.name = "DuelZoneMinPreviewSphere"
	sph_min.mesh = sm
	sph_min.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat_min := StandardMaterial3D.new()
	mat_min.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_min.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_min.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_min.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat_min.albedo_color = Color(0.25, 0.80, 1.0, 0.22)
	sph_min.material_override = mat_min
	sph_min.position = center_pos
	sph_min.scale = Vector3.ONE * maxf(0.1, cur_r_min)
	sph_min.visible = cur_r_min > 0.0
	add_child(sph_min)
	_duel_zone_min_preview_sphere = sph_min

	# Менюшка справа экрана, чтобы не перекрывать обзор
	var pnl := PanelContainer.new()
	pnl.name = "DuelZoneRadiusPanel"
	_ed_apply_theme(pnl)
	pnl.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 14.0, 12.0, 10.0, 0.96))
	pnl.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	pnl.offset_left = -330
	pnl.offset_right = -16
	pnl.offset_top = -170
	pnl.offset_bottom = 170

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pnl.add_child(vb)

	var title := Label.new()
	title.text = I18nScript.t("Shrinking sphere zone")
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	vb.add_child(title)

	var lbl := Label.new()
	lbl.text = I18nScript.t("Starting radius: %d m") % int(round(cur_r0))
	vb.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = 15.0
	slider.max_value = 400.0
	slider.step = 1.0
	slider.value = cur_r0
	slider.custom_minimum_size = Vector2(280, 24)
	vb.add_child(slider)

	var spin := SpinBox.new()
	spin.min_value = 15.0
	spin.max_value = 400.0
	spin.step = 1.0
	spin.value = cur_r0
	spin.suffix = I18nScript.t(" m")
	vb.add_child(spin)

	var lbl_min := Label.new()
	lbl_min.text = I18nScript.t("Minimum radius: %d m") % int(round(cur_r_min))
	vb.add_child(lbl_min)

	var slider_min := HSlider.new()
	slider_min.min_value = 0.0
	slider_min.max_value = 400.0
	slider_min.step = 1.0
	slider_min.value = cur_r_min
	slider_min.custom_minimum_size = Vector2(280, 24)
	vb.add_child(slider_min)

	var spin_min := SpinBox.new()
	spin_min.min_value = 0.0
	spin_min.max_value = 400.0
	spin_min.step = 1.0
	spin_min.value = cur_r_min
	spin_min.suffix = I18nScript.t(" m")
	vb.add_child(spin_min)

	var syncing := [false]
	var apply_val := func(v: float):
		if syncing[0]:
			return
		syncing[0] = true
		slider.value = v
		spin.value = v
		lbl.text = I18nScript.t("Starting radius: %d m") % int(round(v))
		if _duel_zone_preview_sphere != null and is_instance_valid(_duel_zone_preview_sphere):
			_duel_zone_preview_sphere.scale = Vector3.ONE * v
		if slider_min.value > v:
			slider_min.value = v
			spin_min.value = v
			lbl_min.text = I18nScript.t("Minimum radius: %d m") % int(round(v))
			if _duel_zone_min_preview_sphere != null and is_instance_valid(_duel_zone_min_preview_sphere):
				_duel_zone_min_preview_sphere.visible = v > 0.0
				_duel_zone_min_preview_sphere.scale = Vector3.ONE * maxf(0.1, v)
		syncing[0] = false

	var apply_min_val := func(v_min: float):
		if syncing[0]:
			return
		syncing[0] = true
		var clamped_min: float = clampf(v_min, 0.0, float(slider.value))
		slider_min.value = clamped_min
		spin_min.value = clamped_min
		lbl_min.text = I18nScript.t("Minimum radius: %d m") % int(round(clamped_min))
		if _duel_zone_min_preview_sphere != null and is_instance_valid(_duel_zone_min_preview_sphere):
			_duel_zone_min_preview_sphere.visible = clamped_min > 0.0
			_duel_zone_min_preview_sphere.scale = Vector3.ONE * maxf(0.1, clamped_min)
		syncing[0] = false

	slider.value_changed.connect(apply_val)
	spin.value_changed.connect(apply_val)
	slider_min.value_changed.connect(apply_min_val)
	spin_min.value_changed.connect(apply_min_val)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var btn_ok := Button.new()
	btn_ok.text = I18nScript.t("Apply")
	btn_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_ok.pressed.connect(func():
		var r_val: float = float(slider.value)
		var r_min_val: float = clampf(float(slider_min.value), 0.0, r_val)
		_push_undo(I18nScript.t("Zone starting radius"))
		obj["duel_zone_r0"] = r_val
		obj["duel_zone_r_min"] = r_min_val
		_mark_dirty()
		_sync_bounds_ui()
		_say(I18nScript.t("Shrinking zone: %d m → min. %d m") % [int(round(r_val)), int(round(r_min_val))])
		_close_duel_zone_dialog()
	)
	hb.add_child(btn_ok)

	var btn_cancel := Button.new()
	btn_cancel.text = I18nScript.t("Close")
	btn_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_cancel.pressed.connect(_close_duel_zone_dialog)
	hb.add_child(btn_cancel)
	vb.add_child(hb)

	_ui_layer.add_child(pnl)
	_duel_zone_panel = pnl

var _pipe_wall_dlg: ConfirmationDialog = null

func _open_pipe_wall_dialog(idx: int, obj: Dictionary) -> void:
	if _pipe_wall_dlg != null and is_instance_valid(_pipe_wall_dlg):
		_pipe_wall_dlg.queue_free()
		_pipe_wall_dlg = null
	var had_wall: bool = obj.has("pipe_wall")
	var orig_wall: float = float(obj.get("pipe_wall", IO.PIPE_WALL_DEFAULT))
	var cur_pct: float = clampf(roundf(IO.pipe_wall_of(obj) * 100.0), 3.0, 95.0)
	var dlg := ConfirmationDialog.new()
	_pipe_wall_dlg = dlg
	dlg.title = I18nScript.t("Pipe wall thickness")
	dlg.ok_button_text = I18nScript.t("Apply")
	dlg.cancel_button_text = I18nScript.t("Cancel")
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	var lbl := Label.new()
	lbl.text = I18nScript.t("Wall thickness (% of radius):")
	vb.add_child(lbl)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var sl := HSlider.new()
	sl.min_value = 3.0
	sl.max_value = 95.0
	sl.step = 1.0
	sl.value = cur_pct
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := SpinBox.new()
	sb.min_value = 3.0
	sb.max_value = 95.0
	sb.step = 1.0
	sb.value = cur_pct
	sb.suffix = " %"
	sb.custom_minimum_size = Vector2(110.0, 34.0)
	hb.add_child(sl)
	hb.add_child(sb)
	vb.add_child(hb)
	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", 6)
	vb.add_child(presets)
	var preview_wall := func(pct: float) -> void:
		var objs_arr: Array = _data.get("objects", []) as Array
		if idx < 0 or idx >= objs_arr.size():
			return
		(objs_arr[idx] as Dictionary)["pipe_wall"] = clampf(pct / 100.0, 0.02, 0.95)
		var nd: Node3D = _opt_thaw(idx)
		if nd != null and is_instance_valid(nd):
			_opt_rebuild(nd)
	var syncing: Array = [false]
	var set_pct := func(pct: float) -> void:
		if syncing[0]:
			return
		syncing[0] = true
		var p := clampf(roundf(pct), 3.0, 95.0)
		sl.value = p
		sb.value = p
		syncing[0] = false
		preview_wall.call(p)
	sl.value_changed.connect(func(v: float): set_pct.call(v))
	sb.value_changed.connect(func(v: float): set_pct.call(v))
	for pr in [[I18nScript.t("Thin (5%)"), 5.0], [I18nScript.t("Medium (15%)"), 15.0], [I18nScript.t("Thick (35%)"), 35.0], [I18nScript.t("Narrow (65%)"), 65.0]]:
		var b := Button.new()
		b.text = str(pr[0])
		b.focus_mode = Control.FOCUS_NONE
		var pv: float = float(pr[1])
		b.pressed.connect(func(): set_pct.call(pv))
		presets.add_child(b)
	dlg.add_child(vb)
	dlg.confirmed.connect(func():
		var new_w: float = clampf(float(sb.value) / 100.0, 0.02, 0.95)
		var objs_arr: Array = _data.get("objects", []) as Array
		if idx >= 0 and idx < objs_arr.size():
			var target: Dictionary = objs_arr[idx] as Dictionary
			if had_wall:
				target["pipe_wall"] = orig_wall
			else:
				target.erase("pipe_wall")
			_push_undo(I18nScript.t("Pipe wall thickness"))
			if absf(new_w - IO.PIPE_WALL_DEFAULT) < 0.001:
				target.erase("pipe_wall")
			else:
				target["pipe_wall"] = new_w
			var nd: Node3D = _opt_thaw(idx)
			if nd != null and is_instance_valid(nd):
				_opt_rebuild(nd)
			_mark_dirty()
			_say(I18nScript.t("Pipe wall thickness: %d%%") % roundi(new_w * 100.0))
		if _pipe_wall_dlg == dlg:
			_pipe_wall_dlg = null
		dlg.queue_free()
	)
	dlg.canceled.connect(func():
		var objs_arr: Array = _data.get("objects", []) as Array
		if idx >= 0 and idx < objs_arr.size():
			var target: Dictionary = objs_arr[idx] as Dictionary
			if had_wall:
				target["pipe_wall"] = orig_wall
			else:
				target.erase("pipe_wall")
			var nd: Node3D = _opt_thaw(idx)
			if nd != null and is_instance_valid(nd):
				_opt_rebuild(nd)
		if _pipe_wall_dlg == dlg:
			_pipe_wall_dlg = null
		dlg.queue_free()
	)
	add_child(dlg)
	dlg.popup_centered(Vector2i(430, 190))

func _update_live_signal_plasma_alpha(pair_id: int, a_val: float) -> void:
	for i in range(_nodes.size()):
		if i >= (_data.get("objects", []) as Array).size():
			continue
		var o_item: Dictionary = _data["objects"][i]
		if int(o_item.get("sig_id", 0)) == pair_id:
			var nd: Node = _nodes[i]
			if nd != null and is_instance_valid(nd):
				_apply_plasma_alpha_to_node(nd, a_val)

func _update_live_pattern_plasma_alpha(p_id: int, a_val: float) -> void:
	for i in range(_nodes.size()):
		if i >= (_data.get("objects", []) as Array).size():
			continue
		var o_item: Dictionary = _data["objects"][i]
		if int(o_item.get("pattern_id", o_item.get("sig_id", 0))) == p_id:
			var nd: Node = _nodes[i]
			if nd != null and is_instance_valid(nd):
				_apply_plasma_alpha_to_node(nd, a_val)

func _apply_plasma_alpha_to_node(nd: Node, a_val: float) -> void:
	if nd.has_method("set_plasma_alpha"):
		nd.call("set_plasma_alpha", a_val)
	if nd is MeshInstance3D and nd.material_override is ShaderMaterial:
		(nd.material_override as ShaderMaterial).set_shader_parameter("alpha", a_val)
	for ch in nd.get_children():
		if ch is MeshInstance3D and ch.material_override is ShaderMaterial:
			(ch.material_override as ShaderMaterial).set_shader_parameter("alpha", a_val)

var _pattern_manager_panel: PanelContainer = null
var _cur_detail_pattern_id: int = 0

func _open_pattern_door_manager(target_idx: int = -1, target_obj: Dictionary = {}) -> void:
	if _pattern_manager_panel != null and is_instance_valid(_pattern_manager_panel):
		_pattern_manager_panel.queue_free()
		_pattern_manager_panel = null
		_cur_detail_pattern_id = 0
		
	var target_p_id := -1
	if not target_obj.is_empty():
		target_p_id = int(target_obj.get("pattern_id", target_obj.get("sig_id", -1)))

	_pattern_manager_panel = PanelContainer.new()
	_pattern_manager_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_pattern_manager_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pattern_manager_panel.offset_top = 80.0
	_pattern_manager_panel.offset_right = -12.0
	_pattern_manager_panel.custom_minimum_size = Vector2(360.0, 0.0)
	_ed_apply_theme(_pattern_manager_panel)
	_pattern_manager_panel.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 16.0, 14.0, 10.0, 0.96))
	
	if _ui_layer:
		_ui_layer.add_child(_pattern_manager_panel)
	else:
		add_child(_pattern_manager_panel)
		
	if target_p_id > 0:
		_render_pattern_door_detail(target_p_id)
	else:
		_render_pattern_doors_list()

func _render_pattern_doors_list() -> void:
	if not is_instance_valid(_pattern_manager_panel):
		return
	_cur_detail_pattern_id = 0
	for ch in _pattern_manager_panel.get_children():
		ch.queue_free()
		
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_pattern_manager_panel.add_child(vb)
	
	var title := Label.new()
	title.text = I18nScript.t("PATTERN DOORS")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.25, 0.85, 1.0))
	vb.add_child(title)
	
	var doors := {}
	var frame_counts := {}
	for o_item in (_data.get("objects", []) as Array):
		if not (o_item is Dictionary): continue
		var t: String = str(o_item.get("type", ""))
		var p_id: int = int(o_item.get("pattern_id", o_item.get("sig_id", 0)))
		if p_id <= 0: continue
		if t.begins_with("pattern_door_"):
			doors[p_id] = o_item
		elif t.begins_with("pattern_frame_"):
			frame_counts[p_id] = frame_counts.get(p_id, 0) + 1
			
	if doors.is_empty():
		var lbl_empty := Label.new()
		lbl_empty.text = I18nScript.t("No pattern doors on this map yet.\\nSelect \"Pattern door\" in the build menu.")
		lbl_empty.autowrap_mode = TextServer.AUTOWRAP_WORD
		vb.add_child(lbl_empty)
	else:
		var scroller := ScrollContainer.new()
		scroller.custom_minimum_size = Vector2(0.0, 200.0)
		var list_vb := VBoxContainer.new()
		list_vb.add_theme_constant_override("separation", 6)
		scroller.add_child(list_vb)
		vb.add_child(scroller)
		
		var sorted_ids = doors.keys()
		sorted_ids.sort()
		for p_id in sorted_ids:
			var btn := Button.new()
			var cnt: int = frame_counts.get(p_id, 0)
			btn.text = I18nScript.t("Door #%d (Checkpoints: %d) ▶") % [p_id, cnt]
			UIIcons.set_button_icon(btn, "door", 16)
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.focus_mode = Control.FOCUS_NONE
			btn.pressed.connect(func(): _render_pattern_door_detail(p_id))
			list_vb.add_child(btn)
			
	var btn_close := Button.new()
	btn_close.text = I18nScript.t("Close ✖")
	btn_close.focus_mode = Control.FOCUS_NONE
	btn_close.pressed.connect(func():
		if _pattern_manager_panel:
			_pattern_manager_panel.queue_free()
			_pattern_manager_panel = null
			_cur_detail_pattern_id = 0
	)
	vb.add_child(btn_close)

func _render_pattern_door_detail(p_id: int) -> void:
	if not is_instance_valid(_pattern_manager_panel):
		return
	_cur_detail_pattern_id = p_id
	for ch in _pattern_manager_panel.get_children():
		ch.queue_free()
		
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_pattern_manager_panel.add_child(vb)
	
	var btn_back := Button.new()
	btn_back.text = I18nScript.t("◀ All pattern doors")
	btn_back.focus_mode = Control.FOCUS_NONE
	btn_back.pressed.connect(func():
		_cur_detail_pattern_id = 0
		_render_pattern_doors_list()
	)
	vb.add_child(btn_back)
	
	var title := Label.new()
	title.text = I18nScript.t("Pattern door #%d") % p_id
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.25, 0.85, 1.0))
	vb.add_child(title)
	
	var frames: Array = []
	var door_obj: Dictionary = {}
	for o_item in (_data.get("objects", []) as Array):
		if not (o_item is Dictionary): continue
		var cur_pid: int = int(o_item.get("pattern_id", o_item.get("sig_id", 0)))
		if cur_pid != p_id: continue
		var t: String = str(o_item.get("type", ""))
		if t.begins_with("pattern_door_"):
			door_obj = o_item
		elif t.begins_with("pattern_frame_"):
			frames.append(o_item)
			
	frames.sort_custom(func(a, b): return int(a.get("step_index", 1)) < int(b.get("step_index", 1)))
	
	var scroller := ScrollContainer.new()
	scroller.custom_minimum_size = Vector2(0.0, 180.0)
	var list_vb := VBoxContainer.new()
	list_vb.add_theme_constant_override("separation", 6)
	scroller.add_child(list_vb)
	vb.add_child(scroller)
	
	var are_frames_shown: bool = true
	if not door_obj.is_empty():
		are_frames_shown = bool(door_obj.get("show_frames", true))
	elif not frames.is_empty():
		are_frames_shown = bool((frames[0] as Dictionary).get("show_frames", true))

	var cb_frames := CheckBox.new()
	cb_frames.text = I18nScript.t("Show frames")
	cb_frames.button_pressed = are_frames_shown
	cb_frames.focus_mode = Control.FOCUS_NONE

	var row_items: Array[Dictionary] = []
	var refresh_rows_ui := func() -> void:
		var door_shown: bool = cb_frames.button_pressed
		for item in row_items:
			var fr_d: Dictionary = item["fr"] as Dictionary
			var step_n: int = int(item["step"])
			var lbl_n: Label = item["lbl"] as Label
			var btn_v: Button = item["btn_vis"] as Button
			var icon_n: Control = item["icon"] as Control
			var is_fr_hid: bool = bool(fr_d.get("frame_hidden", false))
			var eff_vis: bool = door_shown and not is_fr_hid
			icon_n.set("kind", "eye_off" if (is_fr_hid or not door_shown) else "eye")
			icon_n.queue_redraw()
			btn_v.disabled = not door_shown
			if not door_shown:
				btn_v.tooltip_text = I18nScript.t("All frames are hidden (enable \"Show frames\" below)")
				btn_v.modulate = Color(0.65, 0.7, 0.78, 0.55)
			elif is_fr_hid:
				btn_v.tooltip_text = I18nScript.t("Show step %d") % step_n
				btn_v.modulate = Color(1.0, 0.65, 0.35, 0.95)
			else:
				btn_v.tooltip_text = I18nScript.t("Hide step %d") % step_n
				btn_v.modulate = Color(1.0, 1.0, 1.0, 1.0)
			lbl_n.modulate = Color(1.0, 1.0, 1.0, 1.0) if eff_vis else Color(0.6, 0.66, 0.75, 0.65)

	for fr in frames:
		var step: int = int(fr.get("step_index", 1))
		var fr_type: String = str(fr.get("type", "pattern_frame_sq"))
		var row := HBoxContainer.new()
		row.add_child(UIIcons.make_icon_rect("circle_outline" if fr_type == "pattern_frame_circle" else "square_outline", 14, UITokens.ACCENT_PRIMARY))
		var lbl := Label.new()
		lbl.text = I18nScript.t("Step %d") % step
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		
		var btn_cam := Button.new()
		btn_cam.text = I18nScript.t("Find")
		UIIcons.set_button_icon(btn_cam, "eye", 14)
		btn_cam.focus_mode = Control.FOCUS_NONE
		btn_cam.pressed.connect(func():
			var p_arr = fr.get("pos")
			if p_arr is Array and p_arr.size() >= 3:
				var target := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
				_cam.position = target + Vector3(0.0, 2.0, 5.0)
				_cam.look_at(target)
		)
		row.add_child(btn_cam)

		var btn_vis := Button.new()
		btn_vis.custom_minimum_size = Vector2(32.0, 28.0)
		btn_vis.focus_mode = Control.FOCUS_NONE
		var vis_icon: Control = ToolIconScript.new("eye_off" if (bool(fr.get("frame_hidden", false)) or not are_frames_shown) else "eye")
		btn_vis.add_child(vis_icon)
		btn_vis.pressed.connect(func():
			var new_hidden: bool = not bool(fr.get("frame_hidden", false))
			_push_undo(I18nScript.t("%s step %d of door #%d") % [I18nScript.t("Hide", &"ed_undo_vis") if new_hidden else I18nScript.t("Show", &"ed_undo_vis"), step, p_id])
			if new_hidden:
				fr["frame_hidden"] = true
			else:
				fr.erase("frame_hidden")
			_update_pattern_frames_visibility(p_id)
			_mark_dirty()
			refresh_rows_ui.call()
		)
		row.add_child(btn_vis)
		row_items.append({
			"fr": fr,
			"step": step,
			"lbl": lbl,
			"btn_vis": btn_vis,
			"icon": vis_icon
		})
		
		var btn_del := Button.new()
		btn_del.text = ""
		UIIcons.set_button_icon(btn_del, "trash", 14)
		btn_del.tooltip_text = I18nScript.t("Delete step %d") % step
		btn_del.focus_mode = Control.FOCUS_NONE
		btn_del.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
		btn_del.pressed.connect(func():
			_delete_pattern_step(p_id, fr)
		)
		row.add_child(btn_del)
		
		list_vb.add_child(row)

	refresh_rows_ui.call()
		
	var hb_add := HBoxContainer.new()
	hb_add.add_theme_constant_override("separation", 6)
	
	var btn_add_sq := Button.new()
	btn_add_sq.text = I18nScript.t("Add square")
	UIIcons.set_button_icon(btn_add_sq, "plus", 14)
	btn_add_sq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_add_sq.focus_mode = Control.FOCUS_NONE
	btn_add_sq.pressed.connect(func():
		_add_pattern_frame_to_door(p_id, "pattern_frame_sq")
	)
	hb_add.add_child(btn_add_sq)
	
	var btn_add_circle := Button.new()
	btn_add_circle.text = I18nScript.t("Add circle")
	UIIcons.set_button_icon(btn_add_circle, "plus", 14)
	btn_add_circle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_add_circle.focus_mode = Control.FOCUS_NONE
	btn_add_circle.pressed.connect(func():
		_add_pattern_frame_to_door(p_id, "pattern_frame_circle")
	)
	hb_add.add_child(btn_add_circle)
	
	vb.add_child(hb_add)
	
	var hb_time := HBoxContainer.new()
	var lbl_t := Label.new()
	lbl_t.text = I18nScript.t("Timeout (sec):")
	hb_time.add_child(lbl_t)
	var sb_time := SpinBox.new()
	sb_time.min_value = 2.0
	sb_time.max_value = 30.0
	sb_time.step = 0.5
	sb_time.value = float(door_obj.get("sig_delay", door_obj.get("pattern_timeout", 12.0)))
	sb_time.value_changed.connect(func(v: float):
		_push_undo(I18nScript.t("Door #%d timeout: %.1f s") % [p_id, v])
		for o_item in (_data.get("objects", []) as Array):
			if (o_item is Dictionary) and int(o_item.get("pattern_id", o_item.get("sig_id", 0))) == p_id:
				o_item["sig_delay"] = v
				o_item["pattern_timeout"] = v
		_mark_dirty()
	)
	hb_time.add_child(sb_time)
	vb.add_child(hb_time)

	var hb_open := HBoxContainer.new()
	var lbl_op := Label.new()
	lbl_op.text = I18nScript.t("Time until close (sec):")
	hb_open.add_child(lbl_op)
	var sb_open := SpinBox.new()
	sb_open.min_value = 0.5
	sb_open.max_value = 60.0
	sb_open.step = 0.5
	sb_open.tooltip_text = I18nScript.t("How many seconds the door stays open after passing all frames")
	sb_open.value = float(door_obj.get("open_duration", door_obj.get("pattern_open_duration", 7.0)))
	sb_open.value_changed.connect(func(v: float):
		_push_undo(I18nScript.t("Door #%d close delay: %.1f s") % [p_id, v])
		for o_item in (_data.get("objects", []) as Array):
			if (o_item is Dictionary) and int(o_item.get("pattern_id", o_item.get("sig_id", 0))) == p_id:
				o_item["open_duration"] = v
				o_item["pattern_open_duration"] = v
		_mark_dirty()
	)
	hb_open.add_child(sb_open)
	vb.add_child(hb_open)

	var cur_p_alpha: float = 0.4
	if not door_obj.is_empty():
		cur_p_alpha = float(door_obj.get("plasma_alpha", door_obj.get("alpha", 0.4)))
	elif not frames.is_empty():
		cur_p_alpha = float((frames[0] as Dictionary).get("plasma_alpha", (frames[0] as Dictionary).get("alpha", 0.4)))

	var hb_alpha := HBoxContainer.new()
	var lbl_pa := Label.new()
	lbl_pa.text = I18nScript.t("Plasma opacity:")
	hb_alpha.add_child(lbl_pa)
	var sb_alpha := SpinBox.new()
	sb_alpha.min_value = 5.0
	sb_alpha.max_value = 100.0
	sb_alpha.step = 5.0
	sb_alpha.suffix = " %"
	sb_alpha.value = clampf(round(cur_p_alpha * 100.0), 5.0, 100.0)
	sb_alpha.value_changed.connect(func(v: float):
		var a_val: float = v / 100.0
		_push_undo(I18nScript.t("Plasma opacity #%d: %d%%") % [p_id, int(v)])
		for o_item in (_data.get("objects", []) as Array):
			if (o_item is Dictionary) and int(o_item.get("pattern_id", o_item.get("sig_id", 0))) == p_id:
				o_item["plasma_alpha"] = a_val
				o_item["alpha"] = a_val
		_update_live_pattern_plasma_alpha(p_id, a_val)
		_mark_dirty()
	)
	hb_alpha.add_child(sb_alpha)
	vb.add_child(hb_alpha)

	var is_line_shown: bool = true
	if not door_obj.is_empty():
		is_line_shown = bool(door_obj.get("show_line", true))
	elif not frames.is_empty():
		is_line_shown = bool((frames[0] as Dictionary).get("show_line", true))

	var cb_line := CheckBox.new()
	cb_line.text = I18nScript.t("Show connecting line")
	cb_line.button_pressed = is_line_shown
	cb_line.focus_mode = Control.FOCUS_NONE
	cb_line.toggled.connect(func(v: bool):
		_push_undo(I18nScript.t("Door #%d line visibility: %s") % [p_id, I18nScript.t("On", &"ed_toggle") if v else I18nScript.t("Off", &"ed_toggle")])
		for o_item in (_data.get("objects", []) as Array):
			if (o_item is Dictionary) and int(o_item.get("pattern_id", o_item.get("sig_id", 0))) == p_id:
				o_item["show_line"] = v
		_update_door_lines()
		_mark_dirty()
	)
	vb.add_child(cb_line)

	cb_frames.toggled.connect(func(v: bool):
		_push_undo(I18nScript.t("Door #%d frames visibility: %s") % [p_id, I18nScript.t("On", &"ed_toggle") if v else I18nScript.t("Off", &"ed_toggle")])
		for o_item in (_data.get("objects", []) as Array):
			if (o_item is Dictionary) and int(o_item.get("pattern_id", o_item.get("sig_id", 0))) == p_id:
				o_item["show_frames"] = v
		_update_pattern_frames_visibility(p_id)
		_mark_dirty()
		refresh_rows_ui.call()
	)
	vb.add_child(cb_frames)
	
	var btn_close := Button.new()
	btn_close.text = I18nScript.t("Close ✖")
	btn_close.focus_mode = Control.FOCUS_NONE
	btn_close.pressed.connect(func():
		if _pattern_manager_panel:
			_pattern_manager_panel.queue_free()
			_pattern_manager_panel = null
			_cur_detail_pattern_id = 0
	)
	vb.add_child(btn_close)

func _add_pattern_frame_to_door(p_id: int, frame_type: String) -> void:
	var next_step := _get_next_pattern_step(p_id)
	var spawn_p := Vector3.ZERO
	if _cam != null and is_instance_valid(_cam) and get_viewport() != null:
		spawn_p = _cam.position + _cam.project_ray_normal(get_viewport().get_mouse_position()) * 4.0
	var inherited_alpha: float = 0.4
	var inherited_show_line: bool = true
	var inherited_show_frames: bool = true
	for o_item in (_data.get("objects", []) as Array):
		if (o_item is Dictionary) and int(o_item.get("pattern_id", o_item.get("sig_id", 0))) == p_id:
			if o_item.has("plasma_alpha") or o_item.has("alpha"):
				inherited_alpha = float(o_item.get("plasma_alpha", o_item.get("alpha", 0.4)))
			if o_item.has("show_line"):
				inherited_show_line = bool(o_item.get("show_line", true))
			if o_item.has("show_frames"):
				inherited_show_frames = bool(o_item.get("show_frames", true))
			if str(o_item.get("type", "")).begins_with("pattern_door_"):
				break

	var new_f := {
		"type": frame_type,
		"pos": [spawn_p.x, spawn_p.y, spawn_p.z],
		"rot": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0],
		"color": [0.15, 0.75, 1.0, 1.0],
		"pattern_id": p_id,
		"sig_id": p_id,
		"step_index": next_step,
		"sig_delay": 6.0,
		"plasma_alpha": inherited_alpha,
		"alpha": inherited_alpha,
		"show_line": inherited_show_line,
		"show_frames": inherited_show_frames
	}
	var shape_name: String = I18nScript.t("circle", &"ed_shape") if frame_type == "pattern_frame_circle" else I18nScript.t("square", &"ed_shape")
	_push_undo(I18nScript.t("Add Checkpoint %d (%s) to door #%d") % [next_step, shape_name, p_id])
	(_data["objects"] as Array).append(new_f)
	_spawn_node(new_f)
	IO.opt2_bump(new_f, _data.get("parts", {}))
	_mark_dirty()
	_say(I18nScript.t("Added Checkpoint %d (%s) for door #%d") % [next_step, shape_name, p_id])
	_render_pattern_door_detail(p_id)

func _delete_pattern_step(p_id: int, fr: Dictionary) -> void:
	var objs: Array = _data.get("objects", []) as Array
	var idx := objs.find(fr)
	if idx < 0:
		return
	var step: int = int(fr.get("step_index", 1))
	_push_undo(I18nScript.t("Delete step %d of door #%d") % [step, p_id])
	_remove_at(idx)
	_say(I18nScript.t("Step %d deleted. Checkpoints renumbered") % step)

func _renumber_pattern_steps(p_id: int) -> void:
	var frames: Array = []
	var objs: Array = _data.get("objects", []) as Array
	for i in range(objs.size()):
		var o = objs[i]
		if not (o is Dictionary): continue
		var cur_pid: int = int(o.get("pattern_id", o.get("sig_id", 0)))
		if cur_pid != p_id: continue
		var ty: String = str(o.get("type", ""))
		if ty.begins_with("pattern_frame_"):
			frames.append({
				"idx": i,
				"obj": o,
				"old_step": int(o.get("step_index", 1))
			})
	
	frames.sort_custom(func(a, b): return a["old_step"] < b["old_step"])
	
	var changed := false
	for new_idx in range(frames.size()):
		var new_step: int = new_idx + 1
		var f_data: Dictionary = frames[new_idx]
		var obj: Dictionary = f_data["obj"]
		if int(obj.get("step_index", 1)) != new_step:
			obj["step_index"] = new_step
			changed = true
			
		var i: int = int(f_data["idx"])
		if i < _nodes.size():
			var n = _nodes[i]
			if is_instance_valid(n):
				var has_label: bool = (new_step == 1)
				var txt: String = ("№%d" % p_id) if has_label else ""
				for ch in n.get_children():
					if ch is Label3D:
						ch.text = txt
						ch.visible = has_label
	
	if changed:
		_mark_dirty()
		_update_door_lines()

func _sync_pattern_panel_after_undo() -> void:
	if not is_instance_valid(_pattern_manager_panel) or not _pattern_manager_panel.is_visible_in_tree():
		return
	if _cur_detail_pattern_id > 0:
		_sync_pattern_panel(_cur_detail_pattern_id)
	else:
		_render_pattern_doors_list()

func _sync_pattern_panel(p_id: int) -> void:
	if not is_instance_valid(_pattern_manager_panel) or not _pattern_manager_panel.is_visible_in_tree():
		return
	if _cur_detail_pattern_id == p_id:
		var door_exists := false
		for o in (_data.get("objects", []) as Array):
			if (o is Dictionary) and int(o.get("pattern_id", o.get("sig_id", 0))) == p_id and str(o.get("type", "")).begins_with("pattern_door_"):
				door_exists = true
				break
		if door_exists:
			_render_pattern_door_detail(p_id)
		else:
			_render_pattern_doors_list()
	elif _cur_detail_pattern_id == 0:
		_render_pattern_doors_list()

func _remove_at(idx: int) -> void:
	var p_id_to_renumber := -1
	var objs: Array = _data.get("objects", []) as Array
	if idx >= 0 and idx < objs.size():
		var o = objs[idx]
		if o is Dictionary:
			var ty := str(o.get("type", ""))
			if ty.begins_with("pattern_frame_") or ty.begins_with("pattern_door_"):
				p_id_to_renumber = int(o.get("pattern_id", o.get("sig_id", 0)))
			
	super(idx)
	
	if p_id_to_renumber > 0:
		_renumber_pattern_steps(p_id_to_renumber)
		_sync_pattern_panel(p_id_to_renumber)

func _remove_many(idxs: Array) -> void:
	var p_ids_to_renumber: Dictionary = {}
	var objs: Array = _data.get("objects", []) as Array
	for idx in idxs:
		var k: int = int(idx)
		if k >= 0 and k < objs.size():
			var o = objs[k]
			if o is Dictionary:
				var ty := str(o.get("type", ""))
				if ty.begins_with("pattern_frame_") or ty.begins_with("pattern_door_"):
					var p_id: int = int(o.get("pattern_id", o.get("sig_id", 0)))
					if p_id > 0:
						p_ids_to_renumber[p_id] = true
					
	super(idxs)
	
	for p_id in p_ids_to_renumber.keys():
		_renumber_pattern_steps(int(p_id))
		_sync_pattern_panel(int(p_id))

func _mouse_button(event: InputEventMouseButton) -> void:
	var bi: int = event.button_index
	if _ui_mode == UI.LAYERS or _tool == TOOL.BRUSH or _sel_type == "text":
		get_viewport().gui_release_focus()
	if bi == MOUSE_BUTTON_WHEEL_UP or bi == MOUSE_BUTTON_WHEEL_DOWN:
		var up := bi == MOUSE_BUTTON_WHEEL_UP
		if _tool == TOOL.BUILD:
			_scale_step(1.1 if up else 1.0 / 1.1, event.alt_pressed)
		elif _tool == TOOL.PLASTIC:
			_pl_wheel(up)
		elif _tool == TOOL.DELETE and _hole_mode:
			_hole_wheel(up)
		elif _bs_drag == 6:
			_bs_depth_step(0.5 if up else -0.5)
		elif _df_drag:
			_df_wheel(up)
		elif _drag_axis == 3:
			_drag_depth = clampf(_drag_depth + (0.5 if up else -0.5), -60.0, 60.0)
			_drag_update()
		return
	if bi == MOUSE_BUTTON_LEFT:
		if _tool == TOOL.RULER:
			if event.ctrl_pressed:
				_toggle_select()
				_ruler_last_sel_sig = _sel_sig()
				_ruler_measure_selection()
				return
			_ruler_click(event.shift_pressed)
			return
		if event.double_click:
			var s_idx: int = _opt2_ray_resolve()
			if s_idx < 0 and not _selected.is_empty():
				s_idx = _node_idx.get(_selected[0], -1)
			if s_idx >= 0 and s_idx < (_data.get("objects", []) as Array).size():
				var obj: Dictionary = (_data["objects"] as Array)[s_idx]
				var ty: String = str(obj.get("type", ""))
				if ty.begins_with("gate_"):
					_open_airlock_dialog(s_idx, obj)
					return
				elif ty.begins_with("sig_"):
					_open_sig_delay_dialog(s_idx, obj)
					return
				elif ty.begins_with("pattern_"):
					_open_pattern_door_manager(s_idx, obj)
					return
				elif ty == "pipe":
					_open_pipe_wall_dialog(s_idx, obj)
					return
				elif ty == "duel_zone_box":
					_open_duel_zone_dialog(s_idx, obj)
					return
				elif ty.begins_with("duel_role_door_"):
					_open_role_door_dialog(s_idx, obj)
					return
		if _bs_on:
			_bs_press()
			return
		if _tool == TOOL.BUILD:
			if Input.is_key_pressed(KEY_CTRL):
				_toggle_select()
			else:
				_place()
		elif _tool == TOOL.BRUSH:
			_paint_drag = true
			_paint_pushed = false
			_paint_last = null
			_paint_step()
		elif _tool == TOOL.PLASTIC:
			if Input.is_key_pressed(KEY_CTRL):
				_toggle_select()
			else:
				_pl_press(MOUSE_BUTTON_LEFT)
		elif _tool == TOOL.DELETE:
			if _cut_mode:
				_move_click()
			elif _hole_mode:
				_hole_click()
			else:
				_del_pushed = false
				_del_pick(Input.is_key_pressed(KEY_CTRL))
		else:
			_move_click()
	elif bi == MOUSE_BUTTON_MIDDLE:
		_clear_sel()

# ==============================================================================
# Инструмент «Замер времени: Спринт А → Б»
# ==============================================================================

func _sync_sprint_markers_visibility() -> void:
	var sprint_active: bool = (_tool == TOOL.SPRINT) or _is_sprint_selected()
	if is_instance_valid(_sprint_marker_a):
		_sprint_marker_a.visible = sprint_active and not _flying and not _sprint_flying
	if is_instance_valid(_sprint_marker_b):
		_sprint_marker_b.visible = _sprint_flying or (sprint_active and not _flying)
	if is_instance_valid(_sprint_path_line):
		var has_path: bool = _sprint_path_line.mesh != null
		_sprint_path_line.visible = has_path and sprint_active and not _flying and not _sprint_flying

func _ensure_sprint_markers() -> void:
	if _sprint_marker_a == null or not is_instance_valid(_sprint_marker_a):
		_sprint_marker_a = Area3D.new()
		_sprint_marker_a.name = "SprintMarkerA"
		_sprint_marker_a.collision_layer = 1
		_sprint_marker_a.input_ray_pickable = true
		_sprint_marker_a.set_meta("match_entity", "sprint_start")

		var mi_a := MeshInstance3D.new()
		var sp_m_a := SphereMesh.new()
		sp_m_a.radius = 0.25
		sp_m_a.height = 0.5
		mi_a.mesh = sp_m_a
		var mat_a := StandardMaterial3D.new()
		mat_a.albedo_color = Color(0.1, 0.95, 0.2, 0.45)
		mat_a.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat_a.cull_mode = BaseMaterial3D.CULL_BACK # Кулинг задних граней: изнутри сферы ничего не видно
		mat_a.emission_enabled = true
		mat_a.emission = Color(0.1, 0.95, 0.2)
		mat_a.emission_energy_multiplier = 1.8
		mi_a.material_override = mat_a
		_sprint_marker_a.add_child(mi_a)

		var col_a := CollisionShape3D.new()
		var col_sp_a := SphereShape3D.new()
		col_sp_a.radius = 0.35
		col_a.shape = col_sp_a
		_sprint_marker_a.add_child(col_a)

		# 3D-стрелка направления старта (смотрит вдоль -Z, туда же куда камера/дрон)
		var arrow_mat := StandardMaterial3D.new()
		arrow_mat.albedo_color = Color(0.2, 1.0, 0.35, 1.0)
		arrow_mat.emission_enabled = true
		arrow_mat.emission = Color(0.15, 1.0, 0.3)
		arrow_mat.emission_energy_multiplier = 1.6

		var shaft_mi := MeshInstance3D.new()
		shaft_mi.name = "StartArrowShaft"
		var shaft_m := CylinderMesh.new()
		shaft_m.top_radius = 0.035
		shaft_m.bottom_radius = 0.035
		shaft_m.height = 0.55
		shaft_mi.mesh = shaft_m
		shaft_mi.material_override = arrow_mat
		shaft_mi.position = Vector3(0.0, 0.0, -0.525)
		shaft_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_sprint_marker_a.add_child(shaft_mi)

		var tip_mi := MeshInstance3D.new()
		tip_mi.name = "StartArrowTip"
		var tip_m := CylinderMesh.new()
		tip_m.top_radius = 0.0
		tip_m.bottom_radius = 0.1
		tip_m.height = 0.25
		tip_mi.mesh = tip_m
		tip_mi.material_override = arrow_mat
		tip_mi.position = Vector3(0.0, 0.0, -0.925)
		tip_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_sprint_marker_a.add_child(tip_mi)

		add_child(_sprint_marker_a)

	if _sprint_marker_b == null or not is_instance_valid(_sprint_marker_b):
		_sprint_marker_b = Area3D.new()
		_sprint_marker_b.name = "SprintMarkerB"
		_sprint_marker_b.collision_layer = 1 | 2
		_sprint_marker_b.collision_mask = 2 # Drones
		_sprint_marker_b.input_ray_pickable = true
		_sprint_marker_b.set_meta("match_entity", "sprint_finish")

		var mi_b := MeshInstance3D.new()
		_sprint_marker_b.add_child(mi_b)

		var col_b := CollisionShape3D.new()
		_sprint_marker_b.add_child(col_b)

		_sprint_marker_b.body_entered.connect(_on_sprint_finish_entered)
		add_child(_sprint_marker_b)

	_sprint_marker_a.position = _sprint_pos_a
	_sprint_marker_a.rotation = Vector3(0.0, _sprint_get_start_yaw(), 0.0)
	_sprint_rebuild_finish_marker()
	_sync_sprint_markers_visibility()

func _sprint_rebuild_finish_marker() -> void:
	if not is_instance_valid(_sprint_marker_b):
		return
	_sprint_marker_b.scale = Vector3.ONE
	_sprint_marker_b.position = _sprint_pos_b
	_sprint_marker_b.rotation_degrees = _sprint_rot_b

	var mi: MeshInstance3D = null
	var col: CollisionShape3D = null
	for ch in _sprint_marker_b.get_children():
		if ch is MeshInstance3D:
			mi = ch as MeshInstance3D
		elif ch is CollisionShape3D:
			col = ch as CollisionShape3D

	if mi == null:
		mi = MeshInstance3D.new()
		_sprint_marker_b.add_child(mi)
	if col == null:
		col = CollisionShape3D.new()
		_sprint_marker_b.add_child(col)

	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sprint_finish.gdshader")
	mi.material_override = mat

	var sz := Vector3(
		maxf(_sprint_scale_b.x, 0.3),
		maxf(_sprint_scale_b.y, 0.3),
		maxf(_sprint_scale_b.z, 0.3)
	)
	_sprint_scale_b = sz

	if _sprint_shape_b == "sphere":
		var sm := SphereMesh.new()
		sm.radius = 0.5 * maxf(sz.x, sz.z)
		sm.height = sz.y
		mi.mesh = sm
		var ss := SphereShape3D.new()
		ss.radius = 0.5 * maxf(sz.x, maxf(sz.y, sz.z))
		col.shape = ss
	else:
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		var bs := BoxShape3D.new()
		bs.size = sz
		col.shape = bs

func _sprint_update_finish_live(sc: Vector3) -> void:
	if not is_instance_valid(_sprint_marker_b):
		return
	_sprint_marker_b.scale = Vector3.ONE
	var sz := Vector3(maxf(sc.x, 0.3), maxf(sc.y, 0.3), maxf(sc.z, 0.3))
	var mi: MeshInstance3D = null
	var col: CollisionShape3D = null
	for ch in _sprint_marker_b.get_children():
		if ch is MeshInstance3D:
			mi = ch as MeshInstance3D
		elif ch is CollisionShape3D:
			col = ch as CollisionShape3D
	if mi != null and mi.mesh != null:
		mi.scale = Vector3.ONE
		if mi.mesh is BoxMesh:
			(mi.mesh as BoxMesh).size = sz
		elif mi.mesh is SphereMesh:
			var sm := mi.mesh as SphereMesh
			sm.radius = 0.5 * maxf(sz.x, sz.z)
			sm.height = sz.y
	if col != null:
		col.scale = Vector3.ONE
		if _sprint_shape_b == "sphere":
			if not (col.shape is SphereShape3D):
				var ss := SphereShape3D.new()
				ss.radius = 0.5 * maxf(sz.x, maxf(sz.y, sz.z))
				col.shape = ss
			else:
				(col.shape as SphereShape3D).radius = 0.5 * maxf(sz.x, maxf(sz.y, sz.z))
		else:
			if not (col.shape is BoxShape3D):
				var bs := BoxShape3D.new()
				bs.size = sz
				col.shape = bs
			else:
				(col.shape as BoxShape3D).size = sz

func _sprint_set_finish_shape(new_shape: String) -> void:
	if new_shape != "box" and new_shape != "sphere":
		new_shape = "box"
	_sprint_shape_b = new_shape
	_sprint_rebuild_finish_marker()
	_sprint_save_current_run()
	_sprint_update_right_panel()
	_say(I18nScript.t("Finish shape changed: %s") % (I18nScript.t("Box / Cube") if new_shape == "box" else I18nScript.t("Ball / Sphere")))

func _sprint_set_time_scale(new_scale: float) -> void:
	_sprint_time_scale = clampf(new_scale, 0.1, 1.0)
	if _sprint_flying:
		Engine.time_scale = _sprint_time_scale
	if is_instance_valid(_sprint_speed_lbl):
		if _sprint_time_scale >= 0.98:
			_sprint_speed_lbl.text = I18nScript.t("100% (1.0x — Normal)")
			_sprint_speed_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		else:
			var slow_mult := 1.0 / _sprint_time_scale
			_sprint_speed_lbl.text = I18nScript.t("%d%% (%.2fx — %.1fx slower)") % [int(round(_sprint_time_scale * 100.0)), _sprint_time_scale, slow_mult]
			_sprint_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	if is_instance_valid(_sprint_speed_slider) and not is_equal_approx(_sprint_speed_slider.value, _sprint_time_scale):
		_sprint_speed_slider.value = _sprint_time_scale
	if is_instance_valid(_sprint_hud_speed_lbl):
		if _sprint_time_scale >= 0.98:
			_sprint_hud_speed_lbl.text = I18nScript.t("Speed: 100% (Normal)")
			_sprint_hud_speed_lbl.modulate = Color(0.3, 1.0, 0.5)
		else:
			var slow_mult := 1.0 / _sprint_time_scale
			_sprint_hud_speed_lbl.text = I18nScript.t("Speed: %d%% (%.1fx slow-mo)") % [int(round(_sprint_time_scale * 100.0)), slow_mult]
			_sprint_hud_speed_lbl.modulate = Color(1.0, 0.85, 0.3)
	_sprint_save_current_run()

func _sprint_show_attempt_path(attempt_idx: int) -> void:
	if _sprint_selected_attempt == attempt_idx:
		attempt_idx = -1

	_sprint_selected_attempt = attempt_idx
	_sprint_shown_path.clear()

	if attempt_idx >= 0 and attempt_idx < _sprint_attempts.size():
		var att = _sprint_attempts[attempt_idx]
		if att is Dictionary and att.has("path") and (att["path"] as Array).size() >= 2:
			for p in att["path"]:
				if p is Vector3:
					_sprint_shown_path.append(p)
				elif p is Array and p.size() >= 3:
					_sprint_shown_path.append(Vector3(p[0], p[1], p[2]))
			_sprint_update_path_line()
			_sprint_update_right_panel()
			_say(I18nScript.t("Attempt #%d trajectory") % (attempt_idx + 1), 1.5)
			return
		elif att is Dictionary and bool(att.get("record", false)) and not _sprint_best_path.is_empty():
			_sprint_shown_path = _sprint_best_path.duplicate()
			_sprint_update_path_line()
			_sprint_update_right_panel()
			_say(I18nScript.t("Attempt #%d trajectory (best)") % (attempt_idx + 1), 1.5)
			return
		else:
			_say(I18nScript.t("This attempt has no saved trajectory"), 2.0)
			_sprint_shown_path = _sprint_best_path.duplicate()
			_sprint_update_path_line()
			_sprint_update_right_panel()
			return

	_sprint_selected_attempt = -1
	_sprint_shown_path = _sprint_best_path.duplicate()
	_sprint_update_path_line()
	_sprint_update_right_panel()
	_say(I18nScript.t("Showing best trajectory"), 1.5)

func _sprint_get_start_yaw() -> float:
	if _sprint_has_yaw_a:
		return _sprint_yaw_a
	var dir := _sprint_pos_b - _sprint_pos_a
	if dir.length_squared() < 0.0001:
		return _yaw
	return atan2(-dir.x, -dir.z)

func _sprint_load_current_run() -> void:
	if not (_data.get("sprints") is Array) or _data["sprints"].is_empty():
		return
	if _sprint_cur_idx < 0 or _sprint_cur_idx >= _data["sprints"].size():
		_sprint_cur_idx = 0
	_sprint_selected_attempt = -1
	_sprint_shown_path.clear()
	var run: Dictionary = _data["sprints"][_sprint_cur_idx]
	_sprint_pos_a = IO.vec3(run.get("pos_a"), Vector3(0.0, 2.0, -15.0))
	_sprint_pos_b = IO.vec3(run.get("pos_b"), Vector3(0.0, 5.0, 15.0))
	if run.has("yaw_a") and run["yaw_a"] != null:
		_sprint_yaw_a = float(run["yaw_a"])
		_sprint_has_yaw_a = true
	else:
		_sprint_has_yaw_a = false
		_sprint_yaw_a = _sprint_get_start_yaw()
	_sprint_scale_b = IO.vec3(run.get("scale_b"), Vector3(2.5, 2.5, 2.5))
	_sprint_rot_b = IO.vec3(run.get("rot_b"), Vector3.ZERO)
	_sprint_shape_b = str(run.get("finish_shape", "box"))
	_sprint_best_time = float(run.get("best_time", -1.0))
	_sprint_attempts = (run.get("attempts", []) as Array).duplicate(true)
	_sprint_time_scale = clampf(float(run.get("time_scale", 1.0)), 0.1, 1.0)
	if is_instance_valid(_sprint_speed_lbl):
		if _sprint_time_scale >= 0.98:
			_sprint_speed_lbl.text = I18nScript.t("100% (1.0x — Normal)")
			_sprint_speed_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		else:
			var slow_mult := 1.0 / _sprint_time_scale
			_sprint_speed_lbl.text = I18nScript.t("%d%% (%.2fx — %.1fx slower)") % [int(round(_sprint_time_scale * 100.0)), _sprint_time_scale, slow_mult]
			_sprint_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	if is_instance_valid(_sprint_speed_slider):
		_sprint_speed_slider.value = _sprint_time_scale
	var raw_bp = run.get("best_path", [])
	_sprint_best_path.clear()
	if _sprint_best_time > 0.0:
		var best_att_path: Array = []
		var best_att_t: float = INF
		for att in _sprint_attempts:
			if att is Dictionary and att.has("path") and (att["path"] as Array).size() >= 2:
				var at_t: float = float(att.get("time", -1.0))
				if at_t > 0.0 and at_t < best_att_t:
					best_att_t = at_t
					best_att_path = att["path"]
		var src_bp: Array = best_att_path if not best_att_path.is_empty() else (raw_bp if raw_bp is Array else [])
		for p in src_bp:
			if p is Array and p.size() >= 3:
				_sprint_best_path.append(Vector3(p[0], p[1], p[2]))
			elif p is Vector3:
				_sprint_best_path.append(p)
	_sprint_shown_path = _sprint_best_path.duplicate()
	_sprint_update_path_line()
	if is_instance_valid(_sprint_marker_a):
		_sprint_marker_a.position = _sprint_pos_a
		_sprint_marker_a.rotation = Vector3(0.0, _sprint_get_start_yaw(), 0.0)
	_sprint_rebuild_finish_marker()
	_update_sprint_tab_ui()
	_sync_sprint_markers_visibility()

func _sprint_save_current_run() -> void:
	if not (_data.get("sprints") is Array):
		_data["sprints"] = []
	if _sprint_cur_idx < 0 or _sprint_cur_idx >= _data["sprints"].size():
		return
	var run: Dictionary = _data["sprints"][_sprint_cur_idx]
	run["pos_a"] = [_sprint_pos_a.x, _sprint_pos_a.y, _sprint_pos_a.z]
	if _sprint_has_yaw_a:
		run["yaw_a"] = _sprint_yaw_a
	run["pos_b"] = [_sprint_pos_b.x, _sprint_pos_b.y, _sprint_pos_b.z]
	run["scale_b"] = [_sprint_scale_b.x, _sprint_scale_b.y, _sprint_scale_b.z]
	run["rot_b"] = [_sprint_rot_b.x, _sprint_rot_b.y, _sprint_rot_b.z]
	run["finish_shape"] = _sprint_shape_b
	run["best_time"] = _sprint_best_time
	run["attempts"] = _sprint_attempts
	run["time_scale"] = _sprint_time_scale
	var bp_arr: Array = []
	for p in _sprint_best_path:
		if p is Vector3:
			bp_arr.append([snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)])
		elif p is Array:
			bp_arr.append(p)
	run["best_path"] = bp_arr
	_update_sprint_tab_ui()
	_mark_dirty()

func _sprint_add_run() -> void:
	if not (_data.get("sprints") is Array):
		_data["sprints"] = []
	var new_name := I18nScript.t("Run %d") % (_data["sprints"].size() + 1)
	var new_run: Dictionary = {
		"name": new_name,
		"pos_a": [_sprint_pos_a.x, _sprint_pos_a.y, _sprint_pos_a.z],
		"pos_b": [_sprint_pos_b.x, _sprint_pos_b.y, _sprint_pos_b.z],
		"scale_b": [2.5, 2.5, 2.5],
		"rot_b": [0.0, 0.0, 0.0],
		"finish_shape": "box",
		"best_time": -1.0,
		"attempts": [],
		"time_scale": 1.0
	}
	if _sprint_has_yaw_a:
		new_run["yaw_a"] = _sprint_yaw_a
	_data["sprints"].append(new_run)
	_sprint_cur_idx = _data["sprints"].size() - 1
	_sprint_load_current_run()
	_sprint_view_mode = 1
	_sprint_update_right_panel()
	_mark_dirty()
	_say(I18nScript.t("Created new run: %s") % new_name)

func _sprint_rename_run(new_name: String) -> void:
	if not (_data.get("sprints") is Array):
		return
	if _sprint_cur_idx >= 0 and _sprint_cur_idx < _data["sprints"].size():
		var final_name := new_name.strip_edges()
		if final_name == "":
			final_name = I18nScript.t("Run %d") % (_sprint_cur_idx + 1)
		_data["sprints"][_sprint_cur_idx]["name"] = final_name
		_mark_dirty()

func _sprint_delete_run(idx: int) -> void:
	if not (_data.get("sprints") is Array) or idx < 0 or idx >= _data["sprints"].size():
		return
	if _data["sprints"].size() <= 1:
		_say(I18nScript.t("Cannot delete the only run!"))
		return
	_data["sprints"].remove_at(idx)
	_sprint_cur_idx = mini(_sprint_cur_idx, _data["sprints"].size() - 1)
	_sprint_load_current_run()
	_sprint_view_mode = 0
	_sprint_update_right_panel()
	_mark_dirty()
	_say(I18nScript.t("Run deleted"))

func _sprint_delete_attempt(attempt_idx: int) -> void:
	if attempt_idx >= 0 and attempt_idx < _sprint_attempts.size():
		_sprint_attempts.remove_at(attempt_idx)
		if _sprint_selected_attempt == attempt_idx:
			_sprint_selected_attempt = -1
			_sprint_shown_path = _sprint_best_path.duplicate()
		elif _sprint_selected_attempt > attempt_idx:
			_sprint_selected_attempt -= 1
		var new_best: float = -1.0
		var best_att_path: Array = []
		for att in _sprint_attempts:
			var t: float = float(att.get("time", -1.0)) if att is Dictionary else float(att)
			if t > 0.0 and (new_best < 0.0 or t < new_best):
				new_best = t
				if att is Dictionary and att.has("path") and (att["path"] as Array).size() >= 2:
					best_att_path = att["path"]
				else:
					best_att_path = []
		_sprint_best_time = new_best
		_sprint_best_path.clear()
		if new_best > 0.0 and not best_att_path.is_empty():
			for p in best_att_path:
				if p is Array and p.size() >= 3:
					_sprint_best_path.append(Vector3(p[0], p[1], p[2]))
				elif p is Vector3:
					_sprint_best_path.append(p)
		if _sprint_selected_attempt == -1 or new_best < 0.0:
			_sprint_shown_path = _sprint_best_path.duplicate()
		_sprint_update_path_line()
		_sprint_save_current_run()
		_sprint_update_right_panel()
		_say(I18nScript.t("Attempt deleted"))

func _sprint_select_finish() -> void:
	_ensure_sprint_markers()
	if is_instance_valid(_sprint_marker_b):
		_clear_sel()
		_selected.append(_sprint_marker_b)
		_mark_sel(_sprint_marker_b, true)
		_set_tool(TOOL.SCALE)
		_say(I18nScript.t("Finish B selected. Transform box active (scale / move / rotate)"))

func _sprint_select_start() -> void:
	_ensure_sprint_markers()
	if is_instance_valid(_sprint_marker_a):
		_clear_sel()
		_selected.append(_sprint_marker_a)
		_mark_sel(_sprint_marker_a, true)
		_set_tool(TOOL.MOVE)
		_say(I18nScript.t("Point A (Start) selected. Move it with the gizmo arrows"))

func _sprint_set_point_a() -> void:
	if _cam:
		var target_pos: Vector3 = _cam.global_position
		var cur_a = _get_arena()
		var is_open_w: bool = is_instance_valid(cur_a) and "world_mode" in cur_a and str(cur_a.world_mode) == IO.WORLD_MODE_OPEN
		if not is_open_w:
			var cur_sz: Vector3 = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(100.0, 100.0, 100.0)
			target_pos.x = clampf(target_pos.x, -cur_sz.x * 0.5 + 0.8, cur_sz.x * 0.5 - 0.8)
			target_pos.y = clampf(target_pos.y, 0.8, cur_sz.y - 1.0)
			target_pos.z = clampf(target_pos.z, -cur_sz.z * 0.5 + 0.8, cur_sz.z * 0.5 - 0.8)
		else:
			target_pos.y = maxf(target_pos.y, 0.8)

		_sprint_pos_a = target_pos
		_sprint_yaw_a = _yaw
		_sprint_has_yaw_a = true
	_ensure_sprint_markers()
	_sprint_save_current_run()
	_update_sprint_tab_ui()
	_say(I18nScript.t("Point A (Start) set!"))

func _sprint_set_point_b() -> void:
	if _cam:
		var target_pos: Vector3 = _cam.global_position
		var cur_a = _get_arena()
		var cur_sz: Vector3 = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(100.0, 100.0, 100.0)
		target_pos.x = clampf(target_pos.x, -cur_sz.x * 0.5 + 0.8, cur_sz.x * 0.5 - 0.8)
		target_pos.y = clampf(target_pos.y, 0.8, cur_sz.y - 1.0)
		target_pos.z = clampf(target_pos.z, -cur_sz.z * 0.5 + 0.8, cur_sz.z * 0.5 - 0.8)
		_sprint_pos_b = target_pos
	_ensure_sprint_markers()
	_sprint_save_current_run()
	_update_sprint_tab_ui()
	_say(I18nScript.t("Point B (Finish) set!"))

func _update_sprint_tab_ui() -> void:
	if is_instance_valid(_sprint_coords_lbl):
		_sprint_coords_lbl.text = I18nScript.t("Point A: (%.1f, %.1f, %.1f)\\nPoint B: (%.1f, %.1f, %.1f)") % [
			_sprint_pos_a.x, _sprint_pos_a.y, _sprint_pos_a.z,
			_sprint_pos_b.x, _sprint_pos_b.y, _sprint_pos_b.z
		]
	if is_instance_valid(_sprint_dist_lbl):
		var d_ab := _sprint_pos_a.distance_to(_sprint_pos_b)
		_sprint_dist_lbl.text = I18nScript.t("Distance: %.1f m") % d_ab

func _sprint_start() -> void:
	if _flying or _sprint_flying:
		return
	_ensure_sprint_markers()

	var cur_a = _get_arena()
	var is_open_w: bool = is_instance_valid(cur_a) and "world_mode" in cur_a and str(cur_a.world_mode) == IO.WORLD_MODE_OPEN
	if is_open_w:
		if _sprint_pos_a.y < 0.8:
			_say(I18nScript.t("Cannot start run: start point is under the map or too close to the floor!"))
			return
	else:
		var cur_sz: Vector3 = cur_a.arena_size if (is_instance_valid(cur_a) and "arena_size" in cur_a) else Vector3(100.0, 100.0, 100.0)
		if _sprint_pos_a.y < 0.8 or _sprint_pos_a.y > cur_sz.y - 1.0 or absf(_sprint_pos_a.x) > cur_sz.x * 0.5 - 0.5 or absf(_sprint_pos_a.z) > cur_sz.z * 0.5 - 0.5:
			_say(I18nScript.t("Cannot start run: start point is outside the arena or too close to the floor!"))
			return

	var q_start := PhysicsShapeQueryParameters3D.new()
	var sh_start := SphereShape3D.new()
	sh_start.radius = 0.35
	q_start.shape = sh_start
	q_start.transform = Transform3D(Basis.IDENTITY, _sprint_pos_a)
	q_start.collision_mask = 1
	if not get_world_3d().direct_space_state.intersect_shape(q_start, 1).is_empty():
		_say(I18nScript.t("Cannot start run: start point is inside an obstacle!"))
		return

	_clear_sel()
	_set_ui(UI.NONE)
	_sprint_flying = true
	_sprint_active = false
	_sprint_finished = false
	_sprint_frozen = true
	_sprint_waiting_throttle = true
	_sprint_r_held = false
	_sprint_cur_path.clear()
	_sprint_cur_path.append(_sprint_pos_a)
	_sprint_update_path_line()

	if is_instance_valid(_sprint_marker_a):
		_sprint_marker_a.visible = false
	if is_instance_valid(_sprint_marker_b):
		_sprint_marker_b.visible = true

	if is_instance_valid(_opt_load_layer):
		_opt_load_layer.visible = false

	var cl := CanvasLayer.new()
	cl.layer = 125
	add_child(cl)
	_sprint_hud = cl

	var pc := PanelContainer.new()
	pc.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.offset_top = 20.0
	_ed_apply_theme(pc)
	pc.add_theme_stylebox_override("panel", _ed_panel_sb(true, true, 28.0, 12.0, 10.0, 0.92))
	cl.add_child(pc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)

	var run_name := I18nScript.t("Run", &"ed_sprint_run")
	if _data.get("sprints") is Array and _sprint_cur_idx >= 0 and _sprint_cur_idx < _data["sprints"].size():
		run_name = str(_data["sprints"][_sprint_cur_idx].get("name", I18nScript.t("Run", &"ed_sprint_run")))

	var t_title := Label.new()
	t_title.text = I18nScript.t("SPRINT: %s") % run_name
	t_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_title.add_theme_font_size_override("font_size", 15)
	t_title.add_theme_color_override("font_color", Color(0.6, 0.85, 1.0))
	vb.add_child(t_title)

	_sprint_timer_lbl = Label.new()
	_sprint_timer_lbl.text = "00:00.000"
	_sprint_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sprint_timer_lbl.add_theme_font_size_override("font_size", 36)
	_sprint_timer_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.2))
	vb.add_child(_sprint_timer_lbl)

	_sprint_status_lbl = Label.new()
	_sprint_status_lbl.text = I18nScript.t("LOWER THROTTLE TO START")
	_sprint_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sprint_status_lbl.add_theme_font_size_override("font_size", 13)
	_sprint_status_lbl.modulate = Color(1.0, 0.9, 0.3)
	vb.add_child(_sprint_status_lbl)

	if _sprint_best_time > 0.0:
		_sprint_best_lbl = Label.new()
		_sprint_best_lbl.text = I18nScript.t("Current best: %.3f s") % _sprint_best_time
		_sprint_best_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sprint_best_lbl.add_theme_font_size_override("font_size", 12)
		_sprint_best_lbl.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
		vb.add_child(_sprint_best_lbl)

	_sprint_hud_speed_lbl = Label.new()
	_sprint_hud_speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sprint_hud_speed_lbl.add_theme_font_size_override("font_size", 12)
	if _sprint_time_scale >= 0.98:
		_sprint_hud_speed_lbl.text = I18nScript.t("Speed: 100% (Normal)")
		_sprint_hud_speed_lbl.modulate = Color(0.3, 1.0, 0.5)
	else:
		var slow_mult := 1.0 / _sprint_time_scale
		_sprint_hud_speed_lbl.text = I18nScript.t("Speed: %d%% (%.1fx slow-mo)") % [int(round(_sprint_time_scale * 100.0)), slow_mult]
		_sprint_hud_speed_lbl.modulate = Color(1.0, 0.85, 0.3)
	vb.add_child(_sprint_hud_speed_lbl)

	var hint := Label.new()
	hint.text = I18nScript.t("[R] — restart | [ [ / ] ] or [ - / = ] — time scale | [Esc] — exit")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.65, 0.7, 0.75))
	vb.add_child(hint)

	_sprint_elapsed_time = 0.0
	Engine.time_scale = _sprint_time_scale
	_fly_bake()

	var yaw := _sprint_get_start_yaw()
	var t := Transform3D(Basis(Vector3.UP, yaw), _sprint_pos_a)

	var gr_sp = get_node_or_null("/root/GameRules")
	if gr_sp:
		set_meta("_saved_play_mode", int(gr_sp.play_mode))
		var sp_mt: String = IO.get_map_type(_data)
		if sp_mt == IO.MAP_TYPE_DUEL:
			gr_sp.play_mode = gr_sp.PlayMode.DUEL
		elif sp_mt == IO.MAP_TYPE_FREEZE or sp_mt == IO.MAP_TYPE_FREE_FLIGHT:
			gr_sp.play_mode = gr_sp.PlayMode.FREE_FLIGHT
		else:
			gr_sp.play_mode = gr_sp.PlayMode.FOOTBALL
	var host: Node = get_node_or_null("TestArena")
	if host == null:
		host = self
	_drone = (load("res://scenes/player_drone.tscn") as PackedScene).instantiate()
	_drone.name = "PlayerDrone"
	_drone.set("force_infinite_hp", true)
	_drone.set("simple_flight_hud", true)
	_drone.set("simple_flight_exit_hint", "")
	_drone.set_meta("demo_record_context", "editor_test")
	host.add_child(_drone)
	_drone.set("spawn_transform", t)
	if _drone.has_method("_apply_spawn_pose"):
		_drone._apply_spawn_pose(t)
	else:
		_drone.global_transform = t
	_drone.set("velocity", Vector3.ZERO)
	if "flight_model" in _drone and _drone.flight_model != null:
		_drone.flight_model.velocity = Vector3.ZERO
		_drone.flight_model.actual_throttle = 0.0
	_drone.set("is_frozen", true)
	_drone.set("is_armed", true)
	if _drone.has_method("reset_physics_interpolation"):
		_drone.reset_physics_interpolation()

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

	var cur_th: float = _drone.current_throttle if "current_throttle" in _drone else 0.0
	if cur_th <= 0.15:
		_sprint_waiting_throttle = false
		_sprint_status_lbl.text = I18nScript.t("READY: raise throttle to start!")
		_sprint_status_lbl.modulate = Color(0.3, 1.0, 0.4)

func _sprint_stop() -> void:
	if not _sprint_flying:
		Engine.time_scale = 1.0
		return
	Engine.time_scale = 1.0
	var gr_sp_stop = get_node_or_null("/root/GameRules")
	if gr_sp_stop and has_meta("_saved_play_mode"):
		gr_sp_stop.play_mode = int(get_meta("_saved_play_mode"))
		remove_meta("_saved_play_mode")
	_sprint_flying = false
	_sprint_active = false
	_sprint_finished = false
	_sprint_frozen = false
	_sprint_r_held = false
	_sprint_bracket_l_held = false
	_sprint_bracket_r_held = false
	_sprint_elapsed_time = 0.0
	if is_instance_valid(_drone):
		_drone.set("is_frozen", false)
	if is_instance_valid(_sprint_path_line):
		_sprint_path_line.visible = false
	if is_instance_valid(_sprint_hud):
		_sprint_hud.queue_free()
		_sprint_hud = null
	if is_instance_valid(_opt_load_layer):
		_opt_load_layer.visible = true
	_fly_stop()
	_sprint_update_path_line()
	_sprint_update_right_panel()
	_sync_sprint_markers_visibility()

func _sprint_quick_restart() -> void:
	if not _sprint_flying or not is_instance_valid(_drone):
		return
	var yaw := _sprint_get_start_yaw()
	var t := Transform3D(Basis(Vector3.UP, yaw), _sprint_pos_a)
	_drone.set("spawn_transform", t)
	if _drone.has_method("_apply_spawn_pose"):
		_drone._apply_spawn_pose(t)
	else:
		_drone.global_transform = t
	_drone.velocity = Vector3.ZERO
	if "flight_model" in _drone and _drone.flight_model != null:
		_drone.flight_model.velocity = Vector3.ZERO
		_drone.flight_model.actual_throttle = 0.0
	if _drone.has_method("reset_physics_interpolation"):
		_drone.reset_physics_interpolation()
	_drone.set("is_frozen", true)
	_drone.set("is_armed", true)
	if is_instance_valid(_sprint_marker_a):
		_sprint_marker_a.visible = false
	if is_instance_valid(_sprint_marker_b):
		_sprint_marker_b.visible = true
	_sprint_frozen = true
	_sprint_active = false
	_sprint_finished = false
	_sprint_waiting_throttle = true
	_sprint_elapsed_time = 0.0
	Engine.time_scale = _sprint_time_scale
	_sprint_cur_path.clear()
	_sprint_cur_path.append(_sprint_pos_a)
	if is_instance_valid(_sprint_timer_lbl):
		_sprint_timer_lbl.text = "00:00.000"
	var cur_th: float = _drone.current_throttle if "current_throttle" in _drone else 0.0
	if cur_th <= 0.15:
		_sprint_waiting_throttle = false
		if is_instance_valid(_sprint_status_lbl):
			_sprint_status_lbl.text = I18nScript.t("READY: raise throttle to start!")
			_sprint_status_lbl.modulate = Color(0.3, 1.0, 0.4)
	else:
		if is_instance_valid(_sprint_status_lbl):
			_sprint_status_lbl.text = I18nScript.t("LOWER THROTTLE TO START")
			_sprint_status_lbl.modulate = Color(1.0, 0.9, 0.3)

func _sprint_process(delta: float) -> void:
	if not is_instance_valid(_drone):
		_sprint_stop()
		return

	var r_down := Input.is_key_pressed(KEY_BACKSPACE) or Input.is_key_pressed(KEY_R)
	if r_down:
		if not _sprint_r_held:
			_sprint_r_held = true
			_sprint_quick_restart()
		return
	else:
		_sprint_r_held = false

	if Input.is_key_pressed(KEY_ESCAPE):
		_sprint_stop()
		return

	# Регулировка скорости времени на лету: [ / ] или - / =
	var l_bracket := Input.is_key_pressed(KEY_BRACKETLEFT) or Input.is_key_pressed(KEY_MINUS)
	if l_bracket:
		if not _sprint_bracket_l_held:
			_sprint_bracket_l_held = true
			if _sprint_time_scale > 0.76:
				_sprint_set_time_scale(0.75)
			elif _sprint_time_scale > 0.51:
				_sprint_set_time_scale(0.50)
			elif _sprint_time_scale > 0.34:
				_sprint_set_time_scale(0.333)
			elif _sprint_time_scale > 0.26:
				_sprint_set_time_scale(0.25)
			else:
				_sprint_set_time_scale(0.20)
	else:
		_sprint_bracket_l_held = false

	var r_bracket := Input.is_key_pressed(KEY_BRACKETRIGHT) or Input.is_key_pressed(KEY_EQUAL)
	if r_bracket:
		if not _sprint_bracket_r_held:
			_sprint_bracket_r_held = true
			if _sprint_time_scale < 0.24:
				_sprint_set_time_scale(0.25)
			elif _sprint_time_scale < 0.32:
				_sprint_set_time_scale(0.333)
			elif _sprint_time_scale < 0.49:
				_sprint_set_time_scale(0.50)
			elif _sprint_time_scale < 0.74:
				_sprint_set_time_scale(0.75)
			else:
				_sprint_set_time_scale(1.0)
	else:
		_sprint_bracket_r_held = false

	var thr: float = _drone.current_throttle if "current_throttle" in _drone else 0.0

	if _sprint_frozen:
		if _sprint_waiting_throttle:
			if thr <= 0.15:
				_sprint_waiting_throttle = false
				if is_instance_valid(_sprint_status_lbl):
					_sprint_status_lbl.text = I18nScript.t("READY: raise throttle to start!")
					_sprint_status_lbl.modulate = Color(0.3, 1.0, 0.4)
		else:
			var start_movement := false
			var ss_sp: Node = get_node_or_null("/root/SettingsService")
			var recenter_code: int = KEY_SPACE
			var thr_up_code: int = KEY_W
			if ss_sp and "kbm_flight_bindings" in ss_sp and ss_sp.kbm_flight_bindings is Dictionary:
				recenter_code = int(ss_sp.kbm_flight_bindings.get("recenter", KEY_SPACE))
				thr_up_code = int(ss_sp.kbm_flight_bindings.get("thr_up", KEY_W))
			var space_allowed: bool = (recenter_code != KEY_SPACE)
			if thr > 0.18:
				start_movement = true
			elif (space_allowed and Input.is_key_pressed(KEY_SPACE)) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or (thr_up_code > 0 and Input.is_key_pressed(thr_up_code as Key)):
				start_movement = true
			else:
				var ir = get_node_or_null("/root/InputRouter")
				if ir and ir.has_method("has_device") and ir.has_device():
					var th_ax: int = _drone.axis_throttle if ("axis_throttle" in _drone) else 1
					for ax_i in [0, 1, 2, 3]:
						if ax_i != th_ax and absf(ir.get_axis(ax_i)) > 0.25:
							start_movement = true
							break

			if start_movement:
				_sprint_frozen = false
				_drone.set("is_frozen", false)
				_drone.set("is_armed", true)
				_sprint_active = true
				_sprint_elapsed_time = 0.0
				if is_instance_valid(_drone):
					_drone.set_meta("_sprint_prev_pos", _drone.global_position)
				Engine.time_scale = _sprint_time_scale
				_sprint_start_time = Time.get_ticks_msec()
				if is_instance_valid(_sprint_status_lbl):
					_sprint_status_lbl.text = I18nScript.t("RUN IN PROGRESS!")
					_sprint_status_lbl.modulate = Color(0.3, 1.0, 0.4)
		return

	if _sprint_active and not _sprint_finished:
		if is_instance_valid(_drone):
			var d_pos: Vector3 = _drone.global_position
			var prev_pos: Vector3 = _drone.get_meta("_sprint_prev_pos", d_pos)
			if _sprint_cur_path.is_empty() or d_pos.distance_to(_sprint_cur_path[-1]) >= 0.15:
				_sprint_cur_path.append(d_pos)
			if _sprint_check_finish_hit(prev_pos, d_pos):
				_drone.set_meta("_sprint_prev_pos", d_pos)
				_on_sprint_finish_entered(_drone)
				return
			_drone.set_meta("_sprint_prev_pos", d_pos)
		_sprint_elapsed_time += delta
		var total_sec: float = _sprint_elapsed_time
		var mins: int = int(total_sec) / 60
		var secs: int = int(total_sec) % 60
		var msecs: int = int(round(fmod(total_sec, 1.0) * 1000.0)) % 1000
		if is_instance_valid(_sprint_timer_lbl):
			_sprint_timer_lbl.text = "%02d:%02d.%03d" % [mins, secs, msecs]

func _sprint_check_finish_hit(p0: Vector3, p1: Vector3) -> bool:
	if not is_instance_valid(_sprint_marker_b):
		return false
	var inv := _sprint_marker_b.global_transform.affine_inverse()
	var lp0: Vector3 = inv * p0
	var lp1: Vector3 = inv * p1
	var sz := Vector3(maxf(_sprint_scale_b.x, 0.3), maxf(_sprint_scale_b.y, 0.3), maxf(_sprint_scale_b.z, 0.3))
	const DRONE_R := 0.22
	if _sprint_shape_b == "sphere":
		var rx := 0.5 * maxf(sz.x, sz.z) + DRONE_R
		var ry := 0.5 * sz.y + DRONE_R
		var q0 := Vector3(lp0.x / rx, lp0.y / ry, lp0.z / rx)
		var q1 := Vector3(lp1.x / rx, lp1.y / ry, lp1.z / rx)
		var dq := q1 - q0
		var len_sq := dq.length_squared()
		var t := clampf(-q0.dot(dq) / len_sq, 0.0, 1.0) if len_sq > 0.000001 else 0.0
		return (q0 + dq * t).length_squared() <= 1.0
	var half := sz * 0.5 + Vector3.ONE * DRONE_R
	var box := AABB(-half, half * 2.0)
	if box.has_point(lp0) or box.has_point(lp1):
		return true
	return box.intersects_segment(lp0, lp1) != null

func _on_sprint_finish_entered(body: Node) -> void:
	if not _sprint_flying:
		return
	if not _sprint_active or _sprint_finished:
		return
	_sprint_active = false
	_sprint_finished = true
	var total_sec: float = _sprint_elapsed_time
	var mins: int = int(total_sec) / 60
	var secs: int = int(total_sec) % 60
	var msecs: int = int(round(fmod(total_sec, 1.0) * 1000.0)) % 1000
	var time_str: String = "%02d:%02d.%03d" % [mins, secs, msecs]
	if is_instance_valid(_sprint_timer_lbl):
		_sprint_timer_lbl.text = time_str

	var is_rec: bool = (_sprint_best_time < 0.0 or total_sec < _sprint_best_time)
	_sprint_cur_path.append(_sprint_pos_b)

	var cur_pts: Array = []
	for p in _sprint_cur_path:
		if p is Vector3:
			cur_pts.append([snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)])
		elif p is Array and p.size() >= 3:
			cur_pts.append(p)

	if is_rec:
		_sprint_best_time = total_sec
		_sprint_best_path = _sprint_cur_path.duplicate()
		if is_instance_valid(_sprint_status_lbl):
			_sprint_status_lbl.text = I18nScript.t("NEW RECORD: %s!") % time_str
			_sprint_status_lbl.modulate = Color(1.0, 0.9, 0.2)
	else:
		if is_instance_valid(_sprint_status_lbl):
			_sprint_status_lbl.text = I18nScript.t("FINISH! Time: %s (+%.3f s)") % [time_str, total_sec - _sprint_best_time]
			_sprint_status_lbl.modulate = Color(0.4, 1.0, 0.5)

	if is_instance_valid(_sprint_best_lbl):
		_sprint_best_lbl.text = I18nScript.t("Best: %.3f s") % _sprint_best_time
	if is_instance_valid(_sprint_best_ui_lbl):
		_sprint_best_ui_lbl.text = I18nScript.t("%.3f sec") % _sprint_best_time

	_sprint_attempts.push_front({
		"time": total_sec,
		"str": time_str,
		"record": is_rec,
		"speed": _sprint_time_scale,
		"date": Time.get_time_string_from_system(),
		"path": cur_pts
	})
	_sprint_selected_attempt = 0
	_sprint_shown_path = _sprint_cur_path.duplicate()
	_sprint_update_path_line()
	_sprint_save_current_run()
	_sprint_update_right_panel()

	var sfx = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("play_goal_horn"):
		sfx.play_goal_horn()

func _smooth_sprint_path(pts: Array) -> Array[Vector3]:
	var vpts: Array[Vector3] = []
	for p in pts:
		if p is Vector3:
			vpts.append(p)
		elif p is Array and p.size() >= 3:
			vpts.append(Vector3(float(p[0]), float(p[1]), float(p[2])))

	if vpts.size() < 3:
		return vpts

	# 1. Фильтр Гаусса (скользящее взвешенное среднее) для устранения микроколебаний
	var smoothed: Array[Vector3] = vpts.duplicate()
	for pass_idx in range(2):
		var next_pass: Array[Vector3] = [smoothed[0]]
		for i in range(1, smoothed.size() - 1):
			var p_prev: Vector3 = smoothed[i - 1]
			var p_cur: Vector3 = smoothed[i]
			var p_next: Vector3 = smoothed[i + 1]
			next_pass.append(p_prev * 0.25 + p_cur * 0.5 + p_next * 0.25)
		next_pass.append(smoothed[-1])
		smoothed = next_pass

	# 2. Субдивидение Чайкина (Chaikin) для абсолютно плавной гладкой кривой без угловатостей
	var refined: Array[Vector3] = [smoothed[0]]
	for i in range(smoothed.size() - 1):
		var p0: Vector3 = smoothed[i]
		var p1: Vector3 = smoothed[i + 1]
		var q: Vector3 = p0 * 0.75 + p1 * 0.25
		var r: Vector3 = p0 * 0.25 + p1 * 0.75
		refined.append(q)
		refined.append(r)
	refined.append(smoothed[-1])

	return refined

func _sprint_update_path_line() -> void:
	if _sprint_best_time < 0.0 and _sprint_selected_attempt == -1:
		if is_instance_valid(_sprint_path_line):
			_sprint_path_line.mesh = null
			_sprint_path_line.visible = false
		return
	var path_to_draw := _sprint_shown_path if not _sprint_shown_path.is_empty() else _sprint_best_path
	if path_to_draw.size() < 2:
		if is_instance_valid(_sprint_path_line):
			_sprint_path_line.mesh = null
			_sprint_path_line.visible = false
		return

	if _sprint_path_line == null or not is_instance_valid(_sprint_path_line):
		_sprint_path_line = MeshInstance3D.new()
		_sprint_path_line.name = "SprintBestPathLine"
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.2, 1.0, 0.4, 0.6)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.use_point_size = false
		_sprint_path_line.material_override = mat
		add_child(_sprint_path_line)
	elif _sprint_path_line.material_override is StandardMaterial3D:
		(_sprint_path_line.material_override as StandardMaterial3D).albedo_color = Color(0.2, 1.0, 0.4, 0.6)

	var smooth_pts := _smooth_sprint_path(path_to_draw)
	var im := ImmediateMesh.new()
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for pt in smooth_pts:
		im.surface_add_vertex(pt)
	im.surface_end()
	_sprint_path_line.mesh = im
	_sprint_path_line.visible = ((_tool == TOOL.SPRINT or _is_sprint_selected()) and not _flying and not _sprint_flying)

func _update_door_lines() -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	for n in _nodes:
		if not is_instance_valid(n): continue
		var s_idx: int = _node_idx.get(n, -1)
		if s_idx < 0 or s_idx >= (_data.get("objects", []) as Array).size(): continue
		var obj: Dictionary = (_data["objects"] as Array)[s_idx]
		var ty: String = str(obj.get("type", ""))
		if not n.has_meta("path_line"): continue
		var line: SmartPathLine = n.get_meta("path_line") as SmartPathLine
		if line == null: continue
		
		if ty.begins_with("sig_door_"):
			var p_id: int = int(obj.get("sig_id", 0))
			var f_pos := Vector3.ZERO
			var found := false
			for f_obj in (_data.get("objects", []) as Array):
				if (f_obj is Dictionary) and str(f_obj.get("type", "")).begins_with("sig_frame_") and int(f_obj.get("sig_id", 0)) == p_id:
					var pa = f_obj.get("pos")
					if pa is Array and pa.size() >= 3:
						f_pos = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
						found = true
						break
			if found:
				line.build_path([f_pos, n.global_position], space)
			else:
				line.visible = false
		elif ty.begins_with("pattern_door_"):
			var p_id: int = int(obj.get("pattern_id", obj.get("sig_id", 0)))
			var pts: Array[Vector3] = []
			var f_list: Array = []
			for f_obj in (_data.get("objects", []) as Array):
				if (f_obj is Dictionary) and str(f_obj.get("type", "")).begins_with("pattern_frame_") and int(f_obj.get("pattern_id", f_obj.get("sig_id", 0))) == p_id:
					f_list.append(f_obj)
			f_list.sort_custom(func(a, b): return int(a.get("step_index", 1)) < int(b.get("step_index", 1)))
			for fo in f_list:
				var pa = fo.get("pos")
				if pa is Array and pa.size() >= 3:
					pts.append(Vector3(float(pa[0]), float(pa[1]), float(pa[2])))
			var is_line_shown: bool = bool(obj.get("show_line", true))
			if not pts.is_empty() and is_line_shown:
				pts.append(n.global_position)
				line.build_path(pts, space)
				line.visible = true
			else:
				line.visible = false
	_update_pattern_frames_visibility()

func _collect_pattern_door_show_frames() -> Dictionary:
	var door_show: Dictionary = {}
	for o_item in (_data.get("objects", []) as Array):
		if not (o_item is Dictionary):
			continue
		var ty: String = str(o_item.get("type", ""))
		if ty.begins_with("pattern_door_"):
			var p_id: int = int(o_item.get("pattern_id", o_item.get("sig_id", 0)))
			if p_id > 0:
				door_show[p_id] = bool(o_item.get("show_frames", true))
	return door_show

func _apply_pattern_frame_visibility(idx: int, door_show: Dictionary = {}) -> void:
	var objs: Array = _data.get("objects", []) as Array
	if idx < 0 or idx >= objs.size() or idx >= _nodes.size():
		return
	var o = objs[idx]
	if not (o is Dictionary):
		return
	if not str(o.get("type", "")).begins_with("pattern_frame_"):
		return
	var n: Node = _nodes[idx]
	if n == null or not is_instance_valid(n):
		return
	var p_id: int = int(o.get("pattern_id", o.get("sig_id", 0)))
	var door_shows: bool = bool(door_show.get(p_id, o.get("show_frames", true)))
	var is_vis: bool = door_shows and not bool(o.get("frame_hidden", false))
	if n is Node3D:
		(n as Node3D).visible = is_vis
	if n is CollisionObject3D:
		(n as CollisionObject3D).collision_layer = 1 if is_vis else 0
	if not is_vis and _selected.has(n):
		_mark_sel(n, false)
		_selected.erase(n)

func _update_pattern_frames_visibility(target_p_id: int = -1) -> void:
	var door_show: Dictionary = _collect_pattern_door_show_frames()
	var objs: Array = _data.get("objects", []) as Array
	var cnt: int = mini(objs.size(), _nodes.size())
	for i in range(cnt):
		var o = objs[i]
		if not (o is Dictionary):
			continue
		if not str(o.get("type", "")).begins_with("pattern_frame_"):
			continue
		if target_p_id > 0 and int(o.get("pattern_id", o.get("sig_id", 0))) != target_p_id:
			continue
		_apply_pattern_frame_visibility(i, door_show)

# ==============================================================================
# Инструмент «Линейка» (TOOL.RULER)
# ==============================================================================

func _ruler_ensure_nodes() -> void:
	if is_instance_valid(_ruler_root):
		return
	var root := Node3D.new()
	root.name = "RulerOverlay"
	add_child(root)
	_ruler_root = root

	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 0

	_ruler_beam_ol = _giz_mesh(cyl, Color(0.05, 0.06, 0.08, 0.95))
	(_ruler_beam_ol.material_override as StandardMaterial3D).render_priority = 100
	_ruler_beam_ol.visible = false
	root.add_child(_ruler_beam_ol)

	_ruler_beam_mi = _giz_mesh(cyl, Color(0.78, 1.0, 0.10, 1.0))
	(_ruler_beam_mi.material_override as StandardMaterial3D).render_priority = 101
	_ruler_beam_mi.visible = false
	root.add_child(_ruler_beam_mi)

	_ruler_ax_x = _giz_mesh(cyl, Color(1.0, 0.34, 0.34, 0.95))
	(_ruler_ax_x.material_override as StandardMaterial3D).render_priority = 99
	_ruler_ax_x.visible = false
	root.add_child(_ruler_ax_x)

	_ruler_ax_y = _giz_mesh(cyl, Color(0.30, 1.0, 0.48, 0.95))
	(_ruler_ax_y.material_override as StandardMaterial3D).render_priority = 99
	_ruler_ax_y.visible = false
	root.add_child(_ruler_ax_y)

	_ruler_ax_z = _giz_mesh(cyl, Color(0.34, 0.68, 1.0, 0.95))
	(_ruler_ax_z.material_override as StandardMaterial3D).render_priority = 99
	_ruler_ax_z.visible = false
	root.add_child(_ruler_ax_z)

	_ruler_box_mi = _giz_mesh(ImmediateMesh.new(), Color(0.25, 0.92, 1.0, 1.0))
	(_ruler_box_mi.material_override as StandardMaterial3D).render_priority = 101
	_ruler_box_mi.visible = false
	root.add_child(_ruler_box_mi)

	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 12
	sph.rings = 6

	_ruler_marker_a = _giz_mesh(sph, Color(0.78, 1.0, 0.10, 1.0))
	(_ruler_marker_a.material_override as StandardMaterial3D).render_priority = 102
	_ruler_marker_a.visible = false
	root.add_child(_ruler_marker_a)

	_ruler_marker_b = _giz_mesh(sph, Color(0.2, 0.92, 1.0, 1.0))
	(_ruler_marker_b.material_override as StandardMaterial3D).render_priority = 102
	_ruler_marker_b.visible = false
	root.add_child(_ruler_marker_b)

	_ruler_marker_hover = _giz_mesh(sph, Color(1.0, 0.85, 0.2, 0.85))
	var hmat := _ruler_marker_hover.material_override as StandardMaterial3D
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.render_priority = 102
	_ruler_marker_hover.visible = false
	root.add_child(_ruler_marker_hover)

func _ruler_hide_badges() -> void:
	for b in [_ruler_badge_main, _ruler_badge_x, _ruler_badge_y, _ruler_badge_z]:
		if is_instance_valid(b):
			b.visible = false

func _ruler_cleanup() -> void:
	_ruler_state = 0
	_ruler_last_sig = ""
	_ruler_obj_name = ""
	if is_instance_valid(_ruler_root):
		if _ruler_root.get_parent() != null:
			_ruler_root.get_parent().remove_child(_ruler_root)
		_ruler_root.queue_free()
	_ruler_root = null
	_ruler_beam_mi = null
	_ruler_beam_ol = null
	_ruler_ax_x = null
	_ruler_ax_y = null
	_ruler_ax_z = null
	_ruler_box_mi = null
	_ruler_marker_a = null
	_ruler_marker_b = null
	_ruler_marker_hover = null
	_ruler_hide_badges()
	_ruler_update_panel_ui()

func _ruler_clear() -> void:
	_ruler_state = 0
	_ruler_last_sig = ""
	_ruler_obj_name = ""
	if is_instance_valid(_ruler_beam_mi): _ruler_beam_mi.visible = false
	if is_instance_valid(_ruler_beam_ol): _ruler_beam_ol.visible = false
	if is_instance_valid(_ruler_ax_x): _ruler_ax_x.visible = false
	if is_instance_valid(_ruler_ax_y): _ruler_ax_y.visible = false
	if is_instance_valid(_ruler_ax_z): _ruler_ax_z.visible = false
	if is_instance_valid(_ruler_box_mi): _ruler_box_mi.visible = false
	if is_instance_valid(_ruler_marker_a): _ruler_marker_a.visible = false
	if is_instance_valid(_ruler_marker_b): _ruler_marker_b.visible = false
	_ruler_hide_badges()
	_ruler_update_panel_ui()

func _ruler_obj_bounds(idx: int) -> Dictionary:
	var objs: Array = _data.get("objects", []) as Array
	if idx < 0 or idx >= objs.size():
		return {"ok": false}
	var od: Dictionary = objs[idx] as Dictionary
	var o_ty: String = str(od.get("type", ""))
	var o_name: String = I18nScript.t(str(IO.TYPE_NAMES.get(o_ty, "Object")))
	if o_ty == "baked":
		var wb := _obj_world_aabb_by_idx(idx)
		if not bool(wb.get("ok", false)):
			return {"ok": false}
		return {"ok": true, "xf": Transform3D.IDENTITY, "bb": wb["aabb"], "name": I18nScript.t("Baked")}
	var ok := IO.vec3(od.get("scale"), Vector3.ONE)
	var ob := Basis.from_euler(IO.vec3(od.get("rot"), Vector3.ZERO) * (PI / 180.0))
	var op := IO.vec3(od.get("pos"), Vector3.ZERO)
	var oxf := Transform3D(ob, op)
	var local_bb: AABB
	if o_ty == "inst":
		var pid := str(od.get("part", ""))
		if PartLib.has_part(pid):
			var pbb: AABB = PartLib.get_part(pid).get("bb", AABB(-Vector3(0.5, 0.5, 0.5), Vector3.ONE))
			local_bb = AABB(pbb.position * ok, pbb.size * ok)
			o_name = I18nScript.t("Part")
		else:
			local_bb = AABB(-ok * 0.5, ok)
	elif o_ty == "text":
		local_bb = IO.make_text_mesh(od).get_aabb()
	elif o_ty == "carved":
		var farr: PackedFloat32Array = od.get("v", PackedFloat32Array())
		if farr.size() < 3:
			return {"ok": false}
		var bmin := Vector3(INF, INF, INF)
		var bmax := Vector3(-INF, -INF, -INF)
		for vi in range(0, farr.size() - 2, 3):
			var v := Vector3(farr[vi], farr[vi + 1], farr[vi + 2])
			bmin = bmin.min(v)
			bmax = bmax.max(v)
		local_bb = AABB(bmin * ok, (bmax - bmin) * ok)
		o_name = I18nScript.t("Cutout (%s)") % o_name
	else:
		local_bb = _opt_mesh_aabb(o_ty, ok)
	return {"ok": true, "xf": oxf, "bb": local_bb, "name": o_name}

func _ruler_snap_to_obj(idx: int, hit_p: Vector3) -> Dictionary:
	var info := _ruler_obj_bounds(idx)
	if not bool(info.get("ok", false)):
		return {"snapped": false, "pos": hit_p}
	var xf: Transform3D = info["xf"]
	var bb: AABB = info["bb"]
	var p0: Vector3 = bb.position
	var p1: Vector3 = bb.position + bb.size
	var c: Vector3 = bb.get_center()
	var cands: Array[Vector3] = [
		xf * c,
		xf * Vector3(p0.x, c.y, c.z), xf * Vector3(p1.x, c.y, c.z),
		xf * Vector3(c.x, p0.y, c.z), xf * Vector3(c.x, p1.y, c.z),
		xf * Vector3(c.x, c.y, p0.z), xf * Vector3(c.x, c.y, p1.z),
	]
	for sx in [p0.x, p1.x]:
		for sy in [p0.y, p1.y]:
			for sz in [p0.z, p1.z]:
				cands.append(xf * Vector3(sx, sy, sz))
	var cam_dist: float = (_cam.global_position if _cam.is_inside_tree() else _cam.position).distance_to(hit_p) if is_instance_valid(_cam) else 10.0
	var thresh: float = clampf(cam_dist * 0.032, 0.2, 2.2)
	var best_d := thresh
	var best_p := hit_p
	var found := false
	for pt in cands:
		var d: float = hit_p.distance_to(pt)
		if d < best_d:
			best_d = d
			best_p = pt
			found = true
	return {"snapped": found, "pos": best_p}

func _ruler_pick_point() -> Dictionary:
	if not is_instance_valid(_cam):
		return {"ok": false, "pos": Vector3.ZERO, "obj_idx": -1, "snapped_v": false}
	var r := _ray()
	if not r.is_empty():
		var hit_p: Vector3 = r["position"]
		var hit_n: Vector3 = r["normal"]
		var obj_idx: int = _opt_idx_of_ray(r)
		var snapped_v := false
		if _ruler_snap_vertex and obj_idx >= 0:
			var sr := _ruler_snap_to_obj(obj_idx, hit_p)
			if bool(sr.get("snapped", false)):
				hit_p = sr["pos"]
				snapped_v = true
		if not snapped_v and _snap:
			if absf(hit_n.x) < 0.9:
				hit_p.x = snappedf(hit_p.x, SNAP)
			if absf(hit_n.y) < 0.9:
				hit_p.y = snappedf(hit_p.y, SNAP)
			if absf(hit_n.z) < 0.9:
				hit_p.z = snappedf(hit_p.z, SNAP)
		return {"ok": true, "pos": hit_p, "obj_idx": obj_idx, "snapped_v": snapped_v}

	var ro := _cam.project_ray_origin(_mpos())
	var rd := _cam.project_ray_normal(_mpos())
	var ground_hit = Plane(Vector3.UP, 0.0).intersects_ray(ro, rd)
	if ground_hit != null:
		var gp: Vector3 = ground_hit
		if (gp - ro).dot(rd) > 0.0 and gp.distance_to(ro) < 1000.0:
			if _snap:
				gp.x = snappedf(gp.x, SNAP)
				gp.z = snappedf(gp.z, SNAP)
			return {"ok": true, "pos": gp, "obj_idx": -1, "snapped_v": false}
	if _ruler_state == 1:
		var fwd := -_cam.global_transform.basis.z
		var air_hit = Plane(fwd, _ruler_a).intersects_ray(ro, rd)
		if air_hit != null:
			var ap: Vector3 = air_hit
			if (ap - ro).dot(rd) > 0.0 and ap.distance_to(ro) < 1000.0:
				if _snap:
					ap = Vector3(snappedf(ap.x, SNAP), snappedf(ap.y, SNAP), snappedf(ap.z, SNAP))
				return {"ok": true, "pos": ap, "obj_idx": -1, "snapped_v": false}
	return {"ok": false, "pos": Vector3.ZERO, "obj_idx": -1, "snapped_v": false}

func _ruler_measure_selection() -> void:
	if is_inside_tree():
		_clean_sel_valid()
	if _selected.is_empty():
		_ruler_clear()
		return
	var valid_idxs: Array[int] = []
	var merged := AABB()
	var count := 0
	for n in _selected:
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var n3 := n as Node3D
		if _is_bounds_node(n3):
			var b_sz := _get_bounds_size()
			var b_xf := n3.global_transform if n3.is_inside_tree() else n3.transform
			var b_box := _calc_world_aabb(b_xf, AABB(-b_sz * 0.5, b_sz))
			merged = b_box if count == 0 else merged.merge(b_box)
			count += 1
			continue
		var idx: int = _node_idx.get(n3, -1)
		if idx >= 0:
			var wb := _obj_world_aabb_by_idx(idx)
			if bool(wb.get("ok", false)):
				var box: AABB = wb["aabb"]
				merged = box if count == 0 else merged.merge(box)
				valid_idxs.append(idx)
				count += 1
				continue
		var items: Array = []
		_collect_target_meshes(n3, items)
		if not items.is_empty():
			for item in items:
				var m: Mesh = item[0] as Mesh
				var m_xf: Transform3D = item[1]
				var m_box := _calc_world_aabb(m_xf, m.get_aabb())
				merged = m_box if count == 0 else merged.merge(m_box)
			count += 1
	if count == 0:
		_ruler_clear()
		return
	_ruler_ensure_nodes()
	if count == 1 and valid_idxs.size() == 1:
		var info := _ruler_obj_bounds(valid_idxs[0])
		if bool(info.get("ok", false)):
			_ruler_obj_xf = info["xf"]
			_ruler_obj_bb = info["bb"]
			_ruler_obj_name = str(info.get("name", I18nScript.t("Object")))
			_ruler_state = 3
			_ruler_last_sig = ""
			_ruler_update_3d()
			_ruler_update_panel_ui()
			return
	_ruler_obj_xf = Transform3D.IDENTITY
	_ruler_obj_bb = merged
	_ruler_obj_name = (I18nScript.t("Selected: %d pcs") % count) if count > 1 else I18nScript.t("Object")
	_ruler_state = 3
	_ruler_last_sig = ""
	_ruler_update_3d()
	_ruler_update_panel_ui()

func _ruler_click(shift_pressed: bool) -> void:
	if _ruler_obj_mode and not shift_pressed:
		_toggle_select()
		_ruler_last_sel_sig = _sel_sig()
		if _selected.is_empty():
			_ruler_clear()
			_say(I18nScript.t("Aim at an object to measure its dimensions"), 2.0)
		else:
			_ruler_measure_selection()
		return
	var pick := _ruler_pick_point()
	if shift_pressed:
		var idx: int = int(pick.get("obj_idx", -1))
		if idx < 0:
			if not _selected.is_empty():
				_ruler_measure_selection()
			else:
				_say(I18nScript.t("Aim at an object to measure its dimensions"), 2.0)
			return
		var info := _ruler_obj_bounds(idx)
		if not bool(info.get("ok", false)):
			return
		_ruler_obj_xf = info["xf"]
		_ruler_obj_bb = info["bb"]
		_ruler_obj_name = str(info.get("name", I18nScript.t("Object")))
		_ruler_state = 3
		_ruler_last_sig = ""
		_ruler_update_3d()
		_ruler_update_panel_ui()
		return
	if not bool(pick.get("ok", false)):
		return
	var pt: Vector3 = pick["pos"]
	if _ruler_state == 1:
		_ruler_b = pt
		_ruler_state = 2
	else:
		_ruler_a = pt
		_ruler_b = pt
		_ruler_state = 1
	_ruler_last_sig = ""
	_ruler_update_3d()
	_ruler_update_panel_ui()

func _ruler_process() -> void:
	if _ui_mode != UI.NONE and _ui_mode != UI.LAYERS:
		if is_instance_valid(_ruler_root):
			_ruler_root.visible = false
		return
	_ruler_ensure_nodes()
	_ruler_root.visible = true
	var cur_ss := _sel_sig()
	if cur_ss != _ruler_last_sel_sig:
		_ruler_last_sel_sig = cur_ss
		if not _selected.is_empty():
			_ruler_measure_selection()
		elif _ruler_state == 3:
			_ruler_clear()
	var pick := _ruler_pick_point()
	if is_instance_valid(_ruler_marker_hover):
		if bool(pick.get("ok", false)) and is_instance_valid(_cam):
			var hp: Vector3 = pick["pos"]
			var cp := _cam.global_position if _cam.is_inside_tree() else _cam.position
			var sc: float = clampf(cp.distance_to(hp) * 0.009, 0.04, 0.45)
			if bool(pick.get("snapped_v", false)):
				sc *= 1.35
			_ruler_marker_hover.position = hp
			_ruler_marker_hover.scale = Vector3.ONE * sc
			_ruler_marker_hover.visible = true
		else:
			_ruler_marker_hover.visible = false
	if _ruler_state == 1 and bool(pick.get("ok", false)):
		_ruler_b = pick["pos"]
	_ruler_update_3d()
	if _ruler_state == 1:
		_ruler_update_panel_ui()

func _ruler_orient_beam(mi: MeshInstance3D, p0: Vector3, p1: Vector3, radius: float) -> void:
	if not is_instance_valid(mi):
		return
	var diff := p1 - p0
	var dist := diff.length()
	if dist <= 0.002:
		mi.visible = false
		return
	var dir := diff / dist
	var up_ref := Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.999 else Vector3.UP
	var bx := dir.cross(up_ref).normalized()
	var bz := bx.cross(dir).normalized()
	mi.transform = Transform3D(Basis(bx * radius, dir * dist, bz * radius), (p0 + p1) * 0.5)
	mi.visible = true

func _ruler_place_badge(badge: PanelContainer, lbl: Label, world_pt: Vector3, text_val: String, offset_px: Vector2, avoid_rects: Array = []) -> Rect2:
	if not is_instance_valid(badge) or not is_instance_valid(lbl):
		return Rect2()
	lbl.text = text_val
	if not is_instance_valid(_cam) or not _cam.is_inside_tree() or _cam.is_position_behind(world_pt):
		badge.visible = false
		return Rect2()
	var vp_rect := get_viewport().get_visible_rect()
	var sz := badge.get_combined_minimum_size()
	var sp := _cam.unproject_position(world_pt) + offset_px
	var pos := sp - sz * 0.5
	pos.x = clampf(pos.x, 12.0, maxf(12.0, vp_rect.size.x - sz.x - 12.0))
	pos.y = clampf(pos.y, 12.0, maxf(12.0, vp_rect.size.y - sz.y - 12.0))
	var r := Rect2(pos, sz)
	var nudge_dir := offset_px.normalized()
	if nudge_dir.length_squared() < 0.01:
		nudge_dir = Vector2(0.0, 1.0)
	for _k in range(3):
		var hit := false
		for ar in avoid_rects:
			if (ar is Rect2) and (ar as Rect2).has_area() and r.intersects(ar as Rect2):
				pos += nudge_dir * (sz.y + 8.0)
				pos.x = clampf(pos.x, 12.0, maxf(12.0, vp_rect.size.x - sz.x - 12.0))
				pos.y = clampf(pos.y, 12.0, maxf(12.0, vp_rect.size.y - sz.y - 12.0))
				r = Rect2(pos, sz)
				hit = true
				break
		if not hit:
			break
	badge.position = pos
	badge.size = sz
	badge.visible = true
	return r

func _ruler_screen_seg_len(p0: Vector3, p1: Vector3) -> float:
	if not is_instance_valid(_cam) or not _cam.is_inside_tree():
		return 100.0
	if _cam.is_position_behind(p0) and _cam.is_position_behind(p1):
		return 0.0
	return _cam.unproject_position(p0).distance_to(_cam.unproject_position(p1))

func _ruler_update_3d() -> void:
	if not is_instance_valid(_ruler_root) or not is_instance_valid(_cam):
		return
	var cam_pos := _cam.global_position if _cam.is_inside_tree() else _cam.position
	if _ruler_state == 1 or _ruler_state == 2:
		if is_instance_valid(_ruler_box_mi): _ruler_box_mi.visible = false
		var sa: float = clampf(cam_pos.distance_to(_ruler_a) * 0.011, 0.05, 0.55)
		var sb: float = clampf(cam_pos.distance_to(_ruler_b) * 0.011, 0.05, 0.55)
		_ruler_marker_a.position = _ruler_a
		_ruler_marker_a.scale = Vector3.ONE * sa
		_ruler_marker_a.visible = true
		_ruler_marker_b.position = _ruler_b
		_ruler_marker_b.scale = Vector3.ONE * sb
		_ruler_marker_b.visible = true

		var diff := _ruler_b - _ruler_a
		var dist := diff.length()
		var mid := (_ruler_a + _ruler_b) * 0.5
		var mid_cam_d := cam_pos.distance_to(mid)
		var r_core: float = clampf(mid_cam_d * 0.0032, 0.014, 0.22)
		_ruler_orient_beam(_ruler_beam_ol, _ruler_a, _ruler_b, r_core * 1.55)
		_ruler_orient_beam(_ruler_beam_mi, _ruler_a, _ruler_b, r_core)

		var perp := Vector2(0.0, -30.0)
		if _cam.is_inside_tree() and not _cam.is_position_behind(_ruler_a) and not _cam.is_position_behind(_ruler_b):
			var s_dir := _cam.unproject_position(_ruler_b) - _cam.unproject_position(_ruler_a)
			if s_dir.length_squared() > 4.0:
				var n2 := Vector2(-s_dir.y, s_dir.x).normalized()
				if n2.y > 0.0:
					n2 = -n2
				perp = n2 * 30.0
		var used_rects: Array = []
		var main_rect := _ruler_place_badge(_ruler_badge_main, _ruler_badge_main_lbl, mid, I18nScript.t("%.2f m") % dist, perp)
		if main_rect.has_area():
			used_rects.append(main_rect)

		var ax_count := int(absf(diff.x) > 0.05) + int(absf(diff.y) > 0.05) + int(absf(diff.z) > 0.05)
		var has_multi := ax_count > 1
		var r_ax := r_core * 0.62
		var px := Vector3(_ruler_b.x, _ruler_a.y, _ruler_a.z)
		var py := Vector3(_ruler_b.x, _ruler_b.y, _ruler_a.z)
		if has_multi and absf(diff.x) > 0.05:
			_ruler_orient_beam(_ruler_ax_x, _ruler_a, px, r_ax)
			if _ruler_screen_seg_len(_ruler_a, px) >= 28.0:
				var rx := _ruler_place_badge(_ruler_badge_x, _ruler_badge_x_lbl, (_ruler_a + px) * 0.5, I18nScript.t("%.2f m") % absf(diff.x), Vector2(0.0, 22.0), used_rects)
				if rx.has_area(): used_rects.append(rx)
			elif is_instance_valid(_ruler_badge_x):
				_ruler_badge_x.visible = false
		else:
			if is_instance_valid(_ruler_ax_x): _ruler_ax_x.visible = false
			if is_instance_valid(_ruler_badge_x): _ruler_badge_x.visible = false

		if has_multi and absf(diff.y) > 0.05:
			_ruler_orient_beam(_ruler_ax_y, px, py, r_ax)
			if _ruler_screen_seg_len(px, py) >= 24.0:
				var ry := _ruler_place_badge(_ruler_badge_y, _ruler_badge_y_lbl, (px + py) * 0.5, I18nScript.t("%.2f m") % absf(diff.y), Vector2(28.0, 0.0), used_rects)
				if ry.has_area(): used_rects.append(ry)
			elif is_instance_valid(_ruler_badge_y):
				_ruler_badge_y.visible = false
		else:
			if is_instance_valid(_ruler_ax_y): _ruler_ax_y.visible = false
			if is_instance_valid(_ruler_badge_y): _ruler_badge_y.visible = false

		if has_multi and absf(diff.z) > 0.05:
			_ruler_orient_beam(_ruler_ax_z, py, _ruler_b, r_ax)
			if _ruler_screen_seg_len(py, _ruler_b) >= 28.0:
				_ruler_place_badge(_ruler_badge_z, _ruler_badge_z_lbl, (py + _ruler_b) * 0.5, I18nScript.t("%.2f m") % absf(diff.z), Vector2(22.0, 18.0), used_rects)
			elif is_instance_valid(_ruler_badge_z):
				_ruler_badge_z.visible = false
		else:
			if is_instance_valid(_ruler_ax_z): _ruler_ax_z.visible = false
			if is_instance_valid(_ruler_badge_z): _ruler_badge_z.visible = false
	elif _ruler_state == 3:
		_ruler_beam_mi.visible = false
		_ruler_beam_ol.visible = false
		_ruler_ax_x.visible = false
		_ruler_ax_y.visible = false
		_ruler_ax_z.visible = false
		_ruler_marker_a.visible = false
		_ruler_marker_b.visible = false
		var sig_b := "B|%s|%s|%s" % [_ruler_obj_xf.origin, _ruler_obj_bb.position, _ruler_obj_bb.size]
		if sig_b != _ruler_last_sig:
			_ruler_last_sig = sig_b
			var im_b := _ruler_box_mi.mesh as ImmediateMesh
			im_b.clear_surfaces()
			var p0 := _ruler_obj_bb.position
			var p1 := _ruler_obj_bb.position + _ruler_obj_bb.size
			var c := [
				_ruler_obj_xf * Vector3(p0.x, p0.y, p0.z),
				_ruler_obj_xf * Vector3(p1.x, p0.y, p0.z),
				_ruler_obj_xf * Vector3(p1.x, p0.y, p1.z),
				_ruler_obj_xf * Vector3(p0.x, p0.y, p1.z),
				_ruler_obj_xf * Vector3(p0.x, p1.y, p0.z),
				_ruler_obj_xf * Vector3(p1.x, p1.y, p0.z),
				_ruler_obj_xf * Vector3(p1.x, p1.y, p1.z),
				_ruler_obj_xf * Vector3(p0.x, p1.y, p1.z),
			]
			var edges := [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]
			im_b.surface_begin(Mesh.PRIMITIVE_LINES)
			for e in edges:
				im_b.surface_add_vertex(c[e[0]])
				im_b.surface_add_vertex(c[e[1]])
			im_b.surface_end()
		_ruler_box_mi.visible = true
		var sz := _ruler_obj_bb.size
		var bp0 := _ruler_obj_bb.position
		var bp1 := bp0 + sz
		var bc := _ruler_obj_bb.get_center()
		var top_p := _ruler_obj_xf * Vector3(bc.x, bp1.y, bc.z)
		var used_b: Array = []
		var mr := _ruler_place_badge(_ruler_badge_main, _ruler_badge_main_lbl, top_p, I18nScript.t("%.2f × %.2f × %.2f m") % [sz.x, sz.y, sz.z], Vector2(0.0, -28.0))
		if mr.has_area(): used_b.append(mr)
		var rx_b := _ruler_place_badge(_ruler_badge_x, _ruler_badge_x_lbl, _ruler_obj_xf * Vector3(bc.x, bp0.y, bp1.z), I18nScript.t("%.2f m") % sz.x, Vector2(0.0, 18.0), used_b)
		if rx_b.has_area(): used_b.append(rx_b)
		var ry_b := _ruler_place_badge(_ruler_badge_y, _ruler_badge_y_lbl, _ruler_obj_xf * Vector3(bp1.x, bc.y, bp1.z), I18nScript.t("%.2f m") % sz.y, Vector2(26.0, 0.0), used_b)
		if ry_b.has_area(): used_b.append(ry_b)
		_ruler_place_badge(_ruler_badge_z, _ruler_badge_z_lbl, _ruler_obj_xf * Vector3(bp1.x, bp0.y, bc.z), I18nScript.t("%.2f m") % sz.z, Vector2(18.0, 18.0), used_b)
	else:
		_ruler_beam_mi.visible = false
		_ruler_beam_ol.visible = false
		_ruler_ax_x.visible = false
		_ruler_ax_y.visible = false
		_ruler_ax_z.visible = false
		_ruler_box_mi.visible = false
		_ruler_marker_a.visible = false
		_ruler_marker_b.visible = false
		_ruler_hide_badges()

func _ruler_update_panel_ui() -> void:
	if is_instance_valid(_ruler_btn_pts):
		_ruler_btn_pts.theme_type_variation = &"ButtonSecondary" if _ruler_obj_mode else &"ButtonPrimary"
	if is_instance_valid(_ruler_btn_obj):
		_ruler_btn_obj.theme_type_variation = &"ButtonPrimary" if _ruler_obj_mode else &"ButtonSecondary"
	if is_instance_valid(_ruler_snap_cb):
		_ruler_snap_cb.set_pressed_no_signal(_ruler_snap_vertex)
	if is_instance_valid(_ruler_reset_btn):
		_ruler_reset_btn.disabled = (_ruler_state == 0)
	if not is_instance_valid(_ruler_hero_lbl):
		return
	if _ruler_state == 1 or _ruler_state == 2:
		var d := _ruler_b - _ruler_a
		var dist := d.length()
		var horiz := Vector2(d.x, d.z).length()
		_ruler_hero_lbl.text = I18nScript.t("%.2f m") % dist
		_ruler_sub_lbl.text = I18nScript.t("Direct · click to lock") if _ruler_state == 1 else I18nScript.t("Locked · click to start a new measurement")
		var has_h := absf(d.y) > 0.05 and horiz > 0.05
		_ruler_row_horiz.visible = has_h
		if has_h:
			_ruler_val_horiz.text = I18nScript.t("%.2f m") % horiz
		_ruler_lbl_x_name.text = I18nScript.t("Red line")
		_ruler_lbl_y_name.text = I18nScript.t("Height (green)")
		_ruler_lbl_z_name.text = I18nScript.t("Blue line")
		_ruler_row_x.visible = absf(d.x) > 0.01
		_ruler_val_x.text = I18nScript.t("%.2f m") % absf(d.x)
		_ruler_row_y.visible = absf(d.y) > 0.01
		_ruler_val_y.text = I18nScript.t("%.2f m") % absf(d.y)
		_ruler_row_z.visible = absf(d.z) > 0.01
		_ruler_val_z.text = I18nScript.t("%.2f m") % absf(d.z)
	elif _ruler_state == 3:
		var sz := _ruler_obj_bb.size
		_ruler_hero_lbl.text = I18nScript.t("%.2f × %.2f × %.2f m") % [sz.x, sz.y, sz.z]
		_ruler_sub_lbl.text = I18nScript.t("Object: %s") % _ruler_obj_name
		_ruler_row_horiz.visible = false
		_ruler_lbl_x_name.text = I18nScript.t("Width (red)")
		_ruler_lbl_y_name.text = I18nScript.t("Height (green)")
		_ruler_lbl_z_name.text = I18nScript.t("Length (blue)")
		_ruler_row_x.visible = true
		_ruler_val_x.text = I18nScript.t("%.2f m") % sz.x
		_ruler_row_y.visible = true
		_ruler_val_y.text = I18nScript.t("%.2f m") % sz.y
		_ruler_row_z.visible = true
		_ruler_val_z.text = I18nScript.t("%.2f m") % sz.z
	else:
		_ruler_hero_lbl.text = I18nScript.t("Select an object") if _ruler_obj_mode else I18nScript.t("Select a point")
		_ruler_sub_lbl.text = I18nScript.t("LMB — 1 object · Ctrl+LMB / H — multiple") if _ruler_obj_mode else I18nScript.t("Click 1 — start · Ctrl+LMB — measure multiple")
		_ruler_row_horiz.visible = false
		_ruler_row_x.visible = false
		_ruler_row_y.visible = false
		_ruler_row_z.visible = false
