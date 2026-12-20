class_name PlayerState
extends RefCounted

# ==============================================================================
# PlayerState: Состояние игрока/дрона в FPV-футболе (ДОК v0.2 + ТЗ)
# Полностью автономно от UI и 3D сцены для 100% покрытия headless-тестами.
# Все дроны равны. Батареи нет. Энергосфер нет.
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")

enum DamageType {
	IMPACT,          # Удар о препятствия/стены (на своей базе = 0)
}

# --- Здоровье и жизнь ---
var max_hp: float = 100.0
var current_hp: float = 100.0
var is_dead: bool = false
var is_in_home_base: bool = false
var time_since_damage: float = 0.0
var is_frozen: bool = false

var invulnerability_timer: float = 0.0
var respawn_timer: float = 0.0

# --- Состояние владения мячом (ДОК §8, §10, §12) ---
var has_ball: bool = false
var ball_protection_timer: float = 0.0      # 1.5 с защиты после взятия
var hot_ball_timer: float = 0.0             # Время непрерывного удержания
var hot_ball_cooldown: float = 0.0          # 3 с запрет подбора после сброса
var pass_progress: float = 0.0              # 0.0 .. 1.0 прогресс передачи (для совместимости)
var pass_retake_cooldown: float = 0.0       # 0.0 с запрет забрать обратно
var pass_pickup_cooldown: float = 0.0       # ТЗ v0.10 §4: кулдаун на повторный подбор после паса
var throw_pickup_cooldown: float = 0.0      # 5.0 с кулдаун подбора выброшенного мяча
var steal_cooldown: float = 0.0             # 2.0 с кулдаун отбора у врага после потери
var pass_window_active: bool = false        # ТЗ v0.3: окно паса активно
var pass_window_timer: float = 0.0          # 5.0 с таймер окна паса
var pass_button_cooldown: float = 0.0       # 2.0 с кулдаун кнопки паса

# --- Комната ворот (ДОК §9) ---
var in_goal_room: bool = false
var room_stay_timer: float = 0.0            # Лимит 5.0 с
var room_cooldown_timer: float = 0.0        # 3.0 с кулдаун повторного входа
var room_reentry_cooldown: float:
	get: return room_cooldown_timer
	set(v): room_cooldown_timer = v

# --- Статистика матча (ДОК §11, §16) ---
var goals: int = 0
var passes: int = 0
var steals: int = 0
var time_with_ball: float = 0.0
var deaths: int = 0                         # Аварии

func _init() -> void:
	reset()

func _log_match(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var gl: Node = (ml as SceneTree).root.get_node_or_null("GameLog")
		if gl != null:
			gl.log_event(&"MATCH", lvl, evt, data)

func reset() -> void:
	max_hp = GameRules.MAX_HP
	current_hp = max_hp
	is_dead = false
	is_in_home_base = false
	time_since_damage = 0.0
	is_frozen = false
	invulnerability_timer = GameRules.RESPAWN_INVULNERABILITY_SEC
	respawn_timer = 0.0
	has_ball = false
	ball_protection_timer = 0.0
	hot_ball_timer = 0.0
	hot_ball_cooldown = 0.0
	pass_progress = 0.0
	pass_retake_cooldown = 0.0
	pass_pickup_cooldown = 0.0
	throw_pickup_cooldown = 0.0
	steal_cooldown = 0.0
	pass_window_active = false
	pass_window_timer = 0.0
	pass_button_cooldown = 0.0
	exit_goal_room()
	room_cooldown_timer = 0.0

func is_invulnerable() -> bool:
	return invulnerability_timer > 0.0

func can_steal_ball() -> bool:
	return has_ball and ball_protection_timer <= 0.0

## Получение урона при столкновении со стенами/препятствиями
func take_damage(amount: float, type: DamageType = DamageType.IMPACT) -> bool:
	if is_dead or amount <= 0.0:
		return false

	if is_invulnerable():
		return false

	# В стартовой зоне базы урон от столкновений не наносится
	if type == DamageType.IMPACT and is_in_home_base:
		return false

	current_hp = maxf(0.0, current_hp - amount)
	time_since_damage = 0.0
	_log_match(0, "player_damage", {"amount": snappedf(amount, 0.1), "hp": snappedf(current_hp, 0.1), "type": type})
	if current_hp <= 0.0:
		die()
		return true

	return false

## Гибель дрона (авария)
func die(respawn_delay: float = GameRules.RESPAWN_DELAY_SEC) -> void:
	if is_dead:
		return
	var had_ball_before: bool = has_ball
	is_dead = true
	is_frozen = false
	deaths += 1
	respawn_timer = 0.0 if GameRules.is_freeze_tag() else respawn_delay
	invulnerability_timer = 0.0
	has_ball = false
	ball_protection_timer = 0.0
	hot_ball_timer = 0.0
	pass_progress = 0.0
	in_goal_room = false
	room_stay_timer = 0.0
	close_pass_window(false)
	_log_match(1, "player_state_died", {"deaths": deaths, "respawn_sec": respawn_delay, "had_ball": had_ball_before})

## Возрождение дрона
func respawn() -> void:
	is_dead = false
	is_frozen = false
	time_since_damage = 0.0
	respawn_timer = 0.0
	current_hp = max_hp
	invulnerability_timer = GameRules.RESPAWN_INVULNERABILITY_SEC
	has_ball = false
	ball_protection_timer = 0.0
	hot_ball_timer = 0.0
	pass_progress = 0.0
	close_pass_window(false)
	in_goal_room = false
	room_stay_timer = 0.0
	_log_match(1, "player_state_respawned", {"hp": current_hp})

## Взятие мяча
func pickup_ball() -> void:
	has_ball = true
	ball_protection_timer = GameRules.BALL_PICKUP_PROTECTION
	throw_pickup_cooldown = 0.0
	steal_cooldown = 0.0
	hot_ball_timer = 0.0
	pass_progress = 0.0
	pass_window_active = false
	pass_window_timer = 0.0

func receive_ball() -> void:
	pickup_ball()

## Потеря мяча
func lose_ball() -> void:
	has_ball = false
	ball_protection_timer = 0.0
	hot_ball_timer = 0.0
	pass_progress = 0.0
	close_pass_window(false)

## Управление окном передачи (ТЗ v0.3: кнопка плюс касание)
func can_open_pass_window() -> bool:
	return has_ball and not is_dead and pass_button_cooldown <= 0.0

func open_pass_window() -> bool:
	if not can_open_pass_window():
		return false
	pass_window_active = true
	pass_window_timer = GameRules.PASS_WINDOW_DURATION
	_log_match(0, "pass_window_opened", {"duration": pass_window_timer})
	return true

func close_pass_window(punish_cooldown: bool = false) -> void:
	var was_active: bool = pass_window_active
	pass_window_active = false
	pass_window_timer = 0.0
	if punish_cooldown:
		pass_button_cooldown = GameRules.PASS_BUTTON_COOLDOWN
	if was_active:
		_log_match(0, "pass_window_closed", {"punish": punish_cooldown})

func toggle_pass_window() -> bool:
	if pass_window_active:
		close_pass_window(true)
		return false
	else:
		return open_pass_window()

## Обновление таймера владения мячом
func update_ball_possession(delta: float) -> void:
	if has_ball:
		time_with_ball += delta
		hot_ball_timer += delta
		if ball_protection_timer > 0.0:
			ball_protection_timer = maxf(0.0, ball_protection_timer - delta)

## Вход и выход из зоны ворот
func enter_goal_room() -> void:
	in_goal_room = true
	room_stay_timer = 0.0

func exit_goal_room() -> void:
	in_goal_room = false
	room_stay_timer = 0.0

## Статистические свойства (алиасы для совместимости)
var stat_goals: int:
	get: return goals
	set(v): goals = v

var stat_passes: int:
	get: return passes
	set(v): passes = v

var stat_steals: int:
	get: return steals
	set(v): steals = v

var stat_time_with_ball: float:
	get: return time_with_ball
	set(v): time_with_ball = v

var ball_possession_timer: float:
	get: return time_with_ball
	set(v): time_with_ball = v

var stat_deaths: int:
	get: return deaths
	set(v): deaths = v

## Множитель скорости (замедление носителя мяча по настройке режима)
func get_speed_multiplier(slowdown_ratio: float = -1.0) -> float:
	if has_ball:
		var ratio: float = slowdown_ratio
		if ratio < 0.0:
			var cfg: Dictionary = GameRules.get_mode_cfg(GameRules.current_mode)
			ratio = float(cfg.get("carrier_slowdown", 0.15))
		return 1.0 - clampf(ratio, 0.0, 0.5)
	return 1.0

## Пошаговая регенерация HP для режима «Заморозка» (пауза при FROZEN/DEAD)
func update_hp_regen(
		delta: float,
		delay_sec: float = GameRules.FREEZE_HP_REGEN_DELAY_SEC,
		regen_rate: float = GameRules.FREEZE_HP_REGEN_RATE,
		paused: bool = false
	) -> float:
	if delta <= 0.0 or is_dead or is_frozen or paused:
		return current_hp
	if current_hp >= max_hp:
		time_since_damage = maxf(time_since_damage, delay_sec)
		return current_hp
	var prev_time: float = time_since_damage
	time_since_damage += delta
	if time_since_damage > delay_sec:
		var regen_dt: float = delta if prev_time >= delay_sec else (time_since_damage - delay_sec)
		current_hp = minf(max_hp, current_hp + regen_rate * maxf(0.0, regen_dt))
	return current_hp

## Шаг симуляции состояния за кадр/тик delta
func update(delta: float) -> void:
	if delta <= 0.0:
		return

	if invulnerability_timer > 0.0:
		invulnerability_timer = maxf(0.0, invulnerability_timer - delta)

	if hot_ball_cooldown > 0.0:
		hot_ball_cooldown = maxf(0.0, hot_ball_cooldown - delta)

	if pass_retake_cooldown > 0.0:
		pass_retake_cooldown = maxf(0.0, pass_retake_cooldown - delta)

	if pass_pickup_cooldown > 0.0:
		pass_pickup_cooldown = maxf(0.0, pass_pickup_cooldown - delta)

	if throw_pickup_cooldown > 0.0:
		throw_pickup_cooldown = maxf(0.0, throw_pickup_cooldown - delta)

	if steal_cooldown > 0.0:
		steal_cooldown = maxf(0.0, steal_cooldown - delta)

	if pass_button_cooldown > 0.0:
		pass_button_cooldown = maxf(0.0, pass_button_cooldown - delta)

	if pass_window_active:
		pass_window_timer = maxf(0.0, pass_window_timer - delta)
		if pass_window_timer <= 0.0:
			close_pass_window(true)

	if room_cooldown_timer > 0.0:
		room_cooldown_timer = maxf(0.0, room_cooldown_timer - delta)

	# Если дрон мёртв — считаем таймер респауна
	if is_dead:
		if respawn_timer > 0.0:
			respawn_timer = maxf(0.0, respawn_timer - delta)
			if respawn_timer <= 0.0:
				respawn()
		return

	# Нахождение в комнате ворот
	if in_goal_room:
		room_stay_timer += delta
	else:
		room_stay_timer = 0.0

	if GameRules.is_freeze_tag():
		update_hp_regen(delta)
