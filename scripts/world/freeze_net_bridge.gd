class_name FreezeNetBridge
extends Node

# ==============================================================================
# FreezeNetBridge: Сетевой мост режима «Заморозка» (П5б, Этап 5)
# Связывает NetworkManager.freeze_tag_manager с локальным дроном, прокси,
# ботами, 3D-эффектами, звуками и записью демо на хосте и всех клиентах.
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const CombatVfxScript = preload("res://scripts/world/combat_vfx.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const FreezeSoloControllerScript = preload("res://scripts/world/freeze_solo_controller.gd")
const FreezeTagManagerScript = preload("res://game/freeze_tag_manager.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var mgr: Node = null
var _drone: Node = null
var _nm: Node = null
var _last_round_handled: int = 0
var _last_countdown_sec: int = -1
var _last_headstart_sec: int = -1
var _cached_sfx: Node = null
var _bot_brains_by_proxy_id: Dictionary = {}


func _get_sfx() -> Node:
	if _cached_sfx != null and is_instance_valid(_cached_sfx):
		return _cached_sfx
	if not is_inside_tree():
		return null
	_cached_sfx = get_node_or_null("/root/SfxService")
	return _cached_sfx


func setup(p_drone: Node, p_nm: Node) -> void:
	cleanup()
	_drone = p_drone
	_nm = p_nm
	_last_round_handled = 0
	_last_countdown_sec = -1
	_last_headstart_sec = -1
	if _nm == null or not is_instance_valid(_nm):
		return
	if _nm.has_method("ensure_freeze_tag_manager"):
		mgr = _nm.ensure_freeze_tag_manager()
	else:
		mgr = _nm.get("freeze_tag_manager")
	if mgr == null or not is_instance_valid(mgr):
		return

	var st_svc: Node = get_node_or_null("/root/StatsService")
	if st_svc != null and st_svc.has_method("attach_freeze_tag_manager"):
		st_svc.attach_freeze_tag_manager(mgr)

	_bind_signals()
	if _drone != null and is_instance_valid(_drone):
		if _drone.has_method("set_freeze_tag_manager"):
			_drone.set_freeze_tag_manager(mgr)
		var fhud: Node = _drone.get("freeze_hud")
		if fhud != null and fhud.get("minimap") != null and fhud.minimap.has_method("rebuild_map_cache"):
			fhud.minimap.rebuild_map_cache(_drone.get_parent())

	var r_idx: int = int(mgr.get("round_index")) if mgr.get("round_index") != null else 0
	var ph: int = int(mgr.get("phase")) if mgr.get("phase") != null else 0
	if r_idx > 0 and ph != FreezeTagManagerScript.RoundPhase.IDLE:
		var max_r: int = int(mgr.get("max_rounds")) if mgr.get("max_rounds") != null else GameRules.FREEZE_ROUNDS_DEFAULT
		var h_team: String = str(mgr.get("hunter_team")) if mgr.get("hunter_team") != null else "blue"
		_on_round_started(r_idx, max_r, h_team)


func cleanup() -> void:
	if mgr != null and is_instance_valid(mgr):
		var pairs: Array = [
			["player_frozen", Callable(self, "_on_player_frozen")],
			["unfreeze_progress_changed", Callable(self, "_on_unfreeze_progress_changed")],
			["unfreeze_checkpoint_reached", Callable(self, "_on_unfreeze_checkpoint_reached")],
			["unfreeze_flyby_triggered", Callable(self, "_on_unfreeze_flyby_triggered")],
			["anti_camping_changed", Callable(self, "_on_anti_camping_changed")],
			["player_unfrozen", Callable(self, "_on_player_unfrozen")],
			["player_died", Callable(self, "_on_player_died")],
			["player_respawned", Callable(self, "_on_player_respawned")],
			["runner_headstart_ended", Callable(self, "_on_runner_headstart_ended")],
			["round_started", Callable(self, "_on_round_started")],
			["round_ended", Callable(self, "_on_round_ended")],
		]
		for pair in pairs:
			var sig_name: String = str(pair[0])
			var cb: Callable = pair[1]
			if mgr.has_signal(sig_name) and mgr.is_connected(sig_name, cb):
				mgr.disconnect(sig_name, cb)
	mgr = null
	_bot_brains_by_proxy_id.clear()


func _exit_tree() -> void:
	cleanup()


func _bind_signals() -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	var pairs: Array = [
		["player_frozen", Callable(self, "_on_player_frozen")],
		["unfreeze_progress_changed", Callable(self, "_on_unfreeze_progress_changed")],
		["unfreeze_checkpoint_reached", Callable(self, "_on_unfreeze_checkpoint_reached")],
		["unfreeze_flyby_triggered", Callable(self, "_on_unfreeze_flyby_triggered")],
		["anti_camping_changed", Callable(self, "_on_anti_camping_changed")],
		["player_unfrozen", Callable(self, "_on_player_unfrozen")],
		["player_died", Callable(self, "_on_player_died")],
		["player_respawned", Callable(self, "_on_player_respawned")],
		["runner_headstart_ended", Callable(self, "_on_runner_headstart_ended")],
		["round_started", Callable(self, "_on_round_started")],
		["round_ended", Callable(self, "_on_round_ended")],
	]
	for pair in pairs:
		var sig_name: String = str(pair[0])
		var cb: Callable = pair[1]
		if mgr.has_signal(sig_name) and not mgr.is_connected(sig_name, cb):
			mgr.connect(sig_name, cb)


func _sync_bot_freeze_mgr(p: Node) -> void:
	var proxy_id: int = p.get_instance_id()
	if _bot_brains_by_proxy_id.has(proxy_id):
		var cached_brain = _bot_brains_by_proxy_id[proxy_id]
		if cached_brain != null and is_instance_valid(cached_brain) and cached_brain.get("_freeze_mgr") == mgr:
			return
		if cached_brain == null:
			return
	var brain: Node = p.get_node_or_null("BotBrain")
	if brain != null and brain.get("_freeze_mgr") == null and brain.has_method("set_freeze_manager"):
		brain.set_freeze_manager(mgr)
	_bot_brains_by_proxy_id[proxy_id] = brain


func _physics_process(_delta: float) -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	if get_tree() != null and get_tree().paused:
		return

	if _nm != null and is_instance_valid(_nm) and bool(_nm.get("is_host")) and _drone != null and is_instance_valid(_drone):
		var remotes = _drone.get("remote_drones")
		if remotes is Dictionary:
			for pid in remotes:
				var p = remotes[pid]
				if p == null or not is_instance_valid(p):
					continue
				_sync_bot_freeze_mgr(p)

	var sfx: Node = _get_sfx()
	if sfx == null:
		return
	var ph: int = int(mgr.get("phase"))
	if ph == FreezeTagManagerScript.RoundPhase.ROUND_COUNTDOWN:
		var cd_sec: int = int(ceil(float(mgr.get("phase_timer"))))
		if cd_sec >= 1 and cd_sec <= 3 and cd_sec != _last_countdown_sec:
			_last_countdown_sec = cd_sec
			if sfx.has_method("play_countdown_tick"):
				sfx.play_countdown_tick(1.0 + float(3 - cd_sec) * 0.08)
	else:
		_last_countdown_sec = -1
		if ph == FreezeTagManagerScript.RoundPhase.ROUND_PLAYING and float(mgr.get("runner_headstart_timer")) > 0.0:
			var hs_sec: int = int(ceil(float(mgr.get("runner_headstart_timer"))))
			if hs_sec >= 1 and hs_sec <= 3 and hs_sec != _last_headstart_sec:
				_last_headstart_sec = hs_sec
				if sfx.has_method("play_countdown_tick"):
					sfx.play_countdown_tick(1.12)
		else:
			_last_headstart_sec = -1


func _apply_round_role_colors(h_team: String) -> void:
	var norm_h: String = "orange" if h_team.to_lower() == "orange" else "blue"
	if _drone != null and is_instance_valid(_drone):
		if _drone.has_method("apply_freeze_role_color"):
			var l_team: String = str(_drone.get("current_team")) if _drone.get("current_team") != null else "blue"
			_drone.apply_freeze_role_color(l_team == norm_h)
		var remotes = _drone.get("remote_drones")
		if remotes is Dictionary:
			for pid in remotes:
				var proxy = remotes[pid]
				if proxy == null or not is_instance_valid(proxy):
					continue
				var p_team: String = str(proxy.get("team")) if proxy.get("team") != null else "orange"
				var role_key: String = "blue" if p_team == norm_h else "orange"
				var role_col: Color = RemoteDroneProxyScript.TEAM_COLORS.get(role_key, Color(0.15, 0.75, 1.0))
				if proxy.has_method("set_visual_color_override"):
					proxy.set_visual_color_override(role_col)
				elif proxy.has_method("set_team_color"):
					proxy.set_team_color(role_col)


func _on_round_started(r_idx: int, _max_r: int, h_team: String) -> void:
	if r_idx <= 0 or r_idx == _last_round_handled:
		return
	_last_round_handled = r_idx
	_last_countdown_sec = -1
	_last_headstart_sec = -1

	if _drone == null or not is_instance_valid(_drone):
		return

	if _nm != null and is_instance_valid(_nm) and _drone.has_method("_sync_remote_drone_proxies"):
		_drone._sync_remote_drone_proxies(_nm.players)

	var local_pid: int = int(_drone.get("net_peer_id"))
	var my_spawn_idx: int = 0
	if _nm != null and is_instance_valid(_nm) and _nm.players.has(local_pid):
		my_spawn_idx = int(_nm.players[local_pid].spawn_index)

	_drone.set("force_infinite_hp", false)
	_drone.set("is_in_home_base", false)
	if _drone.has_method("_find_spawn_transform"):
		_drone.set("spawn_transform", _drone._find_spawn_transform(str(_drone.get("current_team")), my_spawn_idx))
	if _drone.has_method("reset_drone"):
		_drone.reset_drone(true)
	if _nm != null and is_instance_valid(_nm) and bool(_nm.get("is_host")) and mgr != null:
		mgr.update_player_position(local_pid, (_drone as Node3D).global_position)

	var remotes = _drone.get("remote_drones")
	if remotes is Dictionary:
		for pid in remotes:
			var proxy = remotes[pid]
			if proxy == null or not is_instance_valid(proxy):
				continue
			var sp_idx: int = 0
			var p_team: String = str(proxy.get("team"))
			if _nm != null and is_instance_valid(_nm) and _nm.players.has(int(pid)):
				sp_idx = int(_nm.players[int(pid)].spawn_index)
				p_team = str(_nm.players[int(pid)].team)
			if _drone.has_method("_find_spawn_transform"):
				var sp_xf: Transform3D = _drone._find_spawn_transform(p_team, sp_idx)
				proxy.set("spawn_transform", sp_xf)
				if proxy.has_method("set_initial_transform"):
					proxy.set_initial_transform(sp_xf)
			var brain: Node = proxy.get_node_or_null("BotBrain")
			if brain != null and is_instance_valid(brain):
				if brain.has_method("set_freeze_manager"):
					brain.set_freeze_manager(mgr)
				if brain.has_method("reset_for_freeze_round"):
					brain.reset_for_freeze_round()
			elif proxy.has_method("reset_drone"):
				proxy.reset_drone(true)
			if _nm != null and is_instance_valid(_nm) and bool(_nm.get("is_host")) and mgr != null:
				mgr.update_player_position(int(pid), (proxy as Node3D).global_position)

	_apply_round_role_colors(h_team)


func _on_runner_headstart_ended(_r_idx: int, _h_team: String) -> void:
	var sfx: Node = get_node_or_null("/root/SfxService")
	if sfx != null and sfx.has_method("play_countdown_go"):
		sfx.play_countdown_go()


func _get_proxy_for_pid(pid: int) -> Node:
	if _drone == null or not is_instance_valid(_drone):
		return null
	var remotes = _drone.get("remote_drones")
	if remotes is Dictionary and remotes.has(pid):
		var p = remotes[pid]
		if p != null and is_instance_valid(p):
			return p
	return null


func _get_ice_sphere_for_pid(pid: int) -> Node:
	if _drone != null and is_instance_valid(_drone) and pid == int(_drone.get("net_peer_id")):
		var local_ice = _drone.get("local_ice_sphere")
		return local_ice if (local_ice != null and is_instance_valid(local_ice)) else null
	var proxy: Node = _get_proxy_for_pid(pid)
	if proxy != null:
		var p_ice = proxy.get("freeze_ice_sphere")
		return p_ice if (p_ice != null and is_instance_valid(p_ice)) else null
	return null


func _on_player_frozen(victim_id: int, hunter_id: int, frozen_pos: Vector3) -> void:
	var vfx_parent: Node = get_parent() if get_parent() != null else self
	CombatVfxScript.spawn_freeze_burst(vfx_parent, frozen_pos)
	var local_pid: int = int(_drone.get("net_peer_id")) if (_drone != null and is_instance_valid(_drone)) else -1
	var is_local: bool = (local_pid >= 0 and victim_id == local_pid)
	var is_local_hunter: bool = (local_pid >= 0 and hunter_id == local_pid and victim_id != local_pid)

	if _drone != null and is_instance_valid(_drone):
		var demo_rec = _drone.get("mod_demo")
		if demo_rec != null and demo_rec.has_method("add_event"):
			demo_rec.add_event("freeze", hunter_id, victim_id, frozen_pos, I18nScript.t("Freeze"))

	var sfx: Node = get_node_or_null("/root/SfxService")
	if is_local_hunter:
		if sfx != null:
			if sfx.has_method("play_freeze_hunter_catch"):
				sfx.play_freeze_hunter_catch()
			elif sfx.has_method("play_freeze_catch"):
				sfx.play_freeze_catch(frozen_pos, true)
		if _drone != null and is_instance_valid(_drone) and "_camera_trauma" in _drone:
			_drone.set("_camera_trauma", maxf(float(_drone.get("_camera_trauma")), 0.24))
	elif sfx != null and sfx.has_method("play_freeze_catch"):
		sfx.play_freeze_catch(frozen_pos, is_local)

	if is_local:
		if _drone.has_method("apply_local_freeze_state"):
			_drone.apply_local_freeze_state(true, frozen_pos, 0.0, 0.0)
		return

	var proxy: Node = _get_proxy_for_pid(victim_id)
	if proxy != null:
		if proxy is Node3D and frozen_pos != Vector3.ZERO:
			(proxy as Node3D).global_position = frozen_pos
			proxy.set("target_pos", frozen_pos)
		if proxy.has_method("set_frozen_state"):
			proxy.set_frozen_state(true, 0.0, 0.0)
		var brain: Node = proxy.get_node_or_null("BotBrain")
		if brain != null and is_instance_valid(brain) and brain.has_method("on_freeze_state_changed"):
			brain.on_freeze_state_changed(true, frozen_pos)


func _on_unfreeze_checkpoint_reached(victim_id: int, cp_idx: int, _progress: float) -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	var pdata: Dictionary = mgr.get_player_data(victim_id)
	var fpos: Vector3 = pdata.get("frozen_pos", Vector3.ZERO)
	var is_local_or_near: bool = false
	if _drone != null and is_instance_valid(_drone):
		var lpid: int = int(_drone.get("net_peer_id"))
		is_local_or_near = (victim_id == lpid) or ((_drone as Node3D).global_position.distance_to(fpos) <= GameRules.FREEZE_UNFREEZE_RADIUS + 2.0)
	var sfx: Node = get_node_or_null("/root/SfxService")
	if sfx != null and sfx.has_method("play_unfreeze_tick"):
		sfx.play_unfreeze_tick(fpos, is_local_or_near, 1.0 + 0.15 * float(cp_idx))
	var ice_node: Node = _get_ice_sphere_for_pid(victim_id)
	if ice_node != null and ice_node.has_method("flash_status_note"):
		var pct: int = 33 if cp_idx == 0 else 66
		ice_node.flash_status_note(I18nScript.t("✓ CHECKPOINT %d%%") % pct, Color(0.50, 0.96, 1.0, 1.0), 1.5)


func _on_unfreeze_flyby_triggered(victim_id: int, rescuer_id: int, boost: float, _progress: float) -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	var pdata: Dictionary = mgr.get_player_data(victim_id)
	var fpos: Vector3 = pdata.get("frozen_pos", Vector3.ZERO)
	var lpid: int = int(_drone.get("net_peer_id")) if (_drone != null and is_instance_valid(_drone)) else -1
	var is_near: bool = (victim_id == lpid) or (rescuer_id == lpid) or (_drone != null and is_instance_valid(_drone) and (_drone as Node3D).global_position.distance_to(fpos) <= GameRules.FREEZE_UNFREEZE_RADIUS + 4.0)
	var sfx: Node = get_node_or_null("/root/SfxService")
	if sfx != null and sfx.has_method("play_unfreeze_tick"):
		sfx.play_unfreeze_tick(fpos, is_near, 1.28)
	var ice_node: Node = _get_ice_sphere_for_pid(victim_id)
	if ice_node != null and ice_node.has_method("flash_status_note"):
		var pct_b: int = int(round(boost * 100.0))
		ice_node.flash_status_note(I18nScript.t("⚡ FLYBY +%d%%") % pct_b, Color(0.55, 1.0, 0.65, 1.0), 1.5)


func _on_anti_camping_changed(victim_id: int, active: bool) -> void:
	var ice_node: Node = _get_ice_sphere_for_pid(victim_id)
	if ice_node != null and ice_node.has_method("set_anti_camp_active"):
		ice_node.set_anti_camp_active(active)


func _on_unfreeze_progress_changed(victim_id: int, progress: float, _rescuer_count: int) -> void:
	if _drone != null and is_instance_valid(_drone) and victim_id == int(_drone.get("net_peer_id")):
		var ice_node = _drone.get("local_ice_sphere")
		if ice_node != null and is_instance_valid(ice_node) and ice_node.has_method("set_unfreeze_progress"):
			ice_node.set_unfreeze_progress(progress, true)
		return
	var proxy: Node = _get_proxy_for_pid(victim_id)
	if proxy != null and proxy.has_method("set_unfreeze_progress"):
		proxy.set_unfreeze_progress(progress)


func _on_player_unfrozen(victim_id: int, rescuer_ids: Array) -> void:
	var invuln: float = GameRules.FREEZE_POST_UNFREEZE_IMMUNITY_SEC
	var pdata: Dictionary = mgr.get_player_data(victim_id) if (mgr != null and is_instance_valid(mgr)) else {}
	var fpos: Vector3 = pdata.get("frozen_pos", Vector3.ZERO)
	var vfx_parent: Node = get_parent() if get_parent() != null else self
	CombatVfxScript.spawn_unfreeze_burst(vfx_parent, fpos)
	var lpid: int = int(_drone.get("net_peer_id")) if (_drone != null and is_instance_valid(_drone)) else -1
	var is_local: bool = (victim_id == lpid) or rescuer_ids.has(lpid)
	var sfx: Node = get_node_or_null("/root/SfxService")
	if sfx != null and sfx.has_method("play_unfreeze_complete"):
		sfx.play_unfreeze_complete(fpos, is_local)

	if _drone != null and is_instance_valid(_drone):
		var demo_rec = _drone.get("mod_demo")
		if demo_rec != null and demo_rec.has_method("add_event"):
			var actor_id: int = int(rescuer_ids[0]) if not rescuer_ids.is_empty() else -1
			demo_rec.add_event("unfreeze", actor_id, victim_id, fpos, I18nScript.t("Unfreeze"))

	if _drone != null and is_instance_valid(_drone) and victim_id == lpid:
		if _drone.has_method("apply_local_freeze_state"):
			_drone.apply_local_freeze_state(false, Vector3.ZERO, 0.0, invuln)
		return
	var proxy: Node = _get_proxy_for_pid(victim_id)
	if proxy != null:
		if proxy.has_method("set_frozen_state"):
			proxy.set_frozen_state(false, 0.0, invuln)
		var brain: Node = proxy.get_node_or_null("BotBrain")
		if brain != null and is_instance_valid(brain) and brain.has_method("on_freeze_state_changed"):
			brain.on_freeze_state_changed(false, Vector3.ZERO)


func _on_player_died(victim_id: int) -> void:
	var lpid: int = int(_drone.get("net_peer_id")) if (_drone != null and is_instance_valid(_drone)) else -1
	if victim_id == lpid:
		return
	var proxy: Node = _get_proxy_for_pid(victim_id)
	if proxy != null:
		if not bool(proxy.get("is_dead")):
			proxy.set("is_dead", true)
			proxy.set("health", 0.0)
			if proxy.has_method("_update_debug_meshes"):
				proxy._update_debug_meshes(false)
			var sfx: Node = get_node_or_null("/root/SfxService")
			if sfx != null and sfx.has_method("play_drone_explosion") and proxy is Node3D:
				sfx.play_drone_explosion((proxy as Node3D).global_position, false)


func _pick_safe_respawn_transform(team: String, slot_idx: int) -> Transform3D:
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	var world: World3D = (_drone as Node3D).get_world_3d() if (_drone != null and is_instance_valid(_drone) and (_drone as Node3D).is_inside_tree()) else null
	var fallback_xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, -35.0 if team == "blue" else 35.0))
	if _drone != null and is_instance_valid(_drone) and _drone.has_method("_find_spawn_transform"):
		fallback_xf = _drone._find_spawn_transform(team, slot_idx)
	var candidates: Array[Transform3D] = FreezeSoloControllerScript.build_team_spawn_positions(tree, world, team, 4, [fallback_xf])
	if candidates.is_empty():
		return fallback_xf
	if mgr == null or not is_instance_valid(mgr):
		return candidates[clampi(slot_idx, 0, candidates.size() - 1)]

	var best_xf: Transform3D = candidates[0]
	var best_min_enemy_d_sq: float = -1.0
	for xf in candidates:
		var min_d_sq: float = INF
		for pid_k in mgr.players.keys():
			var entry: Dictionary = mgr.players[pid_k]
			if str(entry.get("team", "")) == team:
				continue
			if int(entry.get("status", 0)) != FreezeTagManagerScript.PlayerStatus.ALIVE:
				continue
			if not bool(entry.get("has_pos", false)):
				continue
			var epos: Vector3 = entry.get("pos", Vector3.ZERO)
			min_d_sq = minf(min_d_sq, xf.origin.distance_squared_to(epos))
		if not is_finite(min_d_sq):
			return candidates[clampi(slot_idx, 0, candidates.size() - 1)]
		if min_d_sq > best_min_enemy_d_sq:
			best_min_enemy_d_sq = min_d_sq
			best_xf = xf
	return best_xf


func _on_player_respawned(pid: int) -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	var sfx: Node = get_node_or_null("/root/SfxService")
	var invuln: float = GameRules.FREEZE_RESPAWN_IMMUNITY_SEC
	var lpid: int = int(_drone.get("net_peer_id")) if (_drone != null and is_instance_valid(_drone)) else -1

	if _drone != null and is_instance_valid(_drone) and pid == lpid:
		var team_l: String = str(_drone.get("current_team"))
		var sp_idx_l: int = 0
		if _nm != null and is_instance_valid(_nm) and _nm.players.has(pid):
			sp_idx_l = int(_nm.players[pid].spawn_index)
		var xf_l: Transform3D = _pick_safe_respawn_transform(team_l, sp_idx_l)
		_drone.set("spawn_transform", xf_l)
		if _drone.has_method("reset_drone"):
			_drone.reset_drone(true)
		var ice_node = _drone.get("local_ice_sphere")
		if ice_node != null and is_instance_valid(ice_node) and ice_node.has_method("set_invuln_active"):
			ice_node.set_invuln_active(true, invuln)
		if _nm != null and is_instance_valid(_nm) and bool(_nm.get("is_host")):
			mgr.update_player_position(pid, (_drone as Node3D).global_position)
		if sfx != null and sfx.has_method("play_drone_respawn"):
			sfx.play_drone_respawn((_drone as Node3D).global_position, true)
		return

	var proxy: Node = _get_proxy_for_pid(pid)
	if proxy == null:
		return
	var p_team: String = str(proxy.get("team"))
	var sp_idx_p: int = 0
	if _nm != null and is_instance_valid(_nm) and _nm.players.has(pid):
		sp_idx_p = int(_nm.players[pid].spawn_index)
	var brain: Node = proxy.get_node_or_null("BotBrain")
	var is_host_bot: bool = (_nm != null and is_instance_valid(_nm) and bool(_nm.get("is_host")) and brain != null and is_instance_valid(brain))
	if is_host_bot:
		var xf_b: Transform3D = _pick_safe_respawn_transform(p_team, sp_idx_p)
		proxy.set("spawn_transform", xf_b)
		if brain.has_method("reset_for_freeze_round"):
			brain.reset_for_freeze_round()
		if brain.has_method("teleport_to"):
			brain.teleport_to(xf_b.origin)
		if mgr != null:
			mgr.update_player_position(pid, (proxy as Node3D).global_position)
	elif proxy.has_method("reset_drone"):
		proxy.reset_drone(true)
	if proxy.has_method("set_frozen_state"):
		proxy.set_frozen_state(false, 0.0, invuln)
	var h_team_cur: String = str(mgr.get("hunter_team")) if mgr.get("hunter_team") != null else "blue"
	var role_key_p: String = "blue" if p_team == h_team_cur else "orange"
	var role_col_p: Color = RemoteDroneProxyScript.TEAM_COLORS.get(role_key_p, Color(0.15, 0.75, 1.0))
	if proxy.has_method("set_visual_color_override"):
		proxy.set_visual_color_override(role_col_p)
	if sfx != null and sfx.has_method("play_drone_respawn") and proxy is Node3D:
		sfx.play_drone_respawn((proxy as Node3D).global_position, false)


func _on_round_ended(_r_idx: int, winner_team: String, _reason: String, _h_team: String, _elapsed: float) -> void:
	var sfx: Node = get_node_or_null("/root/SfxService")
	if sfx == null:
		return
	var local_team: String = str(_drone.get("current_team")) if (_drone != null and is_instance_valid(_drone)) else "blue"
	if sfx.has_method("play_match_end"):
		sfx.play_match_end(1 if winner_team == local_team else -1)
