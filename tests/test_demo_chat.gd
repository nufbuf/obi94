extends SceneTree

const DemoFormatScript = preload("res://scripts/demo/demo_format.gd")
const DemoRecorderScript = preload("res://scripts/demo/demo_recorder.gd")
const DemoHudScript = preload("res://scripts/ui/demo_hud.gd")

func _init() -> void:
	print("=== ТЕСТ: Запись и воспроизведение чата в демках ===")
	var ok: bool = true

	# --- 1. Подготовка тестовой демки с сообщениями чата ---
	var test_file_path := "user://test_chat_demo.obidemo"
	var orig_q := Quaternion.IDENTITY
	var orig_st := Vector4.ZERO

	var raw_chunk := PackedByteArray()
	raw_chunk.resize(100)
	raw_chunk.encode_float(0, 0.0)
	raw_chunk.encode_float(4, 300.0)
	raw_chunk.encode_u8(8, 3)
	raw_chunk.encode_u8(9, 1)
	raw_chunk.encode_u8(10, 0)
	# Мяч
	raw_chunk.encode_float(11, 0.0)
	raw_chunk.encode_float(15, 0.0)
	raw_chunk.encode_float(19, 0.0)
	raw_chunk.encode_s16(23, -1)
	raw_chunk.encode_u8(25, 0)
	# Дроны (count = 1)
	raw_chunk.encode_u8(26, 1)
	raw_chunk.encode_s16(27, 1)
	raw_chunk.encode_u8(29, 4)
	raw_chunk.encode_u8(30, 100)
	raw_chunk.encode_u8(31, 100)
	raw_chunk.encode_float(32, 0.0)
	raw_chunk.encode_float(36, 0.0)
	raw_chunk.encode_float(40, 0.0)
	DemoFormatScript.encode_quat(raw_chunk, 44, orig_q)
	DemoFormatScript.encode_sticks(raw_chunk, 52, orig_st)
	# Двери (0)
	raw_chunk.encode_u8(56, 0)
	var actual_raw := raw_chunk.slice(0, 57)
	var comp := actual_raw.compress(FileAccess.COMPRESSION_ZSTD)
	var comp_chunks := [{"raw_size": actual_raw.size(), "bytes": comp}]

	var test_chat_messages: Array = [
		{"t": 10.0, "sender": "Система", "text": "Матч начался!", "team": "system"},
		{"t": 15.5, "sender": "PlayerOne", "text": "Давай пас!", "team": "blue"},
		{"t": 18.0, "sender": "EnemyPilot", "text": "Не пройдёшь!", "team": "orange"}
	]

	var meta := {
		"game_version": "0.8.0",
		"datetime": "2026-11-10 20:00:00",
		"timestamp": 123456789,
		"map_name": "Тестовая арена",
		"map_path": "res://maps/test_arena/map.tscn",
		"mode_name": "1 на 1",
		"blue_score": 1,
		"orange_score": 0,
		"winner": "blue",
		"duration_sec": 60.0,
		"humans_count": 2,
		"bots_count": 0,
		"events": [],
		"roster": [
			{"pid": 1, "name": "PlayerOne", "team": "blue", "class_id": "hybrid", "is_bot": false},
			{"pid": 2, "name": "EnemyPilot", "team": "orange", "class_id": "hybrid", "is_bot": false}
		],
		"chat_messages": test_chat_messages
	}

	var written: bool = DemoFormatScript.write_demo_file(test_file_path, meta, comp_chunks, 1)
	if not written:
		printerr("FAIL: write_demo_file не смог записать файл демки с чатом")
		quit(1)
		return
	print("OK: Демка с чатом успешно сохранена")

	# --- 2. Проверка чтения метаданных и полной демки ---
	var full := DemoFormatScript.read_full_demo(test_file_path)
	if not bool(full.get("ok", false)):
		printerr("FAIL: read_full_demo вернул ошибку: ", full.get("err"))
		ok = false
	else:
		var read_meta: Dictionary = full.get("meta", {})
		var loaded_chat: Array = read_meta.get("chat_messages", [])
		if loaded_chat.size() != 3:
			printerr("FAIL: Ожидалось 3 сообщения чата, получено: ", loaded_chat.size())
			ok = false
		else:
			print("OK: Метаданные чата прочитаны верно, сообщений: %d" % loaded_chat.size())
			if loaded_chat[1].get("sender") != "PlayerOne" or loaded_chat[1].get("text") != "Давай пас!":
				printerr("FAIL: Содержимое сообщения не совпадает: ", loaded_chat[1])
				ok = false
			else:
				print("OK: Содержимое сообщения проверено: ", loaded_chat[1]["sender"], ": ", loaded_chat[1]["text"])

	# --- 3. Проверка воспроизведения тайминга в DemoHUD ---
	var dummy_viewer := Node.new()
	var hud := DemoHudScript.new(dummy_viewer)
	root.add_child(hud)
	hud._ready()
	hud.setup_demo(meta)

	# Тест t = 5.0 (до первого сообщения)
	hud.update_playback_state(5.0, false, 1.0, "PlayerOne", "1-е лицо", Vector4.ZERO, 0, 0, 295.0)
	if hud._any_chat_slot_active:
		printerr("FAIL: При t=5.0 слоты чата должны быть скрыты")
		ok = false
	else:
		print("OK: t=5.0 — чат скрыт до появления сообщений")

	# Тест t = 10.0 (ровно момент первого сообщения "Система: Матч начался!")
	hud.update_playback_state(10.0, false, 1.0, "PlayerOne", "1-е лицо", Vector4.ZERO, 0, 0, 290.0)
	if not hud._any_chat_slot_active or not hud._chat_slots[0]["active"]:
		printerr("FAIL: При t=10.0 сообщение 'Система' должно появиться")
		ok = false
	else:
		var s0_text: String = hud._chat_slots[0]["lbl"].text
		var s0_alpha: float = hud._chat_slots[0]["panel"].modulate.a
		if not s0_text.begins_with("Система:") or s0_alpha < 0.99:
			printerr("FAIL: Неверный текст или непрозрачность слота 0: text='%s', alpha=%f" % [s0_text, s0_alpha])
			ok = false
		else:
			print("OK: t=10.0 — сообщение 'Система' мгновенно появилось с полной непрозрачностью (alpha=%f)" % s0_alpha)

	# Тест t = 15.3 (сообщение от t=10.0 прошло 5.3 сек -> затухание)
	hud.update_playback_state(15.3, false, 1.0, "PlayerOne", "1-е лицо", Vector4.ZERO, 0, 0, 284.7)
	var fade_alpha: float = hud._chat_slots[0]["panel"].modulate.a
	if fade_alpha <= 0.0 or fade_alpha >= 1.0:
		printerr("FAIL: При t=15.3 сообщение должно затухать (alpha между 0 и 1), получено: ", fade_alpha)
		ok = false
	else:
		print("OK: t=15.3 — плавное затухание работает корректно (alpha=%f)" % fade_alpha)

	# Тест t = 16.0 (первое сообщение t=10 исчезло (age=6.0s > 5.8s), но появилось второе t=15.5)
	hud.update_playback_state(16.0, false, 1.0, "PlayerOne", "1-е лицо", Vector4.ZERO, 0, 0, 284.0)
	if not hud._chat_slots[0]["active"] or hud._chat_slots[1]["active"]:
		printerr("FAIL: При t=16.0 должен быть активен только слот 0 с сообщением PlayerOne")
		ok = false
	else:
		var txt: String = hud._chat_slots[0]["lbl"].text
		if not txt.begins_with("PlayerOne:"):
			printerr("FAIL: Ожидалось сообщение PlayerOne, получено: ", txt)
			ok = false
		else:
			print("OK: t=16.0 — первое сообщение исчезло, второе на месте ('%s')" % txt)

	# Тест t = 18.5 (активны оба сообщения: PlayerOne и EnemyPilot)
	hud.update_playback_state(18.5, false, 1.0, "PlayerOne", "1-е лицо", Vector4.ZERO, 0, 0, 281.5)
	if not (hud._chat_slots[0]["active"] and hud._chat_slots[1]["active"]):
		printerr("FAIL: При t=18.5 должны быть активны оба слота 0 и 1")
		ok = false
	else:
		print("OK: t=18.5 — оба сообщения отображаются в стеке: '%s' и '%s'" % [
			hud._chat_slots[0]["lbl"].text, hud._chat_slots[1]["lbl"].text
		])

	# Тест перемотки назад: t = 8.0 (все сообщения снова должны скрыться)
	hud.update_playback_state(8.0, false, 1.0, "PlayerOne", "1-е лицо", Vector4.ZERO, 0, 0, 292.0)
	if hud._any_chat_slot_active:
		printerr("FAIL: После перемотки назад на t=8.0 слоты не скрылись")
		ok = false
	else:
		print("OK: Перемотка назад на t=8.0 — слоты мгновенно скрылись без лагов")

	# Тест возврата на t = 10.5
	hud.update_playback_state(10.5, false, 1.0, "PlayerOne", "1-е лицо", Vector4.ZERO, 0, 0, 289.5)
	if not hud._chat_slots[0]["active"]:
		printerr("FAIL: После перехода на t=10.5 сообщение не появилось")
		ok = false
	else:
		print("OK: Перемотка вперёд на t=10.5 — сообщение снова появилось")

	# Очистка
	hud.queue_free()
	dummy_viewer.queue_free()
	if FileAccess.file_exists(test_file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_file_path))

	if ok:
		print("=== ВСЕ ТЕСТЫ ЧАТА В ДЕМКАХ УСПЕШНО ПРОЙДЕНЫ! ===")
		quit(0)
	else:
		printerr("=== ТЕСТЫ ЧАТА ЗАВЕРШИЛИСЬ С ОШИБКАМИ! ===")
		quit(1)
