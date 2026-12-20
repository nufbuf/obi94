class_name DemoFormat extends RefCounted
const I18nScript = preload("res://scripts/core/i18n.gd")

# ==============================================================================
# DemoFormat: Бинарный формат .obidemo (высокопроизводительный, 0 аллокаций)
# ==============================================================================

const MAGIC: String = "OBID"
const VERSION: int = 1
const HEADER_SIZE: int = 24
const MAX_META_SIZE: int = 67108864 # 64 MB (поддержка встроенных пользовательских карт)
const TICKS_PER_CHUNK: int = 3600  # 60 секунд при 60 Гц
const META_INDEX_PATH: String = "user://demos_meta_index.cache"
const META_INDEX_VERSION: int = 2
const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCryptoScript = preload("res://scripts/maps/author_crypto.gd")

static var _meta_index: Dictionary = {}
static var _meta_index_loaded: bool = false
static var _meta_index_dirty: bool = false
static var _stick_heatmap_cache: Dictionary = {}
const MAX_STICK_CACHE_ITEMS: int = 40

# --- Квантование кватерниона в 8 байт ---
static func encode_quat(arr: PackedByteArray, offset: int, q: Quaternion) -> void:
	arr.encode_s16(offset + 0, clampi(roundi(q.x * 32767.0), -32767, 32767))
	arr.encode_s16(offset + 2, clampi(roundi(q.y * 32767.0), -32767, 32767))
	arr.encode_s16(offset + 4, clampi(roundi(q.z * 32767.0), -32767, 32767))
	arr.encode_s16(offset + 6, clampi(roundi(q.w * 32767.0), -32767, 32767))

static func decode_quat(arr: PackedByteArray, offset: int) -> Quaternion:
	var q := Quaternion(
		float(arr.decode_s16(offset + 0)) / 32767.0,
		float(arr.decode_s16(offset + 2)) / 32767.0,
		float(arr.decode_s16(offset + 4)) / 32767.0,
		float(arr.decode_s16(offset + 6)) / 32767.0
	)
	var len_sq := q.length_squared()
	return q.normalized() if len_sq > 0.0001 else Quaternion.IDENTITY

# --- Квантование стиков Vector4 в 4 байта ---
static func encode_sticks(arr: PackedByteArray, offset: int, st: Vector4) -> void:
	arr.encode_s8(offset + 0, clampi(roundi(st.x * 127.0), -127, 127))
	arr.encode_s8(offset + 1, clampi(roundi(st.y * 127.0), -127, 127))
	arr.encode_s8(offset + 2, clampi(roundi(st.z * 127.0), -127, 127))
	arr.encode_s8(offset + 3, clampi(roundi(st.w * 127.0), -127, 127))

static func decode_sticks(arr: PackedByteArray, offset: int) -> Vector4:
	return Vector4(
		float(arr.decode_s8(offset + 0)) / 127.0,
		float(arr.decode_s8(offset + 1)) / 127.0,
		float(arr.decode_s8(offset + 2)) / 127.0,
		float(arr.decode_s8(offset + 3)) / 127.0
	)

static func _find_local_map_entry(map_path: String, map_name: String) -> Dictionary:
	var clean_path: String = map_path.strip_edges()
	var clean_name: String = map_name.strip_edges()
	var fname: String = clean_path.get_file()
	var maps_list := CustomMapIOScript.list_maps()
	if not clean_path.is_empty():
		for cm in maps_list:
			var cmp: String = str(cm.get("path", ""))
			if cmp == clean_path or (not fname.is_empty() and cmp.get_file() == fname):
				return cm
	if not clean_name.is_empty():
		for cm in maps_list:
			if str(cm.get("name", "")).strip_edges() == clean_name:
				return cm
	return {}

## Дополняет метаданные повтора кодом карты, кодом автора карты и кодами игроков для старых записей.
static func enrich_demo_metadata(meta: Dictionary, _file_path: String = "") -> bool:
	if meta.is_empty():
		return false
	var changed: bool = false
	var m_code: String = str(meta.get("map_code", "")).strip_edges()
	var m_aid: String = str(meta.get("map_author_id", "")).strip_edges()
	if m_code.is_empty() or m_aid.is_empty():
		var mp: String = str(meta.get("map_path", ""))
		var mn: String = str(meta.get("map_name", ""))
		if CustomMapIOScript.is_builtin_map_ref(mp, meta):
			if m_code.is_empty():
				meta["map_code"] = CustomMapIOScript.BUILTIN_MAP_CODE
				changed = true
			if m_aid.is_empty():
				meta["map_author_id"] = CustomMapIOScript.BUILTIN_AUTHOR_ID
				changed = true
		else:
			var map_d: Dictionary = {}
			var local_entry: Dictionary = _find_local_map_entry(mp, mn)
			if not local_entry.is_empty():
				map_d = local_entry
			elif meta.get("custom_map_data") is Dictionary and not (meta["custom_map_data"] as Dictionary).is_empty():
				map_d = meta["custom_map_data"]
			elif meta.get("custom_map_zstd") is PackedByteArray and not (meta["custom_map_zstd"] as PackedByteArray).is_empty():
				var zb: PackedByteArray = meta["custom_map_zstd"]
				var zctx := HashingContext.new()
				zctx.start(HashingContext.HASH_SHA256)
				zctx.update(str(zb.size()).to_utf8_buffer())
				if zb.size() <= 131072:
					zctx.update(zb)
				else:
					zctx.update(zb.slice(0, 65536))
					zctx.update(zb.slice(zb.size() - 65536))
				var zsha := zctx.finish().hex_encode().to_upper()
				map_d = {"content_sha": zsha, "name": mn, "is_custom_map": true}
			elif bool(meta.get("is_custom_map", false)):
				map_d = {"name": mn, "is_custom_map": true}
			var resolved: Dictionary = CustomMapIOScript.resolve_map_codes(mp, mn, map_d)
			var res_code: String = str(resolved.get("map_code", ""))
			var res_aid: String = str(resolved.get("author_id", ""))
			if m_code.is_empty() and not res_code.is_empty():
				meta["map_code"] = res_code
				changed = true
			if m_aid.is_empty() and not res_aid.is_empty():
				meta["map_author_id"] = res_aid
				changed = true

	var r_arr = meta.get("roster", null)
	if r_arr is Array:
		var recorder_pid: int = int(meta.get("recorder_pid", -1))
		var is_net: bool = bool(meta.get("is_network", false))
		var humans_cnt: int = int(meta.get("humans_count", 1))
		for r_it in r_arr:
			if not (r_it is Dictionary):
				continue
			var rd: Dictionary = r_it
			var existing_aid: String = str(rd.get("author_id", "")).strip_edges()
			if existing_aid.is_empty():
				var is_bot: bool = bool(rd.get("is_bot", rd.get("bot", false)))
				var pid: int = int(rd.get("pid", -1))
				if not is_bot and ((recorder_pid >= 0 and pid == recorder_pid) or (not is_net and humans_cnt <= 1)):
					var my_aid: String = AuthorCryptoScript.get_my_author_id()
					if not my_aid.is_empty():
						rd["author_id"] = my_aid
						changed = true
				elif not rd.has("author_id"):
					rd["author_id"] = ""
					changed = true

	var is_net_flag: bool = bool(meta.get("is_network", false))
	if not meta.has("is_serious"):
		meta["is_serious"] = false
		changed = true
	var is_ser_flag: bool = is_net_flag and bool(meta.get("is_serious", false))
	if not is_net_flag and bool(meta.get("is_serious", false)):
		meta["is_serious"] = false
		changed = true
	var nm_val: String = str(meta.get("net_mode", "")).strip_edges()
	if nm_val != "solo" and nm_val != "mp_casual" and nm_val != "mp_serious":
		meta["net_mode"] = "solo" if not is_net_flag else ("mp_serious" if is_ser_flag else "mp_casual")
		changed = true
	var rc_val: String = str(meta.get("record_context", "")).strip_edges()
	if rc_val != "match" and rc_val != "workshop_flight" and rc_val != "editor_test":
		meta["record_context"] = "match"
		changed = true

	return changed

static func strip_heavy_metadata(meta: Dictionary) -> Dictionary:
	if meta.has("custom_map_zstd") or meta.has("custom_map_data"):
		var z = meta.get("custom_map_zstd")
		var cd = meta.get("custom_map_data")
		if (z is PackedByteArray and not (z as PackedByteArray).is_empty()) or (cd is Dictionary and not (cd as Dictionary).is_empty()):
			meta["has_embedded_map"] = true
		meta.erase("custom_map_zstd")
		meta.erase("custom_map_data")
	meta.erase("chat_messages")
	return meta

static func ensure_meta_index_loaded() -> void:
	if _meta_index_loaded:
		return
	_meta_index_loaded = true
	if not FileAccess.file_exists(META_INDEX_PATH):
		return
	var f := FileAccess.open(META_INDEX_PATH, FileAccess.READ)
	if f == null:
		return
	var data = f.get_var()
	f.close()
	if data is Dictionary and int(data.get("ver", 0)) == META_INDEX_VERSION and data.get("items") is Dictionary:
		var raw_items: Dictionary = data["items"]
		for k in raw_items:
			var entry = raw_items[k]
			if entry is Dictionary and entry.get("meta") is Dictionary:
				var m: Dictionary = entry["meta"]
				strip_heavy_metadata(m)
				_meta_index[str(k)] = {
					"mtime": int(entry.get("mtime", 0)),
					"size": int(entry.get("size", 0)),
					"meta": m
				}

static func get_cached_demo_metadata(file_path: String, mtime: int, fsize: int = -1) -> Dictionary:
	ensure_meta_index_loaded()
	if mtime <= 0 or not _meta_index.has(file_path):
		return {}
	var entry = _meta_index[file_path]
	if not (entry is Dictionary):
		return {}
	if int(entry.get("mtime", -1)) != mtime:
		return {}
	if fsize >= 0 and int(entry.get("size", -1)) != fsize:
		return {}
	var m = entry.get("meta")
	if not (m is Dictionary):
		return {}
	var md: Dictionary = m
	md["file_path"] = file_path
	if enrich_demo_metadata(md, file_path):
		entry["meta"] = md
		_meta_index_dirty = true
	return md

static func put_cached_demo_metadata(file_path: String, mtime: int, fsize: int, meta: Dictionary) -> void:
	if file_path.is_empty() or meta.is_empty() or mtime <= 0:
		return
	ensure_meta_index_loaded()
	var copy := meta.duplicate(false)
	enrich_demo_metadata(copy, file_path)
	strip_heavy_metadata(copy)
	copy["file_path"] = file_path
	copy["file_size"] = fsize
	_meta_index[file_path] = {"mtime": mtime, "size": fsize, "meta": copy}
	_meta_index_dirty = true

static func remove_cached_demo_metadata(file_path: String) -> void:
	ensure_meta_index_loaded()
	if _meta_index.erase(file_path):
		_meta_index_dirty = true

static func flush_meta_index(valid_dir: String = "", valid_paths: Dictionary = {}) -> void:
	ensure_meta_index_loaded()
	if not valid_dir.is_empty():
		var prefix := valid_dir
		if not prefix.ends_with("/"):
			prefix += "/"
		var to_erase: Array[String] = []
		for k in _meta_index:
			var ks := str(k)
			if ks.begins_with(prefix) and not valid_paths.has(ks):
				to_erase.append(ks)
		for k in to_erase:
			_meta_index.erase(k)
			_meta_index_dirty = true
	if not _meta_index_dirty:
		return
	var f := FileAccess.open(META_INDEX_PATH, FileAccess.WRITE)
	if f != null:
		f.store_var({"ver": META_INDEX_VERSION, "items": _meta_index})
		f.close()
		_meta_index_dirty = false

# --- Быстрое чтение только встроенной карты из метаданных демки (без тиков) ---
static func read_demo_embedded_map(file_path: String) -> Dictionary:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return {}
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return {}
	var flen: int = f.get_length()
	if flen < HEADER_SIZE:
		f.close()
		return {}
	var header := f.get_buffer(HEADER_SIZE)
	if header.slice(0, 4) != MAGIC.to_ascii_buffer():
		f.close()
		return {}
	var ver: int = header.decode_u16(4)
	if ver != VERSION:
		f.close()
		return {}
	var meta_len: int = header.decode_u32(8)
	if meta_len <= 0 or meta_len > MAX_META_SIZE:
		f.close()
		return {}
	var meta_bytes := f.get_buffer(meta_len)
	f.close()
	var meta = bytes_to_var(meta_bytes)
	if not (meta is Dictionary):
		return {}
	var d_meta: Dictionary = meta
	var cd = d_meta.get("custom_map_data")
	if cd is Dictionary and not (cd as Dictionary).is_empty():
		return cd
	var z = d_meta.get("custom_map_zstd")
	if z is PackedByteArray and not (z as PackedByteArray).is_empty():
		var raw_sz: int = int(d_meta.get("custom_map_raw_size", 0))
		if raw_sz > 0 and raw_sz <= MAX_META_SIZE:
			var raw_b: PackedByteArray = (z as PackedByteArray).decompress(raw_sz, FileAccess.COMPRESSION_ZSTD)
			if raw_b.size() == raw_sz:
				var parsed = bytes_to_var(raw_b)
				if parsed is Dictionary:
					return parsed
	return {}

# --- БЫСТРОЕ чтение только метаданных файла (для списка демок в меню) ---
static func read_demo_metadata(file_path: String) -> Dictionary:
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return {}
	var flen: int = f.get_length()
	if flen < HEADER_SIZE:
		f.close()
		return {}
	var header := f.get_buffer(HEADER_SIZE)
	if header.slice(0, 4) != MAGIC.to_ascii_buffer():
		f.close()
		return {}
	var ver: int = header.decode_u16(4)
	if ver != VERSION:
		f.close()
		return {}
	var meta_len: int = header.decode_u32(8)
	var total_ticks: int = header.decode_u32(20)
	if meta_len <= 0 or meta_len > MAX_META_SIZE:
		f.close()
		return {}
	var meta_bytes := f.get_buffer(meta_len)
	f.close()
	var meta = bytes_to_var(meta_bytes)
	if meta is Dictionary:
		meta["file_path"] = file_path
		meta["file_size"] = flen
		meta["total_ticks"] = total_ticks
		enrich_demo_metadata(meta, file_path)
		return strip_heavy_metadata(meta)
	return {}

# --- Полное чтение демки (метаданные + все распакованные тики) ---
static func read_full_demo(file_path: String) -> Dictionary:
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return {"ok": false, "err": I18nScript.t("Failed to open file")}
	var flen := f.get_length()
	if flen < HEADER_SIZE:
		f.close()
		return {"ok": false, "err": I18nScript.t("Corrupted file (too short)")}
	var header := f.get_buffer(HEADER_SIZE)
	if header.slice(0, 4) != MAGIC.to_ascii_buffer():
		f.close()
		return {"ok": false, "err": I18nScript.t("Not an OBI replay file")}
	var ver: int = header.decode_u16(4)
	if ver != VERSION:
		f.close()
		return {"ok": false, "err": I18nScript.t("Unsupported replay version: %d") % ver}

	var meta_len: int = header.decode_u32(8)
	var chunks_count: int = header.decode_u32(16)
	var total_ticks: int = header.decode_u32(20)

	if meta_len <= 0 or meta_len > MAX_META_SIZE:
		f.close()
		return {"ok": false, "err": I18nScript.t("Corrupted metadata header")}

	var meta_bytes := f.get_buffer(meta_len)
	var meta = bytes_to_var(meta_bytes)
	if not (meta is Dictionary):
		f.close()
		return {"ok": false, "err": I18nScript.t("Failed to read metadata")}

	var ticks: Array = []
	var tick_v2: bool = bool(meta.get("tick_v2", false))
	for c_idx in range(chunks_count):
		if f.get_position() >= flen:
			break
		var c_unpacked_len: int = f.get_32()
		var c_comp_len: int = f.get_32()
		if c_comp_len <= 0 or c_unpacked_len <= 0:
			break
		var comp_bytes := f.get_buffer(c_comp_len)
		if comp_bytes.size() < c_comp_len:
			break
		var raw_bytes := comp_bytes.decompress(c_unpacked_len, FileAccess.COMPRESSION_ZSTD)
		if raw_bytes.size() != c_unpacked_len:
			break
		_unpack_ticks_chunk(raw_bytes, ticks, tick_v2)

	f.close()
	enrich_demo_metadata(meta, file_path)
	return {
		"ok": true,
		"meta": meta,
		"ticks": ticks,
		"total_ticks": ticks.size()
	}

# --- Десериализация тиков из сырого буфера чанка ---
static func _unpack_ticks_chunk(raw: PackedByteArray, out_ticks: Array, tick_v2: bool = false) -> void:
	var offset: int = 0
	var total_len: int = raw.size()
	var min_hdr: int = 40 if tick_v2 else 26
	while offset < total_len:
		if offset + min_hdr > total_len:
			break
		var t: float = raw.decode_float(offset + 0)
		var clock: float = raw.decode_float(offset + 4)
		var phase: int = raw.decode_u8(offset + 8)
		var b_score: int = 0
		var o_score: int = 0
		var bounty: int = 0
		var zone_r: float = 0.0
		var b_pos := Vector3.ZERO
		var b_carrier: int = -1
		var b_state: int = 0

		if tick_v2:
			b_score = raw.decode_s32(offset + 9)
			o_score = raw.decode_s32(offset + 13)
			bounty = raw.decode_s32(offset + 17)
			zone_r = raw.decode_float(offset + 21)
			b_pos = Vector3(
				raw.decode_float(offset + 25),
				raw.decode_float(offset + 29),
				raw.decode_float(offset + 33)
			)
			b_carrier = raw.decode_s16(offset + 37)
			b_state = raw.decode_u8(offset + 39)
			offset += 40
		else:
			b_score = raw.decode_u8(offset + 9)
			o_score = raw.decode_u8(offset + 10)
			b_pos = Vector3(
				raw.decode_float(offset + 11),
				raw.decode_float(offset + 15),
				raw.decode_float(offset + 19)
			)
			b_carrier = raw.decode_s16(offset + 23)
			b_state = raw.decode_u8(offset + 25)
			offset += 26

		# Дроны
		if offset >= total_len:
			break
		var drones_count: int = raw.decode_u8(offset)
		offset += 1

		var drones_list: Array = []
		for _d_i in range(drones_count):
			if offset + 29 > total_len:
				break
			var pid: int = raw.decode_s16(offset + 0)
			var flags: int = raw.decode_u8(offset + 2)
			var hp: int = raw.decode_u8(offset + 3)
			var energy: int = raw.decode_u8(offset + 4)
			var pos := Vector3(
				raw.decode_float(offset + 5),
				raw.decode_float(offset + 9),
				raw.decode_float(offset + 13)
			)
			var rot: Quaternion = decode_quat(raw, offset + 17)
			var st: Vector4 = decode_sticks(raw, offset + 25)
			offset += 29

			drones_list.append({
				"pid": pid,
				"dead": bool(flags & 1),
				"hb": bool(flags & 2),
				"team": "blue" if (flags & 4) else "orange",
				"bot": bool(flags & 8),
				"pass_w": bool(flags & 16),
				"hot": bool(flags & 32),
				"frozen": bool(flags & 64),
				"hp": hp,
				"energy": energy,
				"pos": pos,
				"rot": rot,
				"st": st
			})

		# Двери
		var doors_list: Array = []
		if offset < total_len:
			var doors_cnt: int = raw.decode_u8(offset)
			offset += 1
			for _dr_i in range(doors_cnt):
				if offset + 3 > total_len:
					break
				var dr_idx: int = raw.decode_u8(offset + 0)
				var dr_st: int = raw.decode_u8(offset + 1)
				var dr_pct: float = float(raw.decode_u8(offset + 2)) / 255.0
				offset += 3
				doors_list.append({"idx": dr_idx, "st": dr_st, "p": dr_pct})

		out_ticks.append({
			"t": t,
			"clock": clock,
			"phase": phase,
			"blue": b_score,
			"orange": o_score,
			"bounty": bounty,
			"zone_r": zone_r,
			"ball": b_pos,
			"carrier": b_carrier,
			"b_state": b_state,
			"d": drones_list,
			"doors": doors_list
		})

# --- Сохранение демки в файл ---
static func write_demo_file(file_path: String, meta: Dictionary, comp_chunks: Array, total_ticks: int) -> bool:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return false
	var meta_bytes: PackedByteArray = var_to_bytes(meta)
	var header := PackedByteArray()
	header.resize(HEADER_SIZE)
	var mg: PackedByteArray = MAGIC.to_ascii_buffer()
	for i in range(4):
		header[i] = mg[i]
	header.encode_u16(4, VERSION)
	header.encode_u16(6, 0)
	header.encode_u32(8, meta_bytes.size())
	header.encode_u32(12, 0)
	header.encode_u32(16, comp_chunks.size())
	header.encode_u32(20, total_ticks)

	f.store_buffer(header)
	f.store_buffer(meta_bytes)

	for c in comp_chunks:
		var raw_sz: int = c.get("raw_size", 0)
		var c_bytes: PackedByteArray = c.get("bytes", PackedByteArray())
		f.store_32(raw_sz)
		f.store_32(c_bytes.size())
		f.store_buffer(c_bytes)

	f.close()
	return true

## Возвращает отсортированный список метаданных доступных повторов .obidemo через общий дисковый кэш.
static func list_demos_metadata(demos_dir: String, max_count: int = 500, max_bytes: int = 50 * 1024 * 1024) -> Array:
	var out: Array = []
	if demos_dir.is_empty():
		return out
	var dir := DirAccess.open(demos_dir)
	if dir == null:
		return out
	ensure_meta_index_loaded()
	var valid_paths: Dictionary = {}
	var files: Array[String] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".obidemo"):
			var fp: String = demos_dir.path_join(fname)
			valid_paths[fp] = true
			files.append(fp)
		fname = dir.get_next()
	dir.list_dir_end()

	for fp in files:
		if out.size() >= max_count:
			break
		var mtime: int = int(FileAccess.get_modified_time(fp))
		var fsize: int = 0
		var fr := FileAccess.open(fp, FileAccess.READ)
		if fr == null:
			continue
		fsize = int(fr.get_length())
		fr.close()
		if fsize <= 0 or fsize > max_bytes:
			continue
		var meta: Dictionary = get_cached_demo_metadata(fp, mtime, fsize)
		if meta.is_empty():
			meta = read_demo_metadata(fp)
			if meta.is_empty():
				continue
			put_cached_demo_metadata(fp, mtime, fsize, meta)
		var item: Dictionary = meta.duplicate()
		item["file_path"] = fp
		item["mtime"] = mtime
		item["file_size"] = fsize
		out.append(item)

	flush_meta_index(demos_dir, valid_paths)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta: int = int(a.get("timestamp", a.get("mtime", 0)))
		var tb: int = int(b.get("timestamp", b.get("mtime", 0)))
		return ta > tb
	)
	return out

## Строит тепловую карту стиков (по умолчанию 64x64) из сохранённой демки .obidemo (быстрый потоковый парсер + RAM-кэш).
static func extract_stick_heatmap(file_path: String, target_pid: int = -1, grid: int = 64, preferred_name: String = "") -> Dictionary:
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return {"ok": false, "err": I18nScript.t("Failed to open file")}
	var flen: int = int(f.get_length())
	if flen < HEADER_SIZE:
		f.close()
		return {"ok": false, "err": I18nScript.t("Corrupted file (too short)")}
	var mtime: int = int(FileAccess.get_modified_time(file_path))
	var cache_key: String = "%s|%d|%d|%d|%s" % [file_path, mtime, target_pid, grid, preferred_name]
	if _stick_heatmap_cache.has(cache_key):
		f.close()
		return _stick_heatmap_cache[cache_key]

	var header: PackedByteArray = f.get_buffer(HEADER_SIZE)
	if header.slice(0, 4) != MAGIC.to_ascii_buffer():
		f.close()
		return {"ok": false, "err": I18nScript.t("Not an OBI replay file")}
	var ver: int = header.decode_u16(4)
	if ver != VERSION:
		f.close()
		return {"ok": false, "err": I18nScript.t("Unsupported replay version: %d") % ver}
	var meta_len: int = header.decode_u32(8)
	var chunks_count: int = header.decode_u32(16)
	if meta_len <= 0 or meta_len > MAX_META_SIZE:
		f.close()
		return {"ok": false, "err": I18nScript.t("Corrupted metadata header")}
	var meta_bytes: PackedByteArray = f.get_buffer(meta_len)
	var meta = bytes_to_var(meta_bytes)
	if not (meta is Dictionary):
		f.close()
		return {"ok": false, "err": I18nScript.t("Failed to read metadata")}

	var players_raw = meta.get("roster", meta.get("players", []))
	var players_list: Array = []
	var recorder_pid: int = int(meta.get("recorder_pid", -1))
	var chosen_pid: int = target_pid
	var chosen_name: String = ""
	var name_match_pid: int = -1
	var first_human_pid: int = -1
	var pid_to_name: Dictionary = {}

	if players_raw is Array:
		for p in players_raw:
			if not (p is Dictionary):
				continue
			var pid: int = int(p.get("pid", -1))
			var pname: String = str(p.get("name", I18nScript.t("Pilot %d") % pid))
			var is_bot: bool = bool(p.get("is_bot", p.get("bot", false)))
			players_list.append({"pid": pid, "name": pname, "bot": is_bot})
			pid_to_name[pid] = pname
			if not is_bot:
				if first_human_pid < 0:
					first_human_pid = pid
				if not preferred_name.is_empty() and pname == preferred_name and name_match_pid < 0:
					name_match_pid = pid

	if chosen_pid < 0:
		if recorder_pid >= 0 and pid_to_name.has(recorder_pid):
			chosen_pid = recorder_pid
		elif name_match_pid >= 0:
			chosen_pid = name_match_pid
		elif first_human_pid >= 0:
			chosen_pid = first_human_pid
		elif not players_list.is_empty():
			chosen_pid = int(players_list[0].get("pid", -1))
	if chosen_pid >= 0:
		chosen_name = str(pid_to_name.get(chosen_pid, ""))

	var bins_count: int = grid * grid + 1
	var left_out: Array = []
	var right_out: Array = []
	left_out.resize(bins_count)
	left_out.fill(0)
	right_out.resize(bins_count)
	right_out.fill(0)

	var tick_rate: float = float(meta.get("tick_rate", 60.0))
	if tick_rate <= 0.0:
		tick_rate = 60.0
	var tick_v2: bool = bool(meta.get("tick_v2", false))

	var state: Dictionary = {
		"chosen_pid": chosen_pid,
		"has_prev": false,
		"prev_lx": 0,
		"prev_ly": 0,
		"prev_rx": 0,
		"prev_ry": 0,
		"samples": 0,
	}

	for _c_idx in range(chunks_count):
		if f.get_position() >= flen:
			break
		var c_unpacked_len: int = f.get_32()
		var c_comp_len: int = f.get_32()
		if c_comp_len <= 0 or c_unpacked_len <= 0:
			break
		var comp_bytes: PackedByteArray = f.get_buffer(c_comp_len)
		if comp_bytes.size() < c_comp_len:
			break
		var raw_bytes: PackedByteArray = comp_bytes.decompress(c_unpacked_len, FileAccess.COMPRESSION_ZSTD)
		if raw_bytes.size() != c_unpacked_len:
			break
		_scan_chunk_sticks(raw_bytes, tick_v2, grid, left_out, right_out, state)
	f.close()

	chosen_pid = int(state["chosen_pid"])
	if chosen_name.is_empty() and chosen_pid >= 0:
		chosen_name = str(pid_to_name.get(chosen_pid, ""))
	var samples: int = int(state["samples"])
	left_out[grid * grid] = samples
	right_out[grid * grid] = samples

	var res := {
		"ok": true,
		"left": left_out,
		"right": right_out,
		"samples": samples,
		"tick_rate": tick_rate,
		"duration_sec": float(samples) / tick_rate,
		"player_pid": chosen_pid,
		"player_name": chosen_name,
		"players": players_list,
	}
	if _stick_heatmap_cache.size() >= MAX_STICK_CACHE_ITEMS:
		var first_k = _stick_heatmap_cache.keys()[0]
		_stick_heatmap_cache.erase(first_k)
	_stick_heatmap_cache[cache_key] = res
	return res

static func _scan_chunk_sticks(raw: PackedByteArray, tick_v2: bool, grid: int, left_out: Array, right_out: Array, state: Dictionary) -> void:
	var offset: int = 0
	var total_len: int = raw.size()
	var frame_hdr_bytes: int = 40 if tick_v2 else 26
	var half: float = float(grid) * 0.5
	var max_c: int = grid - 1
	var chosen_pid: int = int(state["chosen_pid"])
	var has_prev: bool = bool(state["has_prev"])
	var prev_lx: int = int(state["prev_lx"])
	var prev_ly: int = int(state["prev_ly"])
	var prev_rx: int = int(state["prev_rx"])
	var prev_ry: int = int(state["prev_ry"])
	var samples: int = int(state["samples"])

	while offset + frame_hdr_bytes <= total_len:
		offset += frame_hdr_bytes
		if offset >= total_len:
			break
		var drones_count: int = raw.decode_u8(offset)
		offset += 1
		var found_alive: bool = false
		for _d_i in range(drones_count):
			if offset + 29 > total_len:
				offset = total_len
				break
			var pid: int = raw.decode_s16(offset + 0)
			var flags: int = raw.decode_u8(offset + 2)
			var is_bot: bool = bool(flags & 8)
			if chosen_pid < 0 and not is_bot:
				chosen_pid = pid
			if pid == chosen_pid:
				if bool(flags & 1):
					has_prev = false
				else:
					found_alive = true
					var st: Vector4 = decode_sticks(raw, offset + 25)
					var lx: int = clampi(int((clampf(st.y, -1.0, 1.0) + 1.0) * half), 0, max_c)
					var ly: int = clampi(int((clampf(st.x, -1.0, 1.0) + 1.0) * half), 0, max_c)
					var rx: int = clampi(int((clampf(st.w, -1.0, 1.0) + 1.0) * half), 0, max_c)
					var ry: int = clampi(int((clampf(st.z, -1.0, 1.0) + 1.0) * half), 0, max_c)
					_rasterize_demo_line(left_out, grid, prev_lx, prev_ly, lx, ly, has_prev)
					_rasterize_demo_line(right_out, grid, prev_rx, prev_ry, rx, ry, has_prev)
					has_prev = true
					prev_lx = lx
					prev_ly = ly
					prev_rx = rx
					prev_ry = ry
					samples += 1
			offset += 29
		if not found_alive:
			has_prev = false
		if offset < total_len:
			var doors_cnt: int = raw.decode_u8(offset)
			offset += 1 + doors_cnt * 3

	state["chosen_pid"] = chosen_pid
	state["has_prev"] = has_prev
	state["prev_lx"] = prev_lx
	state["prev_ly"] = prev_ly
	state["prev_rx"] = prev_rx
	state["prev_ry"] = prev_ry
	state["samples"] = samples

static func _rasterize_demo_line(bins: Array, grid: int, x0: int, y0: int, x1: int, y1: int, continuous: bool) -> void:
	# Метрика «число проходов»: заход в клетку = +1
	if not continuous:
		var idx0: int = y1 * grid + x1
		bins[idx0] = int(bins[idx0]) + 1
		return
	if x0 == x1 and y0 == y1:
		return
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var cx: int = x0
	var cy: int = y0
	while true:
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			cx += sx
		if e2 <= dx:
			err += dx
			cy += sy
		var idx: int = cy * grid + cx
		bins[idx] = int(bins[idx]) + 1
		if cx == x1 and cy == y1:
			break
