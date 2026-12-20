class_name PixelMeshUnwrap
extends RefCounted

# ==============================================================================
# PixelMeshUnwrap: алгоритмы изометрической развертки UV, создания мешей и
# упаковки текстур пиксель-арта на 3D объекты карты.
# ==============================================================================

const _IO = preload("res://scripts/maps/custom_map_io.gd")
const _BrushMath = preload("res://scripts/maps/painter/pixel_brush_math.gd")
const _GameRules = preload("res://autoload/game_rules.gd")

const ATLAS_MAX_SIZE: int = 2048
const SMART_DIM_SMALL: int = 256
const SMART_DIM_MEDIUM: int = 512
const SMART_DIM_LARGE: int = 1024
const BOX_FACE_PAD: int = 2
const CHART_PAD: int = 2

static func calc_smart_canvas_max_dim(size: Vector3) -> int:
	var sx := maxf(absf(size.x), 0.01)
	var sy := maxf(absf(size.y), 0.01)
	var sz := maxf(absf(size.z), 0.01)
	var max_side := maxf(sx, maxf(sy, sz))
	var area := 2.0 * (sx * sy + sx * sz + sy * sz)
	if max_side <= 3.0 and area <= 28.0:
		return SMART_DIM_SMALL
	if max_side <= 12.0 and area <= 240.0:
		return SMART_DIM_MEDIUM
	return SMART_DIM_LARGE

static func box_pad_for_paint_v(paint_v: int) -> int:
	return BOX_FACE_PAD if paint_v >= 3 else 0

static func get_pixel_size() -> float:
	return _GameRules.PIXEL_SIZE

static func get_pixel_density() -> float:
	return _GameRules.PIXEL_DENSITY



static func is_box_type(type: String) -> bool:
	return type in ["block", "slab", "wall", "beam", "pillar", "tile"]


static func get_box_size(type: String, s: Vector3) -> Vector3:
	if type == "slab":
		return Vector3(4.0, 0.4, 4.0) * s
	elif type == "wall":
		return Vector3(4.0, 4.0, 0.4) * s
	elif type == "beam":
		return Vector3(6.0, 0.4, 0.4) * s
	elif type == "pillar":
		return Vector3(1.0, 4.0, 1.0) * s
	elif type == "tile":
		return Vector3(4.0, 0.1, 4.0) * s
	return Vector3(2.0, 2.0, 2.0) * s


static func to_flat_uv(uvs: PackedVector2Array) -> PackedFloat32Array:
	var flat := PackedFloat32Array()
	flat.resize(uvs.size() * 2)
	for i in range(uvs.size()):
		flat[i * 2] = uvs[i].x
		flat[i * 2 + 1] = uvs[i].y
	return flat


static func from_flat_uv(flat: Array) -> PackedVector2Array:
	var uvs := PackedVector2Array()
	var n := int(flat.size() / 2)
	uvs.resize(n)
	for i in range(n):
		uvs[i] = Vector2(float(flat[i * 2]), float(flat[i * 2 + 1]))
	return uvs


static func apply_flat_uvs_to_mesh(m: Mesh, flat: Array) -> Mesh:
	if m == null or m.get_surface_count() == 0:
		return m
	var arr := m.surface_get_arrays(0)
	if arr.is_empty() or arr.size() <= Mesh.ARRAY_VERTEX:
		return m
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs := from_flat_uv(flat)
	if uvs.size() != vs.size():
		return m
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


## Равномерная развёртка коробки: одинаковая плотность пикселей на всех гранях
static func calc_uniform_box_layout(size: Vector3, pad: int = BOX_FACE_PAD, max_atlas_size: int = ATLAS_MAX_SIZE, target_fill: bool = false) -> Dictionary:
	var sx := maxf(absf(size.x), 0.01)
	var sy := maxf(absf(size.y), 0.01)
	var sz := maxf(absf(size.z), 0.01)
	pad = maxi(0, pad)
	var max_cap: int = clampi(max_atlas_size, 64, ATLAS_MAX_SIZE)
	var gap_w := 5 * pad
	var gap_h := 4 * pad
	var w_m := 2.0 * (sz + sx)
	var h_m := 2.0 * sz + sy
	var avail_w := float(max_cap - gap_w)
	var avail_h := float(max_cap - gap_h)
	var d: float
	if target_fill:
		d = maxf(minf(avail_w / maxf(w_m, 0.001), avail_h / maxf(h_m, 0.001)), 0.01)
	else:
		d = get_pixel_density()
		if w_m * d > avail_w:
			d = avail_w / w_m
		if h_m * d > avail_h:
			d = avail_h / h_m
		d = maxf(d, 0.01)

	var px_x := maxi(2, int(round(sx * d)))
	var px_y := maxi(2, int(round(sy * d)))
	var px_z := maxi(2, int(round(sz * d)))

	while (2 * (px_z + px_x) + gap_w > max_cap or 2 * px_z + px_y + gap_h > max_cap) and d > 0.01:
		d = maxf(0.01, d * 0.995 - 0.01)
		px_x = maxi(2, int(round(sx * d)))
		px_y = maxi(2, int(round(sy * d)))
		px_z = maxi(2, int(round(sz * d)))

	var x0 := pad
	var x1 := x0 + px_z + pad
	var x2 := x1 + px_x + pad
	var x3 := x2 + px_z + pad
	var img_w := x3 + px_x + pad

	var y0 := pad
	var y1 := y0 + px_z + pad
	var y2 := y1 + px_y + pad
	var img_h := y2 + px_z + pad

	# 0: Top, 1: Bottom, 2: Front, 3: Back, 4: Left, 5: Right
	var r_top := Rect2i(x1, y0, px_x, px_z)
	var r_bottom := Rect2i(x1, y2, px_x, px_z)
	var r_front := Rect2i(x1, y1, px_x, px_y)
	var r_back := Rect2i(x3, y1, px_x, px_y)
	var r_left := Rect2i(x0, y1, px_z, px_y)
	var r_right := Rect2i(x2, y1, px_z, px_y)

	return {
		"img_w": img_w,
		"img_h": img_h,
		"density": d,
		"pad": pad,
		"rects": [r_top, r_bottom, r_front, r_back, r_left, r_right]
	}


static func _get_legacy_layout(img_w: int, img_h: int) -> Dictionary:
	var fw := maxi(1, int(img_w / 3))
	var fh := maxi(1, int(img_h / 2))
	var rects: Array[Rect2i] = []
	for i in range(6):
		var col := i % 3
		var row := i / 3
		rects.append(Rect2i(col * fw, row * fh, fw, fh))
	return {"img_w": img_w, "img_h": img_h, "rects": rects}


static func _resample_box_faces(src_img: Image, src_layout: Dictionary, dst_img: Image, dst_layout: Dictionary, interp: Image.Interpolation = Image.INTERPOLATE_NEAREST) -> void:
	var s_rects: Array = src_layout.get("rects", [])
	var d_rects: Array = dst_layout.get("rects", [])
	for i in range(mini(s_rects.size(), d_rects.size())):
		var sr: Rect2i = s_rects[i]
		var dr: Rect2i = d_rects[i]
		if sr.size.x <= 0 or sr.size.y <= 0 or dr.size.x <= 0 or dr.size.y <= 0:
			continue
		var clamped_x := clampi(sr.position.x, 0, src_img.get_width() - 1)
		var clamped_y := clampi(sr.position.y, 0, src_img.get_height() - 1)
		var clamped_w := clampi(sr.size.x, 1, src_img.get_width() - clamped_x)
		var clamped_h := clampi(sr.size.y, 1, src_img.get_height() - clamped_y)
		var safe_sr := Rect2i(clamped_x, clamped_y, clamped_w, clamped_h)
		var part := src_img.get_region(safe_sr)
		if part.get_width() != dr.size.x or part.get_height() != dr.size.y:
			part.resize(dr.size.x, dr.size.y, interp)
		dst_img.blit_rect(part, Rect2i(0, 0, dr.size.x, dr.size.y), dr.position)


static func _r8_to_rgba_for_remap(glow_img: Image, target_w: int, target_h: int) -> Image:
	var work := glow_img.duplicate() as Image
	if work.get_width() != target_w or work.get_height() != target_h:
		work.resize(target_w, target_h, Image.INTERPOLATE_BILINEAR)
	if work.get_format() != Image.FORMAT_RGBA8:
		work.convert(Image.FORMAT_RGBA8)
	var data: PackedByteArray = work.get_data()
	var n := data.size()
	var i := 0
	while i + 3 < n:
		data[i + 3] = data[i]
		i += 4
	work.set_data(target_w, target_h, false, Image.FORMAT_RGBA8, data)
	return work


static func _rgba_to_r8_glow_b64(rgba_img: Image, out_w: int, out_h: int) -> String:
	var gs := _BrushMath.calc_glow_size(out_w, out_h)
	var work := rgba_img.duplicate() as Image
	if work.get_width() != gs.x or work.get_height() != gs.y:
		work.resize(gs.x, gs.y, Image.INTERPOLATE_BILINEAR)
	if work.get_format() != Image.FORMAT_R8:
		work.convert(Image.FORMAT_R8)
	return _IO.encode_paint_glow_image(work)


static func resample_painted_object(od: Dictionary, new_size: Vector3, old_size: Vector3) -> void:
	var paint_b64: String = _IO.get_paint_b64(od)
	if paint_b64.is_empty():
		return
	var buf := Marshalls.base64_to_raw(paint_b64)
	if buf.is_empty():
		return
	var old_img := _IO.decode_paint_image_bytes(buf)
	if old_img == null:
		return
	var old_glow_b64: String = _IO.get_paint_glow_b64(od)
	var old_glow: Image = null
	if not old_glow_b64.is_empty():
		old_glow = _IO.decode_paint_glow_image_bytes(Marshalls.base64_to_raw(old_glow_b64))
	var oty := str(od.get("type", "block"))
	if is_box_type(oty):
		var old_layout: Dictionary
		var pv := int(od.get("paint_v", 1))
		if pv >= 4:
			var old_max_dim := int(od.get("paint_max_dim", calc_smart_canvas_max_dim(old_size)))
			old_layout = calc_uniform_box_layout(old_size, box_pad_for_paint_v(pv), old_max_dim, true)
		elif pv >= 2:
			old_layout = calc_uniform_box_layout(old_size, box_pad_for_paint_v(pv))
		else:
			old_layout = _get_legacy_layout(old_img.get_width(), old_img.get_height())
		var is_new_fmt: bool = pv >= 4 or od.has("paint_webp") or _IO.is_paint_layered(od)
		var new_max_dim := calc_smart_canvas_max_dim(new_size) if is_new_fmt else ATLAS_MAX_SIZE
		var new_layout := calc_uniform_box_layout(new_size, BOX_FACE_PAD, new_max_dim, is_new_fmt)
		var new_img := Image.create(new_layout["img_w"], new_layout["img_h"], false, Image.FORMAT_RGBA8)
		new_img.fill(Color(0, 0, 0, 0))
		var flt: String = _IO.get_paint_filter(od)
		var interp: Image.Interpolation = Image.INTERPOLATE_BILINEAR if flt == "linear" else Image.INTERPOLATE_NEAREST
		_resample_box_faces(old_img, old_layout, new_img, new_layout, interp)
		if old_glow != null:
			var src_glow_full := _r8_to_rgba_for_remap(old_glow, old_img.get_width(), old_img.get_height())
			var dst_glow_full := Image.create(new_layout["img_w"], new_layout["img_h"], false, Image.FORMAT_RGBA8)
			dst_glow_full.fill(Color(0, 0, 0, 0))
			_resample_box_faces(src_glow_full, old_layout, dst_glow_full, new_layout, Image.INTERPOLATE_BILINEAR)
			var new_glow_b64 := _rgba_to_r8_glow_b64(dst_glow_full, new_layout["img_w"], new_layout["img_h"])
			if not new_glow_b64.is_empty():
				od["paint_glow_webp"] = new_glow_b64
			else:
				od.erase("paint_glow_webp")
		if is_new_fmt:
			var enc: Dictionary = _IO.encode_paint_image(new_img, flt)
			if not enc.is_empty():
				if str(enc["key"]) == "paint_webp":
					od["paint_webp"] = str(enc["b64"])
					od.erase("paint_png")
				else:
					od["paint_png"] = str(enc["b64"])
			od["paint_v"] = 4
			od["paint_max_dim"] = new_max_dim
			od["paint_filter"] = flt
			od["paint_layered"] = true
		else:
			var png_bytes := new_img.save_png_to_buffer()
			od["paint_png"] = Marshalls.raw_to_base64(png_bytes)
			od["paint_v"] = 3
		od["paint_size"] = [new_size.x, new_size.y, new_size.z]
		od["paint_box"] = true
		od["paint_unwrapped"] = true


static func create_unwrapped_box_mesh(mesh_size: Vector3, layout_size: Vector3 = Vector3.ZERO, pad: int = BOX_FACE_PAD, max_atlas_size: int = ATLAS_MAX_SIZE, target_fill: bool = false) -> ArrayMesh:
	var target_layout_size := mesh_size if layout_size.length_squared() < 0.001 else layout_size
	var layout := calc_uniform_box_layout(target_layout_size, pad, max_atlas_size, target_fill)
	var img_w_f := float(layout["img_w"])
	var img_h_f := float(layout["img_h"])

	var h := mesh_size * 0.5
	var am := ArrayMesh.new()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var face_defs = [
		# 0: Top (+Y)
		{"n": Vector3.UP, "v": [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]},
		# 1: Bottom (-Y)
		{"n": Vector3.DOWN, "v": [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z)]},
		# 2: Front (+Z)
		{"n": Vector3.BACK, "v": [Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]},
		# 3: Back (-Z)
		{"n": Vector3.FORWARD, "v": [Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z)]},
		# 4: Left (-X)
		{"n": Vector3.LEFT, "v": [Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, -h.y, -h.z)]},
		# 5: Right (+X)
		{"n": Vector3.RIGHT, "v": [Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z)]},
	]

	for i in range(6):
		var f: Dictionary = face_defs[i]
		var rect: Rect2i = layout["rects"][i]
		var u0: float = float(rect.position.x) / img_w_f
		var u1: float = float(rect.position.x + rect.size.x) / img_w_f
		var v0: float = float(rect.position.y) / img_h_f
		var v1: float = float(rect.position.y + rect.size.y) / img_h_f

		var base_idx: int = verts.size()
		for vi in f["v"]:
			verts.append(vi)
			norms.append(f["n"])

		uvs.append(Vector2(u0, v0))
		uvs.append(Vector2(u1, v0))
		uvs.append(Vector2(u1, v1))
		uvs.append(Vector2(u0, v1))

		indices.append(base_idx + 0)
		indices.append(base_idx + 1)
		indices.append(base_idx + 2)
		indices.append(base_idx + 0)
		indices.append(base_idx + 2)
		indices.append(base_idx + 3)

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


## Расширяет покрашенные пиксели (RGBA) в padding вокруг UV-чартов (uv_mask: 1=внутри, 2=край, 0=padding)
static func dilate_uv_padding_bytes(bytes: PackedByteArray, w: int, h: int, uv_mask: PackedByteArray, radius: int = 4) -> PackedByteArray:
	var total := w * h
	if w <= 0 or h <= 0 or radius <= 0 or uv_mask.size() != total or bytes.size() != total * 4:
		return bytes
	var cur := bytes.duplicate()
	for idx in range(total):
		if uv_mask[idx] == 0:
			var p := idx * 4
			cur[p] = 0
			cur[p + 1] = 0
			cur[p + 2] = 0
			cur[p + 3] = 0

	var queued := PackedByteArray()
	queued.resize(total)
	queued.fill(0)
	var frontier := PackedInt32Array()

	for y in range(h):
		var row_off := y * w
		for x in range(w):
			var idx := row_off + x
			if cur[idx * 4 + 3] == 0:
				continue
			for dy in range(-1, 2):
				var ny := y + dy
				if ny < 0 or ny >= h:
					continue
				var nrow := ny * w
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx := x + dx
					if nx < 0 or nx >= w:
						continue
					var nidx := nrow + nx
					if queued[nidx] == 0 and uv_mask[nidx] != 1 and cur[nidx * 4 + 3] == 0:
						queued[nidx] = 1
						frontier.append(nidx)

	if frontier.is_empty():
		return cur

	var nxt := cur.duplicate()
	var dxs: Array[int] = [-1, 1, 0, 0, -1, 1, -1, 1]
	var dys: Array[int] = [0, 0, -1, 1, -1, -1, 1, 1]
	var dws: Array[int] = [2, 2, 2, 2, 1, 1, 1, 1]

	for _step in range(radius):
		if frontier.is_empty():
			break
		var filled_indices := PackedInt32Array()
		var next_frontier := PackedInt32Array()
		for idx in frontier:
			var x := idx % w
			var y := int(idx / w)
			var sr := 0
			var sg := 0
			var sb := 0
			var sa := 0
			var sw := 0
			for k in range(8):
				var nx := x + dxs[k]
				var ny := y + dys[k]
				if nx < 0 or nx >= w or ny < 0 or ny >= h:
					continue
				var nidx := ny * w + nx
				var noff := nidx * 4
				var na := cur[noff + 3]
				if na > 0:
					var wt := dws[k]
					sr += cur[noff] * wt
					sg += cur[noff + 1] * wt
					sb += cur[noff + 2] * wt
					sa += na * wt
					sw += wt
			if sw > 0:
				var off := idx * 4
				nxt[off] = clampi(roundi(float(sr) / float(sw)), 0, 255)
				nxt[off + 1] = clampi(roundi(float(sg) / float(sw)), 0, 255)
				nxt[off + 2] = clampi(roundi(float(sb) / float(sw)), 0, 255)
				nxt[off + 3] = clampi(roundi(float(sa) / float(sw)), 0, 255)
				filled_indices.append(idx)
				for k in range(8):
					var nx := x + dxs[k]
					var ny := y + dys[k]
					if nx < 0 or nx >= w or ny < 0 or ny >= h:
						continue
					var nidx := ny * w + nx
					if queued[nidx] == 0 and uv_mask[nidx] != 1 and cur[nidx * 4 + 3] == 0:
						queued[nidx] = 1
						next_frontier.append(nidx)
		if filled_indices.is_empty():
			break
		for fidx in filled_indices:
			var off := fidx * 4
			cur[off] = nxt[off]
			cur[off + 1] = nxt[off + 1]
			cur[off + 2] = nxt[off + 2]
			cur[off + 3] = nxt[off + 3]
		frontier = next_frontier
	return cur


## Обёртка dilation padding для Image
static func dilate_uv_padding(img: Image, uv_mask: PackedByteArray, radius: int = 4) -> void:
	if img == null or img.is_empty() or radius <= 0:
		return
	var w := img.get_width()
	var h := img.get_height()
	if uv_mask.size() != w * h:
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var out_bytes := dilate_uv_padding_bytes(img.get_data(), w, h, uv_mask, radius)
	img.set_data(w, h, false, Image.FORMAT_RGBA8, out_bytes)


## Копирует RGB в прозрачные соседние пиксели (alpha остаётся 0) перед сжатием WebP и генерацией мипмапов
static func bleed_transparent_rgb(img: Image, passes: int = 2) -> void:
	if img == null or img.is_empty() or passes <= 0:
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var total := w * h
	var data := img.get_data()
	if data.size() != total * 4:
		return

	var has_rgb := PackedByteArray()
	has_rgb.resize(total)
	for idx in range(total):
		has_rgb[idx] = 1 if data[idx * 4 + 3] > 0 else 0

	var queued := PackedByteArray()
	queued.resize(total)
	queued.fill(0)
	var frontier := PackedInt32Array()

	for y in range(h):
		var row_off := y * w
		for x in range(w):
			var idx := row_off + x
			if has_rgb[idx] == 0:
				continue
			for dy in range(-1, 2):
				var ny := y + dy
				if ny < 0 or ny >= h:
					continue
				var nrow := ny * w
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx := x + dx
					if nx < 0 or nx >= w:
						continue
					var nidx := nrow + nx
					if queued[nidx] == 0 and has_rgb[nidx] == 0:
						queued[nidx] = 1
						frontier.append(nidx)

	if frontier.is_empty():
		return

	var nxt := data.duplicate()
	var dxs: Array[int] = [-1, 1, 0, 0, -1, 1, -1, 1]
	var dys: Array[int] = [0, 0, -1, 1, -1, -1, 1, 1]
	var dws: Array[int] = [2, 2, 2, 2, 1, 1, 1, 1]
	var any_changed := false

	for _pass in range(passes):
		if frontier.is_empty():
			break
		var filled_indices := PackedInt32Array()
		var next_frontier := PackedInt32Array()
		for idx in frontier:
			var x := idx % w
			var y := int(idx / w)
			var sr := 0
			var sg := 0
			var sb := 0
			var sw := 0
			for k in range(8):
				var nx := x + dxs[k]
				var ny := y + dys[k]
				if nx < 0 or nx >= w or ny < 0 or ny >= h:
					continue
				var nidx := ny * w + nx
				if has_rgb[nidx] == 1:
					var noff := nidx * 4
					var wt := dws[k]
					sr += data[noff] * wt
					sg += data[noff + 1] * wt
					sb += data[noff + 2] * wt
					sw += wt
			if sw > 0:
				var off := idx * 4
				nxt[off] = clampi(roundi(float(sr) / float(sw)), 0, 255)
				nxt[off + 1] = clampi(roundi(float(sg) / float(sw)), 0, 255)
				nxt[off + 2] = clampi(roundi(float(sb) / float(sw)), 0, 255)
				filled_indices.append(idx)
				for k in range(8):
					var nx := x + dxs[k]
					var ny := y + dys[k]
					if nx < 0 or nx >= w or ny < 0 or ny >= h:
						continue
					var nidx := ny * w + nx
					if queued[nidx] == 0 and has_rgb[nidx] == 0:
						queued[nidx] = 1
						next_frontier.append(nidx)
		if filled_indices.is_empty():
			break
		any_changed = true
		for fidx in filled_indices:
			var off := fidx * 4
			data[off] = nxt[off]
			data[off + 1] = nxt[off + 1]
			data[off + 2] = nxt[off + 2]
			has_rgb[fidx] = 1
		frontier = next_frontier

	if any_changed:
		img.set_data(w, h, false, Image.FORMAT_RGBA8, data)


## Извлекает исходные нормали вершин меша в порядке triangle-soup (`get_faces()`) с fallback на плоские нормали треугольников
static func extract_expanded_normals(source_mesh: Mesh, raw_faces: PackedVector3Array) -> PackedVector3Array:
	var count := raw_faces.size()
	var out_normals := PackedVector3Array()
	if count < 3:
		return out_normals
	out_normals.resize(count)
	var tri_count := int(count / 3)

	var extracted := PackedVector3Array()
	if source_mesh != null and source_mesh.get_surface_count() > 0:
		for surf_i in range(source_mesh.get_surface_count()):
			var s_arr := source_mesh.surface_get_arrays(surf_i)
			if s_arr.size() <= Mesh.ARRAY_VERTEX or not (s_arr[Mesh.ARRAY_VERTEX] is PackedVector3Array):
				continue
			var s_verts: PackedVector3Array = s_arr[Mesh.ARRAY_VERTEX]
			if s_verts.is_empty():
				continue
			var s_norms: PackedVector3Array = s_arr[Mesh.ARRAY_NORMAL] if (s_arr.size() > Mesh.ARRAY_NORMAL and s_arr[Mesh.ARRAY_NORMAL] is PackedVector3Array) else PackedVector3Array()
			var s_idxs: PackedInt32Array = s_arr[Mesh.ARRAY_INDEX] if (s_arr.size() > Mesh.ARRAY_INDEX and s_arr[Mesh.ARRAY_INDEX] is PackedInt32Array) else PackedInt32Array()
			if s_idxs.size() > 0:
				var base_off := extracted.size()
				extracted.resize(base_off + s_idxs.size())
				for k in range(s_idxs.size()):
					var vi := s_idxs[k]
					extracted[base_off + k] = s_norms[vi] if (vi >= 0 and vi < s_norms.size()) else Vector3.ZERO
			elif s_norms.size() == s_verts.size():
				extracted.append_array(s_norms)
			else:
				var base_off := extracted.size()
				extracted.resize(base_off + s_verts.size())
				for k in range(s_verts.size()):
					extracted[base_off + k] = Vector3.ZERO

	var has_extracted := extracted.size() == count
	for t in range(tri_count):
		var i0 := t * 3
		var i1 := t * 3 + 1
		var i2 := t * 3 + 2
		var v0 := raw_faces[i0]
		var v1 := raw_faces[i1]
		var v2 := raw_faces[i2]
		var fn := (v2 - v0).cross(v1 - v0)
		var flat_n := fn.normalized() if fn.length_squared() > 1e-12 else Vector3.UP
		if has_extracted:
			for k in range(3):
				var en := extracted[i0 + k]
				out_normals[i0 + k] = en.normalized() if en.length_squared() > 1e-12 else flat_n
		else:
			out_normals[i0] = flat_n
			out_normals[i1] = flat_n
			out_normals[i2] = flat_n
	return out_normals


## Изометрическая развёртка сложных фигур по граням с поддержкой умного авто-холста
static func unwrap_mesh_charts(source_mesh: Mesh, max_atlas_size: int = ATLAS_MAX_SIZE, smart_fit: bool = false) -> Dictionary:
	var am := ArrayMesh.new()
	var def_density: float = get_pixel_density()
	if source_mesh == null or source_mesh.get_surface_count() == 0:
		return {"mesh": am, "img_w": 64, "img_h": 64, "uvs": PackedVector2Array(), "density": def_density}

	var raw_faces := source_mesh.get_faces()
	if raw_faces.size() < 3:
		return {"mesh": am, "img_w": 64, "img_h": 64, "uvs": PackedVector2Array(), "density": def_density}

	var tri_count := int(raw_faces.size() / 3)
	var tri_normals := PackedVector3Array()
	tri_normals.resize(tri_count)

	# 1. Расчёт нормалей каждого треугольника (наружу: Plane(v0, v1, v2).normal = (v2 - v0).cross(v1 - v0))
	for t in range(tri_count):
		var v0 := raw_faces[t * 3]
		var v1 := raw_faces[t * 3 + 1]
		var v2 := raw_faces[t * 3 + 2]
		var fn := (v2 - v0).cross(v1 - v0)
		if fn.length_squared() > 1e-12:
			tri_normals[t] = fn.normalized()
		else:
			tri_normals[t] = Vector3.UP

	# 2. Индекс вершин для поиска смежных треугольников
	var v_to_tris := {}
	for t in range(tri_count):
		for vi in range(3):
			var v := raw_faces[t * 3 + vi]
			var qkey := Vector3i(roundi(v.x * 200.0), roundi(v.y * 200.0), roundi(v.z * 200.0))
			if not v_to_tris.has(qkey):
				v_to_tris[qkey] = []
			v_to_tris[qkey].append(t)

	# 3. Группировка треугольников в чарты (связанные плоские грани без сильного изгиба)
	var visited := PackedByteArray()
	visited.resize(tri_count)
	visited.fill(0)

	var charts: Array[Dictionary] = []

	for t in range(tri_count):
		if visited[t] == 1:
			continue
		visited[t] = 1
		var chart_tris: Array[int] = [t]
		var seed_norm := tri_normals[t]
		var chart_norm_sum := seed_norm
		var queue: Array[int] = [t]

		while not queue.is_empty():
			var curr: int = queue.pop_back()
			var neighbors := {}
			for vi in range(3):
				var v := raw_faces[curr * 3 + vi]
				var qkey := Vector3i(roundi(v.x * 200.0), roundi(v.y * 200.0), roundi(v.z * 200.0))
				if v_to_tris.has(qkey):
					for other_t in v_to_tris[qkey]:
						if other_t != curr and visited[other_t] == 0:
							neighbors[other_t] = neighbors.get(other_t, 0) + 1

			for adj in neighbors.keys():
				if neighbors[adj] >= 2 and visited[adj] == 0:
					# Проверяем как угол к начальной нормали чарта, так и к соседу, чтобы избежать скручивания и сжатия пикселей
					if tri_normals[adj].dot(seed_norm) >= 0.92 and tri_normals[adj].dot(tri_normals[curr]) >= 0.94:
						visited[adj] = 1
						chart_tris.append(adj)
						chart_norm_sum += tri_normals[adj]
						queue.append(adj)

		charts.append({
			"tris": chart_tris,
			"normal": chart_norm_sum.normalized() if chart_norm_sum.length_squared() > 1e-12 else seed_norm
		})

	# 4. Проекция каждого чарта на ортонормированный касательный базис (U, V)
	var atlas_cap: int = clampi(max_atlas_size, 64, ATLAS_MAX_SIZE)
	var chart_projected := []
	var density: float = get_pixel_density() # фиксированный размер: 1/10 дрона (~28.57 px/м)
	var max_span := 0.0
	var sum_m2 := 0.0

	for ch in charts:
		var n: Vector3 = ch["normal"]
		var u_axis: Vector3
		var v_axis: Vector3

		if absf(n.y) > 0.92:
			u_axis = Vector3.RIGHT
			v_axis = Vector3(0.0, 0.0, signf(n.y))
		else:
			u_axis = Vector3(-n.z, 0.0, n.x).normalized()
			v_axis = n.cross(u_axis).normalized()

		var min_u := INF
		var max_u := -INF
		var min_v := INF
		var max_v := -INF

		var tris: Array = ch["tris"]
		var pts_2d: Array[Vector2] = []
		pts_2d.resize(tris.size() * 3)

		for ti in range(tris.size()):
			var orig_t: int = tris[ti]
			for k in range(3):
				var p3: Vector3 = raw_faces[orig_t * 3 + k]
				var u_val := p3.dot(u_axis)
				var v_val := -p3.dot(v_axis)
				pts_2d[ti * 3 + k] = Vector2(u_val, v_val)
				min_u = minf(min_u, u_val)
				max_u = maxf(max_u, u_val)
				min_v = minf(min_v, v_val)
				max_v = maxf(max_v, v_val)

		var span_u := maxf(max_u - min_u, 0.005)
		var span_v := maxf(max_v - min_v, 0.005)
		max_span = maxf(max_span, maxf(span_u, span_v))
		sum_m2 += span_u * span_v

		chart_projected.append({
			"tris": tris,
			"pts_2d": pts_2d,
			"min_u": min_u,
			"span_u": span_u,
			"min_v": min_v,
			"span_v": span_v,
			"px_w": 2,
			"px_h": 2,
			"rect": Rect2i()
		})

	var max_usable := float(atlas_cap - 2 * CHART_PAD)
	if smart_fit:
		density = sqrt((float(atlas_cap * atlas_cap) * 0.72) / maxf(sum_m2, 0.0001))
		if max_span > 0.0 and max_span * density > max_usable:
			density = maxf(0.05, max_usable / max_span)
	elif max_span > 0.0 and max_span * density > max_usable:
		density = maxf(0.05, max_usable / max_span)

	# 5. Упаковка чартов (Shelf packing) с отступом 2 px и равномерным снижением плотности при переполнении
	chart_projected.sort_custom(func(a, b): return float(a["span_v"]) > float(b["span_v"]))

	var pad := CHART_PAD
	var max_packed_x := pad
	var max_packed_y := pad
	for _iter in range(16):
		var total_area := 0.0
		var max_cw := 2 + 2 * pad
		for ch in chart_projected:
			var cw := maxi(2, roundi(float(ch["span_u"]) * density))
			var ch_h := maxi(2, roundi(float(ch["span_v"]) * density))
			ch["px_w"] = cw
			ch["px_h"] = ch_h
			total_area += float((cw + pad) * (ch_h + pad))
			max_cw = maxi(max_cw, cw + 2 * pad)

		var est_w := maxi(max_cw, int(ceil(sqrt(total_area) * 1.15)) + pad)
		var target_w := clampi(((est_w + 15) / 16) * 16, 64, atlas_cap)

		var cur_x := pad
		var cur_y := pad
		var shelf_h := 0
		max_packed_x = pad
		max_packed_y = pad

		for ch in chart_projected:
			var cw: int = ch["px_w"]
			var ch_h: int = ch["px_h"]
			if cur_x + cw + pad > target_w and cur_x > pad:
				cur_x = pad
				cur_y += shelf_h + pad
				shelf_h = 0
			ch["rect"] = Rect2i(cur_x, cur_y, cw, ch_h)
			cur_x += cw + pad
			shelf_h = maxi(shelf_h, ch_h)
			max_packed_x = maxi(max_packed_x, ch["rect"].position.x + cw + pad)
			max_packed_y = maxi(max_packed_y, ch["rect"].position.y + ch_h + pad)

		if max_packed_x <= atlas_cap and max_packed_y <= atlas_cap:
			break
		var over := maxf(float(max_packed_x) / float(atlas_cap), float(max_packed_y) / float(atlas_cap))
		var shrink := minf(0.85, (1.0 / sqrt(over)) * 0.92)
		var next_d := maxf(0.05, density * shrink)
		if is_equal_approx(next_d, density):
			break
		density = next_d

	var img_w: int
	var img_h: int
	if max_packed_x <= atlas_cap and max_packed_y <= atlas_cap:
		img_w = clampi(((max_packed_x + 15) / 16) * 16, 64, atlas_cap)
		img_h = clampi(((max_packed_y + 15) / 16) * 16, 64, atlas_cap)
	else:
		img_w = atlas_cap
		img_h = atlas_cap
		var sx := float(atlas_cap) / float(maxi(1, max_packed_x))
		var sy := float(atlas_cap) / float(maxi(1, max_packed_y))
		for ch in chart_projected:
			var r: Rect2i = ch["rect"]
			ch["rect"] = Rect2i(
				int(floor(float(r.position.x) * sx)),
				int(floor(float(r.position.y) * sy)),
				maxi(1, int(floor(float(r.size.x) * sx))),
				maxi(1, int(floor(float(r.size.y) * sy)))
			)
	var img_w_f := float(img_w)
	var img_h_f := float(img_h)

	# 6. Сборка неиндексированного меша и UV
	var out_verts: PackedVector3Array = raw_faces.duplicate()
	var out_normals := extract_expanded_normals(source_mesh, out_verts)
	var out_uvs := PackedVector2Array()
	out_uvs.resize(tri_count * 3)

	for ch in chart_projected:
		var tris: Array = ch["tris"]
		var pts_2d: Array[Vector2] = ch["pts_2d"]
		var r: Rect2i = ch["rect"]
		var r_pos_x := float(r.position.x)
		var r_pos_y := float(r.position.y)
		var r_w := float(r.size.x)
		var r_h := float(r.size.y)
		var min_u: float = ch["min_u"]
		var span_u: float = ch["span_u"]
		var min_v: float = ch["min_v"]
		var span_v: float = ch["span_v"]

		for ti in range(tris.size()):
			var orig_t: int = tris[ti]
			for k in range(3):
				var p2: Vector2 = pts_2d[ti * 3 + k]
				var u_norm := clampf((p2.x - min_u) / span_u, 0.0, 1.0)
				var v_norm := clampf((p2.y - min_v) / span_v, 0.0, 1.0)
				var uv_global := Vector2(
					clampf((r_pos_x + u_norm * r_w) / img_w_f, 0.0, 1.0),
					clampf((r_pos_y + v_norm * r_h) / img_h_f, 0.0, 1.0)
				)
				var dst_idx: int = orig_t * 3 + k
				out_uvs[dst_idx] = uv_global

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_NORMAL] = out_normals
	arrays[Mesh.ARRAY_TEX_UV] = out_uvs
	if source_mesh is ArrayMesh and (source_mesh as ArrayMesh).get_surface_count() > 0:
		var s_arr := (source_mesh as ArrayMesh).surface_get_arrays(0)
		if s_arr.size() > Mesh.ARRAY_COLOR and s_arr[Mesh.ARRAY_COLOR] is PackedColorArray:
			var s_cols: PackedColorArray = s_arr[Mesh.ARRAY_COLOR]
			if s_cols.size() == raw_faces.size():
				arrays[Mesh.ARRAY_COLOR] = s_cols
			elif s_arr.size() > Mesh.ARRAY_INDEX and s_arr[Mesh.ARRAY_INDEX] is PackedInt32Array:
				var s_idxs: PackedInt32Array = s_arr[Mesh.ARRAY_INDEX]
				if s_idxs.size() == raw_faces.size():
					var exp_cols := PackedColorArray()
					exp_cols.resize(raw_faces.size())
					for idx_i in range(raw_faces.size()):
						var ci: int = s_idxs[idx_i]
						exp_cols[idx_i] = s_cols[ci] if ci < s_cols.size() else Color.WHITE
					arrays[Mesh.ARRAY_COLOR] = exp_cols

	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {
		"mesh": am,
		"img_w": img_w,
		"img_h": img_h,
		"uvs": out_uvs,
		"density": density,
		"charts": chart_projected
	}


## Создание меша деформированного/слепленного объекта (carved) с сохранением его геометрии и UV рисунка
static func create_unwrapped_carved_mesh(raw_v: Variant, flat_uvs: Variant) -> ArrayMesh:
	var am := ArrayMesh.new()
	var vs := _IO.opt2_flat_to_soup(raw_v)
	if vs.size() < 3:
		return am
	var uvs: PackedVector2Array
	if flat_uvs is Array or flat_uvs is PackedFloat32Array:
		uvs = from_flat_uv(flat_uvs)
	var tn := int(vs.size() / 3)
	var norms := PackedVector3Array()
	norms.resize(vs.size())
	for t in range(tn):
		var v0 := vs[t * 3]
		var v1 := vs[t * 3 + 1]
		var v2 := vs[t * 3 + 2]
		var nn := Plane(v0, v1, v2).normal
		if nn.length_squared() < 1e-12:
			nn = Vector3.UP
		norms[t * 3] = nn
		norms[t * 3 + 1] = nn
		norms[t * 3 + 2] = nn
	if tn > 12:
		var norm_map := {}
		for t in range(tn):
			var a := vs[t * 3]
			var b := vs[t * 3 + 1]
			var c := vs[t * 3 + 2]
			var fn := (c - a).cross(b - a)
			if fn.length_squared() > 1e-12:
				fn = fn.normalized()
				norm_map[a] = norm_map.get(a, Vector3.ZERO) + fn
				norm_map[b] = norm_map.get(b, Vector3.ZERO) + fn
				norm_map[c] = norm_map.get(c, Vector3.ZERO) + fn
		for i in range(vs.size()):
			var vn: Vector3 = norm_map.get(vs[i], norms[i])
			if vn.length_squared() > 1e-12:
				norms[i] = vn.normalized()
	if uvs.size() != vs.size():
		var tmp_arr := []
		tmp_arr.resize(Mesh.ARRAY_MAX)
		tmp_arr[Mesh.ARRAY_VERTEX] = vs
		tmp_arr[Mesh.ARRAY_NORMAL] = norms
		var tmp_m := ArrayMesh.new()
		tmp_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp_arr)
		var unwrap_res := unwrap_mesh_charts(tmp_m)
		uvs = unwrap_res["uvs"]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## Создание масштабированного неиндексированного меша сложной фигуры с сохранением точных UV рисунка
static func create_unwrapped_complex_mesh(type: String, s: Vector3, flat_uvs: Variant, obj: Dictionary = {}) -> ArrayMesh:
	var am := ArrayMesh.new()
	if type == "carved":
		return am
	var base_m: Mesh = null
	if type == "text" and not obj.is_empty():
		base_m = _IO.make_text_mesh(obj)
	elif type == "text":
		base_m = _IO.make_text_mesh({"scale": [s.x, s.y, s.z], "text": "Text"})
	elif type == "baked":
		base_m = _IO.make_baked_base_mesh(obj, s)
	elif type == "inst":
		base_m = _IO.make_inst_base_mesh(obj, s)
	elif type == "pipe":
		base_m = _IO.make_pipe_mesh(s, _IO.pipe_wall_of(obj))
	else:
		base_m = _IO.make_mesh(type, s)
	if base_m == null or base_m.get_surface_count() == 0:
		return am
	var raw_faces := base_m.get_faces()
	if raw_faces.is_empty():
		return am
	var uvs: PackedVector2Array
	if flat_uvs is Array or flat_uvs is PackedFloat32Array:
		uvs = from_flat_uv(flat_uvs)
	if uvs.size() != raw_faces.size():
		var unwrap_res := unwrap_mesh_charts(base_m)
		if not obj.is_empty():
			var new_uvs: PackedVector2Array = unwrap_res.get("uvs", PackedVector2Array())
			if new_uvs.size() == raw_faces.size():
				obj["paint_uv"] = to_flat_uv(new_uvs)
				obj["paint_unwrapped"] = true
				obj["paint_v"] = 2
				var aabb := base_m.get_aabb()
				obj["paint_size"] = [aabb.size.x, aabb.size.y, aabb.size.z]
		return unwrap_res["mesh"] as ArrayMesh

	var norms := extract_expanded_normals(base_m, raw_faces)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = raw_faces
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if base_m is ArrayMesh and (base_m as ArrayMesh).get_surface_count() > 0:
		var s_arr := (base_m as ArrayMesh).surface_get_arrays(0)
		if s_arr.size() > Mesh.ARRAY_COLOR and s_arr[Mesh.ARRAY_COLOR] is PackedColorArray:
			var s_cols: PackedColorArray = s_arr[Mesh.ARRAY_COLOR]
			if s_cols.size() == raw_faces.size():
				arrays[Mesh.ARRAY_COLOR] = s_cols
			elif s_arr.size() > Mesh.ARRAY_INDEX and s_arr[Mesh.ARRAY_INDEX] is PackedInt32Array:
				var s_idxs: PackedInt32Array = s_arr[Mesh.ARRAY_INDEX]
				if s_idxs.size() == raw_faces.size():
					var exp_cols := PackedColorArray()
					exp_cols.resize(raw_faces.size())
					for idx_i in range(raw_faces.size()):
						var ci: int = s_idxs[idx_i]
						exp_cols[idx_i] = s_cols[ci] if ci < s_cols.size() else Color.WHITE
					arrays[Mesh.ARRAY_COLOR] = exp_cols
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## Извлекает текущие вершины (triangle soup) и их покрасочные UV из меша/словаря объекта
static func extract_object_paint_soup(o: Dictionary, mi: MeshInstance3D = null) -> Dictionary:
	var has_paint := _IO.has_own_paint_data(o)
	var vs := PackedVector3Array()
	var uvs := PackedVector2Array()
	var ty := str(o.get("type", "block"))
	var sc := _IO.vec3(o.get("scale"), Vector3.ONE)
	var pv := int(o.get("paint_v", 2))
	var pv_pad := box_pad_for_paint_v(pv)
	var is_smart := pv >= 4
	var m: Mesh = null
	if mi != null and mi.mesh != null:
		m = mi.mesh
	elif ty == "carved" and o.has("v"):
		m = create_unwrapped_carved_mesh(o.get("v"), o.get("paint_uv", []))
	elif has_paint and is_box_type(ty):
		var bsz := get_box_size(ty, sc)
		var psz := bsz
		if o.has("paint_size"):
			psz = _IO.vec3(o["paint_size"], bsz)
		var max_d := int(o.get("paint_max_dim", calc_smart_canvas_max_dim(psz))) if is_smart else ATLAS_MAX_SIZE
		m = create_unwrapped_box_mesh(bsz, psz, pv_pad, max_d, is_smart)
	elif ty == "text":
		m = _IO.make_text_mesh(o)
	elif ty == "pipe":
		m = _IO.make_pipe_mesh(sc, _IO.pipe_wall_of(o))
	elif ty == "baked":
		m = _IO.make_baked_base_mesh(o, sc)
	elif ty == "inst":
		m = _IO.make_inst_base_mesh(o, sc)
	else:
		m = _IO.make_mesh(ty, sc)

	if m == null or m.get_surface_count() == 0:
		return {"verts": vs, "uvs": uvs, "has_paint": false}

	vs = m.get_faces()
	if not has_paint or vs.size() < 3:
		return {"verts": vs, "uvs": uvs, "has_paint": false}

	var raw_uv = o.get("paint_uv", [])
	if (raw_uv is Array or raw_uv is PackedFloat32Array) and raw_uv.size() == vs.size() * 2:
		uvs = from_flat_uv(raw_uv)
		return {"verts": vs, "uvs": uvs, "has_paint": true}

	if is_box_type(ty) and ty != "carved":
		var bsz := get_box_size(ty, sc)
		var psz := bsz
		if o.has("paint_size"):
			psz = _IO.vec3(o["paint_size"], bsz)
		var max_d2 := int(o.get("paint_max_dim", calc_smart_canvas_max_dim(psz))) if is_smart else ATLAS_MAX_SIZE
		var bm := create_unwrapped_box_mesh(bsz, psz, pv_pad, max_d2, is_smart)
		var barr := bm.surface_get_arrays(0)
		var s_verts: PackedVector3Array = barr[Mesh.ARRAY_VERTEX]
		var s_uvs: PackedVector2Array = barr[Mesh.ARRAY_TEX_UV]
		var idxs: PackedInt32Array = barr[Mesh.ARRAY_INDEX]
		vs.resize(idxs.size())
		uvs.resize(idxs.size())
		for k in range(idxs.size()):
			var vi: int = idxs[k]
			vs[k] = s_verts[vi]
			uvs[k] = s_uvs[vi]
		return {"verts": vs, "uvs": uvs, "has_paint": true}

	var arr := m.surface_get_arrays(0)
	if arr.size() > Mesh.ARRAY_TEX_UV and arr[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
		var s_uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] is PackedInt32Array and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() == vs.size():
			var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			uvs.resize(idxs.size())
			for k in range(idxs.size()):
				uvs[k] = s_uvs[idxs[k]]
		elif s_uvs.size() == vs.size():
			uvs = s_uvs
	return {"verts": vs, "uvs": uvs, "has_paint": uvs.size() == vs.size()}


# Ближайшая точка на 2D-треугольнике: Vector4(b0, b1, b2, dist_sq)
static func _closest_bary_on_tri_2d(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector4:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return Vector4(1.0, 0.0, 0.0, p.distance_squared_to(a))

	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return Vector4(0.0, 1.0, 0.0, p.distance_squared_to(b))

	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var denom_ab := d1 - d3
		var v := clampf(d1 / denom_ab, 0.0, 1.0) if absf(denom_ab) > 1e-12 else 0.0
		var closest_ab := a + ab * v
		return Vector4(1.0 - v, v, 0.0, p.distance_squared_to(closest_ab))

	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return Vector4(0.0, 0.0, 1.0, p.distance_squared_to(c))

	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var denom_ac := d2 - d6
		var w := clampf(d2 / denom_ac, 0.0, 1.0) if absf(denom_ac) > 1e-12 else 0.0
		var closest_ac := a + ac * w
		return Vector4(1.0 - w, 0.0, w, p.distance_squared_to(closest_ac))

	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var denom_bc := (d4 - d3) + (d5 - d6)
		var w_bc := clampf((d4 - d3) / denom_bc, 0.0, 1.0) if absf(denom_bc) > 1e-12 else 0.0
		var closest_bc := b + (c - b) * w_bc
		return Vector4(0.0, 1.0 - w_bc, w_bc, p.distance_squared_to(closest_bc))

	var denom := va + vb + vc
	if absf(denom) <= 1e-12:
		var best_b := Vector3(1.0, 0.0, 0.0)
		var best_d2 := p.distance_squared_to(a)
		var ab_l2 := ab.length_squared()
		if ab_l2 > 1e-12:
			var t_ab := clampf(ap.dot(ab) / ab_l2, 0.0, 1.0)
			var d2_ab := p.distance_squared_to(a + ab * t_ab)
			if d2_ab < best_d2:
				best_d2 = d2_ab
				best_b = Vector3(1.0 - t_ab, t_ab, 0.0)
		var ac_l2 := ac.length_squared()
		if ac_l2 > 1e-12:
			var t_ac := clampf(ap.dot(ac) / ac_l2, 0.0, 1.0)
			var d2_ac := p.distance_squared_to(a + ac * t_ac)
			if d2_ac < best_d2:
				best_d2 = d2_ac
				best_b = Vector3(1.0 - t_ac, 0.0, t_ac)
		var bc := c - b
		var bc_l2 := bc.length_squared()
		if bc_l2 > 1e-12:
			var t_bc := clampf(bp.dot(bc) / bc_l2, 0.0, 1.0)
			var d2_bc := p.distance_squared_to(b + bc * t_bc)
			if d2_bc < best_d2:
				best_d2 = d2_bc
				best_b = Vector3(0.0, 1.0 - t_bc, t_bc)
		var d2_b := p.distance_squared_to(b)
		if d2_b < best_d2:
			best_d2 = d2_b
			best_b = Vector3(0.0, 1.0, 0.0)
		var d2_c := p.distance_squared_to(c)
		if d2_c < best_d2:
			best_d2 = d2_c
			best_b = Vector3(0.0, 0.0, 1.0)
		return Vector4(best_b.x, best_b.y, best_b.z, best_d2)

	var inv := 1.0 / denom
	var v_in := clampf(vb * inv, 0.0, 1.0)
	var w_in := clampf(vc * inv, 0.0, 1.0)
	var u_in := maxf(0.0, 1.0 - v_in - w_in)
	var bsum := u_in + v_in + w_in
	if bsum > 1e-6:
		u_in /= bsum
		v_in /= bsum
		w_in /= bsum
	var closest_in := a * u_in + b * v_in + c * w_in
	return Vector4(u_in, v_in, w_in, p.distance_squared_to(closest_in))


# Ближайшая точка на 3D-треугольнике: Vector4(b0, b1, b2, dist_sq)
static func _closest_bary_on_tri_3d(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector4:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return Vector4(1.0, 0.0, 0.0, p.distance_squared_to(a))

	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return Vector4(0.0, 1.0, 0.0, p.distance_squared_to(b))

	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var denom_ab := d1 - d3
		var v := clampf(d1 / denom_ab, 0.0, 1.0) if absf(denom_ab) > 1e-12 else 0.0
		var closest_ab := a + ab * v
		return Vector4(1.0 - v, v, 0.0, p.distance_squared_to(closest_ab))

	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return Vector4(0.0, 0.0, 1.0, p.distance_squared_to(c))

	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var denom_ac := d2 - d6
		var w := clampf(d2 / denom_ac, 0.0, 1.0) if absf(denom_ac) > 1e-12 else 0.0
		var closest_ac := a + ac * w
		return Vector4(1.0 - w, 0.0, w, p.distance_squared_to(closest_ac))

	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var denom_bc := (d4 - d3) + (d5 - d6)
		var w_bc := clampf((d4 - d3) / denom_bc, 0.0, 1.0) if absf(denom_bc) > 1e-12 else 0.0
		var closest_bc := b + (c - b) * w_bc
		return Vector4(0.0, 1.0 - w_bc, w_bc, p.distance_squared_to(closest_bc))

	var sum_v := va + vb + vc
	if absf(sum_v) <= 1e-12:
		var best_b := Vector3(1.0, 0.0, 0.0)
		var best_d2 := p.distance_squared_to(a)
		var ab_l2 := ab.length_squared()
		if ab_l2 > 1e-12:
			var t_ab := clampf(ap.dot(ab) / ab_l2, 0.0, 1.0)
			var d2_ab := p.distance_squared_to(a + ab * t_ab)
			if d2_ab < best_d2:
				best_d2 = d2_ab
				best_b = Vector3(1.0 - t_ab, t_ab, 0.0)
		var ac_l2 := ac.length_squared()
		if ac_l2 > 1e-12:
			var t_ac := clampf(ap.dot(ac) / ac_l2, 0.0, 1.0)
			var d2_ac := p.distance_squared_to(a + ac * t_ac)
			if d2_ac < best_d2:
				best_d2 = d2_ac
				best_b = Vector3(1.0 - t_ac, 0.0, t_ac)
		var bc := c - b
		var bc_l2 := bc.length_squared()
		if bc_l2 > 1e-12:
			var t_bc := clampf(bp.dot(bc) / bc_l2, 0.0, 1.0)
			var d2_bc := p.distance_squared_to(b + bc * t_bc)
			if d2_bc < best_d2:
				best_d2 = d2_bc
				best_b = Vector3(0.0, 1.0 - t_bc, t_bc)
		var d2_b := p.distance_squared_to(b)
		if d2_b < best_d2:
			best_d2 = d2_b
			best_b = Vector3(0.0, 1.0, 0.0)
		var d2_c := p.distance_squared_to(c)
		if d2_c < best_d2:
			best_d2 = d2_c
			best_b = Vector3(0.0, 0.0, 1.0)
		return Vector4(best_b.x, best_b.y, best_b.z, best_d2)

	var denom := 1.0 / sum_v
	var v_in := vb * denom
	var w_in := vc * denom
	var u_in := 1.0 - v_in - w_in
	var closest_in := a + ab * v_in + ac * w_in
	return Vector4(u_in, v_in, w_in, p.distance_squared_to(closest_in))


# Сэмплирует пиксель из src_img со сдвигом на долю текселя внутрь треугольника, чтобы край не попадал в прозрачный отступ
static func _sample_uv_safe(src_img: Image, src_w: int, src_h: int, suv: Vector2, uv_center: Vector2) -> Color:
	var diff := uv_center - suv
	var px_len := Vector2(diff.x * float(src_w), diff.y * float(src_h)).length()
	var suv_safe := suv
	if px_len > 1e-4:
		suv_safe = suv + diff * minf(1e-3, 0.05 / px_len)
	var spx := clampi(int(suv_safe.x * float(src_w)), 0, src_w - 1)
	var spy := clampi(int(suv_safe.y * float(src_h)), 0, src_h - 1)
	return src_img.get_pixel(spx, spy)


## Быстрая растеризация одного треугольника в новом UV-атласе с выборкой из старого изображения по старым UV
static func _rasterize_tri_remap(
	dst_img: Image, img_w: int, img_h: int,
	n_uv0: Vector2, n_uv1: Vector2, n_uv2: Vector2,
	src_img: Image, src_w: int, src_h: int,
	o_uv0: Vector2, o_uv1: Vector2, o_uv2: Vector2,
	visited: PackedByteArray = PackedByteArray()
) -> void:
	var p0 := Vector2(n_uv0.x * float(img_w), n_uv0.y * float(img_h))
	var p1 := Vector2(n_uv1.x * float(img_w), n_uv1.y * float(img_h))
	var p2 := Vector2(n_uv2.x * float(img_w), n_uv2.y * float(img_h))

	var min_x := clampi(floori(minf(p0.x, minf(p1.x, p2.x))) - 1, 0, img_w - 1)
	var max_x := clampi(ceili(maxf(p0.x, maxf(p1.x, p2.x))) + 1, 0, img_w - 1)
	var min_y := clampi(floori(minf(p0.y, minf(p1.y, p2.y))) - 1, 0, img_h - 1)
	var max_y := clampi(ceili(maxf(p0.y, maxf(p1.y, p2.y))) + 1, 0, img_h - 1)

	var v0 := p1 - p0
	var v1 := p2 - p0
	var denom := v0.x * v1.y - v1.x * v0.y
	var is_degen := absf(denom) < 1e-5
	var inv_denom := (1.0 / denom) if not is_degen else 0.0
	var has_visited := visited.size() == img_w * img_h
	var uv_center := (o_uv0 + o_uv1 + o_uv2) / 3.0

	for py in range(min_y, max_y + 1):
		var cy := float(py) + 0.5
		var row_off := py * img_w
		for px in range(min_x, max_x + 1):
			var idx := row_off + px
			var cx := float(px) + 0.5
			var is_inside := false
			var cb0 := 0.0
			var cb1 := 0.0
			var cb2 := 0.0
			if not is_degen:
				var v2x := cx - p0.x
				var v2y := cy - p0.y
				var b1 := (v2x * v1.y - v1.x * v2y) * inv_denom
				var b2 := (v0.x * v2y - v2x * v0.y) * inv_denom
				var b0 := 1.0 - b1 - b2
				if b0 >= -1e-4 and b1 >= -1e-4 and b2 >= -1e-4:
					cb0 = maxf(b0, 0.0)
					cb1 = maxf(b1, 0.0)
					cb2 = maxf(b2, 0.0)
					var bsum := cb0 + cb1 + cb2
					if bsum > 1e-6:
						cb0 /= bsum
						cb1 /= bsum
						cb2 /= bsum
					is_inside = true
			if is_inside:
				var suv := o_uv0 * cb0 + o_uv1 * cb1 + o_uv2 * cb2
				var col := _sample_uv_safe(src_img, src_w, src_h, suv, uv_center)
				dst_img.set_pixel(px, py, col if col.a > 0.01 else Color(0.0, 0.0, 0.0, 0.0))
				if has_visited:
					visited[idx] = 255
			else:
				if has_visited and visited[idx] == 255:
					continue
				var cl := _closest_bary_on_tri_2d(Vector2(cx, cy), p0, p1, p2)
				if cl.w > 1.0:
					continue
				var q_dist := clampi(1 + int(cl.w * 250.0), 1, 254)
				if has_visited and visited[idx] != 0 and q_dist >= visited[idx]:
					continue
				var suv := o_uv0 * cl.x + o_uv1 * cl.y + o_uv2 * cl.z
				var col := _sample_uv_safe(src_img, src_w, src_h, suv, uv_center)
				if col.a > 0.01:
					dst_img.set_pixel(px, py, col)
					if has_visited:
						visited[idx] = q_dist


## Потексельная растеризация нового треугольника с поиском точной 3D-позиции на исходных треугольниках
static func _rasterize_tri_remap_3d(
	dst_img: Image, img_w: int, img_h: int,
	n_uv0: Vector2, n_uv1: Vector2, n_uv2: Vector2,
	wa: Vector3, wb: Vector3, wc: Vector3,
	src_img: Image, src_w: int, src_h: int,
	old_verts: PackedVector3Array, old_norms: PackedVector3Array, old_uvs: PackedVector2Array,
	cand_ots: PackedInt32Array, plane_eps: float, max_dist_sq: float,
	visited: PackedByteArray = PackedByteArray()
) -> void:
	if cand_ots.is_empty():
		return
	var p0 := Vector2(n_uv0.x * float(img_w), n_uv0.y * float(img_h))
	var p1 := Vector2(n_uv1.x * float(img_w), n_uv1.y * float(img_h))
	var p2 := Vector2(n_uv2.x * float(img_w), n_uv2.y * float(img_h))

	var min_x := clampi(floori(minf(p0.x, minf(p1.x, p2.x))) - 1, 0, img_w - 1)
	var max_x := clampi(ceili(maxf(p0.x, maxf(p1.x, p2.x))) + 1, 0, img_w - 1)
	var min_y := clampi(floori(minf(p0.y, minf(p1.y, p2.y))) - 1, 0, img_h - 1)
	var max_y := clampi(ceili(maxf(p0.y, maxf(p1.y, p2.y))) + 1, 0, img_h - 1)

	var v0 := p1 - p0
	var v1 := p2 - p0
	var denom := v0.x * v1.y - v1.x * v0.y
	var is_degen := absf(denom) < 1e-5
	var inv_denom := (1.0 / denom) if not is_degen else 0.0
	var has_visited := visited.size() == img_w * img_h

	for py in range(min_y, max_y + 1):
		var cy := float(py) + 0.5
		var row_off := py * img_w
		for px in range(min_x, max_x + 1):
			var idx := row_off + px
			var cx := float(px) + 0.5
			var is_inside := false
			var cb0 := 0.0
			var cb1 := 0.0
			var cb2 := 0.0
			var q_dist := 255
			if not is_degen:
				var v2x := cx - p0.x
				var v2y := cy - p0.y
				var b1 := (v2x * v1.y - v1.x * v2y) * inv_denom
				var b2 := (v0.x * v2y - v2x * v0.y) * inv_denom
				var b0 := 1.0 - b1 - b2
				if b0 >= -1e-4 and b1 >= -1e-4 and b2 >= -1e-4:
					cb0 = maxf(b0, 0.0)
					cb1 = maxf(b1, 0.0)
					cb2 = maxf(b2, 0.0)
					var bsum := cb0 + cb1 + cb2
					if bsum > 1e-6:
						cb0 /= bsum
						cb1 /= bsum
						cb2 /= bsum
					is_inside = true
			if not is_inside:
				if has_visited and visited[idx] == 255:
					continue
				var cl := _closest_bary_on_tri_2d(Vector2(cx, cy), p0, p1, p2)
				if cl.w > 1.0:
					continue
				q_dist = clampi(1 + int(cl.w * 250.0), 1, 254)
				if has_visited and visited[idx] != 0 and q_dist >= visited[idx]:
					continue
				cb0 = cl.x
				cb1 = cl.y
				cb2 = cl.z

			var pos3 := wa * cb0 + wb * cb1 + wc * cb2
			var best_ot := -1
			var best_d2 := max_dist_sq
			var best_bary := Vector3.ZERO
			for ot in cand_ots:
				var oa := old_verts[ot * 3]
				if absf((pos3 - oa).dot(old_norms[ot])) > plane_eps:
					continue
				var cb3 := _closest_bary_on_tri_3d(pos3, oa, old_verts[ot * 3 + 1], old_verts[ot * 3 + 2])
				if cb3.w < best_d2:
					best_d2 = cb3.w
					best_ot = ot
					best_bary = Vector3(cb3.x, cb3.y, cb3.z)
			if best_ot < 0:
				continue

			var o_uv0 := old_uvs[best_ot * 3]
			var o_uv1 := old_uvs[best_ot * 3 + 1]
			var o_uv2 := old_uvs[best_ot * 3 + 2]
			var suv := o_uv0 * best_bary.x + o_uv1 * best_bary.y + o_uv2 * best_bary.z
			var uv_center := (o_uv0 + o_uv1 + o_uv2) / 3.0
			var col := _sample_uv_safe(src_img, src_w, src_h, suv, uv_center)
			if is_inside:
				dst_img.set_pixel(px, py, col if col.a > 0.01 else Color(0.0, 0.0, 0.0, 0.0))
				if has_visited:
					visited[idx] = 255
			elif col.a > 0.01:
				dst_img.set_pixel(px, py, col)
				if has_visited:
					visited[idx] = q_dist


## Пересчитывает равномерную пиксельную сетку (16 px/м) для новых вершин меша и адаптирует рисунок
## Если mapped_old_uvs передан (размер == new_verts.size()), делает прямой барицентрический перенос (мгновенно).
## Если old_world_verts и old_uvs переданы (например, после CSG вырезания), переносит рисунок по 3D-координатам.
static func reunwrap_and_remap_paint(
	od: Dictionary,
	new_local_verts: PackedVector3Array,
	mapped_old_uvs: PackedVector2Array = PackedVector2Array(),
	old_world_verts: PackedVector3Array = PackedVector3Array(),
	old_uvs: PackedVector2Array = PackedVector2Array(),
	new_world_center: Vector3 = Vector3.ZERO,
	rescale_old_aabb: bool = false
) -> void:
	if new_local_verts.size() < 3:
		return
	var paint_b64: String = _IO.get_paint_b64(od)
	var old_img: Image = null
	if not paint_b64.is_empty():
		var buf := Marshalls.base64_to_raw(paint_b64)
		if not buf.is_empty():
			old_img = _IO.decode_paint_image_bytes(buf)

	var pv := int(od.get("paint_v", 1))
	var is_new_fmt: bool = pv >= 4 or od.has("paint_webp") or _IO.is_paint_layered(od)

	# Строим временный ArrayMesh из новых вершин и запускаем равномерную развёртку
	var tmp_arr := []
	tmp_arr.resize(Mesh.ARRAY_MAX)
	tmp_arr[Mesh.ARRAY_VERTEX] = new_local_verts
	var tmp_m := ArrayMesh.new()
	tmp_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp_arr)
	var tmp_aabb := tmp_m.get_aabb()
	var max_dim: int = calc_smart_canvas_max_dim(tmp_aabb.size) if is_new_fmt else ATLAS_MAX_SIZE
	var unwrap_res := unwrap_mesh_charts(tmp_m, max_dim, is_new_fmt)
	var new_uvs: PackedVector2Array = unwrap_res["uvs"]
	var img_w: int = unwrap_res["img_w"]
	var img_h: int = unwrap_res["img_h"]
	var aabb := (unwrap_res["mesh"] as ArrayMesh).get_aabb()

	od["paint_uv"] = to_flat_uv(new_uvs)
	od["paint_box"] = false
	od["paint_unwrapped"] = true
	od["paint_v"] = 4 if is_new_fmt else 3
	if is_new_fmt:
		od["paint_max_dim"] = max_dim
		od["paint_filter"] = _IO.get_paint_filter(od)
		od["paint_layered"] = true
	od["paint_density"] = float(unwrap_res.get("density", get_pixel_density()))
	od["paint_size"] = [aabb.size.x, aabb.size.y, aabb.size.z]

	if old_img == null:
		return

	var old_glow_b64: String = _IO.get_paint_glow_b64(od)
	var old_glow_rgba: Image = null
	var new_glow_rgba: Image = null
	var glow_visited := PackedByteArray()
	if not old_glow_b64.is_empty():
		var old_glow_r8 := _IO.decode_paint_glow_image_bytes(Marshalls.base64_to_raw(old_glow_b64))
		if old_glow_r8 != null:
			old_glow_rgba = _r8_to_rgba_for_remap(old_glow_r8, old_img.get_width(), old_img.get_height())
			new_glow_rgba = Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
			new_glow_rgba.fill(Color(0, 0, 0, 0))
			glow_visited.resize(img_w * img_h)
			glow_visited.fill(0)

	var new_img := Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
	new_img.fill(Color(0, 0, 0, 0))
	var visited := PackedByteArray()
	visited.resize(img_w * img_h)
	visited.fill(0)
	var src_w := old_img.get_width()
	var src_h := old_img.get_height()
	var tri_count := int(new_local_verts.size() / 3)

	if mapped_old_uvs.size() == new_local_verts.size() and new_uvs.size() == new_local_verts.size():
		# Прямой перенос по треугольникам (после пластики, деформации, масштабирования)
		for t in range(tri_count):
			var i0 := t * 3
			var i1 := t * 3 + 1
			var i2 := t * 3 + 2
			_rasterize_tri_remap(
				new_img, img_w, img_h,
				new_uvs[i0], new_uvs[i1], new_uvs[i2],
				old_img, src_w, src_h,
				mapped_old_uvs[i0], mapped_old_uvs[i1], mapped_old_uvs[i2],
				visited
			)
			if old_glow_rgba != null:
				_rasterize_tri_remap(
					new_glow_rgba, img_w, img_h,
					new_uvs[i0], new_uvs[i1], new_uvs[i2],
					old_glow_rgba, src_w, src_h,
					mapped_old_uvs[i0], mapped_old_uvs[i1], mapped_old_uvs[i2],
					glow_visited
				)
	elif old_world_verts.size() >= 3 and old_uvs.size() == old_world_verts.size():
		# Пространственный 3D-перенос (потексельный, без искажений на стыках треугольников)
		var old_scaled_verts := old_world_verts
		if rescale_old_aabb and old_world_verts.size() > 0 and new_local_verts.size() > 0:
			var n_min := new_local_verts[0]
			var n_max := new_local_verts[0]
			for p in new_local_verts:
				n_min = n_min.min(p)
				n_max = n_max.max(p)
			var o_min := old_world_verts[0]
			var o_max := old_world_verts[0]
			for p in old_world_verts:
				o_min = o_min.min(p)
				o_max = o_max.max(p)
			var n_sz := n_max - n_min
			var o_sz := o_max - o_min
			if (n_sz - o_sz).length_squared() > 0.0001:
				var sc_r := Vector3(
					n_sz.x / maxf(o_sz.x, 0.001),
					n_sz.y / maxf(o_sz.y, 0.001),
					n_sz.z / maxf(o_sz.z, 0.001)
				)
				var o_ctr := (o_min + o_max) * 0.5
				var n_ctr := (n_min + n_max) * 0.5
				old_scaled_verts = PackedVector3Array()
				old_scaled_verts.resize(old_world_verts.size())
				for vi in range(old_world_verts.size()):
					old_scaled_verts[vi] = (old_world_verts[vi] - o_ctr) * sc_r + n_ctr

		var old_tc := int(old_scaled_verts.size() / 3)
		var old_norms := PackedVector3Array()
		var old_mins := PackedVector3Array()
		var old_maxs := PackedVector3Array()
		old_norms.resize(old_tc)
		old_mins.resize(old_tc)
		old_maxs.resize(old_tc)
		for ot in range(old_tc):
			var oa := old_scaled_verts[ot * 3]
			var ob := old_scaled_verts[ot * 3 + 1]
			var oc := old_scaled_verts[ot * 3 + 2]
			var fn := (oc - oa).cross(ob - oa)
			var nl := fn.length()
			old_norms[ot] = (fn / nl) if nl > 1e-8 else Vector3.ZERO
			old_mins[ot] = oa.min(ob).min(oc)
			old_maxs[ot] = oa.max(ob).max(oc)

		var min_dot := 0.85 if rescale_old_aabb else 0.92
		var v_eps := 0.08 if rescale_old_aabb else 0.015
		var plane_eps := 0.06 if rescale_old_aabb else 0.006
		var max_dist_sq := (0.06 * 0.06) if rescale_old_aabb else (0.008 * 0.008)

		for t in range(tri_count):
			var i0 := t * 3
			var i1 := t * 3 + 1
			var i2 := t * 3 + 2
			var wa := new_local_verts[i0] + new_world_center
			var wb := new_local_verts[i1] + new_world_center
			var wc := new_local_verts[i2] + new_world_center
			var wfn := (wc - wa).cross(wb - wa)
			var wnl := wfn.length()
			if wnl <= 1e-8:
				continue
			var wn := wfn / wnl
			var t_min := wa.min(wb).min(wc) - Vector3(v_eps, v_eps, v_eps)
			var t_max := wa.max(wb).max(wc) + Vector3(v_eps, v_eps, v_eps)

			var cand_ots := PackedInt32Array()
			for ot in range(old_tc):
				var on := old_norms[ot]
				if on.length_squared() < 0.5:
					continue
				if wn.dot(on) < min_dot:
					continue
				var omin := old_mins[ot]
				var omax := old_maxs[ot]
				if t_max.x < omin.x or t_min.x > omax.x:
					continue
				if t_max.y < omin.y or t_min.y > omax.y:
					continue
				if t_max.z < omin.z or t_min.z > omax.z:
					continue
				if not rescale_old_aabb:
					var oa := old_scaled_verts[ot * 3]
					if absf((wa - oa).dot(on)) > 0.008 or absf((wb - oa).dot(on)) > 0.008 or absf((wc - oa).dot(on)) > 0.008:
						continue
				cand_ots.push_back(ot)

			if not cand_ots.is_empty():
				_rasterize_tri_remap_3d(
					new_img, img_w, img_h,
					new_uvs[i0], new_uvs[i1], new_uvs[i2],
					wa, wb, wc,
					old_img, src_w, src_h,
					old_scaled_verts, old_norms, old_uvs,
					cand_ots, plane_eps, max_dist_sq,
					visited
				)
				if old_glow_rgba != null:
					_rasterize_tri_remap_3d(
						new_glow_rgba, img_w, img_h,
						new_uvs[i0], new_uvs[i1], new_uvs[i2],
						wa, wb, wc,
						old_glow_rgba, src_w, src_h,
						old_scaled_verts, old_norms, old_uvs,
						cand_ots, plane_eps, max_dist_sq,
						glow_visited
					)
	else:
		# Резервный перенос при смене LOD меша: масштабируем исходное изображение, чтобы не терять рисунок
		new_img = old_img.duplicate()
		new_img.resize(img_w, img_h, Image.INTERPOLATE_NEAREST)
		if old_glow_rgba != null:
			new_glow_rgba = old_glow_rgba.duplicate()
			new_glow_rgba.resize(img_w, img_h, Image.INTERPOLATE_BILINEAR)

	if is_new_fmt:
		var enc: Dictionary = _IO.encode_paint_image(new_img, _IO.get_paint_filter(od))
		if not enc.is_empty():
			if str(enc["key"]) == "paint_webp":
				od["paint_webp"] = str(enc["b64"])
				od.erase("paint_png")
			else:
				od["paint_png"] = str(enc["b64"])
	else:
		var png_bytes := new_img.save_png_to_buffer()
		od["paint_png"] = Marshalls.raw_to_base64(png_bytes)

	if new_glow_rgba != null:
		var remapped_glow_b64 := _rgba_to_r8_glow_b64(new_glow_rgba, img_w, img_h)
		if not remapped_glow_b64.is_empty():
			od["paint_glow_webp"] = remapped_glow_b64
		else:
			od.erase("paint_glow_webp")

