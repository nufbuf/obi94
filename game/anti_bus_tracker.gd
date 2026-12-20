class_name AntiBusTracker
extends RefCounted

# ==============================================================================
# AntiBusTracker — расчёт правил защиты от тактики «автобус» (OO7)
# Работает на стороне хоста (или локально в соло), не зависит от 3D-сцены.
# ==============================================================================

const GameRulesScript = preload("res://autoload/game_rules.gd")

var _entries: Dictionary = {}
var _seq_counter: int = 0
# Переиспользуемые рабочие буферы (без ежетиковых аллокаций)
var _pushes_buf: Array[Dictionary] = []
var _states_buf: Dictionary = {}
var _hud_states_buf: Dictionary = {}
var _seen_ids_buf: Dictionary = {}
var _info_by_id_buf: Dictionary = {}
var _eligible_blue_buf: Array[Dictionary] = []
var _eligible_orange_buf: Array[Dictionary] = []
var _eligible_pool: Array[Dictionary] = []
var _rank_by_id_buf: Dictionary = {}
var _count_by_team_buf: Dictionary = {"blue": 0, "orange": 0}
var _ball_near_by_team_buf: Dictionary = {"blue": false, "orange": false}
var _stale_buf: Array = []
var _result_buf: Dictionary = {"pushes": [], "states": {}}


static func _cmp_enter_seq(a: Dictionary, b: Dictionary) -> bool:
	return int(a["seq"]) < int(b["seq"])


func reset_all() -> void:
	_entries.clear()
	_hud_states_buf.clear()
	_seq_counter = 0


func grant_spawn_grace(id: int) -> void:
	var e: Dictionary = _ensure_entry(id)
	e["spawn_grace"] = GameRulesScript.ANTI_BUS_SPAWN_GRACE_SEC
	e["violation_timer"] = 0.0
	e["foul_timer"] = 0.0
	e["in_zone"] = false
	e["tackle_shrunk"] = false
	e["status"] = GameRulesScript.AntiBusStatus.NONE
	e["progress"] = 0.0
	e["remaining"] = 0.0
	e["defenders"] = 0


func grant_all_spawn_grace() -> void:
	for id in _entries:
		grant_spawn_grace(int(id))


func _ensure_entry(id: int) -> Dictionary:
	if not _entries.has(id):
		_entries[id] = {
			"in_zone": false,
			"enter_seq": 0,
			"spawn_grace": GameRulesScript.ANTI_BUS_SPAWN_GRACE_SEC,
			"violation_timer": 0.0,
			"foul_timer": 0.0,
			"tackle_shrunk": false,
			"was_dead": false,
			"status": GameRulesScript.AntiBusStatus.NONE,
			"mode": GameRulesScript.AntiBusMode.LIMIT_ONE_GK,
			"progress": 0.0,
			"remaining": 0.0,
			"defenders": 0,
			"team": "",
			"peer_id": id,
		}
	return _entries[id]


func _make_hud_state(status: int, mode: int, progress: float, remaining: float, defenders: int, shrunk: bool) -> Dictionary:
	return {
		"status": status,
		"mode": mode,
		"progress": clampf(progress, 0.0, 1.0),
		"remaining": maxf(0.0, remaining),
		"defenders": maxi(0, defenders),
		"shrunk": shrunk,
	}


func _fill_hud_state(id: int, status: int, mode: int, progress: float, remaining: float, defenders: int, shrunk: bool) -> Dictionary:
	var st: Dictionary
	if _hud_states_buf.has(id):
		st = _hud_states_buf[id]
	else:
		st = {}
		_hud_states_buf[id] = st
	st["status"] = status
	st["mode"] = mode
	st["progress"] = clampf(progress, 0.0, 1.0)
	st["remaining"] = maxf(0.0, remaining)
	st["defenders"] = maxi(0, defenders)
	st["shrunk"] = shrunk
	return st


func _rank_team_eligible(team_key: String, arr: Array[Dictionary]) -> void:
	if arr.size() > 1:
		arr.sort_custom(_cmp_enter_seq)
	_count_by_team_buf[team_key] = arr.size()
	for idx in range(arr.size()):
		_rank_by_id_buf[int(arr[idx]["id"])] = idx


func step(delta: float, mode: int, phase_active: bool, ball_pos: Vector3, drones_info: Array) -> Dictionary:
	var dt: float = maxf(0.0, delta)
	var clamped_mode: int = GameRulesScript.clamp_anti_bus_mode(mode)
	_pushes_buf.clear()
	_states_buf.clear()
	_seen_ids_buf.clear()
	_result_buf["pushes"] = _pushes_buf
	_result_buf["states"] = _states_buf

	if not phase_active:
		for raw_info in drones_info:
			if not (raw_info is Dictionary):
				continue
			var info: Dictionary = raw_info
			var id: int = int(info.get("id", 0))
			if id == 0:
				continue
			_seen_ids_buf[id] = true
			var e: Dictionary = _ensure_entry(id)
			e["team"] = str(info.get("team", "")).to_lower()
			e["peer_id"] = int(info.get("peer_id", id))
			e["was_dead"] = bool(info.get("is_dead", false))
			grant_spawn_grace(id)
			e["mode"] = clamped_mode
			_states_buf[id] = _fill_hud_state(id, GameRulesScript.AntiBusStatus.NONE, clamped_mode, 0.0, 0.0, 0, false)
		_prune_stale_entries(_seen_ids_buf)
		return _result_buf

	var enter_r: float = GameRulesScript.get_anti_bus_zone_enter_radius(clamped_mode)
	var exit_r: float = enter_r + GameRulesScript.ANTI_BUS_HYSTERESIS_EXIT_EXTRA
	_eligible_blue_buf.clear()
	_eligible_orange_buf.clear()
	_info_by_id_buf.clear()
	var pool_idx: int = 0

	# Фаза 1: обновление геометрии, гистерезиса, спавн-грейса и отката фола
	for raw_info in drones_info:
		if not (raw_info is Dictionary):
			continue
		var info: Dictionary = raw_info
		var id: int = int(info.get("id", 0))
		if id == 0:
			continue
		_seen_ids_buf[id] = true
		_info_by_id_buf[id] = info
		var team: String = str(info.get("team", "")).to_lower()
		var peer_id: int = int(info.get("peer_id", id))
		var pos: Vector3 = info.get("pos", Vector3.ZERO)
		var is_dead: bool = bool(info.get("is_dead", false))
		var is_armed: bool = bool(info.get("is_armed", true))

		var e: Dictionary = _ensure_entry(id)
		e["team"] = team
		e["peer_id"] = peer_id
		e["mode"] = clamped_mode

		if is_dead or not is_armed or (team != "blue" and team != "orange"):
			e["in_zone"] = false
			e["violation_timer"] = 0.0
			e["foul_timer"] = 0.0
			e["tackle_shrunk"] = false
			e["spawn_grace"] = GameRulesScript.ANTI_BUS_SPAWN_GRACE_SEC
			e["was_dead"] = is_dead
			continue

		if bool(e["was_dead"]):
			# Только что возродился
			e["in_zone"] = false
			e["violation_timer"] = 0.0
			e["foul_timer"] = 0.0
			e["tackle_shrunk"] = false
			e["spawn_grace"] = GameRulesScript.ANTI_BUS_SPAWN_GRACE_SEC
		e["was_dead"] = false

		e["foul_timer"] = maxf(0.0, float(e["foul_timer"]) - dt)

		var dist: float = GameRulesScript.get_goal_zone_distance(pos, team)
		var behind: bool = GameRulesScript.is_behind_goal_backwall(pos, team)

		# Гистерезис входа/выхода
		if behind:
			e["in_zone"] = false
		elif not bool(e["in_zone"]) and dist <= enter_r:
			e["in_zone"] = true
			_seq_counter += 1
			e["enter_seq"] = _seq_counter
		elif bool(e["in_zone"]) and dist > exit_r:
			e["in_zone"] = false

		# Спавн-грейс 4.0 с (досрочно снимается при вылете за границу зоны)
		if float(e["spawn_grace"]) > 0.0:
			if dist > exit_r or behind:
				e["spawn_grace"] = 0.0
			else:
				e["spawn_grace"] = maxf(0.0, float(e["spawn_grace"]) - dt)

		if bool(e["in_zone"]) and float(e["spawn_grace"]) <= 0.0:
			var elig: Dictionary
			if pool_idx < _eligible_pool.size():
				elig = _eligible_pool[pool_idx]
			else:
				elig = {}
				_eligible_pool.append(elig)
			pool_idx += 1
			elig["id"] = id
			elig["seq"] = int(e["enter_seq"])
			if team == "blue":
				_eligible_blue_buf.append(elig)
			else:
				_eligible_orange_buf.append(elig)

	# Сортируем защитников в штрафной по порядку входа (первый = легитимный вратарь)
	_rank_by_id_buf.clear()
	_rank_team_eligible("blue", _eligible_blue_buf)
	_rank_team_eligible("orange", _eligible_orange_buf)

	_ball_near_by_team_buf["blue"] = GameRulesScript.get_goal_zone_distance(ball_pos, "blue") < GameRulesScript.ANTI_BUS_FOUR_SEC_BALL_PAUSE_DIST
	_ball_near_by_team_buf["orange"] = GameRulesScript.get_goal_zone_distance(ball_pos, "orange") < GameRulesScript.ANTI_BUS_FOUR_SEC_BALL_PAUSE_DIST

	# Фаза 2: расчёт правил и состояний HUD
	for id_val in _info_by_id_buf:
		var id: int = int(id_val)
		var info: Dictionary = _info_by_id_buf[id]
		var e: Dictionary = _entries[id]
		var team: String = str(e["team"])
		var peer_id: int = int(e["peer_id"])
		var pos: Vector3 = info.get("pos", Vector3.ZERO)
		var is_dead: bool = bool(info.get("is_dead", false))
		var is_armed: bool = bool(info.get("is_armed", true))

		if is_dead or not is_armed or (team != "blue" and team != "orange"):
			var idle_st: Dictionary = _fill_hud_state(id, GameRulesScript.AntiBusStatus.NONE, clamped_mode, 0.0, 0.0, 0, false)
			e["status"] = idle_st["status"]
			e["progress"] = 0.0
			e["remaining"] = 0.0
			e["defenders"] = 0
			_states_buf[id] = idle_st
			continue

		var is_eligible: bool = _rank_by_id_buf.has(id)
		var rank: int = int(_rank_by_id_buf.get(id, -1))
		var def_count: int = int(_count_by_team_buf.get(team, 0))
		var foul_t: float = float(e["foul_timer"])
		var viol_t: float = float(e["violation_timer"])
		var status: int = GameRulesScript.AntiBusStatus.NONE
		var progress: float = 0.0
		var remaining: float = 0.0
		var shrunk: bool = false

		match clamped_mode:
			GameRulesScript.AntiBusMode.LIMIT_ONE_GK:
				var overloaded: bool = def_count >= 2
				shrunk = is_eligible and overloaded
				e["tackle_shrunk"] = shrunk
				if foul_t > 0.0:
					status = GameRulesScript.AntiBusStatus.FOUL
					progress = foul_t / GameRulesScript.ANTI_BUS_LIMIT_GK_FOUL_SEC
					remaining = foul_t
					viol_t = maxf(0.0, viol_t - dt * GameRulesScript.ANTI_BUS_LEAKY_DECAY_RATE)
				elif is_eligible and overloaded and rank >= 1:
					viol_t += dt
					if viol_t >= GameRulesScript.ANTI_BUS_LIMIT_GK_BUILD_SEC:
						viol_t = 0.0
						foul_t = GameRulesScript.ANTI_BUS_LIMIT_GK_FOUL_SEC
						e["foul_timer"] = foul_t
						var push_dir: Vector3 = GameRulesScript.get_goal_push_direction(pos, team)
						_pushes_buf.append({
							"id": id,
							"peer_id": peer_id,
							"impulse": push_dir * GameRulesScript.ANTI_BUS_PUSH_SPEED,
						})
						status = GameRulesScript.AntiBusStatus.FOUL
						progress = 1.0
						remaining = foul_t
					else:
						status = GameRulesScript.AntiBusStatus.WARNING
						progress = viol_t / GameRulesScript.ANTI_BUS_LIMIT_GK_BUILD_SEC
						remaining = GameRulesScript.ANTI_BUS_LIMIT_GK_BUILD_SEC - viol_t
				else:
					viol_t = maxf(0.0, viol_t - dt * GameRulesScript.ANTI_BUS_LEAKY_DECAY_RATE)
					if is_eligible:
						status = GameRulesScript.AntiBusStatus.GK_OK
					else:
						status = GameRulesScript.AntiBusStatus.NONE
				e["violation_timer"] = viol_t

			GameRulesScript.AntiBusMode.FOUR_SEC_RULE:
				e["tackle_shrunk"] = false
				shrunk = false
				var ball_near: bool = bool(_ball_near_by_team_buf.get(team, false))
				if foul_t > 0.0:
					status = GameRulesScript.AntiBusStatus.FOUL
					progress = foul_t / GameRulesScript.ANTI_BUS_FOUR_SEC_FOUL_SEC
					remaining = foul_t
					viol_t = maxf(0.0, viol_t - dt * GameRulesScript.ANTI_BUS_LEAKY_DECAY_RATE)
				elif is_eligible:
					if ball_near:
						status = GameRulesScript.AntiBusStatus.PAUSED_BALL
						progress = viol_t / GameRulesScript.ANTI_BUS_FOUR_SEC_BUILD_SEC
						remaining = maxf(0.0, GameRulesScript.ANTI_BUS_FOUR_SEC_BUILD_SEC - viol_t)
					else:
						viol_t += dt
						if viol_t >= GameRulesScript.ANTI_BUS_FOUR_SEC_BUILD_SEC:
							viol_t = 0.0
							foul_t = GameRulesScript.ANTI_BUS_FOUR_SEC_FOUL_SEC
							e["foul_timer"] = foul_t
							var push_dir: Vector3 = GameRulesScript.get_goal_push_direction(pos, team)
							_pushes_buf.append({
								"id": id,
								"peer_id": peer_id,
								"impulse": push_dir * GameRulesScript.ANTI_BUS_PUSH_SPEED,
							})
							status = GameRulesScript.AntiBusStatus.FOUL
							progress = 1.0
							remaining = foul_t
						else:
							status = GameRulesScript.AntiBusStatus.WARNING
							progress = viol_t / GameRulesScript.ANTI_BUS_FOUR_SEC_BUILD_SEC
							remaining = GameRulesScript.ANTI_BUS_FOUR_SEC_BUILD_SEC - viol_t
				else:
					viol_t = maxf(0.0, viol_t - dt * GameRulesScript.ANTI_BUS_LEAKY_DECAY_RATE)
					status = GameRulesScript.AntiBusStatus.NONE
				e["violation_timer"] = viol_t

			GameRulesScript.AntiBusMode.SHRINK_TACKLE:
				e["violation_timer"] = 0.0
				e["foul_timer"] = 0.0
				shrunk = is_eligible and (def_count >= 2)
				e["tackle_shrunk"] = shrunk
				if shrunk:
					status = GameRulesScript.AntiBusStatus.SHRUNK
				else:
					status = GameRulesScript.AntiBusStatus.NONE

		var hud_st: Dictionary = _fill_hud_state(id, status, clamped_mode, progress, remaining, def_count, shrunk)
		e["status"] = hud_st["status"]
		e["progress"] = hud_st["progress"]
		e["remaining"] = hud_st["remaining"]
		e["defenders"] = hud_st["defenders"]
		_states_buf[id] = hud_st

	_prune_stale_entries(_seen_ids_buf)
	return _result_buf


func _prune_stale_entries(seen_ids: Dictionary) -> void:
	if _entries.size() == seen_ids.size():
		return
	_stale_buf.clear()
	for id_val in _entries:
		if not seen_ids.has(id_val):
			_stale_buf.append(id_val)
	for id_val in _stale_buf:
		_entries.erase(id_val)
		_hud_states_buf.erase(id_val)


func is_fouled(id: int) -> bool:
	if not _entries.has(id):
		return false
	return float(_entries[id].get("foul_timer", 0.0)) > 0.0


func is_tackle_shrunk(id: int) -> bool:
	if not _entries.has(id):
		return false
	return bool(_entries[id].get("tackle_shrunk", false))


func get_effective_steal_radius(id: int, base_radius: float) -> float:
	if is_fouled(id):
		return 0.0
	if is_tackle_shrunk(id):
		return minf(base_radius, GameRulesScript.ANTI_BUS_TACKLE_SHRINK_RADIUS)
	return base_radius


func get_player_hud_state(id: int) -> Dictionary:
	if not _entries.has(id):
		return _make_hud_state(GameRulesScript.AntiBusStatus.NONE, GameRulesScript.anti_bus_mode, 0.0, 0.0, 0, false)
	var e: Dictionary = _entries[id]
	return _make_hud_state(
		int(e.get("status", GameRulesScript.AntiBusStatus.NONE)),
		int(e.get("mode", GameRulesScript.anti_bus_mode)),
		float(e.get("progress", 0.0)),
		float(e.get("remaining", 0.0)),
		int(e.get("defenders", 0)),
		bool(e.get("tackle_shrunk", false))
	)
