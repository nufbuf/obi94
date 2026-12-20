class_name TextureStore
extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

const EXT_TEX := "obitex"
const DIR := "user://textures"
const META_INDEX_PATH := "user://textures_meta_index.bin"
const META_INDEX_VER := 1
const MAX_LIB := 500
const MAX_PACK_TEX := 60
const MAX_FILE := ObiContainer.MAX_FILE

const ObiContainer = preload("res://scripts/maps/obi_container.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const TextureSpherePreview = preload("res://scripts/maps/texture_sphere_preview.gd")

static var _items: Array = []
static var _scanned: bool = false
static var _meta_by_id: Dictionary = {}
static var _meta_index_loaded: bool = false
static var _rec_cache: Dictionary = {}
static var _last_dir_sig: String = ""


static func ensure_loader_hook() -> void:
	if not TextureLib.fallback_loader.is_valid():
		TextureLib.fallback_loader = Callable(TextureStore, "load_texture")


static func _ensure_meta_index_loaded() -> void:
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
	if data is Dictionary and int(data.get("ver", 0)) == META_INDEX_VER and data.get("items") is Dictionary:
		var raw: Dictionary = data["items"]
		for k in raw:
			var rec = raw[k]
			if rec is Dictionary and rec.get("idx") is Dictionary:
				_meta_by_id[str(k)] = {
					"mtime": int(rec.get("mtime", 0)),
					"idx": (rec["idx"] as Dictionary).duplicate()
				}


static func _save_meta_index() -> void:
	var f := FileAccess.open(META_INDEX_PATH, FileAccess.WRITE)
	if f != null:
		f.store_var({"ver": META_INDEX_VER, "items": _meta_by_id})
		f.close()


static func _path_of(id: String) -> String:
	return DIR.path_join(id + "." + EXT_TEX)


static func _compute_dir_sig() -> String:
	var da := DirAccess.open(DIR)
	if da == null:
		return ""
	var parts := PackedStringArray()
	var cnt := 0
	for fn in da.get_files():
		if cnt >= MAX_LIB:
			break
		if fn.get_extension().to_lower() != EXT_TEX:
			continue
		cnt += 1
		var fp := DIR.path_join(fn)
		parts.append("%s|%d" % [fn, FileAccess.get_modified_time(fp)])
	return ";".join(parts)


static func _index_from_meta(id: String, m_meta: Dictionary) -> Dictionary:
	var decl_sha: String = str(m_meta.get("content_sha", ""))
	var sig_status := AuthorCrypto.SIG_UNSIGNED
	var aid: String = str(m_meta.get("author_id", ""))
	if m_meta.has("sig") or m_meta.has("pub"):
		if decl_sha.is_empty():
			sig_status = AuthorCrypto.SIG_INVALID
			aid = ""
		else:
			var vr := ObiContainer.verify_meta("tex", decl_sha, m_meta)
			sig_status = str(vr.get("sig_status", AuthorCrypto.SIG_UNSIGNED))
			if sig_status == AuthorCrypto.SIG_VALID:
				aid = str(vr.get("author_id", aid))
			else:
				aid = ""
	elif m_meta.has("pack_sig_status"):
		sig_status = str(m_meta.get("pack_sig_status", AuthorCrypto.SIG_UNSIGNED))
	var img_sha: String = str(m_meta.get("img_sha", ""))
	return {
		"id": id,
		"name": str(m_meta.get("name", I18nScript.t("Texture"))).substr(0, 32),
		"author": str(m_meta.get("author", "")).substr(0, 32),
		"author_id": aid,
		"content_sha": img_sha if not img_sha.is_empty() else decl_sha,
		"sig_status": sig_status,
		"w": int(m_meta.get("w", 0)),
		"h": int(m_meta.get("h", 0)),
		"seamless": bool(m_meta.get("seamless", false)),
	}


static func _index_from_rec(rec: Dictionary, sig_status: String = AuthorCrypto.SIG_UNSIGNED) -> Dictionary:
	return {
		"id": str(rec.get("id", "")),
		"name": str(rec.get("name", I18nScript.t("Texture"))).substr(0, 32),
		"author": str(rec.get("author", "")).substr(0, 32),
		"author_id": str(rec.get("author_id", "")),
		"content_sha": str(rec.get("content_sha", "")),
		"sig_status": sig_status,
		"w": int(rec.get("w", 0)),
		"h": int(rec.get("h", 0)),
		"seamless": bool(rec.get("seamless", false)),
	}


static func scan() -> void:
	ensure_loader_hook()
	_items.clear()
	_scanned = true
	_ensure_meta_index_loaded()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var sig_parts := PackedStringArray()
	var seen_ids: Dictionary = {}
	var index_changed := false
	for fn in DirAccess.get_files_at(DIR):
		if _items.size() >= MAX_LIB:
			break
		if fn.get_extension().to_lower() != EXT_TEX:
			continue
		var id := fn.get_basename().to_lower()
		var fp := DIR.path_join(fn)
		var mtime := FileAccess.get_modified_time(fp)
		sig_parts.append("%s|%d" % [fn, mtime])
		seen_ids[id] = true
		var cached_meta = _meta_by_id.get(id, null)
		if cached_meta is Dictionary and mtime > 0 and int(cached_meta.get("mtime", -1)) == mtime and cached_meta.get("idx") is Dictionary:
			_items.append((cached_meta["idx"] as Dictionary).duplicate())
			continue
		var idx: Dictionary = {}
		if TextureLib.id_ok(id):
			var m_meta := ObiContainer.read_file_meta(fp)
			if not m_meta.is_empty() and m_meta.has("name"):
				idx = _index_from_meta(id, m_meta)
		if idx.is_empty():
			var rec := load_texture(id)
			if not rec.is_empty():
				idx = _index_from_rec(rec, str(rec.get("_sig_status", AuthorCrypto.SIG_UNSIGNED)))
		if not idx.is_empty():
			_meta_by_id[id] = {"mtime": mtime, "idx": idx.duplicate()}
			_items.append(idx)
			index_changed = true
	for old_id in _meta_by_id.keys():
		if not seen_ids.has(old_id):
			_meta_by_id.erase(old_id)
			_rec_cache.erase(old_id)
			index_changed = true
	if index_changed:
		_save_meta_index()
	_last_dir_sig = ";".join(sig_parts)


static func list() -> Array:
	ensure_loader_hook()
	if not _scanned or _compute_dir_sig() != _last_dir_sig:
		scan()
	return _items.duplicate(true)


static func load_texture(id: String) -> Dictionary:
	ensure_loader_hook()
	var clean_id := id.strip_edges().to_lower()
	if not TextureLib.id_ok(clean_id):
		return {}
	var fp := _path_of(clean_id)
	if not FileAccess.file_exists(fp):
		return {}
	var mtime := FileAccess.get_modified_time(fp)
	var cached = _rec_cache.get(clean_id, null)
	if cached is Dictionary and mtime > 0 and int(cached.get("mtime", -1)) == mtime and cached.get("rec") is Dictionary:
		return (cached["rec"] as Dictionary).duplicate(true)
	var bytes := FileAccess.get_file_as_bytes(fp)
	if bytes.is_empty() or bytes.size() > MAX_FILE:
		return {}
	var u := ObiContainer.unpack(bytes)
	if not bool(u.get("ok", false)) or str(u.get("kind", "")) != "tex":
		return {}
	var pl = u.get("payload")
	if not (pl is Dictionary):
		return {}
	var cln := TextureLib.clean_rec((pl as Dictionary).get("tex"))
	if cln.is_empty():
		return {}
	var m_meta: Dictionary = u.get("meta", {}) if u.get("meta") is Dictionary else {}
	var sig_st: String = str(u.get("sig_status", AuthorCrypto.SIG_UNSIGNED))
	var aid: String = str(u.get("author_id", ""))
	if aid.is_empty():
		aid = str(m_meta.get("author_id", cln.get("author_id", "")))
	if sig_st == AuthorCrypto.SIG_UNSIGNED and m_meta.has("pack_sig_status"):
		sig_st = str(m_meta.get("pack_sig_status", AuthorCrypto.SIG_UNSIGNED))
	if not aid.is_empty():
		cln["author_id"] = aid
	cln["_sig_status"] = sig_st
	cln["_author_id"] = aid
	if mtime > 0:
		if _rec_cache.size() >= 128:
			_rec_cache.clear()
		_rec_cache[clean_id] = {"mtime": mtime, "rec": cln.duplicate(true)}
	return cln


static func read_raw_bytes(id: String) -> PackedByteArray:
	var clean_id := id.strip_edges().to_lower()
	if not TextureLib.id_ok(clean_id):
		return PackedByteArray()
	var fp := _path_of(clean_id)
	if not FileAccess.file_exists(fp):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(fp)


static func _write_rec_to_path(rec: Dictionary, path: String, meta_extra: Dictionary = {}, sign_protected: bool = true) -> bool:
	var cln := TextureLib.clean_rec(rec)
	if cln.is_empty():
		return false
	var aid: String = str(cln.get("author_id", ""))
	if sign_protected and aid.is_empty():
		aid = AuthorCrypto.get_my_author_id()
		cln["author_id"] = aid
	var m := {
		"app": "obi-fpv",
		"id": str(cln["id"]),
		"name": str(cln["name"]),
		"author": str(cln["author"]),
		"author_id": aid,
		"img_sha": str(cln["content_sha"]),
		"w": int(cln["w"]),
		"h": int(cln["h"]),
		"seamless": bool(cln["seamless"]),
		"protected": sign_protected,
	}
	for mk in meta_extra:
		m[mk] = meta_extra[mk]
	var sign_key: CryptoKey = AuthorCrypto.get_or_create_key() if sign_protected else null
	var bytes := ObiContainer.pack("tex", {"tex": cln}, m, sign_key)
	if bytes.is_empty() or bytes.size() > MAX_FILE:
		return false
	var dir_path := path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true


static func install_rec(rec: Dictionary, meta_override: Dictionary = {}, raw_obi: PackedByteArray = PackedByteArray()) -> String:
	ensure_loader_hook()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if not raw_obi.is_empty():
		var u := ObiContainer.unpack(raw_obi)
		if bool(u.get("ok", false)) and str(u.get("kind", "")) == "tex":
			var pl = u.get("payload")
			var cln_raw := TextureLib.clean_rec((pl as Dictionary).get("tex")) if pl is Dictionary else {}
			if not cln_raw.is_empty():
				var tid := str(cln_raw["id"])
				var dst := _path_of(tid)
				var f := FileAccess.open(dst, FileAccess.WRITE)
				if f != null:
					f.store_buffer(raw_obi)
					f.close()
					_meta_by_id.erase(tid)
					_rec_cache.erase(tid)
					_last_dir_sig = ""
					return tid

	var cln := TextureLib.clean_rec(rec)
	if cln.is_empty():
		return ""
	var id := str(cln["id"])
	var ex := load_texture(id)
	if not ex.is_empty() and str(ex.get("content_sha", "")) == str(cln.get("content_sha", "")):
		return id
	var fp := _path_of(id)
	var extra := {}
	if meta_override.has("pack_sig_status"):
		extra["pack_sig_status"] = str(meta_override["pack_sig_status"])
	if meta_override.has("author_id") and str(cln.get("author_id", "")).is_empty():
		cln["author_id"] = str(meta_override["author_id"])
	if not _write_rec_to_path(cln, fp, extra, false):
		return ""
	_meta_by_id.erase(id)
	_rec_cache.erase(id)
	_last_dir_sig = ""
	return id


static func import_image(file_path: String, display_name: String = "", author_name: String = "", max_dim: int = TextureLib.DEFAULT_IMPORT_DIM, make_seamless: bool = true, sign_protected: bool = true) -> Dictionary:
	ensure_loader_hook()
	var rec := TextureLib.build_from_image_file(file_path, display_name, author_name, max_dim, make_seamless)
	if rec.is_empty():
		return {"ok": false, "id": "", "rec": {}, "err": I18nScript.t("Failed to load or process image")}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var id := str(rec["id"])
	var fp := _path_of(id)
	if not _write_rec_to_path(rec, fp, {}, sign_protected):
		return {"ok": false, "id": "", "rec": {}, "err": I18nScript.t("Failed to save texture to library")}
	_meta_by_id.erase(id)
	_rec_cache.erase(id)
	_last_dir_sig = ""
	var loaded := load_texture(id)
	return {"ok": true, "id": id, "rec": loaded if not loaded.is_empty() else rec, "err": ""}


static func add_file(path: String) -> Dictionary:
	ensure_loader_hook()
	if path.get_extension().to_lower() != EXT_TEX:
		return {"ok": false, "err": I18nScript.t("Requires an .obitex file")}
	if not FileAccess.file_exists(path):
		return {"ok": false, "err": I18nScript.t("File not found")}
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or bytes.size() > MAX_FILE:
		return {"ok": false, "err": I18nScript.t("Failed to read file or it is too large")}
	if not ObiContainer.is_container(bytes):
		return {"ok": false, "err": I18nScript.t("File is corrupted or not an OBI2 texture")}
	var u := ObiContainer.unpack(bytes)
	if not bool(u.get("ok", false)) or str(u.get("kind", "")) != "tex":
		return {"ok": false, "err": str(u.get("err", I18nScript.t("File is corrupted or not a texture")))}
	var pl = u.get("payload")
	if not (pl is Dictionary):
		return {"ok": false, "err": I18nScript.t("Empty contents")}
	var cln := TextureLib.clean_rec((pl as Dictionary).get("tex"))
	if cln.is_empty():
		return {"ok": false, "err": I18nScript.t("Texture data is corrupted")}
	var meta_d: Dictionary = u.get("meta", {}) if u.get("meta") is Dictionary else {}
	var sig_st: String = str(u.get("sig_status", AuthorCrypto.SIG_UNSIGNED))
	var aid: String = str(u.get("author_id", ""))
	if aid.is_empty():
		aid = str(cln.get("author_id", ""))
	return {
		"ok": true,
		"err": "",
		"kind": "tex",
		"tex": cln,
		"textures": [cln],
		"parts": [],
		"deps": {},
		"author": str(cln.get("author", "")),
		"author_id": aid,
		"sig_status": sig_st,
		"content_sha": str(u.get("content_sha", "")),
		"meta": meta_d,
		"protected": bool(meta_d.get("protected", false)),
		"raw_obi": bytes,
		"tex_raws": {str(cln["id"]): bytes},
		"part": {},
		"preview": [],
		"cost_pct": 0.0,
		"hash": str(cln.get("content_sha", "")),
		"lights": 0,
	}


static func export_texture(id: String, path: String, meta: Dictionary = {}) -> bool:
	var clean_id := id.strip_edges().to_lower()
	if not TextureLib.id_ok(clean_id):
		return false
	var dst := path
	if dst.get_extension().to_lower() != EXT_TEX:
		dst += "." + EXT_TEX
	var raw := read_raw_bytes(clean_id)
	var want_resign: bool = bool(meta.get("resign", false))
	if not raw.is_empty() and not want_resign:
		var u := ObiContainer.unpack(raw)
		if bool(u.get("ok", false)) and str(u.get("sig_status", "")) == AuthorCrypto.SIG_VALID:
			var f := FileAccess.open(dst, FileAccess.WRITE)
			if f != null:
				f.store_buffer(raw)
				f.close()
				return true
	var rec := load_texture(clean_id)
	if rec.is_empty():
		rec = TextureLib.get_tex_rec(clean_id)
	if rec.is_empty():
		return false
	var clean_rec := TextureLib.clean_rec(rec)
	if clean_rec.is_empty():
		return false
	if meta.has("name"):
		clean_rec["name"] = str(meta["name"]).strip_edges().substr(0, 32)
	if meta.has("author"):
		clean_rec["author"] = str(meta["author"]).strip_edges().substr(0, 32)
	var sign_prot: bool = bool(meta.get("protected", true))
	return _write_rec_to_path(clean_rec, dst, {}, sign_prot)


static func remove(id: String) -> bool:
	var clean_id := id.strip_edges().to_lower()
	if not TextureLib.id_ok(clean_id):
		return false
	var rec := load_texture(clean_id)
	var ok := DirAccess.remove_absolute(ProjectSettings.globalize_path(_path_of(clean_id))) == OK
	_items = _items.filter(func(x): return str(x["id"]) != clean_id)
	_meta_by_id.erase(clean_id)
	_rec_cache.erase(clean_id)
	_last_dir_sig = ""
	if not rec.is_empty():
		TextureSpherePreview.invalidate(rec)
	_save_meta_index()
	return ok
