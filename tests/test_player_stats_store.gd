extends SceneTree

# ==============================================================================
# test_player_stats_store.gd: Проверка PlayerStatsStore (подпись, .bak, бакеты)
# ==============================================================================

const StoreScript := preload("res://scripts/stats/player_stats_store.gd")
const AuthorCryptoScript := preload("res://scripts/maps/author_crypto.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _cleanup(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING PLAYER STATS STORE & SIGNATURES")
	print("=".repeat(50))

	var key_a := "user://test_stats_key_a.key"
	var key_b := "user://test_stats_key_b.key"
	var stat_path := "user://test_player_stats.obistat"
	var bak_path := stat_path + ".bak"
	for f in [key_a, key_b, stat_path, bak_path]:
		_cleanup(f)
	AuthorCryptoScript.clear_cache()

	# 1. Запись матча + подпись + загрузка
	var store := StoreScript.new()
	var left_bins := PackedInt32Array()
	left_bins.resize(StoreScript.STICK_BINS)
	left_bins[120] = 45
	var right_bins := PackedInt32Array()
	right_bins.resize(StoreScript.STICK_BINS)
	right_bins[135] = 80

	var now_ts: int = 1763400000
	store.record_match({
		"ts": now_ts,
		"input": "pad",
		"net": "mp",
		"play_mode": "football",
		"map_id": "test_arena",
		"win": "win",
		"finished": true,
		"dur": 300.0,
		"goals": 3,
		"assists": 1,
		"possessions": 5,
		"possession_goals": 2,
	}, left_bins, right_bins)

	var save1: Dictionary = store.save_signed(stat_path, key_a)
	if not bool(save1.get("ok", false)):
		_fail("save_signed 1 failed: " + str(save1.get("err", "")))
		return

	# Второе сохранение создаст валидный .bak от первого
	store.record_match({
		"ts": now_ts + 600,
		"input": "pad",
		"net": "mp",
		"play_mode": "football",
		"map_id": "test_arena",
		"win": "loss",
		"finished": true,
		"dur": 280.0,
		"goals": 1,
	}, left_bins, right_bins)
	var save2: Dictionary = store.save_signed(stat_path, key_a)
	if not bool(save2.get("ok", false)) or not FileAccess.file_exists(bak_path):
		_fail("save_signed 2 or .bak creation failed")
		return

	var loaded := StoreScript.new()
	var l_res: Dictionary = loaded.load_signed(stat_path, key_a)
	if not bool(l_res.get("ok", false)) or str(l_res.get("trust", "")) != StoreScript.TRUST_VERIFIED:
		_fail("Expected verified load, got: " + str(l_res))
		return
	if loaded.data.get("matches", []).size() != 2:
		_fail("Expected 2 matches, got: " + str(loaded.data.get("matches", []).size()))
		return
	print("✅ Test 1 PASS: Signed save, .bak creation & verified reload")

	# 2. Проверка тепловой карты за 7 дней и всё время
	var hm7: Dictionary = loaded.get_stick_heatmap("pad", 7, PackedInt32Array(), PackedInt32Array(), now_ts + 1000)
	if int(hm7["left"][120]) != 90 or int(hm7["right"][135]) != 160:
		_fail("Unexpected heatmap sums: left=%s right=%s" % [str(hm7["left"][120]), str(hm7["right"][135])])
		return
	var hm_all: Dictionary = loaded.get_stick_heatmap("pad", -1)
	if int(hm_all["left"][120]) != 90:
		_fail("Unexpected all_time heatmap")
		return
	print("✅ Test 2 PASS: Stick heatmap 7d and all_time aggregation")

	# 3. Порча основного файла -> автоматический откат на .bak
	var raw_txt: String = FileAccess.get_file_as_string(stat_path)
	var env: Dictionary = JSON.parse_string(raw_txt)
	var tampered_payload: String = str(env["payload"])
	# Меняем первый символ payload
	env["payload"] = ("A" if tampered_payload[0] != "A" else "B") + tampered_payload.substr(1)
	var f_tamper := FileAccess.open(stat_path, FileAccess.WRITE)
	f_tamper.store_string(JSON.stringify(env))
	f_tamper.close()

	var recovered := StoreScript.new()
	var r_res: Dictionary = recovered.load_signed(stat_path, key_a)
	if not bool(r_res.get("recovered_from_bak", false)) or str(r_res.get("trust", "")) != StoreScript.TRUST_VERIFIED:
		_fail("Expected recovery from .bak, got: " + str(r_res))
		return
	if recovered.data.get("matches", []).size() != 1:
		_fail("Expected 1 match from .bak, got: " + str(recovered.data.get("matches", []).size()))
		return
	print("✅ Test 3 PASS: Tampered main file recovered from .bak")

	# 4. Порча и .bak -> статус UNVERIFIED
	var f_tamper_bak := FileAccess.open(bak_path, FileAccess.WRITE)
	f_tamper_bak.store_string(JSON.stringify(env))
	f_tamper_bak.close()

	var broken := StoreScript.new()
	var b_res: Dictionary = broken.load_signed(stat_path, key_a)
	if str(b_res.get("trust", "")) != StoreScript.TRUST_UNVERIFIED:
		_fail("Expected UNVERIFIED when both main and .bak tampered, got: " + str(b_res))
		return
	print("✅ Test 4 PASS: Tampered main + .bak flagged as UNVERIFIED")

	# 5. Чужой ключ -> статус FOREIGN
	store.save_signed(stat_path, key_a)
	AuthorCryptoScript.clear_cache()
	var foreign_check := StoreScript.new()
	var f_res: Dictionary = foreign_check.load_signed(stat_path, key_b)
	if str(f_res.get("trust", "")) != StoreScript.TRUST_FOREIGN:
		_fail("Expected FOREIGN when opened with key_b, got: " + str(f_res))
		return
	print("✅ Test 5 PASS: Foreign profile detected correctly")

	# 6. Нематчевые сэмплы стиков и обратная совместимость
	var free_l := PackedInt32Array()
	free_l.resize(StoreScript.STICK_BINS)
	free_l[120] = 15
	var free_r := PackedInt32Array()
	free_r.resize(StoreScript.STICK_BINS)
	free_r[135] = 25
	var day_str := StoreScript.date_string_from_unix(now_ts)
	store.record_free_stick_samples(day_str, "pad", free_l, free_r)
	if store.data.get("matches", []).size() != 2:
		_fail("record_free_stick_samples must not add matches")
		return
	var hm_comb: Dictionary = store.get_stick_heatmap("pad", 7, PackedInt32Array(), PackedInt32Array(), now_ts + 1000, "all")
	var hm_mat: Dictionary = store.get_stick_heatmap("pad", 7, PackedInt32Array(), PackedInt32Array(), now_ts + 1000, "matches")
	var hm_free: Dictionary = store.get_stick_heatmap("pad", 7, PackedInt32Array(), PackedInt32Array(), now_ts + 1000, "free")
	if int(hm_comb["left"][120]) != 105 or int(hm_mat["left"][120]) != 90 or int(hm_free["left"][120]) != 15:
		_fail("Unexpected combined/split heatmap sums: comb=%s mat=%s free=%s" % [str(hm_comb["left"][120]), str(hm_mat["left"][120]), str(hm_free["left"][120])])
		return
	var hm_comb_all: Dictionary = store.get_stick_heatmap("pad", -1, PackedInt32Array(), PackedInt32Array(), 0, "all")
	if int(hm_comb_all["right"][135]) != 185:
		_fail("Unexpected all_time combined right sum: " + str(hm_comb_all["right"][135]))
		return
	# Обратная совместимость: старый профиль без stick_free_* не ломается
	var legacy := StoreScript.new()
	legacy.data.erase("stick_free_days")
	legacy.data.erase("stick_free_all_time")
	var hm_leg: Dictionary = legacy.get_stick_heatmap("pad", -1)
	if hm_leg["left"].size() != StoreScript.STICK_BINS:
		_fail("Legacy heatmap missing bins")
		return
	print("✅ Test 6 PASS: Free-flight stick samples, source filtering & legacy compatibility")

	# 7. Апсемплинг 16x16 и 32x32 -> 64x64 и накопление по уникальному коду карты
	var leg_16: Array = []
	leg_16.resize(256)
	leg_16.fill(0)
	leg_16[17] = 10 # oy=1, ox=1
	var up_64: Array = StoreScript._ensure_upgraded_bins(leg_16)
	if up_64.size() != 4097:
		_fail("Expected 4097 bins (4096 cells + ticks) after 16x16 upsampling, got: " + str(up_64.size()))
		return
	var up_sum: int = 0
	for v in up_64:
		up_sum += int(v)
	if up_sum != 10:
		_fail("Expected exact sum 10 after upsampling 16x16->64x64, got: " + str(up_sum))
		return

	var leg_32: Array = []
	leg_32.resize(1024)
	leg_32.fill(0)
	leg_32[33] = 14
	var up_64_from_32: Array = StoreScript._ensure_upgraded_bins(leg_32)
	var up_sum_32: int = 0
	for v in up_64_from_32:
		up_sum_32 += int(v)
	if up_64_from_32.size() != 4097 or up_sum_32 != 14:
		_fail("Expected 4097 bins and sum 14 after 32x32->64x64 upsampling")
		return

	var map_l := PackedInt32Array()
	map_l.resize(StoreScript.STICK_BINS)
	map_l[500] = 30
	map_l[StoreScript.STICK_TICKS_IDX] = 30 # 30 реальных тиков
	var map_r := PackedInt32Array()
	map_r.resize(StoreScript.STICK_BINS)
	map_r[512] = 30
	map_r[StoreScript.STICK_TICKS_IDX] = 30
	store.record_map_stick_samples("code:TEST-1234", "TEST-1234", "Моя Арена", "pad", map_l, map_r)
	store.record_map_stick_samples("code:TEST-1234", "TEST-1234", "Моя Арена", "pad", map_l, map_r)
	var mlist: Array = store.get_stick_maps_list("pad")
	if mlist.size() != 1 or int(mlist[0]["samples"]) != 60 or str(mlist[0]["code"]) != "TEST-1234":
		_fail("Unexpected map list: " + str(mlist))
		return
	var mhm: Dictionary = store.get_map_stick_heatmap("code:TEST-1234", "pad")
	if int(mhm["left"][500]) != 60 or int(mhm["samples"]) != 60:
		_fail("Unexpected map heatmap: " + str(mhm["samples"]))
		return
	print("✅ Test 7 PASS: 16x16->32x32 upsampling & per-map code stick stats")

	# 8. Удаление дня, периода, карты и всего времени с пересчётом all_time
	var d_store := StoreScript.new()
	var b_day1 := PackedInt32Array()
	b_day1.resize(StoreScript.STICK_BINS)
	b_day1[100] = 20
	var b_day2 := PackedInt32Array()
	b_day2.resize(StoreScript.STICK_BINS)
	b_day2[200] = 35
	b_day2[StoreScript.STICK_TICKS_IDX] = 35
	var day1_str := StoreScript.date_string_from_unix(now_ts - 86400 * 3)
	var day2_str := StoreScript.date_string_from_unix(now_ts)
	d_store.record_free_stick_samples(day1_str, "pad", b_day1, b_day1)
	d_store.record_free_stick_samples(day2_str, "pad", b_day2, b_day2)
	d_store.record_map_stick_samples("code:MAP-1", "MAP-1", "Карта 1", "pad", b_day2, b_day2)

	var rem_day: int = d_store.delete_stick_day(day1_str, "pad", "all")
	var hm_after_day: Dictionary = d_store.get_stick_heatmap("pad", -1, PackedInt32Array(), PackedInt32Array(), 0, "all")
	if rem_day != 1 or int(hm_after_day["left"][100]) != 0 or int(hm_after_day["left"][200]) != 35:
		_fail("delete_stick_day did not recompute all_time properly")
		return
	var rem_map: int = d_store.delete_map_stick_data("code:MAP-1", "pad")
	if rem_map != 1 or not d_store.get_stick_maps_list("pad").is_empty():
		_fail("delete_map_stick_data failed")
		return
	d_store.delete_stick_recent_days(7, "pad", "all", now_ts)
	var hm_empty: Dictionary = d_store.get_stick_heatmap("pad", -1, PackedInt32Array(), PackedInt32Array(), 0, "all")
	if int(hm_empty["left"][200]) != 0 or d_store.data.get("stick_free_all_time", {}).has("pad"):
		_fail("delete_stick_recent_days did not clear remaining all_time")
		return
	print("✅ Test 8 PASS: Stick deletion (day, recent days, map) & all_time recompute")

	# 9. Одноразовая очистка старой метрики стиков (время -> проходы); матчи остаются
	var mig := StoreScript.new()
	mig.data = {
		"v": 1,
		"stick_scale": 64,
		"aggregates": {},
		"matches": [{"ts": 1}],
		"stick_days": {"2026-01-01|pad": {"left": [1, 2], "right": [1, 2]}},
		"stick_all_time": {"pad": {"left": [1, 2], "right": [1, 2]}},
		"stick_maps": {"code:X|pad": {"samples": 5, "left": [1], "right": [1]}},
	}
	mig._ensure_stick_scale()
	if not mig.data["stick_days"].is_empty() or not mig.data["stick_all_time"].is_empty() or not mig.data["stick_maps"].is_empty():
		_fail("Old stick data must be cleared by metric migration")
		return
	if mig.data["matches"].size() != 1 or int(mig.data.get("stick_metric", 0)) != StoreScript.STICK_METRIC:
		_fail("Migration must keep matches and set stick_metric")
		return
	print("✅ Test 9 PASS: Stick metric migration clears old sticks, keeps matches")

	for f in [key_a, key_b, stat_path, bak_path]:
		_cleanup(f)
	AuthorCryptoScript.clear_cache()
	print("🎉 ALL PLAYER STATS STORE TESTS PASSED!")
	quit(0)
