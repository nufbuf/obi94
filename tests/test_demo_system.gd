extends SceneTree

const DemoFormatScript = preload("res://scripts/demo/demo_format.gd")
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCryptoScript = preload("res://scripts/maps/author_crypto.gd")

func _init() -> void:
	print("=== ТЕСТ: Система демок (DemoFormat) ===")
	var ok: bool = true

	# 1. Тест квантования кватерниона
	var test_buf := PackedByteArray()
	test_buf.resize(16)
	var orig_q := Quaternion(Vector3.UP, deg_to_rad(45.0)).normalized()
	DemoFormatScript.encode_quat(test_buf, 0, orig_q)
	var dec_q := DemoFormatScript.decode_quat(test_buf, 0)
	var q_diff := (orig_q - dec_q).length()
	if q_diff > 0.01:
		printerr("FAIL: Ошибка квантования кватерниона: diff = ", q_diff)
		ok = false
	else:
		print("OK: Квантование кватерниона прошло точно (diff = %f)" % q_diff)

	# 2. Тест квантования стиков
	var orig_st := Vector4(-0.75, 0.5, 0.0, 1.0)
	DemoFormatScript.encode_sticks(test_buf, 8, orig_st)
	var dec_st := DemoFormatScript.decode_sticks(test_buf, 8)
	var st_diff := (orig_st - dec_st).length()
	if st_diff > 0.02:
		printerr("FAIL: Ошибка квантования стиков: diff = ", st_diff)
		ok = false
	else:
		print("OK: Квантование стиков прошло точно (diff = %f)" % st_diff)

	# 3. Тест создания чанка тиков
	var raw_chunk := PackedByteArray()
	raw_chunk.resize(100)
	# Тик: t=1.5, clock=298.5, phase=3, blue=2, orange=1
	raw_chunk.encode_float(0, 1.5)
	raw_chunk.encode_float(4, 298.5)
	raw_chunk.encode_u8(8, 3)
	raw_chunk.encode_u8(9, 2)
	raw_chunk.encode_u8(10, 1)

	# Мяч: pos=(1.0, 7.5, -3.0), carrier=1, state=1
	raw_chunk.encode_float(11, 1.0)
	raw_chunk.encode_float(15, 7.5)
	raw_chunk.encode_float(19, -3.0)
	raw_chunk.encode_s16(23, 1)
	raw_chunk.encode_u8(25, 1)

	# Дроны: count=1
	raw_chunk.encode_u8(26, 1)
	raw_chunk.encode_s16(27, 1) # pid=1
	raw_chunk.encode_u8(29, 4 | 2) # flags: blue=4, has_ball=2
	raw_chunk.encode_u8(30, 100) # hp
	raw_chunk.encode_u8(31, 80) # energy
	raw_chunk.encode_float(32, 1.0)
	raw_chunk.encode_float(36, 7.5)
	raw_chunk.encode_float(40, -3.0)
	DemoFormatScript.encode_quat(raw_chunk, 44, orig_q)
	DemoFormatScript.encode_sticks(raw_chunk, 52, orig_st)

	# Двери: count=0
	raw_chunk.encode_u8(56, 0)
	var actual_raw := raw_chunk.slice(0, 57)

	var comp := actual_raw.compress(FileAccess.COMPRESSION_ZSTD)
	var comp_chunks := [{"raw_size": actual_raw.size(), "bytes": comp}]

	var meta := {
		"game_version": "0.8.0",
		"datetime": "2026-11-02 20:30:00",
		"timestamp": 123456789,
		"map_name": "Тестовая арена",
		"map_path": "res://maps/test_arena/map.tscn",
		"mode_name": "1 на 1",
		"blue_score": 2,
		"orange_score": 1,
		"winner": "blue",
		"duration_sec": 120.0,
		"humans_count": 1,
		"bots_count": 0,
		"events": [
			{"t": 45.2, "type": "goal", "actor": 1, "target": -1, "pos": Vector3(0, 7.5, -50), "desc": "Гол в синие ворота"}
		],
		"roster": [
			{"pid": 1, "name": "Пилот", "team": "blue", "class_id": "hybrid", "is_bot": false}
		]
	}

	var test_file_path := "user://test_demo.obidemo"
	var written: bool = DemoFormatScript.write_demo_file(test_file_path, meta, comp_chunks, 1)
	if not written:
		printerr("FAIL: write_demo_file не смог записать файл")
		ok = false
	else:
		print("OK: Файл демки успешно записан")

	# 4. Быстрое чтение метаданных
	var read_meta := DemoFormatScript.read_demo_metadata(test_file_path)
	if read_meta.is_empty():
		printerr("FAIL: read_demo_metadata вернул пустой словарь")
		ok = false
	elif str(read_meta.get("map_name")) != "Тестовая арена" or int(read_meta.get("blue_score")) != 2:
		printerr("FAIL: Неверные данные метаданных: ", read_meta)
		ok = false
	elif str(read_meta.get("map_code", "")) != "OBI-FPV" or str(read_meta.get("map_author_id", "")) != "OBI-FPV":
		printerr("FAIL: Для стандартной арены ожидались коды OBI-FPV, получено: ", read_meta.get("map_code"), " / ", read_meta.get("map_author_id"))
		ok = false
	elif str((read_meta.get("roster", [{}])[0] as Dictionary).get("author_id", "")).is_empty():
		printerr("FAIL: Не дополнен author_id локального игрока в roster")
		ok = false
	else:
		print("OK: Быстрое чтение метаданных успешно (Карта: %s, Счёт: %d:%d, Коды: %s/%s)" % [
			read_meta.get("map_name"), read_meta.get("blue_score"), read_meta.get("orange_score"),
			read_meta.get("map_code"), read_meta.get("map_author_id")
		])

	# 4b. Проверка незащищённой карты (author_id записывается всегда) и автодополнения повтора со встроенной картой
	var unprot_map_path := "user://test_unprot_stage1.obimap"
	var unprot_map := CustomMapIOScript.new_map("TestUnprotStage1", "TesterS1")
	unprot_map["protected"] = false
	unprot_map["objects"] = [{"type": "block", "pos": [0.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.5, 0.5, 0.5]}]
	if not CustomMapIOScript.write_map(unprot_map_path, unprot_map, true, false):
		printerr("FAIL: write_map для незащищённой карты завершился ошибкой")
		ok = false
	else:
		var read_unprot := CustomMapIOScript.read_map(unprot_map_path)
		if str(read_unprot.get("_author_id", "")).is_empty() or str(read_unprot.get("_content_sha", "")).is_empty():
			printerr("FAIL: У незащищённой карты отсутствуют _author_id или _content_sha")
			ok = false
		else:
			print("OK: Незащищённая карта сохраняет author_id (%s) и content_sha" % AuthorCryptoScript.format_code(str(read_unprot["_author_id"])))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(unprot_map_path))

	var enrich_dir := "user://test_demo_enrich_s1"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(enrich_dir))
	var emb_map := CustomMapIOScript.new_map("EmbeddedStage1Map", "MapMaker")
	emb_map["objects"] = [{"type": "block", "pos": [1.0, 2.0, 3.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.2, 0.6, 0.8]}]
	var emb_raw := var_to_bytes(emb_map)
	var old_meta := {
		"game_version": "0.8.0",
		"datetime": "2026-11-02 20:30:00",
		"timestamp": 123456790,
		"map_name": "EmbeddedStage1Map",
		"map_path": "C:/nonexistent/EmbeddedStage1Map.obimap",
		"is_custom_map": true,
		"custom_map_raw_size": emb_raw.size(),
		"custom_map_zstd": emb_raw.compress(FileAccess.COMPRESSION_ZSTD),
		"mode_name": "Матч",
		"blue_score": 1,
		"orange_score": 0,
		"winner": "blue",
		"duration_sec": 90.0,
		"humans_count": 1,
		"bots_count": 0,
		"events": [],
		"roster": [{"pid": 1, "name": "Пилот", "team": "blue", "class_id": "hybrid", "is_bot": false}]
	}
	var old_demo_path := enrich_dir.path_join("old_custom_demo.obidemo")
	if not DemoFormatScript.write_demo_file(old_demo_path, old_meta, comp_chunks, 1):
		printerr("FAIL: Не удалось записать старый тестовый повтор")
		ok = false
	else:
		var list_res := DemoFormatScript.list_demos_metadata(enrich_dir)
		if list_res.size() != 1:
			printerr("FAIL: list_demos_metadata вернул %d записей вместо 1" % list_res.size())
			ok = false
		else:
			var item: Dictionary = list_res[0]
			var mc := str(item.get("map_code", ""))
			var ma := str(item.get("map_author_id", ""))
			if mc.is_empty() or ma.is_empty():
				printerr("FAIL: list_demos_metadata не дополнил map_code/map_author_id: ", item)
				ok = false
			else:
				print("OK: list_demos_metadata автодополнил коды повтора: map_code=%s, map_author_id=%s" % [AuthorCryptoScript.format_code(mc, 4, 8), AuthorCryptoScript.format_code(ma)])
		DirAccess.remove_absolute(ProjectSettings.globalize_path(old_demo_path))
		DemoFormatScript.list_demos_metadata(enrich_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(enrich_dir))

	# 5. Полное чтение демки
	var full := DemoFormatScript.read_full_demo(test_file_path)
	if not bool(full.get("ok", false)):
		printerr("FAIL: read_full_demo вернул ошибку: ", full.get("err"))
		ok = false
	else:
		var ticks_arr: Array = full.get("ticks", [])
		if ticks_arr.size() != 1:
			printerr("FAIL: Ожидался 1 тик, получено: ", ticks_arr.size())
			ok = false
		else:
			var t0 = ticks_arr[0]
			var d_arr: Array = t0.get("d", [])
			if d_arr.size() != 1 or int(d_arr[0]["pid"]) != 1:
				printerr("FAIL: Ошибка чтения дрона в тике: ", t0)
				ok = false
			else:
				print("OK: Полная десериализация тика прошла успешно (Мяч: %s, Дрон PID: %d, HP: %d)" % [
					t0.get("ball"), d_arr[0]["pid"], d_arr[0]["hp"]
				])

	# Удаляем временный файл теста
	if FileAccess.file_exists(test_file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_file_path))

	if ok:
		print("=== ВСЕ ТЕСТЫ СИСТЕМЫ ДЕМОК УСПЕШНО ПРОЙДЕНЫ! ===")
		quit(0)
	else:
		printerr("=== ТЕСТЫ ЗАВЕРШИЛИСЬ С ОШИБКАМИ! ===")
		quit(1)
