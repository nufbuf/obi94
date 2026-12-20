extends SceneTree

# ==============================================================================
# test_player_stats_calculator.gd: Проверка 6-угольников, тренда, карт и архетипа
# ==============================================================================

const StoreScript := preload("res://scripts/stats/player_stats_store.gd")
const CalcScript := preload("res://scripts/stats/player_stats_calculator.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING PLAYER STATS CALCULATOR")
	print("=".repeat(50))

	# 1. Пустой профиль не падает и не делит на ноль
	var empty_store := StoreScript.new()
	var res_empty: Dictionary = CalcScript.compute_profile(empty_store.data, {"play_mode": "football"})
	if res_empty["radar"].size() != 6 or res_empty["archetype"]["title"] != "Новичок":
		_fail("Empty profile radar/archetype unexpected: " + str(res_empty))
		return
	print("✅ Test 1 PASS: Empty profile safe")

	# 2. Чистый футболист: 4 матча (2 карты, рост во второй неделе)
	var store := StoreScript.new()
	var now_ts: int = 1763400000
	# Прошлая неделя (слабые показатели)
	for i in range(2):
		store.record_match({
			"ts": now_ts - 10 * 86400 + i * 600,
			"input": "pad", "net": "mp", "play_mode": "football", "map_id": "test_arena",
			"win": "loss", "finished": true, "dur": 300.0, "air_time": 280.0,
			"goals": 0, "assists": 0, "possessions": 3, "possession_goals": 0, "crashes": 6, "clutch": true
		})
	# Текущая неделя (сильные показатели -> тренд вверх)
	for i in range(3):
		store.record_match({
			"ts": now_ts - 2 * 86400 + i * 600,
			"input": "pad", "net": "mp", "play_mode": "football", "map_id": "city_map" if i == 0 else "test_arena",
			"win": "win", "finished": true, "dur": 300.0, "air_time": 290.0,
			"goals": 3, "assists": 2, "possessions": 4, "possession_time": 40.0, "possession_goals": 3, "crashes": 1, "clutch": true
		})

	var res_fb: Dictionary = CalcScript.compute_profile(store.data, {
		"input": "pad", "net": "mp", "play_mode": "football", "days": 7, "now_unix": now_ts
	})
	if res_fb["trend"] != "up":
		_fail("Expected trend 'up', got: " + str(res_fb["trend"]))
		return
	if float(res_fb["summary"]["winrate_pct"]) != 100.0 or float(res_fb["summary"]["completion_pct"]) != 100.0:
		_fail("Expected 100% winrate/completion for 7d, got: " + str(res_fb["summary"]))
		return
	if res_fb["maps"].size() != 2 or res_fb["maps"][0]["map_id"] != "test_arena":
		_fail("Expected test_arena to be top map, got: " + str(res_fb["maps"]))
		return
	print("✅ Test 2 PASS: Football 6-gon, upward trend & map frequency")

	# 3. Дуэль — отдельный профиль без смешивания с футболом
	store.record_match({
		"ts": now_ts - 1000,
		"input": "pad", "net": "mp", "play_mode": "duel", "map_id": "test_arena",
		"win": "win", "finished": true, "dur": 240.0, "air_time": 230.0,
		"duel_hunter_score": 4000, "duel_hunter_rounds": 2,
		"duel_victim_score": 3000, "duel_victim_rounds": 2,
		"duel_close_sec": 18.0, "crashes": 1, "clutch": false
	})
	var res_duel: Dictionary = CalcScript.compute_profile(store.data, {
		"input": "pad", "net": "mp", "play_mode": "duel", "days": -1, "now_unix": now_ts
	})
	if int(res_duel["summary"]["matches_started"]) != 1 or float(res_duel["radar"][0]) <= 0.0:
		_fail("Duel stats mismatch: " + str(res_duel))
		return
	if res_duel["labels"][0] != "Охотник":
		_fail("Expected Duel labels, got: " + str(res_duel["labels"]))
		return
	print("✅ Test 3 PASS: Duel 6-gon isolated cleanly")

	# 4. Клавомышь не попадает в фильтр 'pad'
	store.record_match({
		"ts": now_ts - 500,
		"input": "kbm", "net": "mp", "play_mode": "football", "map_id": "test_arena",
		"win": "win", "finished": true, "dur": 200.0, "goals": 10
	})
	var res_all_pad: Dictionary = CalcScript.compute_profile(store.data, {
		"input": "pad", "net": "mp", "play_mode": "football", "days": -1, "now_unix": now_ts
	})
	if int(res_all_pad["summary"]["matches_started"]) != 5:
		_fail("Expected 5 pad matches (excluding kbm), got: " + str(res_all_pad["summary"]["matches_started"]))
		return
	print("✅ Test 4 PASS: Input mode isolation (pad vs kbm)")

	print("🎉 ALL PLAYER STATS CALCULATOR TESTS PASSED!")
	quit(0)
