extends SceneTree

const GameRulesScript := preload("res://autoload/game_rules.gd")
const MinimapHudScript := preload("res://scripts/ui/minimap_hud.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const FreezeIceSphereScript := preload("res://scripts/world/freeze_ice_sphere.gd")
const FreezeTagHudScript := preload("res://scripts/ui/freeze_tag_hud.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const NetScoreboardScript := preload("res://scripts/ui/net_scoreboard.gd")
const FreezeSetupScreenScript := preload("res://ui/freeze_setup_screen.gd")
const HudSettingsPanelScript := preload("res://ui/components/hud_settings_panel.gd")

var _failed: bool = false
var _cleanup_nodes: Array[Node] = []


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("FAIL: " + msg)
		_failed = true
		quit(1)
		return false
	return true


func _test_minimap_zslice_and_modes() -> void:
	# 1. Классификация высоты Z-slice
	if not _assert(MinimapHudScript.classify_obstacle_slice(9.0, 11.0, 2.0) == 0, "Roof above drone (+7m) must be hidden (0)"):
		return
	if not _assert(MinimapHudScript.classify_obstacle_slice(0.0, 6.0, 2.5) == 2, "Wall on drone level must be current slice (2)"):
		return
	if not _assert(MinimapHudScript.classify_obstacle_slice(0.0, 2.0, 7.0) == 1, "Low obstacle just below drone must be outline (1)"):
		return

	# 2. Статичная ориентация и квадратный клиппинг
	var res_static: Dictionary = MinimapHudScript.world_to_minimap(
		Vector3(20.0, 0.0, -10.0),
		Vector3.ZERO,
		Vector2(1.0, 0.0), # смотрим в +X, но карта статичная (-Z всегда вверх)
		100.0,
		100.0,
		MinimapHudScript.ROT_STATIC,
		MinimapHudScript.SHAPE_SQUARE
	)
	var off_s: Vector2 = res_static["offset"]
	if not _assert(absf(off_s.x - 20.0) < 0.05 and absf(off_s.y - (-10.0)) < 0.05, "Static rotation must keep +X right and -Z up regardless of player facing"):
		return

	var res_sq_clamp: Dictionary = MinimapHudScript.world_to_minimap(
		Vector3(200.0, 0.0, -200.0),
		Vector3.ZERO,
		Vector2(0.0, -1.0),
		90.0,
		90.0,
		MinimapHudScript.ROT_STATIC,
		MinimapHudScript.SHAPE_SQUARE
	)
	var off_sq: Vector2 = res_sq_clamp["offset"]
	if not _assert(absf(off_sq.x - 81.0) < 0.05 and absf(off_sq.y - (-81.0)) < 0.05 and bool(res_sq_clamp["clamped"]), "Square clamp must clamp X and Y independently to max_r"):
		return

	# 3. Кэш крыши vs стены
	var arena := Node3D.new()
	_cleanup_nodes.append(arena)
	var roof := CSGBox3D.new()
	roof.size = Vector3(50.0, 1.0, 50.0)
	roof.position = Vector3(0.0, 12.0, 0.0)
	arena.add_child(roof)
	var wall := CSGBox3D.new()
	wall.size = Vector3(4.0, 6.0, 4.0)
	wall.position = Vector3(10.0, 3.0, 0.0)
	arena.add_child(wall)

	var mm: Control = MinimapHudScript.new()
	_cleanup_nodes.append(mm)
	root.add_child(mm)
	mm.rebuild_map_cache(arena)
	if not _assert(mm._static_obstacles.size() == 2, "Roof above floor must be cached with Y-bounds for Z-slice"):
		return


func _test_settings_persistence() -> void:
	var ss: Node = root.get_node_or_null("SettingsService")
	if not _assert(ss != null, "SettingsService autoload must exist"):
		return
	var orig_shape: int = int(ss.minimap_shape)
	var orig_range: float = float(ss.minimap_world_range)
	var orig_size: float = float(ss.minimap_size_px)
	var orig_corner: int = int(ss.minimap_corner)
	var orig_ox: float = float(ss.minimap_offset_x)
	var orig_oy: float = float(ss.minimap_offset_y)
	var orig_alpha: float = float(ss.minimap_alpha)
	var orig_rot: int = int(ss.minimap_rotation_mode)
	var orig_hb_col: Color = ss.drone_hitbox_color
	var orig_save_path: String = ss.save_path

	var tmp_path: String = "user://test_p5b_stage47_settings.cfg"
	ss.save_path = tmp_path
	ss.set_minimap_shape(1)
	ss.set_minimap_world_range(125.0)
	ss.set_minimap_size_px(220.0)
	ss.set_minimap_corner(2)
	ss.set_minimap_offset(24.0, -18.0)
	ss.set_minimap_alpha(0.65)
	ss.set_minimap_rotation_mode(1)
	ss.set_drone_hitbox_color(Color(0.15, 0.95, 0.45, 1.0))
	ss.save_settings(tmp_path)

	# Сбрасываем в памяти и грузим из tmp_path
	ss.minimap_shape = 0
	ss.minimap_world_range = 85.0
	ss.minimap_size_px = 180.0
	ss.minimap_corner = 1
	ss.minimap_offset_x = 0.0
	ss.minimap_offset_y = 0.0
	ss.minimap_alpha = 0.85
	ss.minimap_rotation_mode = 0
	ss.drone_hitbox_color = Color.WHITE
	ss.load_settings(tmp_path)

	var ok: bool = (
		ss.minimap_shape == 1
		and absf(ss.minimap_world_range - 125.0) < 0.1
		and absf(ss.minimap_size_px - 220.0) < 0.1
		and ss.minimap_corner == 2
		and absf(ss.minimap_offset_x - 24.0) < 0.1
		and absf(ss.minimap_offset_y - (-18.0)) < 0.1
		and absf(ss.minimap_alpha - 0.65) < 0.02
		and ss.minimap_rotation_mode == 1
		and absf(ss.drone_hitbox_color.g - 0.95) < 0.02
	)
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	# Восстанавливаем исходные поля в памяти
	ss.save_path = orig_save_path
	ss.minimap_shape = orig_shape
	ss.minimap_world_range = orig_range
	ss.minimap_size_px = orig_size
	ss.minimap_corner = orig_corner
	ss.minimap_offset_x = orig_ox
	ss.minimap_offset_y = orig_oy
	ss.minimap_alpha = orig_alpha
	ss.minimap_rotation_mode = orig_rot
	ss.drone_hitbox_color = orig_hb_col

	if not _assert(ok, "Minimap and hitbox color settings must save and load cleanly"):
		return


func _test_proxy_hitbox_hidden_when_frozen_and_color() -> void:
	var ss: Node = root.get_node_or_null("SettingsService")
	var saved_hb: bool = bool(ss.show_drone_hitbox)
	var saved_col: Color = ss.drone_hitbox_color
	ss.show_drone_hitbox = true
	ss.drone_hitbox_color = Color(0.2, 0.9, 1.0, 1.0)

	var proxy: Node3D = RemoteDroneProxyScript.new()
	_cleanup_nodes.append(proxy)
	root.add_child(proxy)
	proxy.set_player_info(22, "Runner", "orange", "hybrid", false, "")
	proxy.set_is_teammate(true)
	proxy._refresh_debug_visual_settings()

	var ok1: bool = _assert(proxy.hitbox_debug_mesh != null and proxy.hitbox_debug_mesh.visible, "Alive proxy must show hitbox when show_drone_hitbox is true")
	var mat_col: Color = proxy._hitbox_mat_normal.albedo_color if proxy._hitbox_mat_normal != null else Color.BLACK
	var ok2: bool = _assert(absf(mat_col.b - 1.0) < 0.05 and absf(mat_col.r - 0.2) < 0.05, "Hitbox material must reflect drone_hitbox_color")

	proxy.set_frozen_state(true, 0.25, 0.0)
	var ok3: bool = _assert(not proxy.hitbox_debug_mesh.visible, "Frozen proxy in ice sphere must HIDE hitbox_debug_mesh")
	var ok4: bool = _assert(proxy.freeze_ice_sphere.rescue_rings_root.visible, "Frozen teammate proxy must show 3D rescue rings")

	proxy.set_frozen_state(false, 0.0, 1.0)
	var ok5: bool = _assert(proxy.hitbox_debug_mesh.visible, "Unfrozen proxy must show hitbox_debug_mesh again")

	ss.show_drone_hitbox = saved_hb
	ss.drone_hitbox_color = saved_col
	if not (ok1 and ok2 and ok3 and ok4 and ok5):
		return


func _collect_label_texts(n: Node, out: Array[String]) -> void:
	if n is Label:
		out.append((n as Label).text)
	for ch in n.get_children():
		_collect_label_texts(ch, out)


func _test_scoreboard_freeze_columns() -> void:
	var orig_mode: int = GameRulesScript.play_mode
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG

	var mgr: Node = FreezeTagManagerScript.new()
	_cleanup_nodes.append(mgr)
	root.add_child(mgr)
	mgr.configure(4, 90.0, 4.0)
	mgr.register_player(1, "blue")
	mgr.register_player(2, "orange")
	mgr.players[1]["freezes"] = 3
	mgr.players[2]["unfreezes"] = 2
	mgr.round_wins = {"blue": 2, "orange": 1}
	mgr.hunter_total_time = {"blue": 45.0, "orange": 62.0}

	var sb: Control = NetScoreboardScript.new(true)
	_cleanup_nodes.append(sb)
	root.add_child(sb)
	sb.update_from_snapshot({
		"is_freeze_tag": true,
		"blue_score": 2,
		"orange_score": 1,
		"winner": "blue",
		"players": [
			{"peer_id": 1, "player_name": "Alpha", "team": "blue", "deaths": 0},
			{"peer_id": 2, "player_name": "Bravo", "team": "orange", "deaths": 1},
		],
	})

	var texts: Array[String] = []
	_collect_label_texts(sb, texts)
	var joined: String = " | ".join(texts)

	GameRulesScript.play_mode = orig_mode

	if not _assert(joined.contains("ЗАМОРОЗКИ") and joined.contains("РАЗМОРОЗКИ") and joined.contains("ОЧКИ"), "Freeze scoreboard must show Freeze Tag columns"):
		return
	if not _assert(not joined.contains("ГОЛЫ") and not joined.contains("АССИСТЫ") and not joined.contains("ВЛАДЕНИЕ"), "Freeze scoreboard must NOT show football columns"):
		return


func _test_manager_events_and_hud_clarity() -> void:
	var mgr: Node = FreezeTagManagerScript.new()
	_cleanup_nodes.append(mgr)
	root.add_child(mgr)
	mgr.configure(2, 120.0, 5.0)
	mgr.countdown_sec = 0.0
	mgr.runner_headstart_sec = 0.0
	mgr.register_player(1, "blue")
	mgr.register_player(2, "orange")
	mgr.register_player(3, "orange")
	mgr.start_match("blue")

	var flyby_events: Array = []
	var camp_events: Array = []
	mgr.unfreeze_flyby_triggered.connect(func(v: int, r: int, b: float, _p: float): flyby_events.append([v, r, b]))
	mgr.anti_camping_changed.connect(func(v: int, act: bool): camp_events.append([v, act]))

	var hud: Control = FreezeTagHudScript.new()
	_cleanup_nodes.append(hud)
	root.add_child(hud)
	hud.bind_manager(mgr, 3, "orange")

	# Ставим охотника и убегающего
	mgr.update_player_position(1, Vector3(0.0, 2.0, 0.0))
	mgr.update_player_position(2, Vector3(0.1, 2.0, 0.0))
	mgr.update_player_position(3, Vector3(0.0, 2.0, 25.0))
	mgr.tick(0.05)
	if not _assert(mgr.get_player_status(2) == FreezeTagManagerScript.PlayerStatus.FROZEN, "Runner 2 must be frozen"):
		return

	# Охотник остаётся у сферы (> 3.5 с) -> срабатывает анти-кемпинг и сигнал
	for _i in range(40):
		mgr.tick(0.1)
	if not _assert(camp_events.size() >= 1 and bool(camp_events[0][1]), "Anti-camping signal must fire when hunter camps sphere"):
		return
	if not _assert(hud._event_panel.visible and hud._lbl_event.text.contains("АНТИ-КЕМПИНГ"), "HUD must show anti-camping toast"):
		return

	# Уводим охотника и пролетаем спасателем 3 через ауру 3.8м на высокой скорости
	mgr.update_player_position(1, Vector3(30.0, 2.0, 30.0))
	mgr.update_player_position(3, Vector3(0.0, 2.0, 5.0))
	mgr.tick(0.05)
	mgr.update_player_position(3, Vector3(0.0, 2.0, 3.2))
	mgr.tick(0.05)
	if not _assert(flyby_events.size() >= 1, "Flyby signal must fire on high-speed pass within 3.8m"):
		return
	if not _assert(hud._event_panel.visible and hud._lbl_event.text.contains("ПРОЛЁТ"), "HUD must show flyby toast"):
		return

	# Проверяем 3D-сферу: кольца, щит, flash_status_note
	var sphere: Node3D = FreezeIceSphereScript.new()
	_cleanup_nodes.append(sphere)
	root.add_child(sphere)
	sphere.set_frozen(true)
	sphere.set_rescue_rings_visible(true)
	sphere.set_anti_camp_active(true)
	if not _assert(sphere.rescue_rings_root.visible and sphere.status_note_label.visible, "Ice sphere must show rescue rings and anti-camp note"):
		return
	sphere.set_frozen(false)
	sphere.set_invuln_active(true, 1.0)
	if not _assert(sphere.shield_label.visible, "Ice sphere must show shield label during post-unfreeze invulnerability"):
		return

	hud.unbind_manager()

	# Проверка инстанцирования меню настройки и панели HUD без ошибок
	var setup_ui: Control = FreezeSetupScreenScript.new()
	_cleanup_nodes.append(setup_ui)
	root.add_child(setup_ui)
	var hud_panel: Control = HudSettingsPanelScript.new()
	_cleanup_nodes.append(hud_panel)
	root.add_child(hud_panel)
	if not _assert(hud_panel._pv_minimap != null, "HudSettingsPanel must include live minimap preview"):
		return


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_test_minimap_zslice_and_modes()
	if _failed: return
	_test_settings_persistence()
	if _failed: return
	_test_proxy_hitbox_hidden_when_frozen_and_color()
	if _failed: return
	_test_scoreboard_freeze_columns()
	if _failed: return
	_test_manager_events_and_hud_clarity()
	if _failed: return

	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	print("✅ PASS: test_p5b_freeze_stage47")
	quit(0)
