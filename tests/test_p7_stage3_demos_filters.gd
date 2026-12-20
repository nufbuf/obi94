extends SceneTree
## Автотест Этапа 3 П7: метаданные .obidemo, двухуровневые фильтры каталога и синхронизация автозаписи.

const DemoFormatScript := preload("res://scripts/demo/demo_format.gd")
const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const DemosScreenScript := preload("res://scripts/ui/demos_screen.gd")

const TEST_CFG := "user://test_p7_stage3_settings.cfg"

var _cleanup_nodes: Array[Node] = []
var _ss_backup: Node = null


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()
	if _ss_backup != null and is_instance_valid(_ss_backup):
		_ss_backup.name = "SettingsService"
	_ss_backup = null
	var abs_path: String = ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _swap_in_test_settings() -> Node:
	var existing: Node = root.get_node_or_null("SettingsService")
	if existing != null and _ss_backup == null:
		_ss_backup = existing
		existing.name = "_SettingsServiceBackup"
	var ss: Node = SettingsServiceScript.new()
	ss.name = "SettingsService"
	ss.save_path = TEST_CFG
	root.add_child(ss)
	_cleanup_nodes.append(ss)
	return ss


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("--- Running test_p7_stage3_demos_filters.gd ---")
	await process_frame
	_cleanup()

	# 1. Обратная совместимость метаданных в DemoFormat.enrich_demo_metadata()
	var old_solo: Dictionary = {
		"map_name": "Старая арена",
		"map_path": "res://maps/test_arena/map.tscn",
		"is_network": false,
		"is_duel": false,
		"timestamp": 1000,
	}
	DemoFormatScript.enrich_demo_metadata(old_solo)
	if not _check(str(old_solo.get("net_mode", "")) == "solo" and not bool(old_solo.get("is_serious", true)) and str(old_solo.get("record_context", "")) == "match", "Old solo demo must normalize to net_mode=solo, is_serious=false, record_context=match"):
		return

	var old_net: Dictionary = {
		"map_name": "Сетевая дуэль",
		"map_path": "res://maps/test_arena/map.tscn",
		"is_network": true,
		"is_duel": true,
		"timestamp": 2000,
	}
	DemoFormatScript.enrich_demo_metadata(old_net)
	if not _check(str(old_net.get("net_mode", "")) == "mp_casual" and not bool(old_net.get("is_serious", true)) and str(old_net.get("record_context", "")) == "match", "Old network demo without is_serious must normalize to mp_casual"):
		return

	var serious_net: Dictionary = {
		"map_name": "Рейтинговая арена",
		"map_path": "res://maps/test_arena/map.tscn",
		"is_network": true,
		"is_serious": true,
		"is_duel": true,
		"timestamp": 3000,
	}
	DemoFormatScript.enrich_demo_metadata(serious_net)
	if not _check(str(serious_net.get("net_mode", "")) == "mp_serious" and bool(serious_net.get("is_serious", false)), "Network demo with is_serious=true must keep mp_serious"):
		return

	# 2. SettingsService: Заморозка + 4-аргументная совместимость + сигнал синхронизации
	var ss: Node = _swap_in_test_settings()
	await process_frame
	if not _check(ss.demo_rec_freeze_solo and ss.demo_rec_freeze_net, "Freeze demo record flags must default to true"):
		return
	if not _check(ss.get_demo_record_active_count() == 6, "Default active demo record flags count must be 6/8"):
		return

	ss.demo_rec_freeze_solo = false
	ss.save_settings(TEST_CFG)
	var ss_reload: Node = SettingsServiceScript.new()
	ss_reload.save_path = TEST_CFG
	root.add_child(ss_reload)
	_cleanup_nodes.append(ss_reload)
	if not _check(not ss_reload.demo_rec_freeze_solo and ss_reload.demo_rec_freeze_net, "Freeze demo record flags must persist across save/load"):
		return

	# 4-аргументная совместимость + 5-й аргумент is_freeze_tag
	if not _check(ss_reload.should_record_demo(false, false, false, false), "4-arg football solo should work"):
		return
	if not _check(not ss_reload.should_record_demo(false, false, false, false, true), "Freeze solo disabled must return false"):
		return
	if not _check(ss_reload.should_record_demo(false, true, false, false, true), "Freeze net enabled must return true"):
		return

	# Восстановим флаг и проверим сигнал
	var sig_hits: Array[int] = [0]
	ss.demo_record_settings_changed.connect(func() -> void:
		sig_hits[0] += 1
	)
	ss.set_demo_record_flag("demo_rec_freeze_solo", true)
	if not _check(sig_hits[0] == 1 and ss.get_demo_record_active_count() == 6, "set_demo_record_flag must emit demo_record_settings_changed"):
		return

	# 3. DemosScreen: двухуровневые фильтры и синхронизация _btn_autorec
	var ds: Control = DemosScreenScript.new()
	root.add_child(ds)
	_cleanup_nodes.append(ds)
	await process_frame

	if not _check(ds._btn_autorec != null and ds._btn_autorec.text.contains("ВКЛ (6/8)"), "Header autorec button must show ВКЛ (6/8) initially"):
		return

	ss.set_demo_record_flag("demo_rec_football_solo", false)
	if not _check(ds._btn_autorec.text.contains("ВКЛ (5/8)"), "Header autorec button must sync to ВКЛ (5/8) via signal"):
		return

	ss.set_demo_record_flag("demos_enabled", false)
	if not _check(ds._btn_autorec.text.contains("ВЫКЛ"), "Header autorec button must sync to ВЫКЛ when master toggle is off"):
		return

	ds._btn_autorec.pressed.emit()
	if not _check(ds._autorec_popover != null and ds._autorec_popover.visible, "Pressing autorec button must open popover"):
		return

	# Проверка двухуровневых фильтров на 5 тестовых записях
	ds._demos_data = [
		{
			"file_path": "user://d_solo_fb.obidemo",
			"map_name": "Соло Футбол",
			"is_network": false,
			"is_duel": false,
			"timestamp": 100,
		},
		{
			"file_path": "user://d_old_net_duel.obidemo",
			"map_name": "Старая сетевая дуэль",
			"is_network": true,
			"is_duel": true,
			"timestamp": 200,
		},
		{
			"file_path": "user://d_serious_duel.obidemo",
			"map_name": "Серьёзная дуэль",
			"is_network": true,
			"is_serious": true,
			"net_mode": "mp_serious",
			"is_duel": true,
			"timestamp": 300,
		},
		{
			"file_path": "user://d_net_freeze.obidemo",
			"map_name": "Сетевая заморозка",
			"is_network": true,
			"is_serious": false,
			"net_mode": "mp_casual",
			"is_freeze_tag": true,
			"play_mode": 3,
			"timestamp": 400,
		},
		{
			"file_path": "user://d_training.obidemo",
			"map_name": "Тренировка мастерской",
			"is_network": false,
			"net_mode": "solo",
			"record_context": "workshop_flight",
			"timestamp": 500,
		},
	]
	for item in ds._demos_data:
		DemoFormatScript.enrich_demo_metadata(item)

	ds._apply_filters_and_render()
	if not _check(ds._last_visible_paths.size() == 5, "Default filter must show all 5 demos"):
		return
	if not _check(ds._net_subfilter_box != null and not ds._net_subfilter_box.visible, "Net subfilter must be hidden in ALL scope"):
		return

	ds.set_filter_scope("solo")
	if not _check(ds._last_visible_paths.size() == 2 and not ds._net_subfilter_box.visible, "SOLO scope must show 2 demos and hide net subfilter"):
		return

	ds.set_filter_scope("net")
	if not _check(ds._last_visible_paths.size() == 3 and ds._net_subfilter_box.visible, "NET scope must show 3 demos and reveal net subfilter"):
		return

	ds.set_filter_net_kind("serious")
	if not _check(ds._last_visible_paths.size() == 1 and ds._last_visible_paths[0] == "user://d_serious_duel.obidemo", "Serious filter must show only serious match (old net demo excluded)"):
		return

	ds.set_filter_net_kind("casual")
	if not _check(ds._last_visible_paths.size() == 2 and not ds._last_visible_paths.has("user://d_serious_duel.obidemo"), "Casual filter must show 2 casual net demos (including legacy net demo)"):
		return

	ds.set_filter_scope("all")
	ds.set_filter_mode("freeze")
	if not _check(ds._last_visible_paths.size() == 1 and ds._last_visible_paths[0] == "user://d_net_freeze.obidemo", "Freeze mode chip must filter freeze demo"):
		return

	ds.set_filter_mode("training")
	if not _check(ds._last_visible_paths.size() == 1 and ds._last_visible_paths[0] == "user://d_training.obidemo", "Training mode chip must filter workshop_flight/editor_test demo"):
		return

	ds.set_filter_mode("football")
	if not _check(ds._last_visible_paths.size() == 1 and ds._last_visible_paths[0] == "user://d_solo_fb.obidemo", "Football mode chip must exclude training and duel/freeze"):
		return

	_cleanup()
	print("✓ test_p7_stage3_demos_filters.gd PASSED")
	quit(0)
