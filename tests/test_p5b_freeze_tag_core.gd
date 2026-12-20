extends SceneTree

# ==============================================================================
# test_p5b_freeze_tag_core.gd: Юнит-тесты ядра правил «Заморозки» (П5б, Этап 2)
# Покрывает: конфигурацию, фазы раунда, фору убегающих, swept-касание,
# иммунитет охотника, двойную заморозку, разморозку (мульти-спасатель,
# grace + decay, post_unfreeze_invuln), 3 условия победы, тайбрейкер,
# on_player_left, и PlayerState (HP-реген + смерть без респауна + регресс Футбола).
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const PlayerStateScript := preload("res://game/player_state.gd")

var _cleanup_nodes: Array[Node] = []


func _restore_globals() -> void:
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY
	GameRulesScript.player_touch_radius = GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_restore_globals()
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	quit(1)


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_mgr(
		rounds: int = 2,
		round_sec: float = 120.0,
		unfreeze_sec: float = 5.0,
		countdown_sec: float = 5.0,
		headstart_sec: float = 3.0,
		end_pause_sec: float = 4.0
	) -> Node:
	var mgr: Node = FreezeTagManagerScript.new()
	mgr.configure(rounds, round_sec, unfreeze_sec)
	mgr.countdown_sec = countdown_sec
	mgr.runner_headstart_sec = headstart_sec
	mgr.round_end_pause_sec = end_pause_sec
	root.add_child(mgr)
	_cleanup_nodes.append(mgr)
	return mgr


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(60))
	print("   TESTING P5B STAGE 2: FREEZE TAG CORE RULES")
	print("=".repeat(60))

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	GameRulesScript.player_touch_radius = 1.5

	# --------------------------------------------------------------------------
	# 1. Конфигурация, клампинг, фазы раунда и смена ролей
	# --------------------------------------------------------------------------
	var mgr: Node = _make_mgr(99, 10.0, 99.0, 5.0, 3.0, 4.0)
	if not _assert(mgr.max_rounds == GameRulesScript.FREEZE_ROUNDS_MAX, "max_rounds clamp upper"):
		return
	if not _assert(absf(mgr.round_duration_sec - GameRulesScript.FREEZE_ROUND_TIME_MIN) < 0.001, "round_duration clamp lower"):
		return
	if not _assert(absf(mgr.unfreeze_sec - GameRulesScript.FREEZE_UNFREEZE_SEC_MAX) < 0.001, "unfreeze_sec clamp upper"):
		return

	mgr.configure(2, 60.0, 5.0)
	mgr.register_player(1, "blue")
	mgr.register_player(2, "orange")
	mgr.start_match("blue")

	if not _assert(mgr.phase == FreezeTagManagerScript.RoundPhase.ROUND_COUNTDOWN, "Starts in ROUND_COUNTDOWN"):
		return
	if not _assert(mgr.round_index == 1 and mgr.hunter_team == "blue", "Round 1 starts with blue hunters"):
		return
	if not _assert(mgr.is_hunter_locked() and mgr.is_runner_locked(), "Both teams locked during countdown"):
		return

	var headstart_events: Array[int] = []
	mgr.runner_headstart_ended.connect(func(r_idx: int, _ht: String): headstart_events.append(r_idx))

	mgr.tick(5.0)
	if not _assert(mgr.phase == FreezeTagManagerScript.RoundPhase.ROUND_PLAYING, "Transitions to ROUND_PLAYING after countdown"):
		return
	if not _assert(mgr.is_hunter_locked() and not mgr.is_runner_locked(), "Hunters locked during 3s headstart, runners free"):
		return

	# Во время форы касание НЕ замораживает
	mgr.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr.update_player_position(2, Vector3(0.5, 5.0, 0.0))
	mgr.tick(1.5)
	if not _assert(mgr.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.ALIVE, "No freeze during headstart"):
		return
	if not _assert(headstart_events.is_empty(), "Headstart not ended yet at 1.5s"):
		return

	# Добиваем оставшиеся 1.5с форы -> фора заканчивается и заморозка срабатывает
	mgr.tick(1.5)
	if not _assert(headstart_events == [1], "runner_headstart_ended must emit once"):
		return
	if not _assert(not mgr.is_hunter_locked(), "Hunters unlocked after headstart"):
		return
	if not _assert(mgr.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Runner frozen on contact after headstart"):
		return
	if not _assert(mgr.phase == FreezeTagManagerScript.RoundPhase.ROUND_END and mgr.last_round_winner == "blue" and mgr.last_round_reason == "all_runners_caught", "Round 1 ends with blue hunter win"):
		return

	# Пауза между раундами -> раунд 2 со сменой ролей (orange охотники)
	mgr.tick(4.0)
	if not _assert(mgr.phase == FreezeTagManagerScript.RoundPhase.ROUND_COUNTDOWN and mgr.round_index == 2 and mgr.hunter_team == "orange", "Round 2 flips hunter_team to orange"):
		return
	print("✓ 1. Config clamping, round phases, headstart lock, and role swap verified")

	# --------------------------------------------------------------------------
	# 2. Swept-касание и иммунитет охотника от заморозки
	# --------------------------------------------------------------------------
	var mgr2: Node = _make_mgr(2, 120.0, 5.0, 0.0, 0.0, 4.0)
	mgr2.register_player(10, "blue")
	mgr2.register_player(11, "blue")
	mgr2.register_player(20, "orange")
	mgr2.register_player(21, "orange")
	mgr2.start_match("blue")

	# Охотник 10 стартует в (-6, 5, 0), убегающий 20 стоит в (0, 5, 0), второй убегающий 21 далеко
	mgr2.update_player_position(10, Vector3(-6.0, 5.0, 0.0))
	mgr2.update_player_position(11, Vector3(-50.0, 5.0, 0.0))
	mgr2.update_player_position(20, Vector3(0.0, 5.0, 0.0))
	mgr2.update_player_position(21, Vector3(50.0, 5.0, 0.0))
	mgr2.tick(0.05) # фиксация prev_pos

	# За один кадр охотник 10 пролетает сквозь 20 из -6 в +6 (не останавливаясь внутри радиуса в конце)
	mgr2.update_player_position(10, Vector3(6.0, 5.0, 0.0))
	mgr2.tick(0.05)
	if not _assert(mgr2.get_player_status(20) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Swept touch must freeze runner tunneled through in 1 tick"):
		return
	if not _assert(mgr2.get_player_status(10) == FreezeTagManagerScript.PlayerStatus.ALIVE and mgr2.get_player_status(11) == FreezeTagManagerScript.PlayerStatus.ALIVE, "Hunters cannot be frozen"):
		return
	var p20_data: Dictionary = mgr2.get_player_data(20)
	if not _assert(p20_data["frozen_pos"].is_equal_approx(Vector3(0.0, 5.0, 0.0)), "frozen_pos saved at victim pos"):
		return
	# Попытка сдвинуть замороженного игнорируется
	mgr2.update_player_position(20, Vector3(99.0, 99.0, 99.0))
	if not _assert(mgr2.get_player_data(20)["pos"].is_equal_approx(Vector3(0.0, 5.0, 0.0)), "Frozen player position stays locked"):
		return
	print("✓ 2. Swept-segment touch, hunter immunity, and frozen position lock verified")

	# --------------------------------------------------------------------------
	# 3. Разморозка: одиночная, grace + decay, мульти-спасатель, пост-иммунитет
	# --------------------------------------------------------------------------
	var mgr3: Node = _make_mgr(2, 120.0, 5.0, 0.0, 0.0, 4.0)
	mgr3.register_player(1, "blue")   # hunter
	mgr3.register_player(2, "orange") # runner A (will be frozen)
	mgr3.register_player(3, "orange") # rescuer 1
	mgr3.register_player(4, "orange") # rescuer 2
	mgr3.start_match("blue")

	mgr3.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr3.update_player_position(2, Vector3(0.5, 5.0, 0.0))
	mgr3.update_player_position(3, Vector3(40.0, 5.0, 0.0))
	mgr3.update_player_position(4, Vector3(45.0, 5.0, 0.0))
	mgr3.tick(0.05) # заморозит #2 в (0.5, 5, 0)
	if not _assert(mgr3.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Setup: runner 2 frozen"):
		return

	# Уводим охотника далеко
	mgr3.update_player_position(1, Vector3(-50.0, 5.0, 0.0))
	mgr3.tick(0.05)

	# Спасатель 3 подлетает в радиус 2.8 м на 2.5 с -> прогресс 0.5
	mgr3.update_player_position(3, Vector3(2.0, 5.0, 0.0))
	mgr3.tick(2.5)
	var prog1: float = float(mgr3.get_player_data(2)["unfreeze_progress"])
	if not _assert(absf(prog1 - 0.5) < 0.02, "1 rescuer for 2.5s should give ~0.5 progress, got %.3f" % prog1):
		return

	# Спасатель 3 отлетает: первые 0.5с (grace) прогресс не падает
	mgr3.update_player_position(3, Vector3(20.0, 5.0, 0.0))
	mgr3.tick(0.4)
	var prog_grace: float = float(mgr3.get_player_data(2)["unfreeze_progress"])
	if not _assert(absf(prog_grace - prog1) < 0.001, "Progress must hold during 0.5s grace, got %.3f" % prog_grace):
		return

	# Ещё 1.1с без спасателя (0.1с остаток grace + 1.0с decay при скорости 0.5/5.0 = 0.1/с) -> спад на 0.1
	mgr3.tick(1.1)
	var prog_decayed: float = float(mgr3.get_player_data(2)["unfreeze_progress"])
	if not _assert(absf(prog_decayed - 0.4) < 0.02, "Progress after 1.0s decay should be ~0.4, got %.3f" % prog_decayed):
		return

	# ДВА спасателя (#3 и #4) ускоряют на (1 + 0.35)/5.0 = 0.27/с -> оставшиеся 0.6 за ~2.23с
	mgr3.update_player_position(3, Vector3(1.5, 5.0, 0.0))
	mgr3.update_player_position(4, Vector3(1.8, 5.0, 0.0))
	mgr3.tick(2.3)
	if not _assert(mgr3.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.ALIVE, "2 rescuers must unfreeze runner 2"):
		return
	var p2_inv: float = float(mgr3.get_player_data(2)["post_unfreeze_invuln"])
	if not _assert(p2_inv > 0.8 and p2_inv <= 1.0, "post_unfreeze_invuln must be set (~1.0s), got %.3f" % p2_inv):
		return

	# Повторная мгновенная заморозка во время 1с иммунитета НЕ срабатывает
	mgr3.update_player_position(1, Vector3(0.5, 5.0, 0.0))
	mgr3.update_player_position(2, Vector3(0.5, 5.0, 0.0))
	mgr3.tick(0.1)
	if not _assert(mgr3.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.ALIVE, "Post-unfreeze immunity blocks immediate re-freeze"):
		return
	# После истечения иммунитета заморозка срабатывает
	mgr3.tick(1.0)
	if not _assert(mgr3.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Runner can be frozen after post_unfreeze_invuln expires"):
		return
	print("✓ 3. Unfreeze rate, 0.5s grace + 0.5x decay, multi-rescuer bonus, and 1s immunity verified")

	# --------------------------------------------------------------------------
	# 4. Двойная заморозка (заморозки обрабатываются ДО разморозок)
	# --------------------------------------------------------------------------
	var mgr4: Node = _make_mgr(2, 120.0, 5.0, 0.0, 0.0, 4.0)
	mgr4.register_player(1, "blue")   # hunter
	mgr4.register_player(2, "orange") # runner frozen
	mgr4.register_player(3, "orange") # rescuer almost done
	mgr4.register_player(4, "orange") # alive anchor so round doesn't end before check
	mgr4.start_match("blue")

	mgr4.update_player_position(1, Vector3(-30.0, 5.0, 0.0))
	mgr4.update_player_position(2, Vector3(0.0, 5.0, 0.0))
	mgr4.update_player_position(3, Vector3(1.0, 5.0, 0.0))
	mgr4.update_player_position(4, Vector3(60.0, 5.0, 0.0))
	mgr4.tick(0.05)

	# Заморозим #2 вручную через контакт
	mgr4.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr4.update_player_position(3, Vector3(20.0, 5.0, 0.0))
	mgr4.tick(0.05)
	mgr4.update_player_position(1, Vector3(-30.0, 5.0, 0.0))
	mgr4.tick(0.05)

	# #3 набирает 0.96 прогресса (почти 5.0с)
	mgr4.update_player_position(3, Vector3(1.0, 5.0, 0.0))
	mgr4.tick(4.8)
	if not _assert(mgr4.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Runner 2 still frozen at 4.8s"):
		return
	# В одном тике #1 касается #3 -> #3 замораживается ПЕРВЫМ, #2 НЕ освобождается!
	mgr4.update_player_position(1, Vector3(1.0, 5.0, 0.0))
	mgr4.tick(0.3)
	if not _assert(mgr4.get_player_status(3) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Rescuer 3 frozen by hunter (double freeze)"):
		return
	if not _assert(mgr4.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Runner 2 must remain FROZEN when rescuer is frozen in same tick"):
		return
	print("✓ 4. Double freeze (freeze-before-unfreeze ordering) verified")

	# --------------------------------------------------------------------------
	# 5. Три условия победы, тайбрейкер и on_player_left
	# --------------------------------------------------------------------------
	var mgr5: Node = _make_mgr(2, 60.0, 5.0, 0.0, 0.0, 2.0)
	mgr5.register_player(1, "blue")
	mgr5.register_player(2, "orange")
	mgr5.start_match("blue")

	# Раунд 1: blue охотник поймал orange за 12.0 с -> wins_blue=1, hunt_time_blue=12.0
	mgr5.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr5.update_player_position(2, Vector3(50.0, 5.0, 0.0))
	mgr5.tick(12.0)
	mgr5.update_player_position(1, Vector3(50.0, 5.0, 0.0))
	mgr5.tick(0.0) # delta 0 ignored
	mgr5.tick(0.1)
	if not _assert(mgr5.phase == FreezeTagManagerScript.RoundPhase.ROUND_END and mgr5.last_round_reason == "all_runners_caught", "Round 1 all_runners_caught"):
		return

	# Переход к раунду 2 (orange охотники)
	mgr5.tick(2.0)
	if not _assert(mgr5.phase == FreezeTagManagerScript.RoundPhase.ROUND_PLAYING and mgr5.hunter_team == "orange", "Round 2 started with orange hunter"):
		return

	# Раунд 2: orange охотник поймал blue за 25.0 с -> wins 1:1, но hunt_time_blue=12.1 < hunt_time_orange=25.0 -> тайбрейкер blue!
	mgr5.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr5.update_player_position(2, Vector3(50.0, 5.0, 0.0))
	mgr5.tick(25.0)
	mgr5.update_player_position(2, Vector3(0.0, 5.0, 0.0))
	mgr5.tick(0.1)
	mgr5.tick(2.0) # завершение ROUND_END -> MATCH_END
	if not _assert(mgr5.phase == FreezeTagManagerScript.RoundPhase.MATCH_END, "Match must end after 2 rounds"):
		return
	if not _assert(mgr5.match_winner == "blue" and mgr5.match_won_by_tiebreaker, "Tiebreaker must pick blue with lower hunter_total_time"):
		return

	# Проверка all_hunters_dead, time_expired и on_player_left
	var mgr6: Node = _make_mgr(4, 60.0, 5.0, 0.0, 0.0, 1.0)
	mgr6.register_player(1, "blue")
	mgr6.register_player(2, "orange")
	mgr6.start_match("blue")
	mgr6.mark_player_dead(1) # единственный охотник погиб -> победа убегающих + полное время 60с охотникам
	if not _assert(mgr6.last_round_winner == "orange" and mgr6.last_round_reason == "all_hunters_dead", "all_hunters_dead ends round for runners"):
		return
	if not _assert(absf(float(mgr6.hunter_total_time["blue"]) - 60.0) < 0.001, "Failed hunter round adds full round_duration_sec"):
		return

	mgr6.tick(1.0) # раунд 2 (orange hunter, blue runner)
	mgr6.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr6.update_player_position(2, Vector3(50.0, 5.0, 0.0))
	mgr6.tick(60.0) # время вышло
	if not _assert(mgr6.last_round_winner == "blue" and mgr6.last_round_reason == "time_expired", "time_expired ends round for runners"):
		return

	mgr6.tick(1.0) # раунд 3 (blue hunter, orange runner)
	mgr6.on_player_left(2) # единственный убегающий вышел
	if not _assert(mgr6.phase == FreezeTagManagerScript.RoundPhase.ROUND_END and mgr6.last_round_reason == "team_empty", "on_player_left of last runner finishes round"):
		return
	print("✓ 5. Win conditions (caught/hunters_dead/time_expired), tiebreaker, and on_player_left verified")

	# --------------------------------------------------------------------------
	# 6. PlayerState: реген HP + смерть без респауна + регресс Футбола
	# --------------------------------------------------------------------------
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	var ps := PlayerStateScript.new()
	ps.invulnerability_timer = 0.0
	ps.take_damage(40.0)
	if not _assert(absf(ps.current_hp - 60.0) < 0.001, "PlayerState took 40 damage -> 60 HP"):
		return

	# Первые 4.0 с (< 5.0 с delay) регена нет
	ps.update(4.0)
	if not _assert(absf(ps.current_hp - 60.0) < 0.001, "No HP regen before 5.0s delay"):
		return

	# При заморозке реген на паузе
	ps.is_frozen = true
	ps.update(3.0)
	if not _assert(absf(ps.current_hp - 60.0) < 0.001, "HP regen paused while frozen"):
		return
	ps.is_frozen = false

	# 3.0 с ожидания (1.0 с добивает delay до 5.0 + 2.0 с регена по 2.5 HP/с = +5.0 HP)
	ps.update(3.0)
	if not _assert(absf(ps.current_hp - 65.0) < 0.05, "Expected 65.0 HP after 1s delay + 2s regen, got %.2f" % ps.current_hp):
		return

	# Смертельный урон -> dead, БЕЗ автореспауна
	ps.take_damage(80.0)
	if not _assert(ps.is_dead and ps.respawn_timer == 0.0, "Fatal damage in FREEZE_TAG sets is_dead without respawn_timer"):
		return
	ps.update(15.0)
	if not _assert(ps.is_dead, "Player must stay DEAD without auto-respawn in FREEZE_TAG"):
		return

	# Регресс Футбола: регена нет, автореспаун работает как раньше
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	var ps_fb := PlayerStateScript.new()
	ps_fb.invulnerability_timer = 0.0
	ps_fb.take_damage(30.0)
	ps_fb.update(10.0)
	if not _assert(absf(ps_fb.current_hp - 70.0) < 0.001, "FOOTBALL must NOT regen HP"):
		return
	ps_fb.take_damage(100.0)
	if not _assert(ps_fb.is_dead and ps_fb.respawn_timer > 0.0, "FOOTBALL fatal damage must schedule respawn"):
		return
	ps_fb.update(GameRulesScript.RESPAWN_DELAY_SEC + 0.1)
	if not _assert(not ps_fb.is_dead and absf(ps_fb.current_hp - 100.0) < 0.001, "FOOTBALL must respawn after delay"):
		return
	print("✓ 6. PlayerState HP regen, no-respawn death, and FOOTBALL regression verified")

	_restore_globals()
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	print("\n🎉 ALL P5B STAGE 2 FREEZE TAG CORE TESTS PASSED!")
	quit(0)
