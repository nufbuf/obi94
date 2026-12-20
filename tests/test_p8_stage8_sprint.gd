extends SceneTree

# ==============================================================================
# test_p8_stage8_sprint.gd:
# Тест Этапа 8 П8:
# - При _sprint_start() и _sprint_quick_restart() дрон спавнится точно в _sprint_pos_a
#   (на футбольной карте с воротами и на дуэльной карте), даже при spawn_pitch_deg > 0
# - 3D-маркеры _sprint_marker_a, _sprint_marker_b и _sprint_path_line скрыты
#   вне режима Спринта (при загрузке карты и после переключения на другой инструмент)
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const PreviewTrashHelper := preload("res://scripts/ui/preview_trash_helper.gd")

const TMP_MAP_FOOTBALL := "user://test_p8_stage8_football.obimap"
const TMP_MAP_DUEL := "user://test_p8_stage8_duel.obimap"

var _failed: int = 0
var _ed: Node = null
var _saved_pitch_deg: float = 0.0
var _had_pitch_deg: bool = false


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_failed += 1


func _check(cond: bool, msg: String) -> bool:
	if cond:
		return true
	_fail(msg)
	return false


func _cleanup() -> void:
	if _ed != null and is_instance_valid(_ed):
		if _ed.get("_sprint_flying"):
			_ed.call("_sprint_stop")
		if _ed.get_parent() != null:
			_ed.get_parent().remove_child(_ed)
		_ed.free()
	_ed = null
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss != null and _had_pitch_deg and "spawn_pitch_deg" in ss:
		ss.spawn_pitch_deg = _saved_pitch_deg
	for p in [TMP_MAP_FOOTBALL, TMP_MAP_DUEL]:
		var abs_tmp := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_tmp):
			DirAccess.remove_absolute(abs_tmp)
		PreviewTrashHelper._ensure_ui_prefs()
		var rm = PreviewTrashHelper._ui_prefs.get("recent_maps", {})
		if rm is Dictionary and (rm as Dictionary).has(p.get_file()):
			(rm as Dictionary).erase(p.get_file())
			PreviewTrashHelper._save_ui_prefs()
	CustomMapIO.pending_mode = ""
	CustomMapIO.pending_path = ""


func _init() -> void:
	print("\n" + "=".repeat(58))
	print("   P8 STAGE 8: SPRINT SPAWN & MARKER VISIBILITY")
	print("=".repeat(58))
	call_deferred("_run")


func _load_editor_with_map(map_path: String, map_type: String) -> bool:
	if _ed != null and is_instance_valid(_ed):
		if _ed.get("_sprint_flying"):
			_ed.call("_sprint_stop")
		if _ed.get_parent() != null:
			_ed.get_parent().remove_child(_ed)
		_ed.free()
		_ed = null
		await process_frame

	var tmp_d := CustomMapIO.new_map("TestP8S8", "Tester", map_type, CustomMapIO.WORLD_MODE_ARENA)
	tmp_d["protected"] = false
	CustomMapIO.write_map(map_path, tmp_d, true, true)
	CustomMapIO.pending_mode = "edit"
	CustomMapIO.pending_path = map_path

	var ed_scn := load("res://scenes/map_editor.tscn") as PackedScene
	if not _check(ed_scn != null, "map_editor.tscn failed to load"):
		return false
	_ed = ed_scn.instantiate()
	root.add_child(_ed)
	var wait_frames := 0
	while not _ed.is_processing() and wait_frames < 120:
		await process_frame
		wait_frames += 1
	for _i in 4:
		await process_frame
	return true


func _run() -> void:
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss != null and "spawn_pitch_deg" in ss:
		_had_pitch_deg = true
		_saved_pitch_deg = float(ss.spawn_pitch_deg)
		ss.spawn_pitch_deg = 25.0

	# 1. Футбольная карта: видимость маркеров и спавн в точке А
	if not await _load_editor_with_map(TMP_MAP_FOOTBALL, CustomMapIO.MAP_TYPE_FOOTBALL):
		_cleanup()
		quit(1)
		return

	var ma: Node3D = _ed.get("_sprint_marker_a") as Node3D
	var mb: Node3D = _ed.get("_sprint_marker_b") as Node3D
	var pl: Node3D = _ed.get("_sprint_path_line") as Node3D
	_check(ma == null or not ma.visible, "На старте редактора (TOOL.BUILD) маркер A должен быть скрыт")
	_check(mb == null or not mb.visible, "На старте редактора (TOOL.BUILD) маркер B должен быть скрыт")
	_check(pl == null or not pl.visible, "На старте редактора (TOOL.BUILD) линия пути должна быть скрыта")

	var tool_sprint: int = int(_ed.TOOL.SPRINT)
	var tool_build: int = int(_ed.TOOL.BUILD)
	_ed.call("_set_tool", tool_sprint)
	await process_frame

	ma = _ed.get("_sprint_marker_a") as Node3D
	mb = _ed.get("_sprint_marker_b") as Node3D
	_check(ma != null and ma.visible, "В режиме TOOL.SPRINT маркер A должен быть видим")
	_check(mb != null and mb.visible, "В режиме TOOL.SPRINT маркер B должен быть видим")

	var target_a := Vector3(12.0, 4.0, -7.0)
	_ed.set("_sprint_pos_a", target_a)
	if ma != null:
		ma.position = target_a

	_ed.call("_sprint_start")
	for _i in 10:
		await physics_frame
		await process_frame

	_check(bool(_ed.get("_sprint_flying")), "После _sprint_start() _sprint_flying должен быть true")
	var drone: Node3D = _ed.get("_drone") as Node3D
	if _check(drone != null and is_instance_valid(drone), "После _sprint_start() должен существовать _drone"):
		var dist_a: float = drone.global_position.distance_to(target_a)
		_check(dist_a < 0.5, "На футбольной карте дрон должен спавниться в _sprint_pos_a (%s), а не у ворот (по факту: %s, dist=%.2f)" % [str(target_a), str(drone.global_position), dist_a])

	_check(ma == null or not ma.visible, "Во время заезда маркер A должен быть скрыт")
	_check(mb != null and mb.visible, "Во время заезда маркер B должен быть видим")

	_ed.call("_sprint_quick_restart")
	for _i in 6:
		await physics_frame
		await process_frame
	if is_instance_valid(drone):
		var dist_r: float = drone.global_position.distance_to(target_a)
		_check(dist_r < 0.5, "После _sprint_quick_restart() дрон должен оставаться в _sprint_pos_a (dist=%.2f)" % dist_r)

	_ed.call("_sprint_stop")
	await process_frame
	_ed.call("_set_tool", tool_build)
	await process_frame

	ma = _ed.get("_sprint_marker_a") as Node3D
	mb = _ed.get("_sprint_marker_b") as Node3D
	pl = _ed.get("_sprint_path_line") as Node3D
	_check(ma == null or not ma.visible, "После выхода из Спринта в TOOL.BUILD маркер A должен быть скрыт")
	_check(mb == null or not mb.visible, "После выхода из Спринта в TOOL.BUILD маркер B должен быть скрыт")
	_check(pl == null or not pl.visible, "После выхода из Спринта в TOOL.BUILD линия пути должна быть скрыта")

	# 2. Дуэльная карта: спавн в точке А
	if not await _load_editor_with_map(TMP_MAP_DUEL, CustomMapIO.MAP_TYPE_DUEL):
		_cleanup()
		quit(1)
		return

	_ed.call("_set_tool", tool_sprint)
	await process_frame
	var target_duel := Vector3(-9.0, 5.0, 6.0)
	_ed.set("_sprint_pos_a", target_duel)
	_ed.call("_sprint_start")
	for _i in 8:
		await physics_frame
		await process_frame
	var drone_duel: Node3D = _ed.get("_drone") as Node3D
	if _check(drone_duel != null and is_instance_valid(drone_duel), "На дуэльной карте после _sprint_start() должен существовать _drone"):
		var dist_d: float = drone_duel.global_position.distance_to(target_duel)
		_check(dist_d < 0.5, "На дуэльной карте дрон должен спавниться в _sprint_pos_a (dist=%.2f)" % dist_d)

	_cleanup()
	if _failed > 0:
		printerr("❌ P8 STAGE 8 FAILED: %d checks failed" % _failed)
		quit(1)
	else:
		print("✅ P8 STAGE 8 PASSED")
		quit(0)
