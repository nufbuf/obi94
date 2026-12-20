extends SceneTree

# ==============================================================================
# test_match_manager.gd: Тестирование фаз матча, таймеров, голов и Golden Goal (ТЗ Задача E/F, §14.5)
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const MatchManagerScript = preload("res://game/match_manager.gd")

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING MATCH MANAGER & FLOW")
	print("=".repeat(50))

	var mm = MatchManagerScript.new()
	root.add_child(mm)

	# 1. Сброс и начальное состояние
	mm.reset()
	assert(mm.phase == GameRules.MatchPhase.LOBBY, "Initial phase must be LOBBY")
	assert(mm.blue_score == 0 and mm.orange_score == 0, "Initial score must be 0:0")
	assert(not mm.is_active(), "Match must not be active in LOBBY")
	print("✓ 1. Initial phase is LOBBY, scores 0:0")

	# 2. Ready Check
	mm.start_ready_check()
	assert(mm.phase == GameRules.MatchPhase.READY_CHECK, "Phase must be READY_CHECK")
	mm.tick(GameRules.READY_CHECK_TIMEOUT_SEC + 0.1)
	assert(mm.phase == GameRules.MatchPhase.PRE_MATCH_COUNTDOWN, "Must transition to PRE_MATCH_COUNTDOWN after timeout")
	print("✓ 2. Ready check transitions to PRE_MATCH_COUNTDOWN")

	# 3. Pre-Match Countdown -> PLAYING
	mm.tick(GameRules.PRE_MATCH_FREE_FLIGHT_SEC + 0.1)
	assert(mm.phase == GameRules.MatchPhase.PLAYING, "Must transition to PLAYING after free flight countdown")
	assert(mm.is_active(), "Match must be active in PLAYING phase")
	print("✓ 3. Free flight countdown transitions to PLAYING")

	# 4. Гол в основное время и 5-секундная пауза
	mm.on_goal_scored("blue")
	assert(mm.blue_score == 1, "Blue score must be 1")
	assert(mm.phase == GameRules.MatchPhase.GOAL_PAUSED, "Phase must be GOAL_PAUSED after goal")
	assert(not mm.is_active(), "Match is not active during GOAL_PAUSED")

	# Пауза истекает (празднование 2с + реплей + отсчет 5с)
	mm.tick(GameRules.GOAL_CELEBRATION_SEC + GameRules.REPLAY_MAX_SEC + GameRules.POST_GOAL_PAUSE_SEC + 0.1)
	assert(mm.phase == GameRules.MatchPhase.PLAYING, "Must return to PLAYING after celebration and post-goal pause")
	assert(mm.is_active(), "Match must be active again")
	print("✓ 4. Goal increments score, triggers celebration + GOAL_PAUSED, returns to PLAYING")

	# 5. Смерть, задержка респауна и неуязвимость
	var peer_id = 101
	mm.register_player(peer_id)
	assert(mm.is_alive(peer_id), "Player must be alive after register")
	assert(mm.on_damage_request(peer_id), "Damage should be accepted when alive")

	mm.on_player_died(peer_id)
	assert(not mm.is_alive(peer_id), "Player must not be alive after death")
	assert(not mm.on_damage_request(peer_id), "Dead player cannot take damage")

	var respawned = [false]
	mm.player_respawn_ready.connect(func(pid): if pid == peer_id: respawned[0] = true)
	for i in range(41):
		mm.tick(0.1)
	assert(respawned[0], "Player must receive respawn signal")
	assert(mm.is_alive(peer_id), "Player is alive again")
	assert(mm.is_invincible(peer_id), "Player must have post-respawn invincibility")
	assert(not mm.on_damage_request(peer_id), "Invincible player cannot take damage")

	for i in range(25):
		mm.tick(0.1)
	assert(not mm.is_invincible(peer_id), "Invincibility expires")
	assert(mm.on_damage_request(peer_id), "Damage accepted after invincibility")
	print("✓ 5. Player death, respawn timer and invincibility verified")

	# 6. Овертайм и Golden Goal
	# Сравниваем счёт (1:1)
	mm.on_goal_scored("orange")
	mm.tick(GameRules.GOAL_CELEBRATION_SEC + GameRules.REPLAY_MAX_SEC + GameRules.POST_GOAL_PAUSE_SEC + 0.1)
	assert(mm.blue_score == 1 and mm.orange_score == 1, "Scores tied 1:1")

	# Истечение основного времени при ничьей переводит в OVERTIME
	var mode_cfg = GameRules.get_mode_cfg(GameRules.current_mode)
	var duration = mode_cfg.get("match_duration", 300.0)
	mm.tick(duration + 10.0)
	assert(mm.phase == GameRules.MatchPhase.OVERTIME, "Tied match at expiration must enter OVERTIME")

	# Золотой гол в овертайме
	var match_ended = [false]
	var winner_result = [""]
	mm.match_ended_signal.connect(func(winner, _b, _o):
		match_ended[0] = true
		winner_result[0] = winner
	)
	mm.on_goal_scored("blue")
	assert(mm.phase == GameRules.MatchPhase.ENDED, "Goal in OVERTIME must end match immediately")
	assert(match_ended[0], "match_ended_signal must be emitted")
	assert(winner_result[0] == "blue", "Winner must be blue")
	print("✓ 6. Tied match enters OVERTIME, Golden Goal immediately ends match")

	mm.queue_free()

	print("\n" + "=".repeat(50))
	print("🎉 ALL MATCH MANAGER TESTS PASSED!")
	print("=".repeat(50))
	quit(0)
