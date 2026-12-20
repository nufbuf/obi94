extends SceneTree

# ==============================================================================
# test_stats_service.gd: Проверка автолоада StatsService (стики, матч, запись)
# ==============================================================================

const StatsServiceScript := preload("res://scripts/autoload/stats_service.gd")
const DemoFormatScript := preload("res://scripts/demo/demo_format.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _cleanup(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING STATS SERVICE")
	print("=".repeat(50))

	var test_path := "user://test_stats_service.obistat"
	_cleanup(test_path)
	_cleanup(test_path + ".bak")

	var svc := StatsServiceScript.new()
	svc.stats_file_path = test_path
	get_root().add_child(svc)

	# 1. Имитация матча в Футбол с пульта
	svc.begin_match({"input": "pad", "net": "mp", "play_mode": "football", "map_id": "test_arena"})
	for i in range(10):
		svc.record_stick_sample("pad", Vector2(0.0, 0.5), Vector2(0.2, -0.3))
	svc._match_goals = 2
	svc._match_assists = 1
	svc._match_possessions = 3
	svc._match_possession_goals = 2
	svc._match_dur = 300.0
	svc._match_air_time = 290.0
	svc.finalize_match(true, "win", "2:1", true)

	var prof: Dictionary = svc.get_profile({"input": "pad", "net": "mp", "play_mode": "football", "days": -1})
	if int(prof["summary"]["matches_started"]) != 1 or int(prof["summary"]["wins"]) != 1:
		_fail("Expected 1 match and 1 win, got: " + str(prof["summary"]))
		return
	if float(prof["summary"]["completion_pct"]) != 100.0:
		_fail("Expected 100% completion, got: " + str(prof["summary"]["completion_pct"]))
		return
	print("✅ Test 1 PASS: Match lifecycle & profile update")

	# 2. Проверка сессионной тепловой карты стиков: 10 тиков в одной клетке = 1 проход, 10 реальных тиков
	var hm_sess: Dictionary = svc.get_stick_heatmap("pad", 0)
	var sum_l: int = 0
	for i in range(4096):
		sum_l += int(hm_sess["left"][i])
	if sum_l != 1 or int(hm_sess["left"][4096]) != 10:
		_fail("Expected 1 pass and 10 ticks in session heatmap, got passes=%d ticks=%d" % [sum_l, int(hm_sess["left"][4096])])
		return
	print("✅ Test 2 PASS: Session 16x16 stick heatmap")

	# 3. Незавершённый матч (лив) снижает completion_pct
	svc.begin_match({"input": "pad", "net": "mp", "play_mode": "football", "map_id": "test_arena"})
	svc._on_match_aborted()
	var prof2: Dictionary = svc.get_profile({"input": "pad", "net": "mp", "play_mode": "football", "days": -1})
	if int(prof2["summary"]["matches_started"]) != 2 or float(prof2["summary"]["completion_pct"]) != 50.0:
		_fail("Expected 2 matches and 50% completion after abort, got: " + str(prof2["summary"]))
		return
	print("✅ Test 3 PASS: Aborted match lowers completion_pct")

	# 4. Компактная визитка для лобби
	var card: Dictionary = svc.get_compact_card_dict("football")
	if card.get("radar", []).size() != 6 or not card.has("archetype"):
		_fail("Compact card malformed: " + str(card))
		return
	print("✅ Test 4 PASS: Compact lobby card generated")

	# 5. Внематчевые сэмплы стиков (соло / разминка / тест карты) + flush_free_sticks()
	for i in range(6):
		svc.record_stick_sample("pad", Vector2(0.0, 0.5), Vector2(0.2, -0.3))
	for i in range(4):
		svc.record_stick_sample("kbm", Vector2(-0.5, 0.0), Vector2(0.4, 0.1))
	svc.flush_free_sticks()

	var svc2 := StatsServiceScript.new()
	svc2.stats_file_path = test_path
	svc2.store.load_signed(test_path)
	var pad_all: Dictionary = svc2.get_stick_heatmap("pad", -1, "all")
	var kbm_all: Dictionary = svc2.get_stick_heatmap("kbm", -1, "all")
	var pad_sum: int = int(pad_all["left"][4096])
	var kbm_sum: int = int(kbm_all["left"][4096])
	if pad_sum != 16 or kbm_sum != 4:
		_fail("Expected pad=16 ticks (10 match + 6 free) and kbm=4 ticks after reload, got pad=%d kbm=%d" % [pad_sum, kbm_sum])
		return
	if svc2.store.data.get("matches", []).size() != 2:
		_fail("Free-flight flush must not create extra match records")
		return
	print("✅ Test 5 PASS: Free-flight stick telemetry flushed & persisted without fake matches")

	# 6. Привязка стиков к уникальному коду карты и чтение стиков из .obidemo
	svc._active_map_key = "code:DEMO-9999"
	svc._active_map_code = "DEMO-9999"
	svc._active_map_name = "Тест Карта"
	for i in range(5):
		svc.record_stick_sample("pad", Vector2(0.0, 0.2), Vector2(-0.2, 0.0))
	svc.flush_free_sticks()
	var map_hm: Dictionary = svc.get_stick_heatmap("pad", -1, "all", "code:DEMO-9999")
	if int(map_hm.get("samples", 0)) != 5 or str(map_hm.get("code", "")) != "DEMO-9999":
		_fail("Expected 5 map samples for DEMO-9999, got: " + str(map_hm))
		return

	var demo_path := "user://test_demo_sticks.obidemo"
	_cleanup(demo_path)
	var raw_chunk := PackedByteArray()
	raw_chunk.resize(81)
	raw_chunk.encode_u8(0, 1) # tick_v2 = 0: 1 + 8(t) + 1(b_s) + 1(o_s) + 12(pos) + 2(car) + 1(st) = 26 + 1(cnt) + 29(drone) + 1(doors) = 57
	raw_chunk.encode_double(1, 0.0)
	raw_chunk.encode_u8(26, 1) # 1 drone
	raw_chunk.encode_s16(27, 1) # pid = 1
	raw_chunk.encode_u8(29, 4) # flags = blue, alive, human
	DemoFormatScript.encode_sticks(raw_chunk, 27 + 25, Vector4(0.5, 0.0, -0.25, 0.25))
	raw_chunk.encode_u8(56, 0) # 0 doors
	var sliced := raw_chunk.slice(0, 57)
	var comp := sliced.compress(FileAccess.COMPRESSION_ZSTD)
	var d_meta := {"tick_rate": 60.0, "players": [{"pid": 1, "name": "Tester", "bot": false}]}
	DemoFormatScript.write_demo_file(demo_path, d_meta, [{"raw_size": sliced.size(), "bytes": comp}], 1)
	var d_res: Dictionary = DemoFormatScript.extract_stick_heatmap(demo_path, -1, 64)
	if not bool(d_res.get("ok", false)) or int(d_res.get("samples", 0)) != 1 or str(d_res.get("player_name", "")) != "Tester":
		_fail("Unexpected demo stick heatmap: " + str(d_res))
		return
	_cleanup(demo_path)
	print("✅ Test 6 PASS: Map-code stick stats & .obidemo stick heatmap extraction")

	# 7. Удаление стиков в StatsService (очистка RAM, сохранение, защита TRUST_FOREIGN)
	svc.record_stick_sample("pad", Vector2(0.1, 0.2), Vector2(0.0, 0.0))
	var del_sess: Dictionary = svc.clear_session_sticks("pad")
	if not bool(del_sess.get("ok", false)):
		_fail("clear_session_sticks failed")
		return
	var hm_zero: Dictionary = svc.get_stick_heatmap("pad", 0)
	var sess_sum: int = 0
	for v in hm_zero["left"]:
		sess_sum += int(v)
	if sess_sum != 0:
		_fail("Expected 0 session samples after clear_session_sticks, got: " + str(sess_sum))
		return

	svc.store.trust_status = svc.store.TRUST_FOREIGN
	var blocked: Dictionary = svc.clear_all_stick_data("pad", "all", true)
	if bool(blocked.get("ok", true)):
		_fail("Expected deletion to be blocked for TRUST_FOREIGN")
		return
	svc.store.trust_status = svc.store.TRUST_VERIFIED
	var cleared: Dictionary = svc.clear_all_stick_data("pad", "all", true)
	if not bool(cleared.get("ok", false)):
		_fail("Expected clear_all_stick_data to succeed for TRUST_VERIFIED")
		return
	if svc.store.data.get("matches", []).size() != 2:
		_fail("clear_all_stick_data must NOT delete match history")
		return
	print("✅ Test 7 PASS: StatsService stick deletion, RAM clear & TRUST_FOREIGN guard")

	# 8. Непрерывная линия (Брезенхем) при резком движении стика без пробелов
	svc.clear_session_sticks("pad")
	svc.record_stick_sample("pad", Vector2(-0.8, 0.0), Vector2(0.0, 0.0))
	svc.record_stick_sample("pad", Vector2(0.8, 0.0), Vector2(0.0, 0.0))
	var hm_line: Dictionary = svc.get_stick_heatmap("pad", 0)
	var row_mid: int = 32 * 64
	var filled_in_span: int = 0
	var cells_mass: int = 0
	for i in range(4096):
		cells_mass += int(hm_line["left"][i])
	for bx in range(6, 58):
		if int(hm_line["left"][row_mid + bx]) > 0:
			filled_in_span += 1
	# Старт (1 заход) + 51 клетка по пути = 52 прохода, 2 реальных тика
	if filled_in_span < 50 or cells_mass != 52 or int(hm_line["left"][4096]) != 2:
		_fail("Expected continuous line, 52 passes and 2 ticks, got cells=%d passes=%d ticks=%d" % [filled_in_span, cells_mass, int(hm_line["left"][4096])])
		return
	print("✅ Test 8 PASS: Continuous stick trajectory (no gaps, passes metric, honest ticks)")

	# 9. Определение локального игрока в .obidemo (roster, is_bot, recorder_pid) + list_demos_metadata
	var d_dir := "user://test_demos_list"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d_dir))
	var demo2 := d_dir.path_join("match_test.obidemo")
	_cleanup(demo2)
	var chunk2 := PackedByteArray()
	chunk2.resize(57)
	chunk2.encode_u8(0, 1)
	chunk2.encode_double(1, 0.0)
	chunk2.encode_u8(26, 1)
	chunk2.encode_s16(27, 42) # pid = 42
	chunk2.encode_u8(29, 4) # alive human
	DemoFormatScript.encode_sticks(chunk2, 27 + 25, Vector4(0.2, 0.3, -0.1, 0.4))
	chunk2.encode_u8(56, 0)
	var comp2 := chunk2.compress(FileAccess.COMPRESSION_ZSTD)
	var meta2 := {
		"tick_rate": 60.0,
		"map_name": "Арена X",
		"timestamp": 1763500000,
		"duration_sec": 120.0,
		"recorder_pid": 42,
		"roster": [
			{"pid": 1, "name": "OtherGuy", "is_bot": false},
			{"pid": 42, "name": "MyPilot", "is_bot": false},
		],
	}
	DemoFormatScript.write_demo_file(demo2, meta2, [{"raw_size": chunk2.size(), "bytes": comp2}], 1)
	var d_res2: Dictionary = DemoFormatScript.extract_stick_heatmap(demo2, -1, 64, "OtherGuy")
	if not bool(d_res2.get("ok", false)) or int(d_res2.get("player_pid", -1)) != 42 or str(d_res2.get("player_name", "")) != "MyPilot":
		_fail("Expected recorder_pid=42 (MyPilot) to take priority, got: " + str(d_res2.get("player_pid")) + " " + str(d_res2.get("player_name")))
		return
	if int(d_res2.get("samples", 0)) != 1 or d_res2.get("players", []).size() != 2:
		_fail("Expected 1 sample and 2 roster players, got: " + str(d_res2.get("samples")) + " / " + str(d_res2.get("players", []).size()))
		return
	var listed: Array = DemoFormatScript.list_demos_metadata(d_dir, 50)
	if listed.size() != 1 or str(listed[0].get("map_name", "")) != "Арена X":
		_fail("list_demos_metadata failed: " + str(listed))
		return
	_cleanup(demo2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(d_dir))
	print("✅ Test 9 PASS: Demo roster/recorder_pid identification & list_demos_metadata")

	_cleanup(test_path)
	_cleanup(test_path + ".bak")
	print("🎉 ALL STATS SERVICE TESTS PASSED!")
	quit(0)
