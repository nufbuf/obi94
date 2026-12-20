extends SceneTree

# ==============================================================================
# test_p10_stage2_bots_antibus.gd:
# Проверка оптимизаций Этапа 2 П10:
# 1. BotBrain: кэш полей cfg (обновляется через setter и setup()), сохранение
#    _doors_cache для BotFreezeBrain и выделение _airlock_doors без role/oneway.
# 2. BotBrain: шахматный делитель 60 Гц (spawn_idx & 1, накопление delta,
#    сброс _move_dt_acc при teleport_to), 2 итерации скольжения в _move.
# 3. BallController: аккумулятор _ab_acc >= 0.05 с (20 Гц), сброс при
#    reset_anti_bus_round() и spawn_at(), сохранение сигнатуры _tick_anti_bus(delta).
# 4. AntiBusTracker: переиспользование буферов (_states_buf, _pushes_buf,
#    _hud_states_buf, _result_buf), очистка при prune/reset и точные таймеры на 20 Гц.
# ==============================================================================

const BotBrainScript := preload("res://scripts/bots/bot_brain.gd")
const BallControllerScript := preload("res://game/ball_controller.gd")
const AntiBusTrackerScript := preload("res://game/anti_bus_tracker.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")

var _failed: int = 0


class CountingBot extends "res://scripts/bots/bot_brain.gd":
	var move_calls: int = 0
	var move_dts: Array[float] = []

	func _move(delta: float) -> void:
		move_calls += 1
		move_dts.append(delta)


class FakeBotProxy extends Node3D:
	var team: String = "blue"
	var peer_id: int = 10
	var is_dead: bool = false
	var health: float = 100.0
	var target_pos: Vector3 = Vector3.ZERO
	var target_vel: Vector3 = Vector3.ZERO
	var target_thr: float = 0.0
	var target_rot: Quaternion = Quaternion.IDENTITY
	var current_sticks: Vector4 = Vector4.ZERO
	var spawn_transform: Transform3D = Transform3D.IDENTITY
	var player_state = null


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_failed += 1


func _check(cond: bool, msg: String) -> bool:
	if cond:
		return true
	_fail(msg)
	return false


func _read_text(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text()
	f.close()
	return txt


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	await _test_bot_cfg_cache_and_doors()
	await _test_bot_staggered_60hz_move()
	_test_ball_controller_ab_accumulator()
	_test_anti_bus_tracker_buffer_reuse()
	_test_source_guards()
	if _failed == 0:
		print("✅ PASS: test_p10_stage2_bots_antibus")
		quit(0)
	else:
		printerr("❌ FAIL: test_p10_stage2_bots_antibus (%d ошибок)" % _failed)
		quit(1)


func _test_bot_cfg_cache_and_doors() -> void:
	var bot := BotBrainScript.new()
	var proxy := FakeBotProxy.new()
	bot.setup(proxy, 2, 3)
	_check(is_equal_approx(bot._cfg_speed, float(BotBrainScript.DIFF[2]["speed"])), "setup должен кэшировать _cfg_speed")
	_check(is_equal_approx(bot._cfg_accel, float(BotBrainScript.DIFF[2]["accel"])), "setup должен кэшировать _cfg_accel")
	_check(is_equal_approx(bot._cfg_think, float(BotBrainScript.DIFF[2]["think"])), "setup должен кэшировать _cfg_think")
	_check(bot._cfg_door_sense == int(BotBrainScript.DIFF[2]["door_sense"]), "setup должен кэшировать _cfg_door_sense")
	_check(bot._cfg_adapt == int(BotBrainScript.DIFF[2]["adapt"]), "setup должен кэшировать _cfg_adapt")

	# Прямое присваивание cfg должно обновлять кэш через сеттер
	bot.cfg = BotBrainScript.DIFF[0]
	_check(is_equal_approx(bot._cfg_speed, float(BotBrainScript.DIFF[0]["speed"])), "сеттер cfg должен обновлять _cfg_speed")
	_check(is_equal_approx(bot._cfg_think, float(BotBrainScript.DIFF[0]["think"])), "сеттер cfg должен обновлять _cfg_think")

	# Проверка разделения _doors_cache и _airlock_doors
	var d_airlock := Node3D.new()
	d_airlock.add_to_group("airlock_doors")
	var d_role := Node3D.new()
	d_role.add_to_group("airlock_doors")
	d_role.add_to_group("role_doors")
	var d_oneway := Node3D.new()
	d_oneway.add_to_group("airlock_doors")
	d_oneway.add_to_group("oneway_doors")
	var d_signal := Node3D.new()
	d_signal.add_to_group("signal_gates")

	root.add_child(d_airlock)
	root.add_child(d_role)
	root.add_child(d_oneway)
	root.add_child(d_signal)
	root.add_child(proxy)
	proxy.add_child(bot)
	await process_frame

	bot._refresh_doors_cache()
	_check(bot._doors_cache.has(d_airlock), "_doors_cache должен содержать airlock")
	_check(bot._doors_cache.has(d_role), "_doors_cache должен сохранять role_doors для BotFreezeBrain")
	_check(bot._doors_cache.has(d_oneway), "_doors_cache должен сохранять oneway_doors для BotFreezeBrain")
	_check(bot._doors_cache.has(d_signal), "_doors_cache должен содержать signal_gates")
	_check(bot._airlock_doors.has(d_airlock), "_airlock_doors должен содержать обычный airlock")
	_check(not bot._airlock_doors.has(d_role), "_airlock_doors должен исключать role_doors")
	_check(not bot._airlock_doors.has(d_oneway), "_airlock_doors должен исключать oneway_doors")
	_check(not bot._airlock_doors.has(d_signal), "_airlock_doors должен исключать signal_gates")

	proxy.queue_free()
	d_airlock.queue_free()
	d_role.queue_free()
	d_oneway.queue_free()
	d_signal.queue_free()
	await process_frame


func _test_bot_staggered_60hz_move() -> void:
	var prev_phase: int = GameRulesScript.current_phase
	var prev_mode: int = GameRulesScript.current_mode
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.PLAYING

	var fake_ball := Node3D.new()
	var ball_script := GDScript.new()
	ball_script.source_code = "extends Node3D\nvar _goal_seq: int = 0\nvar current_state: int = 0\nvar carrier = null\n"
	ball_script.reload()
	fake_ball.set_script(ball_script)
	root.add_child(fake_ball)

	var p_even := FakeBotProxy.new()
	var p_odd := FakeBotProxy.new()
	p_even.peer_id = 20
	p_odd.peer_id = 21
	var b_even := CountingBot.new()
	var b_odd := CountingBot.new()
	b_even.setup(p_even, 1, 0)
	b_odd.setup(p_odd, 1, 1)
	b_even._ball = fake_ball
	b_odd._ball = fake_ball
	b_even.set_physics_process(false)
	b_odd.set_physics_process(false)

	root.add_child(p_even)
	root.add_child(p_odd)
	p_even.add_child(b_even)
	p_odd.add_child(b_odd)
	await process_frame
	b_even.set_physics_process(false)
	b_odd.set_physics_process(false)
	b_even.move_calls = 0
	b_odd.move_calls = 0
	b_even.move_dts.clear()
	b_odd.move_dts.clear()
	b_even._move_tick = 0
	b_odd._move_tick = 0
	b_even._move_dt_acc = 0.0
	b_odd._move_dt_acc = 0.0

	# На 120 Гц за 10 тиков каждый бот вызывает _move ровно 5 раз, в противофазе
	var dt: float = 1.0 / 120.0
	var even_sum: float = 0.0
	var odd_sum: float = 0.0
	var prev_e: int = 0
	var prev_o: int = 0
	var both_moved_same_tick: bool = false
	for _i in range(10):
		b_even._physics_process(dt)
		b_odd._physics_process(dt)
		if b_even.move_calls > prev_e and b_odd.move_calls > prev_o:
			both_moved_same_tick = true
		prev_e = b_even.move_calls
		prev_o = b_odd.move_calls
	for d_val in b_even.move_dts:
		even_sum += d_val
	for d_val in b_odd.move_dts:
		odd_sum += d_val

	_check(b_even.move_calls == 5, "Чётный бот на 120 Гц должен двигаться 5 из 10 тиков, было %d" % b_even.move_calls)
	_check(b_odd.move_calls == 5, "Нечётный бот на 120 Гц должен двигаться 5 из 10 тиков, было %d" % b_odd.move_calls)
	_check(not both_moved_same_tick, "Чётный и нечётный боты должны двигаться в противофазе")
	_check(absf(even_sum + b_even._move_dt_acc - dt * 10.0) < 0.0001, "Суммарный move_dt чётного бота должен сохранять время")
	_check(absf(odd_sum + b_odd._move_dt_acc - dt * 10.0) < 0.0001, "Суммарный move_dt нечётного бота должен сохранять время")
	_check(is_equal_approx(b_odd._move_dt_acc, dt), "На 10-м тике у нечётного бота должен быть накоплен 1 dt")

	# teleport_to должен сбрасывать _move_dt_acc
	b_even._move_dt_acc = 0.008
	b_even.teleport_to(Vector3(1.0, 2.0, 3.0))
	_check(is_zero_approx(b_even._move_dt_acc), "teleport_to должен сбрасывать _move_dt_acc")

	p_even.queue_free()
	p_odd.queue_free()
	fake_ball.queue_free()
	GameRulesScript.current_phase = prev_phase
	GameRulesScript.current_mode = prev_mode
	await process_frame


func _test_ball_controller_ab_accumulator() -> void:
	var ball := BallControllerScript.new()
	_check(is_equal_approx(BallControllerScript.ANTI_BUS_TICK_INTERVAL, 0.05), "ANTI_BUS_TICK_INTERVAL должен быть 0.05 (20 Гц)")
	ball._ab_acc = 0.03
	ball.reset_anti_bus_round()
	_check(is_zero_approx(ball._ab_acc), "reset_anti_bus_round должен сбрасывать _ab_acc")
	ball._ab_acc = 0.04
	ball.spawn_at(Vector3.ZERO)
	_check(is_zero_approx(ball._ab_acc), "spawn_at должен сбрасывать _ab_acc")

	# Проверка переиспользования буферов на уровне полей
	_check(ball._ab_drones_info_buf is Array, "_ab_drones_info_buf должен существовать")
	_check(ball._ab_drone_by_id_buf is Dictionary, "_ab_drone_by_id_buf должен существовать")
	_check(ball._ab_entry_pool is Array, "_ab_entry_pool должен существовать")
	ball.free()


func _test_anti_bus_tracker_buffer_reuse() -> void:
	var xf_blue := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 12.5, -40.0))
	var xf_orange := Transform3D(Basis.IDENTITY, Vector3(0.0, 12.5, 40.0))
	GameRulesScript.register_goal_pocket("blue", xf_blue, Vector3(3.2, 3.2, 1.8))
	GameRulesScript.register_goal_pocket("orange", xf_orange, Vector3(3.2, 3.2, 1.8))

	var tr := AntiBusTrackerScript.new()
	var d1 := {"id": 101, "peer_id": 101, "team": "blue", "pos": Vector3(0.0, 12.5, 0.0), "is_dead": false, "is_armed": true}
	var d2 := {"id": 102, "peer_id": 102, "team": "blue", "pos": Vector3(0.0, 12.5, 0.0), "is_dead": false, "is_armed": true}

	# Снимаем спавн-грейс
	var r1: Dictionary = tr.step(0.05, GameRulesScript.AntiBusMode.LIMIT_ONE_GK, true, Vector3(0.0, 7.5, 25.0), [d1, d2])
	var st1_ref: Dictionary = r1["states"][101]
	d1["pos"] = Vector3(0.0, 12.5, -36.0)
	var r2: Dictionary = tr.step(0.05, GameRulesScript.AntiBusMode.LIMIT_ONE_GK, true, Vector3(0.0, 7.5, 25.0), [d1, d2])
	_check(is_same(r1, r2), "step должен переиспользовать _result_buf")
	_check(is_same(st1_ref, r2["states"][101]), "step должен переиспользовать _hud_states_buf[id]")

	# Второй защитник входит и получает фол за ~3.0 с на шаге 0.05 (20 Гц; 61 шаг учитывает точность float)
	d2["pos"] = Vector3(1.0, 12.5, -36.0)
	var foul_seen: bool = false
	for _i in range(61):
		var rr: Dictionary = tr.step(0.05, GameRulesScript.AntiBusMode.LIMIT_ONE_GK, true, Vector3(0.0, 7.5, 25.0), [d1, d2])
		if not rr["pushes"].is_empty():
			foul_seen = true
	_check(foul_seen and tr.is_fouled(102) and not tr.is_fouled(101), "На 20 Гц второй защитник должен получать фол за 3.0 с")

	# Удаление устаревшего дрона чистит _hud_states_buf
	tr.step(0.05, GameRulesScript.AntiBusMode.LIMIT_ONE_GK, true, Vector3(0.0, 7.5, 25.0), [d1])
	_check(not tr._entries.has(102) and not tr._hud_states_buf.has(102), "_prune_stale_entries должен чистить _hud_states_buf")

	tr.reset_all()
	_check(tr._entries.is_empty() and tr._hud_states_buf.is_empty(), "reset_all должен чистить _entries и _hud_states_buf")


func _test_source_guards() -> void:
	var bb_src := _read_text("res://scripts/bots/bot_brain.gd")
	_check(bb_src.contains("for _iter in range(2):"), "bot_brain._move должен использовать 2 итерации скольжения")
	_check(bb_src.contains("for dr in _airlock_doors:"), "bot_brain._move должен идти по _airlock_doors")
	_check(bb_src.contains("_door_check_t = 4.0"), "bot_brain должен обновлять _doors_cache раз в 4.0 с")

	var ab_src := _read_text("res://game/anti_bus_tracker.gd")
	_check(ab_src.contains("static func _cmp_enter_seq"), "AntiBusTracker должен использовать именованный компаратор вместо лямбды")
	_check(not ab_src.contains("func(a: Dictionary, b: Dictionary)"), "В AntiBusTracker не должно оставаться лямбд в sort_custom")
