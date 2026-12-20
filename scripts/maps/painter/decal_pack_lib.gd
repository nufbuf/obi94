class_name DecalPackLib
extends RefCounted

# ==============================================================================
# DecalPackLib: встроенный стартовый пак наклеек «FPV-арена» (0 байт в .obimap)
# и локальная лента пользовательских стикеров (user://stickers).
# ==============================================================================

const _TextureLib = preload("res://scripts/maps/texture_lib.gd")

const PACK_PREFIX := "fpv_"
const STICKER_DIM := 256
const USER_STICKERS_DIR := "user://stickers"
const MAX_USER_STICKERS := 64

const COL_VOLT := Color(0.824, 1.0, 0.0, 1.0)
const COL_CYAN := Color(0.0, 0.90, 1.0, 1.0)
const COL_AMBER := Color(1.0, 0.72, 0.08, 1.0)
const COL_DARK := Color(0.055, 0.067, 0.090, 1.0)
const COL_DARK_BADGE := Color(0.065, 0.080, 0.110, 0.96)

const PACK_ITEMS: Array[Dictionary] = [
	{"id": "fpv_arrow", "name": "Trajectory arrow", "cat": "nav", "default_neon": true},
	{"id": "fpv_chevron", "name": "Boost chevron", "cat": "nav", "default_neon": true},
	{"id": "fpv_goal", "name": "GOAL sign", "cat": "arena", "default_neon": true},
	{"id": "fpv_hazard", "name": "Hazard stripes", "cat": "arena", "default_neon": false},
	{"id": "fpv_crosshair", "name": "FPV crosshair", "cat": "fx", "default_neon": true},
	{"id": "fpv_scuff", "name": "Scuff / impact mark", "cat": "fx", "default_neon": false},
	{"id": "fpv_01", "name": "Gate 01", "cat": "gates", "default_neon": false},
	{"id": "fpv_02", "name": "Gate 02", "cat": "gates", "default_neon": false},
	{"id": "fpv_03", "name": "Gate 03", "cat": "gates", "default_neon": false},
	{"id": "fpv_04", "name": "Gate 04", "cat": "gates", "default_neon": false},
	{"id": "fpv_05", "name": "Gate 05", "cat": "gates", "default_neon": false},
	{"id": "fpv_06", "name": "Gate 06", "cat": "gates", "default_neon": false},
	{"id": "fpv_07", "name": "Gate 07", "cat": "gates", "default_neon": false},
	{"id": "fpv_08", "name": "Gate 08", "cat": "gates", "default_neon": false},
	{"id": "fpv_09", "name": "Gate 09", "cat": "gates", "default_neon": false},
]

static var _img_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}


static func is_pack_id(id: String) -> bool:
	var clean_id := id.strip_edges()
	if not clean_id.begins_with(PACK_PREFIX):
		return false
	for item in PACK_ITEMS:
		if str(item.get("id", "")) == clean_id:
			return true
	return false


static func get_item_meta(id: String) -> Dictionary:
	var clean_id := id.strip_edges()
	for item in PACK_ITEMS:
		if str(item.get("id", "")) == clean_id:
			return item.duplicate(true)
	return {}


static func get_sticker_image(id: String) -> Image:
	var clean_id := id.strip_edges()
	if not is_pack_id(clean_id):
		return null
	if _img_cache.has(clean_id):
		var cached = _img_cache[clean_id]
		if cached is Image and not (cached as Image).is_empty():
			return (cached as Image).duplicate()
	var img := _generate_pack_image(clean_id)
	if img != null and not img.is_empty():
		_img_cache[clean_id] = img
		return img.duplicate()
	return null


static func get_sticker_texture(id: String) -> ImageTexture:
	var clean_id := id.strip_edges()
	if not is_pack_id(clean_id):
		return null
	if _tex_cache.has(clean_id):
		var cached = _tex_cache[clean_id]
		if cached is ImageTexture and is_instance_valid(cached):
			return cached as ImageTexture
	var img := get_sticker_image(clean_id)
	if img == null or img.is_empty():
		return null
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[clean_id] = tex
	return tex


static func clear_caches() -> void:
	_img_cache.clear()
	_tex_cache.clear()


static func save_user_sticker(rec: Dictionary) -> bool:
	var cln := _TextureLib.clean_rec(rec)
	if cln.is_empty():
		return false
	cln["kind"] = "sticker"
	var dir_err := DirAccess.make_dir_recursive_absolute(USER_STICKERS_DIR)
	if dir_err != OK and not DirAccess.dir_exists_absolute(USER_STICKERS_DIR):
		push_warning("[DecalPackLib] Failed to create directory %s" % USER_STICKERS_DIR)
		return false
	var tid: String = str(cln["id"])
	var fpath := USER_STICKERS_DIR.path_join(tid + ".json")
	var f := FileAccess.open(fpath, FileAccess.WRITE)
	if f == null:
		push_warning("[DecalPackLib] Failed to write sticker: %s" % fpath)
		return false
	f.store_string(JSON.stringify(cln))
	f.close()
	_prune_user_stickers_dir()
	return true


static func _prune_user_stickers_dir() -> void:
	if not DirAccess.dir_exists_absolute(USER_STICKERS_DIR):
		return
	var da := DirAccess.open(USER_STICKERS_DIR)
	if da == null:
		return
	var entries: Array[Dictionary] = []
	da.list_dir_begin()
	while true:
		var fn := da.get_next()
		if fn.is_empty():
			break
		if da.current_is_dir() or not fn.ends_with(".json"):
			continue
		var fp := USER_STICKERS_DIR.path_join(fn)
		entries.append({"path": fp, "mtime": FileAccess.get_modified_time(fp)})
	da.list_dir_end()
	if entries.size() <= MAX_USER_STICKERS:
		return
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("mtime", 0)) < int(b.get("mtime", 0))
	)
	var to_del := entries.size() - MAX_USER_STICKERS
	for i in range(to_del):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(entries[i]["path"])))


static func list_user_stickers(map_data: Dictionary = {}) -> Array[Dictionary]:
	var by_id: Dictionary = {}
	var order: Array[String] = []
	var textures: Dictionary = map_data.get("textures", {}) if (map_data is Dictionary and map_data.get("textures") is Dictionary) else {}

	# 1) Стикеры, уже используемые на наклейках текущей карты
	if map_data is Dictionary and map_data.get("decals") is Array:
		for d_raw in (map_data["decals"] as Array):
			if not (d_raw is Dictionary):
				continue
			var tid: String = str((d_raw as Dictionary).get("tex_id", ""))
			if not _TextureLib.id_ok(tid) or by_id.has(tid):
				continue
			var src_rec: Dictionary = {}
			if textures.has(tid) and textures[tid] is Dictionary:
				src_rec = textures[tid] as Dictionary
			else:
				src_rec = _TextureLib.get_tex_rec(tid)
			var cln := _TextureLib.clean_rec(src_rec)
			if not cln.is_empty():
				if str(cln.get("kind", "")).is_empty():
					cln["kind"] = "sticker"
				by_id[tid] = cln
				order.append(tid)

	# 2) Стикеры в блоке textures карты
	for tk in textures.keys():
		var tid2: String = str(tk)
		if by_id.has(tid2) or not _TextureLib.id_ok(tid2):
			continue
		var raw_rec = textures[tk]
		if raw_rec is Dictionary and str((raw_rec as Dictionary).get("kind", "")) == "sticker":
			var cln2 := _TextureLib.clean_rec(raw_rec)
			if not cln2.is_empty():
				by_id[tid2] = cln2
				order.append(tid2)

	# 3) Локально сохранённые в user://stickers/*.json
	if DirAccess.dir_exists_absolute(USER_STICKERS_DIR):
		var da := DirAccess.open(USER_STICKERS_DIR)
		if da != null:
			var disk_entries: Array[Dictionary] = []
			da.list_dir_begin()
			while true:
				var fn := da.get_next()
				if fn.is_empty():
					break
				if da.current_is_dir() or not fn.ends_with(".json"):
					continue
				var fp := USER_STICKERS_DIR.path_join(fn)
				var fa := FileAccess.open(fp, FileAccess.READ)
				if fa == null:
					continue
				var parsed = JSON.parse_string(fa.get_as_text())
				fa.close()
				var cln3 := _TextureLib.clean_rec(parsed)
				if not cln3.is_empty():
					if str(cln3.get("kind", "")).is_empty():
						cln3["kind"] = "sticker"
					disk_entries.append({"rec": cln3, "mtime": FileAccess.get_modified_time(fp)})
			da.list_dir_end()
			disk_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("mtime", 0)) > int(b.get("mtime", 0))
			)
			for de in disk_entries:
				var rec3: Dictionary = de["rec"]
				var tid3: String = str(rec3["id"])
				if not by_id.has(tid3):
					by_id[tid3] = rec3
					order.append(tid3)

	var out: Array[Dictionary] = []
	for sid in order:
		out.append((by_id[sid] as Dictionary).duplicate())
	return out


static func remove_user_sticker(id: String) -> void:
	if not _TextureLib.id_ok(id):
		return
	var fpath := USER_STICKERS_DIR.path_join(id + ".json")
	if FileAccess.file_exists(fpath):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(fpath))


# ==============================================================================
# Процедурный генератор чётких 256x256 RGBA8 стикеров
# ==============================================================================

static func _new_buf() -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(STICKER_DIM * STICKER_DIM * 4)
	buf.fill(0)
	return buf


static func _buf_to_img(buf: PackedByteArray) -> Image:
	return Image.create_from_data(STICKER_DIM, STICKER_DIM, false, Image.FORMAT_RGBA8, buf)


static func _blend_px(buf: PackedByteArray, off: int, col: Color, cov: float) -> void:
	var src_a := clampf(col.a * cov, 0.0, 1.0)
	if src_a <= 0.002:
		return
	var dst_a := float(buf[off + 3]) / 255.0
	if dst_a <= 0.002:
		buf[off] = clampi(roundi(col.r * 255.0), 0, 255)
		buf[off + 1] = clampi(roundi(col.g * 255.0), 0, 255)
		buf[off + 2] = clampi(roundi(col.b * 255.0), 0, 255)
		buf[off + 3] = clampi(roundi(src_a * 255.0), 0, 255)
		return
	var inv_src := 1.0 - src_a
	var out_a := src_a + dst_a * inv_src
	if out_a <= 0.002:
		return
	var dst_r := float(buf[off]) / 255.0
	var dst_g := float(buf[off + 1]) / 255.0
	var dst_b := float(buf[off + 2]) / 255.0
	var out_r := (col.r * src_a + dst_r * dst_a * inv_src) / out_a
	var out_g := (col.g * src_a + dst_g * dst_a * inv_src) / out_a
	var out_b := (col.b * src_a + dst_b * dst_a * inv_src) / out_a
	buf[off] = clampi(roundi(out_r * 255.0), 0, 255)
	buf[off + 1] = clampi(roundi(out_g * 255.0), 0, 255)
	buf[off + 2] = clampi(roundi(out_b * 255.0), 0, 255)
	buf[off + 3] = clampi(roundi(out_a * 255.0), 0, 255)


static func _sd_box(p: Vector2, half_sz: Vector2) -> float:
	var d := Vector2(absf(p.x), absf(p.y)) - half_sz
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)


static func _sd_chamfer_box(p: Vector2, half_sz: Vector2, cut: float) -> float:
	var d_box := _sd_box(p, half_sz)
	var d_oct := (absf(p.x) + absf(p.y) - (half_sz.x + half_sz.y - cut)) * 0.70710678
	return maxf(d_box, d_oct)


static func _sd_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var denom := ba.dot(ba)
	var h := clampf(pa.dot(ba) / denom, 0.0, 1.0) if denom > 1e-6 else 0.0
	return (pa - ba * h).length()


static func _sd_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> float:
	var e0 := b - a
	var e1 := c - b
	var e2 := a - c
	var v0 := p - a
	var v1 := p - b
	var v2 := p - c
	var pq0 := v0 - e0 * clampf(v0.dot(e0) / maxf(e0.dot(e0), 1e-6), 0.0, 1.0)
	var pq1 := v1 - e1 * clampf(v1.dot(e1) / maxf(e1.dot(e1), 1e-6), 0.0, 1.0)
	var pq2 := v2 - e2 * clampf(v2.dot(e2) / maxf(e2.dot(e2), 1e-6), 0.0, 1.0)
	var s := signf(e0.x * e2.y - e0.y * e2.x)
	var d0 := Vector2(pq0.dot(pq0), s * (v0.x * e0.y - v0.y * e0.x))
	var d1 := Vector2(pq1.dot(pq1), s * (v1.x * e1.y - v1.y * e1.x))
	var d2 := Vector2(pq2.dot(pq2), s * (v2.x * e2.y - v2.y * e2.x))
	var m_x := minf(d0.x, minf(d1.x, d2.x))
	var m_y := minf(d0.y, minf(d1.y, d2.y))
	return -sqrt(m_x) * signf(m_y)


static func _cov_from_sd(sd: float, aa_px: float = 1.35) -> float:
	return clampf(0.5 - sd / maxf(aa_px, 0.25), 0.0, 1.0)


static func _draw_capsule(buf: PackedByteArray, a: Vector2, b: Vector2, radius: float, col: Color, pad_extra: float = 2.5) -> void:
	var min_x := clampi(floori(minf(a.x, b.x) - radius - pad_extra), 0, STICKER_DIM - 1)
	var max_x := clampi(ceili(maxf(a.x, b.x) + radius + pad_extra), 0, STICKER_DIM - 1)
	var min_y := clampi(floori(minf(a.y, b.y) - radius - pad_extra), 0, STICKER_DIM - 1)
	var max_y := clampi(ceili(maxf(a.y, b.y) + radius + pad_extra), 0, STICKER_DIM - 1)
	for y in range(min_y, max_y + 1):
		var py := float(y) + 0.5
		var row_off := y * STICKER_DIM * 4
		for x in range(min_x, max_x + 1):
			var sd := _sd_segment(Vector2(float(x) + 0.5, py), a, b) - radius
			if sd < 1.5:
				_blend_px(buf, row_off + x * 4, col, _cov_from_sd(sd))


static func _draw_badge(buf: PackedByteArray, center: Vector2, half_sz: Vector2, cut: float, fill_col: Color, border_col: Color, border_w: float) -> void:
	var pad := border_w + 3.0
	var min_x := clampi(floori(center.x - half_sz.x - pad), 0, STICKER_DIM - 1)
	var max_x := clampi(ceili(center.x + half_sz.x + pad), 0, STICKER_DIM - 1)
	var min_y := clampi(floori(center.y - half_sz.y - pad), 0, STICKER_DIM - 1)
	var max_y := clampi(ceili(center.y + half_sz.y + pad), 0, STICKER_DIM - 1)
	for y in range(min_y, max_y + 1):
		var py := float(y) + 0.5 - center.y
		var row_off := y * STICKER_DIM * 4
		for x in range(min_x, max_x + 1):
			var px := float(x) + 0.5 - center.x
			var sd_outer := _sd_chamfer_box(Vector2(px, py), half_sz, cut)
			if sd_outer > 1.5:
				continue
			var cov_outer := _cov_from_sd(sd_outer)
			var sd_inner := sd_outer + border_w
			var t_inner := _cov_from_sd(sd_inner)
			var r := lerpf(border_col.r, fill_col.r, t_inner)
			var g := lerpf(border_col.g, fill_col.g, t_inner)
			var b := lerpf(border_col.b, fill_col.b, t_inner)
			var a := lerpf(border_col.a, fill_col.a, t_inner)
			_blend_px(buf, row_off + x * 4, Color(r, g, b, a), cov_outer)


static func _draw_char_7seg(buf: PackedByteArray, ch: String, origin: Vector2, w: float, h: float, thick: float, col: Color, outline_col: Color) -> void:
	# Сегменты: 0=верх, 1=в.л., 2=в.п., 3=середина, 4=н.л., 5=н.п., 6=низ
	var seg_map := {
		"0": [0, 1, 2, 4, 5, 6],
		"1": [2, 5],
		"2": [0, 2, 3, 4, 6],
		"3": [0, 2, 3, 5, 6],
		"4": [1, 2, 3, 5],
		"5": [0, 1, 3, 5, 6],
		"6": [0, 1, 3, 4, 5, 6],
		"7": [0, 2, 5],
		"8": [0, 1, 2, 3, 4, 5, 6],
		"9": [0, 1, 2, 3, 5, 6],
		"G": [0, 1, 4, 5, 6],
		"O": [0, 1, 2, 4, 5, 6],
		"A": [0, 1, 2, 3, 4, 5],
		"L": [1, 4, 6],
	}
	var segs: Array = seg_map.get(ch, [])
	if segs.is_empty():
		return
	var r := thick * 0.5
	var x0 := origin.x + r
	var x1 := origin.x + w - r
	var y0 := origin.y + r
	var ym := origin.y + h * 0.5
	var y1 := origin.y + h - r
	var pts := [
		[Vector2(x0, y0), Vector2(x1, y0)],
		[Vector2(x0, y0), Vector2(x0, ym)],
		[Vector2(x1, y0), Vector2(x1, ym)],
		[Vector2(x0, ym), Vector2(x1, ym)],
		[Vector2(x0, ym), Vector2(x0, y1)],
		[Vector2(x1, ym), Vector2(x1, y1)],
		[Vector2(x0, y1), Vector2(x1, y1)],
	]
	if outline_col.a > 0.01:
		for si in segs:
			var ab: Array = pts[int(si)]
			_draw_capsule(buf, ab[0], ab[1], r + 3.0, outline_col)
	for si in segs:
		var ab2: Array = pts[int(si)]
		_draw_capsule(buf, ab2[0], ab2[1], r, col)


static func _generate_pack_image(id: String) -> Image:
	if id == "fpv_arrow":
		return _gen_arrow()
	if id == "fpv_chevron":
		return _gen_chevron()
	if id == "fpv_goal":
		return _gen_goal()
	if id == "fpv_hazard":
		return _gen_hazard()
	if id == "fpv_crosshair":
		return _gen_crosshair()
	if id == "fpv_scuff":
		return _gen_scuff()
	if id.begins_with("fpv_0") and id.length() == 6:
		return _gen_gate_number(id.substr(4, 2))
	return null


static func _gen_arrow() -> Image:
	var buf := _new_buf()
	var a := Vector2(128.0, 26.0)
	var b := Vector2(226.0, 128.0)
	var c := Vector2(30.0, 128.0)
	var shaft_c := Vector2(128.0, 176.0)
	var shaft_h := Vector2(36.0, 56.0)
	for y in range(16, 242):
		var py := float(y) + 0.5
		var row_off := y * STICKER_DIM * 4
		for x in range(18, 238):
			var p := Vector2(float(x) + 0.5, py)
			var sd_head := _sd_triangle(p, a, b, c)
			var sd_shaft := _sd_box(p - shaft_c, shaft_h)
			var sd := minf(sd_head, sd_shaft)
			if sd > 9.5:
				continue
			var cov_out := _cov_from_sd(sd - 8.0)
			var t_fill := _cov_from_sd(sd)
			var col := COL_DARK.lerp(COL_VOLT, t_fill)
			_blend_px(buf, row_off + x * 4, col, cov_out)
	return _buf_to_img(buf)


static func _gen_chevron() -> Image:
	var buf := _new_buf()
	var offsets: Array[float] = [-60.0, 0.0, 60.0]
	var cols: Array[Color] = [COL_CYAN, COL_VOLT, COL_CYAN]
	for idx in range(offsets.size()):
		var ox := offsets[idx] + 128.0
		var col := cols[idx]
		var p_top := Vector2(ox - 26.0, 58.0)
		var p_tip := Vector2(ox + 26.0, 128.0)
		var p_bot := Vector2(ox - 26.0, 198.0)
		_draw_capsule(buf, p_top, p_tip, 16.0, COL_DARK)
		_draw_capsule(buf, p_tip, p_bot, 16.0, COL_DARK)
		_draw_capsule(buf, p_top, p_tip, 10.5, col)
		_draw_capsule(buf, p_tip, p_bot, 10.5, col)
	return _buf_to_img(buf)


static func _gen_goal() -> Image:
	var buf := _new_buf()
	_draw_badge(buf, Vector2(128.0, 128.0), Vector2(114.0, 58.0), 18.0, COL_DARK_BADGE, COL_VOLT, 6.5)
	var letters := ["G", "O", "A", "L"]
	var start_x := 30.0
	var cw := 42.0
	var ch := 72.0
	var gap := 10.0
	for i in range(letters.size()):
		var ox := start_x + float(i) * (cw + gap)
		_draw_char_7seg(buf, letters[i], Vector2(ox, 92.0), cw, ch, 10.0, COL_VOLT, COL_DARK)
	# Небольшая дополнительная перекладина у G для чёткости
	if true:
		_draw_capsule(buf, Vector2(start_x + cw * 0.52, 130.0), Vector2(start_x + cw - 5.0, 130.0), 5.0, COL_VOLT)
	return _buf_to_img(buf)


static func _gen_hazard() -> Image:
	var buf := _new_buf()
	var center := Vector2(128.0, 128.0)
	var half_sz := Vector2(112.0, 56.0)
	var cut := 14.0
	var min_x := floori(center.x - half_sz.x - 4.0)
	var max_x := ceili(center.x + half_sz.x + 4.0)
	var min_y := floori(center.y - half_sz.y - 4.0)
	var max_y := ceili(center.y + half_sz.y + 4.0)
	for y in range(min_y, max_y + 1):
		var py := float(y) + 0.5 - center.y
		var row_off := y * STICKER_DIM * 4
		for x in range(min_x, max_x + 1):
			var px := float(x) + 0.5 - center.x
			var sd_outer := _sd_chamfer_box(Vector2(px, py), half_sz, cut)
			if sd_outer > 1.5:
				continue
			var cov := _cov_from_sd(sd_outer)
			var sd_inner := sd_outer + 6.0
			var is_border := 1.0 - _cov_from_sd(sd_inner)
			var diag := fposmod((float(x) + float(y)) / 36.0, 1.0)
			var stripe_t := clampf((0.5 - absf(diag - 0.5)) * 18.0 - 4.0, 0.0, 1.0)
			var fill := COL_DARK.lerp(COL_AMBER, stripe_t)
			var col := fill.lerp(COL_DARK, is_border)
			_blend_px(buf, row_off + x * 4, col, cov)
	return _buf_to_img(buf)


static func _gen_crosshair() -> Image:
	var buf := _new_buf()
	var c := Vector2(128.0, 128.0)
	# Внешнее кольцо с разрывами
	for y in range(18, 238):
		var py := float(y) + 0.5
		var row_off := y * STICKER_DIM * 4
		for x in range(18, 238):
			var p := Vector2(float(x) + 0.5, py) - c
			var r := p.length()
			var sd_ring := absf(r - 78.0) - 4.0
			var ang_gap := minf(absf(p.x), absf(p.y))
			var sd_cut := maxf(sd_ring, 18.0 - ang_gap)
			if sd_cut < 6.0:
				var cov_out := _cov_from_sd(sd_cut - 3.0)
				var t_fill := _cov_from_sd(sd_cut)
				_blend_px(buf, row_off + x * 4, COL_DARK.lerp(COL_CYAN, t_fill), cov_out)
			var sd_dot := r - 7.0
			if sd_dot < 6.0:
				var cov_d := _cov_from_sd(sd_dot - 3.0)
				var t_d := _cov_from_sd(sd_dot)
				_blend_px(buf, row_off + x * 4, COL_DARK.lerp(COL_VOLT, t_d), cov_d)

	# 4 засечки осей
	var ticks := [
		[Vector2(128.0, 26.0), Vector2(128.0, 62.0)],
		[Vector2(128.0, 194.0), Vector2(128.0, 230.0)],
		[Vector2(26.0, 128.0), Vector2(62.0, 128.0)],
		[Vector2(194.0, 128.0), Vector2(230.0, 128.0)],
	]
	for tk in ticks:
		_draw_capsule(buf, tk[0], tk[1], 7.0, COL_DARK)
		_draw_capsule(buf, tk[0], tk[1], 4.0, COL_VOLT)

	# Угловые скобки
	var brackets := [
		[Vector2(36.0, 66.0), Vector2(36.0, 36.0), Vector2(66.0, 36.0)],
		[Vector2(190.0, 36.0), Vector2(220.0, 36.0), Vector2(220.0, 66.0)],
		[Vector2(220.0, 190.0), Vector2(220.0, 220.0), Vector2(190.0, 220.0)],
		[Vector2(66.0, 220.0), Vector2(36.0, 220.0), Vector2(36.0, 190.0)],
	]
	for br in brackets:
		_draw_capsule(buf, br[0], br[1], 6.5, COL_DARK)
		_draw_capsule(buf, br[1], br[2], 6.5, COL_DARK)
		_draw_capsule(buf, br[0], br[1], 3.5, COL_CYAN)
		_draw_capsule(buf, br[1], br[2], 3.5, COL_CYAN)

	return _buf_to_img(buf)


static func _gen_scuff() -> Image:
	var buf := _new_buf()
	var c := Vector2(128.0, 128.0)
	# Мягкое тёмное пятно удара в центре
	for y in range(28, 228):
		var py := float(y) + 0.5
		var row_off := y * STICKER_DIM * 4
		for x in range(28, 228):
			var p := Vector2(float(x) + 0.5, py) - c
			var r := p.length()
			var ang := atan2(p.y, p.x)
			var wobble := 1.0 + 0.22 * sin(ang * 5.0 + 0.6) + 0.14 * cos(ang * 9.0 - 1.1)
			var norm_r := r / (86.0 * wobble)
			if norm_r < 1.0:
				var falloff := pow(1.0 - norm_r, 1.8)
				var grain := 0.85 + 0.15 * sin(float(x) * 0.45 + float(y) * 0.37)
				_blend_px(buf, row_off + x * 4, Color(0.05, 0.055, 0.065, 0.72 * grain), falloff)

	# Радиальные трещины
	var cracks := [
		[Vector2(128.0, 128.0), Vector2(162.0, 96.0), Vector2(204.0, 82.0)],
		[Vector2(128.0, 128.0), Vector2(96.0, 86.0), Vector2(72.0, 44.0)],
		[Vector2(128.0, 128.0), Vector2(78.0, 146.0), Vector2(36.0, 168.0)],
		[Vector2(128.0, 128.0), Vector2(154.0, 174.0), Vector2(182.0, 214.0)],
		[Vector2(128.0, 128.0), Vector2(118.0, 186.0), Vector2(106.0, 220.0)],
		[Vector2(162.0, 96.0), Vector2(196.0, 118.0), Vector2(224.0, 124.0)],
	]
	for cr in cracks:
		_draw_capsule(buf, cr[0], cr[1], 3.2, Color(0.02, 0.02, 0.03, 0.92))
		_draw_capsule(buf, cr[1], cr[2], 1.8, Color(0.02, 0.02, 0.03, 0.72))
		_draw_capsule(buf, cr[0] + Vector2(2.0, 2.0), cr[1] + Vector2(2.0, 2.0), 1.4, Color(0.75, 0.78, 0.82, 0.38))

	return _buf_to_img(buf)


static func _gen_gate_number(num_str: String) -> Image:
	var buf := _new_buf()
	_draw_badge(buf, Vector2(128.0, 128.0), Vector2(110.0, 86.0), 22.0, COL_DARK_BADGE, COL_VOLT, 7.0)
	var ch0 := num_str.substr(0, 1)
	var ch1 := num_str.substr(1, 1)
	_draw_char_7seg(buf, ch0, Vector2(46.0, 72.0), 70.0, 112.0, 18.0, Color(0.96, 0.98, 1.0, 1.0), COL_DARK)
	_draw_char_7seg(buf, ch1, Vector2(140.0, 72.0), 70.0, 112.0, 18.0, COL_VOLT, COL_DARK)
	return _buf_to_img(buf)
