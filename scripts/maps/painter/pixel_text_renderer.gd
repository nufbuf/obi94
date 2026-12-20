class_name PixelTextRenderer
extends RefCounted

# ==============================================================================
# PixelTextRenderer: синхронная CPU-растеризация текста через TextServer
# (кириллица/латиница, многострочность, 4 стиля FontVariation, заливка и обводка,
# 100% работоспособность в --headless без SubViewport и без утечек RID).
# ==============================================================================

const STYLE_OSWALD := 0
const STYLE_OSWALD_ITALIC := 1
const STYLE_ROBOTO := 2
const STYLE_ROBOTO_WIDE := 3

const FONT_OSWALD_PATH := "res://ui/fonts/Oswald-Bold.ttf"
const FONT_ROBOTO_PATH := "res://ui/fonts/RobotoCondensed-Medium.ttf"

const MAX_IMAGE_DIM := 2048

static var _base_oswald: FontFile = null
static var _base_roboto: FontFile = null
static var _variation_cache: Dictionary = {} # String -> FontVariation


static func get_style_names() -> Array[String]:
	return ["Oswald", "Italic", "Roboto", "Wide"]


static func clear_caches() -> void:
	_variation_cache.clear()
	_base_oswald = null
	_base_roboto = null


static func _ensure_base_fonts() -> void:
	if _base_oswald == null:
		_base_oswald = load(FONT_OSWALD_PATH) as FontFile
	if _base_roboto == null:
		_base_roboto = load(FONT_ROBOTO_PATH) as FontFile


static func _get_font_variation(style_idx: int, font_size: int) -> FontVariation:
	_ensure_base_fonts()
	var s_idx := clampi(style_idx, STYLE_OSWALD, STYLE_ROBOTO_WIDE)
	var key := "%d_%d" % [s_idx, font_size] if s_idx == STYLE_ROBOTO_WIDE else str(s_idx)
	if _variation_cache.has(key):
		return _variation_cache[key] as FontVariation

	var fv := FontVariation.new()
	match s_idx:
		STYLE_OSWALD:
			fv.base_font = _base_oswald
		STYLE_OSWALD_ITALIC:
			fv.base_font = _base_oswald
			# В FontVariation x.y задаёт горизонтальный наклон глифа (shear)
			fv.variation_transform = Transform2D(Vector2(1.0, 0.22), Vector2(0.0, 1.0), Vector2.ZERO)
		STYLE_ROBOTO:
			fv.base_font = _base_roboto
		STYLE_ROBOTO_WIDE:
			fv.base_font = _base_roboto
			fv.variation_transform = Transform2D(Vector2(1.26, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
			fv.variation_embolden = 0.22
			fv.spacing_glyph = maxi(1, roundi(float(font_size) * 0.12))
	_variation_cache[key] = fv
	return fv


static func render_text(text: String, opts: Dictionary = {}) -> Image:
	var norm_text := text.replace("\r\n", "\n").replace("\r", "\n")
	if norm_text.strip_edges().is_empty():
		return null

	var ts := TextServerManager.get_primary_interface()
	if ts == null:
		return null

	var style_idx: int = clampi(int(opts.get("font_style", STYLE_OSWALD)), STYLE_OSWALD, STYLE_ROBOTO_WIDE)
	var font_size: int = clampi(int(opts.get("font_size", 72)), 16, 160)
	var text_color: Color = opts.get("text_color", Color.WHITE) as Color
	var outline_px: int = clampi(int(opts.get("outline_size", 4)), 0, 24)
	var outline_color: Color = opts.get("outline_color", Color(0.04, 0.05, 0.07, 1.0)) as Color
	var align: int = int(opts.get("align", HORIZONTAL_ALIGNMENT_CENTER))
	var padding: int = clampi(int(opts.get("padding", 8)), 2, 32)
	var outline_ts := outline_px * 4

	var fv := _get_font_variation(style_idx, font_size)
	if fv == null or fv.base_font == null:
		return null
	var rids: Array[RID] = fv.get_rids()
	if rids.is_empty():
		return null

	var raw_lines := norm_text.split("\n", true)
	var line_infos: Array[Dictionary] = []
	var has_any_bitmap := false

	for line_str in raw_lines:
		var info := _shape_and_measure_line(ts, line_str, rids, font_size, outline_ts)
		if bool(info["has_bitmap"]):
			has_any_bitmap = true
		line_infos.append(info)

	if not has_any_bitmap:
		return null

	var content_w := 0.0
	for info in line_infos:
		content_w = maxf(content_w, float(info["span_w"]))
	if content_w < 1.0:
		return null

	var line_gap := maxf(4.0, float(font_size) * 0.14 + float(outline_px) * 0.8)
	var cur_y := float(padding)
	var max_bottom := cur_y
	for i in range(line_infos.size()):
		var info: Dictionary = line_infos[i]
		var top_rel: float = float(info["min_y"])
		var bot_rel: float = float(info["max_y"])
		var line_h := maxf(float(font_size) * 0.9, bot_rel - top_rel)
		var baseline_y := cur_y - top_rel
		info["baseline_y"] = baseline_y

		var span_w := float(info["span_w"])
		var min_x := float(info["min_x"])
		var start_x := float(padding) - min_x
		if align == HORIZONTAL_ALIGNMENT_CENTER:
			start_x = float(padding) + (content_w - span_w) * 0.5 - min_x
		elif align == HORIZONTAL_ALIGNMENT_RIGHT:
			start_x = float(padding) + (content_w - span_w) - min_x
		info["start_x"] = start_x

		max_bottom = maxf(max_bottom, baseline_y + bot_rel)
		cur_y += line_h + line_gap

	var img_w := clampi(ceili(content_w) + padding * 2, 1, MAX_IMAGE_DIM)
	var img_h := clampi(ceili(max_bottom) + padding, 1, MAX_IMAGE_DIM)

	var buf := PackedByteArray()
	buf.resize(img_w * img_h * 4)

	var atlas_cache: Dictionary = {}
	if outline_ts > 0 and outline_color.a > 0.001:
		for info in line_infos:
			_blit_line_glyphs(
				ts, buf, img_w, img_h, info["glyphs"] as Array,
				float(info["start_x"]), float(info["baseline_y"]),
				outline_ts, outline_color, atlas_cache
			)

	if text_color.a > 0.001:
		for info in line_infos:
			_blit_line_glyphs(
				ts, buf, img_w, img_h, info["glyphs"] as Array,
				float(info["start_x"]), float(info["baseline_y"]),
				0, text_color, atlas_cache
			)

	return Image.create_from_data(img_w, img_h, false, Image.FORMAT_RGBA8, buf)


static func _shape_and_measure_line(
	ts: TextServer,
	line_text: String,
	rids: Array[RID],
	font_size: int,
	outline_ts: int
) -> Dictionary:
	var shaped: RID = ts.create_shaped_text(TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL)
	var glyphs: Array = []
	var asc := float(font_size) * 0.8
	var desc := float(font_size) * 0.2
	if not line_text.is_empty():
		ts.shaped_text_add_string(shaped, line_text, rids, font_size)
		asc = maxf(asc, ts.shaped_text_get_ascent(shaped))
		desc = maxf(desc, ts.shaped_text_get_descent(shaped))
		glyphs = ts.shaped_text_get_glyphs(shaped).duplicate(true)
	ts.free_rid(shaped)

	var min_x := 0.0
	var max_x := 0.0
	var min_y := -asc
	var max_y := desc
	var pen_x := 0.0
	var has_bitmap := false

	for g_var in glyphs:
		var g: Dictionary = g_var
		var frid: RID = g.get("font_rid", RID())
		var fsz: int = int(g.get("font_size", font_size))
		var g_idx: int = int(g.get("index", 0))
		var x_off: float = float(g.get("x_off", 0.0))
		var y_off: float = float(g.get("y_off", 0.0))
		var adv: float = float(g.get("advance", 0.0))

		if frid.is_valid() and g_idx != 0:
			var passes: Array[int] = [0]
			if outline_ts > 0:
				passes.append(outline_ts)
			for ot in passes:
				var sz_key := Vector2i(fsz, ot)
				ts.font_render_glyph(frid, sz_key, g_idx)
				var g_sz: Vector2 = ts.font_get_glyph_size(frid, sz_key, g_idx)
				if g_sz.x > 0.0 and g_sz.y > 0.0:
					has_bitmap = true
					var g_off: Vector2 = ts.font_get_glyph_offset(frid, sz_key, g_idx)
					var gx0 := pen_x + x_off + g_off.x
					var gy0 := y_off + g_off.y
					min_x = minf(min_x, gx0)
					max_x = maxf(max_x, gx0 + g_sz.x)
					min_y = minf(min_y, gy0)
					max_y = maxf(max_y, gy0 + g_sz.y)
		pen_x += adv

	max_x = maxf(max_x, pen_x)
	return {
		"glyphs": glyphs,
		"min_x": min_x,
		"max_x": max_x,
		"span_w": maxf(0.0, max_x - min_x),
		"min_y": min_y,
		"max_y": max_y,
		"has_bitmap": has_bitmap,
	}


static func _get_atlas_entry(
	ts: TextServer,
	frid: RID,
	sz_key: Vector2i,
	tex_idx: int,
	atlas_cache: Dictionary
) -> Dictionary:
	var key := "%d_%d_%d_%d" % [frid.get_id(), sz_key.x, sz_key.y, tex_idx]
	if atlas_cache.has(key):
		return atlas_cache[key] as Dictionary
	var tex_img: Image = ts.font_get_texture_image(frid, sz_key, tex_idx)
	if tex_img == null or tex_img.is_empty():
		var empty_rec := {"ok": false}
		atlas_cache[key] = empty_rec
		return empty_rec

	var fmt := tex_img.get_format()
	var stride := 4
	var a_off := 3
	if fmt == Image.FORMAT_LA8:
		stride = 2
		a_off = 1
	elif fmt == Image.FORMAT_L8 or fmt == Image.FORMAT_R8:
		stride = 1
		a_off = 0
	elif fmt != Image.FORMAT_RGBA8:
		tex_img = tex_img.duplicate() as Image
		tex_img.convert(Image.FORMAT_RGBA8)

	var rec := {
		"ok": true,
		"w": tex_img.get_width(),
		"h": tex_img.get_height(),
		"data": tex_img.get_data(),
		"stride": stride,
		"a_off": a_off,
	}
	atlas_cache[key] = rec
	return rec


static func _blit_line_glyphs(
	ts: TextServer,
	buf: PackedByteArray,
	img_w: int,
	img_h: int,
	glyphs: Array,
	start_x: float,
	baseline_y: float,
	outline_ts: int,
	color: Color,
	atlas_cache: Dictionary
) -> void:
	var pen_x := start_x
	var src_r := color.r
	var src_g := color.g
	var src_b := color.b
	var src_base_a := color.a

	for g_var in glyphs:
		var g: Dictionary = g_var
		var frid: RID = g.get("font_rid", RID())
		var fsz: int = int(g.get("font_size", 72))
		var g_idx: int = int(g.get("index", 0))
		var x_off: float = float(g.get("x_off", 0.0))
		var y_off: float = float(g.get("y_off", 0.0))
		var adv: float = float(g.get("advance", 0.0))

		if frid.is_valid() and g_idx != 0:
			var sz_key := Vector2i(fsz, outline_ts)
			var tex_idx := ts.font_get_glyph_texture_idx(frid, sz_key, g_idx)
			var g_sz := ts.font_get_glyph_size(frid, sz_key, g_idx)
			if tex_idx >= 0 and g_sz.x > 0.0 and g_sz.y > 0.0:
				var atlas := _get_atlas_entry(ts, frid, sz_key, tex_idx, atlas_cache)
				if bool(atlas.get("ok", false)):
					var g_off := ts.font_get_glyph_offset(frid, sz_key, g_idx)
					var g_uv := ts.font_get_glyph_uv_rect(frid, sz_key, g_idx)
					var dst_x0 := roundi(pen_x + x_off + g_off.x)
					var dst_y0 := roundi(baseline_y + y_off + g_off.y)
					var src_x0 := int(g_uv.position.x)
					var src_y0 := int(g_uv.position.y)
					var gw := int(g_sz.x)
					var gh := int(g_sz.y)

					var aw := int(atlas["w"])
					var ah := int(atlas["h"])
					var adata: PackedByteArray = atlas["data"]
					var stride := int(atlas["stride"])
					var a_off := int(atlas["a_off"])

					for sy in range(gh):
						var dy := dst_y0 + sy
						var ay := src_y0 + sy
						if dy < 0 or dy >= img_h or ay < 0 or ay >= ah:
							continue
						var dst_row := dy * img_w * 4
						var src_row := ay * aw * stride
						for sx in range(gw):
							var dx := dst_x0 + sx
							var ax := src_x0 + sx
							if dx < 0 or dx >= img_w or ax < 0 or ax >= aw:
								continue
							var ga_b := adata[src_row + ax * stride + a_off]
							if ga_b == 0:
								continue
							var sa := (float(ga_b) / 255.0) * src_base_a
							var doff := dst_row + dx * 4
							var da := float(buf[doff + 3]) / 255.0
							if da <= 0.0001:
								buf[doff] = clampi(roundi(src_r * 255.0), 0, 255)
								buf[doff + 1] = clampi(roundi(src_g * 255.0), 0, 255)
								buf[doff + 2] = clampi(roundi(src_b * 255.0), 0, 255)
								buf[doff + 3] = clampi(roundi(sa * 255.0), 0, 255)
							else:
								var inv_sa := 1.0 - sa
								var out_a := sa + da * inv_sa
								if out_a > 0.0001:
									var dr := float(buf[doff]) / 255.0
									var dg := float(buf[doff + 1]) / 255.0
									var db := float(buf[doff + 2]) / 255.0
									var out_r := (src_r * sa + dr * da * inv_sa) / out_a
									var out_g := (src_g * sa + dg * da * inv_sa) / out_a
									var out_b := (src_b * sa + db * da * inv_sa) / out_a
									buf[doff] = clampi(roundi(out_r * 255.0), 0, 255)
									buf[doff + 1] = clampi(roundi(out_g * 255.0), 0, 255)
									buf[doff + 2] = clampi(roundi(out_b * 255.0), 0, 255)
									buf[doff + 3] = clampi(roundi(out_a * 255.0), 0, 255)
		pen_x += adv
