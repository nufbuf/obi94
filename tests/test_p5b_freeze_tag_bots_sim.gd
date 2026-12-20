extends SceneTree

# ==============================================================================
# test_p5b_freeze_tag_bots_sim.gd: Тесты и баланс-симуляция ботов «Заморозки» (П5б, Этап 4)
# Покрывает:
#  1) Безопасный спавн до 4v4 на картах обоих типов (football и duel)
#  2) Тактику BotFreezeBrain (распределение охотников, перехват спасателя,
#     1 спасатель + abort, стоп при FROZEN, без респауна при DEAD, урон/реген)
#  3) Полную headless-симуляцию 4v4 и 1 игрок + боты (6 раундов и 4 раунда)
#  4) UI-экран FreezeSetupScreen
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const CustomMapIOScript := preload("res://scripts/maps/custom_map_io.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const FreezeSoloControllerScript := preload("res://scripts/world/freeze_solo_controller.gd")
const BotFactoryScript := preload("res://scripts/bots/bot_factory.gd")
const BotFreezeBrainScript := preload("res://scripts/bots/bot_freeze_brain.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const FreezeSetupScreenScript := preload("res://ui/freeze_setup_screen.gd")
const ArenaScene := preload("res://maps/test_arena/map.tscn")

var _cleanup_nodes: Array[Node] = []


func _restore_globals() -> void:
	BotFreezeBrainScript.clear_cache()
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY
	GameRulesScript.player_touch_radius = GameRulesScript.PLAYER_TOUCH_RADIUS_DEFAULT
	CustomMapIOScript.active_world_mode = CustomMapIOScript.WORLD_MODE_ARENA
	CustomMapIOScript.set_active_arena_size(Vector3(100.0, 26.0, 100.0))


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


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()


func _initialize() -> void:
	call_deferred("_run_tests")


func _make_sim_arena() -> Node3D:
	var arena := Node3D.new()
	arena.name = "SimFreezeArena"
	root.add_child(arena)
	_cleanup_nodes.append(arena)

	var spawns := Node3D.new()
	spawns.name = "Spawns"
	arena.add_child(spawns)
	var x_slots: Array[float] = [-6.0, -2.0, 2.0, 6.0]
	for t_name in ["blue", "orange"]:
		var z_p: float = -38.0 if t_name == "blue" else 38.0
		var y_rot: float = PI if t_name == "blue" else 0.0
		for i in range(4):
			var mk := Marker3D.new()
			mk.name = "%s_%d" % [t_name, i + 1]
			mk.position = Vector3(x_slots[i], 3.0, z_p)
			mk.basis = Basis(Vector3.UP, y_rot)
			spawns.add_child(mk)

	# Стены коробки 100x26x100 и пара колонн-препятствий
	var body := StaticBody3D.new()
	body.name = "ArenaGeom"
	arena.add_child(body)
	var walls: Array = [
		[Vector3(0.0, -1.0, 0.0), Vector3(104.0, 2.0, 104.0)],
		[Vector3(0.0, 27.0, 0.0), Vector3(104.0, 2.0, 104.0)],
		[Vector3(-51.0, 13.0, 0.0), Vector3(2.0, 28.0, 104.0)],
		[Vector3(51.0, 13.0, 0.0), Vector3(2.0, 28.0, 104.0)],
		[Vector3(0.0, 13.0, -51.0), Vector3(104.0, 28.0, 2.0)],
		[Vector3(0.0, 13.0, 51.0), Vector3(104.0, 28.0, 2.0)],
		[Vector3(-18.0, 10.0, 0.0), Vector3(4.0, 20.0, 4.0)],
		[Vector3(18.0, 10.0, 0.0), Vector3(4.0, 20.0, 4.0)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[1]
		cs.shape = bs
		cs.position = w[0]
		body.add_child(cs)

	return arena


func _spawn_sim_bot(arena: Node3D, pid: int, team: String, diff: int, idx: int) -> Dictionary:
	var proxy := RemoteDroneProxyScript.new()
	proxy.name = "RemoteDrone_%d" % pid
	arena.add_child(proxy)
	proxy.set_player_info(pid, "SimBot_%d" % pid, team, "hybrid", true, "")
	proxy.set_is_teammate(team == "blue")
	var brain := BotFactoryScript.attach(proxy, diff, idx)
	var sp_mk := arena.get_node_or_null("Spawns/%s_%d" % [team, idx + 1]) as Node3D
	var xf: Transform3D = sp_mk.global_transform if sp_mk != null else Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, -35.0 if team == "blue" else 35.0))
	proxy.set_initial_transform(xf)
	brain.teleport_to(xf.origin)
	return {"pid": pid, "proxy": proxy, "brain": brain}


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(64))
	print("   TESTING P5B STAGE 4: FREEZE TAG BOTS, SPAWN, SETUP & SIM")
	print("=".repeat(64))

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.PLAYING
	GameRulesScript.player_touch_radius = 1.5
	CustomMapIOScript.active_world_mode = CustomMapIOScript.WORLD_MODE_ARENA
	CustomMapIOScript.set_active_arena_size(Vector3(100.0, 26.0, 100.0))

	# --------------------------------------------------------------------------
	# 1. Безопасный спавн 4v4 на стандартной арене и на duel-карте со стеной
	# --------------------------------------------------------------------------
	var test_arena := ArenaScene.instantiate()
	test_arena.spawn_ball = false
	test_arena.editor_mode = false
	test_arena.demo_mode = true
	test_arena.duel_mode = false
	root.add_child(test_arena)
	_cleanup_nodes.append(test_arena)
	await process_frame

	var spawns_node := test_arena.get_node_or_null("Spawns")
	if not _assert(spawns_node != null, "test_arena builds Spawns in FREEZE_TAG"):
		return
	if not _assert(test_arena.get_node_or_null("Goals") == null, "Goals are not built in FREEZE_TAG"):
		return

	var blue_pts: Array[Vector3] = []
	var orange_pts: Array[Vector3] = []
	for i in range(1, 5):
		var mb := spawns_node.get_node_or_null("blue_%d" % i) as Node3D
		var mo := spawns_node.get_node_or_null("orange_%d" % i) as Node3D
		if not _assert(mb != null and mo != null, "Spawns blue_%d and orange_%d exist" % [i, i]):
			return
		blue_pts.append(mb.global_position)
		orange_pts.append(mo.global_position)

	for i in range(4):
		for j in range(i + 1, 4):
			if not _assert(blue_pts[i].distance_to(blue_pts[j]) >= 2.0, "Blue spawns distinct"):
				return
			if not _assert(orange_pts[i].distance_to(orange_pts[j]) >= 2.0, "Orange spawns distinct"):
				return
		if not _assert(blue_pts[i].distance_to(orange_pts[i]) > 40.0, "Blue and orange spawns on opposite sides"):
			return

	# Сцена со спавнами duel_spawn_1 / duel_spawn_2 и стеной вплотную справа от duel_spawn_2
	var duel_root := Node3D.new()
	duel_root.name = "DuelSpawnTest"
	root.add_child(duel_root)
	_cleanup_nodes.append(duel_root)

	var ds2 := Marker3D.new()
	ds2.position = Vector3(0.0, 3.0, -25.0)
	ds2.add_to_group("duel_spawn_2")
	duel_root.add_child(ds2)

	var ds1 := Marker3D.new()
	ds1.position = Vector3(0.0, 3.0, 25.0)
	ds1.add_to_group("duel_spawn_1")
	duel_root.add_child(ds1)

	var blocker := StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(1.5, 8.0, 8.0)
	bcs.shape = bbs
	bcs.position = Vector3(2.0, 3.0, -25.0) # Справа от ds2 ровно там, где +right*2.0
	blocker.add_child(bcs)
	duel_root.add_child(blocker)

	await physics_frame
	await physics_frame

	var safe_blue: Array[Transform3D] = FreezeSoloControllerScript.build_team_spawn_positions(self, duel_root.get_world_3d(), "blue", 4, [])
	if not _assert(safe_blue.size() == 4, "build_team_spawn_positions returns 4 transforms for duel map"):
		return
	var space: PhysicsDirectSpaceState3D = duel_root.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = GameRulesScript.DRONE_RADIUS + 0.05
	q.shape = sph
	q.collision_mask = 1
	q.collide_with_areas = false
	for i in range(4):
		q.transform = Transform3D(Basis.IDENTITY, safe_blue[i].origin)
		if not _assert(space.intersect_shape(q, 1).is_empty(), "Duel spawn slot %d does not overlap wall" % i):
			return
		for j in range(i + 1, 4):
			if not _assert(safe_blue[i].origin.distance_to(safe_blue[j].origin) >= 1.15, "Duel spawn slots %d and %d separated" % [i, j]):
				return

	_cleanup()

	# --------------------------------------------------------------------------
	# 2. Тактика BotFreezeBrain и единый урон ботов
	# --------------------------------------------------------------------------
	var tac_arena := _make_sim_arena()
	var tac_mgr := FreezeTagManagerScript.new()
	tac_mgr.name = "FreezeTagManager"
	tac_arena.add_child(tac_mgr)
	tac_mgr.configure(2, 120.0, 5.0)
	tac_mgr.countdown_sec = 0.0
	tac_mgr.runner_headstart_sec = 0.0

	var tac_bots: Array[Dictionary] = []
	for i in range(4):
		tac_mgr.register_player(100 + i, "blue")
		tac_bots.append(_spawn_sim_bot(tac_arena, 100 + i, "blue", 2, i))
	for i in range(4):
		tac_mgr.register_player(200 + i, "orange")
		tac_bots.append(_spawn_sim_bot(tac_arena, 200 + i, "orange", 2, i))

	tac_mgr.start_match("blue")
	await physics_frame

	# Расставим 4 убегающих в разные углы, а 4 охотников рядом в центре
	var r_positions: Array[Vector3] = [
		Vector3(-25.0, 5.0, 15.0),
		Vector3(-8.0, 5.0, 22.0),
		Vector3(10.0, 5.0, 20.0),
		Vector3(26.0, 5.0, 14.0),
	]
	var h_positions: Array[Vector3] = [
		Vector3(-20.0, 5.0, -5.0),
		Vector3(-6.0, 5.0, -5.0),
		Vector3(8.0, 5.0, -5.0),
		Vector3(22.0, 5.0, -5.0),
	]
	for i in range(4):
		tac_bots[i]["brain"].set_freeze_manager(tac_mgr)
		tac_bots[i]["brain"].teleport_to(h_positions[i])
		tac_mgr.update_player_position(100 + i, h_positions[i])
		tac_bots[4 + i]["brain"].set_freeze_manager(tac_mgr)
		tac_bots[4 + i]["brain"].teleport_to(r_positions[i])
		tac_mgr.update_player_position(200 + i, r_positions[i])

	BotFreezeBrainScript.clear_cache()
	var fb := BotFreezeBrainScript.new()
	var chosen_targets: Dictionary = {}
	for i in range(4):
		fb.think(tac_bots[i]["brain"], tac_mgr)
		var d_pt: Vector3 = tac_bots[i]["brain"]._desired
		var best_r: int = -1
		var best_d: float = INF
		for j in range(4):
			var dd: float = d_pt.distance_to(r_positions[j])
			if dd < best_d:
				best_d = dd
				best_r = j
		chosen_targets[best_r] = true
	if not _assert(chosen_targets.size() >= 3, "Hunters spread across multiple runners (unique targets=%d)" % chosen_targets.size()):
		return

	# Перехват спасателя и назначение строго 1 спасателя
	tac_mgr.update_player_position(200, Vector3(0.0, 6.0, 12.0))
	tac_mgr._freeze_runner(200, 100)
	tac_bots[4]["proxy"].set_frozen_state(true, 0.0, 0.0)
	tac_bots[4]["brain"].on_freeze_state_changed(true, Vector3(0.0, 6.0, 12.0))

	# Охотник 100 дальше от свободного 202 (24 м), но ближе к спасателю 201 (12 м), который размораживает 200
	tac_bots[0]["brain"].teleport_to(Vector3(0.0, 6.0, 0.0))
	tac_mgr.update_player_position(100, Vector3(0.0, 6.0, 0.0))
	tac_bots[5]["brain"].teleport_to(Vector3(0.5, 6.0, 12.5))
	tac_mgr.update_player_position(201, Vector3(0.5, 6.0, 12.5))
	tac_mgr.players[200]["unfreeze_progress"] = 0.45
	tac_bots[6]["brain"].teleport_to(Vector3(-12.0, 6.0, -8.0))
	tac_mgr.update_player_position(202, Vector3(-12.0, 6.0, -8.0))
	# Убедимся что 100 единственный живой охотник с приоритетом или охотники в плане видят спасателя
	tac_mgr.update_player_position(101, Vector3(-35.0, 6.0, -35.0))
	tac_mgr.update_player_position(102, Vector3(35.0, 6.0, -35.0))
	tac_mgr.update_player_position(103, Vector3(35.0, 6.0, 35.0))
	tac_mgr.update_player_position(203, Vector3(30.0, 6.0, -30.0))
	BotFreezeBrainScript.clear_cache()

	# Проверяем: спасатель 201 выбран приоритетной целью для 100
	var plan_intercept: Dictionary = BotFreezeBrainScript._build_team_plan(tac_mgr, {
		100: tac_bots[0]["brain"], 101: tac_bots[1]["brain"], 102: tac_bots[2]["brain"], 103: tac_bots[3]["brain"],
		200: tac_bots[4]["brain"], 201: tac_bots[5]["brain"], 202: tac_bots[6]["brain"], 203: tac_bots[7]["brain"],
	}, null)
	var h100_tgt: int = int(plan_intercept["hunter_targets"].get(100, -1))
	if not _assert(h100_tgt == 201, "Hunter intercepts active rescuer 201 (got %d)" % h100_tgt):
		return

	# Проверяем: назначен ровно 1 спасатель когда охотники далеко, и abort когда охотник близко
	tac_mgr.update_player_position(100, Vector3(-30.0, 6.0, -30.0))
	tac_bots[5]["brain"].teleport_to(Vector3(4.0, 6.0, 12.0))
	tac_mgr.update_player_position(201, Vector3(4.0, 6.0, 12.0))
	tac_bots[6]["brain"].teleport_to(Vector3(10.0, 6.0, 12.0))
	tac_mgr.update_player_position(202, Vector3(10.0, 6.0, 12.0))
	BotFreezeBrainScript.clear_cache()
	var plan_rescue: Dictionary = BotFreezeBrainScript._build_team_plan(tac_mgr, {
		100: tac_bots[0]["brain"], 101: tac_bots[1]["brain"], 102: tac_bots[2]["brain"], 103: tac_bots[3]["brain"],
		200: tac_bots[4]["brain"], 201: tac_bots[5]["brain"], 202: tac_bots[6]["brain"], 203: tac_bots[7]["brain"],
	}, null)
	if not _assert(plan_rescue["rescuer_targets"].size() == 1 and plan_rescue["rescuer_targets"].has(201), "Exactly 1 nearest safe rescuer assigned to frozen ally"):
		return

	# Abort при опасном сближении охотника (< 5 м)
	tac_mgr.update_player_position(100, Vector3(1.5, 6.0, 12.0))
	BotFreezeBrainScript.clear_cache()
	fb.think(tac_bots[5]["brain"], tac_mgr)
	if not _assert(tac_bots[5]["brain"]._desired.distance_to(Vector3(0.0, 6.0, 12.0)) > 6.0, "Rescuer aborts rescue when hunter is dangerously close"):
		return

	# Стоп при FROZEN и отсутствие автореспауна при DEAD + реген HP
	var frozen_brain = tac_bots[4]["brain"]
	frozen_brain._vel = Vector3(10.0, 0.0, 0.0)
	frozen_brain._physics_process(0.02)
	if not _assert(frozen_brain._vel == Vector3.ZERO, "Frozen bot stops completely"):
		return

	var dead_bot = tac_bots[7]["brain"]
	dead_bot.teleport_to(Vector3(0.0, 10.0, 0.0))
	dead_bot.proxy.health = 50.0
	dead_bot._freeze_since_dmg = GameRulesScript.FREEZE_HP_REGEN_DELAY_SEC + 1.0
	dead_bot._physics_process(0.2)
	if not _assert(dead_bot.proxy.health > 50.0, "Bot regenerates HP after FREEZE_HP_REGEN_DELAY_SEC"):
		return
	dead_bot.proxy.die()
	tac_mgr.mark_player_dead(203)
	for _k in range(100):
		dead_bot._physics_process(0.1)
	if not _assert(dead_bot.proxy.is_dead, "Dead bot does NOT respawn in Freeze Tag"):
		return

	_cleanup()

	# --------------------------------------------------------------------------
	# 3. Headless баланс-симуляция 4v4 ботов (6 раундов) и 1 игрок + боты (4 раунда)
	# --------------------------------------------------------------------------
	var sim_res_4v4: Dictionary = await _run_headless_sim(6, false)
	print("[SIM 4v4 Bots] rounds=%d | hunter_wins=%d | runner_wins=%d | avg_sec=%.1f | freezes=%d | unfreezes=%d | double_freezes=%d | deaths=%d" % [
		sim_res_4v4["rounds"], sim_res_4v4["hunter_wins"], sim_res_4v4["runner_wins"],
		sim_res_4v4["avg_sec"], sim_res_4v4["freezes"], sim_res_4v4["unfreezes"],
		sim_res_4v4["double_freezes"], sim_res_4v4["deaths"],
	])
	if not _assert(sim_res_4v4["match_ended"], "4v4 bot simulation reaches MATCH_END"):
		return
	if not _assert(sim_res_4v4["roles_swapped"], "4v4 simulation alternates hunter_team every round"):
		return
	if not _assert(sim_res_4v4["freezes"] >= 4, "4v4 simulation produces real freezes (%d)" % sim_res_4v4["freezes"]):
		return

	var sim_res_human: Dictionary = await _run_headless_sim(4, true)
	print("[SIM 1 Human + Bots] rounds=%d | hunter_wins=%d | runner_wins=%d | avg_sec=%.1f | freezes=%d | unfreezes=%d | double_freezes=%d | deaths=%d" % [
		sim_res_human["rounds"], sim_res_human["hunter_wins"], sim_res_human["runner_wins"],
		sim_res_human["avg_sec"], sim_res_human["freezes"], sim_res_human["unfreezes"],
		sim_res_human["double_freezes"], sim_res_human["deaths"],
	])
	if not _assert(sim_res_human["match_ended"], "1 human + bots simulation reaches MATCH_END"):
		return
	if not _assert(sim_res_human["freezes"] >= 2, "1 human + bots simulation produces real freezes (%d)" % sim_res_human["freezes"]):
		return

	# --------------------------------------------------------------------------
	# 4. UI-экран FreezeSetupScreen
	# --------------------------------------------------------------------------
	var setup_ui := FreezeSetupScreenScript.new()
	root.add_child(setup_ui)
	_cleanup_nodes.append(setup_ui)
	await process_frame

	var ss = root.get_node_or_null("SettingsService")
	var saved_snap: Dictionary = {}
	if ss:
		saved_snap = {
			"team_size": ss.freeze_team_size,
			"diff": ss.freeze_bot_difficulty,
			"rounds": ss.freeze_rounds,
			"rtime": ss.freeze_round_time_sec,
			"uf": ss.freeze_unfreeze_sec,
			"touch": ss.freeze_touch_radius,
			"role": ss.freeze_start_role,
		}

	var emitted: Array = []
	setup_ui.start_requested.connect(func(role: String, mpath: String): emitted.append([role, mpath]))
	setup_ui._on_role_selected("hunter")
	setup_ui._opt_team_size.select(2) # 3 на 3
	setup_ui._opt_bot_diff.select(2)  # Профи
	setup_ui._spin_rounds.value = 8
	setup_ui._spin_round_sec.value = 90
	setup_ui._spin_unfreeze_sec.value = 4.5
	setup_ui._on_start_pressed()

	if not _assert(emitted.size() == 1 and emitted[0][0] == "hunter" and emitted[0][1] == CustomMapIOScript.BUILTIN, "FreezeSetupScreen emits start_requested with chosen role & map"):
		return
	if ss:
		if not _assert(ss.freeze_team_size == 3 and ss.freeze_bot_difficulty == 2 and ss.freeze_rounds == 8 and ss.freeze_round_time_sec == 90 and absf(ss.freeze_unfreeze_sec - 4.5) < 0.05, "FreezeSetupScreen saves settings to SettingsService"):
			return
		ss.freeze_team_size = saved_snap["team_size"]
		ss.freeze_bot_difficulty = saved_snap["diff"]
		ss.freeze_rounds = saved_snap["rounds"]
		ss.freeze_round_time_sec = saved_snap["rtime"]
		ss.freeze_unfreeze_sec = saved_snap["uf"]
		ss.freeze_touch_radius = saved_snap["touch"]
		ss.freeze_start_role = saved_snap["role"]
		ss.save_settings()

	_cleanup()
	_restore_globals()
	print("✅ ALL P5B STAGE 4 TESTS PASSED!")
	quit(0)


func _run_headless_sim(num_rounds: int, with_human_proxy: bool) -> Dictionary:
	var arena := _make_sim_arena()
	var mgr := FreezeTagManagerScript.new()
	mgr.name = "FreezeTagManager"
	arena.add_child(mgr)
	mgr.configure(num_rounds, 90.0, 5.0)
	mgr.countdown_sec = 0.0
	mgr.runner_headstart_sec = 3.0
	mgr.round_end_pause_sec = 0.05

	var stats: Dictionary = {
		"rounds": 0,
		"hunter_wins": 0,
		"runner_wins": 0,
		"total_sec": 0.0,
		"avg_sec": 0.0,
		"freezes": 0,
		"unfreezes": 0,
		"double_freezes": 0,
		"deaths": 0,
		"match_ended": false,
		"roles_swapped": true,
	}
	var hunter_history: Array[String] = []
	var bots: Array[Dictionary] = []

	var human_proxy: Node3D = null
	if with_human_proxy:
		human_proxy = RemoteDroneProxyScript.new()
		human_proxy.name = "SimHumanProxy"
		arena.add_child(human_proxy)
		human_proxy.set_player_info(1, "HumanSim", "blue", "hybrid", false, "")
		mgr.register_player(1, "blue")
	else:
		mgr.register_player(100, "blue")
		bots.append(_spawn_sim_bot(arena, 100, "blue", 1, 0))

	for i in range(1, 4):
		mgr.register_player(100 + i, "blue")
		bots.append(_spawn_sim_bot(arena, 100 + i, "blue", 1, i))
	for i in range(4):
		mgr.register_player(200 + i, "orange")
		bots.append(_spawn_sim_bot(arena, 200 + i, "orange", 1, i))

	for b in bots:
		b["brain"].set_freeze_manager(mgr)

	var active_rescuers_by_victim: Dictionary = {}
	mgr.unfreeze_progress_changed.connect(func(v_pid: int, prog: float, cnt: int) -> void:
		if cnt > 0 and prog > 0.02:
			active_rescuers_by_victim[v_pid] = true
		elif cnt == 0 and prog <= 0.01:
			active_rescuers_by_victim.erase(v_pid)
	)
	mgr.player_frozen.connect(func(v_pid: int, _h_pid: int, fpos: Vector3) -> void:
		stats["freezes"] = int(stats["freezes"]) + 1
		# Если жертва в момент заморозки находилась рядом с замороженным союзником -> двойная заморозка
		for other_k in mgr.players.keys():
			var opid: int = int(other_k)
			if opid != v_pid and int(mgr.players[other_k].get("status", 0)) == 1:
				var spos: Vector3 = mgr.players[other_k].get("frozen_pos", Vector3.ZERO)
				if fpos.distance_to(spos) <= GameRulesScript.FREEZE_UNFREEZE_RADIUS + 0.5:
					stats["double_freezes"] = int(stats["double_freezes"]) + 1
					break
		for b in bots:
			if int(b["pid"]) == v_pid:
				b["proxy"].set_frozen_state(true, 0.0, 0.0)
				b["brain"].on_freeze_state_changed(true, fpos)
	)
	mgr.player_unfrozen.connect(func(v_pid: int, _r_ids: Array) -> void:
		stats["unfreezes"] = int(stats["unfreezes"]) + 1
		active_rescuers_by_victim.erase(v_pid)
		for b in bots:
			if int(b["pid"]) == v_pid:
				b["proxy"].set_frozen_state(false, 0.0, GameRulesScript.FREEZE_POST_UNFREEZE_IMMUNITY_SEC)
				b["brain"].on_freeze_state_changed(false, Vector3.ZERO)
	)
	mgr.player_died.connect(func(_v_pid: int) -> void:
		stats["deaths"] = int(stats["deaths"]) + 1
	)
	mgr.round_started.connect(func(_r_idx: int, _max_r: int, h_team: String) -> void:
		hunter_history.append(h_team)
		BotFreezeBrainScript.clear_cache()
		for b in bots:
			b["brain"].reset_for_freeze_round()
			mgr.update_player_position(int(b["pid"]), (b["proxy"] as Node3D).global_position)
		if human_proxy != null:
			human_proxy.global_position = Vector3(0.0, 4.0, -38.0)
			mgr.update_player_position(1, human_proxy.global_position)
	)
	mgr.round_ended.connect(func(_r_idx: int, winner_t: String, _reason: String, h_team: String, elapsed: float) -> void:
		stats["rounds"] = int(stats["rounds"]) + 1
		stats["total_sec"] = float(stats["total_sec"]) + elapsed
		if winner_t == h_team:
			stats["hunter_wins"] = int(stats["hunter_wins"]) + 1
		else:
			stats["runner_wins"] = int(stats["runner_wins"]) + 1
	)
	mgr.match_ended.connect(func(_w: String, _tb: bool, _sum: Dictionary) -> void:
		stats["match_ended"] = true
	)

	BotFreezeBrainScript.clear_cache()
	mgr.start_match("blue")

	var dt: float = 1.0 / 30.0
	var sim_t: float = 0.0
	var max_steps: int = num_rounds * 3200
	for _step in range(max_steps):
		if bool(stats["match_ended"]):
			break
		sim_t += dt
		if human_proxy != null:
			var h_st: int = mgr.get_player_status(1)
			if h_st == 0 and not mgr.is_runner_locked():
				var hp := Vector3(sin(sim_t * 0.48) * 26.0, 6.5 + sin(sim_t * 0.9) * 2.0, cos(sim_t * 0.48) * 26.0)
				human_proxy.global_position = hp
				mgr.update_player_position(1, hp)
		for b in bots:
			var br = b["brain"]
			br._physics_process(dt)
			var bp = b["proxy"]
			if not bp.is_dead and not bp.is_frozen:
				bp.global_position = bp.target_pos
				mgr.update_player_position(int(b["pid"]), bp.global_position)
		mgr.tick(dt)

	if int(stats["rounds"]) > 0:
		stats["avg_sec"] = float(stats["total_sec"]) / float(stats["rounds"])
	for i in range(1, hunter_history.size()):
		if hunter_history[i] == hunter_history[i - 1]:
			stats["roles_swapped"] = false
			break

	_cleanup()
	return stats
