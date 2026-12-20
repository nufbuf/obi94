class_name ScoreKeeper
extends RefCounted

# ==============================================================================
# ScoreKeeper: изолированная логика счёта и статистики матча (ДОК §7, ТЗ 3.7).
# Полностью headless — без RPC, без Node. Тестируется напрямую.
# MatchManager обёртывает его и рассылает события по сети.
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

# --- Очки команд ---
var blue_score: int = 0
var orange_score: int = 0

# --- Статистика игроков: peer_id -> PlayerStats ---
class PlayerStats:
	var peer_id: int = 0
	var team: String = ""
	var class_id: String = "hybrid"
	var kills: int = 0
	var deaths: int = 0
	var delivered: int = 0    # доставлено
	var raided: int = 0       # суммарно налёт
	var stolen: int = 0       # сколько похищено очков у врага
	var blue_captured: int = 0
	var yellow_picked: int = 0
	var lost_to_raids: int = 0 # сколько своих очков потеряла команда от налётов

	func _init(p_id: int, p_team: String) -> void:
		peer_id = p_id
		team = p_team

var _stats: Dictionary = {}  # peer_id -> PlayerStats

# --- Флаг окончания матча (хост ставит при конце) ---
var match_over: bool = false

# --- Овертайм ---
var in_overtime: bool = false
var overtime_start_score_blue: int = 0
var overtime_start_score_orange: int = 0

# ==============================================================================
# Инициализация
# ==============================================================================

func reset() -> void:
	blue_score = 0
	orange_score = 0
	_stats.clear()
	match_over = false
	in_overtime = false
	overtime_start_score_blue = 0
	overtime_start_score_orange = 0

func _log_match(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var gl: Node = (ml as SceneTree).root.get_node_or_null("GameLog")
		if gl != null:
			gl.log_event(&"MATCH", lvl, evt, data)

func register_player(peer_id: int, team: String, class_id: String = "hybrid") -> void:
	var st = PlayerStats.new(peer_id, team)
	st.class_id = class_id
	_stats[peer_id] = st

func unregister_player(peer_id: int) -> void:
	_stats.erase(peer_id)

# ==============================================================================
# Доставка и налёт (ДОК §7, ТЗ 3.7)
# ==============================================================================

## Вход в зону своей базы с энергией: score[team] += N
## Возвращает количество добавленных очков (0 если матч уже кончен).
func on_energy_delivered(peer_id: int, amount: int) -> int:
	if match_over or amount <= 0:
		return 0
	var st = _stats.get(peer_id)
	if st == null:
		return 0
	var team = st.team
	if team == "blue":
		blue_score += amount
	elif team == "orange":
		orange_score += amount
	st.delivered += amount
	return amount


## Вход в зону вражеской базы с энергией: score[enemy] -= round(1.6*N).
## Возвращает фактически снятые очки.
func on_energy_raided(peer_id: int, amount: int) -> int:
	if match_over or amount <= 0:
		return 0
	var st = _stats.get(peer_id)
	if st == null:
		return 0
	var raider_team = st.team
	var victim_team = "orange" if raider_team == "blue" else "blue"
	var stolen = int(round(float(amount) * GameRules.RAID_MULTIPLIER))
	if victim_team == "blue":
		var actual = mini(stolen, blue_score)
		blue_score = max(0, blue_score - stolen)
		stolen = actual
	else:
		var actual = mini(stolen, orange_score)
		orange_score = max(0, orange_score - stolen)
		stolen = actual
	st.raided += amount
	st.stolen += stolen
	# Записываем потери команды врага
	for _pid in _stats:
		var vs = _stats[_pid] as PlayerStats
		if vs.team == victim_team:
			vs.lost_to_raids += stolen
			break  # только один раз на команду (суммарно хранится у каждого)
	return stolen


## Убийство (таран): killer_id убил victim_id
func on_kill(killer_id: int, victim_id: int) -> void:
	if match_over:
		return
	var ks = _stats.get(killer_id)
	var vs = _stats.get(victim_id)
	if ks:
		ks.kills += 1
	if vs:
		vs.deaths += 1
	_log_match(1, "sk_kill", {"killer_id": killer_id, "victim_id": victim_id})


## Смерть без убийцы (стена, разряд)
func on_death(victim_id: int) -> void:
	if match_over:
		return
	var vs = _stats.get(victim_id)
	if vs:
		vs.deaths += 1
	_log_match(1, "sk_death", {"victim_id": victim_id})


## Захват синей сферы
func on_blue_captured(peer_id: int) -> void:
	if match_over:
		return
	var st = _stats.get(peer_id)
	if st:
		st.blue_captured += 1


## Подбор жёлтой сферы
func on_yellow_picked(peer_id: int) -> void:
	var st = _stats.get(peer_id)
	if st:
		st.yellow_picked += 1

# ==============================================================================
# Овертайм (ДОК §7 ТЗ 3.7)
# ==============================================================================

## Вызвать при истечении основного времени при ничьей
func enter_overtime() -> void:
	in_overtime = true
	overtime_start_score_blue = blue_score
	overtime_start_score_orange = orange_score
	_log_match(1, "sk_overtime", {"blue": blue_score, "orange": orange_score})


## Проверить: ничья по счёту?
func is_draw() -> bool:
	return blue_score == orange_score


## Получить победителя: "blue", "orange", "draw"
func get_winner() -> String:
	if blue_score > orange_score:
		return "blue"
	elif orange_score > blue_score:
		return "orange"
	return "draw"

# ==============================================================================
# Снимок для экрана итогов / вкладки Tab
# ==============================================================================

func get_snapshot() -> Dictionary:
	var result = {
		"blue_score": blue_score,
		"orange_score": orange_score,
		"in_overtime": in_overtime,
		"match_over": match_over,
		"winner": get_winner(),
		"players": []
	}
	for pid in _stats:
		var st: PlayerStats = _stats[pid]
		result["players"].append({
			"peer_id": st.peer_id,
			"team": st.team,
			"class_id": st.class_id,
			"kills": st.kills,
			"deaths": st.deaths,
			"delivered": st.delivered,
			"raided": st.raided,
			"stolen": st.stolen,
			"blue_captured": st.blue_captured,
			"yellow_picked": st.yellow_picked,
			"lost_to_raids": st.lost_to_raids,
		})
	return result

func get_player_stats(peer_id: int) -> Dictionary:
	var st = _stats.get(peer_id)
	if st == null:
		return {}
	return {
		"peer_id": st.peer_id, "team": st.team, "class_id": st.class_id,
		"kills": st.kills, "deaths": st.deaths, "delivered": st.delivered,
		"raided": st.raided, "stolen": st.stolen,
		"blue_captured": st.blue_captured, "yellow_picked": st.yellow_picked,
	}
