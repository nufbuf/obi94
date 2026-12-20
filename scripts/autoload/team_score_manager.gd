extends Node

# ==============================================================================
# TeamScoreManager — глобальный менеджер очков команд и таймера матча.
# ==============================================================================

signal score_changed(blue_score: int, orange_score: int)
signal timer_changed(time_remaining: float)
signal score_event_notified(team: String, action: String, amount: int, message: String)
signal match_ended(winner: String, blue_score: int, orange_score: int)
signal halftime_warning_triggered()
signal halftime_swap_triggered()
signal duel_local_roles_swapped()

# Preload so the script compiles when run standalone (no autoload chain).
# At runtime the /root/GameRules autoload is preferred via _game_rules().
const _GameRulesClass = preload("res://autoload/game_rules.gd")
const _CustomMapIOClass = preload("res://scripts/maps/custom_map_io.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var blue_score: int = 0
var orange_score: int = 0
var match_duration: float = _GameRulesClass.MATCH_DEFAULT_DURATION_SEC  # 10 минут
var match_time: float = 0.0
var is_match_active: bool = false
var is_clock_paused: bool = false
var halftime_warned: bool = false
var halftime_swapped: bool = false
var is_infinite_mode: bool = false
var infinite_swap_interval: float = _GameRulesClass.INFINITE_SWAP_INTERVAL_SEC
var infinite_next_swap_time: float = _GameRulesClass.INFINITE_SWAP_INTERVAL_SEC
var side_swap_enabled: bool = true
var _net_sync_timer: float = 0.0
const NET_SYNC_INTERVAL: float = _GameRulesClass.NET_MATCH_SYNC_INTERVAL  # Синхронизация времени хостом 2 раза в секунду
var duel_tag_cooldown: float = 0.0
var duel_last_touch_pos: Vector3 = Vector3.ZERO
var duel_last_touch_msec: int = 0
var _duel_score_acc: float = 0.0
var _duel_net_sync_timer: float = 0.0
var duel_local_runner_sec: float = 0.0
var duel_local_chaser_sec: float = 0.0
var duel_zone_active: bool = false
var duel_wall_zone_active: bool = false
var duel_zone_center: Vector3 = Vector3.ZERO
var duel_zone_r0: float = 0.0
var duel_zone_r_min: float = 0.0
var duel_zone_radius: float = 0.0
var _duel_zone_penalty_acc_orange: float = 0.0
var _duel_zone_penalty_acc_blue: float = 0.0
var duel_chase_elapsed: float = 0.0
var duel_bounty_pool: int = 0
var _duel_bounty_acc: float = 0.0
var duel_chase_runner_earned: float = 0.0
var duel_bounty_allow_fast_bonus: bool = true
var _duel_prev_chaser_alive: bool = false
var _duel_bounty_net_sync_timer: float = 0.0
var duel_fatigue_extra_pct: float = 0.0
var duel_slowdown_pct: float = 0.0
var duel_slowdown_progress: float = 0.0
var duel_fatigue_pct: float = 0.0
var duel_rest_hold_sec: float = 0.0
var duel_fatigue_state: int = _GameRulesClass.DuelFatigueState.PAUSED
var _duel_fatigue_resting: bool = false
var _duel_slowdown_paused: bool = false
var _duel_slowdown_net_sync_timer: float = 0.0
const DUEL_SLOWDOWN_NET_SYNC_INTERVAL: float = _GameRulesClass.NET_DUEL_SLOWDOWN_SYNC_INTERVAL

func _game_rules() -> Object:
	if is_inside_tree() and get_tree() and get_tree().root.has_node("GameRules"):
		return get_tree().root.get_node("GameRules")
	return _GameRulesClass

func _get_settings_service() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root.has_node("SettingsService"):
		return get_tree().root.get_node("SettingsService")
	return null

func _get_network_manager() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root.has_node("NetworkManager"):
		return get_tree().root.get_node("NetworkManager")
	return null

func _log_match(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"MATCH", lvl, evt, data)

func _ready() -> void:
	reset_match()
	_ensure_net_signals_connected()
	call_deferred("_ensure_net_signals_connected")

func _ensure_net_signals_connected() -> void:
	var net = _get_network_manager()
	if not net:
		return
	if net.has_signal("match_score_synced") and not net.match_score_synced.is_connected(_on_network_score_synced):
		net.match_score_synced.connect(_on_network_score_synced)
	if net.has_signal("goal_scored_received") and not net.goal_scored_received.is_connected(_on_network_goal_scored):
		net.goal_scored_received.connect(_on_network_goal_scored)
	if net.has_signal("duel_zone_synced") and not net.duel_zone_synced.is_connected(_on_duel_zone_synced):
		net.duel_zone_synced.connect(_on_duel_zone_synced)
	if net.has_signal("duel_slowdown_state_synced") and not net.duel_slowdown_state_synced.is_connected(_on_duel_slowdown_state_synced):
		net.duel_slowdown_state_synced.connect(_on_duel_slowdown_state_synced)
	if net.has_signal("duel_fatigue_state_synced") and not net.duel_fatigue_state_synced.is_connected(_on_duel_fatigue_state_synced):
		net.duel_fatigue_state_synced.connect(_on_duel_fatigue_state_synced)
	if net.has_signal("duel_bounty_state_synced") and not net.duel_bounty_state_synced.is_connected(_on_duel_bounty_state_synced):
		net.duel_bounty_state_synced.connect(_on_duel_bounty_state_synced)

func get_active_duel_slowdown_max_pct() -> int:
	var gr: Object = _game_rules()
	var fallback: int = int(gr.DUEL_SLOWDOWN_MAX_PCT_DEFAULT) if (gr and "DUEL_SLOWDOWN_MAX_PCT_DEFAULT" in gr) else 50
	var raw_val: int = fallback
	var net: Node = _get_network_manager()
	if net and net.is_network_active and "duel_slowdown_max_pct" in net:
		raw_val = int(net.duel_slowdown_max_pct)
	else:
		var ss: Node = _get_settings_service()
		if ss and "duel_slowdown_max_pct" in ss:
			raw_val = int(ss.duel_slowdown_max_pct)
	if gr and gr.has_method("clamp_duel_slowdown_max_pct"):
		return gr.clamp_duel_slowdown_max_pct(raw_val)
	return clampi(raw_val, 0, 60)

func get_active_duel_slowdown_ramp_sec() -> int:
	var gr: Object = _game_rules()
	var fallback: int = int(gr.DUEL_SLOWDOWN_RAMP_SEC_DEFAULT) if (gr and "DUEL_SLOWDOWN_RAMP_SEC_DEFAULT" in gr) else 30
	var raw_val: int = fallback
	var net: Node = _get_network_manager()
	if net and net.is_network_active and "duel_slowdown_ramp_sec" in net:
		raw_val = int(net.duel_slowdown_ramp_sec)
	else:
		var ss: Node = _get_settings_service()
		if ss and "duel_slowdown_ramp_sec" in ss:
			raw_val = int(ss.duel_slowdown_ramp_sec)
	if gr and gr.has_method("clamp_duel_slowdown_ramp_sec"):
		return gr.clamp_duel_slowdown_ramp_sec(raw_val)
	return clampi(raw_val, 5, 120)

func is_duel_slowdown_enabled() -> bool:
	return get_active_duel_slowdown_max_pct() > 0

func _apply_duel_fatigue_outputs(gr: Object) -> void:
	var max_pct: int = get_active_duel_slowdown_max_pct()
	if max_pct <= 0:
		duel_fatigue_pct = 0.0
		duel_rest_hold_sec = 0.0
		_duel_fatigue_resting = false
		duel_fatigue_state = gr.DuelFatigueState.PAUSED if (gr and "DuelFatigueState" in gr) else 0
		duel_slowdown_pct = 0.0
		duel_slowdown_progress = 0.0
		duel_fatigue_extra_pct = 0.0
		return
	duel_fatigue_pct = clampf(duel_fatigue_pct, 0.0, float(max_pct))
	duel_slowdown_pct = duel_fatigue_pct
	duel_fatigue_extra_pct = duel_fatigue_pct
	duel_slowdown_progress = clampf(duel_fatigue_pct / float(max_pct), 0.0, 1.0)

func _reset_duel_fatigue_only(gr: Object) -> void:
	duel_fatigue_pct = 0.0
	duel_rest_hold_sec = 0.0
	_duel_fatigue_resting = false
	duel_fatigue_state = gr.DuelFatigueState.PAUSED if (gr and "DuelFatigueState" in gr) else 0
	duel_slowdown_pct = 0.0
	duel_slowdown_progress = 0.0
	duel_fatigue_extra_pct = 0.0

func _get_duel_runner_speed(runner_node: Node) -> float:
	if runner_node == null or not is_instance_valid(runner_node):
		return 0.0
	var vel_v: Variant = runner_node.get("velocity")
	if vel_v is Vector3:
		return (vel_v as Vector3).length()
	var tvel_v: Variant = runner_node.get("target_vel")
	if tvel_v is Vector3:
		return (tvel_v as Vector3).length()
	return 0.0

func _get_duel_participants() -> Dictionary:
	var res := {
		"valid": false,
		"local_drone": null,
		"opp_proxy": null,
		"local_team": "",
		"runner_node": null,
		"local_dead": false,
		"opp_dead": false,
		"runner_alive": false,
		"chaser_alive": false,
		"orange_in_zone": true,
	}
	if not is_inside_tree() or not get_tree() or not get_tree().root.has_node("DroneStateSync"):
		return res
	var dss: Node = get_tree().root.get_node("DroneStateSync")
	var raw_drone: Variant = dss.get("_local_drone_ref")
	if not is_instance_valid(raw_drone) or not (raw_drone is Node3D):
		return res
	var local_drone: Node = raw_drone as Node
	var local_team: String = str(local_drone.get("current_team"))
	var opp_proxy: Node = null
	if "remote_drones" in local_drone and local_drone.remote_drones is Dictionary:
		for pid in local_drone.remote_drones:
			var p = local_drone.remote_drones[pid]
			if is_instance_valid(p) and p is Node3D:
				opp_proxy = p
				break
	var local_dead: bool = bool(local_drone.get("is_dead"))
	var opp_dead: bool = bool(opp_proxy.get("is_dead")) if opp_proxy != null else false
	var runner_node: Node = local_drone if local_team == "orange" else opp_proxy
	var runner_alive: bool = (not local_dead) if local_team == "orange" else (opp_proxy != null and not opp_dead)
	var chaser_alive: bool = (not local_dead) if local_team == "blue" else (opp_proxy != null and not opp_dead)
	var orange_in_zone: bool = true
	if is_any_duel_zone_active() and runner_node != null and is_instance_valid(runner_node) and runner_node is Node3D and runner_alive:
		var depth_o: float = get_duel_zone_outside_depth((runner_node as Node3D).global_position)
		orange_in_zone = (depth_o <= 0.0)
	res["valid"] = true
	res["local_drone"] = local_drone
	res["opp_proxy"] = opp_proxy
	res["local_team"] = local_team
	res["runner_node"] = runner_node
	res["local_dead"] = local_dead
	res["opp_dead"] = opp_dead
	res["runner_alive"] = runner_alive
	res["chaser_alive"] = chaser_alive
	res["orange_in_zone"] = orange_in_zone
	return res

func _step_duel_fatigue_state(delta: float, gr: Object, runner_speed: float, in_safe_zone: bool, active: bool) -> void:
	var max_pct: int = get_active_duel_slowdown_max_pct()
	var ramp_sec: int = get_active_duel_slowdown_ramp_sec()
	if gr and gr.has_method("step_duel_fatigue"):
		var step_res: Dictionary = gr.step_duel_fatigue(
			duel_fatigue_pct,
			duel_rest_hold_sec,
			_duel_fatigue_resting,
			runner_speed,
			in_safe_zone,
			active,
			delta,
			max_pct,
			ramp_sec
		)
		duel_fatigue_pct = float(step_res.get("pct", 0.0))
		duel_rest_hold_sec = float(step_res.get("rest_hold_sec", 0.0))
		_duel_fatigue_resting = bool(step_res.get("is_resting", false))
		duel_fatigue_state = int(step_res.get("state", 0))
		duel_slowdown_pct = duel_fatigue_pct
		duel_slowdown_progress = float(step_res.get("progress", 0.0))
		duel_fatigue_extra_pct = duel_fatigue_pct
	else:
		_apply_duel_fatigue_outputs(gr)

func _are_both_duel_players_alive() -> bool:
	if not is_inside_tree() or not get_tree() or not get_tree().root.has_node("DroneStateSync"):
		return false
	var dss: Node = get_tree().root.get_node("DroneStateSync")
	var raw_drone: Variant = dss.get("_local_drone_ref")
	if not is_instance_valid(raw_drone) or not (raw_drone is Node3D):
		return false
	var local_drone: Node = raw_drone as Node
	if bool(local_drone.get("is_dead")):
		return false
	var opp_proxy: Node = null
	if "remote_drones" in local_drone and local_drone.remote_drones is Dictionary:
		for pid in local_drone.remote_drones:
			var p = local_drone.remote_drones[pid]
			if is_instance_valid(p) and p is Node3D:
				opp_proxy = p
				break
	if opp_proxy == null:
		return false
	return not bool(opp_proxy.get("is_dead"))

func _sync_duel_slowdown_to_net(delta: float, net: Node, force: bool = false) -> void:
	if not (net and net.is_network_active and net.is_host):
		return
	var has_fatigue_rpc: bool = net.has_method("broadcast_duel_fatigue_state")
	var has_slowdown_rpc: bool = net.has_method("broadcast_duel_slowdown_state")
	if not has_fatigue_rpc and not has_slowdown_rpc:
		return
	if force:
		_duel_slowdown_net_sync_timer = 0.0
		if has_fatigue_rpc:
			net.broadcast_duel_fatigue_state(duel_fatigue_pct, duel_rest_hold_sec, duel_fatigue_state, duel_chase_elapsed, duel_tag_cooldown, _duel_slowdown_paused)
		else:
			net.broadcast_duel_slowdown_state(duel_chase_elapsed, duel_tag_cooldown, _duel_slowdown_paused)
		return
	_duel_slowdown_net_sync_timer += delta
	if _duel_slowdown_net_sync_timer >= DUEL_SLOWDOWN_NET_SYNC_INTERVAL:
		_duel_slowdown_net_sync_timer = 0.0
		if has_fatigue_rpc:
			net.broadcast_duel_fatigue_state(duel_fatigue_pct, duel_rest_hold_sec, duel_fatigue_state, duel_chase_elapsed, duel_tag_cooldown, _duel_slowdown_paused)
		else:
			net.broadcast_duel_slowdown_state(duel_chase_elapsed, duel_tag_cooldown, _duel_slowdown_paused)

func _on_duel_slowdown_state_synced(p_chase_elapsed: float, p_tag_cooldown: float, p_is_paused: bool) -> void:
	var net: Node = _get_network_manager()
	var gr: Object = _game_rules()
	if (gr and gr.current_phase == gr.MatchPhase.ENDED) or (net and net.is_network_active and not net.is_game_started):
		return
	if not (gr and gr.has_method("is_duel") and gr.is_duel()):
		return
	duel_chase_elapsed = maxf(0.0, p_chase_elapsed)
	duel_tag_cooldown = maxf(0.0, p_tag_cooldown)
	_duel_slowdown_paused = p_is_paused
	var max_pct: int = get_active_duel_slowdown_max_pct()
	var ramp_sec: int = get_active_duel_slowdown_ramp_sec()
	if gr.has_method("calculate_duel_slowdown_pct"):
		duel_fatigue_pct = gr.calculate_duel_slowdown_pct(duel_chase_elapsed, max_pct, ramp_sec)
	else:
		duel_fatigue_pct = 0.0
	duel_rest_hold_sec = 0.0
	_duel_fatigue_resting = false
	var paused_state: int = gr.DuelFatigueState.PAUSED if ("DuelFatigueState" in gr) else 0
	var build_state: int = gr.DuelFatigueState.BUILDING if ("DuelFatigueState" in gr) else 1
	duel_fatigue_state = paused_state if (p_is_paused or duel_tag_cooldown > 0.0 or max_pct <= 0) else build_state
	_apply_duel_fatigue_outputs(gr)
	if gr.has_method("calculate_duel_bounty"):
		duel_bounty_pool = gr.calculate_duel_bounty(duel_chase_elapsed, duel_chase_runner_earned, duel_bounty_allow_fast_bonus)

func _on_duel_fatigue_state_synced(p_fatigue_pct: float, p_rest_hold_sec: float, p_fatigue_state: int, p_chase_elapsed: float, p_tag_cooldown: float, p_is_paused: bool) -> void:
	var net: Node = _get_network_manager()
	var gr: Object = _game_rules()
	if (gr and gr.current_phase == gr.MatchPhase.ENDED) or (net and net.is_network_active and not net.is_game_started):
		return
	if not (gr and gr.has_method("is_duel") and gr.is_duel()):
		return
	var delay_max: float = float(gr.DUEL_FATIGUE_REST_DELAY_SEC) if (gr and "DUEL_FATIGUE_REST_DELAY_SEC" in gr) else 3.0
	duel_fatigue_pct = maxf(0.0, p_fatigue_pct)
	duel_rest_hold_sec = clampf(p_rest_hold_sec, 0.0, delay_max)
	duel_fatigue_state = clampi(p_fatigue_state, 0, 3)
	duel_chase_elapsed = maxf(0.0, p_chase_elapsed)
	duel_tag_cooldown = maxf(0.0, p_tag_cooldown)
	_duel_slowdown_paused = p_is_paused
	var st_delay: int = gr.DuelFatigueState.REST_DELAY if ("DuelFatigueState" in gr) else 2
	var st_rec: int = gr.DuelFatigueState.RECOVERING if ("DuelFatigueState" in gr) else 3
	_duel_fatigue_resting = (duel_fatigue_state == st_delay or duel_fatigue_state == st_rec)
	_apply_duel_fatigue_outputs(gr)
	if gr.has_method("calculate_duel_bounty"):
		duel_bounty_pool = gr.calculate_duel_bounty(duel_chase_elapsed, duel_chase_runner_earned, duel_bounty_allow_fast_bonus)

func _sync_duel_bounty_to_net(delta: float, net: Node, force: bool = false) -> void:
	if not (net and net.is_network_active and net.is_host):
		return
	if not net.has_method("broadcast_duel_bounty_state"):
		return
	if force:
		_duel_bounty_net_sync_timer = 0.0
		net.broadcast_duel_bounty_state(duel_bounty_pool, duel_chase_runner_earned, duel_bounty_allow_fast_bonus)
		return
	_duel_bounty_net_sync_timer += delta
	if _duel_bounty_net_sync_timer >= DUEL_SLOWDOWN_NET_SYNC_INTERVAL:
		_duel_bounty_net_sync_timer = 0.0
		net.broadcast_duel_bounty_state(duel_bounty_pool, duel_chase_runner_earned, duel_bounty_allow_fast_bonus)

func reset_duel_bounty_on_hunter_death(net: Node = null) -> bool:
	var changed: bool = (duel_bounty_pool != 0) or (duel_chase_runner_earned > 0.0) or duel_bounty_allow_fast_bonus
	duel_chase_runner_earned = 0.0
	duel_bounty_allow_fast_bonus = false
	duel_bounty_pool = 0
	if changed:
		_log_match(1, "duel_bounty_reset_hunter_died", {"chase_elapsed": snappedf(duel_chase_elapsed, 0.1)})
		var target_net: Node = net if net != null else _get_network_manager()
		_sync_duel_bounty_to_net(0.0, target_net, true)
	return changed

func _on_duel_bounty_state_synced(p_bounty_pool: int, p_runner_earned: float, p_allow_fast_bonus: bool) -> void:
	var net: Node = _get_network_manager()
	var gr: Object = _game_rules()
	if (gr and gr.current_phase == gr.MatchPhase.ENDED) or (net and net.is_network_active and not net.is_game_started):
		return
	if not (gr and gr.has_method("is_duel") and gr.is_duel()):
		return
	var max_bounty: int = int(gr.DUEL_BOUNTY_MAX) if (gr and "DUEL_BOUNTY_MAX" in gr) else 8000
	duel_chase_runner_earned = maxf(0.0, p_runner_earned)
	duel_bounty_allow_fast_bonus = p_allow_fast_bonus
	duel_bounty_pool = clampi(p_bounty_pool, 0, max_bounty)

func is_duel_wall_zone_active() -> bool:
	return duel_wall_zone_active

func is_any_duel_zone_active() -> bool:
	return duel_zone_active or duel_wall_zone_active

func get_duel_zone_outside_depth(world_pos: Vector3) -> float:
	if duel_zone_active:
		return maxf(0.0, world_pos.distance_to(duel_zone_center) - duel_zone_radius)
	if duel_wall_zone_active:
		return _CustomMapIOClass.get_point_outside_bounds_depth(world_pos)
	return 0.0

func is_point_in_duel_safe_zone(world_pos: Vector3, margin: float = 0.0) -> bool:
	if duel_zone_active:
		return world_pos.distance_to(duel_zone_center) <= maxf(0.0, duel_zone_radius - margin)
	if duel_wall_zone_active:
		return _CustomMapIOClass.is_point_inside_bounds(world_pos, margin)
	return true

func get_duel_safe_zone_center() -> Vector3:
	if duel_zone_active:
		return duel_zone_center
	if duel_wall_zone_active:
		return _CustomMapIOClass.active_bounds_pos
	return (_CustomMapIOClass.active_arena_min + _CustomMapIOClass.active_arena_max) * 0.5

func clamp_point_in_duel_safe_zone(world_pos: Vector3, margin: float = 0.0) -> Vector3:
	if duel_zone_active:
		var safe_r: float = maxf(0.5, duel_zone_radius - margin)
		var off: Vector3 = world_pos - duel_zone_center
		if off.length() > safe_r:
			return duel_zone_center + off.normalized() * safe_r
		return world_pos
	if duel_wall_zone_active:
		return _CustomMapIOClass.clamp_point_inside_bounds(world_pos, margin)
	return world_pos

func _read_map_duel_zone_r_min(r0_val: float) -> float:
	if is_inside_tree() and get_tree():
		var zone_boxes := get_tree().get_nodes_in_group("duel_zone_boxes")
		if not zone_boxes.is_empty():
			var box_node := zone_boxes[0] as Node3D
			if box_node and is_instance_valid(box_node):
				var r_min_meta: float = maxf(0.0, float(box_node.get_meta("duel_zone_r_min", 0.0)))
				return minf(r_min_meta, maxf(0.0, r0_val))
	if _CustomMapIOClass.active_world_mode == _CustomMapIOClass.WORLD_MODE_OPEN and _CustomMapIOClass.active_bounds_duel_mode == _CustomMapIOClass.DUEL_ZONE_MODE_SHRINK:
		return minf(maxf(0.0, _CustomMapIOClass.active_bounds_shrink_r_min), maxf(0.0, r0_val))
	return 0.0

func _compute_duel_zone_radius(progress: float, gr_ref: Object) -> float:
	var fallback_min: float = gr_ref.DUEL_ZONE_MIN_RADIUS if (gr_ref and "DUEL_ZONE_MIN_RADIUS" in gr_ref) else 8.0
	var eff_min: float = minf(duel_zone_r0, duel_zone_r_min if duel_zone_r_min > 0.0 else fallback_min)
	var raw_r: float = duel_zone_r0 * (1.0 - clampf(progress, 0.0, 1.0))
	return maxf(eff_min, raw_r)

func _on_duel_zone_synced(center: Vector3, r0: float) -> void:
	duel_zone_center = center
	duel_zone_r0 = r0
	duel_zone_r_min = _read_map_duel_zone_r_min(r0)
	if r0 > 0.0:
		duel_wall_zone_active = false
		duel_zone_active = not is_infinite_mode
	else:
		duel_zone_active = false
		var gr_sync = _game_rules()
		var is_duel_sync: bool = gr_sync != null and gr_sync.has_method("is_duel") and gr_sync.is_duel()
		duel_wall_zone_active = is_duel_sync and _CustomMapIOClass.active_world_mode == _CustomMapIOClass.WORLD_MODE_OPEN and _CustomMapIOClass.active_bounds_duel_mode == _CustomMapIOClass.DUEL_ZONE_MODE_WALL and _CustomMapIOClass.active_bounds_enabled
	if duel_zone_active and match_duration > 0.0:
		var progress: float = clampf(match_time / match_duration, 0.0, 1.0)
		var gr_z = _game_rules()
		duel_zone_radius = _compute_duel_zone_radius(progress, gr_z)
	else:
		duel_zone_radius = duel_zone_r0

func _process(delta: float) -> void:
	if not is_match_active or is_clock_paused:
		return

	var net = _get_network_manager()
	var is_net_client = net != null and net.is_network_active and not net.is_host
	var gr_p = _game_rules()
	if gr_p != null and gr_p.has_method("is_freeze_tag") and gr_p.is_freeze_tag():
		return

	# И в соло, и в сети считаем время матча
	match_time += delta

	if is_infinite_mode:
		if not side_swap_enabled:
			timer_changed.emit(-1.0)
		else:
			var remaining_to_swap: float = max(0.0, infinite_next_swap_time - match_time)
			timer_changed.emit(remaining_to_swap)

			# Предупреждение за 30 сек до смены сторон (если смена сторон включена)
			if not halftime_warned and match_time >= (infinite_next_swap_time - 30.0):
				halftime_warned = true
				halftime_warning_triggered.emit()

			# Смена сторон по интервалу
			if match_time >= infinite_next_swap_time:
				infinite_next_swap_time += infinite_swap_interval
				halftime_warned = false
				_perform_halftime_swap()
	else:
		var in_ot: bool = gr_p != null and gr_p.current_phase == gr_p.MatchPhase.OVERTIME
		if in_ot:
			if net and net.is_host and "match_manager" in net and net.match_manager and is_instance_valid(net.match_manager):
				timer_changed.emit(net.match_manager.get_time_remaining())
		else:
			var remaining: float = max(0.0, match_duration - match_time)
			timer_changed.emit(remaining)

			if not is_net_client and match_time >= match_duration:
				var is_football_now: bool = gr_p != null and gr_p.has_method("is_football") and gr_p.is_football()
				if net and net.is_network_active and net.is_host and "match_manager" in net and net.match_manager and is_instance_valid(net.match_manager) and is_football_now and blue_score == orange_score:
					net.match_manager._on_time_expired()
				else:
					end_match()
					return

			var half_time: float = match_duration * 0.5
			# Предупреждение за 30 сек до смены сторон (ровно на половине матча)
			if side_swap_enabled and not halftime_warned and remaining > half_time and remaining <= (half_time + 30.0):
				halftime_warned = true
				halftime_warning_triggered.emit()

			# Смена сторон ровно на половине матча
			if side_swap_enabled and not halftime_swapped and remaining > 0.0 and remaining <= half_time:
				halftime_swapped = true
				_perform_halftime_swap()

	if is_net_client:
		# Клиент плавно считает время локально и обновляет радиус сферы и бонус поимки для визуала и физики
		var gr_c = _game_rules()
		if duel_zone_active and not is_infinite_mode and match_duration > 0.0:
			var prog_c: float = clampf(match_time / match_duration, 0.0, 1.0)
			duel_zone_radius = _compute_duel_zone_radius(prog_c, gr_c)
		elif net and not duel_zone_active and not duel_wall_zone_active and not is_infinite_mode and "duel_zone_r0" in net and net.duel_zone_r0 > 0.0:
			duel_zone_center = net.duel_zone_center
			duel_zone_r0 = net.duel_zone_r0
			duel_zone_r_min = _read_map_duel_zone_r_min(duel_zone_r0)
			duel_zone_active = true
		if gr_c and gr_c.has_method("is_duel") and gr_c.is_duel():
			var part_c: Dictionary = _get_duel_participants()
			var has_part: bool = bool(part_c.get("valid", false)) and part_c.get("opp_proxy") != null
			var runner_alive_c: bool = bool(part_c.get("runner_alive", true)) if has_part else true
			var chaser_alive_c: bool = bool(part_c.get("chaser_alive", true)) if has_part else true
			if has_part:
				if not chaser_alive_c and _duel_prev_chaser_alive:
					reset_duel_bounty_on_hunter_death(null)
				_duel_prev_chaser_alive = chaser_alive_c
			if duel_tag_cooldown > 0.0:
				duel_tag_cooldown = maxf(0.0, duel_tag_cooldown - delta)
				if has_part and not runner_alive_c:
					_reset_duel_fatigue_only(gr_c)
				else:
					_step_duel_fatigue_state(delta, gr_c, 0.0, true, false)
			elif has_part and not runner_alive_c:
				_reset_duel_fatigue_only(gr_c)
			else:
				var active_c: bool = (not _duel_slowdown_paused) and runner_alive_c and chaser_alive_c
				if active_c:
					duel_chase_elapsed += delta
				var r_speed_c: float = _get_duel_runner_speed(part_c.get("runner_node") as Node) if has_part else 10.0
				var in_zone_c: bool = bool(part_c.get("orange_in_zone", true)) if has_part else true
				_step_duel_fatigue_state(delta, gr_c, r_speed_c, in_zone_c, active_c)
			if gr_c.has_method("calculate_duel_bounty"):
				duel_bounty_pool = gr_c.calculate_duel_bounty(duel_chase_elapsed, duel_chase_runner_earned, duel_bounty_allow_fast_bonus)
		return

	var gr_duel = _game_rules()
	if gr_duel and gr_duel.has_method("is_duel") and gr_duel.is_duel():
		_step_duel_logic(delta, gr_duel, net)

	# Хост авторитетно отслеживает окончание и периодически рассылает точное время
	_net_sync_timer += delta
	if _net_sync_timer >= NET_SYNC_INTERVAL:
		_net_sync_timer = 0.0
		_broadcast_net_score()

func _on_network_score_synced(p_blue: int, p_orange: int, p_time: float) -> void:
	var net = _get_network_manager()
	var gr_s = _game_rules()
	if (gr_s and gr_s.current_phase == gr_s.MatchPhase.ENDED) or (net and net.is_network_active and not net.is_game_started):
		return
	if net and "lobby_match_duration" in net and net.lobby_match_duration > 0.0:
		match_duration = net.lobby_match_duration
	elif gr_s:
		var cfg_s = gr_s.get_mode_cfg(gr_s.current_mode)
		match_duration = cfg_s.get("match_duration", cfg_s.get("match_duration_sec", match_duration))
	var gr_d = _game_rules()
	if gr_d and gr_d.has_method("is_duel") and gr_d.is_duel() and is_match_active and duel_tag_cooldown <= 0.0:
		var part_s: Dictionary = _get_duel_participants()
		var has_part_s: bool = bool(part_s.get("valid", false)) and part_s.get("opp_proxy") != null
		var runner_alive_s: bool = bool(part_s.get("runner_alive", true)) if has_part_s else true
		var chaser_alive_s: bool = bool(part_s.get("chaser_alive", true)) if has_part_s else true
		var delta_o: int = p_orange - orange_score
		if delta_o > 0 and delta_o < 1500 and (not _duel_slowdown_paused) and chaser_alive_s and runner_alive_s:
			duel_chase_runner_earned += float(delta_o)
			if gr_d.has_method("calculate_duel_bounty"):
				duel_bounty_pool = gr_d.calculate_duel_bounty(duel_chase_elapsed, duel_chase_runner_earned, duel_bounty_allow_fast_bonus)
	blue_score = p_blue
	orange_score = p_orange
	match_time = p_time
	is_match_active = true
	score_changed.emit(blue_score, orange_score)
	var remaining: float = max(0.0, match_duration - match_time)
	timer_changed.emit(remaining)

func _on_network_goal_scored(scoring_team: String, p_blue: int, p_orange: int, _scorer_name: String = "") -> void:
	blue_score = p_blue
	orange_score = p_orange
	_log_match(1, "net_goal_received", {"team": scoring_team, "blue": blue_score, "orange": orange_score})
	score_changed.emit(blue_score, orange_score)
	var team_name_tr: String = I18nScript.t("BLUE") if scoring_team == "blue" else I18nScript.t("ORANGE")
	score_event_notified.emit(scoring_team, "goal", 1, I18nScript.t("GOAL! %s team scored!") % team_name_tr)

func end_match() -> void:
	if not is_match_active:
		return
	is_match_active = false
	var gr_end = _game_rules()
	if gr_end:
		gr_end.current_phase = gr_end.MatchPhase.ENDED
	var winner: String = "draw"
	if blue_score > orange_score:
		winner = "blue"
	elif orange_score > blue_score:
		winner = "orange"
	_log_match(1, "tsm_match_ended", {"winner": winner, "blue": blue_score, "orange": orange_score, "time": snappedf(match_time, 0.1)})
	match_ended.emit(winner, blue_score, orange_score)
	var net = _get_network_manager()
	if net and net.is_network_active and net.is_host:
		net.end_match({"winner": winner, "blue": blue_score, "orange": orange_score})

func pause_clock() -> void:
	is_clock_paused = true

func resume_clock() -> void:
	is_clock_paused = false

func _perform_halftime_swap() -> void:
	pause_clock()
	var tmp_score = blue_score
	blue_score = orange_score
	orange_score = tmp_score
	score_changed.emit(blue_score, orange_score)

	var net = _get_network_manager()
	if net and is_instance_valid(net):
		if "match_manager" in net and net.match_manager and is_instance_valid(net.match_manager):
			var mm = net.match_manager
			var tmp_mm = mm.blue_score
			mm.blue_score = mm.orange_score
			mm.orange_score = tmp_mm
		if "players" in net and net.players is Dictionary:
			for pid in net.players:
				var pl = net.players[pid]
				if pl and "team" in pl:
					pl.team = "orange" if pl.team == "blue" else "blue"
		if net.is_host:
			_broadcast_net_score()

	halftime_swap_triggered.emit()
	_log_match(1, "halftime_swap", {"blue": blue_score, "orange": orange_score, "time": snappedf(match_time, 0.1)})

func start_match() -> void:
	_ensure_net_signals_connected()
	var gr = _game_rules()
	if gr != null and gr.has_method("is_free_flight") and gr.is_free_flight():
		blue_score = 0
		orange_score = 0
		match_time = 0.0
		is_clock_paused = false
		side_swap_enabled = false
		is_infinite_mode = true
		match_duration = 0.0
		is_match_active = true
		gr.current_phase = gr.MatchPhase.PLAYING
		score_changed.emit(0, 0)
		timer_changed.emit(-1.0)
		return
	if gr != null and gr.has_method("is_freeze_tag") and gr.is_freeze_tag():
		blue_score = 0
		orange_score = 0
		match_time = 0.0
		is_clock_paused = false
		side_swap_enabled = false
		is_infinite_mode = true
		match_duration = 0.0
		is_match_active = true
		gr.current_phase = gr.MatchPhase.PLAYING
		score_changed.emit(0, 0)
		timer_changed.emit(-1.0)
		return
	var is_duel_mode: bool = gr != null and gr.has_method("is_duel") and gr.is_duel()
	blue_score = gr.DUEL_START_SCORE if is_duel_mode else 0
	orange_score = gr.DUEL_START_SCORE if is_duel_mode else 0
	match_time = 0.0
	is_clock_paused = false
	halftime_warned = false
	halftime_swapped = false
	_net_sync_timer = 0.0
	duel_tag_cooldown = 0.0
	duel_last_touch_pos = Vector3.ZERO
	duel_last_touch_msec = 0
	_duel_score_acc = 0.0
	_duel_net_sync_timer = 0.0
	duel_local_runner_sec = 0.0
	duel_local_chaser_sec = 0.0
	duel_zone_active = false
	duel_wall_zone_active = false
	duel_zone_center = Vector3.ZERO
	duel_zone_r0 = 0.0
	duel_zone_r_min = 0.0
	duel_zone_radius = 0.0
	_duel_zone_penalty_acc_orange = 0.0
	_duel_zone_penalty_acc_blue = 0.0
	reset_duel_chase_state()

	var net = _get_network_manager()
	var ss = _get_settings_service()
	var is_net = net != null and net.is_network_active
	var forced_inf := has_meta("force_infinite_once") and bool(get_meta("force_infinite_once"))
	if forced_inf:
		remove_meta("force_infinite_once")
	if is_duel_mode:
		side_swap_enabled = false
		if forced_inf:
			is_infinite_mode = true
		elif is_net and net:
			is_infinite_mode = ("lobby_match_duration" in net and net.lobby_match_duration <= 0.0)
		elif ss and "duel_infinite_time" in ss:
			is_infinite_mode = ss.duel_infinite_time
		else:
			is_infinite_mode = false
		infinite_swap_interval = _GameRulesClass.INFINITE_SWAP_INTERVAL_SEC
	elif is_net and net:
		is_infinite_mode = ("lobby_match_duration" in net and net.lobby_match_duration <= 0.0)
		infinite_swap_interval = _GameRulesClass.INFINITE_SWAP_INTERVAL_SEC
	elif not is_net and ss and "solo_infinite_mode" in ss:
		is_infinite_mode = ss.solo_infinite_mode
		if "solo_infinite_swap_interval" in ss:
			infinite_swap_interval = maxf(30.0, float(ss.solo_infinite_swap_interval))
		else:
			infinite_swap_interval = _GameRulesClass.INFINITE_SWAP_INTERVAL_SEC
	else:
		is_infinite_mode = false
		infinite_swap_interval = _GameRulesClass.INFINITE_SWAP_INTERVAL_SEC

	infinite_next_swap_time = infinite_swap_interval

	if gr:
		gr.current_phase = gr.MatchPhase.PLAYING
	if is_duel_mode:
		if is_net and net and "lobby_match_duration" in net and net.lobby_match_duration > 0.0:
			match_duration = net.lobby_match_duration
		elif not is_net and ss and "duel_duration_min" in ss:
			match_duration = float(clampi(int(ss.duel_duration_min), 1, 60)) * 60.0
		else:
			match_duration = gr.DUEL_DEFAULT_DURATION_SEC if gr else 300.0
	elif is_net and net and "lobby_match_duration" in net and net.lobby_match_duration > 0.0:
		match_duration = net.lobby_match_duration
	elif not is_net and ss and "solo_duration_min" in ss:
		match_duration = float(clampi(int(ss.solo_duration_min), 1, 60)) * 60.0
	else:
		var mode_cfg = gr.get_mode_cfg(gr.current_mode) if gr else {}
		match_duration = mode_cfg.get("match_duration", mode_cfg.get("match_duration_sec", 300.0))
	is_match_active = true
	_init_duel_zone(is_duel_mode, net, ss)
	if not is_net and is_inside_tree():
		var st_svc: Node = get_node_or_null("/root/StatsService")
		if st_svc != null and st_svc.has_method("on_solo_match_started"):
			st_svc.on_solo_match_started()
	_log_match(1, "tsm_match_started", {
		"duel": is_duel_mode,
		"infinite": is_infinite_mode,
		"duration": match_duration,
		"net": is_net,
		"blue": blue_score,
		"orange": orange_score,
	})
	score_changed.emit(blue_score, orange_score)
	timer_changed.emit(infinite_swap_interval if is_infinite_mode else match_duration)
	if net and net.is_network_active and net.is_host:
		_broadcast_net_score()

func _init_duel_zone(is_duel_mode: bool, net: Node, ss: Node) -> void:
	_duel_zone_penalty_acc_orange = 0.0
	_duel_zone_penalty_acc_blue = 0.0
	reset_duel_chase_state()
	duel_wall_zone_active = false
	if not is_duel_mode:
		duel_zone_active = false
		duel_zone_r0 = 0.0
		duel_zone_r_min = 0.0
		duel_zone_radius = 0.0
		duel_zone_center = Vector3.ZERO
		if net and net.is_network_active and net.is_host and net.has_method("broadcast_duel_zone"):
			net.broadcast_duel_zone(Vector3.ZERO, 0.0)
		return

	var is_open_wall_mode: bool = _CustomMapIOClass.active_world_mode == _CustomMapIOClass.WORLD_MODE_OPEN and _CustomMapIOClass.active_bounds_duel_mode == _CustomMapIOClass.DUEL_ZONE_MODE_WALL
	if is_open_wall_mode:
		duel_zone_active = false
		duel_zone_r0 = 0.0
		duel_zone_r_min = 0.0
		duel_zone_radius = 0.0
		duel_zone_center = Vector3.ZERO
		duel_wall_zone_active = _CustomMapIOClass.active_bounds_enabled
		_log_match(1, "duel_zone_init", {"mode": "wall", "enabled": duel_wall_zone_active, "shape": _CustomMapIOClass.active_bounds_shape, "infinite": is_infinite_mode})
		if net and net.is_network_active and net.is_host and net.has_method("broadcast_duel_zone"):
			net.broadcast_duel_zone(Vector3.ZERO, 0.0)
		return

	if is_infinite_mode:
		duel_zone_active = false
		duel_zone_r0 = 0.0
		duel_zone_r_min = 0.0
		duel_zone_radius = 0.0
		duel_zone_center = Vector3.ZERO
		if net and net.is_network_active and net.is_host and net.has_method("broadcast_duel_zone"):
			net.broadcast_duel_zone(Vector3.ZERO, 0.0)
		return
	var is_net_client: bool = net != null and net.is_network_active and not net.is_host
	if is_net_client:
		if "duel_zone_r0" in net and net.duel_zone_r0 > 0.0:
			duel_zone_center = net.duel_zone_center
			duel_zone_r0 = net.duel_zone_r0
			duel_zone_r_min = _read_map_duel_zone_r_min(duel_zone_r0)
			duel_zone_radius = duel_zone_r0
			duel_zone_active = true
		else:
			duel_zone_active = false
		return

	var amin: Vector3 = _CustomMapIOClass.active_arena_min
	var amax: Vector3 = _CustomMapIOClass.active_arena_max
	var span: Vector3 = amax - amin
	var map_r0: float = 0.0
	var zone_boxes := get_tree().get_nodes_in_group("duel_zone_boxes") if (is_inside_tree() and get_tree()) else []
	if not zone_boxes.is_empty():
		var box_node := zone_boxes[0] as Node3D
		if box_node and is_instance_valid(box_node):
			map_r0 = float(box_node.get_meta("duel_zone_r0", 0.0))
			var box_sz: Vector3 = box_node.get_meta("box_size", Vector3(20.0, 20.0, 20.0))
			var local_pt := Vector3(
				randf_range(-box_sz.x * 0.5, box_sz.x * 0.5),
				randf_range(-box_sz.y * 0.5, box_sz.y * 0.5),
				randf_range(-box_sz.z * 0.5, box_sz.z * 0.5)
			)
			var xf: Transform3D = box_node.global_transform if box_node.is_inside_tree() else box_node.transform
			duel_zone_center = xf * local_pt
		else:
			duel_zone_center = Vector3(
				randf_range(amin.x + span.x * 0.2, amax.x - span.x * 0.2),
				randf_range(amin.y + span.y * 0.2, amax.y - span.y * 0.2),
				randf_range(amin.z + span.z * 0.2, amax.z - span.z * 0.2)
			)
	elif _CustomMapIOClass.active_world_mode == _CustomMapIOClass.WORLD_MODE_OPEN and _CustomMapIOClass.active_bounds_duel_mode == _CustomMapIOClass.DUEL_ZONE_MODE_SHRINK:
		duel_zone_center = _CustomMapIOClass.active_bounds_pos
		map_r0 = _CustomMapIOClass.active_bounds_shrink_r0
	else:
		duel_zone_center = Vector3(
			randf_range(amin.x + span.x * 0.2, amax.x - span.x * 0.2),
			randf_range(amin.y + span.y * 0.2, amax.y - span.y * 0.2),
			randf_range(amin.z + span.z * 0.2, amax.z - span.z * 0.2)
		)
	var custom_r0: float = map_r0 if map_r0 > 0.0 else (float(ss.duel_zone_radius) if (ss and "duel_zone_radius" in ss) else 0.0)
	if custom_r0 > 0.0:
		duel_zone_r0 = custom_r0
	else:
		var max_corner_dist: float = 0.0
		for cx in [amin.x, amax.x]:
			for cy in [amin.y, amax.y]:
				for cz in [amin.z, amax.z]:
					max_corner_dist = maxf(max_corner_dist, duel_zone_center.distance_to(Vector3(cx, cy, cz)))
		duel_zone_r0 = maxf(15.0, max_corner_dist)
	duel_zone_r_min = _read_map_duel_zone_r_min(duel_zone_r0)
	duel_zone_radius = duel_zone_r0
	duel_zone_active = true
	_log_match(1, "duel_zone_init", {"r0": snappedf(duel_zone_r0, 0.1), "r_min": snappedf(duel_zone_r_min, 0.1)})
	if net and net.is_network_active and net.is_host and net.has_method("broadcast_duel_zone"):
		net.broadcast_duel_zone(duel_zone_center, duel_zone_r0)

func reinit_duel_zone() -> void:
	var gr = get_node_or_null("/root/GameRules")
	var net = _get_network_manager()
	var ss = _get_settings_service()
	var is_duel_mode: bool = gr != null and gr.has_method("is_duel") and gr.is_duel()
	_init_duel_zone(is_duel_mode, net, ss)

func reset_match() -> void:
	blue_score = 0
	orange_score = 0
	match_time = 0.0
	is_clock_paused = false
	halftime_warned = false
	halftime_swapped = false
	is_infinite_mode = false
	infinite_swap_interval = _GameRulesClass.INFINITE_SWAP_INTERVAL_SEC
	infinite_next_swap_time = _GameRulesClass.INFINITE_SWAP_INTERVAL_SEC
	side_swap_enabled = true
	_net_sync_timer = 0.0
	duel_tag_cooldown = 0.0
	duel_last_touch_pos = Vector3.ZERO
	duel_last_touch_msec = 0
	_duel_score_acc = 0.0
	_duel_net_sync_timer = 0.0
	duel_local_runner_sec = 0.0
	duel_local_chaser_sec = 0.0
	duel_zone_active = false
	duel_wall_zone_active = false
	duel_zone_center = Vector3.ZERO
	duel_zone_r0 = 0.0
	duel_zone_r_min = 0.0
	duel_zone_radius = 0.0
	_duel_zone_penalty_acc_orange = 0.0
	_duel_zone_penalty_acc_blue = 0.0
	reset_duel_chase_state()
	var gr = _game_rules()
	if gr:
		gr.current_phase = gr.MatchPhase.LOBBY
	var mode_cfg = gr.get_mode_cfg(gr.current_mode) if gr else {}
	match_duration = mode_cfg.get("match_duration", mode_cfg.get("match_duration_sec", _GameRulesClass.MATCH_DEFAULT_DURATION_SEC))
	is_match_active = false
	score_changed.emit(blue_score, orange_score)
	timer_changed.emit(match_duration)

func add_score(team: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	var gr_a = _game_rules()
	if gr_a != null and gr_a.has_method("is_free_flight") and gr_a.is_free_flight():
		return
	var net = _get_network_manager()
	if net and net.is_network_active and not net.is_host:
		return # In net match, host authoritatively sets score
	if team == "blue":
		blue_score += amount
	elif team == "orange":
		orange_score += amount
	_log_match(1, "score_added", {"team": team, "amount": amount, "blue": blue_score, "orange": orange_score})
	score_changed.emit(blue_score, orange_score)
	var team_name_tr: String = I18nScript.t("BLUE") if team == "blue" else I18nScript.t("ORANGE")
	score_event_notified.emit(team, "goal", amount, I18nScript.t("GOAL! %s team scored!") % team_name_tr)
	_broadcast_net_score()

func add_goal(team: String) -> void:
	add_score(team, 1)

func steal_score(_raider_team: String, _victim_team: String, _amount: int = 0, _multiplier: float = 1.0) -> int:
	return 0

func _broadcast_net_score() -> void:
	var net = _get_network_manager()
	if not net or not net.is_network_active or not net.is_host or not is_inside_tree():
		return
	var mp: MultiplayerAPI = get_tree().get_multiplayer() if get_tree() else null
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if ("is_webrtc_session" in net) and bool(net.is_webrtc_session):
		if net.has_method("rpc_sync_score"):
			net.rpc_sync_score(blue_score, orange_score, match_time)
		var rtc_peers: Array = net.get_connected_webrtc_peers() if net.has_method("get_connected_webrtc_peers") else []
		for rtc_pid in rtc_peers:
			net.rpc_id(int(rtc_pid), "rpc_sync_score", blue_score, orange_score, match_time)
	elif not mp.get_peers().is_empty():
		net.rpc("rpc_sync_score", blue_score, orange_score, match_time)
	elif net.has_method("rpc_sync_score"):
		net.rpc_sync_score(blue_score, orange_score, match_time)

func get_score(team: String) -> int:
	return blue_score if team == "blue" else orange_score

func reset_duel_chase_state() -> void:
	duel_chase_elapsed = 0.0
	duel_chase_runner_earned = 0.0
	duel_bounty_allow_fast_bonus = true
	_duel_prev_chaser_alive = false
	var gr = _game_rules()
	var is_d: bool = gr != null and gr.has_method("is_duel") and gr.is_duel()
	duel_bounty_pool = int(gr.DUEL_BOUNTY_FAST_MAX) if (is_d and "DUEL_BOUNTY_FAST_MAX" in gr) else 0
	_duel_bounty_acc = 0.0
	duel_slowdown_pct = 0.0
	duel_slowdown_progress = 0.0
	duel_fatigue_extra_pct = 0.0
	duel_fatigue_pct = 0.0
	duel_rest_hold_sec = 0.0
	duel_fatigue_state = gr.DuelFatigueState.PAUSED if (gr and "DuelFatigueState" in gr) else 0
	_duel_fatigue_resting = false
	_duel_slowdown_paused = false
	_duel_slowdown_net_sync_timer = 0.0
	_duel_bounty_net_sync_timer = 0.0
	_duel_zone_penalty_acc_orange = 0.0
	_duel_zone_penalty_acc_blue = 0.0
	if is_d and is_match_active:
		duel_tag_cooldown = gr.DUEL_TAG_COOLDOWN if "DUEL_TAG_COOLDOWN" in gr else 3.0
		var net_r: Node = _get_network_manager()
		_sync_duel_slowdown_to_net(0.0, net_r, true)
		_sync_duel_bounty_to_net(0.0, net_r, true)

func swap_duel_scores_on_role_change() -> void:
	var gr = _game_rules()
	var max_score: int = gr.DUEL_MAX_SCORE if gr else 999999
	var bounty_awarded: int = duel_bounty_pool
	if duel_bounty_pool > 0:
		blue_score = mini(blue_score + duel_bounty_pool, max_score)
	if is_inside_tree():
		var st_svc: Node = get_node_or_null("/root/StatsService")
		if st_svc != null and st_svc.has_method("notify_duel_scores_swapping"):
			st_svc.notify_duel_scores_swapping()
	var tmp: int = blue_score
	blue_score = orange_score
	orange_score = tmp
	_duel_score_acc = 0.0
	reset_duel_chase_state()
	duel_tag_cooldown = gr.DUEL_TAG_COOLDOWN if gr else 3.0
	_log_match(1, "duel_role_swap", {"blue": blue_score, "orange": orange_score, "bounty": bounty_awarded, "offline": true})
	score_changed.emit(blue_score, orange_score)
	_broadcast_net_score()

func handle_duel_offline_runner_died() -> void:
	swap_duel_scores_on_role_change()
	duel_local_roles_swapped.emit()

func _step_duel_logic(delta: float, gr: Object, net: Node) -> void:
	if duel_tag_cooldown > 0.0:
		duel_tag_cooldown = maxf(0.0, duel_tag_cooldown - delta)

	# Сужение безопасной сферы ровно за время матча до минимального боевого радиуса
	if duel_zone_active and not is_infinite_mode and match_duration > 0.0:
		var prog: float = clampf(match_time / match_duration, 0.0, 1.0)
		duel_zone_radius = _compute_duel_zone_radius(prog, gr)

	# Учёт времени в ролях убегающего и догоняющего (с)
	if net and net.is_network_active and net.is_host:
		for pid in net.players:
			var p = net.players[pid]
			if p.team == "orange":
				p.stat_duel_runner_sec += delta
			elif p.team == "blue":
				p.stat_duel_chaser_sec += delta

	if not is_inside_tree() or not get_tree() or not get_tree().root.has_node("DroneStateSync"):
		return
	var dss: Node = get_tree().root.get_node("DroneStateSync")
	var raw_drone: Variant = dss.get("_local_drone_ref")
	if not is_instance_valid(raw_drone) or not (raw_drone is Node3D):
		return
	var local_drone: Node = raw_drone as Node

	var local_team: String = str(local_drone.get("current_team"))
	if not (net and net.is_network_active):
		if local_team == "orange":
			duel_local_runner_sec += delta
		else:
			duel_local_chaser_sec += delta

	var opp_proxy: Node = null
	var opp_pid: int = -1
	if "remote_drones" in local_drone and local_drone.remote_drones is Dictionary:
		for pid in local_drone.remote_drones:
			var p = local_drone.remote_drones[pid]
			if is_instance_valid(p) and p is Node3D:
				opp_proxy = p
				opp_pid = int(pid)
				break

	var local_dead: bool = bool(local_drone.get("is_dead"))
	var opp_dead: bool = bool(opp_proxy.get("is_dead")) if opp_proxy != null else false

	# Проверка штрафов за выход за пределы безопасной зоны (сужающийся шар или стена-зона)
	var score_updated: bool = false
	var orange_in_zone: bool = true
	if is_any_duel_zone_active():
		var has_orange: bool = false
		var orange_pos: Vector3 = Vector3.ZERO
		var has_blue: bool = false
		var blue_pos: Vector3 = Vector3.ZERO
		if local_team == "orange":
			if not local_dead:
				has_orange = true
				orange_pos = (local_drone as Node3D).global_position
			if opp_proxy != null and not opp_dead:
				has_blue = true
				blue_pos = (opp_proxy as Node3D).global_position
		else:
			if not local_dead:
				has_blue = true
				blue_pos = (local_drone as Node3D).global_position
			if opp_proxy != null and not opp_dead:
				has_orange = true
				orange_pos = (opp_proxy as Node3D).global_position

		if has_orange:
			var depth_o: float = get_duel_zone_outside_depth(orange_pos)
			if depth_o > 0.0:
				orange_in_zone = false
				_duel_score_acc = 0.0
				_duel_zone_penalty_acc_orange += gr.calculate_duel_zone_penalty(depth_o) * delta
				var sub_o: int = int(floor(_duel_zone_penalty_acc_orange))
				if sub_o > 0:
					_duel_zone_penalty_acc_orange -= float(sub_o)
					var next_o: int = maxi(0, orange_score - sub_o)
					if next_o != orange_score:
						orange_score = next_o
						score_updated = true
			else:
				_duel_zone_penalty_acc_orange = 0.0

		if has_blue:
			var depth_b: float = get_duel_zone_outside_depth(blue_pos)
			if depth_b > 0.0:
				# Если убегающий сам за зоной, догоняющий получает сниженный штраф при его преследовании
				var chaser_mult: float = 1.0
				if not orange_in_zone and "DUEL_CHASER_OUT_PENALTY_MULT" in gr:
					chaser_mult = gr.DUEL_CHASER_OUT_PENALTY_MULT
				_duel_zone_penalty_acc_blue += gr.calculate_duel_zone_penalty(depth_b) * chaser_mult * delta
				var sub_b: int = int(floor(_duel_zone_penalty_acc_blue))
				if sub_b > 0:
					_duel_zone_penalty_acc_blue -= float(sub_b)
					var next_b: int = maxi(0, blue_score - sub_b)
					if next_b != blue_score:
						blue_score = next_b
						score_updated = true
			else:
				_duel_zone_penalty_acc_blue = 0.0

	var prev_paused_early: bool = _duel_slowdown_paused
	var prev_state_early: int = duel_fatigue_state
	if opp_proxy == null:
		_duel_slowdown_paused = true
		_step_duel_fatigue_state(delta, gr, 0.0, true, false)
		_sync_duel_slowdown_to_net(delta, net, (not prev_paused_early) or duel_fatigue_state != prev_state_early)
		if score_updated:
			score_changed.emit(blue_score, orange_score)
		return

	if local_dead and opp_dead:
		var prev_pct_dead: float = duel_fatigue_pct
		if _duel_prev_chaser_alive:
			reset_duel_bounty_on_hunter_death(net)
		_duel_prev_chaser_alive = false
		_duel_slowdown_paused = true
		_reset_duel_fatigue_only(gr)
		_sync_duel_slowdown_to_net(delta, net, (not prev_paused_early) or duel_fatigue_state != prev_state_early or prev_pct_dead > 0.0001)
		if score_updated:
			score_changed.emit(blue_score, orange_score)
		return

	var dist: float = 5.0
	if not local_dead and not opp_dead:
		dist = (local_drone as Node3D).global_position.distance_to((opp_proxy as Node3D).global_position)

		# Фиксация касания по дистанции (как отбор в футболе)
		if duel_tag_cooldown <= 0.0 and dist <= gr.get_player_touch_radius():
			var runner_node_t: Node3D = (local_drone as Node3D) if local_team == "orange" else (opp_proxy as Node3D)
			var hunter_node_t: Node3D = (opp_proxy as Node3D) if local_team == "orange" else (local_drone as Node3D)
			if runner_node_t and hunter_node_t:
				duel_last_touch_pos = runner_node_t.global_position.lerp(hunter_node_t.global_position, 0.35)
				duel_last_touch_msec = Time.get_ticks_msec()
			var explode_on_touch: bool = false
			if net and net.is_network_active:
				explode_on_touch = bool(net.get("duel_explode_on_touch"))
			else:
				var ss_e: Node = get_tree().root.get_node_or_null("SettingsService") if get_tree() else null
				if ss_e and "duel_explode_on_touch" in ss_e:
					explode_on_touch = bool(ss_e.duel_explode_on_touch)

			if explode_on_touch:
				if net and net.is_network_active and net.is_host:
					var victim_pid: int = net.my_peer_id if local_team == "orange" else opp_pid
					if victim_pid > 0:
						duel_tag_cooldown = gr.DUEL_TAG_COOLDOWN
						net.broadcast_exploding_ball_kill(victim_pid)
						return
				elif local_team == "orange":
					if local_drone.has_method("die"):
						local_drone.die()
					return
				else:
					var brain: Node = opp_proxy.get_node_or_null("BotBrain")
					if brain and brain.has_method("kill_duel_bot"):
						brain.kill_duel_bot()
					elif opp_proxy.has_method("die"):
						opp_proxy.die()

			var bounty_awarded: int = duel_bounty_pool
			if duel_bounty_pool > 0:
				blue_score = mini(blue_score + duel_bounty_pool, gr.DUEL_MAX_SCORE)
			if is_inside_tree():
				var st_svc_d: Node = get_node_or_null("/root/StatsService")
				if st_svc_d != null and st_svc_d.has_method("notify_duel_scores_swapping"):
					st_svc_d.notify_duel_scores_swapping()
			var tmp: int = blue_score
			blue_score = orange_score
			orange_score = tmp
			_duel_score_acc = 0.0
			reset_duel_chase_state()
			duel_tag_cooldown = gr.DUEL_TAG_COOLDOWN
			_log_match(1, "duel_role_swap", {
				"blue": blue_score,
				"orange": orange_score,
				"bounty": bounty_awarded,
				"dist": snappedf(dist, 0.01),
			})
			if net and net.is_network_active and net.is_host:
				net.swap_duel_roles_on_host()
				_broadcast_net_score()
			else:
				duel_local_roles_swapped.emit()
			score_changed.emit(blue_score, orange_score)
			return

	var runner_alive: bool = (not local_dead) if local_team == "orange" else (not opp_dead)
	var chaser_alive: bool = (not local_dead) if local_team == "blue" else (not opp_dead)
	var prev_paused: bool = _duel_slowdown_paused
	var prev_fatigue_state: int = duel_fatigue_state
	var prev_fatigue_pct: float = duel_fatigue_pct
	var prev_allow_fast: bool = duel_bounty_allow_fast_bonus
	var bounty_reset_now: bool = false
	if not chaser_alive and _duel_prev_chaser_alive:
		bounty_reset_now = reset_duel_bounty_on_hunter_death(net)
	_duel_prev_chaser_alive = chaser_alive
	_duel_slowdown_paused = not (runner_alive and chaser_alive)

	# Накопление очков убегающего и награды за поимку (Bounty) после окончания кулдауна касания (Bounty не зависит от отдыха)
	if duel_tag_cooldown <= 0.0 and runner_alive:
		if chaser_alive:
			duel_chase_elapsed += delta
		if orange_in_zone:
			var rate: float = gr.calculate_duel_rate(dist) if chaser_alive else gr.DUEL_RATE_MIN
			_duel_score_acc += rate * delta
			if chaser_alive:
				duel_chase_runner_earned += rate * delta
			var add_pts: int = int(floor(_duel_score_acc))
			if add_pts > 0:
				_duel_score_acc -= float(add_pts)
				var next_orange: int = mini(orange_score + add_pts, gr.DUEL_MAX_SCORE)
				if next_orange != orange_score:
					orange_score = next_orange
					score_updated = true
		if gr.has_method("calculate_duel_bounty"):
			duel_bounty_pool = gr.calculate_duel_bounty(duel_chase_elapsed, duel_chase_runner_earned, duel_bounty_allow_fast_bonus)

	if not runner_alive:
		_reset_duel_fatigue_only(gr)
	else:
		var fatigue_active: bool = (duel_tag_cooldown <= 0.0) and runner_alive and chaser_alive
		var runner_node: Node = local_drone if local_team == "orange" else opp_proxy
		var runner_speed: float = _get_duel_runner_speed(runner_node)
		_step_duel_fatigue_state(delta, gr, runner_speed, orange_in_zone, fatigue_active)

	var force_fatigue_sync: bool = (
		_duel_slowdown_paused != prev_paused
		or duel_fatigue_state != prev_fatigue_state
		or (not runner_alive and prev_fatigue_pct > 0.0001)
	)
	_sync_duel_slowdown_to_net(delta, net, force_fatigue_sync)
	if not bounty_reset_now:
		_sync_duel_bounty_to_net(delta, net, duel_bounty_allow_fast_bonus != prev_allow_fast)

	if score_updated:
		score_changed.emit(blue_score, orange_score)

	if net and net.is_network_active and net.is_host:
		_duel_net_sync_timer += delta
		if score_updated and _duel_net_sync_timer >= _GameRulesClass.NET_DUEL_SCORE_SYNC_INTERVAL:
			_duel_net_sync_timer = 0.0
			_broadcast_net_score()
