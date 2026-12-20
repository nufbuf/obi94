extends SceneTree

# ==============================================================================
# test_p7_stage5_stats_data.gd: Этап 5 П7 — фундамент статистики
# (совместимость .obistat, соло без тестовых полётов, Заморозка, Дуэль и формулы)
# ==============================================================================

const StatsServiceScript := preload("res://scripts/autoload/stats_service.gd")
const StoreScript := preload("res://scripts/stats/player_stats_store.gd")
const CalcScript := preload("res://scripts/stats/player_stats_calculator.gd")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")
const AuthorCryptoScript := preload("res://scripts/maps/author_crypto.gd")

class DummyFlightContext:
	extends Node
	var simple_flight_hud: bool = false

class DummySettings:
	extends Node
	var kbm_enabled_mode: int = 2

class DummyTeamScoreManager:
	extends Node
	signal match_ended(winner: String, blue_score: int, orange_score: int)
	signal score_changed(blue: int, orange: int)
	signal duel_local_roles_swapped()
	var is_match_active: bool = true
	var blue_score: int = 0
	var orange_score: int = 0

var _nodes_to_free: Array[Node] = []

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup_nodes()
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	quit(1)

func _cleanup_file(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _cleanup_nodes() -> void:
	for n in _nodes_to_free:
		if n != null and is_instance_valid(n):
			n.free()
	_nodes_to_free.clear()

func _make_empty_bins() -> Array:
	var arr: Array = []
	arr.resize(StoreScript.STICK_BINS)
	arr.fill(0)
	return arr

func _init() -> void:
	print("\n" + "=".repeat(56))
	print("   TESTING P7 STAGE 5: STATS DATA, FREEZE TAG & FORMULAS")
	print("=".repeat(56))

	var key_path := "user://test_p7_stage5_key.key"
	var legacy_path := "user://test_p7_stage5_legacy.obistat"
	var svc_path := "user://test_p7_stage5_svc.obistat"
	for p in [key_path, legacy_path, legacy_path + ".bak", svc_path, svc_path + ".bak"]:
		_cleanup_file(p)
	AuthorCryptoScript.clear_cache()

	# --------------------------------------------------------------------------
	# 1. Обратная совместимость старого .obistat без полей Заморозки
	# --------------------------------------------------------------------------
	var leg_left: Array = _make_empty_bins()
	leg_left[64 * 40 + 32] = 12
	leg_left[StoreScript.STICK_TICKS_IDX] = 120
	var leg_right: Array = _make_empty_bins()
	leg_right[64 * 32 + 32] = 15
	leg_right[StoreScript.STICK_TICKS_IDX] = 120

	var legacy_store := StoreScript.new()
	legacy_store.data = {
		"v": 1,
		"stick_metric": StoreScript.STICK_METRIC,
		"aggregates": {
			"pad|mp_casual|football|test_arena": {
				"matches_started": 2,
				"matches_finished": 2,
				"wins": 1,
				"losses": 1,
				"draws": 0,
				"total_duration_sec": 400.0,
				"air_time_sec": 380.0,
				"goals": 4,
				"assists": 2,
				"possessions": 6,
				"possession_time_sec": 50.0,
				"possession_goals": 3,
				"duel_hunter_score": 0,
				"duel_hunter_rounds": 0,
				"duel_victim_score": 0,
				"duel_victim_rounds": 0,
				"duel_close_sec": 0.0,
				"crashes": 2,
				"clutch_played": 1,
				"clutch_wins": 1,
			}
		},
		"matches": [
			{
				"ts": 1763400000,
				"day": "2025-11-17",
				"input": "pad",
				"net": "mp_casual",
				"play_mode": "football",
				"format": "2v2",
				"map_id": "test_arena",
				"win": "win",
				"finished": true,
				"score_text": "3:2",
				"dur": 200.0,
				"air_time": 190.0,
				"goals": 2,
				"assists": 1,
				"possessions": 3,
				"possession_time": 25.0,
				"possession_goals": 2,
				"crashes": 1,
				"clutch": true,
			}
		],
		"stick_days": {"2025-11-17|pad": {"left": leg_left, "right": leg_right}},
		"stick_all_time": {"pad": {"left": leg_left, "right": leg_right}},
		"stick_free_days": {},
		"stick_free_all_time": {},
		"stick_maps": {},
	}
	var save_leg: Dictionary = legacy_store.save_signed(legacy_path, key_path)
	if not bool(save_leg.get("ok", false)):
		_fail("Failed to save legacy .obistat: " + str(save_leg))
		return

	var reloaded := StoreScript.new()
	var load_leg: Dictionary = reloaded.load_signed(legacy_path, key_path)
	if not bool(load_leg.get("ok", false)) or str(load_leg.get("trust", "")) != StoreScript.TRUST_VERIFIED:
		_fail("Legacy .obistat must load as TRUST_VERIFIED: " + str(load_leg))
		return
	if StoreScript.FORMAT_VERSION != 1:
		_fail("FORMAT_VERSION must stay 1")
		return
	var leg_hm: Dictionary = reloaded.get_stick_heatmap("pad", -1)
	if int(leg_hm["left"][StoreScript.STICK_TICKS_IDX]) != 120:
		_fail("Legacy stick heatmap lost ticks")
		return
	var leg_freeze_prof: Dictionary = CalcScript.compute_profile(reloaded.data, {"input": "pad", "net": "mp", "play_mode": "freeze", "days": -1})
	if int(leg_freeze_prof["summary"]["matches_started"]) != 0 or int(leg_freeze_prof["summary"]["freeze_freezes_total"]) != 0:
		_fail("Legacy freeze profile should safely read 0")
		return
	var leg_fb_prof: Dictionary = CalcScript.compute_profile(reloaded.data, {"input": "pad", "net": "mp", "play_mode": "football", "days": -1})
	if int(leg_fb_prof["summary"]["matches_started"]) != 2 or int(leg_fb_prof["summary"]["goals_total"]) != 4:
		_fail("Legacy football stats must stay intact: " + str(leg_fb_prof["summary"]))
		return
	print("✅ Test 1 PASS: Legacy .obistat loads TRUST_VERIFIED with preserved matches & sticks")

	# --------------------------------------------------------------------------
	# 2. Соло-матчи + строгая защита от тестовых/свободных полётов
	# --------------------------------------------------------------------------
	var tsm := DummyTeamScoreManager.new()
	_nodes_to_free.append(tsm)

	var svc := StatsServiceScript.new()
	svc.stats_file_path = svc_path
	_nodes_to_free.append(svc)
	var dummy_settings := DummySettings.new()
	_nodes_to_free.append(dummy_settings)
	svc._settings = dummy_settings
	svc._tsm = tsm
	tsm.match_ended.connect(svc._on_match_ended)
	tsm.score_changed.connect(svc._on_score_changed)
	tsm.duel_local_roles_swapped.connect(svc._on_duel_local_roles_swapped)

	# 2a. Защита от Free Flight, simple_flight_hud, editor_test, workshop_flight
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	if svc.on_solo_match_started() or svc._match_active:
		_fail("FREE_FLIGHT must never start a stats match")
		return

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	var ctx_simple := DummyFlightContext.new()
	_nodes_to_free.append(ctx_simple)
	ctx_simple.simple_flight_hud = true
	if svc.on_solo_match_started({}, ctx_simple) or svc._match_active:
		_fail("simple_flight_hud must block solo match recording")
		return

	var ctx_editor := DummyFlightContext.new()
	_nodes_to_free.append(ctx_editor)
	ctx_editor.set_meta("demo_record_context", "editor_test")
	if svc.on_solo_match_started({}, ctx_editor) or svc._match_active:
		_fail("editor_test must block solo match recording")
		return

	var ctx_workshop := DummyFlightContext.new()
	_nodes_to_free.append(ctx_workshop)
	ctx_workshop.set_meta("demo_record_context", "workshop_flight")
	if svc.on_solo_match_started({}, ctx_workshop) or svc._match_active:
		_fail("workshop_flight must block solo match recording")
		return

	# 2b. Настоящий соло-матч в Футбол
	if not svc.on_solo_match_started({"input": "pad", "map_id": "test_arena"}):
		_fail("Real solo football match failed to start")
		return
	if svc._match_net_mode != "solo" or svc._match_play_mode != "football":
		_fail("Unexpected solo match mode: net=%s play=%s" % [svc._match_net_mode, svc._match_play_mode])
		return
	svc._match_goals = 2
	svc._match_assists = 1
	svc._match_possessions = 2
	svc._match_possession_goals = 2
	svc._match_possession_time = 24.0
	tsm.is_match_active = true
	svc._physics_process(45.0)
	tsm.match_ended.emit("blue", 3, 2)

	var solo_fb_prof: Dictionary = svc.get_profile({"input": "pad", "net": "solo", "play_mode": "football", "days": -1})
	if int(solo_fb_prof["summary"]["matches_started"]) != 1 or int(solo_fb_prof["summary"]["wins"]) != 1:
		_fail("Solo football match was not recorded: " + str(solo_fb_prof["summary"]))
		return
	print("✅ Test 2 PASS: Solo matches recorded & test/free flights strictly blocked")

	# --------------------------------------------------------------------------
	# 3. Режим «Заморозка»: время только в ROUND_PLAYING, сбор и 0 загрязнения Футбола
	# --------------------------------------------------------------------------
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	var mgr := FreezeTagManagerScript.new()
	_nodes_to_free.append(mgr)
	mgr.countdown_sec = 1.0
	mgr.runner_headstart_sec = 0.0
	mgr.round_end_pause_sec = 0.2
	mgr.configure(2, 60.0, GameRulesScript.FREEZE_UNFREEZE_SEC_MIN, false, 3.0)
	mgr.register_player(1, "blue")
	mgr.register_player(4, "blue")
	mgr.register_player(2, "orange")
	mgr.register_player(3, "orange")

	svc.attach_freeze_tag_manager(mgr)
	mgr.start_match("blue")

	if not svc._match_active or svc._match_play_mode != "freeze" or svc._match_net_mode != "solo":
		_fail("Freeze match did not auto-start on round_started: active=%s mode=%s net=%s" % [str(svc._match_active), svc._match_play_mode, svc._match_net_mode])
		return

	# В фазе ROUND_COUNTDOWN время матча НЕ должно тикать
	svc._physics_process(0.5)
	if svc._match_dur > 0.001:
		_fail("Freeze match duration must NOT tick during ROUND_COUNTDOWN, got: " + str(svc._match_dur))
		return

	# Переходим в ROUND_PLAYING
	mgr.tick(1.0)
	if mgr.phase != FreezeTagManagerScript.RoundPhase.ROUND_PLAYING:
		_fail("Expected ROUND_PLAYING after countdown")
		return

	svc._physics_process(3.0)
	if absf(svc._match_dur - 3.0) > 0.01:
		_fail("Freeze match duration must tick in ROUND_PLAYING, got: " + str(svc._match_dur))
		return

	# Раунд 1: локальный пилот (pid=1) замораживает обоих убегающих (2 и 3) -> freezes=2, round_wins["blue"]=1
	mgr.update_player_position(4, Vector3(50.0, 0.0, 0.0))
	mgr.update_player_position(1, Vector3.ZERO)
	mgr.update_player_position(2, Vector3.ZERO)
	mgr.update_player_position(3, Vector3.ZERO)
	mgr.tick(0.05)

	# Раунд 2: охотники — оранжевые; сначала морозят союзника pid=4, затем pid=1 его спасает (unfreezes=1)
	mgr.tick(0.25) # ROUND_END -> round 2 ROUND_COUNTDOWN
	mgr.tick(1.0) # ROUND_PLAYING
	svc._physics_process(2.0)
	mgr.update_player_position(1, Vector3(40.0, 0.0, 0.0))
	mgr.update_player_position(3, Vector3(-40.0, 0.0, 0.0))
	mgr.update_player_position(2, Vector3.ZERO)
	mgr.update_player_position(4, Vector3.ZERO)
	mgr.tick(0.05)
	# Оранжевые отлетают в -40, локальный pid=1 подлетает к замороженному pid=4 в 0 и спасает его
	mgr.update_player_position(2, Vector3(-40.0, 0.0, 0.0))
	mgr.update_player_position(1, Vector3.ZERO)
	var uf_steps: int = int(ceil((mgr.unfreeze_sec + 0.5) / 0.25))
	for _s in range(uf_steps):
		mgr.tick(0.25)
	# Пропускаем пост-иммунитет и оба синих (1 и 4) замораживаются -> round_wins["orange"]=1, матч завершается по тайбрейкеру
	var imm_steps: int = int(ceil((GameRulesScript.FREEZE_POST_UNFREEZE_IMMUNITY_SEC + 0.5) / 0.25))
	for _s2 in range(imm_steps):
		mgr.tick(0.25)
	mgr.update_player_position(2, Vector3.ZERO)
	mgr.update_player_position(1, Vector3.ZERO)
	mgr.update_player_position(4, Vector3.ZERO)
	mgr.tick(0.05)
	# Завершаем матч через паузу ROUND_END
	mgr.tick(0.25)

	if svc._match_active:
		_fail("Freeze match must finalize on match_ended")
		return

	var freeze_prof: Dictionary = svc.get_profile({"input": "pad", "net": "solo", "play_mode": "freeze", "days": -1})
	var fs: Dictionary = freeze_prof["summary"]
	if int(fs["matches_started"]) != 1 or int(fs["freeze_freezes_total"]) != 2 or int(fs["freeze_unfreezes_total"]) != 1 or int(fs["freeze_times_frozen_total"]) != 1:
		_fail("Freeze stats mismatch: " + str(fs))
		return
	if int(fs["freeze_rounds_played"]) != 2 or int(fs["freeze_rounds_won"]) != 1:
		_fail("Freeze rounds mismatch: " + str(fs))
		return
	var fb_after_freeze: Dictionary = svc.get_profile({"input": "pad", "net": "solo", "play_mode": "football", "days": -1})
	if int(fb_after_freeze["summary"]["matches_started"]) != 1:
		_fail("Freeze match leaked into football stats! count=" + str(fb_after_freeze["summary"]["matches_started"]))
		return
	print("✅ Test 3 PASS: Freeze Tag stats collected accurately without polluting football")

	# --------------------------------------------------------------------------
	# 4. Дуэль: раздельный учёт Охотника/Убегающего и клатч <= 10%
	# --------------------------------------------------------------------------
	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL
	if not svc.on_solo_match_started({"input": "pad", "map_id": "test_arena"}):
		_fail("Solo duel failed to start")
		return
	# Стартовый скачок 0 -> 10000 не должен давать +10000 очков
	tsm.blue_score = GameRulesScript.DUEL_START_SCORE
	tsm.orange_score = GameRulesScript.DUEL_START_SCORE
	tsm.score_changed.emit(tsm.blue_score, tsm.orange_score)
	if svc._match_duel_hunter_score != 0 or svc._match_duel_victim_score != 0:
		_fail("Initial DUEL_START_SCORE must not count as earned points")
		return

	# Игрок (blue = Охотник) пока набирает 0, а Убегающий (orange = бот) набирает 1500
	tsm.orange_score = 11500
	tsm.score_changed.emit(tsm.blue_score, tsm.orange_score)
	if svc._match_duel_hunter_score != 0 or svc._match_duel_victim_score != 0:
		_fail("Opponent runner points must NOT be added to local player!")
		return

	# Поимка с bounty=600: notify_duel_scores_swapping + свап ролей
	svc.notify_duel_scores_swapping()
	tsm.blue_score = 11500
	tsm.orange_score = 10600
	tsm.duel_local_roles_swapped.emit()
	tsm.score_changed.emit(tsm.blue_score, tsm.orange_score)
	if svc._match_duel_hunter_score != 600 or svc._match_duel_victim_score != 0:
		_fail("Expected hunter_score=600 (bounty) and victim_score=0, got h=%d v=%d" % [svc._match_duel_hunter_score, svc._match_duel_victim_score])
		return

	# Симулируем, что локальный игрок стал Убегающим (orange) через фиктивную сцену/дрона через _duel_last_role и _net
	# Подложим локального игрока в _net=null но _settings с orange или через отдельный mini-mock в svc._net
	var duel_net := Node.new()
	duel_net.set_script(null)
	_nodes_to_free.append(duel_net)
	# Используем _settings.set_pending_solo("orange") для эмуляции текущей команды после локального свапа
	var fake_settings := DummyTeamScoreManager.new() # не используется; используем встроенный Dummy с peek_pending_solo
	_nodes_to_free.remove_at(_nodes_to_free.size() - 1)
	duel_net.free()

	# Проверим напрямую через смену _duel_last_role и имитацию ответа _get_local_team через _net.players
	var duel_mock_net := preload("res://scripts/autoload/network_manager.gd").new()
	_nodes_to_free.append(duel_mock_net)
	var p_info := preload("res://scripts/resources/player_info.gd").new()
	p_info.peer_id = 1
	p_info.team = "orange"
	duel_mock_net.players[1] = p_info
	svc._net = duel_mock_net

	tsm.orange_score = 11400 # +800 очков за Убегающего!
	tsm.score_changed.emit(tsm.blue_score, tsm.orange_score)
	if svc._match_duel_victim_score != 800 or svc._match_duel_hunter_score != 600:
		_fail("Expected victim_score=800 and hunter_score=600, got h=%d v=%d" % [svc._match_duel_hunter_score, svc._match_duel_victim_score])
		return

	# Клатч в Дуэли: <= 10%
	if not StatsServiceScript.is_clutch_score("duel", 12000, 11200):
		_fail("Duel 12000:11200 (6.7%) must be clutch")
		return
	if StatsServiceScript.is_clutch_score("duel", 12000, 10000):
		_fail("Duel 12000:10000 (16.7%) must NOT be clutch")
		return
	svc._net = null
	tsm.match_ended.emit("orange", 11500, 11400) # 0.87% -> clutch = true
	var duel_matches: Array = svc.store.data.get("matches", [])
	var last_d: Dictionary = duel_matches[duel_matches.size() - 1]
	if not bool(last_d.get("clutch", false)) or int(last_d.get("duel_hunter_score", 0)) != 600 or int(last_d.get("duel_victim_score", 0)) != 800:
		_fail("Saved duel match mismatch: " + str(last_d))
		return
	print("✅ Test 4 PASS: Duel tracks hunter vs victim scores separately & uses <=10% clutch")

	# --------------------------------------------------------------------------
	# 5. Калькулятор: честные 6-угольники, overview, radar_details, archetype.reasons, стики
	# --------------------------------------------------------------------------
	if CalcScript.DUEL_LABELS[0] != "Охотник":
		_fail("DUEL_LABELS[0] contract broken!")
		return
	for lbl_arr in [CalcScript.FOOTBALL_LABELS, CalcScript.DUEL_LABELS, CalcScript.FREEZE_LABELS]:
		if "Победный вклад" in lbl_arr:
			_fail("Duplicate winrate label 'Победный вклад' must be removed: " + str(lbl_arr))
			return

	# 5a. Без клатч-матчей ось Клатч == 0.0 и has_data == false (даже при 100% winrate)
	var calc_store := StoreScript.new()
	var ts_base: int = 1763500000
	for i in range(3):
		calc_store.record_match({
			"ts": ts_base + i * 300, "input": "pad", "net": "mp_casual", "play_mode": "football",
			"map_id": "test_arena", "win": "win", "finished": true, "dur": 240.0, "air_time": 230.0,
			"goals": 2, "assists": 1, "possessions": 4, "possession_time": 30.0, "possession_goals": 2,
			"crashes": 1, "clutch": false,
		})
	for i in range(4):
		calc_store.record_match({
			"ts": ts_base + 2000 + i * 300, "input": "pad", "net": "mp_casual", "play_mode": "freeze",
			"map_id": "ice_arena", "win": "win", "finished": true, "dur": 180.0, "air_time": 170.0,
			"freeze_freezes": 4, "freeze_unfreezes": 2, "freeze_times_frozen": 1,
			"freeze_rounds_played": 4, "freeze_rounds_won": 3, "freeze_hunter_sec": 75.0,
			"crashes": 0, "clutch": false,
		})

	var fb_prof: Dictionary = CalcScript.compute_profile(calc_store.data, {"input": "pad", "net": "mp", "play_mode": "football", "days": -1})
	if float(fb_prof["radar"][5]) != 0.0 or bool(fb_prof["radar_details"][5]["has_data"]):
		_fail("Expected honest Clutch=0.0 & has_data=false when clutch_played==0, got: " + str(fb_prof["radar_details"][5]))
		return
	if fb_prof["radar_details"].size() != 6 or str(fb_prof["radar_details"][0]["value_text"]).find("/ матч") < 0:
		_fail("Expected 6 radar_details with real values, got: " + str(fb_prof["radar_details"]))
		return
	var fb_reasons: Array = fb_prof["archetype"].get("reasons", [])
	if fb_reasons.is_empty():
		_fail("Expected non-empty archetype.reasons for >=3 football matches")
		return

	var fr_prof: Dictionary = CalcScript.compute_profile(calc_store.data, {"input": "pad", "net": "mp", "play_mode": "freeze", "days": -1})
	if fr_prof["labels"][0] != "Заморозки" or float(fr_prof["radar"][0]) <= 0.0:
		_fail("Expected Freeze radar & labels, got: " + str(fr_prof))
		return
	if fr_prof["archetype"].get("reasons", []).is_empty():
		_fail("Expected non-empty archetype.reasons for Freeze")
		return

	# 5b. Общий профиль "overview"
	var ov_prof: Dictionary = CalcScript.compute_profile(calc_store.data, {"input": "pad", "net": "mp", "play_mode": "overview", "days": -1})
	if str(ov_prof.get("favorite_mode", "")) != "freeze" or str(ov_prof.get("favorite_mode_title", "")) != "Заморозка":
		_fail("Expected favorite_mode='freeze', got: " + str(ov_prof.get("favorite_mode")))
		return
	var ms: Dictionary = ov_prof.get("mode_summaries", {})
	if not (ms.has("football") and ms.has("duel") and ms.has("freeze")):
		_fail("Overview mode_summaries missing mode keys: " + str(ms.keys()))
		return
	if int(ov_prof["summary"]["matches_started"]) != 7:
		_fail("Expected overview total matches=7, got: " + str(ov_prof["summary"]["matches_started"]))
		return

	# 5c. 2 инсайта стиков из 64x64 бинов
	var empty_ins: Dictionary = CalcScript.compute_stick_insights([], [])
	if bool(empty_ins.get("has_data", true)):
		_fail("Empty stick bins must produce has_data=false")
		return

	var ins_l := PackedInt32Array()
	ins_l.resize(StoreScript.STICK_BINS)
	ins_l.fill(0)
	# by = 48 из 63 -> ~76.2% газа
	ins_l[48 * 64 + 31] = 100
	var ins_r := PackedInt32Array()
	ins_r.resize(StoreScript.STICK_BINS)
	ins_r.fill(0)
	# Симметрично по крену (bx=0 и bx=63 при нейтральном тангаже by=31) -> больше крена
	ins_r[31 * 64 + 0] = 50
	ins_r[31 * 64 + 63] = 50
	var ins: Dictionary = CalcScript.compute_stick_insights(ins_l, ins_r)
	if not bool(ins["has_data"]) or float(ins["avg_throttle_pct"]) < 70.0 or float(ins["roll_share_pct"]) <= 80.0:
		_fail("Unexpected stick insights: " + str(ins))
		return
	if str(ins["throttle_text"]).find("высокий темп") < 0 or str(ins["balance_text"]).find("Больше крена") < 0:
		_fail("Unexpected stick insight texts: " + str(ins))
		return
	print("✅ Test 5 PASS: Honest radars, overview, radar_details, archetype.reasons & stick insights")

	_cleanup_nodes()
	for p in [key_path, legacy_path, legacy_path + ".bak", svc_path, svc_path + ".bak"]:
		_cleanup_file(p)
	AuthorCryptoScript.clear_cache()
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	print("🎉 ALL P7 STAGE 5 STATS DATA TESTS PASSED!")
	quit(0)
