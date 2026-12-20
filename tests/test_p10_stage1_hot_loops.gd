extends SceneTree

# ==============================================================================
# test_p10_stage1_hot_loops.gd:
# Проверка оптимизаций Этапа 1 П10:
# 1. MatchManager.tick() эмитит timer_changed только при смене отображаемой секунды
#    и переиспользует буферы таймеров респауна/неуязвимости.
# 2. Ленивые кэши _get_nm() / _get_sfx() в drone.gd, freeze_net_bridge.gd,
#    freeze_solo_controller.gd безопасно работают вне дерева.
# 3. В drone.gd снижен _steal_request_cooldown до 0.15 с и убраны ежетиковые вызовы
#    set_pad_axis_mapping / get_mode_cfg.
# 4. В stats_service.gd троттлится _detect_input_mode() с интервалом 0.25 с.
# ==============================================================================

const MatchManagerScript := preload("res://game/match_manager.gd")
const FreezeNetBridgeScript := preload("res://scripts/world/freeze_net_bridge.gd")
const FreezeSoloControllerScript := preload("res://scripts/world/freeze_solo_controller.gd")
const StatsServiceScript := preload("res://scripts/autoload/stats_service.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")

var _failed: int = 0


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
	_test_match_manager_timer_dedup()
	_test_freeze_controllers_lazy_sfx()
	_test_drone_hot_loop_guards()
	_test_stats_service_throttle()
	if _failed == 0:
		print("✅ PASS: test_p10_stage1_hot_loops")
		quit(0)
	else:
		printerr("❌ FAIL: test_p10_stage1_hot_loops (%d ошибок)" % _failed)
		quit(1)


func _test_match_manager_timer_dedup() -> void:
	var mm := MatchManagerScript.new()
	var emissions: Array[float] = []
	mm.timer_changed.connect(func(rem: float) -> void: emissions.append(rem))

	mm.phase = GameRulesScript.MatchPhase.PRE_MATCH_COUNTDOWN
	mm._phase_timer = 3.0
	mm._last_emitted_timer_sec = -9999

	# 10 тиков по 0.05 с -> таймер идёт 3.0 -> 2.5 (ceil всегда 3) => 1 сигнал
	for i in range(10):
		mm.tick(0.05)
	_check(emissions.size() == 1, "PRE_MATCH_COUNTDOWN: ожидался 1 сигнал за 0.5 с, получено %d" % emissions.size())

	# Ещё 11 тиков по 0.05 с -> пересекаем границу 2.0 (ceil меняется с 3 на 2) => 2 сигнала
	for i in range(11):
		mm.tick(0.05)
	_check(emissions.size() == 2, "PRE_MATCH_COUNTDOWN: ожидалось 2 сигнала после перехода на 2 с, получено %d" % emissions.size())

	# Проверка переиспользования буферов
	mm._respawn_timers[101] = 0.05
	mm._invincibility_timers[102] = 0.05
	mm.tick(0.1)
	_check(not mm._respawn_timers.has(101), "Таймер респауна должен удаляться через _ready_ids_buf")
	_check(not mm._invincibility_timers.has(102), "Таймер неуязвимости должен удаляться через _inv_done_buf")

	# После reset() сигнал снова должен эмититься
	mm.reset()
	mm.phase = GameRulesScript.MatchPhase.GOAL_PAUSED
	mm._goal_pause_timer = 2.5
	mm.tick(0.01)
	_check(emissions.size() == 3, "После reset() таймер должен снова эмитить сигнал")

	# Бесконечный таймер (-1.0) должен эмититься только один раз
	var prev_play_mode: int = GameRulesScript.play_mode
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	mm.reset()
	mm.phase = GameRulesScript.MatchPhase.PLAYING
	for i in range(5):
		mm.tick(0.05)
	GameRulesScript.play_mode = prev_play_mode
	_check(emissions.size() == 4, "Бесконечный таймер должен эмититься 1 раз, получено %d" % (emissions.size() - 3))
	mm.free()


func _test_freeze_controllers_lazy_sfx() -> void:
	var bridge := FreezeNetBridgeScript.new()
	_check(bridge.has_method("_get_sfx"), "FreezeNetBridge должен иметь _get_sfx()")
	_check(bridge._get_sfx() == null, "FreezeNetBridge._get_sfx() вне дерева должен вернуть null")
	_check("_bot_brains_by_proxy_id" in bridge, "FreezeNetBridge должен кэшировать привязку BotBrain")
	bridge.free()

	var solo := FreezeSoloControllerScript.new()
	_check(solo.has_method("_get_sfx"), "FreezeSoloController должен иметь _get_sfx()")
	_check(solo._get_sfx() == null, "FreezeSoloController._get_sfx() вне дерева должен вернуть null")
	solo.free()


func _test_drone_hot_loop_guards() -> void:
	var src: String = _read_text("res://drone.gd")
	_check(src.length() > 0, "Не удалось прочитать res://drone.gd")
	_check(src.contains("func _get_nm() -> Node:"), "В drone.gd должен быть _get_nm()")
	_check(src.contains("func _get_sfx() -> Node:"), "В drone.gd должен быть _get_sfx()")
	_check(src.contains("_steal_request_cooldown = 0.15"), "В drone.gd _steal_request_cooldown должен быть 0.15")
	_check(not src.contains("_steal_request_cooldown = 0.5"), "В drone.gd не должно оставаться _steal_request_cooldown = 0.5")
	_check(src.contains("_last_pad_map_router"), "В drone.gd должно быть кэширование маппинга осей пульта")
	_check(src.contains("_cached_mode_id"), "В drone.gd должно быть кэширование carrier_slowdown по current_mode")


func _test_stats_service_throttle() -> void:
	var svc := StatsServiceScript.new()
	_check("INPUT_MODE_DETECT_INTERVAL_SEC" in svc, "StatsService должен иметь INPUT_MODE_DETECT_INTERVAL_SEC")
	_check(is_equal_approx(float(svc.get("INPUT_MODE_DETECT_INTERVAL_SEC")), 0.25), "Интервал троттлинга должен быть 0.25 с")
	_check("_input_mode_probe_acc" in svc, "StatsService должен иметь аккумулятор _input_mode_probe_acc")
	svc.free()
