extends SceneTree
## Автотест: тип карты «Свободный полёт» (free_flight) — создание, нормализация, встроенная карта.

const IO = preload("res://scripts/maps/custom_map_io.gd")
const BuiltinMaps = preload("res://scripts/maps/builtin_maps.gd")


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)


func _init() -> void:
	if IO.normalize_map_type("free_flight") != IO.MAP_TYPE_FREE_FLIGHT:
		_fail("normalize_map_type('free_flight')")
		return
	if IO.normalize_map_type("FREE_FLIGHT") != IO.MAP_TYPE_FREE_FLIGHT:
		_fail("normalize_map_type регистр")
		return
	if IO.normalize_map_type("garbage") != IO.MAP_TYPE_FOOTBALL:
		_fail("неизвестный тип должен быть football")
		return
	var d: Dictionary = IO.new_map("ff_test", "tester", IO.MAP_TYPE_FREE_FLIGHT, IO.WORLD_MODE_OPEN)
	if IO.get_map_type(d) != IO.MAP_TYPE_FREE_FLIGHT:
		_fail("new_map сохранил не тот map_type: %s" % str(d.get("map_type")))
		return
	var ff_found := false
	for m in BuiltinMaps.get_builtin_meta_list():
		if str(m.get("path", "")) == BuiltinMaps.ID_FREE_FLIGHT:
			ff_found = true
			if IO.get_map_type(m) != IO.MAP_TYPE_FREE_FLIGHT:
				_fail("встроенная free flight карта должна иметь тип free_flight")
				return
			if int(m.get("count", 0)) <= 0:
				_fail("у встроенной free flight карты пропал count")
				return
	if not ff_found:
		_fail("встроенная free flight карта не найдена")
		return
	var built: Dictionary = IO.load_builtin_map(BuiltinMaps.ID_FREE_FLIGHT)
	if IO.get_map_type(built) != IO.MAP_TYPE_FREE_FLIGHT:
		_fail("load_builtin_map вернул неверный тип")
		return
	print("✅ test_map_type_free_flight: OK")
	quit(0)
