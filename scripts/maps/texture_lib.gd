class_name TextureLib
extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

const ObiContainer = preload("res://scripts/maps/obi_container.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const SEAMLESS_SHADER: Shader = preload("res://shaders/object_seamless_tex.gdshader")

const MAX_TEXTURES := 128
const DEFAULT_IMPORT_DIM := 512
const MAX_DIM := 1024
const MIN_DIM := 16
const MAX_IMAGE_BYTES := 2097152
const WEBP_QUALITY := 0.85
const DEFAULT_UV_SCALE := 0.5
const MAT_CACHE_MAX := 512
const IMG_CACHE_MAX := 256
const POTATO_MAX_DIM := 256

## Зарегистрированный загрузчик из локальной библиотеки (устанавливает TextureStore).
static var fallback_loader: Callable = Callable()
static var runtime_game_mode: bool = false

static var _textures: Dictionary = {}
static var _img_tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _shader_variants: Dictionary = {}
static var _anti_pattern_allowed: bool = true
static var _anti_pattern_override_set: bool = false
static var _tracked_ap_mats: Array[WeakRef] = []


static func is_potato_preset() -> bool:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var root_node := (ml as SceneTree).root
		if root_node != null:
			var ss := root_node.get_node_or_null("SettingsService")
			if ss != null:
				if ss.has_method("is_potato_preset"):
					return bool(ss.is_potato_preset())
				if "graphics_quality_preset" in ss:
					return int(ss.get("graphics_quality_preset")) == 5
	return false


static func is_runtime_game_mode() -> bool:
	if not runtime_game_mode:
		return false
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var cs := (ml as SceneTree).current_scene
		if cs != null and cs.scene_file_path.ends_with("map_editor.tscn"):
			return false
	return true


static func is_anti_pattern_allowed() -> bool:
	if _anti_pattern_override_set:
		return _anti_pattern_allowed
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var root_node := (ml as SceneTree).root
		if root_node != null:
			var ss := root_node.get_node_or_null("SettingsService")
			if ss != null and ss.has_method("is_anti_pattern_allowed"):
				return bool(ss.is_anti_pattern_allowed())
	return true


static func register_anti_pattern_material(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	if _tracked_ap_mats.size() >= 256:
		var cleaned: Array[WeakRef] = []
		for wr in _tracked_ap_mats:
			if wr != null and wr.get_ref() != null:
				cleaned.append(wr)
		_tracked_ap_mats = cleaned
	_tracked_ap_mats.append(weakref(mat))


static func set_anti_pattern_allowed(allowed: bool) -> void:
	_anti_pattern_allowed = allowed
	_anti_pattern_override_set = true
	for mk in _mat_cache:
		var m = _mat_cache[mk]
		if m is ShaderMaterial:
			var sm := m as ShaderMaterial
			var want_ap: bool = bool(sm.get_meta("want_anti_pattern", true))
			sm.set_shader_parameter("use_anti_pattern", want_ap and allowed)
	var alive: Array[WeakRef] = []
	for wr in _tracked_ap_mats:
		if wr == null:
			continue
		var obj = wr.get_ref()
		if obj is ShaderMaterial and is_instance_valid(obj):
			var sm2 := obj as ShaderMaterial
			var want_ap2: bool = bool(sm2.get_meta("want_anti_pattern", true))
			sm2.set_shader_parameter("use_anti_pattern", want_ap2 and allowed)
			alive.append(wr)
	_tracked_ap_mats = alive


static func id_ok(id: String) -> bool:
	return id.length() == 10 and id.begins_with("t_") and id.substr(2).is_valid_hex_number(false)


static func get_tex_code(rec: Dictionary) -> String:
	var sha: String = str(rec.get("content_sha", ""))
	if sha.is_empty():
		var bytes: PackedByteArray = extract_bytes(rec)
		if not bytes.is_empty():
			sha = ObiContainer.hash_bytes(bytes)
	return AuthorCrypto.format_code(sha, 4, 8) if not sha.is_empty() else "-"


static func get_author_code(rec: Dictionary) -> String:
	var aid: String = str(rec.get("author_id", rec.get("_author_id", "")))
	if aid.is_empty():
		return "-"
	return AuthorCrypto.format_code(aid)


static func set_textures(d: Dictionary) -> void:
	if d is Dictionary:
		_textures = d
	else:
		_textures = {}


static func get_textures() -> Dictionary:
	return _textures


static func has_tex(id: String) -> bool:
	if not id_ok(id):
		return false
	if _textures.has(id) and _textures[id] is Dictionary:
		return true
	if fallback_loader.is_valid():
		var ext_rec = fallback_loader.call(id)
		return ext_rec is Dictionary and not (ext_rec as Dictionary).is_empty()
	return false


static func get_tex_rec(id: String) -> Dictionary:
	if not id_ok(id):
		return {}
	if _textures.has(id) and _textures[id] is Dictionary:
		return _textures[id] as Dictionary
	if fallback_loader.is_valid():
		var ext_rec = fallback_loader.call(id)
		if ext_rec is Dictionary and not (ext_rec as Dictionary).is_empty():
			return ext_rec as Dictionary
	return {}


static func extract_bytes(rec: Dictionary) -> PackedByteArray:
	if rec.has("img") and rec["img"] is PackedByteArray:
		return rec["img"] as PackedByteArray
	var b64: String = str(rec.get("img_b64", ""))
	if b64.is_empty():
		return PackedByteArray()
	return Marshalls.base64_to_raw(b64)


static func decode_image(rec: Dictionary) -> Image:
	var bytes: PackedByteArray = extract_bytes(rec)
	if bytes.is_empty() or bytes.size() > MAX_IMAGE_BYTES:
		return null
	var img := Image.new()
	var err: Error = ERR_INVALID_DATA
	if bytes.size() >= 12 and bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[2] == 0x46 and bytes[3] == 0x46:
		err = img.load_webp_from_buffer(bytes)
	elif bytes.size() >= 8 and bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47:
		err = img.load_png_from_buffer(bytes)
	else:
		err = img.load_webp_from_buffer(bytes)
		if err != OK:
			err = img.load_png_from_buffer(bytes)
		if err != OK:
			err = img.load_jpg_from_buffer(bytes)
	if err != OK or img.is_empty():
		return null
	if img.get_width() < 2 or img.get_height() < 2 or img.get_width() > MAX_DIM or img.get_height() > MAX_DIM:
		if img.get_width() > MAX_DIM or img.get_height() > MAX_DIM:
			var sc: float = float(MAX_DIM) / float(maxi(img.get_width(), img.get_height()))
			img.resize(maxi(2, int(round(float(img.get_width()) * sc))), maxi(2, int(round(float(img.get_height()) * sc))), Image.INTERPOLATE_BILINEAR)
	return img


static func make_image_seamless(src: Image, blend_frac: float = 0.14) -> Image:
	if src == null or src.is_empty():
		return src
	var work := src.duplicate() as Image
	if work.get_format() != Image.FORMAT_RGBA8:
		work.convert(Image.FORMAT_RGBA8)
	var w: int = work.get_width()
	var h: int = work.get_height()
	if w < 8 or h < 8:
		return work
	var frac: float = clampf(blend_frac, 0.05, 0.35)
	var bw: int = clampi(int(round(float(w) * frac)), 2, maxi(2, w / 2 - 1))
	var bh: int = clampi(int(round(float(h) * frac)), 2, maxi(2, h / 2 - 1))

	var d0: PackedByteArray = work.get_data()
	var d1 := d0.duplicate()
	var row_bytes: int = w * 4

	# Проход 1: плавная встречная сшивка левого и правого краёв (гарантирует стык без шва)
	for y in range(h):
		var row_off: int = y * row_bytes
		for x in range(bw):
			var t: float = float(x) / float(bw)
			var s: float = t * t * (3.0 - 2.0 * t)
			var w_opp: float = 0.5 * (1.0 - s)
			var w_own: float = 1.0 - w_opp
			var rx: int = w - 1 - x
			var p_l: int = row_off + x * 4
			var p_r: int = row_off + rx * 4
			for c in range(4):
				var vl := float(d0[p_l + c])
				var vr := float(d0[p_r + c])
				d1[p_l + c] = clampi(roundi(vl * w_own + vr * w_opp), 0, 255)
				d1[p_r + c] = clampi(roundi(vr * w_own + vl * w_opp), 0, 255)

	# Проход 2: плавная встречная сшивка верхнего и нижнего краёв
	var d2 := d1.duplicate()
	for y in range(bh):
		var ty: float = float(y) / float(bh)
		var sy: float = ty * ty * (3.0 - 2.0 * ty)
		var wy_opp: float = 0.5 * (1.0 - sy)
		var wy_own: float = 1.0 - wy_opp
		var ry: int = h - 1 - y
		var off_t: int = y * row_bytes
		var off_b: int = ry * row_bytes
		for i in range(row_bytes):
			var vt := float(d1[off_t + i])
			var vb := float(d1[off_b + i])
			d2[off_t + i] = clampi(roundi(vt * wy_own + vb * wy_opp), 0, 255)
			d2[off_b + i] = clampi(roundi(vb * wy_own + vt * wy_opp), 0, 255)

	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, d2)


static func optimize_user_photo(src: Image, max_dim: int = DEFAULT_IMPORT_DIM, quality: float = WEBP_QUALITY) -> Dictionary:
	if src == null or src.is_empty():
		return {"ok": false, "err": I18nScript.t("Empty image")}
	var img := src.duplicate() as Image
	var orig_w: int = img.get_width()
	var orig_h: int = img.get_height()
	var target_max: int = clampi(max_dim, 64, MAX_DIM)
	var resized := false
	if orig_w > target_max or orig_h > target_max:
		var sc: float = float(target_max) / float(maxi(orig_w, orig_h))
		var nw: int = maxi(MIN_DIM, int(round(float(orig_w) * sc)))
		var nh: int = maxi(MIN_DIM, int(round(float(orig_h) * sc)))
		img.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
		resized = true
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var fmt := "webp"
	var buf: PackedByteArray = img.save_webp_to_buffer(true, clampf(quality, 0.1, 1.0))
	if buf.is_empty():
		fmt = "png"
		buf = img.save_png_to_buffer()
	if buf.is_empty():
		return {"ok": false, "err": I18nScript.t("Failed to compress image")}
	return {
		"ok": true,
		"img": img,
		"bytes": buf,
		"fmt": fmt,
		"w": img.get_width(),
		"h": img.get_height(),
		"orig_w": orig_w,
		"orig_h": orig_h,
		"resized": resized,
	}


static func optimize_user_photo_file(file_path: String, max_dim: int = DEFAULT_IMPORT_DIM, quality: float = WEBP_QUALITY) -> Dictionary:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return {"ok": false, "err": I18nScript.t("File not found")}
	var img := Image.load_from_file(file_path)
	if img == null or img.is_empty():
		return {"ok": false, "err": I18nScript.t("Failed to read image")}
	return optimize_user_photo(img, max_dim, quality)


static func build_from_image(src: Image, display_name: String = "", author_name: String = "", max_dim: int = DEFAULT_IMPORT_DIM, make_seamless: bool = true) -> Dictionary:
	if src == null or src.is_empty():
		return {}
	var img := src.duplicate() as Image
	var target_max: int = clampi(max_dim, 64, MAX_DIM)
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w < MIN_DIM or h < MIN_DIM:
		var scale_up: float = float(MIN_DIM) / float(mini(w, h))
		w = maxi(MIN_DIM, int(round(float(w) * scale_up)))
		h = maxi(MIN_DIM, int(round(float(h) * scale_up)))
		img.resize(w, h, Image.INTERPOLATE_BILINEAR)
	if w > target_max or h > target_max:
		var scale_dn: float = float(target_max) / float(maxi(w, h))
		w = maxi(MIN_DIM, int(round(float(w) * scale_dn)))
		h = maxi(MIN_DIM, int(round(float(h) * scale_dn)))
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	if make_seamless:
		img = make_image_seamless(img, 0.18)
	elif img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var fmt := "webp"
	var buf: PackedByteArray = img.save_webp_to_buffer(true, WEBP_QUALITY)
	if buf.is_empty():
		fmt = "png"
		buf = img.save_png_to_buffer()
	if buf.is_empty() or buf.size() > MAX_IMAGE_BYTES:
		return {}
	var sha: String = ObiContainer.hash_bytes(buf)
	var id := "t_" + sha.substr(0, 8).to_lower()
	var aid: String = AuthorCrypto.get_my_author_id()
	var clean_name: String = display_name.strip_edges().substr(0, 32)
	if clean_name.is_empty():
		clean_name = I18nScript.t("Texture %s") % sha.substr(0, 4).to_upper()
	var clean_author: String = author_name.strip_edges().substr(0, 32)
	return {
		"id": id,
		"name": clean_name,
		"author": clean_author,
		"author_id": aid,
		"content_sha": sha,
		"fmt": fmt,
		"w": img.get_width(),
		"h": img.get_height(),
		"seamless": make_seamless,
		"img_b64": Marshalls.raw_to_base64(buf),
		"ver": 1,
	}


static func build_from_image_file(file_path: String, display_name: String = "", author_name: String = "", max_dim: int = DEFAULT_IMPORT_DIM, make_seamless: bool = true) -> Dictionary:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return {}
	var img := Image.load_from_file(file_path)
	if img == null or img.is_empty():
		return {}
	var nm: String = display_name.strip_edges()
	if nm.is_empty():
		nm = file_path.get_file().get_basename()
	return build_from_image(img, nm, author_name, max_dim, make_seamless)


static func build_sticker_from_image(src: Image, display_name: String = "", author_name: String = "", max_dim: int = DEFAULT_IMPORT_DIM) -> Dictionary:
	var rec: Dictionary = build_from_image(src, display_name, author_name, max_dim, false)
	if rec.is_empty():
		return {}
	rec["kind"] = "sticker"
	return rec


static func _build_clean_rec_dict(id: String, s: Dictionary, sha: String, fmt: String, w: int, h: int, b64: String) -> Dictionary:
	var nm: String = str(s.get("name", I18nScript.t("Texture"))).strip_edges().substr(0, 32)
	if nm.is_empty():
		nm = I18nScript.t("Texture")
	var aid: String = str(s.get("author_id", "")).strip_edges().to_upper().substr(0, 16)
	var out: Dictionary = {
		"id": id,
		"name": nm,
		"author": str(s.get("author", "")).strip_edges().substr(0, 32),
		"author_id": aid,
		"content_sha": sha,
		"fmt": fmt,
		"w": w,
		"h": h,
		"seamless": bool(s.get("seamless", false)),
		"img_b64": b64,
		"ver": 1,
	}
	var kind_str: String = str(s.get("kind", "")).strip_edges().substr(0, 16)
	if not kind_str.is_empty():
		out["kind"] = kind_str
	return out


static func clean_rec(src: Variant, fast_trusted: bool = false) -> Dictionary:
	if not (src is Dictionary):
		return {}
	var s: Dictionary = src as Dictionary
	var fmt: String = str(s.get("fmt", "webp")).to_lower()
	if fmt != "webp" and fmt != "png":
		fmt = "webp"
	var w: int = clampi(int(s.get("w", 0)), 0, MAX_DIM)
	var h: int = clampi(int(s.get("h", 0)), 0, MAX_DIM)
	var fast_sha: String = str(s.get("content_sha", "")).strip_edges()
	var fast_b64: String = str(s.get("img_b64", ""))
	if fast_trusted and w >= MIN_DIM and h >= MIN_DIM and not fast_sha.is_empty() and not fast_b64.is_empty():
		var fast_id: String = str(s.get("id", "")).strip_edges().to_lower()
		if fast_id.is_empty():
			fast_id = "t_" + fast_sha.substr(0, 8).to_lower()
		if id_ok(fast_id):
			return _build_clean_rec_dict(fast_id, s, fast_sha, fmt, w, h, fast_b64)
	var bytes: PackedByteArray = extract_bytes(s)
	if bytes.is_empty() or bytes.size() > MAX_IMAGE_BYTES:
		return {}
	var actual_sha: String = ObiContainer.hash_bytes(bytes)
	var id: String = str(s.get("id", "")).strip_edges().to_lower()
	if id.is_empty():
		id = "t_" + actual_sha.substr(0, 8).to_lower()
	if not id_ok(id):
		return {}
	if w <= 0 or h <= 0:
		var tmp_img := decode_image({"img": bytes})
		if tmp_img == null:
			return {}
		w = tmp_img.get_width()
		h = tmp_img.get_height()
	var b64: String = fast_b64
	if b64.is_empty():
		b64 = Marshalls.raw_to_base64(bytes)
	return _build_clean_rec_dict(id, s, actual_sha, fmt, w, h, b64)


static func validate(d: Variant, fast_trusted: bool = false) -> String:
	if d == null:
		return ""
	if not (d is Dictionary):
		return I18nScript.t("Textures block is corrupted")
	var dict: Dictionary = d as Dictionary
	if dict.size() > MAX_TEXTURES:
		return I18nScript.t("Too many textures on map (max %d)") % MAX_TEXTURES
	for k in dict.keys():
		var tid := str(k)
		if not id_ok(tid):
			dict.erase(k)
			continue
		var cln := clean_rec(dict[k], fast_trusted)
		if cln.is_empty():
			push_warning("[TextureLib] Skipped corrupted texture: %s" % tid)
			dict.erase(k)
			continue
		dict[tid] = cln
	return ""


static func get_image_texture_from_rec(rec: Dictionary) -> ImageTexture:
	if rec.is_empty():
		return null
	var sha: String = str(rec.get("content_sha", ""))
	if sha.is_empty():
		var b := extract_bytes(rec)
		if b.is_empty():
			return null
		sha = ObiContainer.hash_bytes(b)
	var downscale_potato: bool = is_runtime_game_mode() and is_potato_preset()
	var ckey: String = "%s|p" % sha if downscale_potato else sha
	if _img_tex_cache.has(ckey):
		var cached = _img_tex_cache[ckey]
		if cached is ImageTexture and is_instance_valid(cached):
			return cached as ImageTexture
	var img := decode_image(rec)
	if img == null:
		return null
	if downscale_potato:
		var iw: int = img.get_width()
		var ih: int = img.get_height()
		var imax: int = maxi(iw, ih)
		if imax > POTATO_MAX_DIM:
			var sc: float = float(POTATO_MAX_DIM) / float(imax)
			img.resize(maxi(1, int(round(float(iw) * sc))), maxi(1, int(round(float(ih) * sc))), Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	if tex == null:
		return null
	if _img_tex_cache.size() >= IMG_CACHE_MAX:
		_img_tex_cache.clear()
	_img_tex_cache[ckey] = tex
	return tex


static func get_image_texture(id: String) -> ImageTexture:
	var rec := get_tex_rec(id)
	if rec.is_empty():
		return null
	return get_image_texture_from_rec(rec)


static func _get_shader_variant(alpha_mode: bool, cull_disabled: bool) -> Shader:
	var key: int = (2 if alpha_mode else 0) + (1 if cull_disabled else 0)
	if key == 0:
		return SEAMLESS_SHADER
	if _shader_variants.has(key):
		return _shader_variants[key] as Shader
	var code: String = SEAMLESS_SHADER.code
	if cull_disabled:
		code = code.replace("render_mode cull_back;", "render_mode cull_disabled;")
	if alpha_mode:
		code = code.replace(
			"ALBEDO = final_col;",
			"ALBEDO = final_col;\n\tfloat vc_a = use_vertex_color ? COLOR.a : 1.0;\n\tALPHA = tint_color.a * vc_a;"
		)
	var sh := Shader.new()
	sh.code = code
	_shader_variants[key] = sh
	return sh


static func get_object_material(tex_id: String, tint: Color, uv_scale: float = DEFAULT_UV_SCALE, gloss: bool = false, glow: float = 0.0, alpha_mode: bool = false, cull_disabled: bool = false, use_vc: bool = false, cacheable: bool = true, anti_pattern: bool = true, uv_rot: float = 0.0, ignore_tier_cap: bool = false) -> ShaderMaterial:
	var rec := get_tex_rec(tex_id)
	if rec.is_empty():
		return null
	var img_tex := get_image_texture_from_rec(rec)
	if img_tex == null:
		return null
	var sha: String = str(rec.get("content_sha", tex_id))
	var sc_clamped: float = clampf(uv_scale, 0.05, 10.0)
	var glow_clamped: float = clampf(glow, 0.0, 100.0)
	var rot_norm: float = fposmod(uv_rot, 360.0)
	if rot_norm >= 359.99:
		rot_norm = 0.0
	var mkey := ""
	if cacheable:
		mkey = "%s|%s|%.3f|%s|%d|%.2f|%d|%d|%d|%d|%.1f|%d" % [
			tex_id,
			sha.substr(0, 16),
			snappedf(sc_clamped, 0.005),
			tint.to_html(true),
			1 if gloss else 0,
			snappedf(glow_clamped, 0.1),
			1 if alpha_mode else 0,
			1 if cull_disabled else 0,
			1 if use_vc else 0,
			1 if anti_pattern else 0,
			snappedf(rot_norm, 0.5),
			1 if ignore_tier_cap else 0,
		]
		if _mat_cache.has(mkey):
			var cmat = _mat_cache[mkey]
			if cmat is ShaderMaterial:
				return cmat as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = _get_shader_variant(alpha_mode, cull_disabled)
	mat.set_shader_parameter("albedo_tex", img_tex)
	mat.set_shader_parameter("uv_scale", sc_clamped)
	mat.set_shader_parameter("uv_rot", rot_norm)
	mat.set_shader_parameter("use_anti_pattern", anti_pattern if ignore_tier_cap else (anti_pattern and is_anti_pattern_allowed()))
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("roughness_val", 0.12 if gloss else 0.82)
	mat.set_shader_parameter("metallic_val", 0.15 if gloss else 0.0)
	mat.set_shader_parameter("glow_strength", glow_clamped)
	mat.set_shader_parameter("use_vertex_color", use_vc)
	mat.set_meta("is_lib_tex", true)
	mat.set_meta("tex_id", tex_id)
	mat.set_meta("want_anti_pattern", anti_pattern)
	if cacheable and not mkey.is_empty():
		if _mat_cache.size() >= MAT_CACHE_MAX:
			_mat_cache.clear()
		_mat_cache[mkey] = mat
	elif not ignore_tier_cap:
		register_anti_pattern_material(mat)
	return mat


static func create_sphere_preview_material(tex: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SEAMLESS_SHADER
	mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("uv_scale", 1.0)
	mat.set_shader_parameter("blend_sharpness", 4.0)
	mat.set_shader_parameter("use_anti_pattern", false)
	mat.set_shader_parameter("tint_color", Color.WHITE)
	mat.set_shader_parameter("roughness_val", 0.42)
	mat.set_shader_parameter("metallic_val", 0.05)
	mat.set_shader_parameter("glow_strength", 0.0)
	mat.set_shader_parameter("use_vertex_color", false)
	return mat


static func collect_used_ids_in_objs(objs: Array, out: Dictionary, parts_dict: Dictionary = {}, depth: int = 0) -> void:
	if depth > 6:
		return
	for raw_o in objs:
		if not (raw_o is Dictionary):
			continue
		var o: Dictionary = raw_o as Dictionary
		var tid: String = str(o.get("tex_id", ""))
		if id_ok(tid):
			out[tid] = true
		if o.get("parts") is Array:
			collect_used_ids_in_objs(o["parts"] as Array, out, parts_dict, depth + 1)
		if str(o.get("type", "")) == "inst":
			var pid: String = str(o.get("part", ""))
			if parts_dict.has(pid) and parts_dict[pid] is Dictionary:
				var p_objs = (parts_dict[pid] as Dictionary).get("objs", [])
				if p_objs is Array:
					collect_used_ids_in_objs(p_objs as Array, out, parts_dict, depth + 1)


static func collect_used_ids(data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if not (data is Dictionary):
		return out
	var parts_dict: Dictionary = data.get("parts", {}) if data.get("parts") is Dictionary else {}
	if data.get("objects") is Array:
		collect_used_ids_in_objs(data["objects"] as Array, out, parts_dict, 0)
	if data.get("hotbar") is Array:
		for h_it in (data["hotbar"] as Array):
			if h_it is Dictionary and (h_it as Dictionary).get("tpl") is Dictionary:
				var tpl_objs = ((h_it as Dictionary)["tpl"] as Dictionary).get("objects", [])
				if tpl_objs is Array:
					collect_used_ids_in_objs(tpl_objs as Array, out, parts_dict, 0)
	if data.get("arena_themes") is Dictionary:
		var ths: Dictionary = data["arena_themes"] as Dictionary
		for sk in ths:
			var tinfo = ths[sk]
			if tinfo is Dictionary and str((tinfo as Dictionary).get("type", "")) == "lib_tex":
				var tid: String = str((tinfo as Dictionary).get("tex_id", ""))
				if id_ok(tid):
					out[tid] = true
	if data.get("decals") is Array:
		for d_raw in (data["decals"] as Array):
			if d_raw is Dictionary:
				var dtid: String = str((d_raw as Dictionary).get("tex_id", ""))
				if id_ok(dtid):
					out[dtid] = true
	return out


static func ensure_embedded(data: Dictionary, id: String) -> bool:
	if not (data is Dictionary) or not id_ok(id):
		return false
	if not (data.get("textures") is Dictionary):
		data["textures"] = {}
	var tdict: Dictionary = data["textures"] as Dictionary
	if tdict.has(id) and tdict[id] is Dictionary:
		_textures = tdict
		return true
	var rec: Dictionary = get_tex_rec(id)
	if rec.is_empty():
		return false
	var cln: Dictionary = clean_rec(rec)
	if cln.is_empty():
		return false
	if not tdict.has(id) and tdict.size() >= MAX_TEXTURES:
		return false
	tdict[id] = cln
	_textures = tdict
	return true


static func prune_unused(data: Dictionary) -> int:
	if not (data is Dictionary) or not (data.get("textures") is Dictionary):
		return 0
	var tdict: Dictionary = data["textures"] as Dictionary
	var used: Dictionary = collect_used_ids(data)
	var removed := 0
	for k in tdict.keys():
		if not used.has(str(k)):
			tdict.erase(k)
			removed += 1
	return removed


static func clear_caches() -> void:
	_img_tex_cache.clear()
	_mat_cache.clear()
