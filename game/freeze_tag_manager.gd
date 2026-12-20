class_name FreezeTagManager
extends Node

# ==============================================================================
# FreezeTagManager: Ядро правил режима «Заморозка» (П5б, Этап 2)
# Логика раундов со сменой ролей, swept-заморозка, разморозка с grace/decay,
# условия победы, тайбрейкер по суммарному времени охотников и уход игроков.
# Без способностей дронов и без усталости.
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

enum PlayerStatus {
	ALIVE = 0,
	FROZEN = 1,
	DEAD = 2,
}

enum RoundPhase {
	IDLE = 0,
	ROUND_COUNTDOWN = 1,
	ROUND_PLAYING = 2,
	ROUND_END = 3,
	MATCH_END = 4,
}

signal phase_changed(new_phase: int, round_index: int, hunter_team: String)
signal round_started(round_index: int, max_rounds: int, hunter_team: String)
signal runner_headstart_ended(round_index: int, hunter_team: String)
signal player_frozen(victim_id: int, hunter_id: int, frozen_pos: Vector3)
signal player_unfrozen(victim_id: int, rescuer_ids: Array)
signal player_died(victim_id: int)
signal player_respawned(pid: int)
signal unfreeze_progress_changed(victim_id: int, progress: float, rescuer_count: int)
signal unfreeze_checkpoint_reached(victim_id: int, checkpoint_index: int, progress: float)
signal unfreeze_flyby_triggered(victim_id: int, rescuer_id: int, boost: float, progress: float)
signal anti_camping_changed(victim_id: int, active: bool)
signal round_ended(round_index: int, winner_team: String, reason: String, hunter_team: String, round_elapsed: float)
signal match_ended(winner_team: String, is_tiebreaker: bool, summary: Dictionary)

func _ready() -> void:
	add_to_group("freeze_tag_manager")

var max_rounds: int = GameRules.FREEZE_ROUNDS_DEFAULT
var round_duration_sec: float = GameRules.FREEZE_ROUND_TIME_DEFAULT
var unfreeze_sec: float = GameRules.FREEZE_UNFREEZE_SEC_DEFAULT
var respawn_enabled: bool = false
var respawn_delay_sec: float = GameRules.FREEZE_RESPAWN_SEC_DEFAULT
var runner_max_respawns_per_round: int = GameRules.FREEZE_RUNNER_MAX_RESPAWNS_PER_ROUND
var countdown_sec: float = GameRules.FREEZE_COUNTDOWN_SEC
var runner_headstart_sec: float = GameRules.FREEZE_RUNNER_HEADSTART_SEC
var round_end_pause_sec: float = GameRules.FREEZE_ROUND_END_PAUSE_SEC

var phase: int = RoundPhase.IDLE
var round_index: int = 0
var hunter_team: String = "blue"
var phase_timer: float = 0.0
var round_elapsed: float = 0.0
var runner_headstart_timer: float = 0.0

var round_wins: Dictionary = {"blue": 0, "orange": 0}
var hunter_total_time: Dictionary = {"blue": 0.0, "orange": 0.0}
var last_round_winner: String = ""
var last_round_reason: String = ""
var match_winner: String = ""
var match_won_by_tiebreaker: bool = false

# peer_id (int) -> Dictionary
var players: Dictionary = {}


static func _normalize_team(team: String) -> String:
	return "orange" if team.to_lower() == "orange" else "blue"


static func _opposite_team(team: String) -> String:
	return "orange" if _normalize_team(team) == "blue" else "blue"


## Минимальный квадрат расстояния между двумя точками, движущимися линейно за шаг [a0->a1] и [b0->b1]
static func swept_pair_distance_sq(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3) -> float:
	var p: Vector3 = a0 - b0
	var v: Vector3 = (a1 - a0) - (b1 - b0)
	var v_len_sq: float = v.length_squared()
	if v_len_sq <= 0.00000001:
		return p.length_squared()
	var t: float = clampf(-p.dot(v) / v_len_sq, 0.0, 1.0)
	return (p + v * t).length_squared()


## Проверка swept-касания с учётом радиуса touch_radius
static func check_swept_touch(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, touch_radius: float) -> bool:
	var r: float = maxf(0.0, touch_radius)
	return swept_pair_distance_sq(a0, a1, b0, b1) <= r * r


## Настройка параметров матча с клампингом по GameRules
func configure(
	p_max_rounds: int,
	p_round_duration: float,
	p_unfreeze_sec: float,
	p_respawn_enabled: bool = false,
	p_respawn_sec: float = GameRules.FREEZE_RESPAWN_SEC_DEFAULT
) -> void:
	max_rounds = clampi(p_max_rounds, GameRules.FREEZE_ROUNDS_MIN, GameRules.FREEZE_ROUNDS_MAX)
	round_duration_sec = clampf(p_round_duration, GameRules.FREEZE_ROUND_TIME_MIN, GameRules.FREEZE_ROUND_TIME_MAX)
	unfreeze_sec = clampf(p_unfreeze_sec, GameRules.FREEZE_UNFREEZE_SEC_MIN, GameRules.FREEZE_UNFREEZE_SEC_MAX)
	configure_respawn(p_respawn_enabled, p_respawn_sec)


## Настройка возрождения выбывших игроков
func configure_respawn(p_enabled: bool, p_delay_sec: float = GameRules.FREEZE_RESPAWN_SEC_DEFAULT) -> void:
	respawn_enabled = p_enabled
	respawn_delay_sec = GameRules.clamp_freeze_respawn_sec(p_delay_sec)


## Полный сброс состояния матча и списка игроков
func reset() -> void:
	phase = RoundPhase.IDLE
	round_index = 0
	hunter_team = "blue"
	phase_timer = 0.0
	round_elapsed = 0.0
	runner_headstart_timer = 0.0
	round_wins = {"blue": 0, "orange": 0}
	hunter_total_time = {"blue": 0.0, "orange": 0.0}
	last_round_winner = ""
	last_round_reason = ""
	match_winner = ""
	match_won_by_tiebreaker = false
	players.clear()


func _make_player_entry(pid: int, team: String) -> Dictionary:
	return {
		"peer_id": pid,
		"team": _normalize_team(team),
		"status": PlayerStatus.ALIVE,
		"pos": Vector3.ZERO,
		"prev_pos": Vector3.ZERO,
		"has_pos": false,
		"frozen_pos": Vector3.ZERO,
		"unfreeze_progress": 0.0,
		"unfreeze_floor": 0.0,
		"unfreeze_grace": 0.0,
		"post_unfreeze_invuln": 0.0,
		"camp_timer": 0.0,
		"is_camped": false,
		"flyby_cooldowns": {},
		"flyby_inside": {},
		"respawn_timer": 0.0,
		"round_respawns_used": 0,
		"freezes": 0,
		"unfreezes": 0,
		"deaths": 0,
		"times_frozen": 0,
	}


## Регистрация участника в матче Заморозки
func register_player(pid: int, team: String) -> void:
	players[pid] = _make_player_entry(pid, team)


## Обновление позиции игрока (при FROZEN позиция остаётся привязанной к frozen_pos)
func update_player_position(pid: int, new_pos: Vector3) -> void:
	if not players.has(pid):
		return
	var entry: Dictionary = players[pid]
	if int(entry.get("status", PlayerStatus.ALIVE)) == PlayerStatus.FROZEN:
		var fpos: Vector3 = entry.get("frozen_pos", Vector3.ZERO)
		entry["pos"] = fpos
		entry["prev_pos"] = fpos
		entry["has_pos"] = true
		return
	if not bool(entry.get("has_pos", false)):
		entry["prev_pos"] = new_pos
		entry["pos"] = new_pos
		entry["has_pos"] = true
	else:
		entry["pos"] = new_pos


## Перевод игрока в DEAD (с опциональным таймером возрождения)
func mark_player_dead(pid: int) -> bool:
	if phase != RoundPhase.ROUND_PLAYING:
		return false
	if not players.has(pid):
		return false
	var entry: Dictionary = players[pid]
	if int(entry.get("status", PlayerStatus.ALIVE)) != PlayerStatus.ALIVE:
		return false
	entry["status"] = PlayerStatus.DEAD
	entry["unfreeze_progress"] = 0.0
	entry["unfreeze_floor"] = 0.0
	entry["unfreeze_grace"] = 0.0
	entry["post_unfreeze_invuln"] = 0.0
	entry["camp_timer"] = 0.0
	entry["is_camped"] = false
	entry["flyby_cooldowns"] = {}
	entry["flyby_inside"] = {}
	var allow_respawn: bool = can_player_respawn(pid)
	if allow_respawn:
		entry["respawn_timer"] = respawn_delay_sec
		if is_runner(pid):
			entry["round_respawns_used"] = int(entry.get("round_respawns_used", 0)) + 1
	else:
		entry["respawn_timer"] = 0.0
	entry["deaths"] = int(entry.get("deaths", 0)) + 1
	player_died.emit(pid)
	_check_round_end_conditions()
	return true


## Удаление отключившегося игрока с мгновенной проверкой условий окончания раунда
func on_player_left(pid: int) -> void:
	if not players.has(pid):
		return
	players.erase(pid)
	if phase == RoundPhase.ROUND_PLAYING:
		_check_round_end_conditions()


## Запуск матча с первого раунда
func start_match(start_hunter_team: String = "blue") -> void:
	round_wins = {"blue": 0, "orange": 0}
	hunter_total_time = {"blue": 0.0, "orange": 0.0}
	round_index = 0
	last_round_winner = ""
	last_round_reason = ""
	match_winner = ""
	match_won_by_tiebreaker = false
	for pid in players.keys():
		var entry: Dictionary = players[pid]
		entry["freezes"] = 0
		entry["unfreezes"] = 0
		entry["deaths"] = 0
		entry["times_frozen"] = 0
	_begin_next_round(start_hunter_team)


func _begin_next_round(p_hunter_team: String) -> void:
	round_index += 1
	hunter_team = _normalize_team(p_hunter_team)
	for pid in players.keys():
		var entry: Dictionary = players[pid]
		entry["status"] = PlayerStatus.ALIVE
		entry["unfreeze_progress"] = 0.0
		entry["unfreeze_floor"] = 0.0
		entry["unfreeze_grace"] = 0.0
		entry["post_unfreeze_invuln"] = 0.0
		entry["camp_timer"] = 0.0
		entry["is_camped"] = false
		entry["flyby_cooldowns"] = {}
		entry["flyby_inside"] = {}
		entry["respawn_timer"] = 0.0
		entry["round_respawns_used"] = 0
		entry["has_pos"] = false
		entry["frozen_pos"] = Vector3.ZERO
	round_elapsed = 0.0
	runner_headstart_timer = maxf(0.0, runner_headstart_sec)
	if countdown_sec > 0.0:
		phase = RoundPhase.ROUND_COUNTDOWN
		phase_timer = countdown_sec
	else:
		phase = RoundPhase.ROUND_PLAYING
		phase_timer = round_duration_sec
	round_started.emit(round_index, max_rounds, hunter_team)
	phase_changed.emit(phase, round_index, hunter_team)
	if phase == RoundPhase.ROUND_PLAYING:
		_check_round_end_conditions()


## Шаг симуляции раунда и всех механик Заморозки
func tick(delta: float) -> void:
	if delta <= 0.0 or phase == RoundPhase.IDLE or phase == RoundPhase.MATCH_END:
		return

	match phase:
		RoundPhase.ROUND_COUNTDOWN:
			phase_timer = maxf(0.0, phase_timer - delta)
			if phase_timer <= 0.0:
				phase = RoundPhase.ROUND_PLAYING
				phase_timer = round_duration_sec
				round_elapsed = 0.0
				runner_headstart_timer = maxf(0.0, runner_headstart_sec)
				phase_changed.emit(phase, round_index, hunter_team)
				_check_round_end_conditions()
		RoundPhase.ROUND_PLAYING:
			_tick_playing(delta)
		RoundPhase.ROUND_END:
			phase_timer = maxf(0.0, phase_timer - delta)
			if phase_timer <= 0.0:
				if round_index >= max_rounds:
					_finish_match()
				else:
					_begin_next_round(_opposite_team(hunter_team))


func _tick_playing(delta: float) -> void:
	# 1. Пост-иммунитет после разморозки
	for pid in players.keys():
		var entry: Dictionary = players[pid]
		var inv: float = float(entry.get("post_unfreeze_invuln", 0.0))
		if inv > 0.0:
			entry["post_unfreeze_invuln"] = maxf(0.0, inv - delta)

	# 2. Фора убегающих на старте раунда
	var headstart_active: bool = runner_headstart_timer > 0.0
	if headstart_active:
		runner_headstart_timer = maxf(0.0, runner_headstart_timer - delta)
		if runner_headstart_timer <= 0.0:
			runner_headstart_ended.emit(round_index, hunter_team)

	# 3. Таймеры раунда (основное время раунда начинается строго после окончания форы)
	if not headstart_active:
		round_elapsed += delta
		phase_timer = maxf(0.0, phase_timer - delta)

	# 3.5. Возрождение выбывших игроков (строго ДО проверок заморозки)
	_process_respawns(delta)

	# 4. Заморозки (строго ДО разморозок, включая двойную заморозку спасателя)
	if runner_headstart_timer <= 0.0:
		_process_freezes()

	# 5. Разморозки рядом со сферами
	_process_unfreezes(delta)

	# 6. Синхронизация prev_pos для следующего swept-кадра
	for pid in players.keys():
		var entry: Dictionary = players[pid]
		if bool(entry.get("has_pos", false)):
			entry["prev_pos"] = entry.get("pos", Vector3.ZERO)

	# 7. Условия победы раунда
	_check_round_end_conditions()


func _process_respawns(delta: float) -> void:
	if not respawn_enabled:
		return
	var respawned_ids: Array[int] = []
	for pid_v in players.keys():
		var pid: int = int(pid_v)
		var entry: Dictionary = players[pid_v]
		if int(entry.get("status", PlayerStatus.ALIVE)) != PlayerStatus.DEAD:
			continue
		var rt: float = float(entry.get("respawn_timer", 0.0))
		if rt <= 0.0:
			continue
		rt = maxf(0.0, rt - delta)
		entry["respawn_timer"] = rt
		if rt <= 0.0:
			entry["status"] = PlayerStatus.ALIVE
			entry["has_pos"] = false
			entry["pos"] = Vector3.ZERO
			entry["prev_pos"] = Vector3.ZERO
			entry["unfreeze_progress"] = 0.0
			entry["unfreeze_floor"] = 0.0
			entry["unfreeze_grace"] = 0.0
			entry["camp_timer"] = 0.0
			entry["is_camped"] = false
			entry["flyby_cooldowns"] = {}
			entry["flyby_inside"] = {}
			entry["post_unfreeze_invuln"] = GameRules.FREEZE_RESPAWN_IMMUNITY_SEC
			respawned_ids.append(pid)
	for pid in respawned_ids:
		player_respawned.emit(pid)


func _process_freezes() -> void:
	var touch_r: float = GameRules.get_player_touch_radius()
	var runner_t: String = get_runner_team()
	var hunter_ids: Array[int] = []
	var runner_ids: Array[int] = []
	for pid in players.keys():
		var entry: Dictionary = players[pid]
		if int(entry.get("status", PlayerStatus.ALIVE)) != PlayerStatus.ALIVE:
			continue
		if not bool(entry.get("has_pos", false)):
			continue
		var t: String = str(entry.get("team", "blue"))
		if t == hunter_team:
			hunter_ids.append(int(pid))
		elif t == runner_t and float(entry.get("post_unfreeze_invuln", 0.0)) <= 0.0:
			runner_ids.append(int(pid))

	for r_pid in runner_ids:
		var r_entry: Dictionary = players[r_pid]
		if int(r_entry.get("status", PlayerStatus.ALIVE)) != PlayerStatus.ALIVE:
			continue
		var r_prev: Vector3 = r_entry.get("prev_pos", Vector3.ZERO)
		var r_pos: Vector3 = r_entry.get("pos", Vector3.ZERO)
		for h_pid in hunter_ids:
			var h_entry: Dictionary = players[h_pid]
			var h_prev: Vector3 = h_entry.get("prev_pos", Vector3.ZERO)
			var h_pos: Vector3 = h_entry.get("pos", Vector3.ZERO)
			if check_swept_touch(h_prev, h_pos, r_prev, r_pos, touch_r):
				_freeze_runner(r_pid, h_pid)
				break


func _freeze_runner(victim_id: int, hunter_id: int) -> void:
	var v_entry: Dictionary = players[victim_id]
	var fpos: Vector3 = v_entry.get("pos", Vector3.ZERO)
	v_entry["status"] = PlayerStatus.FROZEN
	v_entry["frozen_pos"] = fpos
	v_entry["prev_pos"] = fpos
	v_entry["unfreeze_progress"] = 0.0
	v_entry["unfreeze_floor"] = 0.0
	v_entry["unfreeze_grace"] = 0.0
	v_entry["camp_timer"] = 0.0
	v_entry["is_camped"] = false
	v_entry["flyby_cooldowns"] = {}
	v_entry["flyby_inside"] = {}
	v_entry["respawn_timer"] = 0.0
	v_entry["times_frozen"] = int(v_entry.get("times_frozen", 0)) + 1
	if players.has(hunter_id):
		var h_entry: Dictionary = players[hunter_id]
		h_entry["freezes"] = int(h_entry.get("freezes", 0)) + 1
	player_frozen.emit(victim_id, hunter_id, fpos)


func _process_unfreezes(delta: float) -> void:
	var radius_sq: float = GameRules.FREEZE_UNFREEZE_RADIUS * GameRules.FREEZE_UNFREEZE_RADIUS
	var flyby_r_sq: float = GameRules.FREEZE_FLYBY_RADIUS * GameRules.FREEZE_FLYBY_RADIUS
	var camp_r_sq: float = GameRules.FREEZE_CAMP_RADIUS * GameRules.FREEZE_CAMP_RADIUS
	var chase_r_sq: float = GameRules.FREEZE_CAMP_CHASE_IGNORE_RADIUS * GameRules.FREEZE_CAMP_CHASE_IGNORE_RADIUS
	var safe_unfreeze_sec: float = maxf(0.1, unfreeze_sec)
	var frozen_ids: Array[int] = []
	for pid in players.keys():
		if int(players[pid].get("status", PlayerStatus.ALIVE)) == PlayerStatus.FROZEN:
			frozen_ids.append(int(pid))

	for f_pid in frozen_ids:
		var f_entry: Dictionary = players[f_pid]
		var f_team: String = str(f_entry.get("team", "blue"))
		var f_pos: Vector3 = f_entry.get("frozen_pos", Vector3.ZERO)

		# Обновление персональных КД импульсов пролёта для этой сферы
		var flyby_cds: Dictionary = f_entry.get("flyby_cooldowns", {})
		if not flyby_cds.is_empty():
			var expired: Array = []
			for cd_k in flyby_cds.keys():
				var rem: float = float(flyby_cds[cd_k]) - delta
				if rem <= 0.0:
					expired.append(cd_k)
				else:
					flyby_cds[cd_k] = rem
			for ek in expired:
				flyby_cds.erase(ek)
		f_entry["flyby_cooldowns"] = flyby_cds
		var flyby_inside: Dictionary = f_entry.get("flyby_inside", {})

		var rescuers: Array[int] = []
		var flyby_rescuers: Array[int] = []
		var flyby_boost_total: float = 0.0
		var min_h_dist_sq: float = INF
		var min_r_dist_sq: float = INF

		for other_pid_k in players.keys():
			var other_pid: int = int(other_pid_k)
			if other_pid == f_pid:
				continue
			var o_entry: Dictionary = players[other_pid_k]
			var o_team: String = str(o_entry.get("team", ""))
			var o_alive: bool = (int(o_entry.get("status", PlayerStatus.ALIVE)) == PlayerStatus.ALIVE) and bool(o_entry.get("has_pos", false))
			if not o_alive:
				flyby_inside.erase(other_pid)
				continue

			var o_pos: Vector3 = o_entry.get("pos", Vector3.ZERO)
			var o_prev: Vector3 = o_entry.get("prev_pos", o_pos)
			if o_team != f_team:
				flyby_inside.erase(other_pid)
				min_h_dist_sq = minf(min_h_dist_sq, o_pos.distance_squared_to(f_pos))
				continue

			min_r_dist_sq = minf(min_r_dist_sq, o_pos.distance_squared_to(f_pos))
			var currently_inside: bool = o_pos.distance_squared_to(f_pos) <= radius_sq
			var inside_flyby_now: bool = o_pos.distance_squared_to(f_pos) <= flyby_r_sq
			var prev_outside_flyby: bool = o_prev.distance_squared_to(f_pos) > flyby_r_sq
			var crossed_flyby: bool = (not inside_flyby_now) and prev_outside_flyby and (delta <= GameRules.FREEZE_FLYBY_MAX_TICK_DT) and (swept_pair_distance_sq(o_prev, o_pos, f_pos, f_pos) <= flyby_r_sq)
			var in_flyby_aura: bool = inside_flyby_now or crossed_flyby
			var was_in_flyby: bool = bool(flyby_inside.get(other_pid, false))
			flyby_inside[other_pid] = inside_flyby_now
			var triggered_flyby: bool = false
			if in_flyby_aura and not was_in_flyby and delta <= GameRules.FREEZE_FLYBY_MAX_TICK_DT and prev_outside_flyby:
				var speed_est: float = o_pos.distance_to(o_prev) / maxf(delta, 0.0001)
				var cd_left: float = float(flyby_cds.get(other_pid, 0.0))
				if speed_est >= GameRules.FREEZE_FLYBY_MIN_SPEED and cd_left <= 0.0:
					flyby_boost_total += GameRules.FREEZE_FLYBY_BOOST
					flyby_cds[other_pid] = GameRules.FREEZE_FLYBY_COOLDOWN_SEC
					triggered_flyby = true
					flyby_rescuers.append(other_pid)
			if currently_inside or triggered_flyby:
				rescuers.append(other_pid)
		f_entry["flyby_inside"] = flyby_inside

		# Анти-кемпинг аура: охотник караулит сферу без погони за другими убегающими
		var camp_timer: float = float(f_entry.get("camp_timer", 0.0))
		if min_h_dist_sq <= camp_r_sq and min_r_dist_sq > chase_r_sq:
			camp_timer = minf(GameRules.FREEZE_CAMP_DELAY_SEC + 2.0, camp_timer + delta)
		else:
			camp_timer = maxf(0.0, camp_timer - delta * 1.5)
		f_entry["camp_timer"] = camp_timer
		var was_camped: bool = bool(f_entry.get("is_camped", false))
		var is_camped: bool = camp_timer >= GameRules.FREEZE_CAMP_DELAY_SEC
		f_entry["is_camped"] = is_camped
		if is_camped != was_camped:
			anti_camping_changed.emit(f_pid, is_camped)

		var rescuer_count: int = rescuers.size()
		var old_progress: float = float(f_entry.get("unfreeze_progress", 0.0))
		var old_floor: float = float(f_entry.get("unfreeze_floor", 0.0))
		var progress: float = old_progress

		if rescuer_count > 0:
			f_entry["unfreeze_grace"] = GameRules.FREEZE_UNFREEZE_GRACE_SEC
			var speed_mult: float = 1.0 + GameRules.FREEZE_MULTI_RESCUER_BONUS * float(rescuer_count - 1)
			var rate: float = speed_mult / safe_unfreeze_sec
			progress = minf(1.0, progress + flyby_boost_total + rate * delta)
		elif is_camped:
			var warmth_rate: float = GameRules.FREEZE_CAMP_WARMTH_MULT / safe_unfreeze_sec
			progress = minf(1.0, progress + warmth_rate * delta)
		elif progress > old_floor:
			var grace: float = float(f_entry.get("unfreeze_grace", 0.0))
			var decay_dt: float = 0.0
			if grace > 0.0:
				if delta <= grace:
					f_entry["unfreeze_grace"] = grace - delta
				else:
					decay_dt = delta - grace
					f_entry["unfreeze_grace"] = 0.0
			else:
				decay_dt = delta
			if decay_dt > 0.0:
				var decay_rate: float = GameRules.FREEZE_UNFREEZE_DECAY_MULT / safe_unfreeze_sec
				progress = maxf(old_floor, progress - decay_rate * decay_dt)

		var new_floor: float = old_floor
		var reached_cp_idx: int = -1
		for cp_i in range(GameRules.FREEZE_UNFREEZE_CHECKPOINTS.size()):
			var cp: float = GameRules.FREEZE_UNFREEZE_CHECKPOINTS[cp_i]
			if progress >= cp and cp > new_floor:
				new_floor = cp
				reached_cp_idx = cp_i
		f_entry["unfreeze_floor"] = new_floor
		f_entry["unfreeze_progress"] = progress

		if new_floor > old_floor and progress < 1.0:
			unfreeze_checkpoint_reached.emit(f_pid, reached_cp_idx, progress)

		for fb_pid in flyby_rescuers:
			unfreeze_flyby_triggered.emit(f_pid, fb_pid, GameRules.FREEZE_FLYBY_BOOST, progress)

		if progress >= 1.0:
			_unfreeze_runner(f_pid, rescuers)
		elif absf(progress - old_progress) > 0.0001:
			unfreeze_progress_changed.emit(f_pid, progress, rescuer_count)


func _unfreeze_runner(victim_id: int, rescuer_ids: Array[int]) -> void:
	var v_entry: Dictionary = players[victim_id]
	var was_camped: bool = bool(v_entry.get("is_camped", false))
	v_entry["status"] = PlayerStatus.ALIVE
	v_entry["unfreeze_progress"] = 0.0
	v_entry["unfreeze_floor"] = 0.0
	v_entry["unfreeze_grace"] = 0.0
	v_entry["camp_timer"] = 0.0
	v_entry["is_camped"] = false
	if was_camped:
		anti_camping_changed.emit(victim_id, false)
	v_entry["flyby_cooldowns"] = {}
	v_entry["flyby_inside"] = {}
	v_entry["post_unfreeze_invuln"] = GameRules.FREEZE_POST_UNFREEZE_IMMUNITY_SEC
	for r_pid in rescuer_ids:
		if players.has(r_pid):
			var r_entry: Dictionary = players[r_pid]
			r_entry["unfreezes"] = int(r_entry.get("unfreezes", 0)) + 1
	player_unfrozen.emit(victim_id, rescuer_ids.duplicate())


func _check_round_end_conditions() -> void:
	if phase != RoundPhase.ROUND_PLAYING:
		return
	var runner_t: String = get_runner_team()
	var total_runners: int = 0
	var alive_runners: int = 0
	var total_hunters: int = 0
	var alive_hunters: int = 0
	for pid in players.keys():
		var entry: Dictionary = players[pid]
		var t: String = str(entry.get("team", "blue"))
		var st: int = int(entry.get("status", PlayerStatus.ALIVE))
		if t == runner_t:
			total_runners += 1
			if st == PlayerStatus.ALIVE:
				alive_runners += 1
		elif t == hunter_team:
			total_hunters += 1
			if st == PlayerStatus.ALIVE:
				alive_hunters += 1

	if total_runners == 0 or alive_runners == 0:
		var reason_r: String = "team_empty" if total_runners == 0 else "all_runners_caught"
		_finish_round(hunter_team, reason_r)
	elif total_hunters == 0 or alive_hunters == 0:
		var reason_h: String = "team_empty" if total_hunters == 0 else "all_hunters_dead"
		_finish_round(runner_t, reason_h)
	elif phase_timer <= 0.0:
		_finish_round(runner_t, "time_expired")


func _finish_round(winner_team: String, reason: String) -> void:
	for pid in players.keys():
		players[pid]["respawn_timer"] = 0.0
	var win_t: String = _normalize_team(winner_team)
	round_wins[win_t] = int(round_wins.get(win_t, 0)) + 1
	var added_hunt_time: float = clampf(round_elapsed, 0.0, round_duration_sec) if win_t == hunter_team else round_duration_sec
	hunter_total_time[hunter_team] = float(hunter_total_time.get(hunter_team, 0.0)) + added_hunt_time
	last_round_winner = win_t
	last_round_reason = reason
	phase = RoundPhase.ROUND_END
	phase_timer = maxf(0.0, round_end_pause_sec)
	round_ended.emit(round_index, win_t, reason, hunter_team, round_elapsed)
	phase_changed.emit(phase, round_index, hunter_team)


func _finish_match() -> void:
	phase = RoundPhase.MATCH_END
	phase_timer = 0.0
	var wins_b: int = int(round_wins.get("blue", 0))
	var wins_o: int = int(round_wins.get("orange", 0))
	match_won_by_tiebreaker = false
	if wins_b > wins_o:
		match_winner = "blue"
	elif wins_o > wins_b:
		match_winner = "orange"
	else:
		var time_b: float = float(hunter_total_time.get("blue", 0.0))
		var time_o: float = float(hunter_total_time.get("orange", 0.0))
		if absf(time_b - time_o) <= 0.001:
			match_winner = "draw"
		elif time_b < time_o:
			match_winner = "blue"
			match_won_by_tiebreaker = true
		else:
			match_winner = "orange"
			match_won_by_tiebreaker = true
	phase_changed.emit(phase, round_index, hunter_team)
	match_ended.emit(match_winner, match_won_by_tiebreaker, get_match_summary())


## Текущая команда убегающих
func get_runner_team() -> String:
	return _opposite_team(hunter_team)


func is_hunter(pid: int) -> bool:
	if not players.has(pid):
		return false
	return str(players[pid].get("team", "")) == hunter_team


func is_runner(pid: int) -> bool:
	if not players.has(pid):
		return false
	return str(players[pid].get("team", "")) == get_runner_team()


## Стоят ли охотники (отсчёт раунда или 3 с форы убегающих)
func is_hunter_locked() -> bool:
	return phase == RoundPhase.ROUND_COUNTDOWN or (phase == RoundPhase.ROUND_PLAYING and runner_headstart_timer > 0.0)


## Заблокированы ли убегающие (только во время стартового отсчёта раунда)
func is_runner_locked() -> bool:
	return phase == RoundPhase.ROUND_COUNTDOWN


func get_player_status(pid: int) -> int:
	if not players.has(pid):
		return PlayerStatus.DEAD
	return int(players[pid].get("status", PlayerStatus.ALIVE))


func get_player_data(pid: int) -> Dictionary:
	if not players.has(pid):
		return {}
	return players[pid].duplicate(true)


func get_respawn_time_left(pid: int) -> float:
	if not respawn_enabled or not players.has(pid):
		return 0.0
	var entry: Dictionary = players[pid]
	if int(entry.get("status", PlayerStatus.ALIVE)) != PlayerStatus.DEAD:
		return 0.0
	return maxf(0.0, float(entry.get("respawn_timer", 0.0)))


## Сколько возрождений в текущем раунде осталось убегающему (-1 для охотника или неизвестного pid)
func get_runner_respawns_left(pid: int) -> int:
	if not players.has(pid) or not is_runner(pid):
		return -1
	if not respawn_enabled:
		return 0
	return maxi(0, runner_max_respawns_per_round - int(players[pid].get("round_respawns_used", 0)))


## Может ли игрок получить таймер возрождения в текущем раунде (анти-абьюз лимит для убегающих + эндгейм-отсечка)
func can_player_respawn(pid: int) -> bool:
	if not respawn_enabled or not players.has(pid):
		return false
	if phase_timer <= respawn_delay_sec:
		return false
	if is_hunter(pid):
		return true
	return int(players[pid].get("round_respawns_used", 0)) < runner_max_respawns_per_round


## Исчерпал ли убегающий лимит возрождений в текущем раунде
func is_respawn_limit_reached(pid: int) -> bool:
	if not respawn_enabled or not players.has(pid) or not is_runner(pid):
		return false
	return int(players[pid].get("round_respawns_used", 0)) >= runner_max_respawns_per_round


func can_trigger_flyby(rescuer_id: int, victim_id: int) -> bool:
	if not players.has(victim_id):
		return false
	var f_entry: Dictionary = players[victim_id]
	if int(f_entry.get("status", PlayerStatus.ALIVE)) != PlayerStatus.FROZEN:
		return false
	var cds: Dictionary = f_entry.get("flyby_cooldowns", {})
	return float(cds.get(rescuer_id, 0.0)) <= 0.0


func get_sphere_camp_timer(victim_id: int) -> float:
	if not players.has(victim_id):
		return 0.0
	return float(players[victim_id].get("camp_timer", 0.0))


func is_sphere_camped(victim_id: int) -> bool:
	if not players.has(victim_id):
		return false
	return bool(players[victim_id].get("is_camped", false))


func get_player_invuln_left(pid: int) -> float:
	if not players.has(pid):
		return 0.0
	return maxf(0.0, float(players[pid].get("post_unfreeze_invuln", 0.0)))


func get_player_score(pid: int) -> int:
	if not players.has(pid):
		return 0
	var entry: Dictionary = players[pid]
	return int(entry.get("freezes", 0)) * 100 + int(entry.get("unfreezes", 0)) * 75


func get_team_counts(team: String) -> Dictionary:
	var norm_t: String = _normalize_team(team)
	var alive_c: int = 0
	var frozen_c: int = 0
	var dead_c: int = 0
	for pid in players.keys():
		var entry: Dictionary = players[pid]
		if str(entry.get("team", "")) != norm_t:
			continue
		var st: int = int(entry.get("status", PlayerStatus.ALIVE))
		if st == PlayerStatus.ALIVE:
			alive_c += 1
		elif st == PlayerStatus.FROZEN:
			frozen_c += 1
		else:
			dead_c += 1
	return {
		"alive": alive_c,
		"frozen": frozen_c,
		"dead": dead_c,
		"total": alive_c + frozen_c + dead_c,
	}


func get_unfreeze_progress_map() -> Dictionary:
	var out: Dictionary = {}
	for pid in players.keys():
		var entry: Dictionary = players[pid]
		if int(entry.get("status", PlayerStatus.ALIVE)) == PlayerStatus.FROZEN:
			out[int(pid)] = float(entry.get("unfreeze_progress", 0.0))
	return out


func get_match_summary() -> Dictionary:
	return {
		"round_index": round_index,
		"max_rounds": max_rounds,
		"hunter_team": hunter_team,
		"round_wins": round_wins.duplicate(true),
		"hunter_total_time": hunter_total_time.duplicate(true),
		"winner_team": match_winner,
		"is_tiebreaker": match_won_by_tiebreaker,
	}
