class_name MatchManager
extends Node

# ==============================================================================
# MatchManager — хост-авторитарный контроллер матча FPV-Футбола (ДОК v0.2, ТЗ §5.7)
# Состояния: LOBBY → READY_CHECK → PRE_MATCH_COUNTDOWN → PLAYING → GOAL_PAUSED → OVERTIME → ENDED
# Запускается только на хосте (или локально в одиночной игре).
# ==============================================================================

const GameRulesScript = preload("res://autoload/game_rules.gd")

signal phase_changed(new_phase: int)
signal timer_changed(remaining: float)
signal player_died(victim_id: int, killer_id: int)
signal player_respawn_ready(peer_id: int)
signal match_ended_signal(winner: String, blue: int, orange: int)

# --- Текущая фаза ---
var phase: int = GameRulesScript.MatchPhase.LOBBY

# --- Таймеры ---
var _phase_timer: float = 0.0      # Обратный отсчёт текущей фазы
var _match_time: float = 0.0       # Истекшее игровое время (PLAYING)
var _overtime_time: float = 0.0    # Истекшее время (OVERTIME)

# --- Счёт ---
var blue_score: int = 0
var orange_score: int = 0

# --- Ожидающие респауна: peer_id -> секунды до респауна ---
var _respawn_timers: Dictionary = {}
var _drone_alive: Dictionary = {}   # peer_id -> bool

# --- Неуязвимость после спавна: peer_id -> оставшееся время ---
var _invincibility_timers: Dictionary = {}

# --- Ready Check: peer_id -> confirmed ---
var _ready_confirmed: Dictionary = {}
var _ready_check_timer: float = 0.0

# --- Пауза после гола ---
var _goal_pause_timer: float = 0.0
var _goal_teleport_sent: bool = false
var _last_emitted_timer_sec: int = -9999
var _ready_ids_buf: Array[int] = []
var _inv_done_buf: Array[int] = []

func _emit_timer_if_changed(remaining: float) -> void:
	var sec: int = -1 if remaining < 0.0 else int(ceil(remaining))
	if sec == _last_emitted_timer_sec:
		return
	_last_emitted_timer_sec = sec
	timer_changed.emit(remaining)

func _get_net() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root.has_node("NetworkManager"):
		return get_tree().root.get_node("NetworkManager")
	return null

func _get_ball_controller() -> Node:
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		return get_tree().current_scene.find_child("FootballBall", true, false)
	return null

func _log_match(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"MATCH", lvl, evt, data)

# ==============================================================================
# Публичный API — переходы фаз
# ==============================================================================

## Сбросить к начальному состоянию (лобби)
func reset() -> void:
	blue_score = 0
	orange_score = 0
	_match_time = 0.0
	_overtime_time = 0.0
	_phase_timer = 0.0
	_respawn_timers.clear()
	_drone_alive.clear()
	_invincibility_timers.clear()
	_ready_confirmed.clear()
	_goal_teleport_sent = false
	_last_emitted_timer_sec = -9999
	_set_phase(GameRulesScript.MatchPhase.LOBBY)

## Запустить ReadyCheck перед предматчем (хост нажал Старт)
func start_ready_check() -> void:
	if GameRulesScript.is_free_flight():
		start_match()
		return
	if phase != GameRulesScript.MatchPhase.LOBBY:
		return
	_ready_confirmed.clear()
	_ready_check_timer = GameRulesScript.READY_CHECK_TIMEOUT_SEC
	_set_phase(GameRulesScript.MatchPhase.READY_CHECK)

## Клиент подтвердил готовность
func confirm_ready(peer_id: int) -> void:
	_ready_confirmed[peer_id] = true
	_log_match(0, "ready_confirmed", {"peer_id": peer_id, "confirmed": _ready_confirmed.size()})

## Принудительно начать предматчевый отсчёт (свободный полёт/отсчёт)
func start_pre_match() -> void:
	_phase_timer = GameRulesScript.PRE_MATCH_FREE_FLIGHT_SEC
	_set_phase(GameRulesScript.MatchPhase.PRE_MATCH_COUNTDOWN)
	# Телепортировать всех на спавны (ТЗ v0.11 §4.3):
	var net = _get_net()
	if net and net.has_method("broadcast_spawn_all_players"):
		net.broadcast_spawn_all_players(net.players)

func _get_effective_match_duration() -> float:
	if GameRulesScript.is_free_flight():
		return 0.0
	var net = _get_net()
	if net and net.is_network_active and "lobby_match_duration" in net:
		return float(net.lobby_match_duration)
	var mode_cfg = GameRulesScript.get_mode_cfg(GameRulesScript.current_mode)
	return float(mode_cfg.get("match_duration", 300.0))

## Начать активный матч
func start_match() -> void:
	_match_time = 0.0
	var dur: float = _get_effective_match_duration()
	_phase_timer = dur if dur > 0.0 else 0.0
	_set_phase(GameRulesScript.MatchPhase.PLAYING)
	# ТЗ v12 §3.3-А: Запуск таймера матча и разблокировка часов
	if is_inside_tree() and get_tree() and get_tree().root.has_node("TeamScoreManager"):
		var ts = get_tree().root.get_node("TeamScoreManager")
		ts.is_clock_paused = false
		if ts.has_method("start_match"):
			ts.start_match()
	var ball_ctrl: Node = _get_ball_controller()
	if ball_ctrl and ball_ctrl.has_method("reset_anti_bus_round"):
		ball_ctrl.reset_anti_bus_round()

## Зарегистрировать игрока
func register_player(peer_id: int) -> void:
	_drone_alive[peer_id] = true
	_log_match(0, "player_registered", {"peer_id": peer_id})

## Удалить игрока
func unregister_player(peer_id: int) -> void:
	_drone_alive.erase(peer_id)
	_respawn_timers.erase(peer_id)
	_invincibility_timers.erase(peer_id)
	_ready_confirmed.erase(peer_id)
	_log_match(0, "player_unregistered", {"peer_id": peer_id})

## Матч активен? (PLAYING или OVERTIME)
func is_active() -> bool:
	return phase == GameRulesScript.MatchPhase.PLAYING or phase == GameRulesScript.MatchPhase.OVERTIME

## Игрок жив?
func is_alive(peer_id: int) -> bool:
	return _drone_alive.get(peer_id, false)

## Игрок неуязвим?
func is_invincible(peer_id: int) -> bool:
	return _invincibility_timers.has(peer_id)

# ==============================================================================
# Тик (вызывать из _physics_process хоста)
# ==============================================================================

func tick(delta: float) -> void:
	match phase:

		GameRulesScript.MatchPhase.READY_CHECK:
			_ready_check_timer -= delta
			_emit_timer_if_changed(max(0.0, _ready_check_timer))
			# Авто-переход если таймаут истёк или все живые игроки подтвердили (боты не участвуют в ReadyCheck)
			var net = _get_net()
			var all_ready = true
			var human_count = 0
			if net:
				for pid in net.players:
					var p_info = net.players[pid]
					if p_info != null and ("is_bot" in p_info) and bool(p_info.is_bot):
						continue
					human_count += 1
					if not _ready_confirmed.get(pid, false):
						all_ready = false
						break
			if (human_count > 0 and all_ready) or _ready_check_timer <= 0.0:
				start_pre_match()

		GameRulesScript.MatchPhase.PRE_MATCH_COUNTDOWN:
			_phase_timer -= delta
			_emit_timer_if_changed(max(0.0, _phase_timer))
			if _phase_timer <= 0.0:
				start_match()

		GameRulesScript.MatchPhase.PLAYING:
			_match_time += delta
			var duration: float = _get_effective_match_duration()
			if duration <= 0.0:
				_emit_timer_if_changed(-1.0)
			else:
				var remaining = max(0.0, duration - _match_time)
				_emit_timer_if_changed(remaining)
				if _match_time >= duration:
					_on_time_expired()

		GameRulesScript.MatchPhase.GOAL_PAUSED:
			_goal_pause_timer -= delta
			_emit_timer_if_changed(max(0.0, _goal_pause_timer))
			if _goal_pause_timer <= 0.0:
				# Возобновляем матч после паузы
				_set_phase(GameRulesScript.MatchPhase.PLAYING)

		GameRulesScript.MatchPhase.OVERTIME:
			_overtime_time += delta
			var mode_cfg = GameRulesScript.get_mode_cfg(GameRulesScript.current_mode)
			var ot_duration = mode_cfg.get("overtime_duration", 120.0)
			var ot_remaining = max(0.0, ot_duration - _overtime_time)
			_emit_timer_if_changed(ot_remaining)
			if _overtime_time >= ot_duration:
				_end_match()

		GameRulesScript.MatchPhase.ENDED, GameRulesScript.MatchPhase.LOBBY:
			pass

	# Таймеры респауна
	_ready_ids_buf.clear()
	for pid in _respawn_timers:
		_respawn_timers[pid] -= delta
		if _respawn_timers[pid] <= 0.0:
			_ready_ids_buf.append(pid)
	for pid in _ready_ids_buf:
		_respawn_timers.erase(pid)
		_drone_alive[pid] = true
		_invincibility_timers[pid] = GameRulesScript.RESPAWN_INVULNERABILITY_SEC
		_log_match(0, "player_respawn_ready", {"peer_id": pid})
		var ball_r: Node = _get_ball_controller()
		if ball_r and ball_r.has_method("grant_anti_bus_spawn_grace"):
			ball_r.grant_anti_bus_spawn_grace(pid)
		player_respawn_ready.emit(pid)

	# Таймеры неуязвимости
	_inv_done_buf.clear()
	for pid in _invincibility_timers:
		_invincibility_timers[pid] -= delta
		if _invincibility_timers[pid] <= 0.0:
			_inv_done_buf.append(pid)
	for pid in _inv_done_buf:
		_invincibility_timers.erase(pid)

# ==============================================================================
# Игровые события
# ==============================================================================

## Гол забит (вызывается BallController через сигнал goal_scored)
func on_goal_scored(scoring_team: String, scorer_peer_id: int = 0) -> void:
	if not GameRulesScript.has_ball_and_goals():
		return
	if phase != GameRulesScript.MatchPhase.PLAYING and phase != GameRulesScript.MatchPhase.OVERTIME:
		_log_match(2, "goal_ignored_phase", {"team": scoring_team, "phase": phase})
		return

	var prev_phase = phase

	if scoring_team == "blue":
		blue_score += 1
	else:
		orange_score += 1

	_log_match(1, "goal_scored", {
		"team": scoring_team,
		"scorer_id": scorer_peer_id,
		"blue": blue_score,
		"orange": orange_score,
		"phase": prev_phase,
	})

	# Расписываем гол по сети с именем автора гола (ТЗ v0.9 §13.6)
	var scorer_name = ""
	var net = _get_net()
	if net:
		var target_pid = scorer_peer_id
		if target_pid <= 0:
			var ball = get_tree().root.find_child("FootballBall", true, false) if get_tree() else null
			if ball:
				if "last_scorer_peer_id" in ball and ball.last_scorer_peer_id > 0:
					target_pid = ball.last_scorer_peer_id
				elif "carrier_peer_id" in ball and ball.carrier_peer_id > 0:
					target_pid = ball.carrier_peer_id
		if target_pid > 0 and net.players.has(target_pid):
			var p_info = net.players[target_pid]
			scorer_name = p_info.player_name if p_info is Resource else p_info.get("player_name", "")

		net.broadcast_goal_scored(scoring_team, blue_score, orange_score, scorer_name)

	# Если в OVERTIME — первый гол завершает матч (Golden Goal)
	if prev_phase == GameRulesScript.MatchPhase.OVERTIME:
		_end_match()
		return


	# Пауза после гола: празднование C + отсчёт до подачи P (ТЗ v0.7 P6)
	_goal_teleport_sent = false
	_goal_pause_timer = GameRulesScript.GOAL_CELEBRATION_SEC + GameRulesScript.REPLAY_MAX_SEC + GameRulesScript.POST_GOAL_PAUSE_SEC
	_set_phase(GameRulesScript.MatchPhase.GOAL_PAUSED)

## Конец паузы после гола (вызывает BallController по завершении последовательности)
func end_goal_pause() -> void:
	if phase == GameRulesScript.MatchPhase.GOAL_PAUSED:
		var ball_ctrl: Node = _get_ball_controller()
		if ball_ctrl and ball_ctrl.has_method("reset_anti_bus_round"):
			ball_ctrl.reset_anti_bus_round()
		_set_phase(GameRulesScript.MatchPhase.PLAYING)

## Дрон погиб
func on_player_died(victim_id: int, killer_id: int = -1) -> void:
	if not is_active():
		return
	_drone_alive[victim_id] = false
	var respawn_delay: float = GameRulesScript.FREE_FLIGHT_RESPAWN_SEC if GameRulesScript.is_free_flight() else float(GameRulesScript.get_mode_cfg(GameRulesScript.current_mode).get("respawn_delay", 4.0))
	_respawn_timers[victim_id] = respawn_delay
	_invincibility_timers.erase(victim_id)
	_log_match(1, "player_died", {"victim_id": victim_id, "killer_id": killer_id, "respawn_sec": respawn_delay})
	player_died.emit(victim_id, killer_id)

## Получение урона валидно?
func on_damage_request(peer_id: int) -> bool:
	if not is_active():
		return false
	if GameRulesScript.is_free_flight():
		var net = _get_net()
		if net and "free_flight_god_mode" in net and net.free_flight_god_mode:
			return false
	if not _drone_alive.get(peer_id, false):
		return false
	if _invincibility_timers.has(peer_id):
		return false
	return true

# ==============================================================================
# Внутренние
# ==============================================================================

func _on_time_expired() -> void:
	var is_football_mode: bool = GameRulesScript.is_football()
	_log_match(1, "time_expired", {"blue": blue_score, "orange": orange_score, "overtime": (is_football_mode and blue_score == orange_score)})
	if is_football_mode and blue_score == orange_score:
		# Ничья → овертайм (Golden Goal)
		_overtime_time = 0.0
		_set_phase(GameRulesScript.MatchPhase.OVERTIME)
	else:
		_end_match()

func _end_match() -> void:
	if phase == GameRulesScript.MatchPhase.ENDED:
		return
	_set_phase(GameRulesScript.MatchPhase.ENDED)
	var winner = "draw"
	if blue_score > orange_score:
		winner = "blue"
	elif orange_score > blue_score:
		winner = "orange"
	_log_match(1, "match_ended", {"winner": winner, "blue": blue_score, "orange": orange_score})
	match_ended_signal.emit(winner, blue_score, orange_score)

	var net = _get_net()
	if net:
		var players_stats = {}
		for pid in net.players:
			var p = net.players[pid]
			if p is Resource and p.has_method("to_dict"):
				players_stats[pid] = p.to_dict()
			elif typeof(p) == TYPE_DICTIONARY:
				players_stats[pid] = p
		net.end_match({
			"winner": winner,
			"blue": blue_score,
			"orange": orange_score,
			"players": players_stats
		})

func _set_phase(new_phase: int) -> void:
	var prev_phase: int = phase
	phase = new_phase
	_last_emitted_timer_sec = -9999
	GameRulesScript.current_phase = new_phase as GameRulesScript.MatchPhase
	_log_match(1, "phase_changed", {"from": prev_phase, "to": new_phase, "timer": snappedf(_get_phase_timer(), 0.01)})
	phase_changed.emit(new_phase)
	var net = _get_net()
	if net:
		net.broadcast_match_phase(new_phase, _get_phase_timer())

func _get_phase_timer() -> float:
	match phase:
		GameRulesScript.MatchPhase.READY_CHECK:
			return _ready_check_timer
		GameRulesScript.MatchPhase.PRE_MATCH_COUNTDOWN:
			return _phase_timer
		GameRulesScript.MatchPhase.PLAYING:
			var dur_p: float = _get_effective_match_duration()
			return max(0.0, dur_p - _match_time) if dur_p > 0.0 else 0.0
		GameRulesScript.MatchPhase.GOAL_PAUSED:
			return _goal_pause_timer
		GameRulesScript.MatchPhase.OVERTIME:
			var mode_cfg = GameRulesScript.get_mode_cfg(GameRulesScript.current_mode)
			return max(0.0, mode_cfg.get("overtime_duration", 120.0) - _overtime_time)
		_:
			return 0.0

## Оставшееся игровое время для HUD
func get_time_remaining() -> float:
	return _get_phase_timer()

## Текущий счёт
func get_score() -> Dictionary:
	return {"blue": blue_score, "orange": orange_score}
