class_name PlayerStatsCalculator extends RefCounted
const I18nScript = preload("res://scripts/core/i18n.gd")

## Расчёт 6-угольников стиля игры, трендов роста, статистики по картам, Архетипа и инсайтов стиков.

const FOOTBALL_LABELS: Array[String] = [
	"Goals",
	"Assists",
	"Possession",
	"Conversion",
	"Survival",
	"Clutch",
]

const DUEL_LABELS: Array[String] = [
	"Hunter",
	"Runner",
	"Close <5 m",
	"Survival",
	"Clutch",
	"Score pace",
]

const FREEZE_LABELS: Array[String] = [
	"Freezes",
	"Saves",
	"Evasion",
	"Survival",
	"Rounds",
	"Clutch",
]

const MODE_KEYS: Array[String] = ["football", "duel", "freeze"]
const STICK_GRID: int = 64
const STICK_CELLS: int = 4096

static func _tr_labels(src: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for s: String in src:
		out.append(I18nScript.t(s))
	return out

static func get_mode_labels(play_mode: String) -> Array[String]:
	if play_mode == "duel":
		return _tr_labels(DUEL_LABELS)
	if play_mode == "freeze":
		return _tr_labels(FREEZE_LABELS)
	return _tr_labels(FOOTBALL_LABELS)

static func get_mode_title(play_mode: String) -> String:
	match play_mode:
		"football": return I18nScript.t("Football")
		"duel": return I18nScript.t("Duel")
		"freeze": return I18nScript.t("Freeze")
		"overview": return I18nScript.t("Overview")
		_: return play_mode

static func _empty_totals() -> Dictionary:
	return {
		"matches_started": 0,
		"matches_finished": 0,
		"wins": 0,
		"losses": 0,
		"draws": 0,
		"total_duration_sec": 0.0,
		"air_time_sec": 0.0,
		"goals": 0,
		"assists": 0,
		"possessions": 0,
		"possession_time_sec": 0.0,
		"possession_goals": 0,
		"duel_hunter_score": 0,
		"duel_hunter_rounds": 0,
		"duel_victim_score": 0,
		"duel_victim_rounds": 0,
		"duel_close_sec": 0.0,
		"crashes": 0,
		"clutch_played": 0,
		"clutch_wins": 0,
		"freeze_freezes": 0,
		"freeze_unfreezes": 0,
		"freeze_times_frozen": 0,
		"freeze_rounds_played": 0,
		"freeze_rounds_won": 0,
		"freeze_hunter_sec": 0.0,
	}

static func _add_match_to_totals(t: Dictionary, m: Dictionary) -> void:
	t["matches_started"] = int(t["matches_started"]) + 1
	var finished: bool = bool(m.get("finished", false))
	if finished:
		t["matches_finished"] = int(t["matches_finished"]) + 1
	var win_str: String = str(m.get("win", "draw"))
	if win_str == "win":
		t["wins"] = int(t["wins"]) + 1
	elif win_str == "loss":
		t["losses"] = int(t["losses"]) + 1
	else:
		t["draws"] = int(t["draws"]) + 1
	t["total_duration_sec"] = float(t["total_duration_sec"]) + float(m.get("dur", 0.0))
	t["air_time_sec"] = float(t["air_time_sec"]) + float(m.get("air_time", 0.0))
	t["goals"] = int(t["goals"]) + int(m.get("goals", 0))
	t["assists"] = int(t["assists"]) + int(m.get("assists", 0))
	t["possessions"] = int(t["possessions"]) + int(m.get("possessions", 0))
	t["possession_time_sec"] = float(t["possession_time_sec"]) + float(m.get("possession_time", 0.0))
	t["possession_goals"] = int(t["possession_goals"]) + int(m.get("possession_goals", 0))
	t["duel_hunter_score"] = int(t["duel_hunter_score"]) + int(m.get("duel_hunter_score", 0))
	t["duel_hunter_rounds"] = int(t["duel_hunter_rounds"]) + int(m.get("duel_hunter_rounds", 0))
	t["duel_victim_score"] = int(t["duel_victim_score"]) + int(m.get("duel_victim_score", 0))
	t["duel_victim_rounds"] = int(t["duel_victim_rounds"]) + int(m.get("duel_victim_rounds", 0))
	t["duel_close_sec"] = float(t["duel_close_sec"]) + float(m.get("duel_close_sec", 0.0))
	t["crashes"] = int(t["crashes"]) + int(m.get("crashes", 0))
	t["freeze_freezes"] = int(t["freeze_freezes"]) + int(m.get("freeze_freezes", 0))
	t["freeze_unfreezes"] = int(t["freeze_unfreezes"]) + int(m.get("freeze_unfreezes", 0))
	t["freeze_times_frozen"] = int(t["freeze_times_frozen"]) + int(m.get("freeze_times_frozen", 0))
	t["freeze_rounds_played"] = int(t["freeze_rounds_played"]) + int(m.get("freeze_rounds_played", 0))
	t["freeze_rounds_won"] = int(t["freeze_rounds_won"]) + int(m.get("freeze_rounds_won", 0))
	t["freeze_hunter_sec"] = float(t["freeze_hunter_sec"]) + float(m.get("freeze_hunter_sec", 0.0))
	if bool(m.get("clutch", false)) and finished:
		t["clutch_played"] = int(t["clutch_played"]) + 1
		if win_str == "win":
			t["clutch_wins"] = int(t["clutch_wins"]) + 1

static func _add_agg_to_totals(t: Dictionary, b: Dictionary) -> void:
	for k in t.keys():
		if t[k] is int:
			t[k] = int(t[k]) + int(b.get(k, 0))
		else:
			t[k] = float(t[k]) + float(b.get(k, 0.0))

static func _net_matches(record_net: String, filter_net: String) -> bool:
	if filter_net == "all":
		return true
	if filter_net == "mp_casual":
		return record_net == "mp_casual" or record_net == "mp"
	if filter_net == "mp":
		return record_net == "mp" or record_net == "mp_casual" or record_net == "mp_serious"
	return record_net == filter_net

static func _matches_filter(m: Dictionary, input_mode: String, net_mode: String, play_mode: String, map_id: String) -> bool:
	if input_mode != "all" and str(m.get("input", "")) != input_mode:
		return false
	if not _net_matches(str(m.get("net", "")), net_mode):
		return false
	if play_mode != "all" and str(m.get("play_mode", "")) != play_mode:
		return false
	if map_id != "" and str(m.get("map_id", "")) != map_id:
		return false
	return true

static func _agg_key_matches(key: String, input_mode: String, net_mode: String, play_mode: String, map_id: String) -> bool:
	var parts: PackedStringArray = key.split("|")
	if parts.size() < 4:
		return false
	if input_mode != "all" and parts[0] != input_mode:
		return false
	if not _net_matches(parts[1], net_mode):
		return false
	if play_mode != "all" and parts[2] != play_mode:
		return false
	if map_id != "" and parts[3] != map_id:
		return false
	return true

static func _calc_summary(t: Dictionary) -> Dictionary:
	var started: int = int(t["matches_started"])
	var finished: int = int(t["matches_finished"])
	var wins: int = int(t["wins"])
	var losses: int = int(t["losses"])
	var draws: int = int(t["draws"])
	var dur: float = float(t["total_duration_sec"])
	var air: float = float(t["air_time_sec"])
	var poss: int = int(t["possessions"])
	var poss_goals: int = int(t["possession_goals"])
	var victim_rounds: int = int(t["duel_victim_rounds"])
	var hunter_rounds: int = int(t["duel_hunter_rounds"])
	var close_sec: float = float(t["duel_close_sec"])
	var crashes: int = int(t["crashes"])
	var clutch_played: int = int(t["clutch_played"])
	var clutch_wins: int = int(t["clutch_wins"])

	var goals: int = int(t["goals"])
	var assists: int = int(t["assists"])
	var poss_time: float = float(t["possession_time_sec"])

	var f_freezes: int = int(t["freeze_freezes"])
	var f_unfreezes: int = int(t["freeze_unfreezes"])
	var f_frozen: int = int(t["freeze_times_frozen"])
	var f_rounds_played: int = int(t["freeze_rounds_played"])
	var f_rounds_won: int = int(t["freeze_rounds_won"])
	var f_hunter_sec: float = float(t["freeze_hunter_sec"])

	var winrate_pct: float = (float(wins) / float(started) * 100.0) if started > 0 else 0.0
	var completion_pct: float = (float(finished) / float(started) * 100.0) if started > 0 else 0.0
	var avg_dur_sec: float = (dur / float(started)) if started > 0 else 0.0
	var poss_conv_pct: float = (float(poss_goals) / float(poss) * 100.0) if poss > 0 else 0.0
	var close_sec_avg: float = (close_sec / float(victim_rounds)) if victim_rounds > 0 else 0.0

	var air_min: float = maxf(air, dur) / 60.0
	var crashes_per_min: float = (float(crashes) / air_min) if air_min > 0.1 else 0.0
	var cleanliness_pct: float = _clamp_100(100.0 - crashes_per_min * 25.0) if started > 0 else 0.0
	var clutch_wr_pct: float = (float(clutch_wins) / float(clutch_played) * 100.0) if clutch_played > 0 else 0.0

	var goals_pm: float = (float(goals) / float(started)) if started > 0 else 0.0
	var assists_pm: float = (float(assists) / float(started)) if started > 0 else 0.0
	var poss_sec_pm: float = (poss_time / float(started)) if started > 0 else 0.0

	var h_avg: float = (float(t["duel_hunter_score"]) / float(hunter_rounds)) if hunter_rounds > 0 else 0.0
	var v_avg: float = (float(t["duel_victim_score"]) / float(victim_rounds)) if victim_rounds > 0 else 0.0

	var f_freezes_pm: float = (float(f_freezes) / float(started)) if started > 0 else 0.0
	var f_unfreezes_pm: float = (float(f_unfreezes) / float(started)) if started > 0 else 0.0
	var f_round_wr: float = (float(f_rounds_won) / float(f_rounds_played) * 100.0) if f_rounds_played > 0 else 0.0
	var f_avg_hunter_sec: float = (f_hunter_sec / float(started)) if started > 0 else 0.0

	return {
		"matches_started": started,
		"matches_finished": finished,
		"wins": wins,
		"losses": losses,
		"draws": draws,
		"winrate_pct": snappedf(winrate_pct, 0.1),
		"completion_pct": snappedf(completion_pct, 0.1),
		"avg_duration_sec": snappedf(avg_dur_sec, 1.0),
		"total_duration_sec": snappedf(dur, 1.0),
		"total_air_time_sec": snappedf(air, 1.0),
		"possession_conversion_pct": snappedf(poss_conv_pct, 0.1),
		"duel_close_sec_avg": snappedf(close_sec_avg, 0.1),
		"crashes_total": crashes,
		"crashes_per_min": snappedf(crashes_per_min, 0.01),
		"flight_cleanliness_pct": cleanliness_pct,
		"clutch_played": clutch_played,
		"clutch_wins": clutch_wins,
		"clutch_winrate_pct": snappedf(clutch_wr_pct, 0.1),
		"goals_total": goals,
		"assists_total": assists,
		"goals_per_match": snappedf(goals_pm, 0.01),
		"assists_per_match": snappedf(assists_pm, 0.01),
		"possession_sec_per_match": snappedf(poss_sec_pm, 0.1),
		"duel_hunter_avg": snappedf(h_avg, 1.0),
		"duel_victim_avg": snappedf(v_avg, 1.0),
		"duel_hunter_rounds": hunter_rounds,
		"duel_victim_rounds": victim_rounds,
		"freeze_freezes_total": f_freezes,
		"freeze_unfreezes_total": f_unfreezes,
		"freeze_times_frozen_total": f_frozen,
		"freeze_rounds_played": f_rounds_played,
		"freeze_rounds_won": f_rounds_won,
		"freeze_freezes_per_match": snappedf(f_freezes_pm, 0.01),
		"freeze_unfreezes_per_match": snappedf(f_unfreezes_pm, 0.01),
		"freeze_round_winrate_pct": snappedf(f_round_wr, 0.1),
		"freeze_avg_hunter_sec": snappedf(f_avg_hunter_sec, 0.1),
	}

static func _clamp_100(v: float) -> float:
	return clampf(snappedf(v, 0.5), 0.0, 100.0)

static func _make_radar_detail(label: String, score: float, value: float, value_text: String, has_data: bool) -> Dictionary:
	return {
		"label": label,
		"score": score,
		"value": value,
		"value_text": value_text,
		"has_data": has_data,
	}

## Вычисляет 6 осей радара с реальными значениями и флагами наличия данных.
static func compute_radar_details(t: Dictionary, play_mode: String) -> Array[Dictionary]:
	var labels: Array[String] = get_mode_labels(play_mode)
	var started: int = int(t["matches_started"])
	if started <= 0:
		var empty_out: Array[Dictionary] = []
		for lbl in labels:
			empty_out.append(_make_radar_detail(lbl, 0.0, 0.0, I18nScript.t("no data"), false))
		return empty_out

	var air_min: float = maxf(float(t["air_time_sec"]), float(t["total_duration_sec"])) / 60.0
	var crashes_per_min: float = (float(t["crashes"]) / air_min) if air_min > 0.1 else 0.0
	var survival_score: float = _clamp_100(100.0 - crashes_per_min * 25.0)
	var survival_detail: Dictionary = _make_radar_detail(
		I18nScript.t("Survival"),
		survival_score,
		snappedf(crashes_per_min, 0.01),
		I18nScript.t("%.2f crash/min") % crashes_per_min,
		true
	)

	var clutch_played: int = int(t["clutch_played"])
	var clutch_wins: int = int(t["clutch_wins"])
	var clutch_detail: Dictionary
	if clutch_played > 0:
		var clutch_pct: float = float(clutch_wins) / float(clutch_played) * 100.0
		var clutch_score: float = _clamp_100(clutch_pct)
		clutch_detail = _make_radar_detail(
			I18nScript.t("Clutch"),
			clutch_score,
			snappedf(clutch_pct, 0.1),
			"%.0f%% (%d/%d)" % [clutch_pct, clutch_wins, clutch_played],
			true
		)
	else:
		clutch_detail = _make_radar_detail(I18nScript.t("Clutch"), 0.0, 0.0, I18nScript.t("no matches"), false)

	if play_mode == "duel":
		var h_rounds: int = int(t["duel_hunter_rounds"])
		var v_rounds: int = int(t["duel_victim_rounds"])
		var h_detail: Dictionary
		if h_rounds > 0:
			var h_avg: float = float(t["duel_hunter_score"]) / float(h_rounds)
			h_detail = _make_radar_detail(labels[0], _clamp_100(h_avg / 25.0), snappedf(h_avg, 1.0), I18nScript.t("%d pts/r") % int(round(h_avg)), true)
		else:
			h_detail = _make_radar_detail(labels[0], 0.0, 0.0, I18nScript.t("no rounds"), false)

		var v_detail: Dictionary
		if v_rounds > 0:
			var v_avg: float = float(t["duel_victim_score"]) / float(v_rounds)
			v_detail = _make_radar_detail(labels[1], _clamp_100(v_avg / 25.0), snappedf(v_avg, 1.0), I18nScript.t("%d pts/r") % int(round(v_avg)), true)
		else:
			v_detail = _make_radar_detail(labels[1], 0.0, 0.0, I18nScript.t("no rounds"), false)

		var close_denom: int = maxi(1, v_rounds if v_rounds > 0 else started)
		var close_avg: float = float(t["duel_close_sec"]) / float(close_denom)
		var close_detail: Dictionary = _make_radar_detail(
			labels[2],
			_clamp_100(close_avg / 12.0 * 100.0),
			snappedf(close_avg, 0.1),
			I18nScript.t("%.1f s/r") % close_avg,
			true
		)

		var total_pts: float = float(int(t["duel_hunter_score"]) + int(t["duel_victim_score"]))
		var pts_per_min: float = (total_pts / air_min) if air_min > 0.1 else 0.0
		var pace_detail: Dictionary = _make_radar_detail(
			labels[5],
			_clamp_100(pts_per_min / 1200.0 * 100.0),
			snappedf(pts_per_min, 1.0),
			I18nScript.t("%d pts/min") % int(round(pts_per_min)),
			true
		)
		return [h_detail, v_detail, close_detail, survival_detail, clutch_detail, pace_detail]

	if play_mode == "freeze":
		var f_pm: float = float(t["freeze_freezes"]) / float(started)
		var u_pm: float = float(t["freeze_unfreezes"]) / float(started)
		var frozen_pm: float = float(t["freeze_times_frozen"]) / float(started)
		var f_rounds: int = int(t["freeze_rounds_played"])
		var f_won: int = int(t["freeze_rounds_won"])

		var freezes_detail: Dictionary = _make_radar_detail(
			labels[0],
			_clamp_100(f_pm / 4.0 * 100.0),
			snappedf(f_pm, 0.01),
			I18nScript.t("%.2f / match") % f_pm,
			true
		)
		var unfreezes_detail: Dictionary = _make_radar_detail(
			labels[1],
			_clamp_100(u_pm / 3.0 * 100.0),
			snappedf(u_pm, 0.01),
			I18nScript.t("%.2f / match") % u_pm,
			true
		)
		var evade_detail: Dictionary = _make_radar_detail(
			labels[2],
			_clamp_100(100.0 - frozen_pm * 20.0),
			snappedf(frozen_pm, 0.01),
			I18nScript.t("%.2f frz/match") % frozen_pm,
			true
		)
		var rounds_detail: Dictionary
		if f_rounds > 0:
			var rw_pct: float = float(f_won) / float(f_rounds) * 100.0
			rounds_detail = _make_radar_detail(
				labels[4],
				_clamp_100(rw_pct),
				snappedf(rw_pct, 0.1),
				"%.0f%% (%d/%d)" % [rw_pct, f_won, f_rounds],
				true
			)
		else:
			rounds_detail = _make_radar_detail(labels[4], 0.0, 0.0, I18nScript.t("no rounds"), false)
		return [freezes_detail, unfreezes_detail, evade_detail, survival_detail, rounds_detail, clutch_detail]

	# По умолчанию football
	var goals_pm: float = float(t["goals"]) / float(started)
	var assists_pm: float = float(t["assists"]) / float(started)
	var poss_time_pm: float = float(t["possession_time_sec"]) / float(started)
	var poss: int = int(t["possessions"])

	var goals_detail: Dictionary = _make_radar_detail(
		labels[0],
		_clamp_100(goals_pm / 2.5 * 100.0),
		snappedf(goals_pm, 0.01),
		I18nScript.t("%.2f / match") % goals_pm,
		true
	)
	var assists_detail: Dictionary = _make_radar_detail(
		labels[1],
		_clamp_100(assists_pm / 2.0 * 100.0),
		snappedf(assists_pm, 0.01),
		I18nScript.t("%.2f / match") % assists_pm,
		true
	)
	var poss_detail: Dictionary = _make_radar_detail(
		labels[2],
		_clamp_100(poss_time_pm / 45.0 * 100.0),
		snappedf(poss_time_pm, 0.1),
		I18nScript.t("%.1f s / match") % poss_time_pm,
		true
	)
	var conv_detail: Dictionary
	if poss > 0:
		var conv_pct: float = float(t["possession_goals"]) / float(poss) * 100.0
		conv_detail = _make_radar_detail(
			labels[3],
			_clamp_100(conv_pct),
			snappedf(conv_pct, 0.1),
			"%.0f%% (%d/%d)" % [conv_pct, int(t["possession_goals"]), poss],
			true
		)
	else:
		conv_detail = _make_radar_detail(labels[3], 0.0, 0.0, I18nScript.t("no data"), false)
	return [goals_detail, assists_detail, poss_detail, conv_detail, survival_detail, clutch_detail]

## Вычисляет 6 осей (0..100) для выбранного режима (football, duel или freeze).
static func compute_radar_values(t: Dictionary, play_mode: String) -> Array[float]:
	var details: Array[Dictionary] = compute_radar_details(t, play_mode)
	var out: Array[float] = []
	for d in details:
		out.append(float(d.get("score", 0.0)))
	return out

static func _format_axis_reason(radar: Array[float], labels: Array[String], radar_details: Array, idx: int) -> String:
	if idx < 0 or idx >= labels.size():
		return ""
	if idx < radar_details.size() and radar_details[idx] is Dictionary:
		var d: Dictionary = radar_details[idx]
		if bool(d.get("has_data", false)):
			return "%s: %s" % [str(d.get("label", labels[idx])), str(d.get("value_text", ""))]
	var sc: float = float(radar[idx]) if idx < radar.size() else 0.0
	return "%s: %.0f / 100" % [labels[idx], sc]

## Определяет «Архетип пилота» по пиковым осям 6-угольника с понятными причинами.
static func compute_archetype(radar: Array[float], play_mode: String, matches_count: int, radar_details: Array = []) -> Dictionary:
	if matches_count < 3:
		var r_init: Array[String] = [I18nScript.t("Matches played: %d of 3") % matches_count]
		return {
			"title": I18nScript.t("Rookie"),
			"desc": I18nScript.t("Play at least 3 matches to reveal your style"),
			"reasons": r_init,
		}
	var labels: Array[String] = get_mode_labels(play_mode)
	var top1: int = -1
	var top2: int = -1
	var sum_active: float = 0.0
	var count_active: int = 0
	var n: int = mini(6, radar.size())
	for i in range(n):
		var has_d: bool = true
		if i < radar_details.size() and radar_details[i] is Dictionary:
			has_d = bool(radar_details[i].get("has_data", true))
		if not has_d:
			continue
		sum_active += radar[i]
		count_active += 1
		if top1 < 0 or radar[i] > radar[top1]:
			top2 = top1
			top1 = i
		elif top2 < 0 or radar[i] > radar[top2]:
			top2 = i
	if top1 < 0:
		top1 = 0
	if top2 < 0 and n >= 2:
		top2 = 1 if top1 != 1 else 0
	var avg_all: float = (sum_active / float(count_active)) if count_active > 0 else 0.0

	var reasons: Array[String] = []
	var r1: String = _format_axis_reason(radar, labels, radar_details, top1)
	if not r1.is_empty():
		reasons.append(r1)
	if top2 >= 0 and top2 != top1:
		var r2: String = _format_axis_reason(radar, labels, radar_details, top2)
		if not r2.is_empty():
			reasons.append(r2)

	if avg_all >= 78.0 and count_active >= 4:
		var ace_title: String = I18nScript.t("Ice Ace") if play_mode == "freeze" else I18nScript.t("All-Round Ace")
		return {
			"title": ace_title,
			"desc": I18nScript.t("High level across every aspect of the game"),
			"reasons": reasons,
		}

	if play_mode == "duel":
		match top1:
			0: return {"title": I18nScript.t("Pursuit Hunter"), "desc": I18nScript.t("Closes distance fast and finishes the target"), "reasons": reasons}
			1: return {"title": I18nScript.t("Elusive"), "desc": I18nScript.t("Escapes pursuers and holds the gap"), "reasons": reasons}
			2: return {"title": I18nScript.t("Close-Range Master"), "desc": I18nScript.t("Stays cool under critical proximity"), "reasons": reasons}
			3: return {"title": I18nScript.t("Iron Pilot"), "desc": I18nScript.t("Minimal crashes even at top pace"), "reasons": reasons}
			4: return {"title": I18nScript.t("Clutch Duelist"), "desc": I18nScript.t("Takes decisive finishes right at the end"), "reasons": reasons}
			_: return {"title": I18nScript.t("Speed Tactician"), "desc": I18nScript.t("Keeps a high scoring pace in both roles"), "reasons": reasons}

	if play_mode == "freeze":
		match top1:
			0: return {"title": I18nScript.t("Frost Hunter"), "desc": I18nScript.t("Quickly finds and freezes runners"), "reasons": reasons}
			1: return {"title": I18nScript.t("Rescuer"), "desc": I18nScript.t("Thaws frozen teammates on time"), "reasons": reasons}
			2: return {"title": I18nScript.t("Elusive Runner"), "desc": I18nScript.t("Rarely gets caught by hunters"), "reasons": reasons}
			3: return {"title": I18nScript.t("Iron Pilot"), "desc": I18nScript.t("Flies clean without unnecessary crashes"), "reasons": reasons}
			4: return {"title": I18nScript.t("Round Tactician"), "desc": I18nScript.t("Confidently converts rounds into team wins"), "reasons": reasons}
			_: return {"title": I18nScript.t("Tiebreak Master"), "desc": I18nScript.t("Decides close matches and endings in favor"), "reasons": reasons}

	match top1:
		0: return {"title": I18nScript.t("Sniper Striker"), "desc": I18nScript.t("Primary goal threat — finishes chances cleanly"), "reasons": reasons}
		1: return {"title": I18nScript.t("Playmaker"), "desc": I18nScript.t("Reads the pitch and dishes key assists"), "reasons": reasons}
		2: return {"title": I18nScript.t("Team Engine"), "desc": I18nScript.t("Controls possession and drives the attack"), "reasons": reasons}
		3: return {"title": I18nScript.t("Clinical Finisher"), "desc": I18nScript.t("High conversion of possession into goals"), "reasons": reasons}
		4: return {"title": I18nScript.t("Iron Pilot"), "desc": I18nScript.t("Flies clean and rarely waits on respawn"), "reasons": reasons}
		_: return {"title": I18nScript.t("Clutch Player"), "desc": I18nScript.t("Stays composed in overtime and tight endings"), "reasons": reasons}

static func _collect_totals_for_filter(
	store_data: Dictionary,
	input_mode: String,
	net_mode: String,
	play_mode_filter: String,
	map_id: String,
	days: int,
	now_unix: int,
	session_start_ts: int
) -> Dictionary:
	var matches: Array = store_data.get("matches", [])
	var cur_totals: Dictionary = _empty_totals()
	var prev_totals: Dictionary = _empty_totals()
	var map_counts: Dictionary = {}
	var filtered_matches: Array = []

	var use_aggregates_for_all_time: bool = (days < 0)
	if use_aggregates_for_all_time:
		var aggs: Dictionary = store_data.get("aggregates", {})
		for key in aggs.keys():
			var k_str: String = str(key)
			var b: Dictionary = aggs[key]
			if _agg_key_matches(k_str, input_mode, net_mode, play_mode_filter, map_id):
				_add_agg_to_totals(cur_totals, b)
			if _agg_key_matches(k_str, input_mode, net_mode, play_mode_filter, ""):
				var parts: PackedStringArray = k_str.split("|")
				var mid: String = parts[3]
				var mc: Dictionary = map_counts.get(mid, {"matches": 0, "wins": 0})
				mc["matches"] = int(mc["matches"]) + int(b.get("matches_started", 0))
				mc["wins"] = int(mc["wins"]) + int(b.get("wins", 0))
				map_counts[mid] = mc

		var matching_for_trend: Array = []
		for m in matches:
			if _matches_filter(m, input_mode, net_mode, play_mode_filter, map_id):
				matching_for_trend.append(m)
		filtered_matches = matching_for_trend
		var half: int = matching_for_trend.size() / 2
		if half >= 1:
			for i in range(half):
				_add_match_to_totals(prev_totals, matching_for_trend[i])
	else:
		var cutoff_cur: int = session_start_ts if days == 0 else (now_unix - days * 86400)
		var cutoff_prev: int = 0 if days == 0 else (now_unix - days * 2 * 86400)
		for m in matches:
			var ts: int = int(m.get("ts", 0))
			if ts >= cutoff_cur:
				if _matches_filter(m, input_mode, net_mode, play_mode_filter, ""):
					var mid: String = str(m.get("map_id", "unknown"))
					var mc: Dictionary = map_counts.get(mid, {"matches": 0, "wins": 0})
					mc["matches"] = int(mc["matches"]) + 1
					if str(m.get("win", "")) == "win":
						mc["wins"] = int(mc["wins"]) + 1
					map_counts[mid] = mc
				if _matches_filter(m, input_mode, net_mode, play_mode_filter, map_id):
					_add_match_to_totals(cur_totals, m)
					filtered_matches.append(m)
			elif days > 0 and ts >= cutoff_prev and ts < cutoff_cur:
				if _matches_filter(m, input_mode, net_mode, play_mode_filter, map_id):
					_add_match_to_totals(prev_totals, m)

	return {
		"cur_totals": cur_totals,
		"prev_totals": prev_totals,
		"map_counts": map_counts,
		"filtered_matches": filtered_matches,
		"use_aggregates": use_aggregates_for_all_time,
	}

static func _compute_trend(
	cur_radar: Array[float],
	prev_totals: Dictionary,
	prev_radar: Array[float],
	filtered_matches: Array,
	use_aggregates: bool,
	play_mode: String
) -> String:
	if int(prev_totals["matches_started"]) <= 0:
		return "flat"
	var trend_cur_radar: Array[float] = cur_radar
	if use_aggregates and filtered_matches.size() >= 2:
		var second_half_totals: Dictionary = _empty_totals()
		var half_idx: int = filtered_matches.size() / 2
		for i in range(half_idx, filtered_matches.size()):
			_add_match_to_totals(second_half_totals, filtered_matches[i])
		trend_cur_radar = compute_radar_values(second_half_totals, play_mode)
	var sum_cur: float = 0.0
	var sum_prev: float = 0.0
	for i in range(mini(6, mini(trend_cur_radar.size(), prev_radar.size()))):
		sum_cur += trend_cur_radar[i]
		sum_prev += prev_radar[i]
	var diff: float = (sum_cur - sum_prev) / 6.0
	if diff >= 2.0:
		return "up"
	if diff <= -2.0:
		return "down"
	return "flat"

static func _build_maps_list(map_counts: Dictionary) -> Array[Dictionary]:
	var total_map_matches: int = 0
	for mid in map_counts.keys():
		total_map_matches += int(map_counts[mid]["matches"])
	var maps_list: Array[Dictionary] = []
	for mid in map_counts.keys():
		var cnt: int = int(map_counts[mid]["matches"])
		var w_cnt: int = int(map_counts[mid]["wins"])
		maps_list.append({
			"map_id": str(mid),
			"matches": cnt,
			"share_pct": snappedf(float(cnt) / float(maxi(1, total_map_matches)) * 100.0, 0.1),
			"wins": w_cnt,
			"winrate_pct": snappedf(float(w_cnt) / float(maxi(1, cnt)) * 100.0, 0.1),
		})
	maps_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["matches"]) > int(b["matches"]))
	return maps_list

static func _build_recent_matches(filtered_matches: Array, limit: int = 20) -> Array[Dictionary]:
	var recent: Array[Dictionary] = []
	var start_idx: int = maxi(0, filtered_matches.size() - limit)
	for i in range(filtered_matches.size() - 1, start_idx - 1, -1):
		recent.append(filtered_matches[i])
	return recent

static func _build_mode_mini_summary(mode_key: String, mode_totals: Dictionary) -> Dictionary:
	var s: Dictionary = _calc_summary(mode_totals)
	var details: Array[Dictionary] = compute_radar_details(mode_totals, mode_key)
	var radar_vals: Array[float] = []
	for d in details:
		radar_vals.append(float(d.get("score", 0.0)))
	var arch: Dictionary = compute_archetype(radar_vals, mode_key, int(s["matches_started"]), details)
	var kpi_label: String = I18nScript.t("Goals / match")
	var kpi_value: String = "0.00"
	if mode_key == "football":
		kpi_label = I18nScript.t("Goals / Assists")
		kpi_value = "%d / %d" % [int(s["goals_total"]), int(s["assists_total"])]
	elif mode_key == "duel":
		kpi_label = I18nScript.t("Hunter / Runner")
		kpi_value = "%d / %d" % [int(round(float(s["duel_hunter_avg"]))), int(round(float(s["duel_victim_avg"])))]
	elif mode_key == "freeze":
		kpi_label = I18nScript.t("Freezes / Saves")
		kpi_value = "%d / %d" % [int(s["freeze_freezes_total"]), int(s["freeze_unfreezes_total"])]
	return {
		"play_mode": mode_key,
		"title": get_mode_title(mode_key),
		"matches": int(s["matches_started"]),
		"wins": int(s["wins"]),
		"losses": int(s["losses"]),
		"draws": int(s["draws"]),
		"winrate_pct": float(s["winrate_pct"]),
		"air_time_sec": float(s["total_air_time_sec"]),
		"kpi_label": kpi_label,
		"kpi_value": kpi_value,
		"archetype_title": str(arch.get("title", I18nScript.t("Rookie"))),
		"summary": s,
	}

## Полный расчёт профиля по фильтрам (поддерживает football, duel, freeze и overview).
static func compute_profile(store_data: Dictionary, filter: Dictionary = {}) -> Dictionary:
	var input_mode: String = str(filter.get("input", "pad"))
	var net_mode: String = str(filter.get("net", "mp"))
	var play_mode: String = str(filter.get("play_mode", "football"))
	var map_id: String = str(filter.get("map_id", ""))
	var days: int = int(filter.get("days", -1))
	var now_unix: int = int(filter.get("now_unix", Time.get_unix_time_from_system()))
	var session_start_ts: int = int(filter.get("session_start_ts", 0))

	if play_mode == "overview":
		var all_col: Dictionary = _collect_totals_for_filter(store_data, input_mode, net_mode, "all", map_id, days, now_unix, session_start_ts)
		var all_summary: Dictionary = _calc_summary(all_col["cur_totals"])
		var maps_list: Array[Dictionary] = _build_maps_list(all_col["map_counts"])
		var recent: Array[Dictionary] = _build_recent_matches(all_col["filtered_matches"], 20)

		var mode_summaries: Dictionary = {}
		var mode_cols: Dictionary = {}
		var fav_mode: String = ""
		var fav_matches: int = -1
		var fav_air: float = -1.0
		for mk in MODE_KEYS:
			var m_col: Dictionary = _collect_totals_for_filter(store_data, input_mode, net_mode, mk, map_id, days, now_unix, session_start_ts)
			mode_cols[mk] = m_col
			var mini_s: Dictionary = _build_mode_mini_summary(mk, m_col["cur_totals"])
			mode_summaries[mk] = mini_s
			var m_cnt: int = int(mini_s["matches"])
			var m_air: float = float(mini_s["air_time_sec"])
			if m_cnt > 0 and (m_cnt > fav_matches or (m_cnt == fav_matches and m_air > fav_air)):
				fav_mode = mk
				fav_matches = m_cnt
				fav_air = m_air

		var ref_mode: String = fav_mode if not fav_mode.is_empty() else "football"
		var ref_col: Dictionary = mode_cols[ref_mode]
		var ref_details: Array[Dictionary] = compute_radar_details(ref_col["cur_totals"], ref_mode)
		var ref_radar: Array[float] = []
		for d in ref_details:
			ref_radar.append(float(d.get("score", 0.0)))
		var ref_prev_radar: Array[float] = compute_radar_values(ref_col["prev_totals"], ref_mode)
		var ref_trend: String = _compute_trend(
			ref_radar,
			ref_col["prev_totals"],
			ref_prev_radar,
			ref_col["filtered_matches"],
			bool(ref_col["use_aggregates"]),
			ref_mode
		)
		var ref_archetype: Dictionary = compute_archetype(ref_radar, ref_mode, int(all_summary["matches_started"]), ref_details)

		return {
			"play_mode": "overview",
			"labels": get_mode_labels(ref_mode),
			"radar": ref_radar,
			"prev_radar": ref_prev_radar,
			"radar_details": ref_details,
			"trend": ref_trend,
			"archetype": ref_archetype,
			"summary": all_summary,
			"maps": maps_list,
			"recent_matches": recent,
			"favorite_mode": fav_mode,
			"favorite_mode_title": get_mode_title(fav_mode) if not fav_mode.is_empty() else "—",
			"mode_summaries": mode_summaries,
		}

	var col: Dictionary = _collect_totals_for_filter(store_data, input_mode, net_mode, play_mode, map_id, days, now_unix, session_start_ts)
	var cur_totals: Dictionary = col["cur_totals"]
	var prev_totals: Dictionary = col["prev_totals"]
	var filtered_matches: Array = col["filtered_matches"]

	var summary: Dictionary = _calc_summary(cur_totals)
	var radar_details: Array[Dictionary] = compute_radar_details(cur_totals, play_mode)
	var radar: Array[float] = []
	for d in radar_details:
		radar.append(float(d.get("score", 0.0)))
	var prev_radar: Array[float] = compute_radar_values(prev_totals, play_mode)
	var trend: String = _compute_trend(
		radar,
		prev_totals,
		prev_radar,
		filtered_matches,
		bool(col["use_aggregates"]),
		play_mode
	)
	var maps_list: Array[Dictionary] = _build_maps_list(col["map_counts"])
	var recent: Array[Dictionary] = _build_recent_matches(filtered_matches, 20)
	var labels: Array[String] = get_mode_labels(play_mode)
	var archetype: Dictionary = compute_archetype(radar, play_mode, int(summary["matches_started"]), radar_details)

	return {
		"play_mode": play_mode,
		"labels": labels,
		"radar": radar,
		"prev_radar": prev_radar,
		"radar_details": radar_details,
		"trend": trend,
		"archetype": archetype,
		"summary": summary,
		"maps": maps_list,
		"recent_matches": recent,
	}

## Вычисляет 2 простых инсайта стиков (средний газ % и баланс крена/тангажа) прямо из 64x64 бинов.
static func compute_stick_insights(left_bins: Variant, right_bins: Variant) -> Dictionary:
	var left_mass: float = 0.0
	var thr_sum: float = 0.0
	if left_bins is Array or left_bins is PackedInt32Array:
		var lim_l: int = mini(left_bins.size(), STICK_CELLS)
		for i in range(lim_l):
			var w: int = int(left_bins[i])
			if w <= 0:
				continue
			var by: int = i / STICK_GRID
			var thr_norm: float = float(by) / float(STICK_GRID - 1)
			left_mass += float(w)
			thr_sum += float(w) * thr_norm

	var right_mass: float = 0.0
	var roll_abs_sum: float = 0.0
	var pitch_abs_sum: float = 0.0
	var roll_signed_sum: float = 0.0
	var pitch_signed_sum: float = 0.0
	if right_bins is Array or right_bins is PackedInt32Array:
		var lim_r: int = mini(right_bins.size(), STICK_CELLS)
		for i in range(lim_r):
			var w: int = int(right_bins[i])
			if w <= 0:
				continue
			var bx: int = i % STICK_GRID
			var by: int = i / STICK_GRID
			var roll_norm: float = (float(bx) / float(STICK_GRID - 1)) * 2.0 - 1.0
			var pitch_norm: float = (float(by) / float(STICK_GRID - 1)) * 2.0 - 1.0
			var fw: float = float(w)
			right_mass += fw
			roll_abs_sum += fw * absf(roll_norm)
			pitch_abs_sum += fw * absf(pitch_norm)
			roll_signed_sum += fw * roll_norm
			pitch_signed_sum += fw * pitch_norm

	var has_left: bool = left_mass > 0.0
	var has_right: bool = right_mass > 0.0
	var avg_thr_pct: float = snappedf((thr_sum / left_mass) * 100.0, 0.1) if has_left else 0.0
	var thr_text: String = I18nScript.t("No data")
	if has_left:
		if avg_thr_pct < 35.0:
			thr_text = I18nScript.t("%.0f%% — gentle pace") % avg_thr_pct
		elif avg_thr_pct <= 65.0:
			thr_text = I18nScript.t("%.0f%% — balanced pace") % avg_thr_pct
		else:
			thr_text = I18nScript.t("%.0f%% — high pace") % avg_thr_pct

	var roll_share: float = 50.0
	var pitch_share: float = 50.0
	var roll_bias: float = 0.0
	var pitch_bias: float = 0.0
	var bal_text: String = I18nScript.t("No data")
	if has_right:
		var roll_act: float = roll_abs_sum / right_mass
		var pitch_act: float = pitch_abs_sum / right_mass
		var denom: float = roll_act + pitch_act
		if denom > 0.0001:
			roll_share = snappedf(roll_act / denom * 100.0, 0.1)
			pitch_share = snappedf(100.0 - roll_share, 0.1)
		roll_bias = snappedf((roll_signed_sum / right_mass) * 100.0, 0.1)
		pitch_bias = snappedf((pitch_signed_sum / right_mass) * 100.0, 0.1)
		if absf(roll_share - 50.0) <= 8.0:
			bal_text = I18nScript.t("Even balance (%.0f%% roll / %.0f%% pitch)") % [roll_share, pitch_share]
		elif roll_share > 58.0:
			bal_text = I18nScript.t("More roll (%.0f%% / %.0f%%)") % [roll_share, pitch_share]
		else:
			bal_text = I18nScript.t("More pitch (%.0f%% / %.0f%%)") % [roll_share, pitch_share]

	return {
		"has_data": has_left or has_right,
		"has_left_data": has_left,
		"has_right_data": has_right,
		"avg_throttle_pct": avg_thr_pct,
		"throttle_text": thr_text,
		"roll_share_pct": roll_share,
		"pitch_share_pct": pitch_share,
		"roll_bias_pct": roll_bias,
		"pitch_bias_pct": pitch_bias,
		"balance_text": bal_text,
	}
