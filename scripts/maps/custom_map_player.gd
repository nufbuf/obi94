extends Node3D

const I18nScript = preload("res://scripts/core/i18n.gd")

const IO = preload("res://scripts/maps/custom_map_io.gd")
const PreviewTrashHelper = preload("res://scripts/ui/preview_trash_helper.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const TrustStore = preload("res://scripts/maps/trust_store.gd")
const ARENA = preload("res://maps/test_arena/map.tscn")
const LoadingOverlayScript = preload("res://scripts/ui/loading_overlay.gd")
const FreezeSoloControllerScript = preload("res://scripts/world/freeze_solo_controller.gd")
const NET_HASH_PREFIX: String = "@hash:"
const NET_CACHE_DIR: String = "user://net_maps/"

var _arena: Node3D = null

func get_ball_spawn(type: String) -> Vector3:
	if is_instance_valid(_arena) and _arena.has_method("get_ball_spawn"):
		return _arena.get_ball_spawn(type)
	return Vector3(0.0, 7.5, 0.0)

func _ready() -> void:
	IO.set_runtime_game_mode(true)
	var gl: Node = get_node_or_null("/root/GameLog")
	get_viewport().use_occlusion_culling = true
	var is_simple_flight: bool = (IO.pending_mode == "play" and IO.pending_simple_flight)
	IO.pending_simple_flight = false
	var builtin: bool = IO.pending_path == IO.BUILTIN
	var extra_builtin: bool = IO.is_extra_builtin_id(IO.pending_path)
	if builtin:
		PreviewTrashHelper.touch_recent_map(IO.BUILTIN)
	elif extra_builtin:
		PreviewTrashHelper.touch_recent_map(IO.pending_path)
	elif IO.pending_mode != "net" and not IO.pending_path.is_empty():
		PreviewTrashHelper.touch_recent_map(IO.pending_path)
	if gl:
		gl.info(&"MAP", "map_player_start", {"builtin": builtin or extra_builtin, "mode": IO.pending_mode, "path": IO.pending_path})
	var load_title: String = I18nScript.t("LOADING ARENA") if (builtin or extra_builtin) else I18nScript.t("LOADING MAP")
	var init_status: String = I18nScript.t("Preparing standard arena...") if (builtin or extra_builtin) else I18nScript.t("Reading map file...")
	await LoadingOverlayScript.show_and_present(load_title, init_status, 10.0)
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	var data: Dictionary = {}
	if builtin:
		data = IO.builtin_map()
		LoadingOverlayScript.update_progress(45.0, I18nScript.t("Preparing standard arena..."))
	elif extra_builtin:
		data = IO.load_builtin_map(IO.pending_path)
		LoadingOverlayScript.update_progress(45.0, I18nScript.t("Preparing standard map..."))
	else:
		if IO.pending_mode == "net":
			var opt_pj: String = IO.pending_json
			if opt_pj.begins_with(NET_HASH_PREFIX):
				var opt_hp: String = opt_pj.substr(NET_HASH_PREFIX.length())
				data = await _opt_load_threaded(func() -> Dictionary: return _opt2_read_net_cache(opt_hp))
				if data.get("parts") is Dictionary:
					PartLib.set_parts(data["parts"])
			else:
				data = await _opt_load_threaded(func() -> Dictionary: return IO.opt_parse_net(opt_pj))
		else:
			var opt_pp: String = IO.pending_path
			data = await _opt_load_threaded(func() -> Dictionary: return IO.opt_read_compiled(opt_pp))
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	if data.is_empty():
		if gl:
			gl.error(&"MAP", "map_player_load_empty", {"mode": IO.pending_mode, "path": IO.pending_path})
		LoadingOverlayScript.hide_loading()
		get_tree().change_scene_to_file(IO.MAIN_MENU)
		return
	await LoadingOverlayScript.update_and_present(60.0, I18nScript.t("Checking map parts..."))
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	var opt2_warn: String = IO.opt2_parts_setup(data)
	if opt2_warn != "" and gl:
		gl.warn(&"MAP", "map_player_parts_warn", {"warn": opt2_warn})
	if not IO.opt2_no_limit and IO.opt2_inst_count(data["objects"]) > IO.OPT2_MAX_INST:
		LoadingOverlayScript.hide_loading()
		await _opt2_refuse(I18nScript.t("Map rejected: too many part instances (limit %d)") % IO.OPT2_MAX_INST)
		return
	await LoadingOverlayScript.update_and_present(62.0, I18nScript.t("Preparing arena..."))
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	var arena = ARENA.instantiate()
	var map_name_str: String = str(data.get("name", I18nScript.t("Custom map")))
	var map_p: String = IO.pending_path if not builtin else IO.BUILTIN
	arena.custom_mode = true
	arena.defer_custom_build = true
	var gr_node = get_node_or_null("/root/GameRules")
	var is_ff_map: bool = (map_p == "builtin:free_flight")
	if is_ff_map and gr_node != null and not is_simple_flight:
		var is_other_mode: bool = (gr_node.has_method("is_duel") and gr_node.is_duel()) or (gr_node.has_method("is_freeze_tag") and gr_node.is_freeze_tag())
		if not is_other_mode and "play_mode" in gr_node:
			gr_node.play_mode = gr_node.PlayMode.FREE_FLIGHT
	var is_ff: bool = is_ff_map or (IO.get_map_type(data) == IO.MAP_TYPE_FREE_FLIGHT) or (gr_node != null and gr_node.has_method("is_free_flight") and gr_node.is_free_flight())
	var is_special_mode: bool = is_ff or (gr_node != null and gr_node.has_method("is_freeze_tag") and gr_node.is_freeze_tag())
	arena.simple_flight_hud = is_simple_flight or is_ff
	if is_simple_flight:
		arena.set_meta("demo_record_context", "workshop_flight")
		set_meta("demo_record_context", "workshop_flight")
	arena.duel_mode = (not is_special_mode) and ((IO.get_map_type(data) == IO.MAP_TYPE_DUEL) or (gr_node != null and gr_node.has_method("is_duel") and gr_node.is_duel()))
	arena.freeze_mode = (not is_ff) and ((IO.get_map_type(data) == IO.MAP_TYPE_FREEZE) or (gr_node != null and gr_node.has_method("is_freeze_tag") and gr_node.is_freeze_tag()))
	arena.set_meta("custom_map_name", map_name_str)
	arena.set_meta("custom_map_path", map_p)
	arena.set_meta("custom_map_data", data)
	set_meta("custom_map_name", map_name_str)
	set_meta("custom_map_path", map_p)
	set_meta("custom_map_data", data)
	arena.no_std_light = bool(data.get("no_std_light", false))
	arena.custom_objects = data["objects"]
	arena.custom_decals = data.get("decals", []) if data.get("decals") is Array else []
	arena.apply_custom_world_config(data)
	_arena = arena
	var _pre_drone: Resource = null
	var _pre_ball: Resource = null
	add_child(arena)
	var built_ok: bool = await IO.build_all_async(arena, data["objects"], get_tree(), false, false, func(ratio: float, step_txt: String) -> void:
		LoadingOverlayScript.update_progress(64.0 + ratio * 28.0, step_txt)
	)
	if not built_ok or not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	if not arena.custom_decals.is_empty():
		LoadingOverlayScript.update_progress(93.0, I18nScript.t("Placing decals..."))
		await IO.build_decals_async(arena, arena.custom_decals, get_tree(), false)
		if not is_inside_tree():
			LoadingOverlayScript.hide_loading()
			return
	if data.has("arena_themes") and data["arena_themes"] is Dictionary:
		ArenaThemes.apply_map_themes(arena, data["arena_themes"])
	_pre_drone = await LoadingOverlayScript.load_resource_threaded("res://scenes/player_drone.tscn", I18nScript.t("Loading drone model"), 94.0, 97.0)
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	if not arena.duel_mode and not arena.simple_flight_hud and (gr_node == null or not gr_node.has_method("has_ball_and_goals") or gr_node.has_ball_and_goals()):
		_pre_ball = await LoadingOverlayScript.load_resource_threaded("res://scenes/world/football_ball.tscn", I18nScript.t("Preparing ball"), 97.0, 98.5)
		if not is_inside_tree():
			LoadingOverlayScript.hide_loading()
			return
	await LoadingOverlayScript.update_and_present(99.0, I18nScript.t("Spawning drone and starting match..."))
	if not is_inside_tree():
		LoadingOverlayScript.hide_loading()
		return
	_prepare_freeze_spawns_if_needed(arena, gr_node)
	arena.finish_gameplay_setup()
	_refresh_freeze_minimap_if_needed(arena, gr_node)
	LoadingOverlayScript.update_progress(100.0, I18nScript.t("Ready!"))
	LoadingOverlayScript.hide_loading()

	if has_node("/root/TeamScoreManager"):
		var ts = get_node("/root/TeamScoreManager")
		ts.side_swap_enabled = false
		if arena.duel_mode:
			var gr_p = get_node_or_null("/root/GameRules")
			if gr_p:
				gr_p.play_mode = gr_p.PlayMode.DUEL
			if ts.is_match_active:
				ts.reinit_duel_zone()
			else:
				ts.start_match()
			var pd = arena.get_node_or_null("PlayerDrone")
			if pd and pd.has_method("_find_spawn_transform"):
				var sp_t: Transform3D = pd._find_spawn_transform(pd.current_team)
				pd.spawn_transform = sp_t
				pd.global_transform = sp_t
				if pd.has_method("reset_drone"):
					pd.reset_drone(false)
			for bot in get_tree().get_nodes_in_group("fpv_bots"):
				if is_instance_valid(bot) and "proxy" in bot and is_instance_valid(bot.proxy) and bot.proxy is Node3D:
					var bot_pos: Vector3 = (bot.proxy as Node3D).global_position
					if ts.has_method("is_point_in_duel_safe_zone") and not ts.is_point_in_duel_safe_zone(bot_pos, 1.0) and bot.has_method("_respawn"):
						bot._respawn()

	var hud := CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	var sig_st: String = str(data.get("_sig_status", AuthorCrypto.SIG_UNSIGNED))
	var aid: String = str(data.get("_author_id", ""))
	var csha: String = str(data.get("_content_sha", ""))
	var code_txt: String = AuthorCrypto.format_code(csha, 4, 8) if not csha.is_empty() else "-"
	var trust: Dictionary = TrustStore.check_and_remember("map", str(data.get("name", "")), str(data.get("creator", "")), sig_st, aid, csha, bool(data.get("protected", false)))
	var badge: String = ""
	if sig_st == AuthorCrypto.SIG_VALID:
		badge = I18nScript.t("Signature OK (ID: %s) | Code: %s") % [AuthorCrypto.format_code(aid), code_txt]
	elif sig_st == AuthorCrypto.SIG_INVALID:
		badge = I18nScript.t("SIGNATURE INVALID! | Code: %s") % code_txt
	else:
		badge = I18nScript.t("Unsigned | Code: %s") % code_txt
	var map_summary := I18nScript.t("%s — author: %s | %s") % [str(data["name"]), str(data["creator"]), badge]
	if arena:
		arena.set_meta("map_info_summary", map_summary)
		var pd_node = arena.get_node_or_null("PlayerDrone")
		if pd_node:
			pd_node.set_meta("map_info_summary", map_summary)
	var warn_y := 14.0
	if bool(trust.get("conflict", false)) or (bool(trust.get("updated", false)) and str(trust.get("reason", "")) != ""):
		var tl := Label.new()
		tl.text = str(trust["reason"])
		tl.position = Vector2(12.0, warn_y)
		tl.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3) if bool(trust.get("conflict", false)) else Color(1.0, 0.85, 0.35))
		hud.add_child(tl)
		warn_y += 24.0
	if opt2_warn != "":
		var wl := Label.new()
		wl.text = opt2_warn
		wl.position = Vector2(12.0, warn_y)
		hud.add_child(wl)

func _prepare_freeze_spawns_if_needed(arena: Node3D, gr_node: Node) -> void:
	if arena == null or not is_instance_valid(arena):
		return
	if gr_node == null or not gr_node.has_method("is_freeze_tag") or not gr_node.is_freeze_tag():
		return
	var spawns_node: Node = arena.get_node_or_null("Spawns")
	if spawns_node == null:
		return
	var world_ref: World3D = arena.get_world_3d() if arena.is_inside_tree() else null
	for team_n in ["blue", "orange"]:
		var fallbacks: Array[Transform3D] = []
		for i in range(1, 5):
			var mk := spawns_node.get_node_or_null("%s_%d" % [team_n, i]) as Node3D
			if mk != null:
				fallbacks.append(mk.global_transform if mk.is_inside_tree() else mk.transform)
		var resolved: Array[Transform3D] = FreezeSoloControllerScript.build_team_spawn_positions(get_tree(), world_ref, team_n, 4, fallbacks)
		for i in range(mini(4, resolved.size())):
			var mk_out := spawns_node.get_node_or_null("%s_%d" % [team_n, i + 1]) as Node3D
			if mk_out != null:
				mk_out.global_transform = resolved[i]


func _refresh_freeze_minimap_if_needed(arena: Node3D, gr_node: Node) -> void:
	if arena == null or not is_instance_valid(arena):
		return
	if gr_node == null or not gr_node.has_method("is_freeze_tag") or not gr_node.is_freeze_tag():
		return
	var pd: Node = arena.get_node_or_null("PlayerDrone")
	if pd != null and pd.get("freeze_hud") != null:
		var fhud: Node = pd.get("freeze_hud")
		if fhud.get("minimap") != null and fhud.minimap.has_method("rebuild_map_cache"):
			fhud.minimap.rebuild_map_cache(arena)


func _opt2_refuse(msg: String) -> void:
	var gl: Node = get_node_or_null("/root/GameLog")
	if gl:
		gl.warn(&"MAP", "map_player_refused", {"reason": msg})
	var cl := CanvasLayer.new()
	cl.layer = 60
	add_child(cl)
	var lb := Label.new()
	lb.text = msg
	lb.position = Vector2(40.0, 40.0)
	cl.add_child(lb)
	await get_tree().create_timer(3.5).timeout
	get_tree().change_scene_to_file(IO.MAIN_MENU)

func _exit_tree() -> void:
	if not is_instance_valid(_arena):
		LoadingOverlayScript.hide_loading()

func _opt_load_threaded(job: Callable) -> Dictionary:
	var out: Variant = await LoadingOverlayScript.run_threaded(job, I18nScript.t("Reading and unpacking map"), 15.0, 50.0)
	return out if out is Dictionary else {}

func _opt2_read_net_cache(h: String) -> Dictionary:
	if h.length() != 64 or not h.is_valid_hex_number(false):
		return {}
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(NET_CACHE_DIR + h)
	if bytes.is_empty() or bytes.size() > ObiContainer.MAX_FILE:
		return {}
	if ObiContainer.hash_bytes(bytes).to_lower() != h:
		return {}
	if ObiContainer.is_container(bytes):
		var u: Dictionary = ObiContainer.unpack(bytes)
		if not bool(u.get("ok", false)):
			return {}
		var pl = u.get("payload")
		if pl is Dictionary and pl.get("map") is Dictionary:
			pl = pl["map"]
		if pl is Dictionary and pl.get("objects") is Array:
			return pl
		return {}
	return IO.opt_parse_net(bytes.get_string_from_utf8())