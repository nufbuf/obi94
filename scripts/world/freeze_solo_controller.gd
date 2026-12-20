class_name FreezeSoloController
extends Node

# ==============================================================================
# FreezeSoloController: Контроллер одиночного режима «Заморозка» (П5б, Этап 4)
# - Управляет FreezeTagManager в соло-матче с ботами
# - Синхронизирует позиции и состояния (заморозка, разморозка, смерть, смена раунда)
# - Предоставляет безопасный спавн до 4v4 на картах обоих типов (football и duel)
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const FreezeTagManagerScript = preload("res://game/freeze_tag_manager.gd")
const CombatVfxScript = preload("res://scripts/world/combat_vfx.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var mgr: Node = null
var _drone: Node = null
var _bots: Array[Dictionary] = [] # [{"pid": int, "proxy": Node, "brain": Node}]
var _start_hunter_team: String = "blue"
var _last_round_handled: int = 0
var _last_countdown_sec: int = -1
var _last_headstart_sec: int = -1
var _cached_sfx: Node = null


func _get_sfx() -> Node:
	if _cached_sfx != null and is_instance_valid(_cached_sfx):
		return _cached_sfx
	if not is_inside_tree():
		return null
	_cached_sfx = get_node_or_null("/root/SfxService")
	return _cached_sfx


static func _get_safe_bounds_min() -> Vector3:
	var am: Vector3 = CustomMapIO.active_arena_min
	if CustomMapIO.active_world_mode == CustomMapIO.WORLD_MODE_OPEN:
		return Vector3(am.x + 0.8, maxf(0.35, am.y + 0.4), am.z + 0.8)
	return Vector3(am.x + 0.8, 0.35, am.z + 0.8)


static func _get_safe_bounds_max() -> Vector3:
	var am: Vector3 = CustomMapIO.active_arena_max
	if CustomMapIO.active_world_mode == CustomMapIO.WORLD_MODE_OPEN:
		var max_y: float = (am.y - 0.8) if am.y < 10000.0 else maxf(50.0, CustomMapIO.active_bounds_pos.y + CustomMapIO.active_bounds_size.y * 0.5)
		return Vector3(am.x - 0.8, maxf(max_y, 2.0), am.z - 0.8)
	return Vector3(am.x - 0.8, minf(am.y - 0.8, 50.0), am.z - 0.8)


static func _is_point_within_arena(pos: Vector3) -> bool:
	if not is_finite(pos.x) or not is_finite(pos.y) or not is_finite(pos.z):
		return false
	if pos.y < 0.30:
		return false
	if CustomMapIO.active_world_mode == CustomMapIO.WORLD_MODE_OPEN:
		if CustomMapIO.active_bounds_enabled:
			return CustomMapIO.is_point_inside_bounds(pos, 0.8)
		return true
	var bmin: Vector3 = _get_safe_bounds_min()
	var bmax: Vector3 = _get_safe_bounds_max()
	if bmin.x < bmax.x and bmin.z < bmax.z:
		return pos.x >= bmin.x and pos.x <= bmax.x and pos.y >= bmin.y and pos.y <= bmax.y and pos.z >= bmin.z and pos.z <= bmax.z
	return true


static func _is_spawn_pos_safe(space: PhysicsDirectSpaceState3D, shape_query: PhysicsShapeQueryParameters3D, pos: Vector3, existing_positions: Array[Vector3]) -> bool:
	if not _is_point_within_arena(pos):
		return false
	for prev in existing_positions:
		if pos.distance_squared_to(prev) < 1.15 * 1.15:
			return false
	if space != null and shape_query != null:
		shape_query.transform = Transform3D(Basis.IDENTITY, pos)
		if not space.intersect_shape(shape_query, 1).is_empty():
			return false
	return true


static func _build_slot_candidates(base_xf: Transform3D, slot_idx: int) -> Array[Vector3]:
	var b: Basis = Basis(Vector3.UP, base_xf.basis.get_euler().y)
	var r: Vector3 = b.x.normalized()
	var bk: Vector3 = b.z.normalized()
	var u: Vector3 = Vector3.UP
	var origin: Vector3 = base_xf.origin

	var primary_offsets: Array[Vector3] = [
		Vector3.ZERO,
		r * 2.0,
		-r * 2.0,
		bk * 2.0,
	]
	var secondary_offsets: Array[Vector3] = [
		Vector3.ZERO,
		r * 1.4,
		-r * 1.4,
		bk * 1.4,
		-bk * 1.4,
		r * 2.8,
		-r * 2.8,
		(r + bk) * 1.6,
		(-r + bk) * 1.6,
		(r - bk) * 1.6,
		(-r - bk) * 1.6,
		u * 1.4,
		u * 1.4 + r * 1.6,
		u * 1.4 - r * 1.6,
		u * 1.4 + bk * 1.6,
		u * 1.4 - bk * 1.6,
		u * 2.6,
	]

	var out: Array[Vector3] = []
	var start_off: Vector3 = primary_offsets[clampi(slot_idx, 0, primary_offsets.size() - 1)]
	out.append(origin + start_off)
	for off in secondary_offsets:
		var cand: Vector3 = origin + off
		if not out.has(cand):
			out.append(cand)
	return out


## Строит массив безопасных Transform3D для 1..4 участников команды без застревания в стенах
static func build_team_spawn_positions(tree: SceneTree, world: World3D, team: String, count: int, fallback_transforms: Array[Transform3D] = []) -> Array[Transform3D]:
	var n: int = clampi(count, 1, 4)
	var result: Array[Transform3D] = []
	var norm_team: String = "orange" if team.to_lower() == "orange" else "blue"

	if tree != null:
		var freeze_grp: String = "freeze_spawn_" + norm_team
		var freeze_pads := tree.get_nodes_in_group(freeze_grp)
		if not freeze_pads.is_empty() and freeze_pads[0] is Node3D:
			var pad_node := freeze_pads[0] as Node3D
			var pad_xf: Transform3D = pad_node.global_transform if pad_node.is_inside_tree() else pad_node.transform
			var pad_yaw: float = pad_xf.basis.get_euler().y
			var pad_rot := Basis(Vector3.UP, pad_yaw)
			for i in range(n):
				var slot_node := pad_node.get_node_or_null("Slot_%d" % i) as Node3D
				var slot_pos: Vector3
				if slot_node != null:
					slot_pos = (slot_node.global_transform if (pad_node.is_inside_tree() and slot_node.is_inside_tree()) else (pad_xf * slot_node.transform)).origin
				else:
					var off_v: Vector3 = CustomMapIO.FREEZE_SPAWN_SLOT_OFFSETS[clampi(i, 0, CustomMapIO.FREEZE_SPAWN_SLOT_OFFSETS.size() - 1)]
					slot_pos = pad_xf.origin + pad_rot * off_v
				result.append(Transform3D(pad_rot, slot_pos))
			return result

	var has_duel_anchor: bool = false
	var duel_anchor_xf: Transform3D = Transform3D.IDENTITY
	if tree != null:
		var duel_grp: String = "duel_spawn_2" if norm_team == "blue" else "duel_spawn_1"
		var duel_spawns := tree.get_nodes_in_group(duel_grp)
		if not duel_spawns.is_empty() and duel_spawns[0] is Node3D:
			var dsp := duel_spawns[0] as Node3D
			duel_anchor_xf = dsp.global_transform if dsp.is_inside_tree() else dsp.transform
			var yaw: float = duel_anchor_xf.basis.get_euler().y
			duel_anchor_xf.basis = Basis(Vector3.UP, yaw)
			has_duel_anchor = true

	var space: PhysicsDirectSpaceState3D = world.direct_space_state if world != null else null
	var shape_query: PhysicsShapeQueryParameters3D = null
	if space != null:
		shape_query = PhysicsShapeQueryParameters3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = GameRules.DRONE_RADIUS + 0.15
		shape_query.shape = sphere
		shape_query.collision_mask = 1
		shape_query.collide_with_areas = false
		shape_query.collide_with_bodies = true

	var used_positions: Array[Vector3] = []
	for i in range(n):
		var base_xf: Transform3D = duel_anchor_xf
		if not has_duel_anchor:
			if i < fallback_transforms.size():
				base_xf = fallback_transforms[i]
			elif not fallback_transforms.is_empty():
				base_xf = fallback_transforms[0]
			else:
				var def_z: float = -40.0 if norm_team == "blue" else 40.0
				var def_yaw: float = PI if norm_team == "blue" else 0.0
				var x_coords: Array[float] = [-4.5, -1.5, 1.5, 4.5]
				base_xf = Transform3D(Basis(Vector3.UP, def_yaw), Vector3(x_coords[i], 1.2, def_z))
			base_xf.basis = Basis(Vector3.UP, base_xf.basis.get_euler().y)

		var candidates: Array[Vector3] = _build_slot_candidates(base_xf, i)
		var chosen: Vector3 = candidates[0]
		var found: bool = false
		for cand in candidates:
			if _is_spawn_pos_safe(space, shape_query, cand, used_positions):
				chosen = cand
				found = true
				break
		if not found:
			# Запасной поиск без учёта used_positions (только без геометрии и внутри арены)
			var empty_used: Array[Vector3] = []
			for cand in candidates:
				if _is_spawn_pos_safe(space, shape_query, cand, empty_used):
					chosen = cand
					found = true
					break
		if not found:
			chosen = candidates[0]
			chosen.y = maxf(chosen.y, 0.5)
		used_positions.append(chosen)
		result.append(Transform3D(base_xf.basis, chosen))
	return result


## Подбор безопасной точки спавна для конкретного слота (0..3)
static func resolve_safe_spawn(tree: SceneTree, world: World3D, team: String, slot_idx: int, fallback_xf: Transform3D) -> Transform3D:
	var idx: int = clampi(slot_idx, 0, 3)
	var fallbacks: Array[Transform3D] = []
	for i in range(idx + 1):
		fallbacks.append(fallback_xf)
	var list: Array[Transform3D] = build_team_spawn_positions(tree, world, team, idx + 1, fallbacks)
	if idx < list.size():
		return list[idx]
	return fallback_xf


func setup(
	p_drone: Node,
	p_start_hunter_team: String,
	p_rounds: int,
	p_round_sec: float,
	p_unfreeze_sec: float,
	p_respawn_enabled: bool = GameRules.FREEZE_RESPAWN_ENABLED_DEFAULT,
	p_respawn_sec: float = GameRules.FREEZE_RESPAWN_SEC_DEFAULT
) -> void:
	_drone = p_drone
	_start_hunter_team = "orange" if p_start_hunter_team.to_lower() == "orange" else "blue"
	_last_round_handled = 0
	_last_countdown_sec = -1
	_last_headstart_sec = -1

	var ss: Node = get_node_or_null("/root/SettingsService")
	if ss != null and "freeze_touch_radius" in ss:
		GameRules.player_touch_radius = GameRules.clamp_player_touch_radius(float(ss.freeze_touch_radius))

	mgr = FreezeTagManagerScript.new()
	mgr.name = "FreezeTagManager"
	var arena_parent: Node = get_parent() if get_parent() != null else self
	arena_parent.add_child(mgr)
	mgr.configure(p_rounds, p_round_sec, p_unfreeze_sec, p_respawn_enabled, p_respawn_sec)

	mgr.player_frozen.connect(_on_player_frozen)
	mgr.unfreeze_progress_changed.connect(_on_unfreeze_progress_changed)
	mgr.unfreeze_checkpoint_reached.connect(_on_unfreeze_checkpoint_reached)
	mgr.unfreeze_flyby_triggered.connect(_on_unfreeze_flyby_triggered)
	mgr.anti_camping_changed.connect(_on_anti_camping_changed)
	mgr.player_unfrozen.connect(_on_player_unfrozen)
	mgr.player_respawned.connect(_on_player_respawned)
	mgr.runner_headstart_ended.connect(_on_runner_headstart_ended)
	mgr.round_started.connect(_on_round_started)
	mgr.round_ended.connect(_on_round_ended)
	mgr.match_ended.connect(_on_match_ended)

	_register_participants()

	if _drone != null and is_instance_valid(_drone):
		if _drone.has_method("set_freeze_tag_manager"):
			_drone.set_freeze_tag_manager(mgr)
		if _drone.get("freeze_hud") != null:
			var fhud: Node = _drone.get("freeze_hud")
			if fhud.get("minimap") != null and fhud.minimap.has_method("rebuild_map_cache"):
				fhud.minimap.rebuild_map_cache(arena_parent)

	var st_svc: Node = get_node_or_null("/root/StatsService")
	if st_svc != null and st_svc.has_method("attach_freeze_tag_manager"):
		st_svc.attach_freeze_tag_manager(mgr)

	mgr.start_match(_start_hunter_team)


func _register_participants() -> void:
	_bots.clear()
	if mgr == null:
		return
	if _drone != null and is_instance_valid(_drone):
		var local_pid: int = int(_drone.get("net_peer_id")) if _drone.get("net_peer_id") != null else 1
		var local_team: String = str(_drone.get("current_team")) if _drone.get("current_team") != null else "blue"
		mgr.register_player(local_pid, local_team)
		var remotes = _drone.get("remote_drones")
		if remotes is Dictionary:
			var sorted_pids: Array[int] = []
			for k in remotes.keys():
				sorted_pids.append(int(k))
			sorted_pids.sort()
			for pid in sorted_pids:
				var proxy = remotes[pid]
				if proxy == null or not is_instance_valid(proxy):
					continue
				var b_team: String = str(proxy.get("team")) if proxy.get("team") != null else "orange"
				mgr.register_player(pid, b_team)
				var brain: Node = proxy.get_node_or_null("BotBrain")
				if brain != null and brain.has_method("set_freeze_manager"):
					brain.set_freeze_manager(mgr)
				_bots.append({"pid": pid, "proxy": proxy, "brain": brain})


func restart_match() -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	_last_round_handled = 0
	if _drone != null and is_instance_valid(_drone):
		_drone.set("_post_goal_locked", false)
		_drone.set("_post_goal_lock_timeout", 0.0)
	_register_participants()
	var st_svc: Node = get_node_or_null("/root/StatsService")
	if st_svc != null and st_svc.has_method("attach_freeze_tag_manager"):
		st_svc.attach_freeze_tag_manager(mgr)

	mgr.start_match(_start_hunter_team)


func _physics_process(delta: float) -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	if get_tree() != null and get_tree().paused:
		return

	if _drone != null and is_instance_valid(_drone):
		var local_pid: int = int(_drone.get("net_peer_id"))
		if not bool(_drone.get("is_dead")) and not bool(_drone.get("is_frozen")):
			mgr.update_player_position(local_pid, (_drone as Node3D).global_position)

	for b in _bots:
		var proxy = b.get("proxy")
		if proxy == null or not is_instance_valid(proxy):
			continue
		if bool(proxy.get("is_dead")) or bool(proxy.get("is_frozen")):
			continue
		mgr.update_player_position(int(b["pid"]), (proxy as Node3D).global_position)

	mgr.tick(delta)

	var sfx: Node = _get_sfx()
	if sfx != null:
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
	if _drone != null and is_instance_valid(_drone) and _drone.has_method("apply_freeze_role_color"):
		var l_team: String = str(_drone.get("current_team")) if _drone.get("current_team") != null else "blue"
		_drone.apply_freeze_role_color(l_team == norm_h)
	for b in _bots:
		var proxy = b.get("proxy")
		if proxy == null or not is_instance_valid(proxy):
			continue
		var b_team: String = str(proxy.get("team")) if proxy.get("team") != null else "orange"
		var role_key: String = "blue" if b_team == norm_h else "orange"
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

	if _drone != null and is_instance_valid(_drone):
		_drone.set("force_infinite_hp", false)
		_drone.set("is_in_home_base", false)
		if _drone.has_method("_find_spawn_transform"):
			_drone.set("spawn_transform", _drone._find_spawn_transform(str(_drone.get("current_team")), 0))
		if _drone.has_method("reset_drone"):
			_drone.reset_drone(true)
		var lpid: int = int(_drone.get("net_peer_id"))
		mgr.update_player_position(lpid, (_drone as Node3D).global_position)

	for b in _bots:
		var proxy = b.get("proxy")
		var brain = b.get("brain")
		if proxy == null or not is_instance_valid(proxy):
			continue
		if brain != null and is_instance_valid(brain) and brain.has_method("reset_for_freeze_round"):
			brain.reset_for_freeze_round()
		elif proxy.has_method("reset_drone"):
			proxy.reset_drone(true)
		mgr.update_player_position(int(b["pid"]), (proxy as Node3D).global_position)

	_apply_round_role_colors(h_team)


func _on_runner_headstart_ended(_r_idx: int, _h_team: String) -> void:
	var sfx: Node = _get_sfx()
	if sfx != null and sfx.has_method("play_countdown_go"):
		sfx.play_countdown_go()


func _on_player_frozen(victim_id: int, hunter_id: int, frozen_pos: Vector3) -> void:
	var vfx_parent: Node = get_parent() if get_parent() != null else self
	CombatVfxScript.spawn_freeze_burst(vfx_parent, frozen_pos)
	if _drone != null and is_instance_valid(_drone):
		var d_rec = _drone.get("mod_demo")
		if d_rec != null and d_rec.has_method("add_event"):
			d_rec.add_event("freeze", hunter_id, victim_id, frozen_pos, I18nScript.t("Freeze"))
	var local_pid: int = int(_drone.get("net_peer_id")) if (_drone != null and is_instance_valid(_drone)) else -1
	var is_local: bool = (local_pid >= 0 and victim_id == local_pid)
	var is_local_hunter: bool = (local_pid >= 0 and hunter_id == local_pid and victim_id != local_pid)
	var sfx: Node = _get_sfx()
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
	for b in _bots:
		if int(b["pid"]) != victim_id:
			continue
		var proxy = b.get("proxy")
		var brain = b.get("brain")
		if proxy != null and is_instance_valid(proxy) and proxy.has_method("set_frozen_state"):
			proxy.set_frozen_state(true, 0.0, 0.0)
		if brain != null and is_instance_valid(brain) and brain.has_method("on_freeze_state_changed"):
			brain.on_freeze_state_changed(true, frozen_pos)
		break


func _get_ice_sphere_for_pid(pid: int) -> Node:
	if _drone != null and is_instance_valid(_drone) and pid == int(_drone.get("net_peer_id")):
		var local_ice = _drone.get("local_ice_sphere")
		return local_ice if (local_ice != null and is_instance_valid(local_ice)) else null
	for b in _bots:
		if int(b["pid"]) != pid:
			continue
		var proxy = b.get("proxy")
		if proxy != null and is_instance_valid(proxy):
			var p_ice = proxy.get("freeze_ice_sphere")
			return p_ice if (p_ice != null and is_instance_valid(p_ice)) else null
		break
	return null


func _on_unfreeze_checkpoint_reached(victim_id: int, cp_idx: int, _progress: float) -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	var pdata: Dictionary = mgr.get_player_data(victim_id)
	var fpos: Vector3 = pdata.get("frozen_pos", Vector3.ZERO)
	var is_local_or_near: bool = false
	if _drone != null and is_instance_valid(_drone):
		var lpid: int = int(_drone.get("net_peer_id"))
		is_local_or_near = (victim_id == lpid) or ((_drone as Node3D).global_position.distance_to(fpos) <= GameRules.FREEZE_UNFREEZE_RADIUS + 2.0)
	var sfx: Node = _get_sfx()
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
	var is_near: bool = (victim_id == lpid) or (rescuer_id == lpid)
	var sfx: Node = _get_sfx()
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
	for b in _bots:
		if int(b["pid"]) != victim_id:
			continue
		var proxy = b.get("proxy")
		if proxy != null and is_instance_valid(proxy) and proxy.has_method("set_unfreeze_progress"):
			proxy.set_unfreeze_progress(progress)
		break


func _on_player_unfrozen(victim_id: int, rescuer_ids: Array) -> void:
	var invuln: float = GameRules.FREEZE_POST_UNFREEZE_IMMUNITY_SEC
	var pdata: Dictionary = mgr.get_player_data(victim_id) if (mgr != null and is_instance_valid(mgr)) else {}
	var fpos: Vector3 = pdata.get("frozen_pos", Vector3.ZERO)
	var vfx_parent: Node = get_parent() if get_parent() != null else self
	CombatVfxScript.spawn_unfreeze_burst(vfx_parent, fpos)
	if _drone != null and is_instance_valid(_drone):
		var d_rec = _drone.get("mod_demo")
		if d_rec != null and d_rec.has_method("add_event"):
			var actor_id: int = int(rescuer_ids[0]) if not rescuer_ids.is_empty() else -1
			d_rec.add_event("unfreeze", actor_id, victim_id, fpos, I18nScript.t("Unfreeze"))
	var lpid: int = int(_drone.get("net_peer_id")) if (_drone != null and is_instance_valid(_drone)) else -1
	var is_local: bool = (victim_id == lpid) or rescuer_ids.has(lpid)
	var sfx: Node = _get_sfx()
	if sfx != null and sfx.has_method("play_unfreeze_complete"):
		sfx.play_unfreeze_complete(fpos, is_local)

	if _drone != null and is_instance_valid(_drone) and victim_id == lpid:
		if _drone.has_method("apply_local_freeze_state"):
			_drone.apply_local_freeze_state(false, Vector3.ZERO, 0.0, invuln)
		return
	for b in _bots:
		if int(b["pid"]) != victim_id:
			continue
		var proxy = b.get("proxy")
		var brain = b.get("brain")
		if proxy != null and is_instance_valid(proxy) and proxy.has_method("set_frozen_state"):
			proxy.set_frozen_state(false, 0.0, invuln)
		if brain != null and is_instance_valid(brain) and brain.has_method("on_freeze_state_changed"):
			brain.on_freeze_state_changed(false, Vector3.ZERO)
		break


func _pick_safe_respawn_transform(team: String, slot_idx: int) -> Transform3D:
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	var world: World3D = (_drone as Node3D).get_world_3d() if (_drone != null and is_instance_valid(_drone) and (_drone as Node3D).is_inside_tree()) else null
	var fallback_xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, -35.0 if team == "blue" else 35.0))
	if _drone != null and is_instance_valid(_drone) and _drone.has_method("_find_spawn_transform"):
		fallback_xf = _drone._find_spawn_transform(team, slot_idx)
	var candidates: Array[Transform3D] = build_team_spawn_positions(tree, world, team, 4, [fallback_xf])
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
	var sfx: Node = _get_sfx()
	var invuln: float = GameRules.FREEZE_RESPAWN_IMMUNITY_SEC

	if _drone != null and is_instance_valid(_drone) and pid == int(_drone.get("net_peer_id")):
		var team_l: String = str(_drone.get("current_team"))
		var xf_l: Transform3D = _pick_safe_respawn_transform(team_l, 0)
		_drone.set("spawn_transform", xf_l)
		if _drone.has_method("reset_drone"):
			_drone.reset_drone(true)
		var ice_node = _drone.get("local_ice_sphere")
		if ice_node != null and is_instance_valid(ice_node) and ice_node.has_method("set_invuln_active"):
			ice_node.set_invuln_active(true, invuln)
		mgr.update_player_position(pid, (_drone as Node3D).global_position)
		if sfx != null and sfx.has_method("play_drone_respawn"):
			sfx.play_drone_respawn((_drone as Node3D).global_position, true)
		return

	for i in range(_bots.size()):
		if int(_bots[i]["pid"]) != pid:
			continue
		var proxy = _bots[i].get("proxy")
		var brain = _bots[i].get("brain")
		if proxy == null or not is_instance_valid(proxy):
			break
		var b_team: String = str(proxy.get("team"))
		var xf_b: Transform3D = _pick_safe_respawn_transform(b_team, i % 4)
		proxy.set("spawn_transform", xf_b)
		if brain != null and is_instance_valid(brain):
			if brain.has_method("reset_for_freeze_round"):
				brain.reset_for_freeze_round()
			if brain.has_method("teleport_to"):
				brain.teleport_to(xf_b.origin)
		elif proxy.has_method("reset_drone"):
			proxy.reset_drone(true)
		if proxy.has_method("set_frozen_state"):
			proxy.set_frozen_state(false, 0.0, invuln)
		var h_team_cur: String = str(mgr.get("hunter_team")) if mgr.get("hunter_team") != null else _start_hunter_team
		var role_key_b: String = "blue" if b_team == h_team_cur else "orange"
		var role_col_b: Color = RemoteDroneProxyScript.TEAM_COLORS.get(role_key_b, Color(0.15, 0.75, 1.0))
		if proxy.has_method("set_visual_color_override"):
			proxy.set_visual_color_override(role_col_b)
		mgr.update_player_position(pid, (proxy as Node3D).global_position)
		if sfx != null and sfx.has_method("play_drone_respawn"):
			sfx.play_drone_respawn((proxy as Node3D).global_position, false)
		break


func _on_round_ended(_r_idx: int, winner_team: String, _reason: String, _h_team: String, _elapsed: float) -> void:
	var sfx: Node = _get_sfx()
	if sfx == null:
		return
	var local_team: String = str(_drone.get("current_team")) if (_drone != null and is_instance_valid(_drone)) else "blue"
	if sfx.has_method("play_match_end"):
		sfx.play_match_end(1 if winner_team == local_team else -1)


func _on_match_ended(winner_team: String, is_tiebreaker: bool, summary: Dictionary) -> void:
	if _drone == null or not is_instance_valid(_drone):
		return
	var wins = summary.get("round_wins", {})
	var wb: int = int(wins.get("blue", 0)) if wins is Dictionary else 0
	var wo: int = int(wins.get("orange", 0)) if wins is Dictionary else 0
	var h_times = summary.get("hunter_total_time", {})
	var tb: float = float(h_times.get("blue", 0.0)) if h_times is Dictionary else 0.0
	var to: float = float(h_times.get("orange", 0.0)) if h_times is Dictionary else 0.0
	var end_reason: String = I18nScript.t("After %d rounds (%d : %d)") % [int(summary.get("max_rounds", 0)), wb, wo]
	if is_tiebreaker:
		end_reason = I18nScript.t("Tiebreaker — hunter time: Blue %.1fs vs Orange %.1fs") % [tb, to]
	if _drone.has_method("_on_match_ended"):
		_drone._on_match_ended(winner_team, wb, wo, end_reason, false)
