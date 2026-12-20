class_name BallController
extends CharacterBody3D

# ==============================================================================
# BallController — Контроллер мяча для FPV-футбола (ДОК v0.3 + ТЗ)
# Управляет физикой мяча, взятием, удержанием, отбором, передачей v0.3 и фиксацией голов.
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const BallRescueSystem = preload("res://game/ball/ball_rescue_system.gd")
const AntiBusTracker = preload("res://game/anti_bus_tracker.gd")
const CustomMapIO = preload("res://scripts/maps/custom_map_io.gd")
const CombatVfxScript = preload("res://scripts/world/combat_vfx.gd")

signal ball_picked_up(carrier: Node)
signal ball_stolen(old_carrier: Node, new_carrier: Node)
signal ball_passed(old_carrier: Node, new_carrier: Node)
signal ball_dropped(pos: Vector3)
signal ball_reset(pos: Vector3)
signal goal_scored(scoring_team: String)
signal post_goal_teleport_due()
## ТЗ v12 E2: Единый сигнал последовательности гола для HUD
## payload = {scorer_name, scoring_team, conceding_team, blue, orange}
signal goal_sequence_changed(seq: int, remaining: float, payload: Dictionary)
signal anti_bus_state_changed(peer_id: int, state: Dictionary)

enum BallState {
	STATE_FREE,
	STATE_CARRIED,
	STATE_LOCKED,
	STATE_RESPAWNING
}

## ТЗ v12 E2: Конечный автомат последовательности гола
enum GoalSeq {
	NONE,      # Нет активной последовательности гола
	BANNER,    # Показывается баннер (3 с = GOAL_BANNER_SEC)
	SETUP,     # Мгновенная расстановка дронов (1 кадр)
	COUNTDOWN, REPLAY  # Отсчёт 5…1 перед возобновлением (5 с = GOAL_COUNTDOWN_SEC)
}

@export var ball_radius: float = GameRules.BALL_RADIUS  # 0.25 м (диаметр 0.50 м по v0.5)

var current_state: BallState = BallState.STATE_FREE
var carrier: Node = null
var carrier_team: String = ""
var carrier_peer_id: int = 0
var last_scorer_peer_id: int = 0

var hot_ball_timer: float = 0.0
## Устаревший таймер паузы — оставлен для совместимости с существующими тестами
var post_goal_timer: float = 0.0
var is_post_goal_pause: bool = false
var conceding_team_pending: String = ""
var _goal_scored_this_round: bool = false
var _net_sync_timer: float = 0.0
var _hot_ball_warned: bool = false  # Трекинг разосланных предупреждений
var _hot_ball_last_tick_sec: int = -1
var throw_lockout_timer: float = 0.0  # Локаут подбора после броска (0.35 с)
var _pocket_rescue_timer: float = 0.0
var _post_goal_teleport_sent: bool = false
var _sfx_prev_owner_pid: int = 0        # для сетевых звуков: кто владел мячом до события
var _last_countdown_sent: int = -1      # для рассылки отсчёта гола по секундам
var _pass_window_sent: bool = false     # открыто ли окно паса (то, что уже разослано)
var _pass_window_last_carrier: int = 0
var _net_target_pos: Vector3 = Vector3(0.0, 7.5, 0.0)
var _net_vel: Vector3 = Vector3.ZERO
var _net_prev_vel: Vector3 = Vector3.ZERO
var _net_bounce_sfx_msec: int = 0
var _net_snap_pos: Vector3 = Vector3(0.0, 7.5, 0.0)
var _net_snap_time: float = 0.0
var _net_pos_err: Vector3 = Vector3.ZERO
var _net_extrap_time: float = 0.0
const NET_BALL_CARRIED_KEEPALIVE_INTERVAL: float = 0.2
const NET_BALL_MAX_VEL: float = 80.0
var pass_pickup_cooldown: float = 0.0   # ТЗ v0.10 §4: кулдаун подбора после паса
var last_passer: Node = null
var last_passer_peer_id: int = 0
var throw_pickup_cooldown: float = 0.0  # 5 с кулдаун подбора выброшенного мяча
var last_thrower: Node = null
var last_thrower_peer_id: int = 0
var last_thrower_team: String = ""
var steal_protection_timer: float = 0.0 # 2 с кулдаун обратного отбора между врагами
var last_steal_victim: Node = null
var last_steal_victim_peer_id: int = 0
var knockout_pickup_cooldown: float = 0.0 # Кулдаун подбора после выбивания мяча
var last_knockout_victim: Node = null
var last_knockout_victim_peer_id: int = 0
var last_knockout_attacker: Node = null
var last_knockout_attacker_peer_id: int = 0
const PAIR_RADIUS: float = GameRules.BALL_PAIR_RADIUS
const PAIR_RETAKE_RADIUS: float = GameRules.BALL_PAIR_RETAKE_RADIUS
const PAIR_RETAKE_DELAY: float = GameRules.BALL_PAIR_RETAKE_DELAY
const PAIR_LOCK_SEC: float = GameRules.BALL_PAIR_LOCK_SEC
var _pair_to: Node = null
var _pair_from: Node = null
var _pair_t: float = 0.0
var _pair_lock: float = 0.0
const NET_BALL_SYNC_INTERVAL: float = GameRules.NET_BALL_SYNC_INTERVAL  # Синхронизация мяча 30 раз в секунду
const ANTI_BUS_TICK_INTERVAL: float = 0.05  # Расчёт Анти-автобуса 20 Гц
var _rescue_system: BallRescueSystem = null
var anti_bus: AntiBusTracker = AntiBusTracker.new()
var _ab_acc: float = 0.0
var _ab_drones_info_buf: Array[Dictionary] = []
var _ab_drone_by_id_buf: Dictionary = {}
var _ab_entry_pool: Array[Dictionary] = []
var _anti_bus_last_sent: Dictionary = {}
var _anti_bus_sync_acc: Dictionary = {}
var _ts_cache: Node = null
var _drones_cache: Array[Node] = []
var _drones_dirty: bool = true
var _drones_hooked: bool = false

## ТЗ v12 E2: Переменные конечного автомата гола
var _goal_seq: int = GoalSeq.NONE
var _goal_seq_timer: float = 0.0
var _goal_seq_payload: Dictionary = {}
var _goal_seq_setup_done: bool = false
var _replay_skip: bool = false

# Визуальные ссылки
@onready var visual_mesh: MeshInstance3D = $MeshInstance3D if has_node("MeshInstance3D") else null
@onready var omni_light: OmniLight3D = $OmniLight3D if has_node("OmniLight3D") else null

# Координаты центра поля и ворот
var arena_center: Vector3 = Vector3(0.0, 7.5, 0.0)
var goal_blue_z: float = -50.0
var goal_orange_z: float = 50.0

func _ready() -> void:
	_rescue_system = BallRescueSystem.new()
	collision_layer = 4
	collision_mask = 1  # Коллизия со стенами/полом
	_setup_visuals()
	var ball_mi := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if ball_mi != null:
		ball_mi.layers = 4
	_apply_ball_look()
	arena_center = _get_arena_ball_spawn("start")
	spawn_at(arena_center)

	var net = _get_network_manager()
	if net:
		if not net.ball_state_synced.is_connected(_on_ball_state_synced):
			net.ball_state_synced.connect(_on_ball_state_synced)
		if not net.goal_scored_received.is_connected(_on_net_goal_scored_received):
			net.goal_scored_received.connect(_on_net_goal_scored_received)
		if net.has_signal("ball_owner_changed"):
			if not net.ball_owner_changed.is_connected(_on_net_ball_owner_changed):
				net.ball_owner_changed.connect(_on_net_ball_owner_changed)

func _setup_visuals() -> void:
	if not visual_mesh:
		visual_mesh = MeshInstance3D.new()
		visual_mesh.name = "MeshInstance3D"
		var sphere = SphereMesh.new()
		sphere.radius = ball_radius
		sphere.height = ball_radius * 2.0
		visual_mesh.mesh = sphere

		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.95, 0.2) # Яркий желто-неоновый
		mat.emission_enabled = false
		mat.roughness = 0.2
		mat.metallic = 0.5

		var xray_shader = load("res://shaders/ball_xray.gdshader")
		if xray_shader:
			var xray_mat = ShaderMaterial.new()
			xray_mat.shader = xray_shader
			mat.next_pass = xray_mat

		visual_mesh.material_override = mat
		add_child(visual_mesh)

	if not omni_light:
		omni_light = OmniLight3D.new()
		omni_light.name = "OmniLight3D"
		omni_light.visible = false
		omni_light.light_color = Color(1.0, 0.9, 0.25)
		omni_light.light_energy = 0.0
		omni_light.omni_range = 8.0
		add_child(omni_light)

func _apply_ball_look() -> void:
	if visual_mesh:
		var sh = load("res://shaders/soccer_ball.gdshader")
		if sh:
			var bm := ShaderMaterial.new()
			bm.shader = sh
			bm.set_shader_parameter("glow_strength", 0.0)
			var xs = load("res://shaders/ball_xray.gdshader")
			if xs:
				var xm := ShaderMaterial.new()
				xm.shader = xs
				xm.set_shader_parameter("outline_color", Color(1.0, 0.92, 0.15, 0.95))
				bm.next_pass = xm
			visual_mesh.material_override = bm
	if omni_light:
		omni_light.visible = false
		omni_light.light_energy = 0.0

func set_locked(locked: bool) -> void:
	if locked:
		if current_state != BallState.STATE_CARRIED:
			current_state = BallState.STATE_LOCKED
		collision_layer = 0
	else:
		if current_state == BallState.STATE_LOCKED:
			current_state = BallState.STATE_FREE
		collision_layer = 4
	_broadcast_ball_net_state()

func _physics_process(delta: float) -> void:
	if visual_mesh and visual_mesh.visible:
		visual_mesh.rotate(Vector3(0.3, 1.0, 0.2).normalized(), delta * 2.0)
	if _is_ball_authority():
		_sync_pass_window()
		if GameRules.has_ball_and_goals():
			_ab_acc += delta
			if _ab_acc >= ANTI_BUS_TICK_INTERVAL:
				var ab_dt: float = _ab_acc
				_ab_acc = 0.0
				_tick_anti_bus(ab_dt)
	# ТЗ v12 E2: Тик конечного автомата последовательности гола
	if _goal_seq != GoalSeq.NONE:
		_tick_goal_seq(delta)
		# Продолжить только для позиционирования мяча/сети
		if _goal_seq != GoalSeq.NONE:
			# Хост периодически рассылает состояние мяча клиентам
			_net_sync_timer += delta
			if _net_sync_timer >= NET_BALL_SYNC_INTERVAL:
				_net_sync_timer = 0.0
				_broadcast_ball_net_state()
			return

	# Для клиентов физику не рассчитываем — только интерполяция к целевой позиции от хоста
	if not _is_ball_authority():
		if current_state == BallState.STATE_FREE:
			if visual_mesh and not visual_mesh.visible:
				visual_mesh.visible = true
			if _net_extrap_time < 0.10 and _net_vel.length_squared() > 0.0001:
				var extrap_dt: float = minf(delta, 0.10 - _net_extrap_time)
				_net_target_pos += _net_vel * extrap_dt
			_net_extrap_time += delta
			if _net_pos_err.length_squared() > 225.0:
				_net_pos_err = Vector3.ZERO
			else:
				_net_pos_err *= exp(-19.0 * delta)
				if _net_pos_err.length_squared() < 1e-6:
					_net_pos_err = Vector3.ZERO
			var next_pos: Vector3 = _net_target_pos + _net_pos_err
			var step_vec: Vector3 = next_pos - global_position
			if step_vec.length_squared() > 0.0001 and test_move(global_transform, step_vec):
				_play_client_ball_bounce(next_pos, _net_vel.length())
			global_position = next_pos
		elif current_state == BallState.STATE_CARRIED:
			_net_pos_err = Vector3.ZERO
			if is_instance_valid(carrier):
				global_position = carrier.global_position + Vector3(0.0, -0.15, 0.0)
			else:
				global_position = _net_target_pos
		return

	match current_state:
		BallState.STATE_FREE:
			_process_free_state(delta)
		BallState.STATE_CARRIED:
			_process_carried_state(delta)
		BallState.STATE_LOCKED:
			pass
		BallState.STATE_RESPAWNING:
			pass

	# Хост периодически рассылает состояние мяча клиентам (5 Гц keepalive при переноске, иначе 30 Гц)
	_net_sync_timer += delta
	var sync_interval: float = NET_BALL_CARRIED_KEEPALIVE_INTERVAL if current_state == BallState.STATE_CARRIED else NET_BALL_SYNC_INTERVAL
	if _net_sync_timer >= sync_interval:
		_net_sync_timer = 0.0
		_broadcast_ball_net_state()

func _enforce_open_bounds_containment() -> void:
	if not is_inside_tree() or not GameRules.has_ball_and_goals():
		return
	if CustomMapIO.active_world_mode != CustomMapIO.WORLD_MODE_OPEN or not CustomMapIO.active_bounds_enabled:
		return
	if _is_in_any_pocket(global_position):
		return
	if not CustomMapIO.is_point_inside_bounds(global_position, ball_radius + 0.05):
		var clamped: Vector3 = CustomMapIO.clamp_point_inside_bounds(global_position, ball_radius + 0.12)
		var to_in: Vector3 = clamped - global_position
		if to_in.length_squared() > 1e-8:
			var in_n: Vector3 = to_in.normalized()
			if velocity.dot(in_n) < 2.5:
				var into_n: float = maxf(0.0, -velocity.dot(in_n))
				velocity = velocity.slide(in_n) * 0.92 + in_n * maxf(2.5, into_n * GameRules.BALL_RESTITUTION)
				if velocity.length() > GameRules.BALL_MAX_SPEED:
					velocity = velocity.normalized() * GameRules.BALL_MAX_SPEED
		global_position = clamped

## Обработка свободного мяча (v0.5: нулевая гравитация, экспоненциальное затухание, отскок от стен)
func _process_free_state(delta: float) -> void:
	if throw_lockout_timer > 0.0:
		throw_lockout_timer = maxf(0.0, throw_lockout_timer - delta)
	if pass_pickup_cooldown > 0.0:
		pass_pickup_cooldown = maxf(0.0, pass_pickup_cooldown - delta)
	if throw_pickup_cooldown > 0.0:
		throw_pickup_cooldown = maxf(0.0, throw_pickup_cooldown - delta)
	if knockout_pickup_cooldown > 0.0:
		knockout_pickup_cooldown = maxf(0.0, knockout_pickup_cooldown - delta)

	# Экспоненциальное затухание линейной скорости
	velocity *= exp(-GameRules.BALL_DRAG * delta)

	# Отскок от стен арены и плазменного барьера без гравитации
	var motion: Vector3 = velocity * delta
	var prev_pos: Vector3 = global_position
	for _bounce_i in range(2):
		if motion.length_squared() <= 1e-8:
			break
		var col = move_and_collide(motion)
		if col == null:
			break
		var hit_spd: float = velocity.length()
		var n: Vector3 = col.get_normal()
		var collider: Object = col.get_collider()
		if collider is Node and (collider as Node).is_in_group("plasma_wall"):
			var into_n: float = maxf(0.0, -velocity.dot(n))
			velocity = velocity.slide(n) * 0.92 + n * maxf(2.5, into_n * GameRules.BALL_RESTITUTION)
		else:
			velocity = velocity.bounce(n) * GameRules.BALL_RESTITUTION
		if velocity.length() > GameRules.BALL_MAX_SPEED:
			velocity = velocity.normalized() * GameRules.BALL_MAX_SPEED
		var sfx = get_node_or_null("/root/SfxService")
		if sfx and sfx.has_method("play_ball_bounce"):
			sfx.play_ball_bounce(col.get_position(), hit_spd)
		var rem_len: float = col.get_remainder().length()
		if rem_len > 1e-4 and velocity.length_squared() > 1e-4:
			motion = velocity.normalized() * (rem_len * GameRules.BALL_RESTITUTION)
		else:
			break
	_enforce_open_bounds_containment()

	_check_free_ball_goal(prev_pos, global_position)
	if _goal_scored_this_round:
		return

	# Спасение мяча, застрявшего в кармане (ТЗ v0.7 P5)
	if _is_ball_authority():
		if _is_in_any_pocket(global_position):
			_pocket_rescue_timer += delta
			if _pocket_rescue_timer >= GameRules.BALL_POCKET_RESCUE_SEC:
				_pocket_rescue_timer = 0.0
				var sfx_tp = get_node_or_null("/root/SfxService")
				if sfx_tp and sfx_tp.has_method("play_teleport_whoosh"):
					sfx_tp.play_teleport_whoosh(global_position, false)
				spawn_at(arena_center)
				velocity = Vector3.ZERO
				_broadcast_ball_net_state()
		else:
			_pocket_rescue_timer = 0.0

	# Страховка от застревания мяча
	if _is_ball_authority():
		_update_stuck_watch(delta)

	# Проверка подбора ближайшим дроном (GameRules.PICKUP_RADIUS = 1.50 м)
	var candidate = _find_pickup_candidate(GameRules.PICKUP_RADIUS)
	if candidate:
		pickup(candidate)

## Обработка удерживаемого мяча
func _process_carried_state(delta: float) -> void:
	if not is_instance_valid(carrier):
		drop_at(global_position)
		return

	# Проверка гибели носителя
	var is_dead = carrier.get("is_dead") if "is_dead" in carrier else false
	var hp = carrier.get("current_hp") if "current_hp" in carrier else 100.0
	if is_dead or hp <= 0.0:
		var drop_pos = carrier.global_position if carrier.is_inside_tree() else global_position
		drop_at(drop_pos)
		return

	if _pair_lock > 0.0:
		_pair_lock = maxf(0.0, _pair_lock - delta)
	if steal_protection_timer > 0.0:
		steal_protection_timer = maxf(0.0, steal_protection_timer - delta)
	if _pair_to != null:
		_pair_t -= delta
		if _pair_t <= 0.0:
			var pt: Node = _pair_to
			var pf: Node = _pair_from
			_pair_to = null
			_pair_from = null
			if is_instance_valid(pt) and pt.is_inside_tree() and carrier == pf and _can_steal(pt) and _get_drone_team(pt) != carrier_team and carrier.global_position.distance_to(pt.global_position) <= PAIR_RETAKE_RADIUS and steal_protection_timer <= 0.0:
				_pair_lock = PAIR_LOCK_SEC
				steal(pt)
				return
	# Позиция мяча следует за дроном (чуть под ним)
	if carrier.is_inside_tree():
		global_position = carrier.global_position + Vector3(0.0, -0.15, 0.0)

	var p_state = _get_player_state(carrier)
	if p_state:
		# Обновление таймера удержания у игрока
		p_state.update_ball_possession(delta)

		# 1. Горячий мяч (BALL_WARNING_TIME=7.0, BALL_HOLD_TIME=10.0)
		var hot_warn = GameRules.BALL_WARNING_TIME
		var hot_drop = GameRules.BALL_HOLD_TIME

		# Предупреждение при пересечении порога (7 сек)
		if p_state.hot_ball_timer >= hot_warn and not _hot_ball_warned:
			_hot_ball_warned = true
			_hot_ball_last_tick_sec = int(floor(p_state.hot_ball_timer))
			_log_match(2, "hot_ball_warning", {"carrier_id": carrier_peer_id, "timer": snappedf(p_state.hot_ball_timer, 0.1)})
			_broadcast_hot_ball_warning(carrier_peer_id, true)
			var sfx = get_node_or_null("/root/SfxService")
			if sfx and sfx.has_method("play_ball_warning"):
				sfx.play_ball_warning()

		if _hot_ball_warned and p_state.hot_ball_timer < hot_drop:
			var cur_hot_sec: int = int(floor(p_state.hot_ball_timer))
			if cur_hot_sec > _hot_ball_last_tick_sec:
				_hot_ball_last_tick_sec = cur_hot_sec
				var nm_ht := _get_network_manager()
				var is_local_carrier: bool = (carrier_peer_id == 1) if (nm_ht == null or not nm_ht.is_network_active) else (carrier_peer_id == nm_ht.my_peer_id)
				if is_local_carrier:
					var sfx_ht := get_node_or_null("/root/SfxService")
					if sfx_ht and sfx_ht.has_method("play_countdown_tick"):
						var step_idx: int = maxi(1, cur_hot_sec - int(floor(hot_warn)))
						sfx_ht.play_countdown_tick(1.0 + float(step_idx) * 0.12)

		if p_state.hot_ball_timer >= hot_drop:
			# Принудительный сброс мяча
			_log_match(2, "hot_ball_drop", {"carrier_id": carrier_peer_id, "exploding": GameRules.exploding_ball_enabled})
			_broadcast_hot_ball_warning(carrier_peer_id, false)
			_hot_ball_warned = false
			_hot_ball_last_tick_sec = -1
			var victim = carrier
			var drop_pos = victim.global_position if is_instance_valid(victim) else global_position
			p_state.lose_ball()
			p_state.hot_ball_cooldown = GameRules.HOT_BALL_PICKUP_COOLDOWN
			drop_at(drop_pos)
			var sfx_drop = get_node_or_null("/root/SfxService")
			if sfx_drop and sfx_drop.has_method("play_ball_dropped"):
				sfx_drop.play_ball_dropped()

			# Механика взрывающегося мяча (Пункт 4)
			if GameRules.exploding_ball_enabled:
				if is_instance_valid(victim) and victim.has_method("die"):
					victim.die()
				var nm_exp = _get_network_manager()
				if nm_exp and nm_exp.is_network_active and nm_exp.is_host:
					if nm_exp.has_method("broadcast_exploding_ball_kill"):
						nm_exp.broadcast_exploding_ball_kill(carrier_peer_id)
			return

		# 2. Передача партнеру v0.3 (сохранена для совместимости)
		var mode_cfg = GameRules.get_mode_cfg()
		var pass_enabled = mode_cfg.get("pass_enabled", false)
		if pass_enabled and p_state.pass_window_active:
			_process_passing_v3(delta, p_state)

		# 3. Отбор касанием противника (ДОК §8, §15)
		if p_state.ball_protection_timer <= 0.0 and current_state == BallState.STATE_CARRIED:
			var stealer = _find_closest_opponent(carrier_team, GameRules.get_player_touch_radius())
			if stealer and _can_steal(stealer):
				steal(stealer)
				return

		# 4. Проверка взятия ворот (полный влёт в комнату за кольцом)
		if current_state == BallState.STATE_CARRIED:
			_check_goal_condition()

## Логика передачи мяча (ТЗ v0.3: кнопка плюс касание)
func _process_passing_v3(_delta: float, carrier_p_state: PlayerState) -> void:
	if not carrier_p_state.pass_window_active:
		return

	# Приоритет соперника (ТЗ D6.5): если соперник касается и защита закончилась
	if carrier_p_state.ball_protection_timer <= 0.0:
		var stealer = _find_closest_opponent(carrier_team, GameRules.get_player_touch_radius())
		if stealer and _can_steal(stealer):
			carrier_p_state.close_pass_window(false)
			steal(stealer)
			return

	# Поиск союзника в радиусе касания
	var teammate = _find_closest_teammate(carrier_team, GameRules.PASS_CONTACT_RADIUS)
	if teammate:
		var tm_p_state = _get_player_state(teammate)
		var is_dead = teammate.get("is_dead") if "is_dead" in teammate else false
		if tm_p_state and tm_p_state.pass_retake_cooldown <= 0.0 and not is_dead:
			pass_to(teammate)

func _log_match(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = get_node_or_null("/root/GameLog") if is_inside_tree() else null
	if gl != null:
		gl.log_event(&"MATCH", lvl, evt, data)

## Бросок мяча по направлению взгляда дрона (v0.5)
func throw_ball(direction: Vector3, thrower_velocity: Vector3 = Vector3.ZERO) -> void:
	if current_state != BallState.STATE_CARRIED or not is_instance_valid(carrier):
		return

	var throw_dir = direction.normalized() if direction.length_squared() > 0.001 else -carrier.global_transform.basis.z
	var impulse = throw_dir * GameRules.THROW_SPEED + thrower_velocity * GameRules.BALL_THROW_VEL_INHERIT
	if impulse.length() > GameRules.BALL_MAX_SPEED:
		impulse = impulse.normalized() * GameRules.BALL_MAX_SPEED

	var old_carrier = carrier
	last_thrower = old_carrier
	last_thrower_peer_id = _get_drone_peer_id(old_carrier)
	last_thrower_team = _get_drone_team(old_carrier)
	throw_pickup_cooldown = GameRules.THROW_PICKUP_COOLDOWN_SEC

	var p_state = _get_player_state(old_carrier)
	if p_state:
		p_state.lose_ball()
		p_state.throw_pickup_cooldown = GameRules.THROW_PICKUP_COOLDOWN_SEC
	if old_carrier and old_carrier.has_method("set_has_ball"):
		old_carrier.set_has_ball(false)

	carrier = null
	carrier_team = ""
	carrier_peer_id = 0
	current_state = BallState.STATE_FREE
	global_position = old_carrier.global_position
	move_and_collide(throw_dir * GameRules.BALL_RELEASE_OFFSET)
	velocity = impulse
	_enforce_open_bounds_containment()
	throw_lockout_timer = GameRules.BALL_THROW_LOCKOUT
	if visual_mesh:
		visual_mesh.visible = true

	if _is_local_player(old_carrier):
		_play_solo_sfx("play_ball_throw")
	elif not _is_net():
		var sfx = get_node_or_null("/root/SfxService")
		if sfx and sfx.has_method("play_pass_send"):
			sfx.play_pass_send(global_position, false)

	_log_match(1, "ball_throw", {"thrower_id": last_thrower_peer_id, "speed": snappedf(impulse.length(), 0.1)})
	ball_dropped.emit(global_position)
	_broadcast_ball_net_state()
	_notify_owner_changed(0, "throw", global_position)

## Взятие мяча
func pickup(new_carrier: Node) -> void:
	if current_state != BallState.STATE_FREE or is_post_goal_pause:
		return
	carrier = new_carrier
	current_state = BallState.STATE_CARRIED
	carrier_team = _get_drone_team(carrier)
	carrier_peer_id = _get_drone_peer_id(carrier)

	last_thrower = null
	last_thrower_peer_id = 0
	last_thrower_team = ""
	throw_pickup_cooldown = 0.0
	last_steal_victim = null
	last_steal_victim_peer_id = 0
	steal_protection_timer = 0.0
	last_knockout_victim = null
	last_knockout_victim_peer_id = 0
	last_knockout_attacker = null
	last_knockout_attacker_peer_id = 0
	knockout_pickup_cooldown = 0.0

	var p_state = _get_player_state(carrier)
	if p_state:
		p_state.receive_ball()
	# ТЗ v12 §4: синхронизируем has_ball у прокси/дрона
	if carrier and carrier.has_method("set_has_ball"):
		carrier.set_has_ball(true)
	_hot_ball_warned = false

	# Скрыть 3D сферу пока мяч у дрона (на дроне активируется аура/силуэт X-Ray)
	if visual_mesh:
		visual_mesh.visible = false

	if _is_local_player(carrier):
		_play_solo_sfx("play_ball_pickup")
	elif not _is_net():
		var sfx = get_node_or_null("/root/SfxService")
		if sfx and sfx.has_method("play_pass_receive"):
			sfx.play_pass_receive(global_position, false)

	_log_match(1, "ball_pickup", {"peer_id": carrier_peer_id, "team": carrier_team})
	ball_picked_up.emit(carrier)
	_broadcast_ball_net_state()
	_notify_owner_changed(carrier_peer_id, "pickup", global_position)

## Отбор мяча противником
func steal(new_carrier: Node) -> void:
	var old_carrier = carrier
	last_steal_victim = old_carrier
	last_steal_victim_peer_id = _get_drone_peer_id(old_carrier)
	steal_protection_timer = GameRules.STEAL_COOLDOWN

	last_thrower = null
	last_thrower_peer_id = 0
	last_thrower_team = ""
	throw_pickup_cooldown = 0.0

	var old_p_state = _get_player_state(old_carrier)
	if old_p_state:
		old_p_state.lose_ball()
		old_p_state.steal_cooldown = GameRules.STEAL_COOLDOWN
	# ТЗ v12 §4: синхронизируем has_ball у бывшего носителя
	if old_carrier and old_carrier.has_method("set_has_ball"):
		old_carrier.set_has_ball(false)

	if GameRules.knockout_ball_enabled:
		var drop_pos: Vector3 = old_carrier.global_position if (is_instance_valid(old_carrier) and old_carrier.is_inside_tree()) else (global_position if is_inside_tree() else position)
		var att_vel: Vector3 = _get_drone_velocity(new_carrier)
		var push_dir: Vector3 = Vector3.ZERO
		if is_instance_valid(old_carrier) and is_instance_valid(new_carrier):
			var p_old: Vector3 = old_carrier.global_position if old_carrier.is_inside_tree() else old_carrier.position
			var p_new: Vector3 = new_carrier.global_position if new_carrier.is_inside_tree() else new_carrier.position
			push_dir = p_old - p_new
		if push_dir.length_squared() > 0.0001:
			push_dir = push_dir.normalized()
		if att_vel.length() > 1.5:
			var vel_dir: Vector3 = att_vel.normalized()
			push_dir = (vel_dir * GameRules.BALL_KNOCKOUT_VEL_WEIGHT + push_dir * GameRules.BALL_KNOCKOUT_PUSH_WEIGHT).normalized() if push_dir.length_squared() > 0.0001 else vel_dir
		if push_dir.length_squared() < 0.0001:
			push_dir = Vector3(0.0, 1.0, 0.0)
		elif absf(push_dir.y) < 0.15:
			push_dir = (push_dir + Vector3(0.0, 0.2, 0.0)).normalized()

		var knock_spd: float = clampf(att_vel.length() * GameRules.BALL_KNOCKOUT_VEL_MULT + GameRules.BALL_KNOCKOUT_SPEED_BASE, GameRules.BALL_KNOCKOUT_SPEED_MIN, GameRules.BALL_KNOCKOUT_SPEED_MAX)
		var new_p_state_kn = _get_player_state(new_carrier)
		if new_p_state_kn:
			new_p_state_kn.stat_steals += 1

		last_knockout_victim = old_carrier
		last_knockout_victim_peer_id = _get_drone_peer_id(old_carrier)
		last_knockout_attacker = new_carrier
		last_knockout_attacker_peer_id = _get_drone_peer_id(new_carrier)
		knockout_pickup_cooldown = GameRules.KNOCKOUT_PICKUP_COOLDOWN

		carrier = null
		carrier_team = ""
		carrier_peer_id = 0
		current_state = BallState.STATE_FREE
		if is_inside_tree():
			global_position = drop_pos
			move_and_collide(push_dir * GameRules.BALL_RELEASE_OFFSET)
		else:
			position = drop_pos
		velocity = push_dir * knock_spd
		_enforce_open_bounds_containment()
		throw_lockout_timer = GameRules.BALL_THROW_LOCKOUT
		if visual_mesh:
			visual_mesh.visible = true

		var out_pos: Vector3 = global_position if is_inside_tree() else position
		if not _is_net():
			_spawn_knockout_smoke_vfx(out_pos, push_dir)
			var sfx_kn = get_node_or_null("/root/SfxService")
			if sfx_kn and sfx_kn.has_method("play_ball_knockout_pop"):
				var is_local_kn: bool = _is_local_player(new_carrier) or _is_local_player(old_carrier)
				sfx_kn.play_ball_knockout_pop(out_pos, is_local_kn)
		_log_match(1, "ball_steal", {"victim_id": last_steal_victim_peer_id, "stealer_id": _get_drone_peer_id(new_carrier), "knockout": true})
		ball_stolen.emit(old_carrier, new_carrier)
		ball_dropped.emit(out_pos)
		if old_carrier and old_carrier.has_method("notify_ball_stolen"):
			old_carrier.notify_ball_stolen()
		_broadcast_ball_net_state()
		_notify_owner_changed(0, "steal", out_pos)
		return

	carrier = new_carrier
	carrier_team = _get_drone_team(carrier)
	carrier_peer_id = _get_drone_peer_id(carrier)

	var new_p_state = _get_player_state(carrier)
	if new_p_state:
		new_p_state.receive_ball()
		new_p_state.ball_protection_timer = GameRules.STEAL_COOLDOWN
		new_p_state.stat_steals += 1
	# ТЗ v12 §4: синхронизируем has_ball у нового носителя
	if carrier and carrier.has_method("set_has_ball"):
		carrier.set_has_ball(true)

	if visual_mesh:
		visual_mesh.visible = false

	if _is_local_player(carrier):
		_play_solo_sfx("play_ball_steal")
	elif _is_local_player(old_carrier):
		_play_solo_sfx("play_ball_lost")
	elif not _is_net():
		var sfx = get_node_or_null("/root/SfxService")
		if sfx and sfx.has_method("play_sfx_3d"):
			sfx.play_sfx_3d("ball_steal", global_position)

	_log_match(1, "ball_steal", {"victim_id": last_steal_victim_peer_id, "stealer_id": carrier_peer_id, "knockout": false})
	ball_stolen.emit(old_carrier, carrier)
	if old_carrier and old_carrier.has_method("notify_ball_stolen"):
		old_carrier.notify_ball_stolen()
	_broadcast_ball_net_state()
	_notify_owner_changed(carrier_peer_id, "steal", global_position)
	_pair_try_schedule(old_carrier, carrier)

func _pair_try_schedule(victim: Node, stealer: Node) -> void:
	_pair_to = null
	_pair_from = null
	if _pair_lock > 0.0 or not is_instance_valid(victim) or not is_instance_valid(stealer):
		return
	var vteam: String = _get_drone_team(victim)
	var best: Node = null
	var best_d: float = PAIR_RADIUS
	for d in _get_all_drones():
		if not is_instance_valid(d) or not d.is_inside_tree() or d == victim or d == stealer:
			continue
		if _get_drone_team(d) != vteam or not _can_steal(d):
			continue
		var dd: float = d.global_position.distance_to(victim.global_position)
		if dd <= best_d:
			best_d = dd
			best = d
	if best != null:
		_pair_to = best
		_pair_from = stealer
		_pair_t = PAIR_RETAKE_DELAY

## Передача мяча союзнику (ТЗ v0.3)
func pass_to(receiver: Node) -> void:
	last_thrower = null
	last_thrower_peer_id = 0
	last_thrower_team = ""
	throw_pickup_cooldown = 0.0
	last_steal_victim = null
	last_steal_victim_peer_id = 0
	steal_protection_timer = 0.0
	last_knockout_victim = null
	last_knockout_victim_peer_id = 0
	last_knockout_attacker = null
	last_knockout_attacker_peer_id = 0
	knockout_pickup_cooldown = 0.0

	var old_carrier = carrier
	var old_p_state = _get_player_state(old_carrier)
	if old_p_state:
		old_p_state.lose_ball()
		old_p_state.pass_retake_cooldown = GameRules.PASS_RETAKE_COOLDOWN
		old_p_state.pass_pickup_cooldown = GameRules.PASS_PICKUP_COOLDOWN_SEC
		old_p_state.stat_passes += 1

	last_passer = old_carrier
	last_passer_peer_id = _get_drone_peer_id(old_carrier)
	pass_pickup_cooldown = GameRules.PASS_PICKUP_COOLDOWN_SEC

	if old_carrier and old_carrier.has_method("set_has_ball"):
		old_carrier.set_has_ball(false)

	carrier = receiver
	carrier_team = _get_drone_team(carrier)
	carrier_peer_id = _get_drone_peer_id(carrier)

	var new_p_state = _get_player_state(carrier)
	if new_p_state:
		new_p_state.receive_ball()
	if carrier and carrier.has_method("set_has_ball"):
		carrier.set_has_ball(true)
	_hot_ball_warned = false

	if visual_mesh:
		visual_mesh.visible = false

	if _is_local_player(carrier):
		_play_solo_sfx("play_ball_pickup")
	elif _is_local_player(old_carrier):
		_play_solo_sfx("play_ball_throw")
	elif not _is_net():
		var sfx = get_node_or_null("/root/SfxService")
		if sfx and sfx.has_method("play_pass_receive"):
			sfx.play_pass_receive(global_position, false)

	_log_match(1, "ball_pass", {"from_id": last_passer_peer_id, "to_id": carrier_peer_id, "team": carrier_team})
	ball_passed.emit(old_carrier, carrier)
	_broadcast_ball_net_state()
	_notify_owner_changed(carrier_peer_id, "pass", global_position)

## Сброс мяча в пространстве
func drop_at(pos: Vector3) -> void:
	var old_carrier = carrier
	if old_carrier:
		var p_state = _get_player_state(old_carrier)
		if p_state:
			p_state.lose_ball()
		# ТЗ v12 §4: синхронизируем has_ball у бывшего носителя
		if old_carrier.has_method("set_has_ball"):
			old_carrier.set_has_ball(false)

	carrier = null
	carrier_team = ""
	carrier_peer_id = 0
	current_state = BallState.STATE_FREE
	global_position = pos
	move_and_collide(Vector3(0.0, 0.2, 0.0))
	velocity = Vector3.ZERO
	_enforce_open_bounds_containment()
	if visual_mesh:
		visual_mesh.visible = true

	if _is_local_player(old_carrier):
		_play_solo_sfx("play_ball_lost")
	elif old_carrier != null and not _is_net():
		var sfx = get_node_or_null("/root/SfxService")
		if sfx and sfx.has_method("play_sfx_3d"):
			sfx.play_sfx_3d("ball_dropped", pos)

	_log_match(1, "ball_drop", {"prev_id": _get_drone_peer_id(old_carrier) if old_carrier else 0, "pos": pos})
	ball_dropped.emit(global_position)
	_broadcast_ball_net_state()
	_notify_owner_changed(0, "drop", pos)

## Спавн в точке
func spawn_at(pos: Vector3) -> void:
	carrier = null
	carrier_team = ""
	carrier_peer_id = 0
	current_state = BallState.STATE_FREE
	_goal_scored_this_round = false
	_ab_acc = 0.0
	last_thrower = null
	last_thrower_peer_id = 0
	last_thrower_team = ""
	throw_pickup_cooldown = 0.0
	knockout_pickup_cooldown = 0.0
	last_knockout_victim = null
	last_knockout_victim_peer_id = 0
	last_knockout_attacker = null
	last_knockout_attacker_peer_id = 0
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	velocity = Vector3.ZERO
	if visual_mesh:
		visual_mesh.visible = true
	_log_match(0, "ball_spawn", {"pos": pos})
	ball_reset.emit(global_position if is_inside_tree() else position)

func _has_clear_goal_entry(pos: Vector3, goal_team: String) -> bool:
	var t: String = goal_team.to_lower()
	if GameRules.active_goal_transforms.has(t):
		var xf: Transform3D = GameRules.active_goal_transforms[t]
		var entry_pt: Vector3 = xf * Vector3(0.0, 0.0, -0.55)
		return _has_clear_line_of_sight(entry_pt, pos)
	return true

func _did_ball_enter_goal_ring(prev_pos: Vector3, cur_pos: Vector3, goal_team: String) -> bool:
	var gt: String = goal_team.to_lower()
	if GameRules.active_goal_transforms.has(gt):
		var xf: Transform3D = GameRules.active_goal_transforms[gt]
		var xf_inv: Transform3D = xf.affine_inverse()
		var lp0: Vector3 = xf_inv * prev_pos
		var lp1: Vector3 = xf_inv * cur_pos
		var max_r: float = maxf(0.05, GameRules.RING_DIAMETER * 0.5 - GameRules.BALL_RADIUS)
		var max_r_sq: float = max_r * max_r
		if lp0.z <= 0.0 and lp1.z > 0.0:
			var dz: float = lp1.z - lp0.z
			var t_hit: float = clampf((0.0 - lp0.z) / maxf(dz, 0.0001), 0.0, 1.0)
			var hit_local: Vector3 = lp0.lerp(lp1, t_hit)
			if (hit_local.x * hit_local.x + hit_local.y * hit_local.y) <= max_r_sq:
				if not is_inside_tree() or _has_clear_line_of_sight(prev_pos, cur_pos):
					return true
		var s: Vector3 = GameRules.active_goal_pocket_size
		if lp1.z >= 0.0 and lp1.z <= (s.z - 0.05) and (lp1.x * lp1.x + lp1.y * lp1.y) <= max_r_sq:
			if not is_inside_tree() or _has_clear_goal_entry(cur_pos, gt):
				return true
		return false
	return GameRules.is_goal_scored(cur_pos, gt)

func _check_free_ball_goal(prev_pos: Vector3, cur_pos: Vector3) -> void:
	if _goal_scored_this_round or is_post_goal_pause:
		return
	if not _is_ball_authority():
		return
	if not GameRules.is_throw_goal_allowed():
		return
	if last_thrower == null and last_thrower_peer_id == 0 and last_thrower_team.is_empty():
		return
	var nm = _get_network_manager()
	if nm and nm.is_network_active:
		var cur_ph = GameRules.current_phase
		var is_playing = (cur_ph == GameRules.MatchPhase.PLAYING or cur_ph == GameRules.MatchPhase.OVERTIME)
		var ts = get_node_or_null("/root/TeamScoreManager")
		if ts and ts.is_match_active:
			is_playing = true
		if not is_playing:
			return
	for goal_team in ["blue", "orange"]:
		if _did_ball_enter_goal_ring(prev_pos, cur_pos, goal_team):
			var scoring_team: String = "orange" if goal_team == "blue" else "blue"
			_trigger_goal(scoring_team, true, last_thrower_peer_id, last_thrower)
			return

## Проверка взятия ворот (вход в чужую комнату за кольцом, ТЗ C2)
func _check_goal_condition() -> void:
	if not carrier or _goal_scored_this_round or is_post_goal_pause:
		return

	if not _is_ball_authority():
		return

	if not GameRules.is_drone_goal_allowed():
		return

	var is_dead = carrier.get("is_dead") if "is_dead" in carrier else false
	if is_dead:
		return

	# Фаза матча: в сети только PLAYING или OVERTIME, в соло всегда разрешено
	var nm = _get_network_manager()
	if nm and nm.is_network_active:
		var cur_ph = GameRules.current_phase
		var is_playing = (cur_ph == GameRules.MatchPhase.PLAYING or cur_ph == GameRules.MatchPhase.OVERTIME)
		var ts = get_node_or_null("/root/TeamScoreManager")
		if ts and ts.is_match_active:
			is_playing = true
		if not is_playing:
			return

	if not carrier.is_inside_tree():
		return
	var c_pos = carrier.global_position
	var scored_team = ""

	# Blue забивает в оранжевый карман (orange)
	# Orange забивает в синий карман (blue)
	if carrier_team == "blue" and GameRules.is_goal_scored(c_pos, "orange") and _has_clear_goal_entry(c_pos, "orange"):
		scored_team = "blue"
	elif carrier_team == "orange" and GameRules.is_goal_scored(c_pos, "blue") and _has_clear_goal_entry(c_pos, "blue"):
		scored_team = "orange"

	if not scored_team.is_empty():
		_trigger_goal(scored_team)

## ТЗ v12 E2: Тик конечного автомата последовательности гола
func _tick_goal_seq(delta: float) -> void:
	_goal_seq_timer -= delta

	match _goal_seq:
		GoalSeq.BANNER:
			# Каждый кадр эмитируем обновление для HUD
			goal_sequence_changed.emit(GoalSeq.BANNER, max(0.0, _goal_seq_timer), _goal_seq_payload)
			if _goal_seq_timer <= 0.0:
				# Переход BANNER → REPLAY
				_goal_seq = GoalSeq.REPLAY
				_goal_seq_timer = GameRules.REPLAY_MAX_SEC
				_replay_skip = false
				goal_sequence_changed.emit(GoalSeq.REPLAY, GameRules.REPLAY_MAX_SEC, _goal_seq_payload)
				_net_goal_seq(GoalSeq.REPLAY, GameRules.REPLAY_MAX_SEC, _goal_seq_payload)

		GoalSeq.REPLAY:
			if _replay_skip or _goal_seq_timer <= 0.0:
				_goal_seq = GoalSeq.SETUP
				_goal_seq_timer = 0.0
				_goal_seq_setup_done = false

		GoalSeq.SETUP:
			if not _goal_seq_setup_done:
				_goal_seq_setup_done = true
				# Телепортировать дронов на спавны (эмит сигнала для drone.gd)
				goal_sequence_changed.emit(GoalSeq.SETUP, 0.0, _goal_seq_payload)
				# Спавн мяча заблокированного у ворот пропустившей команды
				_spawn_post_goal_ball_locked()
				post_goal_teleport_due.emit()
				_net_goal_seq(GoalSeq.SETUP, 0.0, _goal_seq_payload)
				var nm_tp = _get_network_manager()
				if nm_tp and nm_tp.is_network_active and nm_tp.is_host:
					nm_tp.broadcast_post_goal_teleport()
				var is_net = _get_network_manager() != null and _get_network_manager().is_network_active
				if not is_net:
					_apply_post_goal_teleport()
				# Переход SETUP → COUNTDOWN
				_goal_seq = GoalSeq.COUNTDOWN
				_goal_seq_timer = GameRules.GOAL_COUNTDOWN_SEC

		GoalSeq.COUNTDOWN:
			# Каждый кадр эмитируем для HUD (показывает ceil(remaining))
			goal_sequence_changed.emit(GoalSeq.COUNTDOWN, max(0.0, _goal_seq_timer), _goal_seq_payload)
			_net_goal_seq(GoalSeq.COUNTDOWN, max(0.0, _goal_seq_timer), _goal_seq_payload)
			if _goal_seq_timer <= 0.0:
				# Завершение последовательности гола
				_finish_goal_sequence()

## Завершение последовательности гола: разблокировать мяч и возобновить таймер
func _finish_goal_sequence() -> void:
	_goal_seq = GoalSeq.NONE
	_goal_seq_timer = 0.0
	is_post_goal_pause = false
	post_goal_timer = 0.0
	_goal_scored_this_round = false
	# Разблокировать таймер матча
	var ts = get_node_or_null("/root/TeamScoreManager")
	if ts and "is_clock_paused" in ts:
		ts.is_clock_paused = false
	if current_state == BallState.STATE_LOCKED:
		current_state = BallState.STATE_FREE
	if visual_mesh:
		visual_mesh.visible = true
	var mm_gp = get_tree().root.find_child("MatchManager", true, false) if get_tree() else null
	if mm_gp and mm_gp.has_method("end_goal_pause"):
		mm_gp.end_goal_pause()
	# Уведомить всех об окончании последовательности
	_log_match(0, "goal_seq_finished", {})
	goal_sequence_changed.emit(GoalSeq.NONE, 0.0, {})
	_net_goal_seq(GoalSeq.NONE, 0.0, {})
	_broadcast_ball_net_state()

## Срабатывание гола (ТЗ v12 E2: использует GoalSeq автомат)
func _trigger_goal(scoring_team: String, is_throw_goal: bool = false, explicit_scorer_pid: int = -1, explicit_scorer_node: Node = null) -> void:
	if _goal_scored_this_round or is_post_goal_pause:
		return
	_goal_scored_this_round = true
	is_post_goal_pause = true

	var conceding_team = "orange" if scoring_team == "blue" else "blue"
	conceding_team_pending = conceding_team

	var scorer_node: Node = explicit_scorer_node if is_instance_valid(explicit_scorer_node) else carrier
	var scorer_pid: int = explicit_scorer_pid if explicit_scorer_pid >= 0 else carrier_peer_id
	if scorer_pid <= 0 and is_instance_valid(scorer_node):
		scorer_pid = _get_drone_peer_id(scorer_node)
	if not is_instance_valid(scorer_node) and scorer_pid > 0:
		scorer_node = _find_drone_by_peer_id(scorer_pid)

	last_scorer_peer_id = scorer_pid
	var scorer_team: String = _get_drone_team(scorer_node) if is_instance_valid(scorer_node) else (last_thrower_team if is_throw_goal else carrier_team)
	var p_state = _get_player_state(scorer_node)
	if p_state:
		if scorer_team == scoring_team:
			p_state.stat_goals += 1
		if not is_throw_goal:
			p_state.lose_ball()

	# Определить ник забившего
	var scorer_name := ""
	var nm = _get_network_manager()
	if nm and nm.is_network_active:
		if last_scorer_peer_id > 0 and nm.players.has(last_scorer_peer_id):
			var p_info = nm.players[last_scorer_peer_id]
			scorer_name = p_info.player_name if p_info is Resource else p_info.get("player_name", "")
	else:
		# Соло: ник забившего (бот или игрок)
		if is_instance_valid(scorer_node) and "player_name" in scorer_node:
			scorer_name = str(scorer_node.player_name)
		elif has_node("/root/SettingsService"):
			scorer_name = get_node("/root/SettingsService").player_name

	carrier = null
	carrier_team = ""
	carrier_peer_id = 0
	last_thrower = null
	last_thrower_peer_id = 0
	last_thrower_team = ""
	current_state = BallState.STATE_RESPAWNING
	if visual_mesh:
		visual_mesh.visible = false

	_log_match(1, "ball_goal_triggered", {"team": scoring_team, "scorer_id": last_scorer_peer_id, "scorer": scorer_name, "throw_goal": is_throw_goal})
	goal_scored.emit(scoring_team)
	_notify_owner_changed(0, "goal", global_position)

	_play_solo_sfx("play_goal")

	# Начислить очко
	var mm = get_tree().root.find_child("MatchManager", true, false) if get_tree() else null
	if mm and mm.has_method("on_goal_scored"):
		mm.on_goal_scored(scoring_team, last_scorer_peer_id)
	elif has_node("/root/TeamScoreManager"):
		var ts2 = get_node("/root/TeamScoreManager")
		ts2.add_goal(scoring_team)
		_broadcast_goal_event(scoring_team, ts2.blue_score, ts2.orange_score)

	# Заморозить игровой таймер
	var ts = get_node_or_null("/root/TeamScoreManager")
	if ts and "is_clock_paused" in ts:
		ts.is_clock_paused = true

	# Формируем payload для баннера
	var b_s = ts.blue_score if ts else -1
	var o_s = ts.orange_score if ts else -1
	_goal_seq_payload = {
		"scoring_team": scoring_team,
		"conceding_team": conceding_team,
		"scorer_name": scorer_name,
		"scorer_peer_id": last_scorer_peer_id,
		"follow_ball": is_throw_goal,
		"blue": b_s,
		"orange": o_s
	}

	# Запустить автомат: начинаем с BANNER
	_ab_acc = 0.0
	_goal_seq = GoalSeq.BANNER
	_goal_seq_timer = GameRules.GOAL_BANNER_SEC
	_goal_seq_setup_done = false
	# Устаревший таймер — для совместимости
	_post_goal_teleport_sent = false
	post_goal_timer = GameRules.GOAL_BANNER_SEC + GameRules.GOAL_COUNTDOWN_SEC + 0.1
	_last_countdown_sent = -1
	_net_goal_seq(GoalSeq.BANNER, GameRules.GOAL_BANNER_SEC, _goal_seq_payload)

func _get_arena_ball_spawn(type: String) -> Vector3:
	if get_parent() and get_parent().has_method("get_ball_spawn"):
		return get_parent().get_ball_spawn(type)
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		var cs = get_tree().current_scene
		if cs.has_method("get_ball_spawn"):
			return cs.get_ball_spawn(type)
		var arena = cs.find_child("TestArena", true, false)
		if arena and arena.has_method("get_ball_spawn"):
			return arena.get_ball_spawn(type)
	if type == "blue" or type == "orange":
		var offset_ratio = GameRules.POST_GOAL_BALL_OFFSET_RATIO # 0.25
		var target_z = (goal_blue_z if type == "blue" else goal_orange_z) * offset_ratio
		return Vector3(arena_center.x, arena_center.y, target_z)
	return Vector3(0.0, 7.5, 0.0)

## Спавн мяча со смещением на 25% ближе к проигравшим в заблокированном состоянии на время отсчёта (ТЗ v0.9 §5.2)
func _spawn_post_goal_ball_locked() -> void:
	var team_key = "blue" if conceding_team_pending == "blue" else "orange"
	var spawn_pos = _get_arena_ball_spawn(team_key)
	carrier = null
	carrier_team = ""
	carrier_peer_id = 0
	current_state = BallState.STATE_LOCKED
	if is_inside_tree():
		global_position = spawn_pos
	else:
		position = spawn_pos
	velocity = Vector3.ZERO
	if visual_mesh:
		visual_mesh.visible = true
	ball_reset.emit(spawn_pos)
	_broadcast_ball_net_state()

## Завершение паузы после гола: разблокировка мяча для игры (ТЗ v0.9 §5.2)
func _finish_post_goal_pause() -> void:
	is_post_goal_pause = false
	_goal_scored_this_round = false
	if current_state != BallState.STATE_LOCKED:
		_spawn_post_goal_ball_locked()
	current_state = BallState.STATE_FREE
	if visual_mesh:
		visual_mesh.visible = true
	_broadcast_ball_net_state()

## Возврат дронов на базы после гола (с восстановлением 100 HP и сбросом скорости)
func _reset_all_drones_post_goal() -> void:
	if get_tree() and get_tree().current_scene:
		var scene = get_tree().current_scene
		var player_drone = scene.get_node_or_null("PlayerDrone")
		if player_drone:
			if player_drone.has_method("reset_drone"):
				player_drone.reset_drone()
			if "player_state" in player_drone and player_drone.player_state:
				player_drone.player_state.current_hp = GameRules.MAX_HP
				player_drone.player_state.exit_goal_room()
			if "velocity" in player_drone:
				player_drone.velocity = Vector3.ZERO
			if "is_armed" in player_drone:
				player_drone.is_armed = true
				player_drone.arm_ready = true

		# Удаленные дроны в сетевой игре
		var proxies = scene.find_children("", "RemoteDroneProxy", true, false)
		for p in proxies:
			if p.has_method("reset_drone"):
				p.reset_drone()
	reset_anti_bus_round()

func _is_in_any_pocket(pos: Vector3) -> bool:
	if _rescue_system:
		return _rescue_system.is_in_any_pocket(pos)
	return GameRules.is_point_in_goal_pocket(pos, "blue", 0.25) or GameRules.is_point_in_goal_pocket(pos, "orange", 0.25)

## Страховка от застревания: мяч неподвижен там, где дрон не может пролететь (хост/соло)
func _update_stuck_watch(delta: float) -> void:
	if not _rescue_system:
		return
	var is_paused = is_post_goal_pause or _goal_seq != GoalSeq.NONE
	var has_cand = _find_pickup_candidate(GameRules.PICKUP_RADIUS) != null
	_rescue_system.update_stuck_watch(delta, self, is_paused, has_cand)

func _get_stuck_dirs() -> Array[Vector3]:
	if _rescue_system:
		return _rescue_system.get_stuck_dirs()
	return []

func _has_free_path(from: Vector3) -> bool:
	if _rescue_system:
		return _rescue_system.has_free_path(from, get_world_3d())
	return false

func _find_free_spot(origin: Vector3) -> Vector3:
	if _rescue_system:
		return _rescue_system.find_free_spot(origin, get_world_3d(), ball_radius, arena_center)
	return Vector3(arena_center.x, arena_center.y, 0.0)

func _notify_ball_rescued() -> void:
	if _rescue_system:
		_rescue_system.notify_ball_rescued(get_tree(), _get_network_manager())

func _is_net() -> bool:
	var nm = _get_network_manager()
	return nm != null and nm.is_network_active

func _is_local_player(drone: Node) -> bool:
	if not is_instance_valid(drone):
		return false
	if drone.name == "PlayerDrone" or drone.name == &"PlayerDrone":
		return true
	if "net_peer_id" in drone and _is_net():
		var nm = _get_network_manager()
		if nm and int(drone.net_peer_id) == nm.my_peer_id:
			return true
	return false

## Звук только для соло. В сети звуки играет _play_net_sfx_for_owner_change на каждом пире.
func _play_solo_sfx(method: String) -> void:
	if _is_net():
		return
	var sfx = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method(method):
		sfx.call(method)

func _spawn_knockout_smoke_vfx(pos: Vector3, push_dir: Vector3 = Vector3.ZERO) -> Node3D:
	var fx_parent: Node = get_parent() if (is_inside_tree() and get_parent() != null) else (self if is_inside_tree() else null)
	if fx_parent == null:
		return null
	return CombatVfxScript.spawn_ball_knockout_smoke(fx_parent, pos, push_dir)

## Сетевые звуки: вызывается на ВСЕХ пирах (хост и гости) из ball_owner_changed.
## Игрок слышит свои события в 2D, а наблюдатели вокруг — в 3D.
func _play_net_sfx_for_owner_change(new_owner_pid: int, reason: String, pos: Vector3 = Vector3.ZERO) -> void:
	var nm = _get_network_manager()
	if nm == null or not nm.is_network_active:
		return
	var my_pid: int = nm.my_peer_id
	var prev_pid: int = _sfx_prev_owner_pid
	_sfx_prev_owner_pid = new_owner_pid
	var sfx = get_node_or_null("/root/SfxService")
	if sfx == null:
		return
	if reason == "steal" and new_owner_pid == 0:
		var sfx_pos: Vector3 = pos if pos != Vector3.ZERO else (global_position if is_inside_tree() else position)
		var is_local_kn: bool = (prev_pid != 0 and prev_pid == my_pid)
		if not is_local_kn and get_tree() and get_tree().current_scene:
			var p_drone := get_tree().current_scene.get_node_or_null("PlayerDrone") as Node3D
			if p_drone != null and p_drone.global_position.distance_to(sfx_pos) <= 4.5:
				is_local_kn = true
		if sfx.has_method("play_ball_knockout_pop"):
			sfx.play_ball_knockout_pop(sfx_pos, is_local_kn)
		return
	if new_owner_pid != 0 and new_owner_pid == my_pid:
		if reason == "steal":
			if sfx.has_method("play_ball_steal"):
				sfx.play_ball_steal()
		else:
			if sfx.has_method("play_pass_receive"):
				sfx.play_pass_receive(Vector3.ZERO, true)
	elif prev_pid != 0 and prev_pid == my_pid:
		if reason == "throw" or reason == "pass":
			if sfx.has_method("play_pass_send"):
				sfx.play_pass_send(Vector3.ZERO, true)
		elif reason == "steal":
			if sfx.has_method("play_ball_lost"):
				sfx.play_ball_lost()
		elif reason == "drop":
			if sfx.has_method("play_ball_dropped"):
				sfx.play_ball_dropped()
		elif reason != "goal":
			if sfx.has_method("play_ball_lost"):
				sfx.play_ball_lost()
	else:
		var sfx_pos: Vector3 = pos if pos != Vector3.ZERO else (global_position if is_inside_tree() else position)
		if reason == "throw":
			if sfx.has_method("play_pass_send"):
				sfx.play_pass_send(sfx_pos, false)
		elif reason == "pickup" or reason == "pass":
			if sfx.has_method("play_pass_receive"):
				sfx.play_pass_receive(sfx_pos, false)
		elif reason == "steal":
			if sfx.has_method("play_sfx_3d"):
				sfx.play_sfx_3d("ball_steal", sfx_pos)
		elif reason == "drop":
			if sfx.has_method("play_sfx_3d"):
				sfx.play_sfx_3d("ball_dropped", sfx_pos)

func _play_client_ball_bounce(pos: Vector3, speed: float) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _net_bounce_sfx_msec < 100:
		return
	_net_bounce_sfx_msec = now
	var sfx = get_node_or_null("/root/SfxService")
	if sfx and sfx.has_method("play_ball_bounce"):
		sfx.play_ball_bounce(pos, maxf(speed, 6.0))

## Рассылка шагов последовательности гола гостям (только хост, только в сети)
func _net_goal_seq(seq: int, remaining: float, payload: Dictionary) -> void:
	var nm = _get_network_manager()
	if nm == null or not nm.is_network_active or not nm.is_host:
		return
	if seq == GoalSeq.COUNTDOWN:
		var sec: int = int(ceil(remaining))
		if sec == _last_countdown_sent:
			return
		_last_countdown_sent = sec
	elif seq == GoalSeq.NONE:
		_last_countdown_sent = -1
	nm.broadcast_goal_sequence(seq, remaining, payload)

## Кто-то из подходящих дронов в радиусе. Перебирает ВСЕХ, а не только ближайшего.
func _find_pickup_candidate(max_dist: float) -> Node:
	var best: Node = null
	var best_d: float = max_dist
	for d in _get_all_drones():
		if not is_instance_valid(d) or not d.is_inside_tree():
			continue
		var dist: float = global_position.distance_to(d.global_position)
		if dist <= best_d and _can_pickup(d):
			best_d = dist
			best = d
	return best

## Хост: окно паса открыто/закрыто, рассылает изменение всем
func _sync_pass_window() -> void:
	var is_open := false
	var remaining := 0.0
	if current_state == BallState.STATE_CARRIED and is_instance_valid(carrier):
		var ps = _get_player_state(carrier)
		if ps != null and ps.pass_window_active:
			is_open = true
			remaining = ps.pass_window_timer
	if is_open == _pass_window_sent:
		return
	_pass_window_sent = is_open
	var report_pid: int = carrier_peer_id if is_open else _pass_window_last_carrier
	if is_open:
		_pass_window_last_carrier = carrier_peer_id
	var nm = _get_network_manager()
	if nm and nm.is_network_active and nm.is_host:
		nm.broadcast_pass_window(report_pid, is_open, remaining)

## Авторитетная обработка кнопки паса (хост; в соло вызывается напрямую из drone.gd)
func handle_pass_toggle(sender_id: int) -> void:
	if not _is_ball_authority():
		return
	if current_state != BallState.STATE_CARRIED or not is_instance_valid(carrier):
		return
	if carrier_peer_id != sender_id:
		return
	if is_post_goal_pause or _goal_seq != GoalSeq.NONE:
		return
	var mode_cfg = GameRules.get_mode_cfg(GameRules.current_mode)
	if not mode_cfg.get("pass_enabled", false):
		return
	var p_state = _get_player_state(carrier)
	if p_state == null:
		return
	p_state.toggle_pass_window()
	if not _is_net() and p_state.pass_window_active:
		var sfx_pw := get_node_or_null("/root/SfxService")
		if sfx_pw and sfx_pw.has_method("play_pass_open"):
			sfx_pw.play_pass_open()
	_sync_pass_window()

## Пропуск реплея (только автор гола)
func handle_replay_skip(sender_id: int) -> void:
	if not _is_ball_authority():
		return
	if _goal_seq != GoalSeq.REPLAY:
		return
	if sender_id != last_scorer_peer_id:
		return
	_replay_skip = true

func _is_ball_authority() -> bool:
	var net = _get_network_manager()
	if net and net.is_network_active:
		return net.is_host
	return true

func _apply_post_goal_teleport() -> void:
	var scene = get_tree().current_scene if (get_tree() and get_tree().current_scene) else (get_parent() if get_parent() else (get_tree().root if get_tree() else null))
	if scene:
		var player_drone = scene.find_child("PlayerDrone", true, false)
		if player_drone and player_drone.has_method("post_goal_teleport"):
			player_drone.post_goal_teleport()
		else:
			_reset_all_drones_post_goal()

# --- Вспомогательные методы поиска дронов ---

func _broadcast_ball_net_state() -> void:
	_net_sync_timer = 0.0
	var net = _get_network_manager()
	if net and net.is_host:
		var is_free = (current_state == BallState.STATE_FREE)
		var b_vel: Vector3 = velocity if is_free else Vector3.ZERO
		net.broadcast_ball_state(carrier_peer_id, global_position, is_free, b_vel)

func _broadcast_goal_event(scoring_team: String, b: int, o: int) -> void:
	var net = _get_network_manager()
	if net and net.is_host:
		net.broadcast_goal_scored(scoring_team, b, o)

func _broadcast_hot_ball_warning(cpid: int, is_warning: bool) -> void:
	var net = _get_network_manager()
	if net and net.is_host:
		net.broadcast_hot_ball_warning(cpid, is_warning)

func _get_network_manager() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root.has_node("NetworkManager"):
		return get_tree().root.get_node("NetworkManager")
	return null

func _can_pickup(drone: Node) -> bool:
	if not visible:
		return false
	if current_state != BallState.STATE_FREE or is_post_goal_pause:
		return false
	if throw_lockout_timer > 0.0:
		return false
	var is_dead = drone.get("is_dead") if "is_dead" in drone else false
	if is_dead:
		return false
	var p_state = _get_player_state(drone)
	if p_state and p_state.hot_ball_cooldown > 0.0:
		return false
	if anti_bus and anti_bus.is_fouled(_get_anti_bus_id(drone)):
		return false
	# 5 секунд кулдаун подбора выброшенного мяча для бросившего
	var drone_pid = _get_drone_peer_id(drone)
	if (last_thrower == drone or (last_thrower_peer_id != 0 and last_thrower_peer_id == drone_pid)) and throw_pickup_cooldown > 0.0:
		return false
	if p_state and p_state.throw_pickup_cooldown > 0.0:
		return false
	# Кулдаун подбора после паса
	if last_passer == drone or (pass_pickup_cooldown > 0.0 and last_passer_peer_id != 0 and last_passer_peer_id == drone_pid):
		if pass_pickup_cooldown > 0.0 or (p_state and p_state.pass_pickup_cooldown > 0.0):
			return false
	# Кулдаун подбора после выбивания мяча (для обоих участников столкновения)
	if knockout_pickup_cooldown > 0.0:
		if drone == last_knockout_victim or (last_knockout_victim_peer_id != 0 and last_knockout_victim_peer_id == drone_pid):
			return false
		if drone == last_knockout_attacker or (last_knockout_attacker_peer_id != 0 and last_knockout_attacker_peer_id == drone_pid):
			return false
	if drone.is_inside_tree() and is_inside_tree():
		if not _has_clear_line_of_sight(global_position, drone.global_position):
			return false
	return true

func _can_steal(drone: Node) -> bool:
	var is_dead = drone.get("is_dead") if "is_dead" in drone else false
	if is_dead:
		return false
	var p_state = _get_player_state(drone)
	if p_state and p_state.steal_cooldown > 0.0:
		return false
	if anti_bus and anti_bus.is_fouled(_get_anti_bus_id(drone)):
		return false
	var drone_pid = _get_drone_peer_id(drone)
	if (drone == last_steal_victim or (last_steal_victim_peer_id != 0 and last_steal_victim_peer_id == drone_pid)) and steal_protection_timer > 0.0:
		return false
	if is_instance_valid(carrier) and carrier.is_inside_tree() and drone.is_inside_tree():
		if not _has_clear_line_of_sight(carrier.global_position, drone.global_position):
			return false
	return true

func _has_clear_line_of_sight(from_pos: Vector3, to_pos: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var space = get_world_3d().direct_space_state if get_world_3d() else null
	if not space:
		return true
	var q = PhysicsRayQueryParameters3D.create(from_pos, to_pos, 1)
	q.hit_from_inside = true
	q.hit_back_faces = true
	var hit = space.intersect_ray(q)
	if not hit.is_empty():
		return false
	var q_rev = PhysicsRayQueryParameters3D.create(to_pos, from_pos, 1)
	q_rev.hit_from_inside = true
	q_rev.hit_back_faces = true
	var hit_rev = space.intersect_ray(q_rev)
	if not hit_rev.is_empty():
		return false
	return true

func _get_player_state(drone: Node) -> PlayerState:
	if not drone:
		return null
	if "player_state" in drone and drone.player_state is PlayerState:
		return drone.player_state
	return null

func _on_tree_node_changed(n: Node) -> void:
	if n is RemoteDroneProxy or n.name == &"PlayerDrone":
		_drones_dirty = true

func _get_all_drones() -> Array[Node]:
	var list: Array[Node] = []
	if not get_tree():
		return list
	if not _drones_hooked:
		_drones_hooked = true
		get_tree().node_added.connect(_on_tree_node_changed)
		get_tree().node_removed.connect(_on_tree_node_changed)
		_drones_dirty = true
	if not _drones_dirty:
		return _drones_cache
	# В реальной игре ищем в current_scene; в тестах (headless) — через root
	var search_root: Node = null
	if get_tree().current_scene:
		search_root = get_tree().current_scene
	elif get_tree().root:
		search_root = get_tree().root
	else:
		return list
	var local_drone = search_root.find_child("PlayerDrone", true, false)
	if local_drone:
		list.append(local_drone)
	var proxies = search_root.find_children("", "RemoteDroneProxy", true, false)
	for p in proxies:
		list.append(p)
	_drones_cache = list
	_drones_dirty = false
	return list

func _find_closest_drone(max_dist: float) -> Node:
	var all_drones = _get_all_drones()
	var closest: Node = null
	var min_d = max_dist
	for d in all_drones:
		if not is_instance_valid(d) or not d.is_inside_tree():
			continue
		var dist = global_position.distance_to(d.global_position)
		if dist <= min_d:
			min_d = dist
			closest = d
	return closest

func _find_closest_opponent(my_team: String, max_dist: float) -> Node:
	var all_drones = _get_all_drones()
	var closest: Node = null
	var min_d = max_dist
	for d in all_drones:
		if not is_instance_valid(d) or not d.is_inside_tree():
			continue
		var t = _get_drone_team(d)
		if t != my_team and not t.is_empty():
			var eff_r: float = anti_bus.get_effective_steal_radius(_get_anti_bus_id(d), max_dist) if anti_bus else max_dist
			if eff_r <= 0.0:
				continue
			var dist = global_position.distance_to(d.global_position)
			if dist <= eff_r and dist <= min_d:
				if _can_steal(d):
					min_d = dist
					closest = d
	return closest

func _find_closest_teammate(my_team: String, max_dist: float) -> Node:
	var all_drones = _get_all_drones()
	var closest: Node = null
	var min_d = max_dist
	for d in all_drones:
		if not is_instance_valid(d) or not d.is_inside_tree():
			continue
		if d == carrier:
			continue
		var t = _get_drone_team(d)
		if t == my_team:
			var dist = global_position.distance_to(d.global_position)
			if dist <= min_d:
				if is_instance_valid(carrier) and carrier.is_inside_tree() and not _has_clear_line_of_sight(carrier.global_position, d.global_position):
					continue
				min_d = dist
				closest = d
	return closest


func _get_drone_team(drone: Node) -> String:
	if not drone:
		return ""
	if "current_team" in drone and not str(drone.current_team).is_empty():
		return str(drone.current_team)
	if "team" in drone and not str(drone.team).is_empty():
		return str(drone.team)
	return "blue"

func _get_drone_peer_id(drone: Node) -> int:
	if not drone:
		return 0
	if "net_peer_id" in drone and int(drone.net_peer_id) != 0:
		return int(drone.net_peer_id)
	if "peer_id" in drone and int(drone.peer_id) != 0:
		return int(drone.peer_id)
	return 0

func _find_drone_by_peer_id(pid: int) -> Node:
	var drones = _get_all_drones()
	for d in drones:
		if _get_drone_peer_id(d) == pid:
			return d
	return null

func _on_ball_state_synced(c_pid: int, b_pos: Vector3, is_free: bool, b_vel: Vector3 = Vector3.ZERO) -> void:
	if _is_ball_authority():
		return

	var now_s: float = Time.get_ticks_msec() / 1000.0
	var dt_s: float = now_s - _net_snap_time
	var prev_vel: Vector3 = _net_prev_vel
	if is_free:
		if b_vel.length_squared() > 0.0001:
			_net_vel = b_vel.limit_length(NET_BALL_MAX_VEL)
		elif dt_s >= 0.015 and dt_s < 0.5:
			_net_vel = ((b_pos - _net_snap_pos) / dt_s).limit_length(NET_BALL_MAX_VEL)
		else:
			_net_vel = Vector3.ZERO
		if current_state == BallState.STATE_FREE and prev_vel.length() > 3.5 and _net_vel.length() > 2.5:
			var cos_ang: float = prev_vel.normalized().dot(_net_vel.normalized())
			var dv: float = (_net_vel - prev_vel).length()
			if cos_ang < 0.55 and dv > 6.0:
				_play_client_ball_bounce(b_pos, maxf(prev_vel.length(), _net_vel.length()))
	else:
		_net_vel = Vector3.ZERO
	_net_prev_vel = _net_vel
	_net_snap_pos = b_pos
	_net_snap_time = now_s
	_net_extrap_time = 0.0
	var cur_pos: Vector3 = global_position if is_inside_tree() else position
	if not is_free or current_state != BallState.STATE_FREE or cur_pos.distance_to(b_pos) > 15.0:
		_net_pos_err = Vector3.ZERO
	else:
		_net_pos_err = cur_pos - b_pos
	_net_target_pos = b_pos
	var prev_carrier_pid = carrier_peer_id
	carrier_peer_id = c_pid

	# TZ v0.9 §6.7: Оповещение о перехвате мяча на гостевом клиенте
	var nm = get_node_or_null("/root/NetworkManager")
	var my_pid = nm.my_peer_id if nm else 0
	if prev_carrier_pid == my_pid and c_pid != my_pid and not is_free and c_pid != 0:
		if get_tree() and get_tree().current_scene:
			var p_drone = get_tree().current_scene.get_node_or_null("PlayerDrone")
			if p_drone and p_drone.has_method("notify_ball_stolen"):
				p_drone.notify_ball_stolen()

	if is_free or c_pid == 0:
		if current_state != BallState.STATE_FREE:
			carrier = null
			carrier_team = ""
			current_state = BallState.STATE_FREE
			if visual_mesh:
				visual_mesh.visible = true
	else:
		var d = _find_drone_by_peer_id(c_pid)
		carrier = d
		if d:
			carrier_team = _get_drone_team(d)
		current_state = BallState.STATE_CARRIED
		if visual_mesh:
			visual_mesh.visible = false

func _on_net_goal_scored_received(scoring_team: String, _b: int, _o: int, _scorer_name: String = "") -> void:
	if _is_ball_authority():
		return

	_goal_scored_this_round = true
	conceding_team_pending = "orange" if scoring_team == "blue" else "blue"
	current_state = BallState.STATE_RESPAWNING
	if visual_mesh:
		visual_mesh.visible = false

	goal_scored.emit(scoring_team)

	is_post_goal_pause = true
	_post_goal_teleport_sent = false
	post_goal_timer = GameRules.GOAL_CELEBRATION_SEC + GameRules.POST_GOAL_PAUSE_SEC

## ТЗ v0.10 §1.3: Авторитетная обработка запроса на отбор/подбор мяча от гостя
func handle_client_steal_request(sender_id: int, client_pos: Vector3) -> void:
	if not _is_ball_authority():
		return
	if is_post_goal_pause or _goal_seq != GoalSeq.NONE:
		_log_match(0, "ball_steal_req_rejected", {"sender_id": sender_id, "reason": "goal_pause"})
		print("[BALL] steal req %d rejected: post-goal pause" % sender_id)
		return
	var drone = _find_drone_by_peer_id(sender_id)
	if not drone:
		_log_match(2, "ball_steal_req_rejected", {"sender_id": sender_id, "reason": "drone_not_found"})
		print("[BALL] steal req %d rejected: drone not found (no proxy for peer_id)" % sender_id)
		return
	var drone_pos: Vector3 = drone.global_position
	var pick_r: float = GameRules.PICKUP_RADIUS * 2.0   # запас на лаг прокси
	var ab_id: int = _get_anti_bus_id(drone)
	var base_touch: float = GameRules.get_player_touch_radius()
	var eff_touch: float = anti_bus.get_effective_steal_radius(ab_id, base_touch) if anti_bus else base_touch
	var is_shrunk: bool = anti_bus != null and anti_bus.is_tackle_shrunk(ab_id)
	var touch_r: float = eff_touch * (1.25 if is_shrunk else 2.0)
	if current_state == BallState.STATE_FREE:
		if global_position.distance_to(drone_pos) <= pick_r or global_position.distance_to(client_pos) <= pick_r:
			if _can_pickup(drone):
				pickup(drone)
			else:
				_log_match(0, "ball_steal_req_rejected", {"sender_id": sender_id, "reason": "can_pickup_false"})
				print("[BALL] steal req %d rejected: _can_pickup=false" % sender_id)
		else:
			_log_match(0, "ball_steal_req_rejected", {"sender_id": sender_id, "reason": "too_far"})
			print("[BALL] steal req %d rejected: too far from ball" % sender_id)
	elif current_state == BallState.STATE_CARRIED:
		var c = carrier
		if c and c != drone and carrier_team != _get_drone_team(drone):
			var p_state = _get_player_state(c)
			if p_state and p_state.ball_protection_timer <= 0.0:
				if c.global_position.distance_to(drone_pos) <= touch_r or c.global_position.distance_to(client_pos) <= touch_r:
					if _can_steal(drone):
						steal(drone)

## ТЗ v0.10 §1.3: Авторитетная обработка запроса гостя на гол
func handle_client_goal_request(sender_id: int, goal_team: String) -> void:
	if not _is_ball_authority():
		return
	if not GameRules.is_drone_goal_allowed():
		return
	if is_post_goal_pause or current_state != BallState.STATE_CARRIED:
		return
	if carrier_peer_id != sender_id:
		return
	var drone: Node = carrier
	if not is_instance_valid(drone) or not drone.is_inside_tree():
		return
	var scoring_team = carrier_team
	var gt: String = goal_team.to_lower()
	if scoring_team == gt or scoring_team.is_empty():
		return # автогол запрещён
	var candidates: Array[Vector3] = [drone.global_position]
	if "target_pos" in drone:
		candidates.append(drone.target_pos)
	var valid_entry: bool = false
	var has_xf: bool = GameRules.active_goal_transforms.has(gt)
	var xf: Transform3D = GameRules.active_goal_transforms[gt] if has_xf else Transform3D.IDENTITY
	var xf_inv: Transform3D = xf.affine_inverse() if has_xf else Transform3D.IDENTITY
	var max_r_sq: float = pow(GameRules.RING_DIAMETER * 0.5, 2.0)
	for p in candidates:
		if GameRules.is_goal_scored(p, gt) and _has_clear_goal_entry(p, gt):
			valid_entry = true
			break
		if has_xf:
			var lp: Vector3 = xf_inv * p
			var rad_sq: float = lp.x * lp.x + lp.y * lp.y
			if lp.z >= -1.2 and lp.z < 0.0 and rad_sq <= max_r_sq:
				if _has_clear_line_of_sight(p, xf * Vector3(0.0, 0.0, 0.35)):
					valid_entry = true
					break
	if not valid_entry:
		return
	last_scorer_peer_id = sender_id
	_trigger_goal(scoring_team, false, sender_id, drone)

## ТЗ v0.10 §1.3: Авторитетная обработка гибели носителя мяча
func handle_client_died(peer_id: int) -> void:
	if not _is_ball_authority():
		return
	if current_state == BallState.STATE_CARRIED and carrier_peer_id == peer_id:
		var drop_pos = global_position
		var drone = _find_drone_by_peer_id(peer_id)
		if drone:
			drop_pos = drone.global_position
		drop_at(drop_pos)
		_broadcast_ball_net_state()
		_notify_owner_changed(0, "death", drop_pos)

## ТЗ v12 §4.2-В: Надёжное оповещение о смене владельца мяча
func _notify_owner_changed(new_owner_pid: int, reason: String, pos: Vector3) -> void:
	var net = _get_network_manager()
	if net and net.is_host and net.has_method("broadcast_ball_owner_changed"):
		net.broadcast_ball_owner_changed(new_owner_pid, reason, pos)

func _get_drone_velocity(drone: Node) -> Vector3:
	if not is_instance_valid(drone):
		return Vector3.ZERO
	if "velocity" in drone and drone.velocity is Vector3:
		return drone.velocity
	if "target_vel" in drone and drone.target_vel is Vector3:
		return drone.target_vel
	return Vector3.ZERO

func _on_net_ball_owner_changed(new_owner_pid: int, reason: String, pos: Vector3) -> void:
	_play_net_sfx_for_owner_change(new_owner_pid, reason, pos)
	if reason == "steal" and new_owner_pid == 0:
		var vfx_pos: Vector3 = pos if pos != Vector3.ZERO else (global_position if is_inside_tree() else position)
		_spawn_knockout_smoke_vfx(vfx_pos, Vector3.ZERO)
	if _is_ball_authority():
		return
	var prev_pid: int = carrier_peer_id
	_log_match(0, "net_ball_owner_changed", {"prev_id": prev_pid, "new_id": new_owner_pid, "reason": reason})
	if new_owner_pid == 0:
		carrier = null
		carrier_team = ""
		carrier_peer_id = 0
		if reason == "steal":
			var nm = get_node_or_null("/root/NetworkManager")
			var my_pid: int = nm.my_peer_id if nm else 0
			if prev_pid != 0 and prev_pid == my_pid and get_tree() and get_tree().current_scene:
				var p_drone = get_tree().current_scene.get_node_or_null("PlayerDrone")
				if p_drone and p_drone.has_method("notify_ball_stolen"):
					p_drone.notify_ball_stolen()
		if reason == "goal":
			current_state = BallState.STATE_RESPAWNING
			if visual_mesh:
				visual_mesh.visible = false
		else:
			current_state = BallState.STATE_FREE
			global_position = pos
			if visual_mesh:
				visual_mesh.visible = true
	else:
		carrier_peer_id = new_owner_pid
		var d = _find_drone_by_peer_id(new_owner_pid)
		carrier = d
		if d:
			carrier_team = _get_drone_team(d)
		current_state = BallState.STATE_CARRIED
		if visual_mesh:
			visual_mesh.visible = false

func _get_anti_bus_id(drone: Node) -> int:
	if not is_instance_valid(drone):
		return 0
	var pid: int = _get_drone_peer_id(drone)
	if pid != 0:
		return pid
	if drone.name == &"PlayerDrone":
		return 1
	return drone.get_instance_id()

func grant_anti_bus_spawn_grace(peer_id: int) -> void:
	if anti_bus and peer_id != 0:
		anti_bus.grant_spawn_grace(peer_id)
		_anti_bus_last_sent.erase(peer_id)
		_anti_bus_sync_acc.erase(peer_id)

func reset_anti_bus_round() -> void:
	_ab_acc = 0.0
	if anti_bus:
		anti_bus.grant_all_spawn_grace()
	_anti_bus_last_sent.clear()
	_anti_bus_sync_acc.clear()

func _tick_anti_bus(delta: float) -> void:
	if not anti_bus or not is_inside_tree():
		return
	var net: Node = _get_network_manager()
	if _ts_cache == null or not is_instance_valid(_ts_cache):
		_ts_cache = get_node_or_null("/root/TeamScoreManager") if get_tree() else null
	var clock_paused: bool = bool(_ts_cache.is_clock_paused) if (_ts_cache != null and "is_clock_paused" in _ts_cache) else false
	var cur_ph: int = int(GameRules.current_phase)
	var phase_active: bool = (
		(cur_ph == GameRules.MatchPhase.PLAYING or cur_ph == GameRules.MatchPhase.OVERTIME)
		and not clock_paused
		and not is_post_goal_pause
		and _goal_seq == GoalSeq.NONE
		and current_state != BallState.STATE_LOCKED
		and current_state != BallState.STATE_RESPAWNING
	)

	var all_drones: Array[Node] = _get_all_drones()
	_ab_drones_info_buf.clear()
	_ab_drone_by_id_buf.clear()
	var info_idx: int = 0
	for d in all_drones:
		if not is_instance_valid(d) or not d.is_inside_tree():
			continue
		var ab_id: int = _get_anti_bus_id(d)
		var p_id: int = _get_drone_peer_id(d)
		var d_team: String = _get_drone_team(d)
		var d_dead: bool = bool(d.get("is_dead")) if ("is_dead" in d) else false
		var d_armed: bool = bool(d.get("is_armed")) if ("is_armed" in d) else true
		_ab_drone_by_id_buf[ab_id] = d
		var info_d: Dictionary
		if info_idx < _ab_entry_pool.size():
			info_d = _ab_entry_pool[info_idx]
		else:
			info_d = {}
			_ab_entry_pool.append(info_d)
		info_d["id"] = ab_id
		info_d["peer_id"] = p_id if p_id != 0 else ab_id
		info_d["team"] = d_team
		info_d["pos"] = d.global_position
		info_d["is_dead"] = d_dead
		info_d["is_armed"] = d_armed
		_ab_drones_info_buf.append(info_d)
		info_idx += 1

	var res: Dictionary = anti_bus.step(delta, GameRules.anti_bus_mode, phase_active, global_position, _ab_drones_info_buf)

	var pushes: Array = res.get("pushes", [])
	for p_item in pushes:
		if not (p_item is Dictionary):
			continue
		var ab_id: int = int(p_item.get("id", 0))
		var p_id: int = int(p_item.get("peer_id", ab_id))
		var impulse: Vector3 = p_item.get("impulse", Vector3.ZERO)
		var target_d: Node = _ab_drone_by_id_buf.get(ab_id, null)
		if target_d == null or not is_instance_valid(target_d):
			continue
		if target_d.name == &"PlayerDrone" and target_d.has_method("apply_anti_bus_push"):
			target_d.apply_anti_bus_push(impulse)
		else:
			var brain: Node = target_d.get_node_or_null("BotBrain")
			if brain and brain.has_method("apply_anti_bus_push"):
				brain.apply_anti_bus_push(impulse)
			elif net and net.is_network_active and net.is_host and p_id > 0 and not bool(target_d.get("is_bot")) and net.has_method("send_anti_bus_push"):
				net.send_anti_bus_push(p_id, impulse)

	var states: Dictionary = res.get("states", {})
	for ab_id_val in states:
		var ab_id: int = int(ab_id_val)
		var st: Dictionary = states[ab_id_val]
		var status: int = int(st.get("status", GameRules.AntiBusStatus.NONE))
		var mode_val: int = int(st.get("mode", -1))
		var shrunk: bool = bool(st.get("shrunk", false))
		var defenders: int = int(st.get("defenders", 0))
		var rem: float = float(st.get("remaining", 0.0))
		var prog: float = float(st.get("progress", 0.0))
		var acc: float = float(_anti_bus_sync_acc.get(ab_id, 0.0)) + delta
		var prev: Dictionary = _anti_bus_last_sent.get(ab_id, {})
		var changed: bool = (
			prev.is_empty()
			or int(prev.get("status", -1)) != status
			or bool(prev.get("shrunk", false)) != shrunk
			or int(prev.get("defenders", -1)) != defenders
			or int(prev.get("mode", -1)) != mode_val
		)
		if not changed and status != GameRules.AntiBusStatus.NONE and acc >= 0.10:
			if absf(float(prev.get("remaining", -1.0)) - rem) >= 0.05 or absf(float(prev.get("progress", -1.0)) - prog) >= 0.03:
				changed = true
		if not changed:
			_anti_bus_sync_acc[ab_id] = acc
			continue
		_anti_bus_sync_acc[ab_id] = 0.0
		if prev.is_empty():
			_anti_bus_last_sent[ab_id] = st.duplicate()
		else:
			prev["status"] = status
			prev["mode"] = mode_val
			prev["progress"] = prog
			prev["remaining"] = rem
			prev["defenders"] = defenders
			prev["shrunk"] = shrunk
		var target_d: Node = _ab_drone_by_id_buf.get(ab_id, null)
		if target_d == null or not is_instance_valid(target_d):
			continue
		if target_d.has_method("set_anti_bus_shrunk"):
			target_d.set_anti_bus_shrunk(shrunk)
		if target_d.name == &"PlayerDrone":
			if target_d.has_method("set_anti_bus_hud_state"):
				target_d.set_anti_bus_hud_state(st)
			anti_bus_state_changed.emit(ab_id, st)
		elif net and net.is_network_active and net.is_host and not (bool(target_d.get("is_bot")) if "is_bot" in target_d else (bool(target_d.get("is_bot_proxy")) if "is_bot_proxy" in target_d else false)) and net.has_method("send_anti_bus_state"):
			var p_id: int = _get_drone_peer_id(target_d)
			if p_id > 0:
				net.send_anti_bus_state(p_id, status, mode_val, prog, rem, defenders, shrunk)
