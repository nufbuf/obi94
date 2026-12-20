class_name PreviewTrashHelper
extends RefCounted
const I18nScript = preload("res://scripts/core/i18n.gd")
## Общий помощник для дискового кэша превью карт и корзины (автоудаление через 7 дней).

const CustomMapIOScript = preload("res://scripts/maps/custom_map_io.gd")
const ArenaThemesScript = preload("res://scripts/maps/arena_themes.gd")
const DemoFormatScript = preload("res://scripts/demo/demo_format.gd")
const ARENA_SCENE = preload("res://maps/test_arena/map.tscn")

const PREVIEW_CACHE_DIR := "user://preview_cache"
const TRASH_ROOT_DIR := "user://trash"
const TRASH_TTL_SEC := 7 * 86400
const IMG_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]
const MAX_CUSTOM_IMG_BYTES := 25 * 1024 * 1024
const MAX_CUSTOM_IMG_DIM := 16384
const SHOT_COUNT := 5
const SHOT_VIEWS := [
	[Vector3(0.0, 14.5, -36.0), Vector3(0.0, 7.0, 24.0), Vector3.UP],
	[Vector3(0.0, 14.5, 36.0), Vector3(0.0, 7.0, -24.0), Vector3.UP],
	[Vector3(-27.0, 22.0, -44.0), Vector3(0.0, 4.0, 5.0), Vector3.UP],
	[Vector3(27.0, 22.0, 44.0), Vector3(0.0, 4.0, -5.0), Vector3.UP],
	[Vector3(0.0, 24.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0)],
]

static var _mem_thumbs: Dictionary = {}
static var _mem_full_shots: Dictionary = {}
static var _known_complete_keys: Dictionary = {}
static var _dir_files_cache: Dictionary = {}
static var _trash_idx_cache: Dictionary = {}
static var _legacy_key_map: Dictionary = {}
static var priority_dkey: String = ""
static var _rendering_dkey: String = ""

static func begin_dir_scan(dir_path: String) -> void:
	if dir_path.is_empty():
		return
	_dir_files_cache[dir_path] = _scan_dir_files(dir_path)

static func end_dir_scan(dir_path: String = "") -> void:
	if dir_path.is_empty():
		_dir_files_cache.clear()
	else:
		_dir_files_cache.erase(dir_path)

static func _scan_dir_files(dir_path: String) -> Dictionary:
	var files_set: Dictionary = {}
	if dir_path.is_empty():
		return files_set
	var g := ProjectSettings.globalize_path(dir_path)
	if DirAccess.dir_exists_absolute(g):
		for fn in DirAccess.get_files_at(g):
			files_set[fn.to_lower()] = fn
	return files_set

static func _get_dir_files_map(dir_path: String) -> Dictionary:
	if _dir_files_cache.has(dir_path):
		return _dir_files_cache[dir_path]
	return _scan_dir_files(dir_path)

static func ensure_dir(path: String) -> void:
	var g := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(g):
		DirAccess.make_dir_recursive_absolute(g)

static func normalize_sha_key(content_sha: String) -> String:
	var clean := content_sha.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if clean.is_empty() or clean == "—":
		return ""
	if clean == "OBIFPV" or clean == "BUILTIN" or clean == "BUILTINARENA":
		return "sha_OBIFPV"
	return "sha_" + clean.substr(0, mini(8, clean.length()))

static func cache_key(map_path: String, mtime: int = 0, fsize: int = 0, content_sha: String = "") -> String:
	if not content_sha.is_empty():
		var sk := normalize_sha_key(content_sha)
		if not sk.is_empty():
			return sk
	if map_path == CustomMapIOScript.BUILTIN or map_path == "builtin_arena" or map_path.ends_with("test_arena/map.tscn"):
		return "sha_OBIFPV"
	return ("%s|%d|%d|v3" % [map_path, mtime, fsize]).md5_text()

static func cache_key_for_map(m: Dictionary, map_path_override: String = "") -> String:
	if bool(m.get("builtin", false)):
		var b_csha := str(m.get("content_sha", m.get("_content_sha", m.get("map_code", "")))).strip_edges()
		if not b_csha.is_empty():
			var b_sk := normalize_sha_key(b_csha)
			if not b_sk.is_empty():
				return b_sk
		return "sha_OBIFPV"
	var mp := map_path_override if not map_path_override.is_empty() else str(m.get("path", m.get("map_path", "")))
	var csha := str(m.get("content_sha", m.get("_content_sha", m.get("map_code", "")))).strip_edges()
	if not csha.is_empty():
		var sk := normalize_sha_key(csha)
		if not sk.is_empty():
			if not mp.is_empty() and not CustomMapIOScript.is_builtin_map_ref(mp, m) and FileAccess.file_exists(mp):
				var is_map_item: bool = (str(m.get("path", "")) == mp) and not str(m.get("file_path", "")).ends_with(".obidemo")
				var l_mtime: int = int(m.get("mtime", 0)) if is_map_item else 0
				var l_fsize: int = int(m.get("file_size", 0)) if is_map_item else 0
				if l_mtime <= 0:
					l_mtime = FileAccess.get_modified_time(mp)
				if l_fsize <= 0:
					var lf := FileAccess.open(mp, FileAccess.READ)
					if lf:
						l_fsize = lf.get_length()
						lf.close()
				if l_mtime > 0 and l_fsize > 0:
					_legacy_key_map[sk] = cache_key(mp, l_mtime, l_fsize)
			return sk
	if CustomMapIOScript.is_builtin_map_ref(mp, m) or mp == "builtin_arena":
		return "sha_OBIFPV"
	var mtime := int(m.get("mtime", 0))
	var fsize := int(m.get("file_size", 0))
	if not mp.is_empty() and FileAccess.file_exists(mp):
		if mtime <= 0:
			mtime = FileAccess.get_modified_time(mp)
		if fsize <= 0:
			var f := FileAccess.open(mp, FileAccess.READ)
			if f:
				fsize = f.get_length()
				f.close()
	return cache_key(mp, mtime, fsize)

static func set_priority_key(key: String) -> void:
	priority_dkey = key

static func is_rendering() -> bool:
	return not _rendering_dkey.is_empty()

static func invalidate_cache_key(key: String) -> void:
	if key.is_empty():
		return
	_mem_thumbs.erase(key)
	for i in range(SHOT_COUNT):
		_mem_thumbs.erase("%s|t%d" % [key, i])
	_mem_full_shots.erase(key)
	_known_complete_keys.erase(key)
	_legacy_key_map.erase(key)

static func validate_custom_image(file_path: String) -> String:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return I18nScript.t("File not found")
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return I18nScript.t("Failed to open file")
	var sz := f.get_length()
	f.close()
	if sz > MAX_CUSTOM_IMG_BYTES:
		return I18nScript.t("Image is too large (max. 25 MB)")
	var img := Image.load_from_file(file_path)
	if img == null or img.is_empty():
		return I18nScript.t("Invalid image")
	if img.get_width() > MAX_CUSTOM_IMG_DIM or img.get_height() > MAX_CUSTOM_IMG_DIM:
		return I18nScript.t("Resolution exceeds 16K limit (%dx%d)") % [img.get_width(), img.get_height()]
	return ""

static func load_image_texture(file_path: String, max_w: int = 1920, max_h: int = 1080) -> Texture2D:
	if file_path.is_empty():
		return null
	var mtime: int = FileAccess.get_modified_time(file_path)
	if mtime <= 0 and not FileAccess.file_exists(file_path):
		return null
	var ckey := "img|%s|%d|%dx%d" % [file_path, mtime, max_w, max_h]
	if mtime > 0 and _mem_thumbs.has(ckey):
		var cached := _mem_thumbs[ckey] as Texture2D
		if cached != null:
			return cached
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return null
	var sz := f.get_length()
	f.close()
	if sz <= 0 or sz > MAX_CUSTOM_IMG_BYTES:
		return null
	var img := Image.load_from_file(file_path)
	if img == null or img.is_empty():
		return null
	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0 or w > MAX_CUSTOM_IMG_DIM or h > MAX_CUSTOM_IMG_DIM:
		return null
	if w > max_w or h > max_h:
		var aspect := float(w) / float(maxi(1, h))
		var nw := max_w
		var nh := int(float(max_w) / aspect)
		if nh > max_h:
			nh = max_h
			nw = int(float(max_h) * aspect)
		img.resize(maxi(1, nw), maxi(1, nh), Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(img)
	if tex != null and mtime > 0:
		_mem_thumbs[ckey] = tex
	return tex

static func find_all_custom_previews(base_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	if base_path.is_empty():
		return out
	var dir_path := base_path.get_base_dir()
	var stem := base_path.get_file()
	if stem.is_empty():
		return out
	var files_map := _get_dir_files_map(dir_path)
	if files_map.is_empty():
		return out
	var seen: Dictionary = {}
	for ext: String in IMG_EXTS:
		var k1 := (stem + "." + ext).to_lower()
		if files_map.has(k1):
			var p1 := dir_path.path_join(str(files_map[k1]))
			if not seen.has(p1):
				seen[p1] = true
				out.append(p1)
		var k2 := (stem + "_preview." + ext).to_lower()
		if files_map.has(k2):
			var p2 := dir_path.path_join(str(files_map[k2]))
			if not seen.has(p2):
				seen[p2] = true
				out.append(p2)
	for i in range(1, 21):
		for ext: String in IMG_EXTS:
			var kn1 := (stem + "_preview_%d.%s" % [i, ext]).to_lower()
			if files_map.has(kn1):
				var p_num := dir_path.path_join(str(files_map[kn1]))
				if not seen.has(p_num):
					seen[p_num] = true
					out.append(p_num)
			var kn2 := (stem + "_%d.%s" % [i, ext]).to_lower()
			if files_map.has(kn2):
				var p_num2 := dir_path.path_join(str(files_map[kn2]))
				if not seen.has(p_num2):
					seen[p_num2] = true
					out.append(p_num2)
	return out

static func find_first_custom_preview(base_path: String) -> String:
	if base_path.is_empty():
		return ""
	var dir_path := base_path.get_base_dir()
	var stem := base_path.get_file()
	if stem.is_empty():
		return ""
	var files_map := _get_dir_files_map(dir_path)
	if files_map.is_empty():
		return ""
	for ext: String in IMG_EXTS:
		var k1 := (stem + "." + ext).to_lower()
		if files_map.has(k1):
			return dir_path.path_join(str(files_map[k1]))
		var k2 := (stem + "_preview." + ext).to_lower()
		if files_map.has(k2):
			return dir_path.path_join(str(files_map[k2]))
	for i in range(1, 21):
		for ext: String in IMG_EXTS:
			var kn1 := (stem + "_preview_%d.%s" % [i, ext]).to_lower()
			if files_map.has(kn1):
				return dir_path.path_join(str(files_map[kn1]))
			var kn2 := (stem + "_%d.%s" % [i, ext]).to_lower()
			if files_map.has(kn2):
				return dir_path.path_join(str(files_map[kn2]))
	return ""

static func _has_cached_thumb_for_exact_key(key: String) -> bool:
	return FileAccess.file_exists(PREVIEW_CACHE_DIR.path_join(key + "_thumb_0.jpg")) \
		or FileAccess.file_exists(PREVIEW_CACHE_DIR.path_join(key + "_thumb.jpg")) \
		or FileAccess.file_exists(PREVIEW_CACHE_DIR.path_join(key + "_0.jpg"))

static func has_cached_thumb(key: String) -> bool:
	if key.is_empty():
		return false
	if _mem_thumbs.has(key) or _mem_thumbs.has(key + "|t0"):
		return true
	if _has_cached_thumb_for_exact_key(key):
		return true
	var leg := str(_legacy_key_map.get(key, ""))
	if not leg.is_empty() and leg != key:
		return _has_cached_thumb_for_exact_key(leg)
	return false

static func has_all_cached_shots(key: String, expected_count: int = SHOT_COUNT) -> bool:
	if key.is_empty():
		return false
	if _known_complete_keys.has(key):
		return true
	for i in range(expected_count):
		if not FileAccess.file_exists(PREVIEW_CACHE_DIR.path_join("%s_%d.jpg" % [key, i])):
			return false
		if not FileAccess.file_exists(PREVIEW_CACHE_DIR.path_join("%s_thumb_%d.jpg" % [key, i])):
			return false
	_known_complete_keys[key] = true
	return true

static func _thumb_candidates_for_key(key: String, shot_idx: int) -> PackedStringArray:
	var candidates := PackedStringArray([PREVIEW_CACHE_DIR.path_join("%s_thumb_%d.jpg" % [key, shot_idx])])
	if shot_idx == 0:
		candidates.append(PREVIEW_CACHE_DIR.path_join(key + "_thumb.jpg"))
	candidates.append(PREVIEW_CACHE_DIR.path_join("%s_%d.jpg" % [key, shot_idx]))
	return candidates

static func load_cached_thumb(key: String, shot_idx: int = 0) -> Texture2D:
	if key.is_empty():
		return null
	var mem_k := "%s|t%d" % [key, shot_idx]
	if shot_idx == 0 and _mem_thumbs.has(key):
		var m_tex0 := _mem_thumbs[key] as Texture2D
		if m_tex0 != null:
			return m_tex0
	if _mem_thumbs.has(mem_k):
		var m_tex := _mem_thumbs[mem_k] as Texture2D
		if m_tex != null:
			return m_tex
	var candidates := _thumb_candidates_for_key(key, shot_idx)
	var leg := str(_legacy_key_map.get(key, ""))
	if not leg.is_empty() and leg != key:
		candidates.append_array(_thumb_candidates_for_key(leg, shot_idx))
	for p in candidates:
		if not FileAccess.file_exists(p):
			continue
		var tex := load_image_texture(p, 480, 270)
		if tex != null:
			_mem_thumbs[mem_k] = tex
			if shot_idx == 0:
				_mem_thumbs[key] = tex
			return tex
	return null

static func load_cached_thumb_shots(key: String, max_count: int = SHOT_COUNT) -> Array:
	var out: Array = []
	if key.is_empty():
		return out
	for i in range(max_count):
		var tex := load_cached_thumb(key, i)
		if tex == null:
			if i == 0:
				return out
			break
		out.append(tex)
	return out

static func save_cached_thumb(key: String, img: Image, shot_idx: int = 0) -> void:
	if key.is_empty() or img == null or img.is_empty():
		return
	ensure_dir(PREVIEW_CACHE_DIR)
	var copy := img.duplicate() as Image
	if copy.get_width() != 480 or copy.get_height() != 270:
		copy.resize(480, 270, Image.INTERPOLATE_BILINEAR)
	copy.save_jpg(ProjectSettings.globalize_path(PREVIEW_CACHE_DIR.path_join("%s_thumb_%d.jpg" % [key, shot_idx])), 0.90)
	if shot_idx == 0:
		copy.save_jpg(ProjectSettings.globalize_path(PREVIEW_CACHE_DIR.path_join(key + "_thumb.jpg")), 0.90)
	var tex := ImageTexture.create_from_image(copy)
	if tex != null:
		_mem_thumbs["%s|t%d" % [key, shot_idx]] = tex
		if shot_idx == 0:
			_mem_thumbs[key] = tex
	mark_render_skipped(key, false)

static func save_cached_thumb_async(tree: SceneTree, key: String, img: Image, shot_idx: int = 0) -> Texture2D:
	if key.is_empty() or img == null or img.is_empty():
		return null
	if tree == null:
		save_cached_thumb(key, img, shot_idx)
		return load_cached_thumb(key, shot_idx)
	ensure_dir(PREVIEW_CACHE_DIR)
	var copy := img.duplicate() as Image
	var th_dst := ProjectSettings.globalize_path(PREVIEW_CACHE_DIR.path_join("%s_thumb_%d.jpg" % [key, shot_idx]))
	var th0_dst := ProjectSettings.globalize_path(PREVIEW_CACHE_DIR.path_join(key + "_thumb.jpg")) if shot_idx == 0 else ""
	var tid := WorkerThreadPool.add_task(func() -> void:
		if copy.get_width() != 480 or copy.get_height() != 270:
			copy.resize(480, 270, Image.INTERPOLATE_BILINEAR)
		copy.save_jpg(th_dst, 0.90)
		if not th0_dst.is_empty():
			copy.save_jpg(th0_dst, 0.90)
	)
	if tid >= 0:
		while not WorkerThreadPool.is_task_completed(tid):
			await tree.process_frame
		WorkerThreadPool.wait_for_task_completion(tid)
	else:
		if copy.get_width() != 480 or copy.get_height() != 270:
			copy.resize(480, 270, Image.INTERPOLATE_BILINEAR)
		copy.save_jpg(th_dst, 0.90)
		if not th0_dst.is_empty():
			copy.save_jpg(th0_dst, 0.90)
	var tex := ImageTexture.create_from_image(copy)
	if tex != null:
		_mem_thumbs["%s|t%d" % [key, shot_idx]] = tex
		if shot_idx == 0:
			_mem_thumbs[key] = tex
	mark_render_skipped(key, false)
	return tex

static func read_map_async(tree: SceneTree, path: String, read_fn: Callable) -> Dictionary:
	if tree == null or path.is_empty():
		return {}
	var res_box: Array = [{}]
	var tid := WorkerThreadPool.add_task(func() -> void:
		res_box[0] = read_fn.call(path)
	)
	if tid < 0:
		var sync_d = read_fn.call(path)
		return sync_d if sync_d is Dictionary else {}
	while not WorkerThreadPool.is_task_completed(tid):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(tid)
	var d = res_box[0]
	return d if d is Dictionary else {}

static func load_cached_shots(key: String) -> Array:
	if key.is_empty():
		return []
	if _mem_full_shots.has(key):
		var mem_arr = _mem_full_shots[key]
		if mem_arr is Array and (mem_arr as Array).size() >= SHOT_COUNT:
			return (mem_arr as Array).duplicate()
	var out: Array = []
	for i in range(10):
		var p := PREVIEW_CACHE_DIR.path_join("%s_%d.jpg" % [key, i])
		if not FileAccess.file_exists(p):
			break
		var tex := load_image_texture(p, 1280, 720)
		if tex != null:
			out.append(tex)
	if out.size() >= SHOT_COUNT:
		_mem_full_shots[key] = out
	return out

static func save_cached_shots(key: String, imgs: Array) -> void:
	if key.is_empty() or imgs.is_empty():
		return
	ensure_dir(PREVIEW_CACHE_DIR)
	var full_texs: Array = []
	var valid_cnt := 0
	for i in range(imgs.size()):
		var img := imgs[i] as Image
		if img == null or img.is_empty():
			continue
		var dst := ProjectSettings.globalize_path(PREVIEW_CACHE_DIR.path_join("%s_%d.jpg" % [key, i]))
		img.save_jpg(dst, 0.88)
		var f_tex := ImageTexture.create_from_image(img)
		if f_tex != null:
			full_texs.append(f_tex)
		save_cached_thumb(key, img, i)
		valid_cnt += 1
	if valid_cnt >= SHOT_COUNT:
		_known_complete_keys[key] = true
		if full_texs.size() >= SHOT_COUNT:
			_mem_full_shots[key] = full_texs
	mark_render_skipped(key, false)

static func save_cached_shots_async(tree: SceneTree, key: String, imgs: Array) -> void:
	if key.is_empty() or imgs.is_empty():
		return
	if tree == null:
		save_cached_shots(key, imgs)
		return
	ensure_dir(PREVIEW_CACHE_DIR)
	var jobs: Array = []
	for i in range(imgs.size()):
		var img := imgs[i] as Image
		if img == null or img.is_empty():
			continue
		jobs.append({
			"idx": i,
			"img": img,
			"thumb_img": null,
			"full_dst": ProjectSettings.globalize_path(PREVIEW_CACHE_DIR.path_join("%s_%d.jpg" % [key, i])),
			"th_dst": ProjectSettings.globalize_path(PREVIEW_CACHE_DIR.path_join("%s_thumb_%d.jpg" % [key, i])),
			"th0_dst": ProjectSettings.globalize_path(PREVIEW_CACHE_DIR.path_join(key + "_thumb.jpg")) if i == 0 else "",
		})
	if jobs.is_empty():
		return
	var tid := WorkerThreadPool.add_task(func() -> void:
		for job_v in jobs:
			var job: Dictionary = job_v
			var img_j := job["img"] as Image
			img_j.save_jpg(str(job["full_dst"]), 0.88)
			var th_copy := img_j.duplicate() as Image
			if th_copy.get_width() != 480 or th_copy.get_height() != 270:
				th_copy.resize(480, 270, Image.INTERPOLATE_BILINEAR)
			th_copy.save_jpg(str(job["th_dst"]), 0.90)
			var th0_p := str(job["th0_dst"])
			if not th0_p.is_empty():
				th_copy.save_jpg(th0_p, 0.90)
			job["thumb_img"] = th_copy
	)
	if tid >= 0:
		while not WorkerThreadPool.is_task_completed(tid):
			await tree.process_frame
		WorkerThreadPool.wait_for_task_completion(tid)
	else:
		save_cached_shots(key, imgs)
		return
	var full_texs: Array = []
	var slice_t := Time.get_ticks_usec()
	for job_v in jobs:
		var job: Dictionary = job_v
		var idx: int = int(job["idx"])
		var img_j := job["img"] as Image
		var th_j := job["thumb_img"] as Image
		var f_tex := ImageTexture.create_from_image(img_j)
		if f_tex != null:
			full_texs.append(f_tex)
		if th_j != null:
			var t_tex := ImageTexture.create_from_image(th_j)
			if t_tex != null:
				_mem_thumbs["%s|t%d" % [key, idx]] = t_tex
				if idx == 0:
					_mem_thumbs[key] = t_tex
		if Time.get_ticks_usec() - slice_t >= 3500:
			await tree.process_frame
			slice_t = Time.get_ticks_usec()
	if jobs.size() >= SHOT_COUNT:
		_known_complete_keys[key] = true
		if full_texs.size() >= SHOT_COUNT:
			_mem_full_shots[key] = full_texs
	mark_render_skipped(key, false)

static func render_map_5_shots(host_node: Node, map_meta_or_data: Dictionary, key: String = "", abort_check: Callable = Callable(), progress_cb: Callable = Callable(), only_first_thumb: bool = false) -> Array:
	if host_node == null or not is_instance_valid(host_node) or not host_node.is_inside_tree():
		return []
	var tree := host_node.get_tree()
	if tree == null:
		return []
	var dkey := key if not key.is_empty() else cache_key_for_map(map_meta_or_data)
	while not _rendering_dkey.is_empty():
		if abort_check.is_valid() and bool(abort_check.call()):
			return []
		await tree.process_frame
		if not is_instance_valid(host_node) or not host_node.is_inside_tree():
			return []
	var force_render := bool(map_meta_or_data.get("force_render", false))
	if only_first_thumb and has_cached_thumb(dkey) and not force_render:
		return []
	if not only_first_thumb and has_all_cached_shots(dkey) and not force_render:
		return []
	_rendering_dkey = dkey

	var path := str(map_meta_or_data.get("path", map_meta_or_data.get("map_path", "")))
	var demo_fp := str(map_meta_or_data.get("demo_file_path", ""))
	var is_b := bool(map_meta_or_data.get("builtin", false)) or CustomMapIOScript.is_builtin_map_ref(path, map_meta_or_data)
	var objs: Array = []
	var map_d: Dictionary = {}

	if is_b:
		var b_id := path if not path.is_empty() else CustomMapIOScript.BUILTIN
		map_d = CustomMapIOScript.load_builtin_map(b_id)
		if map_d.is_empty():
			map_d = CustomMapIOScript.builtin_map()
		objs = map_d.get("objects", [])
	else:
		if map_meta_or_data.get("objects") is Array:
			map_d = map_meta_or_data
		elif not path.is_empty() and FileAccess.file_exists(path):
			if not force_render:
				var ss := tree.root.get_node_or_null("SettingsService")
				var max_map_bytes: int = (int(ss.limit_map_mb) * 1024 * 1024) if ss else (15 * 1024 * 1024)
				var f := FileAccess.open(path, FileAccess.READ)
				var fsz: int = f.get_length() if f else 0
				if f:
					f.close()
				if fsz > max_map_bytes:
					_rendering_dkey = ""
					return []
			map_d = await read_map_async(tree, path, Callable(CustomMapIOScript, "opt_read_compiled"))
			if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host_node) or not host_node.is_inside_tree():
				_rendering_dkey = ""
				return []
			if map_d.is_empty():
				map_d = await read_map_async(tree, path, Callable(CustomMapIOScript, "read_map"))
		elif not demo_fp.is_empty() and FileAccess.file_exists(demo_fp):
			map_d = await read_map_async(tree, demo_fp, Callable(DemoFormatScript, "read_demo_embedded_map"))

		if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host_node) or not host_node.is_inside_tree():
			_rendering_dkey = ""
			return []
		if map_d.is_empty():
			_rendering_dkey = ""
			return []
		CustomMapIOScript.opt2_parts_setup(map_d)
		objs = map_d.get("objects", [])
		if not force_render:
			var ss := tree.root.get_node_or_null("SettingsService")
			var max_map_objs: int = int(ss.limit_map_objects) if ss else 25000
			if objs.size() > max_map_objs:
				_rendering_dkey = ""
				return []

	if progress_cb.is_valid():
		progress_cb.call(45.0)
	await tree.process_frame
	if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host_node) or not host_node.is_inside_tree():
		_rendering_dkey = ""
		return []

	var vp := SubViewport.new()
	vp.size = Vector2i(480, 270) if only_first_thumb else Vector2i(960, 540)
	vp.msaa_3d = Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.own_world_3d = true
	vp.physics_object_picking = false
	if objs.size() > 300:
		vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	host_node.add_child(vp)

	var arena = ARENA_SCENE.instantiate()
	arena.preview_only = true
	arena.defer_custom_build = true
	arena.editor_mode = false
	var pv_mt: String = CustomMapIOScript.get_map_type(map_d if not map_d.is_empty() else map_meta_or_data)
	arena.duel_mode = (pv_mt == CustomMapIOScript.MAP_TYPE_DUEL)
	arena.freeze_mode = (pv_mt == CustomMapIOScript.MAP_TYPE_FREEZE) or (pv_mt == CustomMapIOScript.MAP_TYPE_FREE_FLIGHT)
	arena.simple_flight_hud = (path == "builtin:free_flight")
	arena.custom_mode = true
	arena.no_std_light = bool(map_d.get("no_std_light", false))
	arena.custom_objects = objs
	if not map_d.is_empty() and arena.has_method("apply_custom_world_config"):
		arena.apply_custom_world_config(map_d)
	vp.add_child(arena)

	if map_d.has("arena_themes") and map_d["arena_themes"] is Dictionary:
		ArenaThemesScript.apply_map_themes(arena, map_d["arena_themes"])

	var built_ok := await CustomMapIOScript.build_all_preview_async(arena, objs, tree, abort_check, progress_cb)
	if not built_ok or (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host_node) or not host_node.is_inside_tree():
		if is_instance_valid(vp):
			vp.queue_free()
		_rendering_dkey = ""
		return []
	if map_d.get("decals") is Array and not (map_d["decals"] as Array).is_empty():
		CustomMapIOScript.build_decals(arena, map_d["decals"] as Array, true)

	var cam := Camera3D.new()
	cam.far = 800.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vp.add_child(cam)

	await tree.process_frame
	if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host_node) or not host_node.is_inside_tree():
		if is_instance_valid(vp):
			vp.queue_free()
		_rendering_dkey = ""
		return []

	var out_imgs: Array = []
	var a_y: float = arena.arena_size.y
	var y_scale: float = maxf(1.0, a_y / 25.0)
	var xz_scale: float = 1.0
	var b_dict: Variant = map_d.get("bounds", {})
	if b_dict is Dictionary:
		var b_sz: Variant = (b_dict as Dictionary).get("size", [])
		if b_sz is Array and (b_sz as Array).size() >= 3:
			var max_xz: float = maxf(float(b_sz[0]), float(b_sz[2]))
			if max_xz >= 180.0:
				xz_scale = 2.0
				y_scale = maxf(y_scale, 2.4)
	var is_headless := DisplayServer.get_name() == "headless"
	var view_count: int = 1 if only_first_thumb else SHOT_VIEWS.size()

	for i in range(view_count):
		if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host_node) or not host_node.is_inside_tree():
			if is_instance_valid(vp):
				vp.queue_free()
			_rendering_dkey = ""
			return []
		if progress_cb.is_valid():
			progress_cb.call(55.0 + (float(i + 1) / float(view_count)) * 40.0)
		var v = SHOT_VIEWS[i]
		var cpos := Vector3(v[0].x * xz_scale, v[0].y * y_scale, v[0].z * xz_scale)
		var ctarget := Vector3(v[1].x * xz_scale, v[1].y * y_scale * 0.4, v[1].z * xz_scale)
		cam.look_at_from_position(cpos, ctarget, v[2])
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await tree.process_frame
		if not is_headless:
			await RenderingServer.frame_post_draw
		if (abort_check.is_valid() and bool(abort_check.call())) or not is_instance_valid(host_node) or not host_node.is_inside_tree():
			if is_instance_valid(vp):
				vp.queue_free()
			_rendering_dkey = ""
			return []
		var shot_img := vp.get_texture().get_image()
		if shot_img != null and not shot_img.is_empty():
			out_imgs.append(shot_img)

	if is_instance_valid(vp):
		vp.queue_free()
	if not out_imgs.is_empty():
		if only_first_thumb:
			await save_cached_thumb_async(tree, dkey, out_imgs[0], 0)
		else:
			await save_cached_shots_async(tree, dkey, out_imgs)
	_rendering_dkey = ""
	return out_imgs

static func _trash_dir(bucket: String) -> String:
	return TRASH_ROOT_DIR.path_join(bucket)

static func _index_path(bucket: String) -> String:
	return _trash_dir(bucket).path_join("trash_index.json")

static func _read_index(bucket: String) -> Dictionary:
	var ip := _index_path(bucket)
	if not FileAccess.file_exists(ip):
		_trash_idx_cache.erase(bucket)
		return {}
	var mtime: int = FileAccess.get_modified_time(ip)
	var cached = _trash_idx_cache.get(bucket, null)
	if cached is Dictionary and mtime > 0 and int(cached.get("mtime", -1)) == mtime and cached.get("idx") is Dictionary:
		return (cached["idx"] as Dictionary).duplicate(true)
	var txt := FileAccess.get_file_as_string(ip)
	var parsed = JSON.parse_string(txt)
	var idx: Dictionary = parsed if parsed is Dictionary else {}
	if mtime > 0:
		_trash_idx_cache[bucket] = {"mtime": mtime, "idx": idx.duplicate(true)}
	return idx

static func _write_index(bucket: String, idx: Dictionary) -> void:
	ensure_dir(_trash_dir(bucket))
	var ip := _index_path(bucket)
	var f := FileAccess.open(ip, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(idx, "\t"))
		f.close()
	var mtime: int = FileAccess.get_modified_time(ip)
	_trash_idx_cache[bucket] = {"mtime": mtime, "idx": idx.duplicate(true)}

static func purge_expired(bucket: String) -> void:
	var idx := _read_index(bucket)
	if idx.is_empty():
		return
	var now := int(Time.get_unix_time_from_system())
	var changed := false
	for tid in idx.keys():
		var entry: Dictionary = idx[tid]
		var trashed_at := int(entry.get("trashed_at", now))
		if now - trashed_at >= TRASH_TTL_SEC:
			_remove_trash_files(bucket, entry)
			idx.erase(tid)
			changed = true
	if changed:
		_write_index(bucket, idx)

static func _remove_trash_files(bucket: String, entry: Dictionary) -> void:
	var tdir := _trash_dir(bucket)
	var main_f := str(entry.get("trash_file", ""))
	if not main_f.is_empty():
		var gp := ProjectSettings.globalize_path(tdir.path_join(main_f))
		if FileAccess.file_exists(gp):
			DirAccess.remove_absolute(gp)
	var sidecars = entry.get("sidecars", [])
	if sidecars is Array:
		for sc in sidecars:
			if sc is Dictionary:
				var tf := str(sc.get("trash_file", ""))
				if not tf.is_empty():
					var gsc := ProjectSettings.globalize_path(tdir.path_join(tf))
					if FileAccess.file_exists(gsc):
						DirAccess.remove_absolute(gsc)

static func _move_file(src_path: String, dst_path: String) -> bool:
	var g_src := ProjectSettings.globalize_path(src_path)
	var g_dst := ProjectSettings.globalize_path(dst_path)
	if not FileAccess.file_exists(g_src):
		return false
	var parent_dir := g_dst.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent_dir):
		DirAccess.make_dir_recursive_absolute(parent_dir)
	var err := DirAccess.rename_absolute(g_src, g_dst)
	if err == OK:
		return true
	err = DirAccess.copy_absolute(g_src, g_dst)
	if err == OK:
		DirAccess.remove_absolute(g_src)
		return true
	return false

static func _stage_to_trash_idx(tdir: String, idx: Dictionary, now: int, orig_path: String, display_name: String, extra: Dictionary = {}, sidecar_paths: PackedStringArray = PackedStringArray()) -> bool:
	if orig_path.is_empty() or not FileAccess.file_exists(orig_path):
		return false
	var tid := "%d_%s" % [now, orig_path.md5_text().substr(0, 8)]
	var trash_file := "%s_%s" % [tid, orig_path.get_file()]
	if not _move_file(orig_path, tdir.path_join(trash_file)):
		return false
	var saved_sidecars: Array = []
	for i in range(sidecar_paths.size()):
		var sp := sidecar_paths[i]
		if sp.is_empty() or not FileAccess.file_exists(sp):
			continue
		var stf := "%s_sc%d_%s" % [tid, i, sp.get_file()]
		if _move_file(sp, tdir.path_join(stf)):
			saved_sidecars.append({"orig_path": sp, "trash_file": stf})
	idx[tid] = {
		"id": tid,
		"orig_path": orig_path,
		"trash_file": trash_file,
		"name": display_name,
		"trashed_at": now,
		"extra": extra,
		"sidecars": saved_sidecars,
	}
	return true

static func move_to_trash(bucket: String, orig_path: String, display_name: String, extra: Dictionary = {}, sidecar_paths: PackedStringArray = PackedStringArray()) -> bool:
	var tdir := _trash_dir(bucket)
	ensure_dir(tdir)
	var idx := _read_index(bucket)
	var now := int(Time.get_unix_time_from_system())
	if not _stage_to_trash_idx(tdir, idx, now, orig_path, display_name, extra, sidecar_paths):
		return false
	_write_index(bucket, idx)
	return true

static func move_many_to_trash(bucket: String, items: Array) -> int:
	if items.is_empty():
		return 0
	var tdir := _trash_dir(bucket)
	ensure_dir(tdir)
	var idx := _read_index(bucket)
	var now := int(Time.get_unix_time_from_system())
	var moved := 0
	for item in items:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var orig_path := str(d.get("path", ""))
		var display_name := str(d.get("name", orig_path.get_file()))
		var extra: Dictionary = d.get("extra", {}) if d.get("extra", {}) is Dictionary else {}
		if _stage_to_trash_idx(tdir, idx, now, orig_path, display_name, extra):
			moved += 1
	if moved > 0:
		_write_index(bucket, idx)
	return moved

static func list_trash(bucket: String) -> Array:
	purge_expired(bucket)
	var idx := _read_index(bucket)
	var now := int(Time.get_unix_time_from_system())
	var out: Array = []
	for tid in idx:
		var e: Dictionary = idx[tid].duplicate(true)
		var rem_sec := maxi(0, TRASH_TTL_SEC - (now - int(e.get("trashed_at", now))))
		e["days_left"] = int(ceil(float(rem_sec) / 86400.0))
		out.append(e)
	out.sort_custom(func(a, b): return int(a.get("trashed_at", 0)) > int(b.get("trashed_at", 0)))
	return out

static func count_trash(bucket: String) -> int:
	return _read_index(bucket).size()

static func restore_from_trash(bucket: String, tid: String) -> bool:
	var idx := _read_index(bucket)
	if not idx.has(tid):
		return false
	var entry: Dictionary = idx[tid]
	var tdir := _trash_dir(bucket)
	var src := tdir.path_join(str(entry.get("trash_file", "")))
	var dst := str(entry.get("orig_path", ""))
	if dst.is_empty():
		return false
	if FileAccess.file_exists(dst):
		var base := dst.get_basename()
		var ext := dst.get_extension()
		dst = "%s_restored_%d.%s" % [base, int(Time.get_unix_time_from_system()) % 10000, ext]
	if not _move_file(src, dst):
		return false
	var sidecars = entry.get("sidecars", [])
	if sidecars is Array:
		for sc in sidecars:
			if sc is Dictionary:
				var s_src := tdir.path_join(str(sc.get("trash_file", "")))
				var s_dst := str(sc.get("orig_path", ""))
				if not s_dst.is_empty():
					_move_file(s_src, s_dst)
	idx.erase(tid)
	_write_index(bucket, idx)
	return true

static func trash_item_file_path(bucket: String, item: Dictionary) -> String:
	var tf := str(item.get("trash_file", ""))
	if tf.is_empty():
		return ""
	return _trash_dir(bucket).path_join(tf)

static func trash_sidecar_paths(bucket: String, item: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var tdir := _trash_dir(bucket)
	var sidecars = item.get("sidecars", [])
	if sidecars is Array:
		for sc in sidecars:
			if sc is Dictionary:
				var stf := str(sc.get("trash_file", ""))
				if not stf.is_empty():
					var full_p := tdir.path_join(stf)
					if FileAccess.file_exists(full_p):
						out.append(full_p)
	return out

static func delete_forever(bucket: String, tid: String) -> bool:
	var idx := _read_index(bucket)
	if not idx.has(tid):
		return false
	_remove_trash_files(bucket, idx[tid])
	idx.erase(tid)
	_write_index(bucket, idx)
	return true

# --- Постоянные настройки превью (отмена авто-рендера, скрытие баннера лимитов) ---
const UI_PREFS_PATH := "user://preview_cache/ui_prefs.json"
static var _ui_prefs_loaded: bool = false
static var _ui_prefs: Dictionary = {}

static func _ensure_ui_prefs() -> void:
	if _ui_prefs_loaded:
		return
	_ui_prefs_loaded = true
	if not FileAccess.file_exists(UI_PREFS_PATH):
		_ui_prefs = {"skipped_renders": {}, "limit_dismissed": {}}
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(UI_PREFS_PATH))
	if parsed is Dictionary:
		_ui_prefs = parsed
	else:
		_ui_prefs = {}
	if not (_ui_prefs.get("skipped_renders") is Dictionary):
		_ui_prefs["skipped_renders"] = {}
	if not (_ui_prefs.get("limit_dismissed") is Dictionary):
		_ui_prefs["limit_dismissed"] = {}

static func _save_ui_prefs() -> void:
	ensure_dir(PREVIEW_CACHE_DIR)
	var f := FileAccess.open(UI_PREFS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_ui_prefs, "\t"))
		f.close()

static func is_render_skipped(key: String) -> bool:
	if key.is_empty():
		return false
	_ensure_ui_prefs()
	var sk: Dictionary = _ui_prefs.get("skipped_renders", {})
	return bool(sk.get(key, false))

static func mark_render_skipped(key: String, skipped: bool = true) -> void:
	if key.is_empty():
		return
	_ensure_ui_prefs()
	var sk: Dictionary = _ui_prefs.get("skipped_renders", {})
	var changed := false
	if skipped:
		if not sk.has(key):
			sk[key] = true
			changed = true
	else:
		if sk.has(key):
			sk.erase(key)
			changed = true
	if changed:
		_ui_prefs["skipped_renders"] = sk
		_save_ui_prefs()

static func mark_many_skipped(keys: Array) -> void:
	if keys.is_empty():
		return
	_ensure_ui_prefs()
	var sk: Dictionary = _ui_prefs.get("skipped_renders", {})
	var changed := false
	for k in keys:
		var ks := str(k)
		if not ks.is_empty() and not sk.has(ks):
			sk[ks] = true
			changed = true
	if changed:
		_ui_prefs["skipped_renders"] = sk
		_save_ui_prefs()

static func is_limit_dismissed(bucket: String) -> bool:
	_ensure_ui_prefs()
	var ld: Dictionary = _ui_prefs.get("limit_dismissed", {})
	return bool(ld.get(bucket, false))

static func set_limit_dismissed(bucket: String, dismissed: bool) -> void:
	_ensure_ui_prefs()
	var ld: Dictionary = _ui_prefs.get("limit_dismissed", {})
	ld[bucket] = dismissed
	_ui_prefs["limit_dismissed"] = ld
	_save_ui_prefs()

static func get_ui_pref(key: String, default_val: Variant = null) -> Variant:
	_ensure_ui_prefs()
	return _ui_prefs.get(key, default_val)

static func set_ui_pref(key: String, val: Variant) -> void:
	_ensure_ui_prefs()
	_ui_prefs[key] = val
	_save_ui_prefs()

static func _recent_map_key(map_path: String) -> String:
	var p := map_path.strip_edges()
	if p.is_empty():
		return ""
	if CustomMapIOScript.is_builtin_map_ref(p, {}):
		return CustomMapIOScript.BUILTIN
	return p.get_file()

static func touch_recent_map(map_path: String, ts_override: int = 0) -> void:
	var rk := _recent_map_key(map_path)
	if rk.is_empty():
		return
	_ensure_ui_prefs()
	var rm: Dictionary = _ui_prefs.get("recent_maps", {}) if _ui_prefs.get("recent_maps") is Dictionary else {}
	var now_ts: int = ts_override if ts_override > 0 else int(Time.get_unix_time_from_system())
	rm[rk] = now_ts
	_ui_prefs["recent_maps"] = rm
	_save_ui_prefs()

static func get_recent_map_time(map_path: String) -> int:
	var rk := _recent_map_key(map_path)
	if rk.is_empty():
		return 0
	_ensure_ui_prefs()
	var rm = _ui_prefs.get("recent_maps", null)
	if rm is Dictionary:
		return int((rm as Dictionary).get(rk, 0))
	return 0
