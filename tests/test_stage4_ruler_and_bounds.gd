extends SceneTree

# ==============================================================================
# test_stage4_ruler_and_bounds.gd: Тест Этапа 4 (TOOL.RULER и скрытие границ)
# ==============================================================================

const MapEditorScript := preload("res://scripts/maps/map_editor.gd")
const ToolIconScript := preload("res://scripts/maps/tool_icon.gd")
const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const ArenaScene := preload("res://maps/test_arena/map.tscn")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _init() -> void:
	print("\n" + "=".repeat(54))
	print("   STAGE 4 RULER & EDITOR BOUNDS HIDE VERIFICATION")
	print("=".repeat(54))

	# 0. Сохраняем исходные настройки редактора пользователя, чтобы не испортить
	var prev_hide_bounds: bool = bool(CustomMapIO.pref_get("editor", "hide_bounds_contour", false))
	var prev_ruler_snap: bool = bool(CustomMapIO.pref_get("editor", "ruler_snap_vertex", true))

	# 1. Иконка линейки и хоткей
	var icon := ToolIconScript.new("ruler")
	icon.size = Vector2(44.0, 44.0)
	if not _check(icon.kind == "ruler", "ToolIcon ruler kind mismatch"): return
	icon.free()

	var ed = MapEditorScript.new()
	if not _check(int(ed.TOOL.RULER) >= 0, "TOOL.RULER enum missing"): return
	if not _check(ed.KEY_DEFAULT.has("tool_ruler"), "KEY_DEFAULT['tool_ruler'] missing"): return
	ed._keys = ed.KEY_DEFAULT.duplicate()

	# 2. Камера и арена в редакторском режиме
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 10.0, 20.0)
	ed.add_child(cam)
	ed._cam = cam

	var arena := ArenaScene.instantiate()
	arena.editor_mode = true
	arena.custom_mode = true
	arena.preview_only = false
	ed._data = {
		"world_mode": CustomMapIO.WORLD_MODE_OPEN,
		"bounds": CustomMapIO.get_default_bounds(),
		"objects": [
			{"type": "block", "pos": [10.0, 1.0, 0.0], "rot": [0.0, 45.0, 0.0], "scale": [4.0, 2.0, 6.0], "color": [0.8, 0.8, 0.8]},
			{"type": "block", "pos": [0.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.8, 0.8, 0.8]},
			{"type": "block", "pos": [20.0, 6.0, 10.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.8, 0.8, 0.8]}
		],
		"groups": {}
	}
	arena.apply_custom_world_config(ed._data)
	ed._arena = arena
	ed.add_child(arena)
	arena.rebuild_open_bounds()

	# 3. Проверка линейки (отрезок 3-4-0 -> длина 5.00 м, UI-бейджи и 3D-оси)
	var cl := CanvasLayer.new()
	ed.add_child(cl)
	ed._ruler_ui_build(cl)
	ed._ruler_ensure_nodes()
	if not _check(is_instance_valid(ed._ruler_root) and ed.get_node_or_null("RulerOverlay") != null, "RulerOverlay node not created"): return
	ed._ruler_a = Vector3(0.0, 0.0, 0.0)
	ed._ruler_b = Vector3(3.0, 4.0, 0.0)
	ed._ruler_state = 2
	ed._ruler_update_3d()
	ed._ruler_update_panel_ui()
	if not _check(ed._ruler_badge_main_lbl.text == "5.00 м" and ed._ruler_hero_lbl.text == "5.00 м", "Ruler main badge/hero label mismatch: %s / %s" % [ed._ruler_badge_main_lbl.text, ed._ruler_hero_lbl.text]): return
	if not _check(ed._ruler_beam_mi.visible and ed._ruler_marker_a.visible and ed._ruler_marker_b.visible, "Ruler 3D beam/markers not visible"): return
	if not _check(ed._ruler_ax_x.visible and ed._ruler_ax_y.visible and not ed._ruler_ax_z.visible, "Ruler 3D axis beams visibility mismatch"): return
	if not _check(ed._ruler_badge_x_lbl.text == "3.00 м" and ed._ruler_badge_y_lbl.text == "4.00 м", "Ruler X/Y axis badge mismatch"): return
	print("  ✅ Ruler 3D segment, axis beams & styled badges OK")

	# 4. Проверка замера габаритов повернутого объекта (block 2x2x2 * scale [4,2,6] = 8x4x12 м) и привязки к углам/центру
	var ob_info: Dictionary = ed._ruler_obj_bounds(0)
	if not _check(bool(ob_info.get("ok", false)), "_ruler_obj_bounds(0) failed"): return
	var ob_sz: Vector3 = (ob_info["bb"] as AABB).size
	if not _check(ob_sz.is_equal_approx(Vector3(8.0, 4.0, 12.0)), "Oriented object bounds mismatch: %s" % str(ob_sz)): return
	ed._ruler_obj_xf = ob_info["xf"]
	ed._ruler_obj_bb = ob_info["bb"]
	ed._ruler_obj_name = str(ob_info.get("name", "Блок"))
	ed._ruler_state = 3
	ed._ruler_last_sig = ""
	ed._ruler_update_3d()
	ed._ruler_update_panel_ui()
	if not _check(ed._ruler_box_mi.visible and ed._ruler_badge_main_lbl.text == "8.00 × 4.00 × 12.00 м" and ed._ruler_hero_lbl.text == "8.00 × 4.00 × 12.00 м", "Ruler object box/badge mismatch: %s" % ed._ruler_badge_main_lbl.text): return
	if not _check(ed._ruler_badge_x_lbl.text == "8.00 м" and ed._ruler_badge_y_lbl.text == "4.00 м" and ed._ruler_badge_z_lbl.text == "12.00 м", "Ruler object edge badges mismatch"): return

	var snap_ctr: Dictionary = ed._ruler_snap_to_obj(0, Vector3(10.05, 1.02, 0.03))
	if not _check(bool(snap_ctr.get("snapped", false)) and (snap_ctr["pos"] as Vector3).is_equal_approx(Vector3(10.0, 1.0, 0.0)), "Snap to object center failed"): return
	print("  ✅ Ruler object dimensions (oriented) & snap OK")

	# 4b. Проверка замера нескольких выделенных объектов (общий размер группы)
	var n1 := Node3D.new()
	var n2 := Node3D.new()
	ed.add_child(n1)
	ed.add_child(n2)
	ed._nodes = [null, n1, n2]
	ed._node_idx[n1] = 1
	ed._node_idx[n2] = 2
	ed._selected = [n1, n2]
	ed._ruler_measure_selection()
	# Объект 1: pos (0,1,0), size 2x2x2 -> [-1..1, 0..2, -1..1]
	# Объект 2: pos (20,6,10), size 2x2x2 -> [19..21, 5..7, 9..11]
	# Общий габарит: 22 x 7 x 12 м
	if not _check(ed._ruler_state == 3 and ed._ruler_badge_main_lbl.text == "22.00 × 7.00 × 12.00 м" and ed._ruler_hero_lbl.text == "22.00 × 7.00 × 12.00 м", "Multi-selection combined bounds mismatch: %s" % ed._ruler_badge_main_lbl.text): return
	if not _check(ed._ruler_obj_name == "Выделено: 2 шт.", "Multi-selection label mismatch: %s" % ed._ruler_obj_name): return
	ed._selected.clear()
	ed._nodes.clear()
	ed._node_idx.clear()
	n1.free()
	n2.free()
	print("  ✅ Ruler multi-object combined bounds OK")

	# 5. Сброс и полная очистка временных узлов линейки
	ed._ruler_clear()
	if not _check(ed._ruler_state == 0 and not ed._ruler_beam_mi.visible and not ed._ruler_box_mi.visible and not ed._ruler_badge_main.visible, "_ruler_clear did not hide ruler visuals"): return
	ed._ruler_cleanup()
	if not _check(ed._ruler_root == null and ed.get_node_or_null("RulerOverlay") == null, "_ruler_cleanup did not destroy RulerOverlay"): return
	print("  ✅ Ruler clear & cleanup OK")

	# 6. Проверка визуального скрытия контура границ только в редакторе + запоминание
	var ob_node := ed._get_bounds_node()
	if not _check(is_instance_valid(ob_node), "Editor OpenBounds node missing"): return
	if not _check(ob_node.visible, "OpenBounds should start visible when hide_bounds_contour = false"): return

	ed._hide_bounds_contour = true
	ed._update_bounds_visual_visibility()
	if not _check(not ob_node.visible, "OpenBounds must be hidden when _hide_bounds_contour = true"): return
	if not _check(ed._pick_bounds_wireframe() == null, "_pick_bounds_wireframe must return null when contour is hidden"): return

	ed._apply_bounds_data_live(true)
	ob_node = ed._get_bounds_node()
	if not _check(is_instance_valid(ob_node) and not ob_node.visible, "OpenBounds became visible after _apply_bounds_data_live"): return

	ed._save_prefs()
	var ed2 = MapEditorScript.new()
	ed2._load_prefs()
	if not _check(ed2._hide_bounds_contour == true, "Editor did not remember hide_bounds_contour across reload"): return
	ed2.free()
	print("  ✅ Editor bounds contour hide & persistence OK")

	# 7. Проверка, что в игре (editor_mode = false) граница остаётся видимой и активной
	var game_arena := ArenaScene.instantiate()
	game_arena.editor_mode = false
	game_arena.custom_mode = true
	game_arena.preview_only = false
	game_arena.apply_custom_world_config(ed._data)
	game_arena.rebuild_open_bounds()
	var game_ob := game_arena.get_node_or_null("OpenBounds") as Node3D
	if not _check(is_instance_valid(game_ob) and game_ob.visible, "In-game OpenBounds must remain visible"): return
	if not _check(game_ob.get_node_or_null("PlasmaWallBody") != null, "In-game PlasmaWallBody collision missing"): return
	print("  ✅ In-game plasma boundary remains visible and active OK")

	# Восстанавливаем исходные преференсы
	CustomMapIO.pref_set("editor", "hide_bounds_contour", prev_hide_bounds, false)
	CustomMapIO.pref_set("editor", "ruler_snap_vertex", prev_ruler_snap, false)
	CustomMapIO.pref_save()

	game_arena.free()
	ed.free()

	print("✅ STAGE 4 TESTS PASSED!")
	quit(0)
