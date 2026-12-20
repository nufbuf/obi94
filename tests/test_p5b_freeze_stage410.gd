extends SceneTree

const GameRulesScript := preload("res://autoload/game_rules.gd")
const DroneFreezeSpectatorScript := preload("res://scripts/drone/drone_freeze_spectator.gd")
const FreezeTagHudScript := preload("res://scripts/ui/freeze_tag_hud.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const FreezeSoloControllerScript := preload("res://scripts/world/freeze_solo_controller.gd")
const CustomMapIOScript := preload("res://scripts/maps/custom_map_io.gd")
const EditorSelScript := preload("res://scripts/maps/editor/editor_sel.gd")
const UIIconsScript := preload("res://ui/ui_icons.gd")
const FreezeSetupScreenScript := preload("res://ui/freeze_setup_screen.gd")
const FreezeIceSphereScript := preload("res://scripts/world/freeze_ice_sphere.gd")
const DroneScene := preload("res://scenes/player_drone.tscn")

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


func _collect_labels_recursive(node: Node, out: Array[Label]) -> void:
	if node is Label:
		out.append(node as Label)
	for ch in node.get_children():
		_collect_labels_recursive(ch, out)


func _test_spectator_bar_compact_without_hint() -> void:
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	_cleanup_nodes.append(sv)
	root.add_child(sv)

	var fd := FakeSpectatorDrone.new()
	var hud := Control.new()
	hud.name = "HUD"
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	fd.add_child(hud)
	sv.add_child(fd)
	await process_frame

	var spec := DroneFreezeSpectatorScript.new(fd)
	spec.enter_frozen(Vector3(0.0, 2.0, 0.0))
	await process_frame
	await process_frame

	if not _assert(spec._spec_bar != null and is_instance_valid(spec._spec_bar), "FreezeSpectatorBar must be created"):
		return
	var labels: Array[Label] = []
	_collect_labels_recursive(spec._spec_bar, labels)
	for lb in labels:
		if not _assert(not lb.text.contains("ЛКМ / ПКМ") and not lb.text.contains("Y / Enter"), "FreezeSpectatorBar must NOT contain bottom hint label (found: %s)" % lb.text):
			return
	if not _assert(spec._spec_bar.size.y <= 56.0, "FreezeSpectatorBar height must be compact (<= 56px, got %.1f)" % spec._spec_bar.size.y):
		return
	spec.reset_all()


func _test_hud_icicle_frame_on_frozen_slot() -> void:
	var orig_mode: int = GameRulesScript.play_mode
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG

	var mgr := FreezeTagManagerScript.new()
	mgr.countdown_sec = 0.0
	mgr.runner_headstart_sec = 0.0
	_cleanup_nodes.append(mgr)
	root.add_child(mgr)
	mgr.register_player(1, "blue")
	mgr.register_player(2, "orange")
	mgr.register_player(3, "orange")
	mgr.start_match("blue")

	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	_cleanup_nodes.append(sv)
	root.add_child(sv)

	var hud: Control = FreezeTagHudScript.new()
	sv.add_child(hud)
	hud.bind_manager(mgr, 1, "blue")
	await process_frame
	await process_frame

	# Пока все живы и не заморожены — рамки сосулек скрыты
	var slot_o0: Dictionary = hud._orange_slots[0]
	var icicle0 := slot_o0.get("icicle_frame") as Control
	if not _assert(icicle0 != null, "Team slot must contain IcicleFrame control"):
		GameRulesScript.play_mode = orig_mode
		return
	if not _assert(not icicle0.visible, "IcicleFrame must be hidden when player is active (status == 0)"):
		GameRulesScript.play_mode = orig_mode
		return

	# Замораживаем убегающего (pid=2)
	mgr.update_player_position(2, Vector3(1.0, 2.0, 3.0))
	mgr._freeze_runner(2, 1)
	hud._refresh_from_manager()
	await process_frame
	await process_frame

	if not _assert(icicle0.visible, "IcicleFrame must become visible when player is frozen (status == 1)"):
		GameRulesScript.play_mode = orig_mode
		return

	GameRulesScript.play_mode = orig_mode


func _test_hunter_takes_damage_after_round_reset() -> void:
	var orig_mode: int = GameRulesScript.play_mode
	var ss: Node = root.get_node_or_null("SettingsService")
	var orig_solo: bool = bool(ss.is_solo_mode) if ss != null else false
	var orig_inf: bool = bool(ss.solo_infinite_hp) if ss != null else false

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	if ss != null:
		ss.is_solo_mode = true
		ss.solo_infinite_hp = true

	var env := Node3D.new()
	_cleanup_nodes.append(env)
	root.add_child(env)
	var drone: CharacterBody3D = DroneScene.instantiate() as CharacterBody3D
	env.add_child(drone)
	await physics_frame
	await physics_frame

	# Симулируем смерть в 1-м раунде (убегающий разбился)
	drone.force_infinite_hp = false
	drone.spawn_protection_time = 0.0
	if drone.player_state:
		drone.player_state.invulnerability_timer = 0.0
	drone.die()
	if not _assert(drone.is_dead and drone.player_state != null and drone.player_state.is_dead, "Drone and player_state must enter dead state after die()"):
		if ss != null:
			ss.is_solo_mode = orig_solo
			ss.solo_infinite_hp = orig_inf
		GameRulesScript.play_mode = orig_mode
		return

	# Сброс на новый раунд (смена стороны — игрок становится охотником)
	drone.reset_drone(true)
	if not _assert(not drone.is_dead and not drone.player_state.is_dead, "reset_drone(true) must reset player_state.is_dead"):
		if ss != null:
			ss.is_solo_mode = orig_solo
			ss.solo_infinite_hp = orig_inf
		GameRulesScript.play_mode = orig_mode
		return

	# Снимаем стартовую защиту от спавна и проверяем урон даже при включённом solo_infinite_hp
	drone.spawn_protection_time = 0.0
	drone.player_state.invulnerability_timer = 0.0
	drone.is_in_home_base = false
	drone.player_state.is_in_home_base = false
	var hp_before: float = drone.current_hp
	drone.take_damage(35.0, PlayerState.DamageType.IMPACT, 20.0)
	if not _assert(drone.current_hp < hp_before, "Hunter in FREEZE_TAG must take wall collision damage after round reset (before=%.1f, after=%.1f)" % [hp_before, drone.current_hp]):
		if ss != null:
			ss.is_solo_mode = orig_solo
			ss.solo_infinite_hp = orig_inf
		GameRulesScript.play_mode = orig_mode
		return

	if ss != null:
		ss.is_solo_mode = orig_solo
		ss.solo_infinite_hp = orig_inf
	GameRulesScript.play_mode = orig_mode


func _test_freeze_map_type_and_4point_spawn_pads() -> void:
	var md: Dictionary = CustomMapIOScript.new_map("Тест Заморозки", "Tester", CustomMapIOScript.MAP_TYPE_FREEZE, CustomMapIOScript.WORLD_MODE_OPEN)
	if not _assert(CustomMapIOScript.get_map_type(md) == CustomMapIOScript.MAP_TYPE_FREEZE, "new_map with MAP_TYPE_FREEZE must preserve map_type == 'freeze'"):
		return
	if not _assert(CustomMapIOScript.normalize_map_type("FREEZE") == CustomMapIOScript.MAP_TYPE_FREEZE, "normalize_map_type must handle freeze"):
		return

	var badge_tex: Texture2D = UIIconsScript.get_map_mode_badge_texture(CustomMapIOScript.MAP_TYPE_FREEZE)
	if not _assert(badge_tex != null and badge_tex.get_width() > 0, "get_map_mode_badge_texture('freeze') must return valid Texture2D"):
		return

	var world_host := Node3D.new()
	_cleanup_nodes.append(world_host)
	root.add_child(world_host)

	var pad_blue_data := {"type": "freeze_spawn_blue", "pos": [12.0, 4.0, -24.0], "rot": [0.0, 90.0, 0.0], "scale": [1.0, 1.0, 1.0]}
	var pad_orange_data := {"type": "freeze_spawn_orange", "pos": [-14.0, 6.0, 26.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0]}
	var pad_b: Node3D = CustomMapIOScript.build_object(pad_blue_data, true, false, false, false)
	var pad_o: Node3D = CustomMapIOScript.build_object(pad_orange_data, true, false, false, false)
	world_host.add_child(pad_b)
	world_host.add_child(pad_o)
	await process_frame

	if not _assert(pad_b.is_in_group("freeze_spawn_blue") and pad_o.is_in_group("freeze_spawn_orange"), "Freeze spawn pads must join freeze_spawn_blue / freeze_spawn_orange groups"):
		return
	for i in range(4):
		if not _assert(pad_b.get_node_or_null("Slot_%d" % i) is Marker3D and pad_o.get_node_or_null("Slot_%d" % i) is Marker3D, "Each freeze spawn pad must have Slot_0..3 Marker3D nodes"):
			return

	var fallbacks: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, -40.0))]
	var resolved_b: Array[Transform3D] = FreezeSoloControllerScript.build_team_spawn_positions(self, null, "blue", 4, fallbacks)
	if not _assert(resolved_b.size() == 4, "build_team_spawn_positions must return 4 transforms for blue"):
		return
	for i in range(4):
		var mk_b := pad_b.get_node("Slot_%d" % i) as Marker3D
		if not _assert(resolved_b[i].origin.distance_to(mk_b.global_position) < 0.05, "Resolved spawn %d must match Slot_%d global position" % [i, i]):
			return

	# Проверка неизменяемости размера платформы спавна (всегда 11.6 x 0.36 x 2.8)
	if not _assert(CustomMapIOScript.is_freeze_spawn_type("freeze_spawn_blue") and CustomMapIOScript.is_freeze_spawn_type("freeze_spawn_orange"), "is_freeze_spawn_type must match both freeze spawn pad types"):
		return
	if not _assert(not EditorSelScript._is_hole_target_type("freeze_spawn_blue", {}) and not EditorSelScript._is_hole_target_type("freeze_spawn_orange", {}), "Freeze spawn pads must not be punchable with holes"):
		return
	if not _assert(CustomMapIOScript.clamp_obj_scale("freeze_spawn_blue", Vector3(2.0, 1.5, 2.0)) == Vector3.ONE, "clamp_obj_scale must lock freeze_spawn_blue to Vector3.ONE"):
		return
	var pad_scaled: Node3D = CustomMapIOScript.build_object({"type": "freeze_spawn_blue", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 1.5, 2.0]}, true, false, false, true)
	world_host.add_child(pad_scaled)
	if not _assert(pad_scaled is StaticBody3D and pad_scaled.find_children("*", "CollisionShape3D", false, false).size() == 1, "freeze_spawn_blue in editor must have StaticBody3D + CollisionShape3D"):
		return
	var pm := pad_scaled.get_node_or_null("PlatformMesh") as MeshInstance3D
	if not _assert(pm != null and pm.mesh is BoxMesh and absf((pm.mesh as BoxMesh).size.x - 11.6) < 0.05, "freeze_spawn_blue must keep fixed width 11.6 even if scale != 1"):
		return
	var mk0_s := pad_scaled.get_node_or_null("Slot_0") as Marker3D
	if not _assert(mk0_s != null and absf(mk0_s.position.x - (-4.5)) < 0.05, "freeze_spawn_blue must keep fixed Slot_0 offset -4.5"):
		return


func _test_map_dropdown_grouping_and_freeze_setup_no_scroll() -> void:
	var opt := OptionButton.new()
	var paths: Array[String] = []
	var sample_maps := [
		{"name": "FB Map", "map_type": "football", "path": "fb.obimap"},
		{"name": "FR Map", "map_type": "freeze", "path": "fr.obimap"},
		{"name": "DL Map", "map_type": "duel", "path": "dl.obimap"},
	]
	UIIconsScript.populate_map_option_button(opt, sample_maps, paths, "", true, "builtin", "Стандартная")
	if not _assert(opt.item_count == paths.size() and paths[0] == "builtin", "Map dropdown item_count must match map_paths size"):
		opt.free()
		return
	if not _assert(paths.has("__SEP__") and paths.has("fr.obimap") and paths.has("dl.obimap") and paths.has("fb.obimap"), "Map dropdown must group all modes with separators"):
		opt.free()
		return
	if not _assert(opt.selected >= 0 and paths[opt.selected] != "__SEP__", "Selected item must never be a separator"):
		opt.free()
		return
	opt.free()

	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	_cleanup_nodes.append(sv)
	root.add_child(sv)

	var fs: Control = FreezeSetupScreenScript.new()
	sv.add_child(fs)
	await process_frame
	await process_frame

	var labels: Array[Label] = []
	_collect_labels_recursive(fs, labels)
	for lb in labels:
		if not _assert(not lb.text.contains("Охотитесь в 1-м раунде") and not lb.text.contains("Убегаете в 1-м раунде"), "FreezeSetupScreen must NOT contain redundant role hint label"):
			return
	if not _assert(fs._card != null and fs._card.size.y <= 710.0, "FreezeSetupScreen card must fit 720p without scrolling (got %.1f)" % (fs._card.size.y if fs._card else 0.0)):
		return


func _test_headstart_timer_and_rescue_rings_setting() -> void:
	# 1. Основное время раунда не тикает, пока идёт 3с фора
	var mgr := FreezeTagManagerScript.new()
	mgr.countdown_sec = 0.0
	mgr.runner_headstart_sec = 3.0
	mgr.configure(2, 120.0, 5.0)
	_cleanup_nodes.append(mgr)
	root.add_child(mgr)
	mgr.register_player(1, "blue")
	mgr.register_player(2, "orange")
	mgr.start_match("blue")

	if not _assert(absf(mgr.phase_timer - 120.0) < 0.001, "Round timer must start at 120.0s"):
		return
	mgr.tick(1.5)
	if not _assert(absf(mgr.runner_headstart_timer - 1.5) < 0.001 and absf(mgr.phase_timer - 120.0) < 0.001, "Main round timer must NOT tick during headstart (got %.2f)" % mgr.phase_timer):
		return
	mgr.tick(1.5)
	if not _assert(mgr.runner_headstart_timer <= 0.001 and absf(mgr.phase_timer - 120.0) < 0.001, "Main round timer stays 120.0s at the moment headstart finishes"):
		return
	mgr.tick(2.0)
	if not _assert(absf(mgr.phase_timer - 118.0) < 0.001, "Main round timer must count down after headstart ends (got %.2f)" % mgr.phase_timer):
		return

	# 2. Настройка скрытия/показа колец вокруг ледяных сфер
	var ss: Node = root.get_node_or_null("SettingsService")
	if not _assert(ss != null and "freeze_show_rescue_rings" in ss, "SettingsService must have freeze_show_rescue_rings"):
		return
	var orig_rings: bool = bool(ss.freeze_show_rescue_rings)

	var sphere: Node3D = FreezeIceSphereScript.new()
	_cleanup_nodes.append(sphere)
	root.add_child(sphere)
	sphere.set_frozen(true)
	sphere.set_rescue_rings_visible(true)

	ss.set_freeze_show_rescue_rings(false)
	if not _assert(not sphere.rescue_rings_root.visible, "Ice sphere rescue rings must hide when freeze_show_rescue_rings == false"):
		ss.set_freeze_show_rescue_rings(orig_rings)
		return
	ss.set_freeze_show_rescue_rings(true)
	if not _assert(sphere.rescue_rings_root.visible, "Ice sphere rescue rings must show when freeze_show_rescue_rings == true"):
		ss.set_freeze_show_rescue_rings(orig_rings)
		return
	ss.set_freeze_show_rescue_rings(orig_rings)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	await _test_spectator_bar_compact_without_hint()
	if _failed: return
	await _test_hud_icicle_frame_on_frozen_slot()
	if _failed: return
	await _test_hunter_takes_damage_after_round_reset()
	if _failed: return
	await _test_freeze_map_type_and_4point_spawn_pads()
	if _failed: return
	await _test_map_dropdown_grouping_and_freeze_setup_no_scroll()
	if _failed: return
	await _test_headstart_timer_and_rescue_rings_setting()
	if _failed: return

	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	print("✅ PASS: test_p5b_freeze_stage410")
	quit(0)
