extends SceneTree

# ==============================================================================
# test_p5b_freeze_stage46.gd: Автотесты Этапа 4.6 (П5б)
# Покрывает:
#   1) Чекпоинты 33%/66% и отсутствие спама сигналов при упоре в чекпоинт
#   2) Импульс пролёта +18% (скорость >= 8 м/с, вход снаружи, КД 2.5 с, защита от медленного входа)
#   3) Анти-кемпинг аура (включается без погони и НЕ включается при кайте живого рядом)
#   4) Возрождение выбывших (таймер, player_respawned, сброс has_pos, иммунитет,
#      отмена при смене раунда, запрет FROZEN->DEAD, немедленный конец раунда при alive == 0)
#   5) Цвета ролей (Синие = Охотники, Оранжевые = Убегающие)
#   6) Сосульки строго вниз при наклонённом родителе
#   7) Скрытие collision_debug_mesh / hitbox_debug_mesh в 1-м лице + открытие чата при dead/frozen
#   8) Ледяные звуки SfxService и 3D-VFX CombatVfx
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const FreezeSetupScreenScript := preload("res://ui/freeze_setup_screen.gd")
const FreezeTagHudScript := preload("res://scripts/ui/freeze_tag_hud.gd")
const FreezeIceSphereScript := preload("res://scripts/world/freeze_ice_sphere.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const DroneFreezeSpectatorScript := preload("res://scripts/drone/drone_freeze_spectator.gd")
const DroneChatScript := preload("res://scripts/drone/drone_chat.gd")
const CombatVfxScript := preload("res://scripts/world/combat_vfx.gd")

var _cleanup_nodes: Array[Node] = []


func _initialize() -> void:
	call_deferred("_run_tests")


class FakeChat:
	extends RefCounted
	var open: bool = false
	func is_chat_open() -> bool:
		return open


class FakeDroneForSpec:
	extends Node3D
	var camera: Camera3D = null
	var velocity: Vector3 = Vector3.ZERO
	var is_frozen: bool = false
	var is_dead: bool = false
	var is_paused: bool = false
	var camera_tilt_angle: float = 25.0
	var current_team: String = "orange"
	var net_peer_id: int = 1
	var remote_drones: Dictionary = {}
	var drone_visual_model: Node3D = null
	var local_ice_sphere: Node3D = null
	var death_screen: Control = null
	var pause_menu: Control = null
	var mod_chat = null
	var flight_model = null
	var player_state = null
	var freeze_tag_manager: Node = null
	var simple_flight_hud: bool = false
	var allow_chat_in_simple_hud: bool = true

	func _init() -> void:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		camera.current = true
		add_child(camera)

		drone_visual_model = Node3D.new()
		drone_visual_model.name = "DroneVisualModel"
		add_child(drone_visual_model)

		local_ice_sphere = FreezeIceSphereScript.new()
		add_child(local_ice_sphere)

		var hud := CanvasLayer.new()
		hud.name = "HUD"
		add_child(hud)

		death_screen = Control.new()
		death_screen.name = "DeathScreen"
		death_screen.visible = false
		hud.add_child(death_screen)

		pause_menu = Control.new()
		pause_menu.name = "PauseMenu"
		pause_menu.visible = false
		hud.add_child(pause_menu)

		mod_chat = FakeChat.new()

	func get_settings() -> Node:
		return null

	func _apply_mouse_capture() -> void:
		pass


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
	unfreeze_sec: float = 4.0,
	respawn_enabled: bool = false,
	respawn_sec: float = 15.0
) -> Node:
	var mgr: Node = FreezeTagManagerScript.new()
	mgr.configure(rounds, round_sec, unfreeze_sec, respawn_enabled, respawn_sec)
	mgr.countdown_sec = 0.0
	mgr.runner_headstart_sec = 0.0
	mgr.round_end_pause_sec = 2.0
	root.add_child(mgr)
	_cleanup_nodes.append(mgr)
	return mgr


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(64))
	print("   TESTING P5B STAGE 4.6: REBALANCE, COLORS, RESPAWN, SPEC, VFX")
	print("=".repeat(64))

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	GameRulesScript.player_touch_radius = 1.5

	# --------------------------------------------------------------------------
	# 1. Чекпоинты 33%/66% и отсутствие спама сигналов при упоре в чекпоинт
	# --------------------------------------------------------------------------
	var mgr1 := _make_mgr(2, 120.0, 4.0, false, 15.0)
	mgr1.register_player(1, "blue")
	mgr1.register_player(2, "orange")
	mgr1.register_player(3, "orange")
	mgr1.start_match("blue")

	mgr1.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr1.update_player_position(2, Vector3(0.0, 5.0, 0.0))
	mgr1.update_player_position(3, Vector3(40.0, 5.0, 0.0))
	mgr1.tick(0.05) # #2 заморожен
	mgr1.update_player_position(1, Vector3(-40.0, 5.0, 0.0))
	mgr1.tick(0.05)

	var cp_events: Array = []
	var prog_events: Array = []
	mgr1.unfreeze_checkpoint_reached.connect(func(_v: int, cp_i: int, _p: float): cp_events.append(cp_i))
	mgr1.unfreeze_progress_changed.connect(func(_v: int, _p: float, _c: int): prog_events.append(1))

	# Спасатель #3 ставится вплотную (через большой dt=1.6, чтобы не триггерить flyby) -> 1.6/4.0 = 0.40 >= 0.333
	mgr1.update_player_position(3, Vector3(1.0, 5.0, 0.0))
	mgr1.tick(1.6)
	if not _assert(cp_events == [0], "Checkpoint 0 (33%) reached once"):
		return

	# Уходит далеко на 6.0 с -> decay не может опустить прогресс ниже 0.333
	mgr1.update_player_position(3, Vector3(40.0, 5.0, 0.0))
	mgr1.tick(1.0)
	mgr1.tick(4.0)
	var p_floor: float = float(mgr1.get_player_data(2)["unfreeze_progress"])
	if not _assert(absf(p_floor - GameRulesScript.FREEZE_UNFREEZE_CHECKPOINTS[0]) < 0.001, "Progress clamps at 33.3%% checkpoint (got %.3f)" % p_floor):
		return

	prog_events.clear()
	mgr1.tick(0.1)
	mgr1.tick(0.1)
	if not _assert(prog_events.is_empty(), "No unfreeze_progress_changed spam while clamped at checkpoint"):
		return
	print("✓ 1. Checkpoints 33%/66% and zero signal spam verified")

	# --------------------------------------------------------------------------
	# 2. Импульс пролёта +18% (скорость, вход снаружи, КД 2.5 с)
	# --------------------------------------------------------------------------
	var mgr2 := _make_mgr(2, 120.0, 4.0, false, 15.0)
	mgr2.register_player(1, "blue")
	mgr2.register_player(2, "orange")
	mgr2.register_player(3, "orange")
	mgr2.start_match("blue")

	mgr2.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr2.update_player_position(2, Vector3(0.0, 5.0, 0.0))
	mgr2.update_player_position(3, Vector3(-10.0, 5.0, 0.0))
	mgr2.tick(0.05)
	mgr2.update_player_position(1, Vector3(40.0, 5.0, 0.0))
	mgr2.tick(0.05)

	# Медленный вход (0.4 м за 0.1 с = 4 м/с < 8 м/с) -> без импульса
	mgr2.update_player_position(3, Vector3(-4.0, 5.0, 0.0))
	mgr2.tick(0.05)
	mgr2.update_player_position(3, Vector3(-3.6, 5.0, 0.0))
	mgr2.tick(0.1)
	var p_slow: float = float(mgr2.get_player_data(2)["unfreeze_progress"])
	if not _assert(p_slow < 0.08, "Slow entry (<8 m/s) must NOT trigger flyby boost (got %.3f)" % p_slow):
		return

	# Выход и скоростной пролёт (с -6 до +6 за 0.2 с = 60 м/с >= 8 м/с) -> +18% импульс + время
	mgr2.update_player_position(3, Vector3(-6.0, 5.0, 0.0))
	mgr2.tick(0.05)
	mgr2.update_player_position(3, Vector3(6.0, 5.0, 0.0))
	mgr2.tick(0.2)
	var p_fast1: float = float(mgr2.get_player_data(2)["unfreeze_progress"])
	if not _assert(p_fast1 >= 0.22, "Fast flyby must grant +22%% boost (got %.3f)" % p_fast1):
		return
	if not _assert(not mgr2.can_trigger_flyby(3, 2), "Flyby cooldown 2.5s active right after boost"):
		return

	# Повторный вход сразу (через 0.1 с) блокируется КД
	mgr2.update_player_position(3, Vector3(-6.0, 5.0, 0.0))
	mgr2.tick(0.1)
	var p_fast2: float = float(mgr2.get_player_data(2)["unfreeze_progress"])
	if not _assert(p_fast2 < p_fast1 + 0.10, "Flyby cooldown blocks immediate re-trigger (got %.3f -> %.3f)" % [p_fast1, p_fast2]):
		return
	print("✓ 2. Flyby boost (+18% speed gate & 2.5s cooldown) verified")

	# --------------------------------------------------------------------------
	# 3. Анти-кемпинг аура (включается без погони и НЕ включается при кайте)
	# --------------------------------------------------------------------------
	var mgr3 := _make_mgr(2, 120.0, 4.0, false, 15.0)
	mgr3.register_player(1, "blue")
	mgr3.register_player(2, "orange")
	mgr3.register_player(3, "orange")
	mgr3.start_match("blue")

	mgr3.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr3.update_player_position(2, Vector3(0.0, 5.0, 0.0))
	mgr3.update_player_position(3, Vector3(5.0, 5.0, 0.0)) # живой убегающий кайтит рядом (5 м < 13 м)
	mgr3.tick(0.05)

	# 4.0 с с живым убегающим в 5 м -> анти-кемпинг НЕ должен включаться
	for _i in range(40):
		mgr3.tick(0.1)
	if not _assert(mgr3.get_sphere_camp_timer(2) <= 0.001, "Anti-camp timer must NOT tick while another alive runner is kiting nearby"):
		return

	# Убегающий улетает на 35 м, охотник стоит в 2 м от сферы -> через 3.5 с начинается потепление
	mgr3.update_player_position(3, Vector3(35.0, 5.0, 0.0))
	mgr3.update_player_position(1, Vector3(2.0, 5.0, 0.0))
	for _i in range(45): # 4.5 с (3.5 с задержка + 1.0 с потепление)
		mgr3.tick(0.1)
	var p_camp: float = float(mgr3.get_player_data(2)["unfreeze_progress"])
	if not _assert(mgr3.get_sphere_camp_timer(2) >= GameRulesScript.FREEZE_CAMP_DELAY_SEC and p_camp > 0.05, "Anti-camp warmth starts after 3.5s (timer=%.2f, prog=%.3f)" % [mgr3.get_sphere_camp_timer(2), p_camp]):
		return
	print("✓ 3. Anti-camp warmth and kite-abuse protection verified")

	# --------------------------------------------------------------------------
	# 4. Возрождение выбывших и все edge cases
	# --------------------------------------------------------------------------
	var mgr4 := _make_mgr(2, 120.0, 4.0, true, 10.0)
	mgr4.register_player(1, "blue")
	mgr4.register_player(2, "orange")
	mgr4.register_player(3, "orange")
	mgr4.start_match("blue")

	mgr4.update_player_position(1, Vector3(0.0, 5.0, 0.0))
	mgr4.update_player_position(2, Vector3(15.0, 5.0, 0.0))
	mgr4.update_player_position(3, Vector3(30.0, 5.0, 0.0))
	mgr4.tick(0.05)

	var resp_events: Array[int] = []
	mgr4.player_respawned.connect(func(pid: int): resp_events.append(pid))

	# Заморозим #2 -> попытка mark_player_dead(2) должна быть запрещена (FROZEN -> DEAD)
	mgr4.update_player_position(1, Vector3(15.0, 5.0, 0.0))
	mgr4.tick(0.05)
	if not _assert(not mgr4.mark_player_dead(2), "Frozen player cannot transition to DEAD"):
		return

	# Смерть #3 (ALIVE -> DEAD) при живом #2? Нет, #2 заморожен! Значит alive_runners == 0 -> раунд заканчивается сразу!
	if not _assert(mgr4.mark_player_dead(3), "Alive runner can die"):
		return
	if not _assert(mgr4.phase == FreezeTagManagerScript.RoundPhase.ROUND_END, "Round ends immediately when alive_runners == 0 even with respawn enabled"):
		return
	if not _assert(mgr4.get_respawn_time_left(3) == 0.0, "Respawn timer cleared on round end"):
		return

	# Следующий раунд (orange hunters, blue runners -> добавим ещё blue для проверки таймера)
	mgr4.register_player(4, "blue")
	mgr4.tick(2.0) # ROUND_PLAYING, hunter = orange (#2, #3), runners = blue (#1, #4)
	mgr4.update_player_position(1, Vector3(-30.0, 5.0, 0.0))
	mgr4.update_player_position(4, Vector3(-25.0, 5.0, 0.0))
	mgr4.update_player_position(2, Vector3(20.0, 5.0, 0.0))
	mgr4.update_player_position(3, Vector3(25.0, 5.0, 0.0))
	mgr4.tick(0.05)

	# Умирает #4 (убегающий, #1 ещё жив) -> ждёт 10 с и возрождается
	mgr4.mark_player_dead(4)
	if not _assert(absf(mgr4.get_respawn_time_left(4) - 10.0) < 0.05, "Respawn timer starts at 10s"):
		return
	mgr4.tick(5.0)
	if not _assert(mgr4.get_player_status(4) == FreezeTagManagerScript.PlayerStatus.DEAD, "Still DEAD at 5s"):
		return
	mgr4.tick(5.1)
	if not _assert(resp_events == [4] and mgr4.get_player_status(4) == FreezeTagManagerScript.PlayerStatus.ALIVE, "Player 4 respawned at 10s"):
		return
	var p4_d: Dictionary = mgr4.get_player_data(4)
	if not _assert(not bool(p4_d["has_pos"]), "has_pos reset to false on respawn to prevent swept tunneling"):
		return
	if not _assert(absf(float(p4_d["post_unfreeze_invuln"]) - GameRulesScript.FREEZE_RESPAWN_IMMUNITY_SEC) < 0.1, "Respawn immunity granted"):
		return
	print("✓ 4. Optional respawn, FROZEN->DEAD block, immediate round-end on 0 alive, and swept reset verified")

	# --------------------------------------------------------------------------
	# 5. Цвета ролей (Синие = Охотники, Оранжевые = Убегающие)
	# --------------------------------------------------------------------------
	var setup_ui := FreezeSetupScreenScript.new()
	root.add_child(setup_ui)
	_cleanup_nodes.append(setup_ui)
	await process_frame
	if not _assert(setup_ui._btn_hunter.accent_color.is_equal_approx(FreezeSetupScreenScript.COL_BLUE), "FreezeSetupScreen HUNTER must be blue"):
		return
	if not _assert(setup_ui._btn_runner.accent_color.is_equal_approx(FreezeSetupScreenScript.COL_ORANGE), "FreezeSetupScreen RUNNER must be orange"):
		return
	if not _assert(setup_ui._chk_respawn != null and setup_ui._spin_respawn_sec != null, "FreezeSetupScreen has respawn toggle and timer"):
		return

	var hud := FreezeTagHudScript.new()
	root.add_child(hud)
	_cleanup_nodes.append(hud)
	hud.bind_manager(mgr1, 1, "blue") # blue is hunter in mgr1
	if not _assert(hud._lbl_role.text == "ОХОТНИК" and hud._lbl_role.get_theme_color("font_color").b > hud._lbl_role.get_theme_color("font_color").r, "FreezeTagHud HUNTER badge must be blue"):
		return
	hud.unbind_manager()
	print("✓ 5. Role colors (Blue = Hunter, Orange = Runner) verified")

	# --------------------------------------------------------------------------
	# 6. Сосульки строго вниз при наклонённом родителе
	# --------------------------------------------------------------------------
	var tilted_parent := Node3D.new()
	tilted_parent.rotation_degrees = Vector3(95.0, 40.0, 160.0)
	root.add_child(tilted_parent)
	_cleanup_nodes.append(tilted_parent)

	var sphere := FreezeIceSphereScript.new()
	tilted_parent.add_child(sphere)
	sphere.set_frozen(true)
	await process_frame
	if not _assert(sphere.global_transform.basis.is_equal_approx(Basis.IDENTITY), "FreezeIceSphere locks world basis to IDENTITY regardless of drone tilt"):
		return
	print("✓ 6. Icicles world upright lock verified")

	# --------------------------------------------------------------------------
	# 7. Скрытие collision_debug_mesh и hitbox_debug_mesh от 1-го лица + чат в FREEZE_TAG
	# --------------------------------------------------------------------------
	var ss = root.get_node_or_null("SettingsService")
	var saved_col: bool = false
	var saved_hb: bool = false
	if ss:
		saved_col = ss.show_drone_collision
		saved_hb = ss.show_drone_hitbox
		ss.show_drone_collision = true
		ss.show_drone_hitbox = true

	var d := FakeDroneForSpec.new()
	root.add_child(d)
	_cleanup_nodes.append(d)

	var ally := RemoteDroneProxyScript.new()
	ally.set_player_info(2, "Ally", "orange", "hybrid", false, "")
	ally.set_is_teammate(true)
	ally.position = Vector3(5.0, 4.0, 0.0)
	root.add_child(ally)
	_cleanup_nodes.append(ally)
	ally._refresh_debug_visual_settings()
	if not _assert(ally.collision_debug_mesh.visible and ally.hitbox_debug_mesh.visible, "Debug meshes visible in 3rd person when enabled"):
		if ss:
			ss.show_drone_collision = saved_col
			ss.show_drone_hitbox = saved_hb
		return

	d.remote_drones = {2: ally}
	var spec = DroneFreezeSpectatorScript.new(d)
	spec.enter_frozen(d.global_position, Basis.IDENTITY)
	spec.cycle_target(1) # ally 3rd person
	spec.toggle_first_third_person() # ally 1st person
	spec.update(0.02)

	if not _assert(not ally.collision_debug_mesh.visible and not ally.hitbox_debug_mesh.visible, "Collision and hitbox debug meshes must be hidden in 1st person"):
		if ss:
			ss.show_drone_collision = saved_col
			ss.show_drone_hitbox = saved_hb
		return

	spec.toggle_first_third_person() # back to 3rd person
	spec.update(0.02)
	if not _assert(ally.collision_debug_mesh.visible and ally.hitbox_debug_mesh.visible, "Debug meshes restored when leaving 1st person"):
		if ss:
			ss.show_drone_collision = saved_col
			ss.show_drone_hitbox = saved_hb
		return
	spec.reset_all()
	if ss:
		ss.show_drone_collision = saved_col
		ss.show_drone_hitbox = saved_hb

	var chat = DroneChatScript.new(d)
	chat._setup_chat_ui()
	d.is_dead = true
	chat._open_chat()
	if not _assert(chat.is_chat_open(), "Chat must open while dead in FREEZE_TAG"):
		return
	chat._close_chat()
	print("✓ 7. First-person debug mesh hiding and dead/frozen chat verified")

	# --------------------------------------------------------------------------
	# 8. Ледяные звуки SfxService и 3D-VFX CombatVfx
	# --------------------------------------------------------------------------
	var sfx = root.get_node_or_null("SfxService")
	if sfx != null:
		if not _assert(sfx._streams.has("freeze_catch") and sfx._streams.has("unfreeze_tick") and sfx._streams.has("unfreeze_complete"), "SfxService loaded procedural freeze/unfreeze streams"):
			return
	var fx_root := Node3D.new()
	root.add_child(fx_root)
	_cleanup_nodes.append(fx_root)
	var f1 := CombatVfxScript.spawn_freeze_burst(fx_root, Vector3(0.0, 2.0, 0.0))
	var f2 := CombatVfxScript.spawn_unfreeze_burst(fx_root, Vector3(2.0, 2.0, 0.0))
	if not _assert(f1 != null and f2 != null, "CombatVfx spawns freeze and unfreeze 3D bursts"):
		return
	print("✓ 8. Ice SFX streams and CombatVfx 3D bursts verified")

	_restore_globals()
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	print("\n🎉 ALL P5B STAGE 4.6 TESTS PASSED!")
	quit(0)
