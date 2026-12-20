extends SceneTree

# ==============================================================================
# test_p5b_freeze_visual_hud.gd: Тесты Этапа 3 «Заморозки» (П5б)
# Покрывает:
#   1) FreezeIceSphere: кэшируемый ArrayMesh, отсутствие коллизий/ламп,
#      состояния заморозки/разморозки/post_unfreeze_invuln, сброс.
#   2) RemoteDroneProxy: set_frozen_state, apply_network_state(is_frozen), reset_drone.
#   3) DroneFreezeSpectator: enter_frozen, фильтрация целей, cycle_target,
#      блокировка ввода при чате/паузе, enter_dead (1.5 с автопереход), reset_all.
#   4) MinimapHud: player-up координаты (yaw 0/90), clamp, стрелки высоты ▲/▼, кэш карты.
#   5) FreezeTagHud: привязка к FreezeTagManager, счёт/роль/счётчики/баннеры.
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const FreezeIceSphereScript := preload("res://scripts/world/freeze_ice_sphere.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const DroneFreezeSpectatorScript := preload("res://scripts/drone/drone_freeze_spectator.gd")
const MinimapHudScript := preload("res://scripts/ui/minimap_hud.gd")
const FreezeTagHudScript := preload("res://scripts/ui/freeze_tag_hud.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const UIIconsScript := preload("res://ui/ui_icons.gd")
const FreezeSetupScreenScript := preload("res://ui/freeze_setup_screen.gd")

var _cleanup_nodes: Array[Node] = []
var _failed: bool = false


class FakeChat:
	extends RefCounted
	var open: bool = false
	func is_chat_open() -> bool:
		return open


class FakeDrone:
	extends Node3D
	var camera: Camera3D = null
	var velocity: Vector3 = Vector3(4.0, 2.0, -3.0)
	var is_frozen: bool = false
	var is_dead: bool = false
	var is_paused: bool = false
	var camera_tilt_angle: float = 25.0
	var current_team: String = "blue"
	var net_peer_id: int = 1
	var remote_drones: Dictionary = {}
	var drone_visual_model: Node3D = null
	var local_ice_sphere: Node3D = null
	var death_screen: Control = null
	var pause_menu: Control = null
	var mod_chat = null
	var flight_model = null
	var player_state = null

	func _init() -> void:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		camera.current = true
		add_child(camera)

		drone_visual_model = Node3D.new()
		drone_visual_model.name = "DroneVisualModel"
		drone_visual_model.visible = false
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


func _restore_globals() -> void:
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY


func _fail(msg: String) -> void:
	_failed = true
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


func _has_forbidden_children(node: Node) -> bool:
	for ch in node.get_children():
		if ch is CollisionShape3D or ch is Light3D:
			return true
		if _has_forbidden_children(ch):
			return true
	return false


func _test_ice_sphere() -> void:
	var s1: Node3D = FreezeIceSphereScript.new()
	var s2: Node3D = FreezeIceSphereScript.new()
	_cleanup_nodes.append(s1)
	_cleanup_nodes.append(s2)
	root.add_child(s1)
	root.add_child(s2)

	var m1: ArrayMesh = FreezeIceSphereScript.get_cached_ice_mesh()
	var m2: ArrayMesh = FreezeIceSphereScript.get_cached_ice_mesh()
	if not _assert(m1 != null and m1 == m2, "FreezeIceSphere must share one cached ArrayMesh"):
		return
	if not _assert(m1.get_surface_count() > 0, "Cached ice ArrayMesh must have surfaces"):
		return
	if not _assert(not _has_forbidden_children(s1), "FreezeIceSphere must have NO CollisionShape3D and NO Light3D"):
		return

	s1.set_frozen(true)
	s1.set_unfreeze_progress(0.45, true)
	if not _assert(s1.ice_mesh.visible, "IceMesh should become visible when frozen"):
		return
	if not _assert(s1.indicator_root.visible and s1.progress_label.text == "❄ 45%", "Unfreeze indicator should show 45%"):
		return

	s1.set_frozen(false)
	s1.set_invuln_active(true, 1.0)
	if not _assert(not s1.ice_mesh.visible and s1.invuln_mesh.visible, "Invuln halo should show when unfrozen"):
		return

	s1.reset_visuals()
	if not _assert(not s1.ice_mesh.visible and not s1.invuln_mesh.visible and not s1.indicator_root.visible, "reset_visuals must hide all sphere meshes"):
		return


func _test_proxy_freeze() -> void:
	var p: Node3D = RemoteDroneProxyScript.new()
	_cleanup_nodes.append(p)
	root.add_child(p)
	p.set_player_info(10, "Ally", "blue", "hybrid", false, "")
	p.set_is_teammate(true)
	p.target_vel = Vector3(12.0, 0.0, 0.0)

	p.set_frozen_state(true, 0.62, 0.0)
	if not _assert(p.is_frozen and p.target_vel == Vector3.ZERO, "Proxy set_frozen_state(true) must freeze and zero target_vel"):
		return
	if not _assert(p.freeze_ice_sphere != null and p.freeze_ice_sphere.ice_mesh.visible, "Proxy ice sphere must be visible when frozen"):
		return
	if not _assert(p.freeze_ice_sphere.indicator_root.visible and p.freeze_ice_sphere.progress_label.text == "❄ 62%", "Teammate proxy should display 62% indicator"):
		return

	p.reset_drone()
	if not _assert(not p.is_frozen and not p.freeze_ice_sphere.ice_mesh.visible, "Proxy reset_drone must clear frozen state"):
		return

	p.apply_network_state({"is_frozen": true})
	if not _assert(p.is_frozen and p.freeze_ice_sphere.ice_mesh.visible, "Proxy apply_network_state(is_frozen) must toggle sphere"):
		return

	if not _assert(p.hitbox_debug_mesh != null and p.hitbox_debug_mesh.mesh is ArrayMesh, "HitboxDebugMesh must use ArrayMesh wireframe"):
		return
	var hb_mesh := p.hitbox_debug_mesh.mesh as ArrayMesh
	if not _assert(hb_mesh.get_surface_count() > 0 and hb_mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_LINES, "HitboxDebugMesh must use Mesh.PRIMITIVE_LINES"):
		return


func _test_spectator_module() -> void:
	var d := FakeDrone.new()
	_cleanup_nodes.append(d)
	root.add_child(d)
	d.global_position = Vector3(1.0, 5.0, 2.0)

	var ally_alive := RemoteDroneProxyScript.new()
	ally_alive.set_player_info(2, "AliveAlly", "blue", "hybrid", false, "")
	ally_alive.set_is_teammate(true)
	ally_alive.position = Vector3(10.0, 6.0, -5.0)
	_cleanup_nodes.append(ally_alive)
	root.add_child(ally_alive)

	var ally_frozen := RemoteDroneProxyScript.new()
	ally_frozen.set_player_info(3, "FrozenAlly", "blue", "hybrid", false, "")
	ally_frozen.set_is_teammate(true)
	ally_frozen.set_frozen_state(true, 0.2, 0.0)
	_cleanup_nodes.append(ally_frozen)
	root.add_child(ally_frozen)

	var enemy := RemoteDroneProxyScript.new()
	enemy.set_player_info(4, "HunterEnemy", "orange", "hybrid", false, "")
	enemy.set_is_teammate(false)
	_cleanup_nodes.append(enemy)
	root.add_child(enemy)

	d.remote_drones = {2: ally_alive, 3: ally_frozen, 4: enemy}

	var spec = DroneFreezeSpectatorScript.new(d)
	spec.enter_frozen(d.global_position, d.global_transform.basis)
	if not _assert(d.is_frozen and d.velocity == Vector3.ZERO and spec.spectator_active, "enter_frozen must lock drone and activate spectator"):
		return
	if not _assert(spec.spectator_camera != null and spec.spectator_camera.top_level, "SpectatorCamera must have top_level = true"):
		return
	if not _assert(spec.spectator_camera.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "SpectatorCamera must disable physics interpolation"):
		return
	if not _assert(spec.spectator_camera.current and not d.camera.current, "SpectatorCamera must become current"):
		return

	var targets: Array = spec.get_available_targets()
	if not _assert(targets.size() == 2, "Available targets while frozen must include only own sphere + alive unfrozen ally (got %d)" % targets.size()):
		return

	var next_pid: int = spec.cycle_target(1)
	if not _assert(next_pid == 2 and spec.view_mode == DroneFreezeSpectatorScript.ViewMode.ALLY_THIRD_PERSON, "cycle_target must switch to alive ally in 3rd person"):
		return
	spec.toggle_first_third_person()
	if not _assert(spec.view_mode == DroneFreezeSpectatorScript.ViewMode.ALLY_FIRST_PERSON, "toggle_first_third_person must switch to 1st person"):
		return

	d.mod_chat.open = true
	var lmb := InputEventMouseButton.new()
	lmb.button_index = MOUSE_BUTTON_LEFT
	lmb.pressed = true
	if not _assert(not spec.handle_input(lmb), "Spectator must NOT intercept clicks when chat is open"):
		return
	d.mod_chat.open = false

	d.pause_menu.visible = true
	if not _assert(not spec.handle_input(lmb), "Spectator must NOT intercept clicks when PauseMenu is visible"):
		return
	d.pause_menu.visible = false

	spec.reset_all()
	if not _assert(not d.is_frozen and not spec.spectator_active and d.camera.current and not spec.spectator_camera.current, "reset_all must restore drone.camera.current and clear flags"):
		return

	# Проверка enter_dead -> автопереключение через 1.5 с на живого союзника
	d.is_dead = true
	spec.enter_dead()
	spec.update(0.5)
	if not _assert(spec.target_pid == -1, "Dead spectator must wait 1.5s before auto-switching"):
		return
	spec.update(1.1)
	if not _assert(spec.target_pid == 2, "Dead spectator must auto-switch to alive ally after 1.5s"):
		return
	spec.reset_all()


func _test_minimap() -> void:
	# Игрок смотрит вдоль -Z (forward = (0, -1)), цель впереди (-Z) и правее (+X)
	var m1: Dictionary = MinimapHudScript.world_to_minimap(
		Vector3(10.0, 0.0, -20.0),
		Vector3.ZERO,
		Vector2(0.0, -1.0),
		90.0,
		90.0
	)
	var off1: Vector2 = m1["offset"]
	if not _assert(absf(off1.x - 10.0) < 0.01 and absf(off1.y - (-20.0)) < 0.01, "Forward -Z should map to -Y (up) and +X to +X"):
		return

	# Игрок повернулся на 90° вправо (forward = (+1, 0)): цель строго впереди (+X) должна быть сверху (-Y)
	var m2: Dictionary = MinimapHudScript.world_to_minimap(
		Vector3(30.0, 0.0, 0.0),
		Vector3.ZERO,
		Vector2(1.0, 0.0),
		90.0,
		90.0
	)
	var off2: Vector2 = m2["offset"]
	if not _assert(absf(off2.x) < 0.01 and off2.y < -25.0, "Player-up rotation must map world ahead to minimap up (-Y)"):
		return

	# Стрелки высоты ▲ / ▼ при |dy| > 3 м
	if not _assert(MinimapHudScript.compute_height_indicator(10.0, 5.0) == 1, "dy=+5 must give +1 (▲)"):
		return
	if not _assert(MinimapHudScript.compute_height_indicator(1.0, 5.0) == -1, "dy=-4 must give -1 (▼)"):
		return
	if not _assert(MinimapHudScript.compute_height_indicator(7.5, 5.0) == 0, "dy=+2.5 must give 0"):
		return

	# Кэш препятствий карты
	var map_root := Node3D.new()
	_cleanup_nodes.append(map_root)
	var floor_box := CSGBox3D.new()
	floor_box.size = Vector3(100.0, 1.0, 100.0)
	map_root.add_child(floor_box)
	var pillar := CSGBox3D.new()
	pillar.size = Vector3(4.0, 10.0, 4.0)
	pillar.position = Vector3(12.0, 5.0, -8.0)
	map_root.add_child(pillar)

	var mm: Control = MinimapHudScript.new()
	_cleanup_nodes.append(mm)
	root.add_child(mm)
	mm.rebuild_map_cache(map_root)
	if not _assert(mm._static_rects.size() == 1 and mm._has_arena_bounds, "Minimap cache must store obstacle rect and arena bounds, skipping giant floor"):
		return


func _test_freeze_hud() -> void:
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	var mgr: Node = FreezeTagManagerScript.new()
	_cleanup_nodes.append(mgr)
	root.add_child(mgr)
	mgr.configure(6, 120.0, 5.0)
	mgr.countdown_sec = 0.0
	mgr.register_player(1, "blue")
	mgr.register_player(2, "orange")
	mgr.start_match("orange")

	var hud: Control = FreezeTagHudScript.new()
	_cleanup_nodes.append(hud)
	root.add_child(hud)
	hud.bind_manager(mgr, 1, "blue")

	if not _assert(hud._lbl_round.text == "РАУНД 1/6", "FreezeTagHud must show round 1/6"):
		return
	if not _assert(hud._lbl_role.text == "УБЕГАЮЩИЙ", "FreezeTagHud must show УБЕГАЮЩИЙ for blue when hunter is orange"):
		return
	if not _assert(hud._banner_panel.visible, "FreezeTagHud must show round start banner"):
		return

	hud.unbind_manager()


func _assert_control_in_viewport(ctrl: Control, vp_size: Vector2i, label: String) -> bool:
	var r := Rect2(ctrl.position, ctrl.size)
	var inside: bool = r.position.x >= 0.0 and r.position.y >= 0.0 and r.end.x <= float(vp_size.x) + 0.5 and r.end.y <= float(vp_size.y) + 0.5
	return _assert(inside and r.size.x > 1.0 and r.size.y > 1.0, "%s must fit inside %dx%d (got pos=%s size=%s)" % [label, vp_size.x, vp_size.y, str(r.position), str(r.size)])


func _test_freeze_hud_layout_and_icons() -> void:
	var ff_icon: Texture2D = UIIconsScript.get_free_flight_mode_icon()
	if not _assert(ff_icon != null and ff_icon.get_width() >= 128 and ff_icon.get_height() >= 128, "Free flight icon must be >= 128x128"):
		return
	var ov_run: Texture2D = FreezeSetupScreenScript.get_role_frost_overlay(false)
	var ov_hunt: Texture2D = FreezeSetupScreenScript.get_role_frost_overlay(true)
	if not _assert(ov_run != null and ov_run.get_width() >= 128 and ov_hunt != null and ov_hunt.get_width() >= 128, "Role frost overlays must be >= 128x128"):
		return

	var resolutions: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
	var f3_hint_rect := Rect2(16.0, 14.0, 210.0, 22.0)

	for vp_sz in resolutions:
		var sv := SubViewport.new()
		sv.size = vp_sz
		sv.disable_3d = true
		sv.render_target_update_mode = SubViewport.UPDATE_ONCE
		_cleanup_nodes.append(sv)
		root.add_child(sv)

		var canvas := CanvasLayer.new()
		canvas.name = "HUD"
		sv.add_child(canvas)

		var hud: Control = FreezeTagHudScript.new()
		canvas.add_child(hud)
		hud.show_banner("РАУНД 1 / 6", "Ваша роль: УБЕГАЮЩИЙ", 3.0)
		hud._unfreeze_panel.visible = true

		await process_frame
		await process_frame

		if not _assert(absf(hud.size.x - float(vp_sz.x)) <= 1.0 and absf(hud.size.y - float(vp_sz.y)) <= 1.0, "FreezeTagHUD must match viewport %dx%d (got %s)" % [vp_sz.x, vp_sz.y, str(hud.size)]):
			return
		if not _assert_control_in_viewport(hud._top_panel, vp_sz, "FreezeTopBar"):
			return
		if not _assert_control_in_viewport(hud.minimap, vp_sz, "FreezeMinimap"):
			return
		if not _assert_control_in_viewport(hud._unfreeze_panel, vp_sz, "FreezeUnfreezePanel"):
			return
		if not _assert_control_in_viewport(hud._banner_panel, vp_sz, "FreezeBannerPanel"):
			return

		var top_rect := Rect2(hud._top_panel.position, hud._top_panel.size)
		var mm_rect := Rect2(hud.minimap.position, hud.minimap.size)
		if not _assert(not top_rect.intersects(f3_hint_rect), "FreezeTopBar must not overlap F3/H hint at %dx%d" % [vp_sz.x, vp_sz.y]):
			return
		if not _assert(not top_rect.intersects(mm_rect), "FreezeTopBar must not overlap FreezeMinimap at %dx%d" % [vp_sz.x, vp_sz.y]):
			return
		var top_center_x: float = top_rect.position.x + top_rect.size.x * 0.5
		if not _assert(absf(top_center_x - float(vp_sz.x) * 0.5) <= 4.0, "FreezeTopBar must be horizontally centered at %dx%d (center=%.1f)" % [vp_sz.x, vp_sz.y, top_center_x]):
			return

		var d2 := FakeDrone.new()
		sv.add_child(d2)
		var spec = DroneFreezeSpectatorScript.new(d2)
		spec.enter_frozen(Vector3.ZERO, Basis.IDENTITY)
		await process_frame
		await process_frame
		if not _assert_control_in_viewport(spec._spec_bar, vp_sz, "FreezeSpectatorBar"):
			return
		spec.reset_all()

		sv.get_parent().remove_child(sv)
		_cleanup_nodes.erase(sv)
		sv.free()


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_ice_sphere()
	if _failed: return
	_test_proxy_freeze()
	if _failed: return
	_test_spectator_module()
	if _failed: return
	_test_minimap()
	if _failed: return
	_test_freeze_hud()
	if _failed: return
	await _test_freeze_hud_layout_and_icons()
	if _failed: return

	_restore_globals()
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	print("✅ PASS: test_p5b_freeze_visual_hud")
	quit(0)
