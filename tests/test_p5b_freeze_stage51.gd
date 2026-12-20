extends SceneTree

# ==============================================================================
# test_p5b_freeze_stage51.gd: Проверка Этапа 5.1 П5б
# 1) Панель «Быстрый поиск» (крупные кнопки режимов, отдельная CTA-кнопка поиска)
# 2) Сетевые боты (часы Заморозки, разминка Футбола без зависания, _is_active,
#    движение бота и синхронизация в DroneStateSync.build_host_states_snapshot)
# 3) Защита от абьюза смертей убегающих (лимит 1 возрождение за раунд,
#    эндгейм-отсечка, безлимит у охотника, сброс в новом раунде, сетевой клиент)
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const CustomMapIOScript := preload("res://scripts/maps/custom_map_io.gd")
const NetConnectDialogScript := preload("res://scripts/ui/net_connect_dialog.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const MatchManagerScript := preload("res://game/match_manager.gd")
const BotFactoryScript := preload("res://scripts/bots/bot_factory.gd")
const BotFreezeBrainScript := preload("res://scripts/bots/bot_freeze_brain.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const DroneStateSyncScript := preload("res://scripts/autoload/drone_state_sync.gd")
const PlayerInfoScript := preload("res://scripts/resources/player_info.gd")

var _cleanup_nodes: Array[Node] = []


class DummyHuman extends Node3D:
	var is_armed: bool = false
	var _post_goal_locked: bool = false
	var net_peer_id: int = 1


class DummyBall extends Node3D:
	var current_state: int = 0
	var _goal_seq: int = 0


func _restore_globals() -> void:
	BotFreezeBrainScript.clear_cache()
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_4V4
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY
	CustomMapIOScript.active_world_mode = CustomMapIOScript.WORLD_MODE_ARENA
	CustomMapIOScript.set_active_arena_size(Vector3(100.0, 26.0, 100.0))
	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm != null and nm.has_method("disconnect_from_game"):
		nm.disconnect_from_game()
	var ts: Node = root.get_node_or_null("TeamScoreManager")
	if ts != null:
		ts.is_clock_paused = false
	var dsync: Node = root.get_node_or_null("DroneStateSync")
	if dsync != null and dsync.has_method("clear_all_drones"):
		dsync.clear_all_drones()


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	_restore_globals()
	quit(1)


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _find_rounded_stylebox_node(node: Node) -> String:
	if node is Control:
		var ctrl := node as Control
		if ctrl.get_node_or_null("AvatarTex") == null:
			for sb_name in ["panel", "normal", "hover", "pressed"]:
				if ctrl.has_theme_stylebox_override(sb_name):
					var sb: StyleBox = ctrl.get_theme_stylebox(sb_name)
					if sb is StyleBoxFlat:
						var sf := sb as StyleBoxFlat
						if sf.corner_radius_top_left > 0 or sf.corner_radius_top_right > 0 or sf.corner_radius_bottom_left > 0 or sf.corner_radius_bottom_right > 0:
							return "%s (%s)" % [ctrl.name, sb_name]
	for ch in node.get_children():
		var hit: String = _find_rounded_stylebox_node(ch)
		if not hit.is_empty():
			return hit
	return ""


func _make_player(pid: int, p_name: String, team: String, is_bot_p: bool = false) -> Resource:
	var p := PlayerInfoScript.new()
	p.peer_id = pid
	p.player_name = p_name
	p.team = team
	p.is_ready = true
	p.is_bot = is_bot_p
	p.class_id = "hybrid"
	return p


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(64))
	print("   TESTING P5B STAGE 5.1: QUICK SEARCH UI, NET BOTS & ANTI-ABUSE")
	print("=".repeat(64))

	var nm: Node = root.get_node_or_null("NetworkManager")
	var ts: Node = root.get_node_or_null("TeamScoreManager")
	var dsync: Node = root.get_node_or_null("DroneStateSync")
	if not _assert(nm != null and ts != null and dsync != null, "Required autoloads must exist"):
		return

	# --------------------------------------------------------------------------
	# 1. Панель «Быстрый поиск» в NetConnectDialog
	# --------------------------------------------------------------------------
	var dlg: Control = NetConnectDialogScript.new()
	root.add_child(dlg)
	_cleanup_nodes.append(dlg)
	await process_frame

	if not _assert(dlg._btn_duel_mode != null and dlg._btn_duel_mode.custom_minimum_size.x > 118.0 and dlg._btn_duel_mode.custom_minimum_size.y > 118.0, "Duel mode card must be larger than 118x118"):
		return
	if not _assert(dlg._btn_football_mode != null and dlg._btn_football_mode.custom_minimum_size.x > 118.0 and dlg._btn_football_mode.custom_minimum_size.y > 118.0, "Football mode card must be larger than 118x118"):
		return
	if not _assert(dlg._btn_freeze_mode != null and dlg._btn_freeze_mode.custom_minimum_size.x >= 240.0, "Freeze mode card must span wide row (>= 240px)"):
		return
	if not _assert(dlg._btn_quick_match != null and dlg._btn_quick_match_cta != null, "Quick search icon and CTA button must exist"):
		return
	if not _assert(dlg._btn_quick_match_cta.text == "НАЧАТЬ ПОИСК", "Idle CTA text must be НАЧАТЬ ПОИСК"):
		return
	dlg._update_qm_ui(true, "Поиск...")
	if not _assert(dlg._btn_quick_match_cta.text == "ОТМЕНИТЬ ПОИСК", "Searching CTA text must switch to ОТМЕНИТЬ ПОИСК"):
		return
	dlg._update_qm_ui(false, "")
	if not _assert(dlg._btn_quick_match_cta.text == "НАЧАТЬ ПОИСК", "Cancelled CTA text must restore to НАЧАТЬ ПОИСК"):
		return
	var rounded_hit: String = _find_rounded_stylebox_node(dlg)
	if not _assert(rounded_hit.is_empty(), "NetConnectDialog must not use rounded StyleBoxFlat: %s" % rounded_hit):
		return
	print("✓ Test 1 PASS: Quick Search sidebar cards enlarged & CTA button separated")

	# --------------------------------------------------------------------------
	# 2. Сетевые боты: часы Заморозки, разминка Футбола, _is_active, движение и синк
	# --------------------------------------------------------------------------
	ts.is_clock_paused = true
	nm.is_host = true
	nm.is_network_active = true
	nm.my_peer_id = 1
	nm.players = {1: _make_player(1, "HostPilot", "blue", false)}
	nm.rpc_start_game({1: 0}, "", int(GameRulesScript.GameMode.MODE_4V4), "", int(GameRulesScript.PlayMode.FREEZE_TAG), 120.0, 0)
	if not _assert(ts.is_clock_paused == false, "rpc_start_game for FreezeTag must unpause TeamScoreManager clock"):
		return

	# Проверка BotBrain._is_active() в Заморозке даже при is_clock_paused=true
	var dummy_arena := Node3D.new()
	dummy_arena.name = "NetBotTestArena"
	root.add_child(dummy_arena)
	_cleanup_nodes.append(dummy_arena)

	var spawns := Node3D.new()
	spawns.name = "Spawns"
	dummy_arena.add_child(spawns)
	var mk_b := Marker3D.new()
	mk_b.name = "blue_1"
	mk_b.position = Vector3(0.0, 3.0, -30.0)
	spawns.add_child(mk_b)
	var mk_o := Marker3D.new()
	mk_o.name = "orange_1"
	mk_o.position = Vector3(0.0, 3.0, 30.0)
	spawns.add_child(mk_o)

	var human := DummyHuman.new()
	human.name = "PlayerDrone"
	human.position = Vector3(0.0, 3.0, -30.0)
	dummy_arena.add_child(human)

	var ball := DummyBall.new()
	ball.name = "FootballBall"
	dummy_arena.add_child(ball)

	var f_mgr := FreezeTagManagerScript.new()
	f_mgr.name = "FreezeTagManager"
	dummy_arena.add_child(f_mgr)
	f_mgr.configure(4, 120.0, 4.0, true, 10.0)
	f_mgr.countdown_sec = 0.0
	f_mgr.runner_headstart_sec = 0.0
	f_mgr.register_player(1, "blue")
	f_mgr.register_player(9001, "orange")
	f_mgr.start_match("blue")

	var bot_proxy := RemoteDroneProxyScript.new()
	bot_proxy.name = "RemoteDrone_9001"
	dummy_arena.add_child(bot_proxy)
	bot_proxy.set_player_info(9001, "Бот 1", "orange", "hybrid", true, "")
	var start_xf := Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, 30.0))
	bot_proxy.set_initial_transform(start_xf)
	var brain: Node = BotFactoryScript.attach(bot_proxy, 1, 0)
	brain.set_freeze_manager(f_mgr)
	await process_frame
	brain._nm = nm
	brain._ts = ts
	brain._human = human
	brain._ball = ball

	ts.is_clock_paused = true
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.PLAYING
	if not _assert(brain._is_active() == true, "BotBrain._is_active must ignore TeamScoreManager.is_clock_paused in FreezeTag"):
		return

	ts.is_clock_paused = false
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	human.is_armed = false
	if not _assert(brain._is_active() == true, "BotBrain._is_active must allow bots in networked Football even if host human is_armed=false"):
		return

	# Проверка движения бота на хосте в Заморозке и попадания в DroneStateSync.build_host_states_snapshot()
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	dsync.register_drone(9001, bot_proxy)
	f_mgr.update_player_position(1, Vector3(0.0, 3.0, -30.0))
	f_mgr.update_player_position(9001, start_xf.origin)
	for _step in range(25):
		brain._physics_process(1.0 / 60.0)
		f_mgr.update_player_position(9001, bot_proxy.target_pos)
	var moved_dist: float = bot_proxy.target_pos.distance_to(start_xf.origin)
	if not _assert(moved_dist > 0.25, "FreezeTag bot must move on host (moved=%.3f)" % moved_dist):
		return
	var snap: Dictionary = dsync.build_host_states_snapshot()
	if not _assert(snap.has(9001), "DroneStateSync host snapshot must include bot peer_id 9001"):
		return
	var bot_st: Dictionary = snap[9001]
	if not _assert((bot_st.get("pos", Vector3.ZERO) as Vector3).distance_to(bot_proxy.target_pos) < 0.01, "Snapshot bot pos must match bot_proxy.target_pos"):
		return
	var packed_batch: PackedByteArray = DroneStateSyncScript.pack_states_batch(snap)
	var unpacked_batch: Dictionary = DroneStateSyncScript.unpack_states_batch(packed_batch)
	if not _assert(unpacked_batch.has(9001) and (unpacked_batch[9001].get("vel", Vector3.ZERO) as Vector3).length() > 0.1, "Packed/unpacked state batch must carry bot velocity"):
		return

	# Проверка разминки Футбола (MatchManager READY_CHECK игнорирует ботов)
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.READY_CHECK
	nm.players = {
		1: _make_player(1, "HostPilot", "blue", false),
		9001: _make_player(9001, "Бот 1", "orange", true),
	}
	var mm := MatchManagerScript.new()
	mm.name = "TestMatchManager"
	dummy_arena.add_child(mm)
	mm.reset()
	mm.register_player(1)
	mm.register_player(9001)
	mm.start_ready_check()
	mm.confirm_ready(1)
	mm.tick(0.05)
	if not _assert(mm.phase == GameRulesScript.MatchPhase.PRE_MATCH_COUNTDOWN, "MatchManager READY_CHECK must advance once human players confirm without waiting for bots"):
		return
	print("✓ Test 2 PASS: Network bots warmup, activity, physics movement & DroneStateSync verified")

	# --------------------------------------------------------------------------
	# 3. Защита от абьюза смертей убегающих в «Заморозке»
	# --------------------------------------------------------------------------
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	var ab_mgr := FreezeTagManagerScript.new()
	dummy_arena.add_child(ab_mgr)
	ab_mgr.configure(4, 120.0, 4.0, true, 10.0)
	ab_mgr.countdown_sec = 0.0
	ab_mgr.runner_headstart_sec = 0.0
	ab_mgr.register_player(1, "blue")
	ab_mgr.register_player(2, "blue")
	ab_mgr.register_player(3, "orange")
	ab_mgr.register_player(4, "orange")
	ab_mgr.start_match("blue") # blue = hunters, orange = runners
	ab_mgr.update_player_position(1, Vector3(-30.0, 3.0, -30.0))
	ab_mgr.update_player_position(2, Vector3(-25.0, 3.0, -30.0))
	ab_mgr.update_player_position(3, Vector3(30.0, 3.0, 30.0))
	ab_mgr.update_player_position(4, Vector3(25.0, 3.0, 30.0))

	# 1-я смерть убегающего #4 -> возрождение разрешено (последнее в раунде)
	if not _assert(ab_mgr.get_runner_respawns_left(4) == 1, "Runner must start round with 1 respawn left"):
		return
	if not _assert(ab_mgr.mark_player_dead(4), "1st runner death must succeed"):
		return
	if not _assert(is_equal_approx(ab_mgr.get_respawn_time_left(4), 10.0), "1st runner death must get 10s respawn timer"):
		return
	if not _assert(ab_mgr.get_runner_respawns_left(4) == 0, "Runner must have 0 respawns left after 1st death"):
		return

	# Проходит 10.1 с -> убегающий #4 возрождается
	for _t in range(101):
		ab_mgr.tick(0.1)
	if not _assert(ab_mgr.get_player_status(4) == FreezeTagManagerScript.PlayerStatus.ALIVE, "Runner #4 must respawn after 10.1s on 1st death"):
		return

	# 2-я смерть убегающего #4 в том же раунде -> лимит исчерпан, без респавна
	if not _assert(ab_mgr.mark_player_dead(4), "2nd runner death must succeed"):
		return
	if not _assert(is_equal_approx(ab_mgr.get_respawn_time_left(4), 0.0), "2nd runner death must have 0s respawn timer"):
		return
	if not _assert(ab_mgr.is_respawn_limit_reached(4) == true, "2nd runner death must report respawn limit reached"):
		return
	for _t2 in range(150):
		ab_mgr.tick(0.1)
	if not _assert(ab_mgr.get_player_status(4) == FreezeTagManagerScript.PlayerStatus.DEAD, "Runner #4 must stay DEAD after exhausting respawn limit"):
		return

	# Охотник #1 в том же раунде может возрождаться повторно (без лимита)
	ab_mgr.mark_player_dead(1)
	if not _assert(is_equal_approx(ab_mgr.get_respawn_time_left(1), 10.0), "Hunter 1st death must get respawn timer"):
		return
	for _th1 in range(101):
		ab_mgr.tick(0.1)
	if not _assert(ab_mgr.get_player_status(1) == FreezeTagManagerScript.PlayerStatus.ALIVE, "Hunter #1 must respawn 1st time"):
		return
	ab_mgr.mark_player_dead(1)
	if not _assert(is_equal_approx(ab_mgr.get_respawn_time_left(1), 10.0), "Hunter 2nd death must still get respawn timer"):
		return
	for _th2 in range(101):
		ab_mgr.tick(0.1)
	if not _assert(ab_mgr.get_player_status(1) == FreezeTagManagerScript.PlayerStatus.ALIVE, "Hunter #1 must respawn 2nd time without limit"):
		return

	# Эндгейм-отсечка: если осталось <= respawn_delay_sec, таймер респавна не даётся
	ab_mgr.phase_timer = 8.0
	ab_mgr.mark_player_dead(3)
	if not _assert(is_equal_approx(ab_mgr.get_respawn_time_left(3), 0.0), "Endgame death with phase_timer <= respawn_delay must not grant respawn timer"):
		return

	# Новый раунд сбрасывает лимит возрождений
	ab_mgr._begin_next_round("orange")
	if not _assert(ab_mgr.get_runner_respawns_left(2) == 1 and ab_mgr.get_runner_respawns_left(1) == 1, "New round must reset runner respawn allowance"):
		return

	# Сетевой клиент: actor_pid == -1 отключает локальный фейковый таймер респавна
	nm.is_host = false
	nm.is_network_active = true
	nm.freeze_tag_manager = ab_mgr
	ab_mgr.phase = FreezeTagManagerScript.RoundPhase.ROUND_PLAYING
	ab_mgr.phase_timer = 100.0
	nm.rpc_freeze_player_state(1, FreezeTagManagerScript.PlayerStatus.DEAD, Vector3.ZERO, -1)
	if not _assert(is_equal_approx(ab_mgr.get_respawn_time_left(1), 0.0), "Client rpc_freeze_player_state with actor_pid=-1 must set respawn_timer=0"):
		return
	print("✓ Test 3 PASS: Anti-abuse runner respawn limit, endgame cutoff & client sync verified")

	_cleanup()
	_restore_globals()
	print("OK: test_p5b_freeze_stage51 passed")
	quit(0)
