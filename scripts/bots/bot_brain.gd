extends Node

const GR = preload("res://autoload/game_rules.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const BotFreezeBrainScript = preload("res://scripts/bots/bot_freeze_brain.gd")
const FreezeSoloControllerScript = preload("res://scripts/world/freeze_solo_controller.gd")

## Градации сложности ботов:
## 0 - Легкий (Новичок): скорость 16 м/с (~58 км/ч), прямолинейный, медленнее реагирует.
## 1 - Средний (Опытный): скорость 24 м/с (~86 км/ч), ускорение 42 м/с²,
##     играбельный и сбалансированный, держит строй, забивает голы залётом в кольцо.
## 2 - Профи (Ас): скорость 32 м/с (~115 км/ч — физический максимум человека в горизонтальном полете),
##     ускорение 65 м/с², реакция 60мс, опережение перехвата, тактические шлюзы.
##     Жёстко ограничен потолком 33 м/с (не может обгонять физику игрока).
const DIFF: Array = GR.BOT_DIFF

enum Role { CHASER, ATTACKER, DEFENDER }

static var _role_cache: Dictionary = {}
static var _role_time: Dictionary = {}
static var _active_bots: Array = []
static var asks: Dictionary = {}
static var _team_intercept_cd: Dictionary = {}   # "blue"/"orange" -> float (Time.get_ticks_msec()/1000)
const INTERCEPT_CD_SEC: float = GR.BOT_INTERCEPT_CD_SEC
const PERSONAL_SPACE: float = GR.BOT_PERSONAL_SPACE
const PRESS_MAX_BOTS: int = GR.BOT_PRESS_MAX_BOTS

static func register_ask(p_pid: int, p_team: String) -> void:
	asks[p_pid] = {"team": p_team, "until": Time.get_ticks_msec() + 4000}

var proxy = null
var team: String = "blue"
var pid: int = 0
var spawn_idx: int = 0
var diff: int = 1
var cfg: Dictionary = {}:
	set(value):
		cfg = value
		_cache_cfg()
var _cfg_think: float = 0.12
var _cfg_speed: float = 24.0
var _cfg_accel: float = 42.0
var _cfg_noise: float = 0.05
var _cfg_lead: float = 0.0
var _cfg_ray: float = 7.0
var _cfg_door_sense: int = 0
var _cfg_adapt: int = 0
var _cfg_panic_time: float = 7.0
var _move_tick: int = 0
var _move_dt_acc: float = 0.0
var _pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _desired := Vector3.ZERO
var _avoid := Vector3.ZERO
var _noise := Vector3.ZERO
var _think_t: float = 0.0
var _ref_t: float = 0.0
var _stuck_t: float = 0.0
var _mult: float = 1.0
var _hold: bool = false
var _dive: bool = false
var _hooked: bool = false
var _style: int = 0
var _pass_cd: float = 0.0
var _ask_t: float = 2.0
var _feint_t: float = 0.0
var _feint_vec := Vector3.ZERO
var _wave_t: float = 0.0
var _slot_offset: Vector3 = Vector3.ZERO   # уникальное смещение вокруг носителя
var _is_attacker_pressing: bool = false    # этот бот сейчас давит на игрока
var _weave: bool = false
var _duel_dead_t: float = 0.0
var _duel_hit_cd: float = 0.0
var _duel_steer_dir := Vector3.ZERO
var _duel_err_t: float = 0.0
var _duel_err_vec := Vector3.ZERO
var _duel_detour_dir := Vector3.ZERO
var _duel_detour_t: float = 0.0
var _duel_resting: bool = false
var _ball = null
var _human = null
var _nm: Node = null
var _ts: Node = null
var _rng := RandomNumberGenerator.new()
var _ray_query: PhysicsRayQueryParameters3D = null
var _shape_query: PhysicsShapeQueryParameters3D = null
var _col_exclude: Array[RID] = []

# Кэш дверей и шлюзов карты для навигации
var _doors_cache: Array[Node] = []
var _airlock_doors: Array[Node] = []
var _door_check_t: float = 0.0
var _passing_role_door: Node = null
var _last_logged_role: int = -1
var _anti_bus_foul_avoid_t: float = 0.0
var _freeze_brain: RefCounted = null
var _freeze_mgr: Node = null
var _freeze_hit_cd: float = 0.0
var _freeze_since_dmg: float = 0.0

## Динамические границы текущей арены (без искусственных невидимых стен!)
func _get_bmin() -> Vector3:
	var am: Vector3 = CustomMapIOScript.active_arena_min
	if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN:
		return Vector3(am.x + 1.2, maxf(0.30, am.y + 0.5), am.z + 1.2)
	return Vector3(am.x + 1.2, 0.30, am.z + 0.4)

func _get_bmax() -> Vector3:
	var am: Vector3 = CustomMapIOScript.active_arena_max
	if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN:
		var max_y: float = (am.y - 1.2) if am.y < 10000.0 else maxf(50.0, CustomMapIOScript.active_bounds_pos.y + CustomMapIOScript.active_bounds_size.y * 0.5)
		return Vector3(am.x - 1.2, maxf(max_y, 2.0), am.z - 1.2)
	return Vector3(am.x - 1.2, minf(am.y - 1.2, 50.0), am.z - 0.4)

func _has_duel_zone() -> bool:
	if _ts != null:
		if _ts.has_method("is_any_duel_zone_active"):
			return bool(_ts.is_any_duel_zone_active())
		if bool(_ts.get("duel_zone_active")) or bool(_ts.get("duel_wall_zone_active")):
			return true
	return CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN and CustomMapIOScript.active_bounds_duel_mode == CustomMapIOScript.DUEL_ZONE_MODE_WALL and CustomMapIOScript.active_bounds_enabled

func _get_duel_zone_margin() -> float:
	if _ts != null and bool(_ts.get("duel_zone_active")):
		return minf(2.5, maxf(0.5, float(_ts.duel_zone_radius) * 0.25))
	var sz: Vector3 = CustomMapIOScript.active_bounds_size
	var min_half: float = minf(sz.x, minf(sz.y, sz.z)) * 0.5
	return clampf(min_half * 0.15, 1.0, 3.0)

func _is_in_duel_safe_zone(pos: Vector3, margin: float = 0.0) -> bool:
	if _ts != null and _ts.has_method("is_point_in_duel_safe_zone"):
		if _ts.has_method("is_any_duel_zone_active") and bool(_ts.is_any_duel_zone_active()):
			return bool(_ts.is_point_in_duel_safe_zone(pos, margin))
	if _ts != null and bool(_ts.get("duel_zone_active")):
		return pos.distance_to(_ts.duel_zone_center) <= maxf(0.0, float(_ts.duel_zone_radius) - margin)
	if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN and CustomMapIOScript.active_bounds_duel_mode == CustomMapIOScript.DUEL_ZONE_MODE_WALL and CustomMapIOScript.active_bounds_enabled:
		return CustomMapIOScript.is_point_inside_bounds(pos, margin)
	return true

func _get_duel_zone_center() -> Vector3:
	if _ts != null and _ts.has_method("get_duel_safe_zone_center"):
		if _ts.has_method("is_any_duel_zone_active") and bool(_ts.is_any_duel_zone_active()):
			return _ts.get_duel_safe_zone_center()
	if _ts != null and bool(_ts.get("duel_zone_active")):
		return _ts.duel_zone_center
	if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN and CustomMapIOScript.active_bounds_enabled:
		return CustomMapIOScript.active_bounds_pos
	return (_get_bmin() + _get_bmax()) * 0.5

func _get_duel_zone_outside_depth(pos: Vector3) -> float:
	if _ts != null and _ts.has_method("get_duel_zone_outside_depth"):
		if _ts.has_method("is_any_duel_zone_active") and bool(_ts.is_any_duel_zone_active()):
			return float(_ts.get_duel_zone_outside_depth(pos))
	if _ts != null and bool(_ts.get("duel_zone_active")):
		return maxf(0.0, pos.distance_to(_ts.duel_zone_center) - float(_ts.duel_zone_radius))
	if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN and CustomMapIOScript.active_bounds_duel_mode == CustomMapIOScript.DUEL_ZONE_MODE_WALL and CustomMapIOScript.active_bounds_enabled:
		return CustomMapIOScript.get_point_outside_bounds_depth(pos)
	return 0.0

func _clamp_target_to_duel_zone(pos: Vector3, margin: float = 0.0) -> Vector3:
	if _ts != null and _ts.has_method("clamp_point_in_duel_safe_zone"):
		if _ts.has_method("is_any_duel_zone_active") and bool(_ts.is_any_duel_zone_active()):
			return _ts.clamp_point_in_duel_safe_zone(pos, margin)
	if _ts != null and bool(_ts.get("duel_zone_active")):
		var safe_r: float = maxf(0.5, float(_ts.duel_zone_radius) - margin)
		var off: Vector3 = pos - _ts.duel_zone_center
		if off.length() > safe_r:
			return _ts.duel_zone_center + off.normalized() * safe_r
		return pos
	if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN and CustomMapIOScript.active_bounds_duel_mode == CustomMapIOScript.DUEL_ZONE_MODE_WALL and CustomMapIOScript.active_bounds_enabled:
		return CustomMapIOScript.clamp_point_inside_bounds(pos, margin)
	return pos

func _cache_cfg() -> void:
	_cfg_think = float(cfg.get("think", 0.12))
	_cfg_speed = float(cfg.get("speed", 24.0))
	_cfg_accel = float(cfg.get("accel", 42.0))
	_cfg_noise = float(cfg.get("noise", 0.05))
	_cfg_lead = float(cfg.get("lead", 0.0))
	_cfg_ray = float(cfg.get("ray", 7.0))
	_cfg_door_sense = int(cfg.get("door_sense", 0))
	_cfg_adapt = int(cfg.get("adapt", 0))
	_cfg_panic_time = float(cfg.get("panic_time", 7.0))

func setup(p, difficulty: int, idx: int) -> void:
	proxy = p
	diff = clampi(difficulty, 0, 2)
	cfg = DIFF[diff]
	spawn_idx = idx
	team = str(p.team)
	pid = int(p.peer_id)
	_style = (pid + idx) % 3
	# Уникальная позиция на орбите носителя: угол по индексу, высота чередуется
	var slot_angle: float = (float(idx) / 5.0) * TAU
	var slot_dist: float  = 6.0 + float(idx % 3) * 2.5
	var slot_y: float     = 1.5 + float(idx % 2) * 3.0
	_slot_offset = Vector3(sin(slot_angle) * slot_dist, slot_y, cos(slot_angle) * slot_dist)

func _ready() -> void:
	add_to_group("fpv_bots")
	if not _active_bots.has(self):
		_active_bots.append(self)
	_ray_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
	_ensure_shape_query()
	_rng.randomize()
	_cache_cfg()
	_think_t = _rng.randf() * _cfg_think
	_door_check_t = 3.5 + float(spawn_idx % 4) * 0.4
	_pos = proxy.global_position
	_nm = get_node_or_null("/root/NetworkManager")
	_ts = get_node_or_null("/root/TeamScoreManager")
	if _nm and _nm.has_signal("spawn_players_requested"):
		_nm.spawn_players_requested.connect(_on_spawn_all)
	_refresh_doors_cache()
	_log_match(0, "bot_ready", {"peer_id": pid, "team": team, "diff": diff})

func _exit_tree() -> void:
	_active_bots.erase(self)
	_log_match(1, "bot_removed", {"peer_id": pid, "team": team})

func _log_match(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"MATCH", lvl, evt, data)

func _on_spawn_all(_a: Dictionary) -> void:
	_respawn()

func _find_refs() -> void:
	var r := get_tree().root
	_ball = r.find_child("FootballBall", true, false)
	_human = r.find_child("PlayerDrone", true, false)
	if _freeze_mgr == null or not is_instance_valid(_freeze_mgr):
		if _human != null and is_instance_valid(_human) and _human.get("freeze_tag_manager") != null:
			_freeze_mgr = _human.get("freeze_tag_manager")
		if _freeze_mgr == null or not is_instance_valid(_freeze_mgr):
			_freeze_mgr = r.find_child("FreezeTagManager", true, false)
	if _ball != null and not _hooked:
		_hooked = true
		_ball.post_goal_teleport_due.connect(_respawn)
	_refresh_doors_cache()

func set_freeze_manager(mgr: Node) -> void:
	_freeze_mgr = mgr

func on_freeze_state_changed(frozen: bool, frozen_pos: Vector3) -> void:
	_vel = Vector3.ZERO
	_duel_steer_dir = Vector3.ZERO
	if frozen and frozen_pos != Vector3.ZERO:
		_pos = frozen_pos
		if proxy != null and is_instance_valid(proxy):
			proxy.target_pos = frozen_pos
			proxy.target_vel = Vector3.ZERO
			proxy.target_thr = 0.0
			(proxy as Node3D).global_position = frozen_pos

func reset_for_freeze_round() -> void:
	_freeze_hit_cd = 0.0
	_freeze_since_dmg = 0.0
	_duel_steer_dir = Vector3.ZERO
	_duel_detour_t = 0.0
	_respawn()
	if proxy != null and is_instance_valid(proxy) and proxy.has_method("set_frozen_state"):
		proxy.set_frozen_state(false, 0.0, 0.0)

func _refresh_doors_cache() -> void:
	_doors_cache.clear()
	_airlock_doors.clear()
	var tree := get_tree()
	if tree == null:
		return
	for dr in tree.get_nodes_in_group("airlock_doors"):
		if is_instance_valid(dr):
			_doors_cache.append(dr)
			if dr is Node3D and not dr.is_in_group("role_doors") and not dr.is_in_group("oneway_doors"):
				_airlock_doors.append(dr)
	for dr in tree.get_nodes_in_group("signal_gates"):
		if is_instance_valid(dr):
			_doors_cache.append(dr)

func _has_door_nearby(pos: Vector3, radius: float) -> bool:
	var r_sq: float = radius * radius
	for dr in _doors_cache:
		if is_instance_valid(dr) and pos.distance_squared_to(dr.global_position) <= r_sq:
			return true
	return false

func _is_active() -> bool:
	if GR.is_freeze_tag():
		return GR.current_phase == GR.MatchPhase.PLAYING or GR.current_phase == GR.MatchPhase.OVERTIME
	if _ts and _ts.is_clock_paused:
		return false
	if _ball and _ball._goal_seq != 0:
		return false
	if _ball:
		var st: int = int(_ball.current_state)
		if st == 2 or st == 3:
			return false
	var ph: int = GR.current_phase
	if ph != GR.MatchPhase.PLAYING and ph != GR.MatchPhase.OVERTIME:
		return false
	if _human != null and is_instance_valid(_human):
		if bool(_human.get("_post_goal_locked")):
			return false
		var is_net_match: bool = _nm != null and is_instance_valid(_nm) and bool(_nm.get("is_network_active"))
		if not is_net_match and not bool(_human.get("is_armed")):
			return false
	return true

func kill_duel_bot() -> void:
	if proxy == null or not is_instance_valid(proxy) or proxy.is_dead:
		return
	_vel = Vector3.ZERO
	_duel_resting = false
	proxy.die()
	_duel_dead_t = GR.get_duel_respawn_delay()
	_log_match(1, "bot_duel_killed", {"peer_id": pid, "team": team})

func _physics_process(delta: float) -> void:
	if proxy == null or not is_instance_valid(proxy):
		return
	var is_freeze: bool = GR.is_freeze_tag()
	if proxy.is_dead:
		_vel = Vector3.ZERO
		_move_dt_acc = 0.0
		if is_freeze:
			return
		var p_state = proxy.player_state
		if p_state and not p_state.is_dead:
			proxy.reset_drone()
			if proxy.spawn_transform != Transform3D.IDENTITY:
				teleport_to(proxy.spawn_transform.origin)
		elif GR.is_duel() and p_state == null:
			_duel_dead_t -= delta
			if _duel_dead_t <= 0.0:
				proxy.reset_drone()
				var spawn_pos: Vector3 = proxy.spawn_transform.origin if proxy.spawn_transform != Transform3D.IDENTITY else Vector3(0.0, 4.0, 0.0)
				if _has_duel_zone() and not _is_in_duel_safe_zone(spawn_pos, 1.5):
					if _ts != null and bool(_ts.get("duel_zone_active")):
						var zc: Vector3 = _ts.duel_zone_center
						var zr: float = float(_ts.duel_zone_radius)
						if zr > 1.0:
							var ang: float = _rng.randf_range(0.0, TAU)
							var rr: float = _rng.randf_range(0.0, maxf(0.5, (zr - 2.0) * 0.6))
							spawn_pos = Vector3(zc.x + cos(ang) * rr, maxf(zc.y, 3.0), zc.z + sin(ang) * rr)
					else:
						spawn_pos = _clamp_target_to_duel_zone(spawn_pos, 2.0)
						spawn_pos.y = maxf(spawn_pos.y, 2.0)
				teleport_to(spawn_pos)
		return
	_duel_hit_cd = maxf(0.0, _duel_hit_cd - delta)
	_freeze_hit_cd = maxf(0.0, _freeze_hit_cd - delta)
	var is_duel: bool = (not is_freeze) and GR.is_duel()
	if is_inside_tree() and is_duel and _duel_hit_cd <= 0.0 and proxy.health < GR.MAX_HP:
		proxy.health = minf(GR.MAX_HP, proxy.health + GR.BOT_DUEL_HP_REGEN_PER_SEC * delta)
	if is_freeze:
		team = str(proxy.team)
		if _freeze_mgr == null or not is_instance_valid(_freeze_mgr):
			_ref_t -= delta
			if _ref_t <= 0.0:
				_ref_t = 0.25
				_find_refs()
		if _freeze_mgr == null or not is_instance_valid(_freeze_mgr):
			_vel = Vector3.ZERO
			_move_dt_acc = 0.0
			return
		if bool(proxy.get("is_frozen")) or _freeze_mgr.get_player_status(pid) == 1:
			_vel = Vector3.ZERO
			_move_dt_acc = 0.0
			proxy.target_vel = Vector3.ZERO
			proxy.target_thr = 0.0
			return
		var f_phase: int = int(_freeze_mgr.get("phase"))
		if f_phase != 2 or (_freeze_mgr.is_hunter(pid) and _freeze_mgr.is_hunter_locked()) or (_freeze_mgr.is_runner(pid) and _freeze_mgr.is_runner_locked()):
			_vel = Vector3.ZERO
			_move_dt_acc = 0.0
			proxy.target_vel = Vector3.ZERO
			proxy.target_thr = 0.0
			return
		_freeze_since_dmg += delta
		if _freeze_hit_cd <= 0.0 and _freeze_since_dmg > GR.FREEZE_HP_REGEN_DELAY_SEC and proxy.health < GR.MAX_HP:
			proxy.health = minf(GR.MAX_HP, proxy.health + GR.FREEZE_HP_REGEN_RATE * delta)
	if is_duel:
		team = str(proxy.team)
	if (not is_freeze) and ((not is_duel and (_ball == null or not is_instance_valid(_ball))) or (is_duel and (_human == null or not is_instance_valid(_human)))):
		_move_dt_acc = 0.0
		_ref_t -= delta
		if _ref_t <= 0.0:
			_ref_t = 0.4
			_find_refs()
		return
	if not _is_active():
		_vel = Vector3.ZERO
		_move_dt_acc = 0.0
		return

	_think_t -= delta
	_pass_cd = maxf(0.0, _pass_cd - delta)
	_ask_t -= delta
	_feint_t = maxf(0.0, _feint_t - delta)
	_anti_bus_foul_avoid_t = maxf(0.0, _anti_bus_foul_avoid_t - delta)
	_wave_t += delta

	_door_check_t -= delta
	if _door_check_t <= 0.0:
		_door_check_t = 4.0
		_refresh_doors_cache()

	if _think_t <= 0.0:
		if is_freeze:
			var freeze_think_dt: float = 0.10 if diff == 0 else (0.075 if diff == 1 else 0.05)
			_think_t = freeze_think_dt * _rng.randf_range(0.90, 1.10)
			if _freeze_brain == null:
				_freeze_brain = BotFreezeBrainScript.new()
			_freeze_brain.think(self, _freeze_mgr)
		elif is_duel:
			_think_t = _cfg_think * _rng.randf_range(0.85, 1.15)
			_think_duel()
		else:
			_think_t = _cfg_think * _rng.randf_range(0.85, 1.15)
			_think()

	var to_t: Vector3 = _desired - _pos
	var dist: float = to_t.length()
	var dir := Vector3.ZERO
	if dist > 0.05:
		dir = to_t / dist
	dir = dir + _avoid + _noise
	if _feint_t > 0.0:
		dir += _feint_vec
	if _weave:
		dir += Vector3(sin(_wave_t * 2.4) * 0.6, cos(_wave_t * 1.7) * 0.4, 0.0)
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
	if is_duel or is_freeze:
		# Плавный инерционный поворот курса (без резких 180-градусных рывков, но с нормальным облётом стен)
		if _duel_steer_dir.length_squared() < 0.01:
			_duel_steer_dir = dir
		var turn_rate: float = 7.0 if diff >= 2 else (5.8 if diff == 1 else 4.6)
		_duel_steer_dir = _duel_steer_dir.lerp(dir, clampf(turn_rate * delta, 0.0, 1.0)).normalized()
		dir = _duel_steer_dir

	var k: float = 1.0
	if _hold:
		k = clampf(dist / 3.0, 0.0, 1.0)
	var base_spd: float = _cfg_speed
	var base_accel: float = _cfg_accel
	if is_duel or is_freeze:
		if diff >= 2:
			base_spd = minf(base_spd, GR.BOT_DUEL_PRO_MAX_SPEED)
			base_accel = minf(base_accel, GR.BOT_DUEL_PRO_MAX_ACCEL)
		if is_duel and proxy != null and str(proxy.team) == "orange":
			var cur_slowdown_pct: float = 0.0
			if _ts != null and is_instance_valid(_ts):
				if "duel_slowdown_pct" in _ts:
					cur_slowdown_pct = float(_ts.duel_slowdown_pct)
				elif "duel_fatigue_extra_pct" in _ts:
					cur_slowdown_pct = float(_ts.duel_fatigue_extra_pct)
			if cur_slowdown_pct > 0.0001:
				var phys: Dictionary = GR.calculate_duel_slowdown_physics(cur_slowdown_pct)
				base_spd *= float(phys.get("k", 1.0))
				base_accel *= float(phys.get("thrust_mult", 1.0))
		# При резком развороте на высокой скорости ускорение ниже (FPV-инерция)
		if _vel.length() > 14.0 and dir.dot(_vel.normalized()) < 0.4:
			base_accel *= 0.65
	var spd: float = base_spd * _mult * k
	# Строгое ограничение: скорость бота никогда не превышает физический максимум игрока (33.0 м/с)
	spd = minf(spd, GR.BOT_MAX_SPEED_CEILING)
	_vel = _vel.move_toward(dir * spd, base_accel * delta)
	if _vel.length() > GR.BOT_MAX_SPEED_CEILING:
		_vel = _vel.normalized() * GR.BOT_MAX_SPEED_CEILING

	if _vel.length() < GR.BOT_STUCK_SPEED_THRESHOLD and dist > GR.BOT_STUCK_DIST_THRESHOLD and not _hold:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
	if _stuck_t > GR.BOT_STUCK_RECOVERY_SEC:
		_stuck_t = 0.0
		_log_match(2, "bot_stuck_recovery", {"peer_id": pid, "team": team, "pos": _pos})
		_vel = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.3, 0.6), _rng.randf_range(-1.0, 1.0)).normalized() * _cfg_speed * GR.BOT_STUCK_RECOVERY_SPEED_MULT

	# Шахматный делитель 60 Гц на 120 Гц физике (нечётные/чётные боты в противофазе)
	_move_dt_acc += delta
	_move_tick += 1
	if delta >= 0.015 or ((_move_tick + (spawn_idx & 1)) & 1) == 0:
		var move_dt: float = _move_dt_acc
		_move_dt_acc = 0.0
		_move(move_dt)

func _ensure_shape_query() -> void:
	if _shape_query != null:
		return
	_shape_query = PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = GR.DRONE_RADIUS
	_shape_query.shape = sphere
	_shape_query.collision_mask = 1
	_shape_query.collide_with_areas = false
	_shape_query.collide_with_bodies = true

func _move(delta: float) -> void:
	# Если дрон пикирует в створ ворот — стабилизируем траекторию сквозь кольцо
	if _dive and absf(_pos.z) > 46.0:
		_vel.x = move_toward(_vel.x, 0.0, 25.0 * delta)
		_vel.y = move_toward(_vel.y, 0.0, 25.0 * delta)

	var old: Vector3 = _pos
	var rem: Vector3 = _vel * delta
	if rem.length_squared() > 0.000001:
		var world: World3D = proxy.get_world_3d()
		if world != null:
			var space: PhysicsDirectSpaceState3D = world.direct_space_state
			_ensure_shape_query()
			var is_freeze_m: bool = GR.is_freeze_tag()
			var is_duel_m: bool = (not is_freeze_m) and GR.is_duel()
			var duel_hit_applied: bool = false
			var freeze_hit_applied: bool = false
			var exclude_dirty: bool = false
			# Быстрый sphere-sweep (1 вызов на свободном пути, до 2 итераций при скольжении в углах/дверях)
			for _iter in range(2):
				if rem.length_squared() <= 0.000001:
					break
				_shape_query.transform = Transform3D(Basis.IDENTITY, _pos)
				_shape_query.motion = rem
				var cast_res: PackedFloat32Array = space.cast_motion(_shape_query)
				if cast_res.size() < 2 or cast_res[0] >= 1.0:
					_pos += rem
					rem = Vector3.ZERO
					break
				var safe_t: float = cast_res[0]
				var unsafe_t: float = cast_res[1]
				var hit_pos: Vector3 = _pos + rem * unsafe_t
				_pos += rem * safe_t
				_shape_query.transform = Transform3D(Basis.IDENTITY, hit_pos)
				_shape_query.motion = Vector3.ZERO
				var rest: Dictionary = space.get_rest_info(_shape_query)
				if rest.is_empty():
					break
				var col_id: int = int(rest.get("collider_id", 0))
				var col_obj: Object = instance_from_id(col_id) if col_id != 0 else null
				var pass_through: bool = false
				if col_obj is Node:
					var cn: Node = col_obj as Node
					if cn.is_in_group("role_doors") and cn.has_method("can_bot_pass") and cn.can_bot_pass(team):
						pass_through = true
						_passing_role_door = cn
					elif cn.is_in_group("oneway_doors") and cn is Node3D and (cn as Node3D).to_local(_pos).z >= 0.0:
						pass_through = true
				if pass_through:
					var rid_val = rest.get("rid")
					if rid_val is RID:
						_col_exclude.append(rid_val)
						_shape_query.exclude = _col_exclude
						exclude_dirty = true
					rem *= (1.0 - safe_t)
					continue
				var n: Vector3 = rest.get("normal", Vector3.ZERO)
				if n.length_squared() < 0.0001:
					break
				n = n.normalized()
				if safe_t <= 0.0001:
					_pos += n * 0.015
				if is_freeze_m:
					var impact_speed_f: float = maxf(0.0, -_vel.dot(n))
					_vel = _vel.slide(n) * (0.75 if impact_speed_f > 8.0 else 0.94)
					var dmg_f: float = GR.calculate_impact_damage(impact_speed_f)
					if not freeze_hit_applied and dmg_f > 0.0 and _freeze_hit_cd <= 0.0:
						freeze_hit_applied = true
						_freeze_hit_cd = GR.BOT_DUEL_HIT_COOLDOWN_SEC
						_freeze_since_dmg = 0.0
						proxy.health = maxf(0.0, proxy.health - dmg_f)
						if proxy.health <= 0.0:
							_vel = Vector3.ZERO
							proxy.die()
							if _freeze_mgr != null and is_instance_valid(_freeze_mgr) and _freeze_mgr.has_method("mark_player_dead"):
								_freeze_mgr.mark_player_dead(pid)
							if exclude_dirty:
								_col_exclude.clear()
								_shape_query.exclude = _col_exclude
							return
				elif is_duel_m:
					var impact_speed: float = maxf(0.0, -_vel.dot(n))
					_vel = _vel.slide(n) * (0.75 if impact_speed > 8.0 else 0.94)
					if not duel_hit_applied and impact_speed > GR.BOT_DUEL_HIT_SPEED_THRESHOLD and _duel_hit_cd <= 0.0:
						duel_hit_applied = true
						_duel_hit_cd = GR.BOT_DUEL_HIT_COOLDOWN_SEC
						proxy.health -= (impact_speed - GR.BOT_DUEL_HIT_DAMAGE_BASE_SPEED) * GR.BOT_DUEL_HIT_DAMAGE_MULT
						if proxy.health <= 0.0:
							_vel = Vector3.ZERO
							proxy.die()
							_duel_dead_t = GR.get_duel_respawn_delay()
							if str(proxy.team) == "orange" and _ts != null and _ts.has_method("handle_duel_offline_runner_died"):
								_ts.handle_duel_offline_runner_died()
							if exclude_dirty:
								_col_exclude.clear()
								_shape_query.exclude = _col_exclude
							return
				else:
					_vel = _vel.slide(n)
				rem = (rem * (1.0 - safe_t)).slide(n)
			if exclude_dirty:
				_col_exclude.clear()
				_shape_query.exclude = _col_exclude
		else:
			_pos += rem

	_pos = _clamp_pos(_pos, old)
	if _passing_role_door != null:
		if not is_instance_valid(_passing_role_door):
			_passing_role_door = null
		elif (_passing_role_door is Node3D) and _pos.distance_to((_passing_role_door as Node3D).global_position) > 1.8:
			if _passing_role_door.has_method("trigger_bot_pass"):
				_passing_role_door.trigger_bot_pass()
			_passing_role_door = null
	for dr in _airlock_doors:
		if not is_instance_valid(dr):
			continue
		if _pos.distance_squared_to((dr as Node3D).global_position) < 4.0:
			if dr.get("_state") != null and int(dr.get("_state")) == 0 and dr.has_method("_start_arming"):
				dr._start_arming()
				break
	proxy.target_pos = _pos
	proxy.target_vel = _vel
	proxy.target_thr = clampf(_vel.length() / maxf(_cfg_speed, 1.0), 0.0, 1.0)
	if _vel.length() > 1.0:
		var f: Vector3 = _vel.normalized()
		if absf(f.dot(Vector3.UP)) < 0.98:
			proxy.target_rot = Basis.looking_at(f, Vector3.UP).get_rotation_quaternion()
	var loc_dir = proxy.global_transform.basis.inverse() * _vel.normalized() if _vel.length_squared() > 0.1 else Vector3.ZERO
	proxy.current_sticks = Vector4(
		proxy.target_thr * 2.0 - 1.0,
		clampf(_noise.x * 0.5, -1.0, 1.0),
		clampf(-loc_dir.z, -1.0, 1.0),
		clampf(loc_dir.x, -1.0, 1.0)
	)

func _clamp_pos(p: Vector3, old: Vector3) -> Vector3:
	var bmin: Vector3 = _get_bmin()
	var bmax: Vector3 = _get_bmax()
	if GR.is_freeze_tag():
		if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN:
			p.y = maxf(p.y, 0.30)
			if CustomMapIOScript.active_bounds_enabled:
				p = CustomMapIOScript.clamp_point_inside_bounds(p, 0.8)
				p.y = maxf(p.y, 0.30)
			return p
		return p.clamp(bmin, bmax)
	if GR.is_duel():
		if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN:
			p.y = maxf(p.y, 0.30)
			if CustomMapIOScript.active_bounds_enabled:
				var guard_min: Vector3 = bmin - Vector3(60.0, 0.0, 60.0)
				var guard_max: Vector3 = bmax + Vector3(60.0, 60.0, 60.0)
				guard_min.y = maxf(guard_min.y, 0.30)
				return p.clamp(guard_min, guard_max)
			return p
		return p.clamp(bmin, bmax)
	if CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN:
		p.y = maxf(p.y, 0.30)
		if CustomMapIOScript.active_bounds_enabled and not _dive:
			p = CustomMapIOScript.clamp_point_inside_bounds(p, 0.8)
			p.y = maxf(p.y, 0.30)
		return p
	var gate_z: float = maxf(absf(bmin.z), absf(bmax.z)) - 0.4
	if absf(p.z) > gate_z:
		var inside: bool = absf(p.x) <= 1.40 and absf(p.y - GR.RING_CENTER_Y) <= 1.40
		if not inside and absf(old.z) <= gate_z:
			p.z = signf(p.z) * gate_z
			return p.clamp(bmin, bmax)
		p.x = clampf(p.x, -1.40, 1.40)
		p.y = clampf(p.y, GR.RING_CENTER_Y - 1.40, GR.RING_CENTER_Y + 1.40)
		p.z = clampf(p.z, -gate_z - 3.5, gate_z + 3.5)
		return p
	return p.clamp(bmin, bmax)

func _think_duel() -> void:
	if _human == null or not is_instance_valid(_human):
		return
	team = str(proxy.team)
	_hold = false
	_weave = false
	_mult = 1.0
	_avoid = Vector3.ZERO
	var n: float = _cfg_noise * 0.5
	_noise = Vector3(_rng.randf_range(-n, n), _rng.randf_range(-n * 0.4, n * 0.4), _rng.randf_range(-n, n))

	var bmin: Vector3 = _get_bmin()
	var bmax: Vector3 = _get_bmax()
	var has_zone: bool = _has_duel_zone()
	var zone_center: Vector3 = _get_duel_zone_center()
	var zone_margin: float = _get_duel_zone_margin()

	if bool(_human.get("is_dead")):
		_duel_resting = false
		_desired = Vector3(zone_center.x, clampf(zone_center.y, bmin.y + 1.5, maxf(bmin.y + 2.0, minf(bmax.y - 1.5, maxf(zone_center.y + 6.0, 12.0)))), zone_center.z)
		_hold = true
		if has_zone:
			_desired = _clamp_target_to_duel_zone(_desired, zone_margin)
		_desired = _desired.clamp(bmin, bmax)
		_desired.y = maxf(_desired.y, 2.0)
		return

	var hpos: Vector3 = _human.global_position
	var hvel: Vector3 = _vel_of(_human)

	if team == "blue":
		_duel_resting = false
		# Догоняющий бот летит в сторону игрока (с упреждением на высокой сложности)
		_desired = hpos + hvel * _cfg_lead
		if has_zone:
			var h_out: float = _get_duel_zone_outside_depth(hpos)
			if h_out <= 0.0:
				_desired = _clamp_target_to_duel_zone(_desired, 0.8)
			elif h_out > 25.0:
				_desired = _clamp_target_to_duel_zone(hpos, zone_margin)
	else:
		var hunter_dist: float = _pos.distance_to(hpos)
		var strictly_inside: bool = (not has_zone) or _is_in_duel_safe_zone(_pos, 0.25)
		var in_safe_zone: bool = (not has_zone) or _is_in_duel_safe_zone(_pos, zone_margin)
		var hunter_closing: float = hvel.dot((_pos - hpos) / hunter_dist) if hunter_dist > 0.1 else 0.0
		var cur_fatigue_pct: float = float(_ts.duel_slowdown_pct) if (_ts != null and "duel_slowdown_pct" in _ts) else 0.0
		var max_fatigue_pct: float = float(_ts.get_active_duel_slowdown_max_pct()) if (_ts != null and _ts.has_method("get_active_duel_slowdown_max_pct")) else 0.0
		var tag_cd: float = float(_ts.duel_tag_cooldown) if (_ts != null and "duel_tag_cooldown" in _ts) else 0.0

		if _duel_resting:
			if max_fatigue_pct <= 0.0 or not strictly_inside or not in_safe_zone or cur_fatigue_pct <= 2.0 or hunter_dist < 16.0 or (hunter_dist < 22.0 and hunter_closing > 14.0):
				_duel_resting = false
		elif max_fatigue_pct > 0.0 and tag_cd <= 0.0 and strictly_inside and in_safe_zone and cur_fatigue_pct >= minf(20.0, max_fatigue_pct * 0.5) and hunter_dist >= 24.0 and hunter_closing < 18.0:
			_duel_resting = true

		if _duel_resting:
			_desired = _pos
			_hold = true
			_weave = false
			_noise = Vector3.ZERO
			return

		# Убегающий бот отлетает от игрока, не выходя за границы карты и безопасной зоны
		var away: Vector3 = _pos - hpos
		if away.length_squared() < 0.04:
			away = Vector3(_rng.randf_range(-1.0, 1.0), 0.1, _rng.randf_range(-1.0, 1.0))
		away = away.normalized()

		if has_zone and not in_safe_zone:
			var inside_pt: Vector3 = _clamp_target_to_duel_zone(_pos, zone_margin)
			var base_back: Vector3 = inside_pt.lerp(zone_center, 0.35)
			var to_center: Vector3 = zone_center - _pos
			var dir_c: Vector3 = to_center.normalized() if to_center.length_squared() > 0.01 else Vector3.FORWARD
			var side: Vector3 = dir_c.cross(Vector3.UP)
			if side.length_squared() > 0.01:
				side = side.normalized()
				if side.dot(away) < 0.0:
					side = -side
			_desired = _clamp_target_to_duel_zone(base_back + side * 4.0, zone_margin)
			_desired.y = maxf(_desired.y, maxf(bmin.y + 1.2, 1.5))
		else:
			_desired = _pos + away * 14.0
			var min_y_fly: float = maxf(bmin.y + 1.5, 2.0)
			var max_y_fly: float = maxf(min_y_fly + 1.0, minf(bmax.y - 1.5, maxf(zone_center.y + 12.0, 18.0)))
			_desired.y = clampf(_desired.y, min_y_fly, max_y_fly)
			if has_zone:
				_desired = _clamp_target_to_duel_zone(_desired, zone_margin)
				if _desired.distance_to(_pos) < 3.5:
					var rad_v: Vector3 = _pos - zone_center
					var tan_dir: Vector3 = rad_v.cross(Vector3.UP)
					if tan_dir.length_squared() < 0.01:
						tan_dir = rad_v.cross(Vector3.RIGHT)
					if tan_dir.length_squared() > 0.01:
						tan_dir = tan_dir.normalized()
						if tan_dir.dot(away) < 0.0:
							tan_dir = -tan_dir
						_desired = _clamp_target_to_duel_zone(_pos + tan_dir * 10.0 + (zone_center - _pos).normalized() * 3.0, zone_margin)
			_weave = (diff >= 1)

	if CustomMapIOScript.active_world_mode != CustomMapIOScript.WORLD_MODE_OPEN or team == "orange" or not has_zone:
		_desired = _desired.clamp(bmin, bmax)
	else:
		_desired.y = maxf(_desired.y, 1.0)

	# Если убегаем и по пути есть открытая ролевая дверь нашей роли — пролетаем через неё, чтобы отрезать погоню
	var to_d_pre: Vector3 = _desired - _pos
	if team == "orange" and to_d_pre.length_squared() > 0.25 and not _doors_cache.is_empty():
		var want_dir: Vector3 = to_d_pre.normalized()
		var best_door_dist: float = 12.0
		var best_door_pos: Vector3 = Vector3.ZERO
		var found_role_door: bool = false
		for dr in _doors_cache:
			if not is_instance_valid(dr) or not dr.is_in_group("role_doors"):
				continue
			if dr.has_method("can_bot_pass") and dr.can_bot_pass(team) and dr is Node3D:
				var dpos: Vector3 = (dr as Node3D).global_position
				if has_zone and not _is_in_duel_safe_zone(dpos, 0.5):
					continue
				var dd_vec: Vector3 = dpos - _pos
				var dlen: float = dd_vec.length()
				if dlen > 0.5 and dlen < best_door_dist and (dd_vec / dlen).dot(want_dir) > 0.25:
					best_door_dist = dlen
					best_door_pos = dpos
					found_role_door = true
		if found_role_door:
			_desired = best_door_pos.clamp(bmin, bmax)

	# Оценка всех дверей (шлюзы, сигнальные, паттерновые, односторонние, ролевые) + умный 3D-обход препятствий
	var to_d: Vector3 = _desired - _pos
	if to_d.length_squared() > 0.25:
		var goal_dir: Vector3 = to_d.normalized()
		_avoid += _eval_doors(goal_dir)
		if _duel_detour_t > 0.0:
			_duel_detour_t = maxf(0.0, _duel_detour_t - _cfg_think)
		if proxy.get_world_3d():
			if _ray_query == null:
				_ray_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
			var ray_len: float = _cfg_ray * 1.25
			_ray_query.from = _pos
			_ray_query.to = _pos + goal_dir * ray_len
			var hit: Dictionary = proxy.get_world_3d().direct_space_state.intersect_ray(_ray_query)
			if not hit.is_empty():
				if _duel_detour_t <= 0.0 or _duel_detour_dir.length_squared() < 0.01:
					_duel_detour_dir = _find_duel_clear_dir(goal_dir, _desired.y < _pos.y - 1.5)
					_duel_detour_t = 0.45
				# Заменяем прямую цель на точку обхода, чтобы бот не упирался в перекрытие/стену
				_desired = _pos + _duel_detour_dir * 10.0
				if has_zone and team == "orange":
					_desired = _clamp_target_to_duel_zone(_desired, zone_margin)
				if CustomMapIOScript.active_world_mode != CustomMapIOScript.WORLD_MODE_OPEN or team == "orange" or not has_zone:
					_desired = _desired.clamp(bmin, bmax)
				else:
					_desired.y = maxf(_desired.y, 1.0)
				var nrm: Vector3 = hit["normal"]
				var hit_dist: float = _pos.distance_to(hit["position"])
				if hit_dist < 3.5:
					_avoid += nrm * 0.7
			else:
				_duel_detour_t = 0.0

func _find_duel_clear_dir(goal_dir: Vector3, want_down: bool) -> Vector3:
	var space: PhysicsDirectSpaceState3D = proxy.get_world_3d().direct_space_state
	var fwd_h := Vector3(goal_dir.x, 0.0, goal_dir.z)
	if fwd_h.length_squared() < 0.04:
		fwd_h = Vector3(_vel.x, 0.0, _vel.z)
	if fwd_h.length_squared() < 0.04:
		fwd_h = Vector3.FORWARD
	fwd_h = fwd_h.normalized()
	var right_h: Vector3 = fwd_h.cross(Vector3.UP).normalized()

	var candidates: Array[Vector3] = [
		(fwd_h + right_h * 0.6).normalized(),
		(fwd_h - right_h * 0.6).normalized(),
		right_h,
		-right_h,
		(fwd_h * 0.7 - Vector3.UP * 0.7).normalized(),
		(fwd_h * 0.7 + Vector3.UP * 0.7).normalized(),
		(right_h * 0.7 - Vector3.UP * 0.6).normalized(),
		(-right_h * 0.7 - Vector3.UP * 0.6).normalized(),
		(right_h * 0.7 + Vector3.UP * 0.6).normalized(),
		(-right_h * 0.7 + Vector3.UP * 0.6).normalized(),
		(-fwd_h * 0.5 + right_h * 0.85).normalized(),
		(-fwd_h * 0.5 - right_h * 0.85).normalized(),
	]

	var has_zone: bool = _has_duel_zone()
	var best_dir: Vector3 = right_h
	var best_score: float = -9999.0
	var scan_len: float = 12.0
	for cand in candidates:
		_ray_query.from = _pos
		_ray_query.to = _pos + cand * scan_len
		var h: Dictionary = space.intersect_ray(_ray_query)
		var free_dist: float = scan_len if h.is_empty() else _pos.distance_to(h["position"])
		var score: float = free_dist + cand.dot(goal_dir) * (5.0 if h.is_empty() else 1.5)
		if want_down and cand.y < -0.15:
			score += 2.5
		if has_zone and not _is_in_duel_safe_zone(_pos + cand * 6.0, 0.5):
			score -= 8.0
		if score > best_score:
			best_score = score
			best_dir = cand
	return best_dir

func _think() -> void:
	var b = _ball
	var bpos: Vector3 = b.global_position
	var st: int = int(b.current_state)
	var carrier = b.carrier if is_instance_valid(b.carrier) else null
	var enemy: String = "orange" if team == "blue" else "blue"
	var sgn: float = 1.0 if team == "blue" else -1.0
	var own_gate: Vector3 = GR.get_goal_reference_transform(team).origin
	var lead_t: float = _cfg_lead * (1.8 if _style == 0 else 1.0)
	_hold = false
	_weave = false
	_mult = 1.0

	var bmin: Vector3 = _get_bmin()
	var bmax: Vector3 = _get_bmax()

	var mine: bool = (st == 1 and carrier != null and carrier == proxy)
	if mine:
		_mult = 1.0 - float(GR.get_mode_cfg(GR.current_mode).get("carrier_slowdown", 0.15))
		_desired = _attack_target(enemy)
		_carry_tactics(enemy)
		if _dive:
			# При прорыве в кольцо разрешаем целевой точке уходить внутрь кармана ворот (Z > gate_z)
			_desired.x = clampf(_desired.x, -1.40, 1.40)
			_desired.y = clampf(_desired.y, GR.RING_CENTER_Y - 1.40, GR.RING_CENTER_Y + 1.40)
			_desired.z = clampf(_desired.z, -53.5, 53.5)
		else:
			_desired = _desired.clamp(bmin, bmax)
	else:
		_dive = false
		var role: int = _get_role()
		if st == 0:
			# Свободный мяч на поле
			var can_i_pick: bool = _ball._can_pickup(proxy) if _ball.has_method("_can_pickup") else true
			if not can_i_pick:
				# Если на кулдауне подбора (например после сброса) — отходим в позицию поддержки
				_desired = _attacker_spot(sgn)
				_hold = true
			elif role == Role.CHASER:
				# Только назначенный Chaser летит подбирать мяч (нет толкучки тимейтов)
				var b_vel: Vector3 = _vel_of(b)
				if bpos.y < 0.8:
					# Мяч на полу — целимся прямо в мяч на минимальной высоте для 100% взятия
					_desired = Vector3(bpos.x, 0.35, bpos.z)
				else:
					_desired = bpos + b_vel * lead_t
			elif role == Role.ATTACKER:
				_desired = _attacker_spot(sgn)
				_hold = true
			else:
				_desired = own_gate.lerp(bpos, 0.3)
				_hold = true
		elif carrier != null and str(b.carrier_team) == team:
			# Союзник несёт мяч — рассредоточиваемся и поддерживаем
			_desired = carrier.global_position + _slot_offset
			_hold = true
			_support(carrier, sgn)
		elif carrier != null:
			# Враг несёт мяч
			var cp: Vector3 = carrier.global_position
			if role == Role.DEFENDER:
				var dist_carrier_gate: float = cp.distance_to(own_gate)
				if dist_carrier_gate < (18.0 if diff >= 1 else 12.0):
					# Опасная зона ворот: защитник перехватывает нападающего
					_desired = cp + _vel_of(carrier) * (0.35 if diff == 2 else 0.15)
					_hold = false
				else:
					_desired = own_gate.lerp(cp, 0.35)
					_hold = true
			elif role == Role.CHASER or (_cfg_adapt >= 2 and _pos.distance_to(cp) < 20.0):
				var pressers: int = 0
				if _cfg_adapt >= 2:
					for nb in _active_bots:
						if is_instance_valid(nb) and nb != self and nb.team == team and nb._is_attacker_pressing:
							pressers += 1
				if _cfg_adapt >= 2 and pressers >= PRESS_MAX_BOTS:
					_is_attacker_pressing = false
					_desired = _attacker_spot(sgn)
					_hold = true
				else:
					_is_attacker_pressing = true
					_desired = cp + _vel_of(carrier) * lead_t
				if _style == 0:
					_mult = 1.05
				elif _style == 2:
					_desired = cp + (own_gate - cp).normalized() * 6.0 + _vel_of(carrier) * lead_t
			else:
				_desired = _attacker_spot(sgn)
				_hold = true
		else:
			_desired = _attacker_spot(sgn)
			_hold = true

		_desired = _clamp_desired_for_anti_bus(_desired, bpos)
		_desired = _desired.clamp(bmin, bmax)

	_noise = Vector3.ZERO
	if not _dive:
		_noise = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _cfg_noise

	_avoid = Vector3.ZERO
	# Личное пространство: отталкивание от ботов-тимейтов (отключается рядом со свободным мячом для подбора)
	var near_free_ball: bool = (st == 0 and _pos.distance_to(bpos) < 4.0)
	if not near_free_ball:
		for n in _active_bots:
			if not is_instance_valid(n) or n == self or n.team != team:
				continue
			var sep: Vector3 = _pos - n._pos
			var sd: float = sep.length()
			if sd > 0.01 and sd < PERSONAL_SPACE:
				_avoid += sep.normalized() * (1.0 - sd / PERSONAL_SPACE) * 1.5

	# Оценка дверей и шлюзов (избегание закрытых, учет опасных шлюзов)
	var d: Vector3 = _desired - _pos
	var dd: Vector3 = d.normalized() if d.length_squared() > 0.0001 else Vector3.ZERO
	_avoid += _eval_doors(dd)

	# Обход физических препятствий лучом (raycast)
	if d.length() > 0.8 and not (_dive and absf(_pos.z) > 46.0):
		var picking_floor_ball: bool = (st == 0 and bpos.y < 1.0 and _pos.distance_to(bpos) < 5.0)
		if not picking_floor_ball:
			if _ray_query == null:
				_ray_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
			_ray_query.from = _pos
			_ray_query.to = _pos + dd * _cfg_ray
			var h: Dictionary = proxy.get_world_3d().direct_space_state.intersect_ray(_ray_query)
			if not h.is_empty():
				var n: Vector3 = h["normal"]
				var sl: Vector3 = dd - n * dd.dot(n)
				if sl.length_squared() < 0.04:
					sl = Vector3.UP
				_avoid += (n * 0.8 + sl.normalized()) * 1.2

## Оценка дверей и шлюзов перед дроном
func _eval_doors(desired_dir: Vector3) -> Vector3:
	var door_avoid := Vector3.ZERO
	var sense: int = _cfg_door_sense
	if _doors_cache.is_empty():
		return door_avoid

	var my_speed: float = maxf(_vel.length(), 4.0)

	for dr in _doors_cache:
		if not is_instance_valid(dr):
			continue
		var dpos: Vector3 = dr.global_position
		var to_door: Vector3 = dpos - _pos
		var dist: float = to_door.length()
		if dist > 14.0 or dist < 0.05:
			continue

		var dir_to_dr: Vector3 = to_door / dist
		var along: float = dir_to_dr.dot(desired_dir)
		if along < 0.2 and dist > 5.0:
			continue

		var dr_state: int = int(dr.get("_state")) if dr.get("_state") != null else 0
		var time_left: float = float(dr.get("_time_left")) if dr.get("_time_left") != null else 0.0

		if dr.is_in_group("role_doors"):
			if dr.has_method("can_bot_pass") and dr.can_bot_pass(team):
				continue
			dr_state = 2
		elif dr.is_in_group("oneway_doors"):
			if dr is Node3D and (dr as Node3D).to_local(_pos).z >= 0.05:
				continue
			dr_state = 2

		# Дверь ЗАКРЫТА (State.CLOSED = 2)
		if dr_state == 2:
			var alert_dist: float = 4.5 if sense == 0 else 10.0
			if dist < alert_dist:
				if sense >= 2 and time_left > 0.0 and time_left < 1.2:
					_mult = 0.4
				else:
					var side: Vector3 = -dir_to_dr.cross(Vector3.UP).normalized()
					if side.dot(_vel) < 0.0:
						side = -side
					var push_str: float = (1.0 - dist / alert_dist) * 2.5
					door_avoid += (side * 1.6 - dir_to_dr * 0.8) * push_str

		# Дверь ЗАКРЫВАЕТСЯ (State.ARMING / COUNTDOWN = 1)
		elif dr_state == 1:
			if sense == 0:
				if (spawn_idx + int(_wave_t)) % 3 == 0:
					door_avoid += Vector3(_rng.randf_range(-1, 1), 0.5, _rng.randf_range(-1, 1)) * 1.5
			elif sense == 1:
				var side: Vector3 = -dir_to_dr.cross(Vector3.UP).normalized()
				if side.dot(_vel) < 0.0:
					side = -side
				door_avoid += (side * 2.0 - dir_to_dr * 1.4) * 2.2
			else:
				var time_to_door: float = dist / my_speed
				if time_to_door + 0.35 < time_left:
					_mult = 1.05
				else:
					_vel *= 0.65
					var side: Vector3 = -dir_to_dr.cross(Vector3.UP).normalized()
					if side.dot(_vel) < 0.0:
						side = -side
					door_avoid += (side * 2.6 - dir_to_dr * 2.2) * 2.5

	return door_avoid

func teleport_to(new_pos: Vector3) -> void:
	_pos = new_pos
	_vel = Vector3.ZERO
	_move_dt_acc = 0.0
	_dive = false
	_hold = false
	_duel_resting = false
	if is_instance_valid(proxy):
		proxy.target_pos = new_pos
		proxy.global_position = new_pos

## Навигация в чужие ворота для взятия ворот (DUNK / пролёт в кольцо)
func _attack_target(enemy: String) -> Vector3:
	var aabb: AABB = GR.goal_pocket_aabb(enemy)
	var pc: Vector3 = aabb.get_center() if aabb.size != Vector3.ZERO else Vector3(0.0, GR.RING_CENTER_Y, 51.2 if enemy == "orange" else -51.2)
	var s: float = signf(pc.z)
	var ring_z: float = s * 50.0
	var dist_z: float = (ring_z - _pos.z) * s
	var lat: float = Vector2(_pos.x - pc.x, _pos.y - GR.RING_CENTER_Y).length()

	# Если дрон ещё на дальнем подлёте (дальше 7.5 м от кольца)
	if dist_z > 7.5:
		_dive = false
		# Точка выравнивания строго по центру перед кольцом на нужной высоте Y=12.5
		return Vector3(pc.x, GR.RING_CENTER_Y, s * 42.0)

	# Дрон приблизился к кольцу (в пределах 7.5 м)
	# Проверяем, выровнен ли дрон по створу кольца (радиус кольца 1.40м)
	if lat < 1.35 and dist_z > -1.5:
		_dive = true
		_mult = 1.05   # Полный газ сквозь кольцо внутрь кармана ворот!
		# Цель — точка глубоко внутри кармана за плоскостью кольца (Z = ±52.0)
		return Vector3(pc.x, GR.RING_CENTER_Y, s * 52.0)
	else:
		_dive = false
		# Если угол захода скошен — выравниваемся прямо перед кольцом
		return Vector3(pc.x, GR.RING_CENTER_Y, s * 45.0)

func _attacker_spot(sgn: float) -> Vector3:
	# Если мяч у нашей команды — нападающий уходит глубоко в зону атаки на фланги
	if _ball and is_instance_valid(_ball.carrier) and str(_ball.carrier_team) == team:
		var flank_x: float = (float(spawn_idx % 2) * 2.0 - 1.0) * (11.0 + float(spawn_idx % 3) * 2.0)
		var attack_z: float = sgn * (26.0 + float(spawn_idx % 3) * 3.0)
		var attack_y: float = 6.5 + float(spawn_idx % 2) * 3.5
		return Vector3(flank_x, attack_y, attack_z)
	var spread_x: float = (float(spawn_idx % 3) - 1.0) * 9.0
	var spot_y: float = 8.0 + float(spawn_idx % 2) * 3.0
	var spot_z: float = sgn * 16.0
	return Vector3(spread_x, spot_y, spot_z)

func _vel_of(n) -> Vector3:
	var v = n.get("velocity")
	if v == null:
		v = n.get("target_vel")
	return v if v is Vector3 else Vector3.ZERO

func _get_role() -> int:
	var now: int = Time.get_ticks_msec()
	if now - int(_role_time.get(team, -9999)) > 500:
		_role_time[team] = now
		_role_cache[team] = _compute_roles()
	var r: int = int((_role_cache.get(team, {}) as Dictionary).get(pid, Role.ATTACKER))
	if r != _last_logged_role:
		_last_logged_role = r
		_log_match(0, "bot_role_changed", {"peer_id": pid, "team": team, "role": r})
	return r

func _compute_roles() -> Dictionary:
	var mates: Array = []
	for n in _active_bots:
		if is_instance_valid(n) and n.team == team:
			mates.append(n)
	var res := {}
	if mates.is_empty():
		return res
	var bpos: Vector3 = _ball.global_position
	mates.sort_custom(func(a, b): return a._pos.distance_squared_to(bpos) < b._pos.distance_squared_to(bpos))
	res[mates[0].pid] = Role.CHASER
	var rest: Array = mates.slice(1)
	var lead: int = _score_lead()
	var ratio: float = 0.4
	if _cfg_adapt >= 1:
		if lead > 0:
			ratio = 0.6
		elif lead < 0:
			ratio = 0.2
	if _cfg_adapt >= 2 and _late():
		if lead > 0:
			ratio = 0.5
		elif lead < 0:
			ratio = 0.0
	var n_def: int = clampi(roundi(float(rest.size()) * ratio), 0, 1)
	var own_gate_pos: Vector3 = GR.get_goal_reference_transform(team).origin
	rest.sort_custom(func(a, b): return a._pos.distance_squared_to(own_gate_pos) < b._pos.distance_squared_to(own_gate_pos))
	for i in range(rest.size()):
		res[rest[i].pid] = Role.DEFENDER if i < n_def else Role.ATTACKER
	return res

func apply_anti_bus_push(impulse: Vector3) -> void:
	_vel = impulse
	_anti_bus_foul_avoid_t = 3.0
	_hold = false

func _has_teammate_in_own_crease(enter_r: float) -> bool:
	var limit_r_sq: float = (enter_r + 0.5) * (enter_r + 0.5)
	var own_pos: Vector3 = GR.get_goal_reference_transform(team).origin
	for nb in _active_bots:
		if not is_instance_valid(nb) or nb == self or nb.team != team:
			continue
		if nb.proxy != null and is_instance_valid(nb.proxy) and bool(nb.proxy.is_dead):
			continue
		if nb._pos.distance_squared_to(own_pos) <= limit_r_sq:
			return true
	if _human != null and is_instance_valid(_human):
		var h_team: String = str(_human.get("current_team"))
		var h_dead: bool = bool(_human.get("is_dead"))
		if h_team == team and not h_dead and _human.global_position.distance_squared_to(own_pos) <= limit_r_sq:
			return true
	return false

func _clamp_desired_for_anti_bus(desired: Vector3, bpos: Vector3) -> Vector3:
	var ab_mode: int = GR.clamp_anti_bus_mode(GR.anti_bus_mode)
	var enter_r: float = GR.get_anti_bus_zone_enter_radius(ab_mode)
	var own_xf: Transform3D = GR.get_goal_reference_transform(team)
	var own_pos: Vector3 = own_xf.origin
	var check_r: float = enter_r + (1.5 if _anti_bus_foul_avoid_t > 0.0 else 0.6)
	if desired.distance_to(own_pos) > check_r:
		return desired

	var need_avoid: bool = (_anti_bus_foul_avoid_t > 0.0)
	if not need_avoid:
		if ab_mode == GR.AntiBusMode.FOUR_SEC_RULE:
			need_avoid = bpos.distance_to(own_pos) >= GR.ANTI_BUS_FOUR_SEC_BALL_PAUSE_DIST
		else:
			need_avoid = _has_teammate_in_own_crease(enter_r)

	if not need_avoid:
		return desired

	var out_fwd: Vector3 = (-own_xf.basis.z).normalized()
	var right_v: Vector3 = own_xf.basis.x.normalized()
	var flank_dir: float = -1.0 if (spawn_idx % 2 == 0) else 1.0
	var out_dist: float = enter_r + (3.0 if ab_mode == GR.AntiBusMode.FOUR_SEC_RULE else 3.5)
	var flank_dist: float = 2.5 if ab_mode == GR.AntiBusMode.FOUR_SEC_RULE else 6.0
	_hold = false
	return own_pos + out_fwd * out_dist + right_v * (flank_dir * flank_dist)

func _score_lead() -> int:
	if _ts == null:
		return 0
	var mine: int = _ts.blue_score if team == "blue" else _ts.orange_score
	var theirs: int = _ts.orange_score if team == "blue" else _ts.blue_score
	return mine - theirs

func _late() -> bool:
	if _ts == null:
		return false
	var ss = get_node_or_null("/root/SettingsService")
	if ss and ss.is_solo_mode and not (_nm and _nm.is_network_active):
		return false
	return _ts.match_duration > 0.0 and _ts.match_time / _ts.match_duration > 0.8

func _spawn_xf() -> Transform3D:
	var res_t: Transform3D = proxy.global_transform
	var gr := get_node_or_null("/root/GameRules")
	var is_freeze_m: bool = gr != null and gr.has_method("is_freeze_tag") and gr.is_freeze_tag()
	var is_duel_m: bool = (not is_freeze_m) and gr != null and gr.has_method("is_duel") and gr.is_duel()
	if is_freeze_m:
		if is_inside_tree() and get_tree():
			var sp_f = get_tree().root.find_child("Spawns", true, false)
			if sp_f:
				var m_f = sp_f.get_node_or_null("%s_%d" % [team, clampi(spawn_idx, 0, 3) + 1])
				if m_f is Node3D:
					res_t = (m_f as Node3D).global_transform
		var fyaw: float = res_t.basis.get_euler().y
		res_t.basis = Basis(Vector3.UP, fyaw)
		var fworld: World3D = proxy.get_world_3d() if (proxy != null and is_instance_valid(proxy) and proxy.is_inside_tree()) else null
		return FreezeSoloControllerScript.resolve_safe_spawn(get_tree() if is_inside_tree() else null, fworld, team, spawn_idx, res_t)
	if is_duel_m and is_inside_tree() and get_tree():
		var duel_grp := "duel_spawn_2" if team == "blue" else "duel_spawn_1"
		var duel_spawns := get_tree().get_nodes_in_group(duel_grp)
		if not duel_spawns.is_empty() and duel_spawns[0] is Node3D:
			res_t = (duel_spawns[0] as Node3D).global_transform
		else:
			var sp0 = get_tree().root.find_child("Spawns", true, false)
			if sp0:
				var m0 = sp0.get_node_or_null("%s_%d" % [team, clampi(spawn_idx, 0, 3) + 1])
				if m0 is Node3D:
					res_t = (m0 as Node3D).global_transform
	else:
		var sp = get_tree().root.find_child("Spawns", true, false)
		if sp:
			var m = sp.get_node_or_null("%s_%d" % [team, clampi(spawn_idx, 0, 3) + 1])
			if m is Node3D:
				res_t = (m as Node3D).global_transform
	var spawn_yaw: float = res_t.basis.get_euler().y
	res_t.basis = Basis(Vector3.UP, spawn_yaw)
	if is_duel_m and _has_duel_zone() and not _is_in_duel_safe_zone(res_t.origin, 1.0):
		var space: PhysicsDirectSpaceState3D = proxy.get_world_3d().direct_space_state if (proxy.is_inside_tree() and proxy.get_world_3d()) else null
		var query := PhysicsShapeQueryParameters3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.28
		query.shape = sphere
		query.collide_with_areas = false
		if _ts != null and bool(_ts.get("duel_zone_active")) and float(_ts.duel_zone_radius) > 1.0:
			var zc: Vector3 = _ts.duel_zone_center
			var zr: float = float(_ts.duel_zone_radius)
			var amin: Vector3 = CustomMapIOScript.active_arena_min + Vector3(1.0, 1.0, 1.0)
			var amax: Vector3 = CustomMapIOScript.active_arena_max - Vector3(1.0, 1.0, 1.0)
			var has_b: bool = (amin.x < amax.x and amin.y < amax.y and amin.z < amax.z)
			var search_r: float = minf(zr * 0.85, maxf(0.5, zr - 0.9))
			for _attempt in range(48):
				var d := Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 1.0), randf_range(-1.0, 1.0))
				d = Vector3.UP if d.length_squared() < 0.001 else d.normalized()
				var cand: Vector3 = zc + d * randf_range(0.0, search_r)
				if has_b:
					cand = cand.clamp(amin, amax)
				if cand.distance_to(zc) > zr - 0.5:
					continue
				if space:
					query.transform = Transform3D(Basis.IDENTITY, cand)
					if not space.intersect_shape(query, 1).is_empty():
						continue
				return Transform3D(res_t.basis, cand)
			var fb: Vector3 = zc
			if has_b:
				fb = fb.clamp(amin, amax)
			return Transform3D(res_t.basis, fb)
		else:
			var h_w: Vector3 = CustomMapIOScript.active_bounds_size * 0.5
			var xf_w: Transform3D = CustomMapIOScript.active_bounds_transform
			var hx_w: float = maxf(0.5, h_w.x - 1.2)
			var hy_w: float = maxf(0.5, h_w.y - 1.2)
			var hz_w: float = maxf(0.5, h_w.z - 1.2)
			for _attempt_w in range(48):
				var cand_w: Vector3 = xf_w * Vector3(randf_range(-hx_w, hx_w), randf_range(-hy_w, hy_w), randf_range(-hz_w, hz_w))
				if cand_w.y < 1.0 or not CustomMapIOScript.is_point_inside_bounds(cand_w, 0.8):
					continue
				if space:
					query.transform = Transform3D(Basis.IDENTITY, cand_w)
					if not space.intersect_shape(query, 1).is_empty():
						continue
				return Transform3D(res_t.basis, cand_w)
			var fb_w: Vector3 = CustomMapIOScript.clamp_point_inside_bounds(_get_duel_zone_center(), 1.5)
			fb_w.y = maxf(fb_w.y, 1.5)
			return Transform3D(res_t.basis, fb_w)
	return res_t

func _respawn() -> void:
	var t: Transform3D = _spawn_xf()
	_pos = t.origin
	_vel = Vector3.ZERO
	_dive = false
	proxy.set_initial_transform(t)
	proxy.target_vel = Vector3.ZERO
	if proxy.has_method("reset_drone"):
		proxy.reset_drone()

func _nearest(tm: String, maxd: float):
	var best = null
	var bd: float = maxd
	for d in _ball._get_all_drones():
		if not is_instance_valid(d) or d == proxy or _ball._get_drone_team(d) != tm or d.get("is_dead") == true:
			continue
		var dd: float = _pos.distance_to(d.global_position)
		if dd < bd:
			bd = dd
			best = d
	return best

func _node_of(k: int):
	if _human != null and is_instance_valid(_human) and int(_human.get("net_peer_id")) == k:
		return _human
	return get_tree().root.find_child("RemoteDrone_%d" % k, true, false)

func _open_pass() -> void:
	if _pass_cd > 0.0:
		return
	var ps = _ball._get_player_state(proxy)
	if ps != null and not ps.pass_window_active:
		_pass_cd = 1.5
		_ball.handle_pass_toggle(pid)

## Авторитетный бросок мяча ботом (только для спасения от взрыва бомбы!)
func _bot_throw(dir: Vector3) -> void:
	if _ball == null or not is_instance_valid(_ball):
		return
	if int(_ball.current_state) != 1 or _ball.carrier != proxy:
		return
	if _pass_cd > 0.0:
		return
	_pass_cd = 1.5
	var throw_dir: Vector3 = dir.normalized() if dir.length_squared() > 0.001 else -proxy.global_transform.basis.z
	if _ball.has_method("throw_ball"):
		_ball.throw_ball(throw_dir, _vel)

func _pass_target(fd: float):
	var now: int = Time.get_ticks_msec()
	var best = null
	var bd: float = 35.0
	for k in asks.keys():
		var a: Dictionary = asks[k]
		if int(a["until"]) < now:
			asks.erase(k)
			continue
		if str(a["team"]) != team or int(k) == pid:
			continue
		var n = _node_of(int(k))
		if n == null or not is_instance_valid(n) or n.get("is_dead") == true:
			continue
		var d: float = _pos.distance_to(n.global_position)
		if d < bd:
			bd = d
			best = n
	return best

## Тактика бота с мячом: голы ТОЛЬКО залётом в кольцо (dunk)
func _carry_tactics(enemy: String) -> void:
	asks.erase(pid)
	var foe = _nearest(enemy, 999.0)
	var fd: float = 999.0
	if foe != null:
		fd = _pos.distance_to(foe.global_position)

	var ps = _ball._get_player_state(proxy) if _ball else null
	var hold_t: float = ps.hot_ball_timer if ps else 0.0
	var is_exploding: bool = GR.exploding_ball_enabled
	var panic_time: float = _cfg_panic_time

	# 1. МЕХАНИКА ВЗРЫВАЮЩЕГОСЯ МЯЧА (срабатывает ТОЛЬКО если режим включен в правилах!)
	if is_exploding and hold_t >= panic_time:
		# Если дрон уже на финишной прямой перед кольцом — не сбрасываем, а даём газ и забиваем гол!
		if _dive:
			_mult = 1.05
			return

		if diff == 0:
			# Легкий: паникует в самый последний момент и сбрасывает мяч куда попало
			if hold_t >= 8.5:
				var panic_dir: Vector3 = (_vel + Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.5, 0.8), _rng.randf_range(-1.0, 1.0)) * 6.0).normalized()
				_bot_throw(panic_dir)
				return
		elif diff == 1:
			# Средний: сбрасывает мяч в сторону, чтобы дрон выжил
			if hold_t >= 8.4:
				var dump_dir: Vector3 = (_vel.cross(Vector3.UP) * (1.0 if _rng.randf() < 0.5 else -1.0)).normalized()
				_bot_throw(dump_dir)
				return
		else:
			# Профи: таран камикадзе во врага, если он рядом, иначе сброс
			if foe != null and fd < 7.0 and hold_t >= 8.8:
				_desired = foe.global_position
				_mult = 1.05
				return
			elif hold_t >= 8.6:
				var dump_dir: Vector3 = (_vel.normalized() + Vector3.UP * 0.4).normalized()
				_bot_throw(dump_dir)
				return

	# 2. ПЕРЕДАЧА СОЮЗНИКУ ПО ЗАПРОСУ (через игровое окно паса, без бросков в стены!)
	if bool(GR.get_mode_cfg(GR.current_mode).get("pass_enabled", false)) and not _dive:
		var mate = _pass_target(fd)
		if mate != null:
			_desired = mate.global_position
			_open_pass()
			return

	if _dive:
		return

	# 3. ДВЕРИ КАК ЛОВУШКА ДЛЯ ПРОФИ
	if diff == 2 and foe != null and fd < 8.0:
		for dr in _doors_cache:
			if is_instance_valid(dr) and dr.is_in_group("airlock_doors"):
				var d_dist = _pos.distance_to(dr.global_position)
				if d_dist < 10.0 and d_dist > 2.0:
					var to_dr = (dr.global_position - _pos).normalized()
					if to_dr.dot(_desired - _pos) > 0.4:
						_desired = dr.global_position
						_mult = 1.05
						break

	# 4. FPV ОБМАННЫЕ МАНЕВРЫ (финт и уклонение)
	_weave = true
	if foe != null and fd < 14.0 and _feint_t <= 0.0:
		_feint_t = 0.40
		var rel: Vector3 = foe.global_position - _pos
		var feint_power: float = 2.4 if diff == 2 else 1.6
		_feint_vec = Vector3(-rel.z, 0.0, rel.x).normalized() * (1.0 if _rng.randf() < 0.5 else -1.0) * feint_power
	if foe != null and fd < 16.0:
		var vert_shift: float = 6.0 if diff == 2 else 4.5
		var bmin: Vector3 = _get_bmin()
		var bmax: Vector3 = _get_bmax()
		if foe.global_position.y <= _pos.y + 1.0:
			_desired.y = clampf(_desired.y + vert_shift, bmin.y, bmax.y)
		else:
			_desired.y = clampf(_desired.y - (vert_shift - 1.0), bmin.y, bmax.y)

func _support(carrier, sgn: float) -> void:
	var cp: Vector3 = carrier.global_position
	var ps = _ball._get_player_state(carrier)
	if ps != null and ps.pass_window_active and _pos.distance_to(cp) < 30.0:
		var nearest_mate = _nearest(team, 999.0)
		if nearest_mate == proxy or nearest_mate == null:
			_desired = cp
			_hold = false
		return
	if not bool(GR.get_mode_cfg(GR.current_mode).get("pass_enabled", false)):
		return

	# На Medium и Pro: если бот открыт в зоне атаки впереди носителя — он запрашивает пас
	if diff >= 1 and _ask_t <= 0.0:
		var enemy: String = "orange" if team == "blue" else "blue"
		var aabb: AABB = GR.goal_pocket_aabb(enemy)
		var goal_center: Vector3 = aabb.get_center() if aabb.size != Vector3.ZERO else Vector3(0.0, GR.RING_CENTER_Y, 40.0 if enemy == "orange" else -40.0)
		var dist_carrier_to_goal: float = cp.distance_to(goal_center)
		var dist_me_to_goal: float = _pos.distance_to(goal_center)
		if dist_me_to_goal < dist_carrier_to_goal - 4.0:
			_ask_t = 3.0
			register_ask(pid, team)

## Вызывается извне когда мяч сменил команду-владельца (перехват).
## Возвращает true если ответный перехват разрешён (кулдаун прошёл).
static func try_intercept(team_str: String) -> bool:
	var now: float = Time.get_ticks_msec() / 1000.0
	var cd: float  = float(_team_intercept_cd.get(team_str, 0.0))
	if now < cd:
		return false   # кулдаун — ответный перехват запрещён
	_team_intercept_cd[team_str] = now + INTERCEPT_CD_SEC
	return true
