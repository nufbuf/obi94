class_name PlayerStatsStore extends RefCounted
const I18nScript = preload("res://scripts/core/i18n.gd")

## Локальное хранилище статистики игрока с криптографической подписью AuthorCrypto.

const AuthorCrypto := preload("res://scripts/maps/author_crypto.gd")

const DEFAULT_PATH := "user://player_stats.obistat"
const BACKUP_SUFFIX := ".bak"
const FORMAT_VERSION := 1
const MAX_MATCHES := 300
const STICK_GRID := 64
const STICK_CELLS := 4096
## 4096 клеток (число проходов) + последний элемент = число реальных тиков (для времени налёта)
const STICK_BINS := 4097
const STICK_TICKS_IDX := 4096
## Версия метрики стиков: 2 = «число проходов» (старые данные «времени» очищаются при загрузке)
const STICK_METRIC := 2
const LEGACY_STICK_GRID_16 := 16
const LEGACY_STICK_BINS_16 := 256
const LEGACY_STICK_GRID_32 := 32
const LEGACY_STICK_BINS_32 := 1024
const SIGN_KIND := "stats"

const TRUST_VERIFIED := "verified"
const TRUST_UNVERIFIED := "unverified"
const TRUST_FOREIGN := "foreign"

var data: Dictionary = {}
var trust_status: String = TRUST_VERIFIED
var owner_author_id: String = ""

func _init() -> void:
	data = create_empty()

static func create_empty() -> Dictionary:
	return {
		"v": FORMAT_VERSION,
		"stick_metric": STICK_METRIC,
		"aggregates": {},
		"matches": [],
		"stick_days": {},
		"stick_all_time": {},
		"stick_free_days": {},
		"stick_free_all_time": {},
		"stick_maps": {},
	}

static func _empty_bins_array() -> Array:
	var arr: Array = []
	arr.resize(STICK_BINS)
	arr.fill(0)
	return arr

static func _ensure_upgraded_bins(arr: Array) -> Array:
	if arr.size() == STICK_BINS:
		return arr
	var out: Array = _empty_bins_array()
	_add_bins_in_place(out, arr)
	return out

static func _upsample_bins_in_place(dst: Array, src: Variant, src_grid: int) -> void:
	var scale: int = STICK_GRID / src_grid
	var sub_count: int = scale * scale
	for oy in range(src_grid):
		for ox in range(src_grid):
			var v: int = int(src[oy * src_grid + ox])
			if v <= 0:
				continue
			var q: int = v / sub_count
			var rem: int = v % sub_count
			var base_y: int = oy * scale
			var base_x: int = ox * scale
			var k: int = 0
			for sy in range(scale):
				var row_off: int = (base_y + sy) * STICK_GRID + base_x
				for sx in range(scale):
					var add_v: int = q + (1 if k < rem else 0)
					if add_v > 0:
						dst[row_off + sx] = int(dst[row_off + sx]) + add_v
					k += 1

static func _add_bins_in_place(dst: Array, src: Variant) -> void:
	if dst.size() != STICK_BINS:
		return
	if not (src is PackedInt32Array or src is Array):
		return
	var sz: int = src.size()
	if sz == LEGACY_STICK_BINS_16:
		_upsample_bins_in_place(dst, src, LEGACY_STICK_GRID_16)
		return
	if sz == LEGACY_STICK_BINS_32:
		_upsample_bins_in_place(dst, src, LEGACY_STICK_GRID_32)
		return
	var n: int = mini(sz, STICK_BINS)
	for i in range(n):
		dst[i] = int(dst[i]) + int(src[i])

static func _make_agg_bucket() -> Dictionary:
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

static func make_agg_key(input_mode: String, net_mode: String, play_mode: String, map_id: String) -> String:
	return "%s|%s|%s|%s" % [input_mode, net_mode, play_mode, map_id]

static func date_string_from_unix(unix_ts: int) -> String:
	var d: Dictionary = Time.get_date_dict_from_unix_time(unix_ts)
	return "%04d-%02d-%02d" % [int(d.get("year", 1970)), int(d.get("month", 1)), int(d.get("day", 1))]

## Записывает итоги завершённого (или прерванного) матча и телеметрию стиков.
func record_match(rec: Dictionary, left_bins: PackedInt32Array = PackedInt32Array(), right_bins: PackedInt32Array = PackedInt32Array()) -> void:
	if data.is_empty():
		data = create_empty()
	var ts: int = int(rec.get("ts", Time.get_unix_time_from_system()))
	var day: String = str(rec.get("day", date_string_from_unix(ts)))
	var input_mode: String = str(rec.get("input", "pad"))
	var net_mode: String = str(rec.get("net", "mp"))
	var play_mode: String = str(rec.get("play_mode", "football"))
	var map_id: String = str(rec.get("map_id", "unknown"))
	var outcome: String = str(rec.get("win", "draw"))
	var finished: bool = bool(rec.get("finished", false))
	var dur: float = maxf(0.0, float(rec.get("dur", 0.0)))
	var air_time: float = maxf(0.0, float(rec.get("air_time", 0.0)))
	var goals: int = maxi(0, int(rec.get("goals", 0)))
	var assists: int = maxi(0, int(rec.get("assists", 0)))
	var possessions: int = maxi(0, int(rec.get("possessions", 0)))
	var possession_time: float = maxf(0.0, float(rec.get("possession_time", 0.0)))
	var possession_goals: int = maxi(0, int(rec.get("possession_goals", 0)))
	var hunter_score: int = maxi(0, int(rec.get("duel_hunter_score", 0)))
	var hunter_rounds: int = maxi(0, int(rec.get("duel_hunter_rounds", 0)))
	var victim_score: int = maxi(0, int(rec.get("duel_victim_score", 0)))
	var victim_rounds: int = maxi(0, int(rec.get("duel_victim_rounds", 0)))
	var close_sec: float = maxf(0.0, float(rec.get("duel_close_sec", 0.0)))
	var crashes: int = maxi(0, int(rec.get("crashes", 0)))
	var is_clutch: bool = bool(rec.get("clutch", false))
	var freeze_freezes: int = maxi(0, int(rec.get("freeze_freezes", 0)))
	var freeze_unfreezes: int = maxi(0, int(rec.get("freeze_unfreezes", 0)))
	var freeze_times_frozen: int = maxi(0, int(rec.get("freeze_times_frozen", 0)))
	var freeze_rounds_played: int = maxi(0, int(rec.get("freeze_rounds_played", 0)))
	var freeze_rounds_won: int = maxi(0, int(rec.get("freeze_rounds_won", 0)))
	var freeze_hunter_sec: float = maxf(0.0, float(rec.get("freeze_hunter_sec", 0.0)))

	# 1. Агрегаты за всё время
	var aggs: Dictionary = data.get("aggregates", {})
	var key: String = make_agg_key(input_mode, net_mode, play_mode, map_id)
	var b: Dictionary = aggs.get(key, _make_agg_bucket())
	b["matches_started"] = int(b.get("matches_started", 0)) + 1
	if finished:
		b["matches_finished"] = int(b.get("matches_finished", 0)) + 1
	if outcome == "win":
		b["wins"] = int(b.get("wins", 0)) + 1
	elif outcome == "loss":
		b["losses"] = int(b.get("losses", 0)) + 1
	else:
		b["draws"] = int(b.get("draws", 0)) + 1
	b["total_duration_sec"] = float(b.get("total_duration_sec", 0.0)) + dur
	b["air_time_sec"] = float(b.get("air_time_sec", 0.0)) + air_time
	b["goals"] = int(b.get("goals", 0)) + goals
	b["assists"] = int(b.get("assists", 0)) + assists
	b["possessions"] = int(b.get("possessions", 0)) + possessions
	b["possession_time_sec"] = float(b.get("possession_time_sec", 0.0)) + possession_time
	b["possession_goals"] = int(b.get("possession_goals", 0)) + possession_goals
	b["duel_hunter_score"] = int(b.get("duel_hunter_score", 0)) + hunter_score
	b["duel_hunter_rounds"] = int(b.get("duel_hunter_rounds", 0)) + hunter_rounds
	b["duel_victim_score"] = int(b.get("duel_victim_score", 0)) + victim_score
	b["duel_victim_rounds"] = int(b.get("duel_victim_rounds", 0)) + victim_rounds
	b["duel_close_sec"] = float(b.get("duel_close_sec", 0.0)) + close_sec
	b["crashes"] = int(b.get("crashes", 0)) + crashes
	b["freeze_freezes"] = int(b.get("freeze_freezes", 0)) + freeze_freezes
	b["freeze_unfreezes"] = int(b.get("freeze_unfreezes", 0)) + freeze_unfreezes
	b["freeze_times_frozen"] = int(b.get("freeze_times_frozen", 0)) + freeze_times_frozen
	b["freeze_rounds_played"] = int(b.get("freeze_rounds_played", 0)) + freeze_rounds_played
	b["freeze_rounds_won"] = int(b.get("freeze_rounds_won", 0)) + freeze_rounds_won
	b["freeze_hunter_sec"] = float(b.get("freeze_hunter_sec", 0.0)) + freeze_hunter_sec
	if is_clutch and finished:
		b["clutch_played"] = int(b.get("clutch_played", 0)) + 1
		if outcome == "win":
			b["clutch_wins"] = int(b.get("clutch_wins", 0)) + 1
	aggs[key] = b
	data["aggregates"] = aggs

	# 2. Кольцевой буфер последних матчей
	var matches: Array = data.get("matches", [])
	matches.append({
		"ts": ts,
		"day": day,
		"input": input_mode,
		"net": net_mode,
		"play_mode": play_mode,
		"format": str(rec.get("format", play_mode)),
		"map_id": map_id,
		"win": outcome,
		"finished": finished,
		"score_text": str(rec.get("score_text", "")),
		"dur": dur,
		"air_time": air_time,
		"goals": goals,
		"assists": assists,
		"possessions": possessions,
		"possession_time": possession_time,
		"possession_goals": possession_goals,
		"duel_hunter_score": hunter_score,
		"duel_hunter_rounds": hunter_rounds,
		"duel_victim_score": victim_score,
		"duel_victim_rounds": victim_rounds,
		"duel_close_sec": close_sec,
		"crashes": crashes,
		"clutch": is_clutch,
		"freeze_freezes": freeze_freezes,
		"freeze_unfreezes": freeze_unfreezes,
		"freeze_times_frozen": freeze_times_frozen,
		"freeze_rounds_played": freeze_rounds_played,
		"freeze_rounds_won": freeze_rounds_won,
		"freeze_hunter_sec": freeze_hunter_sec,
	})
	while matches.size() > MAX_MATCHES:
		matches.pop_front()
	data["matches"] = matches

	# 3. Тепловая карта стиков (дневные бакеты + всё время)
	_append_stick_bins("stick_days", "stick_all_time", day, input_mode, left_bins, right_bins)

## Записывает нематчевые (свободный полёт, разминка, тест карты) сэмплы стиков без создания записи матча.
func record_free_stick_samples(day: String, input_mode: String, left_bins: PackedInt32Array, right_bins: PackedInt32Array) -> void:
	if data.is_empty():
		data = create_empty()
	_append_stick_bins("stick_free_days", "stick_free_all_time", day, input_mode, left_bins, right_bins)

func _append_stick_bins(days_field: String, all_field: String, day: String, input_mode: String, left_bins: PackedInt32Array, right_bins: PackedInt32Array) -> void:
	if left_bins.size() != STICK_BINS and right_bins.size() != STICK_BINS:
		return
	var day_key: String = "%s|%s" % [day, input_mode]
	var stick_days: Dictionary = data.get(days_field, {})
	var d_entry: Dictionary = stick_days.get(day_key, {"left": _empty_bins_array(), "right": _empty_bins_array()})
	d_entry["left"] = _ensure_upgraded_bins(d_entry.get("left", []))
	d_entry["right"] = _ensure_upgraded_bins(d_entry.get("right", []))
	_add_bins_in_place(d_entry["left"], left_bins)
	_add_bins_in_place(d_entry["right"], right_bins)
	stick_days[day_key] = d_entry
	data[days_field] = stick_days

	var all_time: Dictionary = data.get(all_field, {})
	var a_entry: Dictionary = all_time.get(input_mode, {"left": _empty_bins_array(), "right": _empty_bins_array()})
	a_entry["left"] = _ensure_upgraded_bins(a_entry.get("left", []))
	a_entry["right"] = _ensure_upgraded_bins(a_entry.get("right", []))
	_add_bins_in_place(a_entry["left"], left_bins)
	_add_bins_in_place(a_entry["right"], right_bins)
	all_time[input_mode] = a_entry
	data[all_field] = all_time

## Записывает сэмплы стиков в привязке к конкретной карте (уникальному коду/ключу) за всё время.
func record_map_stick_samples(map_key: String, map_code: String, map_name: String, input_mode: String, left_bins: PackedInt32Array, right_bins: PackedInt32Array) -> void:
	if map_key.is_empty():
		return
	if left_bins.size() != STICK_BINS and right_bins.size() != STICK_BINS:
		return
	if data.is_empty():
		data = create_empty()
	var added_samples: int = 0
	if left_bins.size() == STICK_BINS:
		added_samples = left_bins[STICK_TICKS_IDX]
	if added_samples <= 0 and right_bins.size() == STICK_BINS:
		added_samples = right_bins[STICK_TICKS_IDX]
	if added_samples <= 0:
		return
	var stick_maps: Dictionary = data.get("stick_maps", {})
	var k: String = "%s|%s" % [map_key, input_mode]
	var entry: Dictionary = stick_maps.get(k, {
		"map_key": map_key,
		"code": map_code,
		"name": map_name,
		"input": input_mode,
		"samples": 0,
		"left": _empty_bins_array(),
		"right": _empty_bins_array(),
	})
	if not map_code.is_empty():
		entry["code"] = map_code
	if not map_name.is_empty():
		entry["name"] = map_name
	entry["samples"] = int(entry.get("samples", 0)) + added_samples
	entry["left"] = _ensure_upgraded_bins(entry.get("left", []))
	entry["right"] = _ensure_upgraded_bins(entry.get("right", []))
	_add_bins_in_place(entry["left"], left_bins)
	_add_bins_in_place(entry["right"], right_bins)
	stick_maps[k] = entry
	data["stick_maps"] = stick_maps

## Возвращает список карт с накопленной телеметрией стиков, отсортированный по убыванию налёта.
func get_stick_maps_list(input_mode: String = "pad") -> Array:
	var out: Array = []
	var stick_maps: Dictionary = data.get("stick_maps", {})
	for k in stick_maps.keys():
		var e = stick_maps[k]
		if not (e is Dictionary):
			continue
		if str(e.get("input", "")) != input_mode:
			continue
		out.append({
			"map_key": str(e.get("map_key", "")),
			"code": str(e.get("code", "")),
			"name": str(e.get("name", "")),
			"samples": int(e.get("samples", 0)),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("samples", 0)) > int(b.get("samples", 0))
	)
	return out

## Возвращает тепловую карту стиков за всё время полётов на конкретной карте.
func get_map_stick_heatmap(map_key: String, input_mode: String, pending_left: PackedInt32Array = PackedInt32Array(), pending_right: PackedInt32Array = PackedInt32Array()) -> Dictionary:
	var left_out: Array = _empty_bins_array()
	var right_out: Array = _empty_bins_array()
	var stick_maps: Dictionary = data.get("stick_maps", {})
	var k: String = "%s|%s" % [map_key, input_mode]
	var entry: Dictionary = stick_maps.get(k, {})
	_add_bins_in_place(left_out, entry.get("left", []))
	_add_bins_in_place(right_out, entry.get("right", []))
	_add_bins_in_place(left_out, pending_left)
	_add_bins_in_place(right_out, pending_right)
	var total: int = int(entry.get("samples", 0))
	if pending_left.size() == STICK_BINS:
		total += pending_left[STICK_TICKS_IDX]
	return {
		"left": left_out,
		"right": right_out,
		"samples": total,
		"code": str(entry.get("code", "")),
		"name": str(entry.get("name", "")),
	}

## Возвращает число реальных тиков (последний элемент массива) для сетки нового формата.
static func _sum_bins_count(arr: Variant) -> int:
	if not (arr is Array or arr is PackedInt32Array):
		return 0
	if arr.size() == STICK_BINS:
		return int(arr[STICK_TICKS_IDX])
	var s: int = 0
	for v in arr:
		s += int(v)
	return s

static func _resolve_input_modes(input_mode: String) -> Array[String]:
	if input_mode == "pad" or input_mode == "kbm":
		return [input_mode]
	return ["pad", "kbm"]

## Возвращает список дней (от новых к старым), в которых есть сэмплы стиков для input_mode.
func get_stick_days_list(input_mode: String = "pad") -> Array:
	var by_day: Dictionary = {}
	for field in ["stick_days", "stick_free_days"]:
		var d_dict: Dictionary = data.get(field, {})
		for k in d_dict.keys():
			var parts: PackedStringArray = str(k).split("|")
			if parts.size() != 2 or parts[1] != input_mode:
				continue
			var day_str: String = parts[0]
			var entry = d_dict[k]
			if not (entry is Dictionary):
				continue
			var cnt: int = _sum_bins_count(entry.get("left", []))
			if cnt <= 0:
				cnt = _sum_bins_count(entry.get("right", []))
			if cnt > 0:
				by_day[day_str] = int(by_day.get(day_str, 0)) + cnt
	var days: Array = []
	for d_str in by_day.keys():
		days.append({"day": str(d_str), "samples": int(by_day[d_str])})
	days.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("day", "")) > str(b.get("day", ""))
	)
	return days

func _recompute_stick_all_time(days_field: String, all_field: String, modes: Array[String]) -> void:
	var stick_days: Dictionary = data.get(days_field, {})
	var all_time: Dictionary = data.get(all_field, {})
	for mode in modes:
		var suffix: String = "|" + mode
		var left_sum: Array = _empty_bins_array()
		var right_sum: Array = _empty_bins_array()
		var found: bool = false
		for k in stick_days.keys():
			if str(k).ends_with(suffix):
				var entry = stick_days[k]
				if entry is Dictionary:
					_add_bins_in_place(left_sum, entry.get("left", []))
					_add_bins_in_place(right_sum, entry.get("right", []))
					found = true
		if found:
			all_time[mode] = {"left": left_sum, "right": right_sum}
		else:
			all_time.erase(mode)
	data[all_field] = all_time

func _delete_days_keys(days_to_del: Array[String], modes: Array[String], source: String) -> int:
	var removed: int = 0
	var do_matches: bool = (source == "all" or source == "matches")
	var do_free: bool = (source == "all" or source == "free")
	if do_matches:
		var sd: Dictionary = data.get("stick_days", {})
		var touched: bool = false
		for d in days_to_del:
			for m in modes:
				var k: String = "%s|%s" % [d, m]
				if sd.has(k):
					sd.erase(k)
					removed += 1
					touched = true
		if touched:
			data["stick_days"] = sd
			_recompute_stick_all_time("stick_days", "stick_all_time", modes)
	if do_free:
		var sfd: Dictionary = data.get("stick_free_days", {})
		var touched_f: bool = false
		for d in days_to_del:
			for m in modes:
				var k: String = "%s|%s" % [d, m]
				if sfd.has(k):
					sfd.erase(k)
					removed += 1
					touched_f = true
		if touched_f:
			data["stick_free_days"] = sfd
			_recompute_stick_all_time("stick_free_days", "stick_free_all_time", modes)
	return removed

## Удаляет данные стиков за конкретный день (YYYY-MM-DD) и пересчитывает *_all_time.
func delete_stick_day(day: String, input_mode: String = "", source: String = "all") -> int:
	if day.is_empty():
		return 0
	return _delete_days_keys([day], _resolve_input_modes(input_mode), source)

## Удаляет данные стиков за последние N дней (включая сегодня) и пересчитывает *_all_time.
func delete_stick_recent_days(days_back: int, input_mode: String = "", source: String = "all", now_unix: int = 0) -> int:
	if days_back <= 0:
		return 0
	var ref_unix: int = now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var days_arr: Array[String] = []
	for i in range(days_back):
		days_arr.append(date_string_from_unix(ref_unix - i * 86400))
	return _delete_days_keys(days_arr, _resolve_input_modes(input_mode), source)

## Полностью очищает данные стиков (дни, всё время и, при include_maps, карты) для выбранного устройства.
func clear_all_stick_data(input_mode: String = "", source: String = "all", include_maps: bool = true) -> int:
	var modes: Array[String] = _resolve_input_modes(input_mode)
	var removed: int = 0
	var do_matches: bool = (source == "all" or source == "matches")
	var do_free: bool = (source == "all" or source == "free")
	if do_matches:
		var sd: Dictionary = data.get("stick_days", {})
		for k in sd.keys().duplicate():
			for m in modes:
				if str(k).ends_with("|" + m):
					sd.erase(k)
					removed += 1
					break
		data["stick_days"] = sd
		var sat: Dictionary = data.get("stick_all_time", {})
		for m in modes:
			if sat.has(m):
				sat.erase(m)
				removed += 1
		data["stick_all_time"] = sat
	if do_free:
		var sfd: Dictionary = data.get("stick_free_days", {})
		for k in sfd.keys().duplicate():
			for m in modes:
				if str(k).ends_with("|" + m):
					sfd.erase(k)
					removed += 1
					break
		data["stick_free_days"] = sfd
		var sfat: Dictionary = data.get("stick_free_all_time", {})
		for m in modes:
			if sfat.has(m):
				sfat.erase(m)
				removed += 1
		data["stick_free_all_time"] = sfat
	if include_maps:
		var sm: Dictionary = data.get("stick_maps", {})
		for k in sm.keys().duplicate():
			for m in modes:
				if str(k).ends_with("|" + m):
					sm.erase(k)
					removed += 1
					break
		data["stick_maps"] = sm
	return removed

## Удаляет данные стиков для конкретной карты.
func delete_map_stick_data(map_key: String, input_mode: String = "") -> int:
	if map_key.is_empty():
		return 0
	var sm: Dictionary = data.get("stick_maps", {})
	var removed: int = 0
	for m in _resolve_input_modes(input_mode):
		var k: String = "%s|%s" % [map_key, m]
		if sm.has(k):
			sm.erase(k)
			removed += 1
	if removed > 0:
		data["stick_maps"] = sm
	return removed

## Возвращает суммарную тепловую карту стиков за период:
## days_back < 0 -> всё время; days_back == 0 -> текущая сессия; days_back > 0 -> за последние N дней.
## source: "all" (матчи + свободные полёты), "matches" (только матчи), "free" (только вне матчей).
func get_stick_heatmap(input_mode: String, days_back: int = -1, session_left: PackedInt32Array = PackedInt32Array(), session_right: PackedInt32Array = PackedInt32Array(), now_unix: int = 0, source: String = "all") -> Dictionary:
	var left_out: Array = _empty_bins_array()
	var right_out: Array = _empty_bins_array()
	if days_back == 0:
		_add_bins_in_place(left_out, session_left)
		_add_bins_in_place(right_out, session_right)
		return {"left": left_out, "right": right_out}
	var include_matches: bool = (source == "all" or source == "matches")
	var include_free: bool = (source == "all" or source == "free")
	if days_back < 0:
		if include_matches:
			var all_time: Dictionary = data.get("stick_all_time", {})
			var entry: Dictionary = all_time.get(input_mode, {})
			_add_bins_in_place(left_out, entry.get("left", []))
			_add_bins_in_place(right_out, entry.get("right", []))
		if include_free:
			var free_all: Dictionary = data.get("stick_free_all_time", {})
			var free_entry: Dictionary = free_all.get(input_mode, {})
			_add_bins_in_place(left_out, free_entry.get("left", []))
			_add_bins_in_place(right_out, free_entry.get("right", []))
		return {"left": left_out, "right": right_out}

	var ref_unix: int = now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var stick_days: Dictionary = data.get("stick_days", {})
	var free_days: Dictionary = data.get("stick_free_days", {})
	for i in range(days_back):
		var d_str: String = date_string_from_unix(ref_unix - i * 86400)
		var day_key: String = "%s|%s" % [d_str, input_mode]
		if include_matches and stick_days.has(day_key):
			var entry: Dictionary = stick_days[day_key]
			_add_bins_in_place(left_out, entry.get("left", []))
			_add_bins_in_place(right_out, entry.get("right", []))
		if include_free and free_days.has(day_key):
			var free_entry: Dictionary = free_days[day_key]
			_add_bins_in_place(left_out, free_entry.get("left", []))
			_add_bins_in_place(right_out, free_entry.get("right", []))
	return {"left": left_out, "right": right_out}

static func _hash_bytes_hex(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

static func _ensure_parent_dir(file_path: String) -> void:
	var dir_path: String = file_path.get_base_dir()
	if dir_path != "" and dir_path != "user://" and dir_path != "res://":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))

## Сохраняет профиль в подписанный файл и обновляет .bak (если текущий файл валиден).
func save_signed(path: String = DEFAULT_PATH, priv_path: String = AuthorCrypto.DEFAULT_PRIV_PATH) -> Dictionary:
	var priv_key: CryptoKey = AuthorCrypto.get_or_create_key(priv_path)
	if priv_key == null:
		return {"ok": false, "err": I18nScript.t("Failed to get AuthorCrypto key")}
	var pub_pem: String = AuthorCrypto.export_public_pem(priv_key)
	var my_id: String = AuthorCrypto.author_id_from_pub(pub_pem)
	if my_id.is_empty():
		return {"ok": false, "err": I18nScript.t("Empty author_id")}

	var json_str: String = JSON.stringify(data)
	var raw_bytes: PackedByteArray = json_str.to_utf8_buffer()
	var comp_bytes: PackedByteArray = raw_bytes.compress(FileAccess.COMPRESSION_ZSTD)
	var payload_b64: String = Marshalls.raw_to_base64(comp_bytes)
	var payload_sha: String = _hash_bytes_hex(comp_bytes)
	var sig_b64: String = AuthorCrypto.sign_content(SIGN_KIND, payload_sha, priv_key)
	if sig_b64.is_empty():
		return {"ok": false, "err": I18nScript.t("Failed to sign profile")}

	var envelope := {
		"v": FORMAT_VERSION,
		"author_id": my_id,
		"pub_key": pub_pem,
		"raw_size": raw_bytes.size(),
		"payload": payload_b64,
		"sig": sig_b64,
	}

	_ensure_parent_dir(path)
	# Перед перезаписью сохраняем .bak, только если существующий файл был валиден
	if FileAccess.file_exists(path):
		var prev_check: Dictionary = _read_and_verify(path, my_id)
		if bool(prev_check.get("sig_ok", false)):
			var prev_bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
			var bak_f := FileAccess.open(path + BACKUP_SUFFIX, FileAccess.WRITE)
			if bak_f != null:
				bak_f.store_buffer(prev_bytes)
				bak_f.close()

	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "err": I18nScript.t("Failed to open file for writing: %s") % path}
	f.store_string(JSON.stringify(envelope))
	f.close()
	trust_status = TRUST_VERIFIED
	owner_author_id = my_id
	return {"ok": true, "err": "", "author_id": my_id}

static func _read_and_verify(path: String, expected_author_id: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "sig_ok": false, "data": null, "author_id": "", "err": I18nScript.t("File not found")}
	var txt: String = FileAccess.get_file_as_string(path).strip_edges()
	if txt.is_empty():
		return {"exists": false, "sig_ok": false, "data": null, "author_id": "", "err": I18nScript.t("Empty file")}
	var json := JSON.new()
	if json.parse(txt) != OK:
		return {"exists": true, "sig_ok": false, "data": null, "author_id": "", "err": I18nScript.t("Corrupted JSON")}
	var parsed = json.data
	if not (parsed is Dictionary):
		return {"exists": true, "sig_ok": false, "data": null, "author_id": "", "err": I18nScript.t("Corrupted JSON")}
	var env: Dictionary = parsed
	var aid: String = str(env.get("author_id", ""))
	var pub_pem: String = str(env.get("pub_key", ""))
	var payload_b64: String = str(env.get("payload", ""))
	var sig_b64: String = str(env.get("sig", ""))
	var raw_size: int = int(env.get("raw_size", 0))
	if aid.is_empty() or pub_pem.is_empty() or payload_b64.is_empty() or sig_b64.is_empty() or raw_size <= 0:
		return {"exists": true, "sig_ok": false, "data": null, "author_id": aid, "err": I18nScript.t("Incomplete signature envelope")}

	var comp_bytes: PackedByteArray = Marshalls.base64_to_raw(payload_b64)
	if comp_bytes.is_empty():
		return {"exists": true, "sig_ok": false, "data": null, "author_id": aid, "err": I18nScript.t("Empty payload")}

	var derived_id: String = AuthorCrypto.author_id_from_pub(pub_pem)
	var payload_sha: String = _hash_bytes_hex(comp_bytes)
	var sig_ok: bool = (derived_id == aid) and AuthorCrypto.verify_content(SIGN_KIND, payload_sha, sig_b64, pub_pem)

	var raw_bytes: PackedByteArray = comp_bytes.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw_bytes.is_empty():
		return {"exists": true, "sig_ok": false, "data": null, "author_id": aid, "err": I18nScript.t("ZSTD decompression error")}
	var inner = JSON.parse_string(raw_bytes.get_string_from_utf8())
	if not (inner is Dictionary):
		return {"exists": true, "sig_ok": false, "data": null, "author_id": aid, "err": I18nScript.t("Failed to read profile data")}

	var is_mine: bool = expected_author_id.is_empty() or (aid == expected_author_id)
	return {
		"exists": true,
		"sig_ok": sig_ok,
		"is_mine": is_mine,
		"data": inner,
		"author_id": aid,
		"err": "" if sig_ok else I18nScript.t("Invalid signature"),
	}

## Однократная очистка старых данных стиков (метрика «время/масса») при переходе на «число проходов».
## Матчи и агрегаты не затрагиваются.
func _ensure_stick_scale() -> void:
	if int(data.get("stick_metric", 1)) >= STICK_METRIC:
		data["stick_metric"] = STICK_METRIC
		return
	for field in ["stick_days", "stick_all_time", "stick_free_days", "stick_free_all_time", "stick_maps"]:
		data[field] = {}
	data.erase("stick_scale")
	data["stick_metric"] = STICK_METRIC

## Загружает профиль с проверкой подписи и откатом на .bak при порче основного файла.
func load_signed(path: String = DEFAULT_PATH, priv_path: String = AuthorCrypto.DEFAULT_PRIV_PATH) -> Dictionary:
	var my_id: String = AuthorCrypto.get_my_author_id(priv_path)
	var main_res: Dictionary = _read_and_verify(path, my_id)

	if not bool(main_res.get("exists", false)):
		data = create_empty()
		trust_status = TRUST_VERIFIED
		owner_author_id = my_id
		return {"ok": true, "trust": trust_status, "author_id": my_id, "recovered_from_bak": false, "err": ""}

	if bool(main_res.get("sig_ok", false)):
		data = main_res["data"]
		_ensure_stick_scale()
		owner_author_id = str(main_res.get("author_id", ""))
		trust_status = TRUST_VERIFIED if bool(main_res.get("is_mine", true)) else TRUST_FOREIGN
		return {"ok": true, "trust": trust_status, "author_id": owner_author_id, "recovered_from_bak": false, "err": ""}

	# Основной файл повреждён или подделан — пробуем .bak
	var bak_res: Dictionary = _read_and_verify(path + BACKUP_SUFFIX, my_id)
	if bool(bak_res.get("sig_ok", false)):
		data = bak_res["data"]
		_ensure_stick_scale()
		owner_author_id = str(bak_res.get("author_id", ""))
		trust_status = TRUST_VERIFIED if bool(bak_res.get("is_mine", true)) else TRUST_FOREIGN
		return {"ok": true, "trust": trust_status, "author_id": owner_author_id, "recovered_from_bak": true, "err": main_res.get("err", "")}

	# Оба невалидны — не стираем данные, но помечаем UNVERIFIED
	if main_res.get("data") is Dictionary:
		data = main_res["data"]
		owner_author_id = str(main_res.get("author_id", ""))
	else:
		data = create_empty()
		owner_author_id = my_id
	trust_status = TRUST_UNVERIFIED
	return {"ok": false, "trust": TRUST_UNVERIFIED, "author_id": owner_author_id, "recovered_from_bak": false, "err": str(main_res.get("err", I18nScript.t("Signature error")))}
