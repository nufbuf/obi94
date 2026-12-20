extends SceneTree

# ==============================================================================
# test_stage4_zone_gameplay.gd — Этап 4 (PLAN-duel-zone-and-menu)
# Проверяет:
#   1. Барьер Футбола для 3 форм (box/sphere/cylinder), мяч и спасение мяча
#   2. Дуэль «Стена-зона» ("wall") в обычном и бесконечном времени (3 формы)
#   3. Дуэль «Классический сужающийся шар» ("shrink") и _on_duel_zone_synced
#   4. ИИ бота (BotBrain) в режимах wall и shrink
# Запуск: godot --headless --path . -s res://tests/test_stage4_zone_gameplay.gd
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const IO = preload("res://scripts/maps/custom_map_io.gd")
const MapScript = preload("res://maps/test_arena/map.gd")
const BallController = preload("res://game/ball_controller.gd")
const BallRescueSystem = preload("res://game/ball/ball_rescue_system.gd")
const TeamScoreManagerScript = preload("res://scripts/autoload/team_score_manager.gd")
const NetworkManagerScript = preload("res://scripts/autoload/network_manager.gd")
const DroneStateSyncScript = preload("res://scripts/autoload/drone_state_sync.gd")
const BotBrainScript = preload("res://scripts/bots/bot_brain.gd")

class FakeSettingsService:
	extends Node
	var player_name: String = "TestPilot"
	var duel_slowdown_max_pct: int = 50
	var duel_slowdown_ramp_sec: int = 30
	var duel_infinite_time: bool = false
	var duel_duration_min: int = 5
	var duel_explode_on_touch: bool = false
	var duel_zone_radius: float = 0.0

class FakeLocalDrone:
	extends Node3D
	var current_team: String = "orange"
	var is_dead: bool = false
	var velocity: Vector3 = Vector3(15.0, 0.0, 0.0)
	var remote_drones: Dictionary = {}

class FakeOpponentProxy:
	extends Node3D
	var team: String = "blue"
	var peer_id: int = 2
	var is_dead: bool = false
	var target_vel: Vector3 = Vector3(15.0, 0.0, 0.0)
	var spawn_transform: Transform3D = Transform3D.IDENTITY
	var player_state = null
	var health: float = 100.0
	var target_pos: Vector3 = Vector3.ZERO
	var target_thr: float = 0.0
	var target_rot: Quaternion = Quaternion.IDENTITY
	var current_sticks: Vector4 = Vector4.ZERO

var _failed: int = 0


func _init() -> void:
	print("==================================================")
	print("  TESTING STAGE 4 ZONE GAMEPLAY (FOOTBALL & DUEL) ")
	print("==================================================")
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("✓ " + msg)
	else:
		printerr("❌ " + msg)
		_failed += 1


func _run() -> void:
	var prev_play_mode := GameRules.play_mode
	var prev_phase := GameRules.current_phase
	var prev_bounds := IO.get_active_bounds_dict()
	var prev_world_mode: String = IO.active_world_mode
	var prev_amin: Vector3 = IO.active_arena_min
	var prev_amax: Vector3 = IO.active_arena_max
	var prev_bounded: bool = IO.active_world_bounded

	await _test_football_ball_and_rescue()
	await _test_duel_wall_and_shrink_and_bots()

	# Восстанавливаем глобальное состояние
	GameRules.play_mode = prev_play_mode
	GameRules.current_phase = prev_phase
	IO.active_world_mode = prev_world_mode
	IO.active_arena_min = prev_amin
	IO.active_arena_max = prev_amax
	IO.active_world_bounded = prev_bounded
	if prev_world_mode == IO.WORLD_MODE_OPEN:
		IO.set_active_arena_bounds_dict(prev_bounds)

	print("--------------------------------------------------")
	if _failed == 0:
		print("ALL STAGE 4 ZONE GAMEPLAY TESTS PASSED")
		quit(0)
	else:
		printerr("FAILED CHECKS: %d" % _failed)
		quit(1)


func _test_football_ball_and_rescue() -> void:
	print("\n--- 1. Football Barrier, Ball Containment & Rescue ---")
	GameRules.play_mode = GameRules.PlayMode.FOOTBALL
	GameRules.current_phase = GameRules.MatchPhase.PLAYING

	# 1.1 Проверка PlasmaWallBody для 3 форм на карте в Футболе и отсутствия в Дуэли
	var arena := MapScript.new()
	arena.custom_mode = true
	arena.editor_mode = false
	arena.demo_mode = false
	arena.spawn_ball = false
	arena.world_mode = IO.WORLD_MODE_OPEN
	root.add_child(arena)
	await process_frame

	for shape in [IO.BOUNDS_SHAPE_BOX, IO.BOUNDS_SHAPE_SPHERE, IO.BOUNDS_SHAPE_CYLINDER]:
		arena.duel_mode = false
		arena.apply_custom_world_config({
			"world_mode": IO.WORLD_MODE_OPEN,
			"map_type": IO.MAP_TYPE_FOOTBALL,
			"bounds": {
				"enabled": true,
				"shape": shape,
				"pos": [10.0, 50.0, -20.0],
				"size": [100.0, 80.0, 80.0],
				"rot": [0.0, 30.0, 0.0],
				"ceiling": true,
				"duel_zone_mode": IO.DUEL_ZONE_MODE_WALL
			}
		})
		arena.rebuild_open_bounds()
		await process_frame
		var ob := arena.get_node_or_null("OpenBounds")
		_check(ob != null and ob.get_node_or_null("PlasmaWallBody") != null, "[%s football] PlasmaWallBody built" % shape)
		var pw := ob.get_node_or_null("PlasmaWallBody") as Node if ob else null
		_check(pw != null and pw.is_in_group("plasma_wall"), "[%s football] PlasmaWallBody in plasma_wall group" % shape)

		# Проверка мяча внутри/снаружи для каждой формы
		var ball := BallController.new()
		root.add_child(ball)
		ball.arena_center = Vector3(10.0, 50.0, -20.0)
		ball.global_position = Vector3(250.0, 200.0, 250.0)
		ball.velocity = Vector3(25.0, 18.0, 22.0)
		ball._enforce_open_bounds_containment()
		_check(
			IO.is_point_inside_bounds(ball.global_position, ball.ball_radius),
			"[%s football] Ball containment pulls escaped ball back inside bounds" % shape
		)
		var to_center: Vector3 = (Vector3(10.0, 50.0, -20.0) - ball.global_position).normalized()
		_check(
			ball.velocity.dot(to_center) > 0.0,
			"[%s football] Ball containment redirects velocity inward" % shape
		)
		ball.free()

	# Проверка открытого верха (ceiling=false) для box в Футболе: по Y вверх не ограничивает, вниз/вбок ограничивает
	arena.duel_mode = false
	arena.apply_custom_world_config({
		"world_mode": IO.WORLD_MODE_OPEN,
		"map_type": IO.MAP_TYPE_FOOTBALL,
		"bounds": {
			"enabled": true,
			"shape": IO.BOUNDS_SHAPE_BOX,
			"pos": [0.0, 40.0, 0.0],
			"size": [100.0, 80.0, 100.0],
			"rot": [0.0, 0.0, 0.0],
			"ceiling": false,
			"duel_zone_mode": IO.DUEL_ZONE_MODE_WALL
		}
	})
	arena.rebuild_open_bounds()
	await process_frame
	var ball_open_top := BallController.new()
	root.add_child(ball_open_top)
	ball_open_top.global_position = Vector3(0.0, 140.0, 0.0)
	ball_open_top.velocity = Vector3(0.0, 10.0, 0.0)
	ball_open_top._enforce_open_bounds_containment()
	_check(
		absf(ball_open_top.global_position.y - 140.0) < 0.01,
		"[box ceiling=false] Ball flying above open sky is not clamped downward"
	)
	ball_open_top.global_position = Vector3(80.0, 30.0, 0.0)
	ball_open_top.velocity = Vector3(15.0, 0.0, 0.0)
	ball_open_top._enforce_open_bounds_containment()
	_check(
		ball_open_top.global_position.x <= 50.0 and ball_open_top.velocity.x < 0.0,
		"[box ceiling=false] Ball outside side wall is bounced back inside"
	)
	ball_open_top.free()

	# 1.2 BallRescueSystem в смещённой открытой карте
	IO.set_active_arena_bounds_dict({
		"enabled": true,
		"shape": IO.BOUNDS_SHAPE_CYLINDER,
		"pos": [200.0, 40.0, -150.0],
		"size": [90.0, 70.0, 90.0],
		"rot": [0.0, 0.0, 0.0],
		"ceiling": true
	})
	var rescue := BallRescueSystem.new()
	var spot_no_w := rescue.find_free_spot(Vector3(350.0, 40.0, -150.0), null, 0.25, Vector3(200.0, 40.0, -150.0))
	_check(
		spot_no_w.distance_to(Vector3(200.0, 40.0, -150.0)) < 0.1,
		"BallRescueSystem fallback preserves offset arena_center in open world"
	)
	var spot_w := rescue.find_free_spot(Vector3(210.0, 40.0, -150.0), arena.get_world_3d(), 0.25, Vector3(200.0, 40.0, -150.0))
	_check(
		IO.is_point_inside_bounds(spot_w, 0.25) and spot_w.distance_to(Vector3(210.0, 40.0, -150.0)) < 15.0,
		"BallRescueSystem finds free spot inside offset cylinder bounds"
	)

	arena.free()
	await process_frame


func _test_duel_wall_and_shrink_and_bots() -> void:
	print("\n--- 2. Duel Wall-Zone (Regular & Infinite), Shrink-Zone & BotBrain ---")
	var created_nodes: Array[Node] = []

	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm == null:
		nm = NetworkManagerScript.new()
		nm.name = "NetworkManager"
		root.add_child(nm)
		created_nodes.append(nm)
	nm.is_network_active = false
	nm.is_host = false
	nm.is_game_started = false

	var dss: Node = root.get_node_or_null("DroneStateSync")
	if dss == null:
		dss = DroneStateSyncScript.new()
		dss.name = "DroneStateSync"
		root.add_child(dss)
		created_nodes.append(dss)

	var ss: Node = root.get_node_or_null("SettingsService")
	var using_real_ss: bool = ss != null
	var prev_ss_max_pct: int = 50
	var prev_ss_ramp_sec: int = 30
	var prev_ss_inf: bool = false
	if ss == null:
		ss = FakeSettingsService.new()
		ss.name = "SettingsService"
		root.add_child(ss)
		created_nodes.append(ss)
	else:
		prev_ss_max_pct = int(ss.duel_slowdown_max_pct)
		prev_ss_ramp_sec = int(ss.duel_slowdown_ramp_sec)
		prev_ss_inf = bool(ss.duel_infinite_time)
	ss.duel_slowdown_max_pct = 50
	ss.duel_slowdown_ramp_sec = 30
	ss.duel_infinite_time = false

	var ts: Node = root.get_node_or_null("TeamScoreManager")
	if ts == null:
		ts = TeamScoreManagerScript.new()
		ts.name = "TeamScoreManager"
		root.add_child(ts)
		created_nodes.append(ts)

	var fake_drone := FakeLocalDrone.new()
	fake_drone.position = Vector3(10.0, 30.0, 0.0)
	var fake_proxy := FakeOpponentProxy.new()
	fake_proxy.position = Vector3(18.0, 30.0, 0.0)
	fake_drone.remote_drones[2] = fake_proxy
	root.add_child(fake_drone)
	root.add_child(fake_proxy)
	created_nodes.append(fake_drone)
	created_nodes.append(fake_proxy)
	dss.set_local_drone(fake_drone)

	await process_frame
	GameRules.play_mode = GameRules.PlayMode.DUEL
	GameRules.current_phase = GameRules.MatchPhase.PLAYING

	var dt_step: float = 1.0 / 60.0

	# 2.1 Стена-зона ("wall") для всех 3 форм (обычное время + бесконечное время)
	for inf_mode in [false, true]:
		ss.duel_infinite_time = inf_mode
		for shape in [IO.BOUNDS_SHAPE_BOX, IO.BOUNDS_SHAPE_SPHERE, IO.BOUNDS_SHAPE_CYLINDER]:
			IO.set_active_arena_bounds_dict({
				"enabled": true,
				"shape": shape,
				"pos": [10.0, 30.0, 0.0],
				"size": [60.0, 40.0, 50.0],
				"rot": [0.0, 35.0, 0.0],
				"ceiling": true,
				"duel_zone_mode": IO.DUEL_ZONE_MODE_WALL
			})
			ts.start_match()
			_check(
				ts.duel_wall_zone_active and not ts.duel_zone_active,
				"[%s inf=%s] Duel wall-zone active and shrink sphere inactive" % [shape, str(inf_mode)]
			)
			_check(
				ts.is_point_in_duel_safe_zone(Vector3(10.0, 30.0, 0.0)),
				"[%s inf=%s] Center point is inside duel safe zone" % [shape, str(inf_mode)]
			)
			_check(
				ts.get_duel_zone_outside_depth(Vector3(90.0, 30.0, 0.0)) > 10.0,
				"[%s inf=%s] Outside point reports positive outside depth" % [shape, str(inf_mode)]
			)

	# 2.2 Штраф очков и запрет отдыха усталости вне стены-зоны (в т.ч. в бесконечном времени)
	ss.duel_infinite_time = true
	IO.set_active_arena_bounds_dict({
		"enabled": true,
		"shape": IO.BOUNDS_SHAPE_CYLINDER,
		"pos": [0.0, 30.0, 0.0],
		"size": [60.0, 40.0, 60.0],
		"rot": [0.0, 0.0, 0.0],
		"ceiling": true,
		"duel_zone_mode": IO.DUEL_ZONE_MODE_WALL
	})
	ts.start_match()
	# Пропускаем 3с кулдаун касания
	fake_drone.position = Vector3(0.0, 30.0, 0.0)
	fake_drone.velocity = Vector3(15.0, 0.0, 0.0)
	for _i in range(int(round(3.1 / dt_step))):
		ts._process(dt_step)

	# Копим усталость внутри зоны
	for _i in range(int(round(12.0 / dt_step))):
		ts._process(dt_step)
	var fat_in: float = ts.duel_slowdown_pct
	_check(fat_in > 15.0, "Wall-zone: prey builds fatigue inside zone (%.2f%%)" % fat_in)

	# Вылетаем далеко за цилиндр (r=30 -> x=80) и зависаем (vel=0)
	var score_before_out: int = ts.orange_score
	var blue_before_out: int = ts.blue_score
	fake_drone.position = Vector3(80.0, 30.0, 0.0)
	fake_drone.velocity = Vector3.ZERO
	fake_proxy.position = Vector3(70.0, 30.0, 0.0)
	for _i in range(int(round(4.0 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.orange_score < score_before_out and ts.blue_score < blue_before_out,
		"Wall-zone (infinite): outside depth drains points from orange (%d->%d) and blue (%d->%d)" % [score_before_out, ts.orange_score, blue_before_out, ts.blue_score]
	)
	_check(
		ts.duel_fatigue_state == GameRules.DuelFatigueState.BUILDING and ts.duel_slowdown_pct > fat_in,
		"Wall-zone (infinite): hovering outside forbids rest and keeps building fatigue (%.2f%% -> %.2f%%)" % [fat_in, ts.duel_slowdown_pct]
	)

	# Возвращаемся внутрь цилиндра и зависаем -> через 3с задержка проходит и начинается восстановление
	fake_drone.position = Vector3(0.0, 30.0, 0.0)
	fake_proxy.position = Vector3(10.0, 30.0, 0.0)
	var fat_on_return: float = ts.duel_slowdown_pct
	for _i in range(int(round(4.5 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.duel_fatigue_state == GameRules.DuelFatigueState.RECOVERING and ts.duel_slowdown_pct < fat_on_return - 3.0,
		"Wall-zone (infinite): returning inside allows recovery (%.2f%% -> %.2f%%)" % [fat_on_return, ts.duel_slowdown_pct]
	)

	# 2.3 Отключённая зона (bounds.enabled = false)
	IO.set_active_arena_bounds_dict({
		"enabled": false,
		"shape": IO.BOUNDS_SHAPE_BOX,
		"pos": [0.0, 30.0, 0.0],
		"size": [40.0, 40.0, 40.0],
		"duel_zone_mode": IO.DUEL_ZONE_MODE_WALL
	})
	ts.start_match()
	_check(
		not ts.duel_wall_zone_active and not ts.is_any_duel_zone_active(),
		"Disabled bounds keeps duel_wall_zone_active == false"
	)

	# 2.4 Классический сужающийся шар ("shrink")
	ss.duel_infinite_time = false
	IO.set_active_arena_bounds_dict({
		"enabled": true,
		"shape": IO.BOUNDS_SHAPE_BOX,
		"pos": [5.0, 25.0, -5.0],
		"size": [200.0, 100.0, 200.0],
		"duel_zone_mode": IO.DUEL_ZONE_MODE_SHRINK,
		"shrink_r0": 90.0,
		"shrink_r_min": 20.0
	})
	ts.start_match()
	_check(
		ts.duel_zone_active and not ts.duel_wall_zone_active and
		ts.duel_zone_center.distance_to(Vector3(5.0, 25.0, -5.0)) < 0.01 and
		is_equal_approx(ts.duel_zone_r0, 90.0) and is_equal_approx(ts.duel_zone_r_min, 20.0),
		"Classic shrink mode reads bounds pos/shrink_r0/shrink_r_min cleanly"
	)
	ts.match_time = ts.match_duration * 0.5
	ts._process(dt_step)
	_check(
		ts.duel_zone_radius < 90.0 and ts.duel_zone_radius >= 20.0,
		"Classic shrink sphere narrows during match (radius=%.2f)" % ts.duel_zone_radius
	)

	# Синхронизация сети _on_duel_zone_synced для shrink и wall
	ts._on_duel_zone_synced(Vector3(1.0, 2.0, 3.0), 75.0)
	_check(ts.duel_zone_active and not ts.duel_wall_zone_active, "_on_duel_zone_synced(r0>0) activates shrink zone")
	IO.set_active_arena_bounds_dict({
		"enabled": true,
		"shape": IO.BOUNDS_SHAPE_SPHERE,
		"pos": [0.0, 30.0, 0.0],
		"size": [80.0, 60.0, 80.0],
		"duel_zone_mode": IO.DUEL_ZONE_MODE_WALL
	})
	ts._on_duel_zone_synced(Vector3.ZERO, 0.0)
	_check(not ts.duel_zone_active and ts.duel_wall_zone_active, "_on_duel_zone_synced(0) keeps duel_wall_zone_active in wall mode")

	# 2.5 Адаптация ИИ бота (BotBrain) под 3 формы стены-зоны и shrink
	var bot := BotBrainScript.new()
	var bot_proxy := FakeOpponentProxy.new()
	bot_proxy.team = "orange"
	bot_proxy.peer_id = 3
	bot.setup(bot_proxy, 2, 0)
	root.add_child(bot_proxy)
	root.add_child(bot)
	created_nodes.append(bot_proxy)
	created_nodes.append(bot)
	bot._human = fake_drone
	bot._ts = ts

	ss.duel_infinite_time = false
	for shape in [IO.BOUNDS_SHAPE_BOX, IO.BOUNDS_SHAPE_SPHERE, IO.BOUNDS_SHAPE_CYLINDER]:
		IO.set_active_arena_bounds_dict({
			"enabled": true,
			"shape": shape,
			"pos": [0.0, 40.0, 0.0],
			"size": [80.0, 60.0, 70.0],
			"rot": [0.0, 20.0, 0.0],
			"ceiling": true,
			"duel_zone_mode": IO.DUEL_ZONE_MODE_WALL
		})
		ts.start_match()
		# Добыча бот снаружи -> возвращается внутрь, отдых запрещён
		bot_proxy.team = "orange"
		bot.team = "orange"
		fake_drone.current_team = "blue"
		fake_drone.position = Vector3(0.0, 40.0, 0.0)
		fake_drone.velocity = Vector3.ZERO
		bot._pos = Vector3(120.0, 40.0, 0.0)
		ts.duel_slowdown_pct = 35.0
		ts.duel_tag_cooldown = 0.0
		bot._duel_resting = true
		bot._think_duel()
		_check(
			not bot._duel_resting and IO.is_point_inside_bounds(bot._desired, 0.5),
			"[%s bot prey] outside wall-zone: forbids rest and steers inward" % shape
		)

		# Добыча бот внутри -> при высокой усталости и далёком охотнике входит в отдых
		bot._pos = Vector3(0.0, 40.0, 0.0)
		fake_drone.position = Vector3(30.0, 40.0, 0.0)
		fake_drone.velocity = Vector3.ZERO
		bot._duel_resting = false
		bot._think_duel()
		_check(
			bot._duel_resting,
			"[%s bot prey] inside wall-zone with far hunter: enters rest" % shape
		)

		# Охотник бот: если игрок убежал очень далеко (> 25 м за границу), охотник не улетает в бесконечность
		bot_proxy.team = "blue"
		bot.team = "blue"
		fake_drone.current_team = "orange"
		fake_drone.position = Vector3(500.0, 40.0, 0.0)
		bot._pos = Vector3(0.0, 40.0, 0.0)
		bot._think_duel()
		_check(
			IO.is_point_inside_bounds(bot._desired, 0.5),
			"[%s bot hunter] clamps desired inside zone when prey is >25m outside" % shape
		)

	# Бот в режиме shrink
	IO.set_active_arena_bounds_dict({
		"enabled": true,
		"shape": IO.BOUNDS_SHAPE_BOX,
		"pos": [0.0, 30.0, 0.0],
		"size": [200.0, 100.0, 200.0],
		"duel_zone_mode": IO.DUEL_ZONE_MODE_SHRINK,
		"shrink_r0": 40.0,
		"shrink_r_min": 15.0
	})
	ts.start_match()
	bot_proxy.team = "orange"
	bot.team = "orange"
	fake_drone.current_team = "blue"
	fake_drone.position = Vector3(0.0, 30.0, 0.0)
	bot._pos = Vector3(80.0, 30.0, 0.0)
	bot._duel_resting = true
	bot._think_duel()
	_check(
		not bot._duel_resting and bot._desired.distance_to(ts.duel_zone_center) <= ts.duel_zone_radius,
		"[shrink bot prey] outside shrink sphere: forbids rest and aims back inside sphere"
	)

	# Очистка
	if using_real_ss and is_instance_valid(ss):
		ss.duel_slowdown_max_pct = prev_ss_max_pct
		ss.duel_slowdown_ramp_sec = prev_ss_ramp_sec
		ss.duel_infinite_time = prev_ss_inf
	ts.reset_match()
	for n in created_nodes:
		if is_instance_valid(n):
			n.free()
	await process_frame
