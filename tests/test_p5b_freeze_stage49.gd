extends SceneTree

const GameRulesScript := preload("res://autoload/game_rules.gd")
const FreezeTagHudScript := preload("res://scripts/ui/freeze_tag_hud.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const FreezeIceSphereScript := preload("res://scripts/world/freeze_ice_sphere.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const DroneFreezeSpectatorScript := preload("res://scripts/drone/drone_freeze_spectator.gd")

var _failed: bool = false
var _cleanup_nodes: Array[Node] = []


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("FAIL: " + msg)
		_failed = true
		quit(1)
		return false
	return true


class FakeSpectatorDrone extends Node3D:
	var net_peer_id: int = 1
	var current_team: String = "blue"
	var is_frozen: bool = false
	var is_dead: bool = false
	var is_paused: bool = false
	var velocity: Vector3 = Vector3.ZERO
	var player_state: Variant = null
	var flight_model: Variant = null
	var camera: Camera3D = null
	var camera_tilt_angle: float = 25.0
	var drone_visual_model: Node3D = null
	var local_ice_sphere: Node3D = null
	var pause_menu: Control = null
	var end_game_scoreboard: Control = null
	var mod_chat: Variant = null
	var freeze_tag_manager: Node = null
	var remote_drones: Dictionary = {}

	func _ready() -> void:
		if camera == null:
			camera = Camera3D.new()
			add_child(camera)

	func _apply_mouse_capture() -> void:
		pass


func _test_hud_4v4_avatars_and_catch_fx() -> void:
	var orig_mode: int = GameRulesScript.play_mode
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG

	if not _assert(FreezeTagHudScript.SLOT_SIZE_PX >= 48, "SLOT_SIZE_PX must be >= 48 to match center card height"):
		GameRulesScript.play_mode = orig_mode
		return

	var mgr := FreezeTagManagerScript.new()
	mgr.countdown_sec = 0.0
	mgr.runner_headstart_sec = 0.0
	_cleanup_nodes.append(mgr)
	root.add_child(mgr)
	for pid in range(1, 5):
		mgr.register_player(pid, "blue")
	for pid in range(5, 9):
		mgr.register_player(pid, "orange")
	mgr.start_match("blue")

	for vp_sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var sv := SubViewport.new()
		sv.size = vp_sz
		sv.render_target_update_mode = SubViewport.UPDATE_ONCE
		_cleanup_nodes.append(sv)
		root.add_child(sv)

		var hud: Control = FreezeTagHudScript.new()
		sv.add_child(hud)
		hud.bind_manager(mgr, 1, "blue")
		await process_frame
		await process_frame

		var top_rect := Rect2(hud._top_panel.position, hud._top_panel.size)
		var mm_rect := Rect2(hud.minimap.position, hud.minimap.size)
		var f3_rect := Rect2(16.0, 14.0, 210.0, 22.0)
		if not _assert(not top_rect.intersects(mm_rect), "4v4 FreezeTopBar must not intersect minimap at %dx%d" % [vp_sz.x, vp_sz.y]):
			GameRulesScript.play_mode = orig_mode
			return
		if not _assert(not top_rect.intersects(f3_rect), "4v4 FreezeTopBar must not intersect F3/H hint at %dx%d" % [vp_sz.x, vp_sz.y]):
			GameRulesScript.play_mode = orig_mode
			return

		if vp_sz.x == 1280:
			# Поимка от другого охотника не должна включать локальный экранный эффект
			hud._on_player_frozen(5, 2, Vector3.ZERO)
			if not _assert(not hud._catch_flash_rect.visible and not hud._catch_badge_panel.visible, "Catch FX must NOT trigger for another hunter"):
				GameRulesScript.play_mode = orig_mode
				return

			# Поимка локальным охотником включает вспышку и бейдж
			hud._on_player_frozen(5, 1, Vector3.ZERO)
			if not _assert(hud._catch_flash_rect.visible and hud._catch_badge_panel.visible, "Catch FX must trigger for local hunter"):
				GameRulesScript.play_mode = orig_mode
				return

			hud.hide_for_match_end()
			if not _assert(not hud._catch_flash_rect.visible and not hud._catch_badge_panel.visible, "hide_for_match_end must hide Catch FX"):
				GameRulesScript.play_mode = orig_mode
				return

	GameRulesScript.play_mode = orig_mode


func _test_honest_hitbox_and_ice_sphere_scale() -> void:
	var orig_mode: int = GameRulesScript.play_mode
	var orig_touch: float = GameRulesScript.player_touch_radius
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG

	# 1. Anti-bus shrink не должен действовать в FREEZE_TAG
	var proxy := RemoteDroneProxyScript.new()
	_cleanup_nodes.append(proxy)
	root.add_child(proxy)
	proxy.set_player_info(22, "Runner", "orange", "hybrid", false, "")
	GameRulesScript.player_touch_radius = 2.4
	proxy.set_anti_bus_shrunk(true)
	if not _assert(is_equal_approx(proxy.get_effective_touch_hitbox_radius(), 2.4), "Anti-bus shrink must NOT shrink hitbox in FREEZE_TAG"):
		GameRulesScript.play_mode = orig_mode
		GameRulesScript.player_touch_radius = orig_touch
		return

	# 2. Ледяная сфера повторяет радиус хитбокса, а кольца разморозки не масштабируются
	var sphere := FreezeIceSphereScript.new()
	_cleanup_nodes.append(sphere)
	root.add_child(sphere)
	for r_val in [0.8, 1.5, 2.5]:
		GameRulesScript.player_touch_radius = r_val
		sphere.set_frozen(true)
		var expected_scale: float = r_val / GameRulesScript.FREEZE_ICE_SPHERE_RADIUS
		if not _assert(absf(sphere.ice_mesh.scale.x - expected_scale) < 0.005, "Ice sphere scale must match touch radius %.1f" % r_val):
			GameRulesScript.play_mode = orig_mode
			GameRulesScript.player_touch_radius = orig_touch
			return
		if not _assert(absf(sphere.indicator_root.position.y - (r_val + 0.45)) < 0.01, "Indicator height must follow sphere radius %.1f" % r_val):
			GameRulesScript.play_mode = orig_mode
			GameRulesScript.player_touch_radius = orig_touch
			return
		if not _assert(is_equal_approx(sphere.rescue_rings_root.scale.x, 1.0), "Rescue rings root must stay at 1.0 world scale"):
			GameRulesScript.play_mode = orig_mode
			GameRulesScript.player_touch_radius = orig_touch
			return

	# 3. FreezeTagManager замораживает ровно на границе GameRules.get_player_touch_radius()
	GameRulesScript.player_touch_radius = 2.2
	var mgr := FreezeTagManagerScript.new()
	mgr.countdown_sec = 0.0
	mgr.runner_headstart_sec = 0.0
	_cleanup_nodes.append(mgr)
	root.add_child(mgr)
	mgr.register_player(1, "blue")
	mgr.register_player(2, "orange")
	mgr.start_match("blue")
	mgr.update_player_position(1, Vector3.ZERO)
	mgr.update_player_position(2, Vector3(2.35, 0.0, 0.0))
	mgr.tick(0.05)
	if not _assert(mgr.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.ALIVE, "Runner outside 2.2m hitbox must stay ALIVE"):
		GameRulesScript.play_mode = orig_mode
		GameRulesScript.player_touch_radius = orig_touch
		return
	mgr.update_player_position(2, Vector3(2.15, 0.0, 0.0))
	mgr.tick(0.05)
	if not _assert(mgr.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Runner inside 2.2m hitbox must be FROZEN"):
		GameRulesScript.play_mode = orig_mode
		GameRulesScript.player_touch_radius = orig_touch
		return

	GameRulesScript.play_mode = orig_mode
	GameRulesScript.player_touch_radius = orig_touch


func _test_spectator_reticle_and_redesign() -> void:
	for vp_sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var sv := SubViewport.new()
		sv.size = vp_sz
		sv.render_target_update_mode = SubViewport.UPDATE_ONCE
		_cleanup_nodes.append(sv)
		root.add_child(sv)

		var drone := FakeSpectatorDrone.new()
		sv.add_child(drone)

		var hud := CanvasLayer.new()
		hud.name = "HUD"
		drone.add_child(hud)

		var reticle := Control.new()
		reticle.name = "Reticle"
		reticle.visible = true
		hud.add_child(reticle)

		var ally := RemoteDroneProxyScript.new()
		ally.name = "AllyProxy"
		ally.set_player_info(12, "AllyOne", "blue", "hybrid", true)
		ally.set_is_teammate(true)
		ally.is_frozen = false
		ally.is_dead = false
		sv.add_child(ally)
		drone.remote_drones[12] = ally

		var spec := DroneFreezeSpectatorScript.new(drone)
		spec.enter_frozen(Vector3.ZERO, Basis.IDENTITY)
		await process_frame
		await process_frame

		if not _assert(not reticle.visible, "Reticle must be hidden in OWN_SPHERE mode"):
			return

		spec.cycle_target(1) # переключились на союзника (ALLY_THIRD_PERSON)
		if not _assert(spec.view_mode == DroneFreezeSpectatorScript.ViewMode.ALLY_THIRD_PERSON and not reticle.visible, "Reticle must be hidden in ALLY_THIRD_PERSON mode"):
			return

		spec.toggle_first_third_person() # ALLY_FIRST_PERSON
		if not _assert(spec.view_mode == DroneFreezeSpectatorScript.ViewMode.ALLY_FIRST_PERSON and reticle.visible, "Reticle must be visible in ALLY_FIRST_PERSON mode"):
			return

		spec.toggle_first_third_person() # обратно в 3-е лицо
		if not _assert(not reticle.visible, "Reticle must hide again when returning to ALLY_THIRD_PERSON"):
			return

		# Проверка редизайна панели зрителя (размеры в вьюпорте + Acid Volt ChamferStyleBox на кнопках)
		var bar_rect := Rect2(spec._spec_bar.position, spec._spec_bar.size)
		var vp_rect := Rect2(Vector2.ZERO, Vector2(vp_sz))
		if not _assert(vp_rect.encloses(bar_rect), "FreezeSpectatorBar must fit inside viewport %dx%d" % [vp_sz.x, vp_sz.y]):
			return
		if not _assert(spec._btn_prev.get_theme_stylebox("normal") is ChamferStyleBox and spec._btn_view_mode.get_theme_stylebox("normal") is ChamferStyleBox, "Spectator bar buttons must use Acid Volt ChamferStyleBox"):
			return

		spec.reset_all()
		if not _assert(reticle.visible, "Reticle visibility must be restored after reset_all()"):
			return


func _test_hunter_catch_sfx() -> void:
	var sfx: Node = root.get_node_or_null("SfxService")
	if not _assert(sfx != null, "SfxService autoload must exist"):
		return
	if not _assert(sfx._streams.has("freeze_hunter_catch"), "SfxService must build freeze_hunter_catch stream"):
		return
	sfx.play_freeze_hunter_catch()
	var active_found: bool = false
	for v in sfx._voices_2d:
		if v.is_active and v.key == "freeze_hunter_catch":
			active_found = true
			break
	if not _assert(active_found, "play_freeze_hunter_catch() must activate a 2D voice"):
		return


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	await _test_hud_4v4_avatars_and_catch_fx()
	if _failed: return
	_test_honest_hitbox_and_ice_sphere_scale()
	if _failed: return
	await _test_spectator_reticle_and_redesign()
	if _failed: return
	_test_hunter_catch_sfx()
	if _failed: return

	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	print("✅ PASS: test_p5b_freeze_stage49")
	quit(0)
