class_name BotFreezeBrain
extends RefCounted

# ==============================================================================
# BotFreezeBrain: Тактика ботов для режима «Заморозка» (П5б, Этап 4)
# - Командное распределение охотников по разным убегающим + перехват спасателя
# - Уход убегающих от суммы угроз, обход стен/границ, пролёт через двери
# - Назначение 1 безопасного спасателя к замороженной сфере, кружение и abort
# ==============================================================================

const GR = preload("res://autoload/game_rules.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")

const STATUS_ALIVE: int = 0
const STATUS_FROZEN: int = 1
const STATUS_DEAD: int = 2

static var _team_plan_cache: Dictionary = {} # mgr_id (int) -> Dictionary


static func clear_cache() -> void:
	_team_plan_cache.clear()


static func _get_vel_of_pid(pid: int, bot_map: Dictionary, human_node: Node) -> Vector3:
	if human_node != null and is_instance_valid(human_node):
		var h_pid: int = int(human_node.get("net_peer_id")) if human_node.get("net_peer_id") != null else 1
		if h_pid == pid:
			var v = human_node.get("velocity")
			return v if v is Vector3 else Vector3.ZERO
	if bot_map.has(pid):
		var b = bot_map[pid]
		if b != null and is_instance_valid(b):
			var bv = b.get("_vel")
			return bv if bv is Vector3 else Vector3.ZERO
	return Vector3.ZERO


static func _build_team_plan(mgr: Node, bot_map: Dictionary, human_node: Node) -> Dictionary:
	var hunter_team: String = str(mgr.get("hunter_team"))
	var runner_team: String = mgr.get_runner_team() if mgr.has_method("get_runner_team") else ("orange" if hunter_team == "blue" else "blue")
	var players: Dictionary = mgr.players

	var alive_hunters: Array[int] = []
	var alive_runners: Array[int] = []
	var frozen_runners: Array[int] = []

	for k in players.keys():
		var pid: int = int(k)
		var entry: Dictionary = players[k]
		var t: String = str(entry.get("team", "blue"))
		var st: int = int(entry.get("status", STATUS_ALIVE))
		if t == hunter_team:
			if st == STATUS_ALIVE:
				alive_hunters.append(pid)
		elif t == runner_team:
			if st == STATUS_ALIVE:
				alive_runners.append(pid)
			elif st == STATUS_FROZEN:
				frozen_runners.append(pid)

	alive_hunters.sort()
	alive_runners.sort()
	frozen_runners.sort_custom(func(a: int, b: int) -> bool:
		var pa: float = float(players[a].get("unfreeze_progress", 0.0))
		var pb: float = float(players[b].get("unfreeze_progress", 0.0))
		if absf(pa - pb) > 0.01:
			return pa > pb
		return a < b
	)

	# Какие убегающие сейчас спасают или вплотную к замороженной сфере
	var rescuing_runners: Dictionary = {}
	var rescue_check_r_sq: float = pow(GR.FREEZE_UNFREEZE_RADIUS + 6.5, 2.0)
	var rescue_active_r_sq: float = pow(GR.FREEZE_UNFREEZE_RADIUS + 0.6, 2.0)
	var sphere_has_ally_near: Dictionary = {}

	for f_pid in frozen_runners:
		var f_pos: Vector3 = players[f_pid].get("frozen_pos", Vector3.ZERO)
		var f_prog: float = float(players[f_pid].get("unfreeze_progress", 0.0))
		for r_pid in alive_runners:
			var r_pos: Vector3 = players[r_pid].get("pos", Vector3.ZERO)
			var d_sq: float = r_pos.distance_squared_to(f_pos)
			if d_sq <= rescue_check_r_sq and (f_prog > 0.02 or d_sq <= rescue_active_r_sq):
				rescuing_runners[r_pid] = true
			if d_sq <= rescue_active_r_sq:
				sphere_has_ally_near[f_pid] = r_pid

	# 1. Распределение охотников по разным убегающим (жадное по минимальной дистанции)
	var hunter_targets: Dictionary = {}
	if not alive_hunters.is_empty() and not alive_runners.is_empty():
		var pairs: Array[Dictionary] = []
		for h_pid in alive_hunters:
			var h_pos: Vector3 = players[h_pid].get("pos", Vector3.ZERO)
			var h_diff: int = 1
			if bot_map.has(h_pid) and is_instance_valid(bot_map[h_pid]):
				h_diff = int(bot_map[h_pid].get("diff"))
			for r_pid in alive_runners:
				var r_pos: Vector3 = players[r_pid].get("pos", Vector3.ZERO)
				var d: float = h_pos.distance_to(r_pos)
				var eff_d: float = d
				var intercept_r: float = 18.0 if h_diff == 1 else 24.0
				if h_diff >= 1 and rescuing_runners.has(r_pid) and d <= intercept_r:
					eff_d -= 11.0
				if float(players[r_pid].get("post_unfreeze_invuln", 0.0)) > 0.5:
					eff_d += 12.0
				pairs.append({"h": h_pid, "r": r_pid, "eff": eff_d})
		pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["eff"]) < float(b["eff"])
		)

		var assigned_h: Dictionary = {}
		var assigned_r: Dictionary = {}
		for p in pairs:
			var hp: int = int(p["h"])
			var rp: int = int(p["r"])
			if assigned_h.has(hp) or assigned_r.has(rp):
				continue
			assigned_h[hp] = true
			assigned_r[rp] = true
			hunter_targets[hp] = rp

		# Если охотников больше, чем свободных убегающих — добиваем ближайшими (учитывая перехват)
		for h_pid in alive_hunters:
			if hunter_targets.has(h_pid):
				continue
			var best_r: int = alive_runners[0]
			var best_eff: float = INF
			for p in pairs:
				if int(p["h"]) == h_pid and float(p["eff"]) < best_eff:
					best_eff = float(p["eff"])
					best_r = int(p["r"])
			hunter_targets[h_pid] = best_r

	# 2. Назначение спасателя (1 безопасного, или до 2 на горячую сферу >= 55% при 3+ живых убегающих)
	var rescuer_targets: Dictionary = {}
	var human_pid: int = -1
	if human_node != null and is_instance_valid(human_node) and human_node.get("net_peer_id") != null:
		human_pid = int(human_node.get("net_peer_id"))

	if not frozen_runners.is_empty() and not alive_runners.is_empty():
		var assigned_rescuers: Dictionary = {}
		for f_pid in frozen_runners:
			# Если живой человек уже в зоне спасения этой сферы, бот-дублёр не нужен
			if sphere_has_ally_near.has(f_pid) and int(sphere_has_ally_near[f_pid]) == human_pid:
				continue
			var f_pos: Vector3 = players[f_pid].get("frozen_pos", Vector3.ZERO)
			var f_prog: float = float(players[f_pid].get("unfreeze_progress", 0.0))
			var min_h_to_sphere: float = INF
			for h_pid in alive_hunters:
				var h_pos: Vector3 = players[h_pid].get("pos", Vector3.ZERO)
				min_h_to_sphere = minf(min_h_to_sphere, h_pos.distance_to(f_pos))

			var max_rescuers: int = 2 if (f_prog >= 0.55 and alive_runners.size() >= 3) else 1
			for _slot in range(max_rescuers):
				var best_bot_pid: int = -1
				var best_bot_dist: float = INF
				for r_pid in alive_runners:
					if r_pid == human_pid or assigned_rescuers.has(r_pid):
						continue
					if not bot_map.has(r_pid):
						continue
					var r_node = bot_map[r_pid]
					if r_node == null or not is_instance_valid(r_node):
						continue
					var r_diff: int = int(r_node.get("diff"))
					var safe_dist: float = 8.5 if r_diff == 0 else (7.5 if r_diff == 1 else 6.5)
					var flyby_ready: bool = mgr.has_method("can_trigger_flyby") and mgr.can_trigger_flyby(r_pid, f_pid)
					if f_prog >= 0.60 or flyby_ready:
						safe_dist = maxf(3.5, safe_dist - 1.5)
					var r_pos: Vector3 = players[r_pid].get("pos", Vector3.ZERO)
					var d_to_f: float = r_pos.distance_to(f_pos)
					var is_safe: bool = (min_h_to_sphere >= safe_dist) or (f_prog > 0.35 and d_to_f + 3.5 < min_h_to_sphere)
					if not is_safe:
						continue
					if d_to_f < best_bot_dist:
						best_bot_dist = d_to_f
						best_bot_pid = r_pid

				if best_bot_pid != -1:
					assigned_rescuers[best_bot_pid] = true
					rescuer_targets[best_bot_pid] = f_pid
				else:
					break

	return {
		"hunter_targets": hunter_targets,
		"rescuer_targets": rescuer_targets,
		"alive_hunters": alive_hunters,
		"alive_runners": alive_runners,
		"frozen_runners": frozen_runners,
	}


static func _get_cached_plan(mgr: Node, bot_map: Dictionary, human_node: Node) -> Dictionary:
	var key: int = mgr.get_instance_id()
	var now_ms: int = Time.get_ticks_msec()
	var round_idx: int = int(mgr.get("round_index"))
	var round_elapsed: float = float(mgr.get("round_elapsed"))
	var p_count: int = mgr.players.size()
	var frozen_c: int = 0
	var alive_c: int = 0
	for k in mgr.players.keys():
		var st: int = int(mgr.players[k].get("status", STATUS_ALIVE))
		if st == STATUS_FROZEN:
			frozen_c += 1
		elif st == STATUS_ALIVE:
			alive_c += 1
	var sig: int = p_count * 100 + frozen_c * 10 + alive_c

	if _team_plan_cache.has(key):
		var c: Dictionary = _team_plan_cache[key]
		var same_round: bool = int(c.get("round", -1)) == round_idx
		var same_sig: bool = int(c.get("sig", -1)) == sig
		var fresh_time: bool = (now_ms - int(c.get("ms", 0))) < 60
		var fresh_elapsed: bool = absf(round_elapsed - float(c.get("elapsed", -1.0))) < 0.055
		if same_round and same_sig and fresh_time and fresh_elapsed:
			return c["plan"]

	var plan: Dictionary = _build_team_plan(mgr, bot_map, human_node)
	_team_plan_cache[key] = {
		"ms": now_ms,
		"round": round_idx,
		"elapsed": round_elapsed,
		"sig": sig,
		"plan": plan,
	}
	return plan


func think(bot: Node, mgr: Node) -> void:
	if bot == null or not is_instance_valid(bot) or mgr == null or not is_instance_valid(mgr):
		return
	var proxy = bot.get("proxy")
	if proxy == null or not is_instance_valid(proxy):
		return

	bot._hold = false
	bot._weave = false
	bot._mult = 1.0
	bot._avoid = Vector3.ZERO

	var n: float = float(bot.cfg.get("noise", 0.05)) * 0.45
	bot._noise = Vector3(
		bot._rng.randf_range(-n, n),
		bot._rng.randf_range(-n * 0.4, n * 0.4),
		bot._rng.randf_range(-n, n)
	)

	var bot_map: Dictionary = {}
	var active_bots = bot.get("_active_bots")
	if active_bots is Array:
		for b in active_bots:
			if b != null and is_instance_valid(b):
				bot_map[int(b.get("pid"))] = b
	var human_node: Node = bot.get("_human")
	var plan: Dictionary = _get_cached_plan(mgr, bot_map, human_node)

	var pid: int = int(bot.get("pid"))
	var pos: Vector3 = bot.get("_pos")
	var bmin: Vector3 = bot._get_bmin()
	var bmax: Vector3 = bot._get_bmax()
	var is_open: bool = (CustomMapIOScript.active_world_mode == CustomMapIOScript.WORLD_MODE_OPEN)
	var has_open_bounds: bool = is_open and CustomMapIOScript.active_bounds_enabled

	if mgr.is_hunter(pid):
		_think_hunter(bot, mgr, plan, bot_map, human_node, pid, pos, bmin, bmax)
	else:
		_think_runner(bot, mgr, plan, bot_map, human_node, pid, pos, bmin, bmax, has_open_bounds)

	if has_open_bounds:
		bot._desired = CustomMapIOScript.clamp_point_inside_bounds(bot._desired, 1.0)
		bot._desired.y = maxf(bot._desired.y, maxf(bmin.y + 0.8, 1.2))
	elif not is_open:
		bot._desired = bot._desired.clamp(bmin, bmax)
	else:
		bot._desired.y = maxf(bot._desired.y, maxf(bmin.y + 0.8, 1.2))

	_apply_obstacle_and_door_avoidance(bot, pos, bmin, bmax, is_open, has_open_bounds)


func _think_hunter(
	bot: Node,
	mgr: Node,
	plan: Dictionary,
	bot_map: Dictionary,
	human_node: Node,
	pid: int,
	pos: Vector3,
	bmin: Vector3,
	bmax: Vector3
) -> void:
	var hunter_targets: Dictionary = plan.get("hunter_targets", {})
	var target_pid: int = int(hunter_targets.get(pid, -1))
	if target_pid == -1 or not mgr.players.has(target_pid):
		var center: Vector3 = (bmin + bmax) * 0.5
		bot._desired = Vector3(center.x, clampf(center.y, bmin.y + 2.0, minf(bmax.y - 2.0, 12.0)), center.z)
		bot._hold = true
		return

	var t_entry: Dictionary = mgr.players[target_pid]
	var t_pos: Vector3 = t_entry.get("pos", Vector3.ZERO)
	var t_vel: Vector3 = _get_vel_of_pid(target_pid, bot_map, human_node)
	var dist: float = pos.distance_to(t_pos)
	var my_spd: float = maxf(float(bot.cfg.get("speed", 24.0)), 12.0)
	var lead_factor: float = float(bot.cfg.get("lead", 0.0))
	var lead_t: float = clampf((dist / my_spd) * lead_factor, 0.0, 0.70)
	bot._desired = t_pos + t_vel * lead_t

	# Лёгкое расхождение между охотниками, чтобы не сталкивались при общей погоне
	if dist > 4.5:
		var alive_hunters: Array = plan.get("alive_hunters", [])
		for other_pid_v in alive_hunters:
			var other_pid: int = int(other_pid_v)
			if other_pid == pid or not mgr.players.has(other_pid):
				continue
			var o_pos: Vector3 = mgr.players[other_pid].get("pos", Vector3.ZERO)
			var sep: Vector3 = pos - o_pos
			var sd: float = sep.length()
			if sd > 0.05 and sd < 3.0:
				bot._avoid += (sep / sd) * ((3.0 - sd) / 3.0) * 0.65

	# Анти-кемпинг патруль: если далеко от своей цели и сидит у замороженной сферы, отходит на 11..13 м
	if dist > 12.0 and mgr.has_method("get_sphere_camp_timer"):
		var frozen_runners: Array = plan.get("frozen_runners", [])
		for f_pid_v in frozen_runners:
			var f_pid: int = int(f_pid_v)
			if not mgr.players.has(f_pid):
				continue
			if mgr.get_sphere_camp_timer(f_pid) < 1.8:
				continue
			var f_pos: Vector3 = mgr.players[f_pid].get("frozen_pos", Vector3.ZERO)
			var away_f: Vector3 = pos - f_pos
			var fd: float = away_f.length()
			if fd > 0.05 and fd < 8.0:
				bot._avoid += (away_f / fd) * ((8.0 - fd) / 8.0) * 1.45
				bot._desired = f_pos + (away_f / fd) * 12.0
				break


func _think_runner(
	bot: Node,
	mgr: Node,
	plan: Dictionary,
	bot_map: Dictionary,
	human_node: Node,
	pid: int,
	pos: Vector3,
	bmin: Vector3,
	bmax: Vector3,
	has_open_bounds: bool
) -> void:
	var alive_hunters: Array = plan.get("alive_hunters", [])
	var min_h_dist: float = INF
	var nearest_h_pos: Vector3 = Vector3.ZERO
	var nearest_h_closing: float = 0.0

	for h_pid_v in alive_hunters:
		var h_pid: int = int(h_pid_v)
		if not mgr.players.has(h_pid):
			continue
		var h_pos: Vector3 = mgr.players[h_pid].get("pos", Vector3.ZERO)
		var d: float = pos.distance_to(h_pos)
		if d < min_h_dist:
			min_h_dist = d
			nearest_h_pos = h_pos
			var h_vel: Vector3 = _get_vel_of_pid(h_pid, bot_map, human_node)
			nearest_h_closing = h_vel.dot((pos - h_pos) / maxf(d, 0.1))

	# 1. Проверяем назначение спасателем
	var rescuer_targets: Dictionary = plan.get("rescuer_targets", {})
	if rescuer_targets.has(pid):
		var f_pid: int = int(rescuer_targets[pid])
		if mgr.players.has(f_pid) and int(mgr.players[f_pid].get("status", STATUS_ALIVE)) == STATUS_FROZEN:
			var f_pos: Vector3 = mgr.players[f_pid].get("frozen_pos", Vector3.ZERO)
			var f_prog: float = float(mgr.players[f_pid].get("unfreeze_progress", 0.0))
			var b_diff: int = int(bot.get("diff"))
			var flyby_ready: bool = mgr.has_method("can_trigger_flyby") and mgr.can_trigger_flyby(pid, f_pid)
			var abort_dist: float = 5.2 if b_diff == 0 else (6.2 if b_diff == 1 else 7.2)
			if f_prog >= 0.70:
				abort_dist = minf(abort_dist, 4.5)
			if flyby_ready:
				abort_dist = minf(abort_dist, 4.5)
			var need_abort: bool = (min_h_dist < abort_dist) or ((not flyby_ready) and min_h_dist < 10.5 and nearest_h_closing > 14.0)
			if not need_abort:
				var d_sphere: float = pos.distance_to(f_pos)
				var base_spd: float = maxf(float(bot.cfg.get("speed", 24.0)), 1.0)
				var away_h: Vector3 = f_pos - nearest_h_pos
				if away_h.length_squared() < 0.01 or not is_finite(min_h_dist):
					away_h = Vector3.FORWARD
				else:
					away_h = away_h.normalized()
				if min_h_dist < 15.0 and flyby_ready:
					# Скоростной flyby-пролёт по касательной со стороны от охотника (+22% импульс, аура 3.8 м)
					var tangent: Vector3 = away_h.cross(Vector3.UP)
					if tangent.length_squared() < 0.01:
						tangent = Vector3.RIGHT
					else:
						tangent = tangent.normalized()
					if (pos - f_pos).dot(tangent) > 0.0:
						tangent = -tangent
					if d_sphere > GR.FREEZE_FLYBY_RADIUS * 0.90:
						bot._desired = f_pos + away_h * 2.0 + tangent * 2.5
					else:
						bot._desired = f_pos + away_h * 2.0 + tangent * 4.5
					bot._mult = 0.95
				elif d_sphere > GR.FREEZE_UNFREEZE_RADIUS * 0.85:
					bot._desired = f_pos + away_h * 1.6
					bot._mult = clampf(d_sphere / 4.5, 0.42, 1.0)
				else:
					# Плавное кружение внутри зоны разморозки при далёком охотнике
					var ang: float = float(bot.get("_wave_t")) * 2.2 + float(pid)
					var orbit_r: float = 2.0
					var orbit_off := Vector3(cos(ang) * orbit_r, clampf(f_pos.y - pos.y, -0.5, 0.5) * 0.25, sin(ang) * orbit_r)
					bot._desired = f_pos + orbit_off
					bot._mult = clampf(6.5 / base_spd, 0.22, 0.40)
				return

	# 2. Режим бегства: взвешенная сумма угроз от всех живых охотников
	var threat_vec := Vector3.ZERO
	for h_pid_v in alive_hunters:
		var h_pid: int = int(h_pid_v)
		if not mgr.players.has(h_pid):
			continue
		var h_pos: Vector3 = mgr.players[h_pid].get("pos", Vector3.ZERO)
		var away: Vector3 = pos - h_pos
		var d: float = maxf(away.length(), 0.25)
		var dir_away: Vector3 = away / d
		var h_vel: Vector3 = _get_vel_of_pid(h_pid, bot_map, human_node)
		var closing: float = h_vel.dot(dir_away)
		var w: float = 1.0 / (d * d + 10.0)
		if closing > 6.0:
			w *= 1.35
		threat_vec += dir_away * w

	if threat_vec.length_squared() < 0.0001:
		threat_vec = Vector3(bot._rng.randf_range(-1.0, 1.0), 0.1, bot._rng.randf_range(-1.0, 1.0))
	var flee_dir: Vector3 = threat_vec.normalized()

	# 3. Обход 6 границ арены (чтобы не прижиматься к стенам и углам)
	var wall_push := Vector3.ZERO
	var wall_margin_xz: float = 15.0
	if not has_open_bounds:
		if pos.x - bmin.x < wall_margin_xz:
			wall_push.x += (1.0 - maxf(0.0, pos.x - bmin.x) / wall_margin_xz) * 2.4
		if bmax.x - pos.x < wall_margin_xz:
			wall_push.x -= (1.0 - maxf(0.0, bmax.x - pos.x) / wall_margin_xz) * 2.4
		if pos.z - bmin.z < wall_margin_xz:
			wall_push.z += (1.0 - maxf(0.0, pos.z - bmin.z) / wall_margin_xz) * 2.4
		if bmax.z - pos.z < wall_margin_xz:
			wall_push.z -= (1.0 - maxf(0.0, bmax.z - pos.z) / wall_margin_xz) * 2.4
		if pos.y - bmin.y < 4.0:
			wall_push.y += (1.0 - maxf(0.0, pos.y - bmin.y) / 4.0) * 2.0
		if bmax.y - pos.y < 6.0:
			wall_push.y -= (1.0 - maxf(0.0, bmax.y - pos.y) / 6.0) * 2.0
	elif not CustomMapIOScript.is_point_inside_bounds(pos, 10.0):
		var c_in: Vector3 = CustomMapIOScript.clamp_point_inside_bounds(pos, 12.0)
		var to_in: Vector3 = c_in - pos
		if to_in.length_squared() > 0.01:
			wall_push += to_in.normalized() * 2.2

	if wall_push.length_squared() > 0.01:
		var wn: Vector3 = wall_push.normalized()
		# Если упираемся в границу спиной к охотнику — разворачиваемся вдоль стены
		var tan_dir: Vector3 = wn.cross(Vector3.UP)
		if tan_dir.length_squared() > 0.01:
			tan_dir = tan_dir.normalized()
			if is_finite(min_h_dist):
				var from_h: Vector3 = (pos - nearest_h_pos)
				if tan_dir.dot(from_h) < 0.0:
					tan_dir = -tan_dir
			wall_push += tan_dir * 1.4
		flee_dir = (flee_dir + wall_push).normalized()

	# 4. Тактический пролёт через ближайшую проходимую дверь, если охотник близко
	var doors_cache = bot.get("_doors_cache")
	if is_finite(min_h_dist) and min_h_dist < 24.0 and doors_cache is Array and not doors_cache.is_empty():
		var best_d_score: float = 15.0
		var best_d_pos := Vector3.ZERO
		var found_door: bool = false
		for dr in doors_cache:
			if not is_instance_valid(dr) or not (dr is Node3D):
				continue
			if dr.is_in_group("role_doors"):
				continue
			if dr.is_in_group("oneway_doors") and (dr as Node3D).to_local(pos).z < 0.05:
				continue
			var dr_state: int = int(dr.get("_state")) if dr.get("_state") != null else 0
			if dr_state == 2:
				continue
			var dpos: Vector3 = (dr as Node3D).global_position
			var to_dr: Vector3 = dpos - pos
			var dlen: float = to_dr.length()
			if dlen >= 2.5 and dlen < best_d_score and (to_dr / dlen).dot(flee_dir) > 0.35:
				best_d_score = dlen
				best_d_pos = dpos
				found_door = true
		if found_door:
			bot._desired = best_d_pos
			bot._weave = false
			return

	bot._desired = pos + flee_dir * 14.0
	var min_fly_y: float = maxf(bmin.y + 2.5, 3.0)
	var max_fly_y: float = maxf(min_fly_y + 1.0, minf(bmax.y - 3.5, 20.0))
	bot._desired.y = clampf(bot._desired.y, min_fly_y, max_fly_y)
	bot._weave = (int(bot.get("diff")) >= 1 and min_h_dist < 18.0)


func _apply_obstacle_and_door_avoidance(
	bot: Node,
	pos: Vector3,
	bmin: Vector3,
	bmax: Vector3,
	is_open: bool,
	has_open_bounds: bool
) -> void:
	var to_d: Vector3 = bot._desired - pos
	if to_d.length_squared() <= 0.25:
		return
	var dist_to_d: float = to_d.length()
	var goal_dir: Vector3 = to_d / dist_to_d
	bot._avoid += bot._eval_doors(goal_dir)

	var think_dt: float = float(bot.cfg.get("think", 0.12))
	if float(bot._duel_detour_t) > 0.0:
		bot._duel_detour_t = maxf(0.0, float(bot._duel_detour_t) - think_dt)

	var proxy = bot.get("proxy")
	var world: World3D = proxy.get_world_3d() if proxy != null and is_instance_valid(proxy) else null
	if world == null:
		return
	if bot._ray_query == null:
		bot._ray_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)

	var cur_vel: Vector3 = bot.get("_vel")
	var cur_spd: float = cur_vel.length()
	var scan_dir: Vector3 = goal_dir
	var ray_len: float = maxf(float(bot.cfg.get("ray", 7.0)) * 1.45, cur_spd * 0.62)
	var slow_orbit: bool = (dist_to_d < 4.0 and float(bot._mult) <= 0.35)
	if slow_orbit:
		ray_len = minf(ray_len, dist_to_d + 0.8)

	bot._ray_query.from = pos
	bot._ray_query.to = pos + scan_dir * ray_len
	var hit: Dictionary = world.direct_space_state.intersect_ray(bot._ray_query)

	# Также проверяем курс по вектору фактической инерции скорости
	if cur_spd > 6.0 and not slow_orbit:
		var vel_dir: Vector3 = cur_vel / cur_spd
		bot._ray_query.from = pos
		bot._ray_query.to = pos + vel_dir * maxf(10.0, cur_spd * 0.65)
		var vel_hit: Dictionary = world.direct_space_state.intersect_ray(bot._ray_query)
		if not vel_hit.is_empty():
			var vh_dist: float = pos.distance_to(vel_hit["position"])
			var vh_nrm: Vector3 = vel_hit["normal"]
			var into_spd: float = maxf(0.0, -cur_vel.dot(vh_nrm))
			if into_spd > 5.5 and vh_dist < 13.0:
				bot._mult = minf(bot._mult, clampf(vh_dist / 13.0, 0.22, 0.78))
				bot._avoid += vh_nrm * (1.6 * (1.0 - vh_dist / 13.0) + 0.5)
				if hit.is_empty():
					hit = vel_hit

	if not hit.is_empty():
		if float(bot._duel_detour_t) <= 0.0 or (bot._duel_detour_dir as Vector3).length_squared() < 0.01:
			bot._duel_detour_dir = bot._find_duel_clear_dir(goal_dir, bot._desired.y < pos.y - 1.5)
			bot._duel_detour_t = 0.40
		bot._desired = pos + bot._duel_detour_dir * 10.0
		if has_open_bounds:
			bot._desired = CustomMapIOScript.clamp_point_inside_bounds(bot._desired, 1.0)
			bot._desired.y = maxf(bot._desired.y, maxf(bmin.y + 0.8, 1.2))
		elif not is_open:
			bot._desired = bot._desired.clamp(bmin, bmax)
		else:
			bot._desired.y = maxf(bot._desired.y, maxf(bmin.y + 0.8, 1.2))
		var nrm: Vector3 = hit["normal"]
		var hit_dist: float = pos.distance_to(hit["position"])
		if hit_dist < 6.0:
			bot._avoid += nrm * 1.2
			if cur_spd > 10.0:
				bot._mult = minf(bot._mult, clampf(hit_dist / 8.0, 0.30, 0.80))
	else:
		bot._duel_detour_t = 0.0
