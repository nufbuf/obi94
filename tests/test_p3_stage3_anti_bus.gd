# tests/test_p3_stage3_anti_bus.gd
extends SceneTree

const GameRules = preload("res://autoload/game_rules.gd")
const AntiBusTracker = preload("res://game/anti_bus_tracker.gd")
const BallController = preload("res://game/ball_controller.gd")
const PlayerState = preload("res://game/player_state.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const BotBrainScript = preload("res://scripts/bots/bot_brain.gd")
const SoloSetupScreenScript = preload("res://ui/solo_setup_screen.gd")
const LobbyScreenScript = preload("res://scripts/ui/lobby_screen.gd")


class FakeProxy extends RemoteDroneProxyScript:
	var is_armed: bool = true

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)


func _step_n(tracker: AntiBusTracker, steps: int, dt: float, mode: int, active: bool, ball_pos: Vector3, drones: Array) -> Dictionary:
	var all_pushes: Array = []
	var last_res: Dictionary = {}
	for _i in range(steps):
		last_res = tracker.step(dt, mode, active, ball_pos, drones)
		for p in last_res.get("pushes", []):
			all_pushes.append(p)
	return {"res": last_res, "pushes": all_pushes}


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	print("=== Test P3 Stage 3: Anti-Bus Rules, Bot Roles & UI ===")
	var saved_ab_mode: int = GameRules.anti_bus_mode
	var saved_phase: int = GameRules.current_phase
	var saved_touch_r: float = GameRules.player_touch_radius

	# 1. Регистрация стандартных ворот (blue на -40 смотрит на +Z, orange на +40 смотрит на -Z)
	var xf_blue := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 12.5, -40.0))
	var xf_orange := Transform3D(Basis.IDENTITY, Vector3(0.0, 12.5, 40.0))
	GameRules.register_goal_pocket("blue", xf_blue, Vector3(3.2, 3.2, 1.8))
	GameRules.register_goal_pocket("orange", xf_orange, Vector3(3.2, 3.2, 1.8))

	_check(GameRules.clamp_anti_bus_mode(-1) == GameRules.AntiBusMode.LIMIT_ONE_GK, "clamp min")
	_check(GameRules.clamp_anti_bus_mode(99) == GameRules.AntiBusMode.SHRINK_TACKLE, "clamp max")
	_check(GameRules.get_anti_bus_mode_title(0) == "Лимит 1 вратарь", "title 0")
	_check(GameRules.get_anti_bus_mode_title(1) == "Правило 4 секунд", "title 1")
	_check(GameRules.get_anti_bus_mode_title(2) == "Сжатие отбора", "title 2")
	_check(not GameRules.get_anti_bus_mode_desc(0).is_empty(), "desc 0")
	print("✓ Test 1: GameRules AntiBus enum, clamp & descriptions")

	# 2. Режим 0 (LIMIT_ONE_GK): спавн-грейс 4.0 с, досрочное снятие, 1 вратарь ОК, 2-й получает фол
	var tr := AntiBusTracker.new()
	var shelf_pos := Vector3(-2.15, 13.25, -40.15) # ~2.28 м от ворот
	var far_pos := Vector3(0.0, 7.5, 0.0)
	var ball_far := Vector3(0.0, 7.5, 25.0)
	var d1 := {"id": 1, "peer_id": 1, "team": "blue", "pos": shelf_pos, "is_dead": false, "is_armed": true}
	var d2 := {"id": 2, "peer_id": 2, "team": "blue", "pos": Vector3(2.15, 13.25, -40.15), "is_dead": false, "is_armed": true}

	# 3.5 с на полке спавна — спавн-грейс держит, фолов и сжатия нет
	var out_grace := _step_n(tr, 35, 0.1, GameRules.AntiBusMode.LIMIT_ONE_GK, true, ball_far, [d1, d2])
	_check(out_grace["pushes"].is_empty(), "No push during 4s spawn grace")
	_check(not tr.is_fouled(1) and not tr.is_fouled(2), "No foul during spawn grace")
	_check(not tr.is_tackle_shrunk(2), "No shrink during spawn grace")

	# Досрочное снятие грейса у d1 при вылете за exit_r (7.25 м) и возврате 1 вратарём
	d1["pos"] = Vector3(0.0, 12.5, -31.0) # 9.0 м > 7.25 м
	tr.step(0.1, GameRules.AntiBusMode.LIMIT_ONE_GK, true, ball_far, [d1])
	d1["pos"] = Vector3(0.0, 12.5, -36.0) # 4.0 м <= 6.5 м
	var out_gk1 := _step_n(tr, 100, 0.1, GameRules.AntiBusMode.LIMIT_ONE_GK, true, ball_far, [d1])
	_check(out_gk1["pushes"].is_empty(), "1 GK can stay 10s without push")
	_check(not tr.is_fouled(1), "1 GK must not be fouled")
	_check(is_equal_approx(tr.get_effective_steal_radius(1, 1.5), 1.5), "1 GK keeps full 1.5m tackle radius")
	_check(tr.get_player_hud_state(1)["status"] == GameRules.AntiBusStatus.GK_OK, "1 GK HUD status is GK_OK")

	# 2-й защитник влетает в зону -> у обоих сжимается отбор (0.55 м), за 3.0 с 2-й получает фол
	d2["pos"] = Vector3(0.0, 12.5, -31.0) # снять остаток грейса
	tr.step(0.1, GameRules.AntiBusMode.LIMIT_ONE_GK, true, ball_far, [d1, d2])
	d2["pos"] = Vector3(1.0, 12.5, -36.0)
	tr.step(0.5, GameRules.AntiBusMode.LIMIT_ONE_GK, true, ball_far, [d1, d2])
	_check(tr.is_tackle_shrunk(1) and tr.is_tackle_shrunk(2), "Both defenders shrink tackle to 0.55m when 2+ in crease")
	_check(is_equal_approx(tr.get_effective_steal_radius(1, 1.5), 0.55), "Shrunk tackle radius must be 0.55m")

	# Проверка гистерезиса (6.9 м > 6.5 м, но <= 7.25 м не сбрасывает зону) и leaky bucket
	d2["pos"] = Vector3(0.0, 12.5, -33.1) # 6.9 м
	tr.step(0.5, GameRules.AntiBusMode.LIMIT_ONE_GK, true, ball_far, [d1, d2])
	_check(tr.get_player_hud_state(2)["status"] == GameRules.AntiBusStatus.WARNING, "Hysteresis keeps d2 in zone at 6.9m")

	# Короткий вылет за 7.25 м на 0.5 с и возврат — leaky-bucket не обнуляет таймер мгновенно
	d2["pos"] = far_pos
	tr.step(0.5, GameRules.AntiBusMode.LIMIT_ONE_GK, true, ball_far, [d1, d2])
	d2["pos"] = Vector3(1.0, 12.5, -36.0)
	var out_foul := _step_n(tr, 25, 0.1, GameRules.AntiBusMode.LIMIT_ONE_GK, true, ball_far, [d1, d2])
	_check(tr.is_fouled(2), "2nd defender gets foul after accumulating 3.0s")
	_check(not tr.is_fouled(1), "1st GK remains clean")
	_check(out_foul["pushes"].size() >= 1, "Foul generates push impulse")
	var push_vec: Vector3 = out_foul["pushes"][0]["impulse"]
	_check(push_vec.z > 5.0, "Blue push impulse pushes out toward +Z field, got %s" % str(push_vec))
	_check(is_equal_approx(tr.get_effective_steal_radius(2, 1.5), 0.0), "Fouled defender steal radius must be 0.0")
	print("✓ Test 2: LIMIT_ONE_GK (spawn grace, 1 GK OK, 2+ shrink & foul, hysteresis & leaky bucket)")

	# 3. Режим 1 (FOUR_SEC_RULE): тик у 1 защитника, пауза при мяче < 10 м, затем фол
	tr.reset_all()
	var g1 := {"id": 11, "peer_id": 11, "team": "orange", "pos": far_pos, "is_dead": false, "is_armed": true}
	tr.step(0.1, GameRules.AntiBusMode.FOUR_SEC_RULE, true, Vector3.ZERO, [g1]) # снять грейс
	g1["pos"] = Vector3(0.0, 12.5, 37.0) # 3.0 м от orange ворот (<= 5.5 м)
	_step_n(tr, 25, 0.1, GameRules.AntiBusMode.FOUR_SEC_RULE, true, Vector3.ZERO, [g1]) # 2.5 с
	_check(tr.get_player_hud_state(11)["status"] == GameRules.AntiBusStatus.WARNING, "4s rule warning after 2.5s")
	# Подлетает мяч ближе 10 м -> пауза таймера
	_step_n(tr, 30, 0.1, GameRules.AntiBusMode.FOUR_SEC_RULE, true, Vector3(0.0, 12.5, 32.0), [g1]) # мяч в 8 м
	_check(not tr.is_fouled(11), "4s rule pauses when ball < 10m")
	_check(tr.get_player_hud_state(11)["status"] == GameRules.AntiBusStatus.PAUSED_BALL, "4s rule HUD shows PAUSED_BALL")
	# Мяч уходит -> добирает оставшиеся ~1.5 с и получает фол 2.5 с
	var out_4s := _step_n(tr, 20, 0.1, GameRules.AntiBusMode.FOUR_SEC_RULE, true, Vector3.ZERO, [g1])
	_check(tr.is_fouled(11), "4s rule triggers foul after ball leaves 10m")
	_check(out_4s["pushes"].size() == 1 and out_4s["pushes"][0]["impulse"].z < -5.0, "Orange push points toward -Z")
	print("✓ Test 3: FOUR_SEC_RULE (solo tick, <10m ball pause, foul & push)")

	# 4. Режим 2 (SHRINK_TACKLE): без фолов и импульсов, только сжатие отбора при 2+ в 7.0 м
	tr.reset_all()
	var s1 := {"id": 21, "peer_id": 21, "team": "blue", "pos": far_pos, "is_dead": false, "is_armed": true}
	var s2 := {"id": 22, "peer_id": 22, "team": "blue", "pos": far_pos, "is_dead": false, "is_armed": true}
	tr.step(0.1, GameRules.AntiBusMode.SHRINK_TACKLE, true, ball_far, [s1, s2]) # снять грейс
	s1["pos"] = Vector3(0.0, 12.5, -34.0) # 6.0 м <= 7.0 м
	_step_n(tr, 50, 0.1, GameRules.AntiBusMode.SHRINK_TACKLE, true, ball_far, [s1])
	_check(is_equal_approx(tr.get_effective_steal_radius(21, 1.5), 1.5), "1 defender in SHRINK_TACKLE keeps 1.5m")
	s2["pos"] = Vector3(1.5, 12.5, -34.5)
	var out_shrink := _step_n(tr, 100, 0.1, GameRules.AntiBusMode.SHRINK_TACKLE, true, ball_far, [s1, s2])
	_check(out_shrink["pushes"].is_empty(), "SHRINK_TACKLE never pushes")
	_check(not tr.is_fouled(21) and not tr.is_fouled(22), "SHRINK_TACKLE never fouls")
	_check(is_equal_approx(tr.get_effective_steal_radius(21, 1.5), 0.55), "2 defenders in SHRINK_TACKLE shrink to 0.55m")
	_check(tr.get_player_hud_state(21)["status"] == GameRules.AntiBusStatus.SHRUNK, "HUD shows SHRUNK")
	print("✓ Test 4: SHRINK_TACKLE (no fouls/pushes, 0.55m shrink on 2+)")

	# 5. Кастомные повёрнутые ворота (90 градусов вокруг Y: локальный -Z = +X)
	var xf_rot := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-30.0, 10.0, 15.0))
	GameRules.register_goal_pocket("blue", xf_rot, Vector3(3.2, 3.2, 1.8))
	var push_rot: Vector3 = GameRules.get_goal_push_direction(Vector3(-28.0, 10.0, 15.0), "blue")
	_check(push_rot.x > 0.85, "Rotated custom goal push must point along -xf.basis.z (+X), got %s" % str(push_rot))

	# Неактивная фаза матча сбрасывает таймеры
	_step_n(tr, 5, 0.1, GameRules.AntiBusMode.FOUR_SEC_RULE, false, Vector3.ZERO, [g1])
	_check(not tr.is_fouled(11) and tr.get_player_hud_state(11)["status"] == GameRules.AntiBusStatus.NONE, "Inactive phase resets status")
	print("✓ Test 5: Custom rotated goals & inactive match phase reset")

	# Возвращаем стандартные ворота для теста BallController
	GameRules.register_goal_pocket("blue", xf_blue, Vector3(3.2, 3.2, 1.8))
	GameRules.register_goal_pocket("orange", xf_orange, Vector3(3.2, 3.2, 1.8))

	# 6. Интеграция с BallController: фол блокирует _can_pickup/_can_steal, сжатие режет радиус _find_closest_opponent
	GameRules.current_phase = GameRules.MatchPhase.PLAYING
	GameRules.anti_bus_mode = GameRules.AntiBusMode.LIMIT_ONE_GK
	GameRules.player_touch_radius = 1.50
	var ball := BallController.new()
	root.add_child(ball)

	var carrier_orange := FakeProxy.new()
	carrier_orange.team = "orange"
	carrier_orange.net_peer_id = 50
	carrier_orange.peer_id = 50
	carrier_orange.player_state = PlayerState.new()
	root.add_child(carrier_orange)
	carrier_orange.global_position = Vector3(0.0, 12.5, -36.0)

	var def_gk := FakeProxy.new()
	def_gk.team = "blue"
	def_gk.net_peer_id = 51
	def_gk.peer_id = 51
	def_gk.player_state = PlayerState.new()
	root.add_child(def_gk)
	def_gk.global_position = Vector3(0.0, 12.5, 0.0)

	var def_extra := FakeProxy.new()
	def_extra.team = "blue"
	def_extra.net_peer_id = 52
	def_extra.peer_id = 52
	def_extra.player_state = PlayerState.new()
	root.add_child(def_extra)
	def_extra.global_position = Vector3(0.0, 12.5, 0.0)

	ball.spawn_at(Vector3(0.0, 12.5, -36.0))
	ball._tick_anti_bus(0.1) # снять грейс пока на 0
	def_gk.global_position = Vector3(-1.2, 12.5, -36.0) # 1.2 м от мяча/носителя
	def_extra.global_position = Vector3(2.0, 12.5, -36.0)
	ball._tick_anti_bus(0.2) # оба в штрафной -> сжатие отбора до 0.55 м
	ball.pickup(carrier_orange)
	ball.global_position = carrier_orange.global_position
	carrier_orange.player_state.ball_protection_timer = 0.0
	_check(ball._find_closest_opponent("orange", 1.5) == null, "Shrunk defender at 1.2m cannot steal (radius 0.55m)")
	def_gk.global_position = Vector3(-0.45, 12.5, -36.0) # ближе 0.55 м
	_check(ball._find_closest_opponent("orange", 1.5) == def_gk, "Shrunk defender at 0.45m CAN steal")

	# Накапливаем фол для def_extra
	for _k in range(32):
		ball._tick_anti_bus(0.1)
	_check(ball.anti_bus.is_fouled(52), "BallController tracker marks extra defender fouled")
	_check(not ball._can_steal(def_extra), "Fouled defender cannot steal")
	ball.drop_at(Vector3(2.0, 12.5, -36.0))
	_check(not ball._can_pickup(def_extra), "Fouled defender cannot pick up free ball")
	print("✓ Test 6: BallController integration (tackle shrink & foul pickup/steal block)")

	# 7. BotBrain._compute_roles(): максимум 1 защитник на команду
	var test_bots: Array = []
	for idx in range(4):
		var b := BotBrainScript.new()
		b.team = "blue"
		b.pid = 100 + idx
		b.cfg = BotBrainScript.DIFF[2]
		b._pos = Vector3(float(idx), 12.5, -35.0 + float(idx) * 2.0)
		b._ball = ball
		test_bots.append(b)
	BotBrainScript._active_bots = test_bots
	var roles: Dictionary = test_bots[0]._compute_roles()
	var def_cnt: int = 0
	for p_key in roles:
		if int(roles[p_key]) == BotBrainScript.Role.DEFENDER:
			def_cnt += 1
	_check(def_cnt <= 1, "BotBrain must assign at most 1 DEFENDER per team (got %d)" % def_cnt)
	BotBrainScript._active_bots = []
	for b in test_bots:
		b.free()
	print("✓ Test 7: BotBrain._compute_roles() caps defenders to <= 1")

	# 8. UI smoke: SoloSetupScreen и LobbyScreen (без текстового описания, с тултипами на пунктах и без скролла)
	var solo_ui := SoloSetupScreenScript.new()
	root.add_child(solo_ui)
	solo_ui.size = Vector2(1280, 720)
	await process_frame
	var opt_solo: OptionButton = solo_ui.find_child("OptSoloAntiBusMode", true, false) as OptionButton
	_check(opt_solo != null and opt_solo.item_count == 3, "SoloSetupScreen must have 3-option anti-bus selector")
	_check(solo_ui.find_child("LblSoloAntiBusDesc", true, false) == null, "SoloSetupScreen must NOT have inline anti-bus description label")
	_check(not opt_solo.tooltip_text.is_empty(), "SoloSetupScreen anti-bus selector must have tooltip_text")
	for i in range(3):
		_check(opt_solo.get_popup().get_item_tooltip(i) == GameRules.get_anti_bus_mode_desc(i), "Solo popup item %d must have tooltip" % i)
	solo_ui.queue_free()

	var lobby_ui := LobbyScreenScript.new()
	root.add_child(lobby_ui)
	lobby_ui.size = Vector2(1280, 720)
	var opt_lobby: OptionButton = lobby_ui.find_child("OptLobbyAntiBusMode", true, false) as OptionButton
	_check(opt_lobby != null and opt_lobby.item_count == 3, "LobbyScreen must have 3-option anti-bus selector")
	_check(lobby_ui.find_child("LblLobbyAntiBusDesc", true, false) == null, "LobbyScreen must NOT have inline anti-bus description label")
	for i in range(3):
		_check(opt_lobby.get_popup().get_item_tooltip(i) == GameRules.get_anti_bus_mode_desc(i), "Lobby popup item %d must have tooltip" % i)
	var nm := root.get_node_or_null("NetworkManager")
	if nm != null:
		var saved_host: bool = bool(nm.is_host)
		var saved_nm_ab: int = int(nm.anti_bus_mode)
		var saved_pm: int = int(GameRules.play_mode)
		GameRules.play_mode = GameRules.PlayMode.FOOTBALL
		nm.is_host = false
		nm.anti_bus_mode = GameRules.AntiBusMode.FOUR_SEC_RULE
		lobby_ui.update_lobby_view()
		await process_frame
		_check(opt_lobby.disabled, "Guest must not edit anti-bus mode in lobby")
		_check(opt_lobby.selected == GameRules.AntiBusMode.FOUR_SEC_RULE, "Guest must see host anti-bus selection")
		_check(opt_lobby.tooltip_text.find("Правило 4 секунд") >= 0, "Guest must see anti-bus tooltip")
		var vbar: VScrollBar = null
		for sc in lobby_ui.find_children("", "ScrollContainer", true, false):
			if (sc as ScrollContainer).find_child("OptLobbyAntiBusMode", true, false) != null:
				vbar = (sc as ScrollContainer).get_v_scroll_bar()
				break
		if vbar != null:
			_check(not vbar.visible, "Lobby match settings must fit without vertical scrollbar at 1280x720 (page=%.1f, max=%.1f)" % [vbar.page, vbar.max_value])
		nm.is_host = saved_host
		nm.anti_bus_mode = saved_nm_ab
		GameRules.play_mode = saved_pm as GameRules.PlayMode
	lobby_ui.queue_free()
	print("✓ Test 8: SoloSetupScreen & LobbyScreen UI selectors, item tooltips & no-scroll verified")

	# Очистка
	GameRules.anti_bus_mode = saved_ab_mode
	GameRules.current_phase = saved_phase as GameRules.MatchPhase
	GameRules.player_touch_radius = saved_touch_r
	GameRules.unregister_goal_pockets()
	carrier_orange.queue_free()
	def_gk.queue_free()
	def_extra.queue_free()
	ball.queue_free()

	print("=== ALL STAGE 3 ANTI-BUS TESTS PASSED ===")
	quit(0)
