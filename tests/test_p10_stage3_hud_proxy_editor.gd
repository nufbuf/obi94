extends SceneTree

const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const MinimapHudScript := preload("res://scripts/ui/minimap_hud.gd")
const FreezeTagHudScript := preload("res://scripts/ui/freeze_tag_hud.gd")
const MapEditorScript := preload("res://scripts/maps/map_editor.gd")

var _failed: int = 0
var _cleanup_nodes: Array[Node] = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("✓ " + msg)
	else:
		printerr("❌ FAIL: " + msg)
		_failed += 1


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()


class MockDrone:
	extends Node3D
	var current_team: String = "blue"
	var net_peer_id: int = 1
	var is_frozen: bool = false
	var is_dead: bool = false
	var remote_drones: Dictionary = {}


func _init() -> void:
	print("--- Running test_p10_stage3_hud_proxy_editor.gd ---")
	await process_frame

	# 1. RemoteDroneProxy: ленивый _get_nm и ежекадровая позиция оверхед-метки с троттлингом LOD
	var cam := Camera3D.new()
	cam.fov = 90.0
	cam.current = true
	cam.position = Vector3(0.0, 2.0, 10.0)
	root.add_child(cam)
	_cleanup_nodes.append(cam)

	var proxy: Node3D = RemoteDroneProxyScript.new()
	proxy.is_teammate = true
	proxy._ally_avatar_mode = 2  # только ник
	root.add_child(proxy)
	_cleanup_nodes.append(proxy)
	await process_frame

	var nm_val = proxy._get_nm()
	_check(nm_val == null or is_instance_valid(nm_val), "RemoteDroneProxy._get_nm safe in headless")

	proxy.global_position = Vector3(0.0, 2.0, 0.0)
	proxy._marker_lod_init = false
	proxy._marker_lod_acc = 0.0
	proxy._update_overhead_markers(cam, false, false)
	var pos_a: Vector3 = proxy.name_label.global_position
	_check(proxy._marker_lod_init, "RemoteDroneProxy initializes marker LOD cache on first update")

	# Перемещаем прокси без сброса таймера LOD — позиция метки должна обновиться сразу!
	proxy.global_position = Vector3(5.0, 2.0, 0.0)
	proxy._marker_lod_acc = 0.004
	proxy._update_overhead_markers(cam, false, false)
	var pos_b: Vector3 = proxy.name_label.global_position
	_check(absf((pos_b.x - pos_a.x) - 5.0) < 0.01, "RemoteDroneProxy updates name_label position every frame between LOD ticks")

	# 2. MinimapHud: переиспользуемые буферы и dirty-флаг
	var minimap: Control = MinimapHudScript.new()
	minimap._use_service_layout = false
	root.add_child(minimap)
	_cleanup_nodes.append(minimap)
	await process_frame

	_check(minimap._fg_diamond_buf.size() == 4, "MinimapHud diamond buffer preallocated (4)")
	_check(minimap._fg_arrow_buf.size() == 4, "MinimapHud arrow buffer preallocated (4)")
	_check(minimap._fg_tri_buf.size() == 3, "MinimapHud height triangle buffer preallocated (3)")
	minimap._redraw_dirty = false
	minimap.set_radar_snapshot(Vector3.ZERO, Vector2(0.0, -1.0), 0.0, [], "blue")
	_check(minimap._redraw_dirty, "MinimapHud.set_radar_snapshot sets _redraw_dirty")

	# 3. FreezeTagHud: пул словарей радара (без аллокаций каждый кадр)
	var fth: Control = FreezeTagHudScript.new()
	root.add_child(fth)
	_cleanup_nodes.append(fth)
	await process_frame

	var drone := MockDrone.new()
	drone.remote_drones = {2: proxy}
	root.add_child(drone)
	_cleanup_nodes.append(drone)

	fth.update_from_drone(drone, 0.005)
	_check(fth._radar_entry_pool.size() == 1, "FreezeTagHud allocates 1 pooled radar entry")
	var first_entry: Dictionary = fth._radar_entry_pool[0]
	fth.update_from_drone(drone, 0.005)
	_check(fth._radar_entry_pool.size() == 1 and fth._radar_entry_pool[0] == first_entry, "FreezeTagHud reuses pooled radar entry across frames")

	# 4. Проверка полей dirty/кэша в MapEditor (без полного запуска UI)
	var ed: Node = MapEditorScript.new()
	_check(ed.get("_giz_last_hover_vis") == -99, "MapEditor has _giz_last_hover_vis field")
	_check(ed.get("_left_panels_sig") == "", "MapEditor has _left_panels_sig field")
	_check(ed.get("_xf_lines_valid") == false, "MapEditor has _xf_lines_valid field")
	ed.free()

	_cleanup()
	if _failed > 0:
		printerr("FAILED: %d checks" % _failed)
		quit(1)
	else:
		print("ALL PASSED")
		quit(0)
