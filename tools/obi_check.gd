extends SceneTree

# ==============================================================================
# obi_check.gd: Быстрая проверка компиляции списка .gd за один запуск Godot
# Запуск: godot --headless --path . -s res://tools/obi_check.gd -- res://a.gd ...
# ==============================================================================

func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var targets: Array[String] = []
	for a in args:
		var s: String = a.strip_edges()
		if s.is_empty():
			continue
		if not s.begins_with("res://"):
			s = "res://" + s.lstrip("/")
		if s.ends_with(".gd"):
			targets.append(s)

	if targets.is_empty():
		print("OK: 0 scripts (nothing to check)")
		quit(0)
		return

	var failed: int = 0
	for path in targets:
		if not ResourceLoader.exists(path):
			printerr("FAIL: %s: file not found" % path)
			failed += 1
			continue
		var res := ResourceLoader.load(path, "GDScript", ResourceLoader.CACHE_MODE_IGNORE)
		if res == null or not (res is GDScript):
			printerr("FAIL: %s: failed to load GDScript" % path)
			failed += 1
			continue
		var scr := res as GDScript
		if not scr.can_instantiate():
			printerr("FAIL: %s: can_instantiate() == false" % path)
			failed += 1
			continue

	if failed > 0:
		printerr("SUMMARY: FAIL (%d/%d)" % [failed, targets.size()])
		quit(1)
		return

	print("OK: %d scripts compiled" % targets.size())
	quit(0)
