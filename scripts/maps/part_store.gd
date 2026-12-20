class_name PartStore
extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

const EXT_PART := "obipart"
const EXT_PACK := "obipack"
const DIR := "user://parts"
const PACK_DIR := "user://packs"
const MAX_FILE := ObiContainer.MAX_FILE
const MAX_LIB := 500
const MAX_PACK := 60
const MAX_DEPS := 64
const MAX_OBJS := 5000
const PREVIEW_MAX := 200

const IO = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const TextureStore = preload("res://scripts/maps/texture_store.gd")
const META_INDEX_PATH := "user://parts_meta_index.bin"
const META_INDEX_VER := 1

static var _items: Array = []
static var _prev: Dictionary = {}
static var _scanned: bool = false
static var _meta_by_id: Dictionary = {}
static var _meta_index_loaded: bool = false
static var _part_cache: Dictionary = {}
static var _last_dir_sig: String = ""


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


static func _compute_dir_sig() -> String:
	var da := DirAccess.open(DIR)
	if da == null:
		return ""
	var parts := PackedStringArray()
	var cnt := 0
	for fn in da.get_files():
		if cnt >= MAX_LIB:
			break
		if fn.get_extension().to_lower() != EXT_PART:
			continue
		cnt += 1
		var fp := DIR.path_join(fn)
		parts.append("%s|%d" % [fn, FileAccess.get_modified_time(fp)])
	return ";".join(parts)


static func scan() -> void:
	_items.clear()
	_prev.clear()
	_scanned = true
	_ensure_meta_index_loaded()
	DirAccess.make_dir_recursive_absolute(DIR)
	var sig_parts := PackedStringArray()
	var seen_ids: Dictionary = {}
	var index_changed := false
	for fn in DirAccess.get_files_at(DIR):
		if _items.size() >= MAX_LIB:
			break
		if fn.get_extension().to_lower() != EXT_PART:
			continue
		var id := fn.get_basename()
		var fp := DIR.path_join(fn)
		var mtime := FileAccess.get_modified_time(fp)
		sig_parts.append("%s|%d" % [fn, mtime])
		seen_ids[id] = true
		var cached_meta = _meta_by_id.get(id, null)
		if cached_meta is Dictionary and mtime > 0 and int(cached_meta.get("mtime", -1)) == mtime and cached_meta.get("idx") is Dictionary:
			_items.append((cached_meta["idx"] as Dictionary).duplicate())
			continue
		var idx: Dictionary = {}
		if _id_ok(id):
			var m_meta := ObiContainer.read_file_meta(fp)
			if not m_meta.is_empty() and m_meta.has("name"):
				idx = {
					"id": id,
					"name": str(m_meta.get("name", I18nScript.t("Part"))).substr(0, 32),
					"author": str(m_meta.get("author", "")).substr(0, 32),
					"remix": bool(m_meta.get("remix", true)),
				}
		if idx.is_empty():
			var p := load_part(id)
			if not p.is_empty():
				idx = _index_of(p)
		if not idx.is_empty():
			_meta_by_id[id] = {"mtime": mtime, "idx": idx.duplicate()}
			_items.append(idx)
			index_changed = true
	for old_id in _meta_by_id.keys():
		if not seen_ids.has(old_id):
			_meta_by_id.erase(old_id)
			_part_cache.erase(old_id)
			index_changed = true
	if index_changed:
		_save_meta_index()
	_last_dir_sig = ";".join(sig_parts)


static func list() -> Array:
	if not _scanned or _compute_dir_sig() != _last_dir_sig:
		scan()
	return _items.duplicate()


static func add_file(path: String) -> Dictionary:
	Opt2Prof.b("imp.load")
	var res := _add_file(path)
	Opt2Prof.e("imp.load")
	return res


static func install(part: Dictionary, deps: Dictionary = {}) -> String:
	if not _id_ok(str(part.get("id", ""))):
		return ""
	DirAccess.make_dir_recursive_absolute(DIR)
	for k in deps:
		if deps[k] is Dictionary and _store_one(deps[k], false) == "":
			return ""
	return _store_one(part, true)


static func export_part(id: String, path: String, meta: Dictionary) -> bool:
	var p := load_part(id)
	if p.is_empty() and PartLib.has_part(id):
		p = _clean(PartLib.get_part(id))
	if p.is_empty():
		return false
	var b := _bundle_of(p)
	if b.is_empty():
		return false
	return _write("part", {"part": p, "deps": b["deps"]}, meta, path)


static func export_pack(parts: Array, path: String, meta: Dictionary, textures: Array = []) -> bool:
	var top: Array = []
	var deps: Dictionary = {}
	var all_parts: Dictionary = {}
	for s in parts:
		var p := _clean(s)
		if p.is_empty():
			continue
		var b := _bundle_of(p)
		if b.is_empty():
			return false
		top.append(p)
		all_parts[str(p["id"])] = p
		for k in b["deps"]:
			deps[k] = b["deps"][k]
			all_parts[k] = b["deps"][k]
	var tex_map: Dictionary = {}
	var tex_raws: Dictionary = {}
	for t_item in textures:
		var raw_rec: Dictionary = {}
		if t_item is String:
			raw_rec = TextureLib.get_tex_rec(str(t_item))
		elif t_item is Dictionary:
			raw_rec = t_item as Dictionary
		var trec := TextureLib.clean_rec(raw_rec)
		if not trec.is_empty():
			var tid := str(trec["id"])
			tex_map[tid] = trec
			var rb := TextureStore.read_raw_bytes(tid)
			if not rb.is_empty():
				tex_raws[tid] = rb
	var used_tids: Dictionary = {}
	for p_top in top:
		TextureLib.collect_used_ids_in_objs((p_top as Dictionary).get("objs", []), used_tids, all_parts, 0)
	for tid_k in used_tids:
		var tid := str(tid_k)
		if not tex_map.has(tid):
			var trec2 := TextureLib.clean_rec(TextureLib.get_tex_rec(tid))
			if not trec2.is_empty():
				tex_map[tid] = trec2
				var rb2 := TextureStore.read_raw_bytes(tid)
				if not rb2.is_empty():
					tex_raws[tid] = rb2
	var tex_list: Array = tex_map.values()
	if top.is_empty() and tex_list.is_empty():
		return false
	if top.size() > MAX_PACK or tex_list.size() > TextureStore.MAX_PACK_TEX:
		return false
	var pl: Dictionary = {"parts": top, "deps": deps}
	if not tex_list.is_empty():
		pl["textures"] = tex_list
		if not tex_raws.is_empty():
			pl["tex_raws"] = tex_raws
	return _write("pack", pl, meta, path)


static func install_card_all(c: Dictionary) -> Dictionary:
	var part_ids: Array = []
	var deps: Dictionary = c.get("deps", {})
	for p in c.get("parts", []):
		var id := install(p, deps)
		if id != "":
			part_ids.append(id)
	var tex_ids: Array = []
	var tex_raws: Dictionary = c.get("tex_raws", {}) if c.get("tex_raws") is Dictionary else {}
	var tex_meta := {
		"pack_sig_status": str(c.get("sig_status", AuthorCrypto.SIG_UNSIGNED)),
		"author_id": str(c.get("author_id", "")),
	}
	for trec in c.get("textures", []):
		if not (trec is Dictionary):
			continue
		var td: Dictionary = trec as Dictionary
		var tid := str(td.get("id", ""))
		var raw_obi: PackedByteArray = tex_raws.get(tid, PackedByteArray()) if tex_raws.get(tid) is PackedByteArray else PackedByteArray()
		var inst_tid := TextureStore.install_rec(td, tex_meta, raw_obi)
		if inst_tid != "":
			tex_ids.append(inst_tid)
	return {"parts": part_ids, "textures": tex_ids}


static func install_card(c: Dictionary) -> Array:
	return install_card_all(c)["parts"] as Array


static func import_to_library(path: String) -> String:
	if path.get_extension().to_lower() == TextureStore.EXT_TEX:
		var tc := TextureStore.add_file(path)
		if not bool(tc.get("ok", false)):
			return str(tc.get("err", I18nScript.t("Failed to open texture")))
		var tid := TextureStore.install_rec(tc["tex"] as Dictionary, {"pack_sig_status": str(tc.get("sig_status", AuthorCrypto.SIG_UNSIGNED)), "author_id": str(tc.get("author_id", ""))}, tc.get("raw_obi", PackedByteArray()))
		return "" if tid != "" else I18nScript.t("Failed to save texture to library")
	var c := add_file(path)
	if not c["ok"]:
		return str(c["err"])
	var res := install_card_all(c)
	return "" if (not (res["parts"] as Array).is_empty() or not (res["textures"] as Array).is_empty()) else I18nScript.t("Failed to save content to library")


static func load_part(id: String) -> Dictionary:
	if not _id_ok(id):
		return {}
	var fp := _path_of(id)
	var mtime := FileAccess.get_modified_time(fp)
	var cached = _part_cache.get(id, null)
	if cached is Dictionary and mtime > 0 and int(cached.get("mtime", -1)) == mtime and cached.get("part") is Dictionary:
		return (cached["part"] as Dictionary).duplicate(true)
	var r := _read(fp)
	if not r["ok"] or r["kind"] != "part":
		return {}
	var cln := _clean((r["payload"] as Dictionary).get("part"))
	if not cln.is_empty() and mtime > 0:
		if _part_cache.size() >= 128:
			_part_cache.clear()
		_part_cache[id] = {"mtime": mtime, "part": cln.duplicate(true)}
	return cln


static func bundle(id: String) -> Dictionary:
	var p := load_part(id)
	if p.is_empty():
		return {}
	return _bundle_of(p)


static func remove(id: String) -> bool:
	if not _id_ok(id):
		return false
	var ok := DirAccess.remove_absolute(ProjectSettings.globalize_path(_path_of(id))) == OK
	_items = _items.filter(func(x): return str(x["id"]) != id)
	_prev.erase(id)
	_meta_by_id.erase(id)
	_part_cache.erase(id)
	_last_dir_sig = ""
	return ok


static func preview_of(id: String) -> Array:
	if _prev.has(id):
		return _prev[id]
	var p := load_part(id)
	if p.is_empty():
		return []
	var b := _bundle_of(p)
	var out := preview_part(p, b.get("all", {id: p}))
	if _prev.size() > 64:
		_prev.clear()
	_prev[id] = out
	return out


static func preview_part(p: Dictionary, all: Dictionary) -> Array:
	var out: Array = []
	_pv(p, all, out, 0)
	return out


static func _pv(p: Dictionary, all: Dictionary, out: Array, depth: int) -> void:
	if depth > 1:
		return
	for o in p["objs"]:
		if out.size() >= PREVIEW_MAX:
			return
		var od: Dictionary = o
		if str(od.get("type", od.get("t", ""))) == "inst":
			var q = all.get(str(od.get("part", "")))
			if q is Dictionary:
				_pv(q, all, out, depth + 1)
		else:
			out.append(od)


static func _fail(err: String) -> Dictionary:
	return {"ok": false, "err": err, "part": {}, "parts": [], "deps": {}, "textures": [], "tex_raws": {}, "hash": "", "cost_pct": 0.0, "author": "", "preview": [], "kind": "", "lights": 0, "sig_status": AuthorCrypto.SIG_UNSIGNED, "author_id": "", "content_sha": "", "protected": false}


static func _id_ok(id: String) -> bool:
	return id.length() == 10 and id.begins_with("p_") and id.substr(2).is_valid_hex_number(false)


static func _path_of(id: String) -> String:
	return DIR.path_join(id + "." + EXT_PART)


static func _index_of(p: Dictionary) -> Dictionary:
	return {"id": str(p["id"]), "name": str(p["name"]), "author": str(p["author"]), "remix": bool(p["remix"])}


static func _clean(src, stats: Dictionary = {}) -> Dictionary:
	if not (src is Dictionary):
		return {}
	var s: Dictionary = src
	var id := str(s.get("id", ""))
	if not _id_ok(id) or not (s.get("objs") is Array):
		return {}
	var raw: Array = s["objs"]
	if raw.is_empty() or raw.size() > MAX_OBJS:
		return {}
	var objs: Array = []
	for o in raw:
		if not (o is Dictionary):
			return {}
		var od: Dictionary = (o as Dictionary).duplicate(true)
		if str(od.get("type", od.get("t", ""))) == "light":
			stats["lights"] = int(stats.get("lights", 0)) + 1
			continue
		if od.has("lt"):
			od.erase("lt")
			stats["lights"] = int(stats.get("lights", 0)) + 1
		objs.append(od)
	if objs.is_empty():
		return {}
	var bb: Array = []
	if s.get("bb") is Array and (s["bb"] as Array).size() <= 6:
		for v in s["bb"]:
			bb.append(float(v) if (v is int or v is float) else 0.0)
	var coll := str(s.get("coll", "auto"))
	if not ["auto", "none", "box"].has(coll):
		coll = "auto"
	var remix := true
	var rx = s.get("remix", true)
	if rx is bool:
		remix = rx
	return {"id": id, "name": str(s.get("name", I18nScript.t("Part"))).substr(0, 32), "author": str(s.get("author", "")).substr(0, 32), "ver": 1, "objs": objs, "bb": bb, "coll": coll, "remix": remix, "cost": {"draw": 0, "tris": 0, "shapes": 0}}


static func _refs(p: Dictionary) -> Array:
	var out: Array = []
	for o in p["objs"]:
		var od: Dictionary = o
		if str(od.get("type", od.get("t", ""))) == "inst":
			var pid := str(od.get("part", ""))
			if pid != "" and not out.has(pid):
				out.append(pid)
	return out


static func _recost(parts: Dictionary) -> void:
	var passes := 1 if parts.size() == 1 else 5
	for _i in range(passes):
		for pid in parts:
			var p: Dictionary = parts[pid]
			var c: Dictionary = IO.opt2_cost(p["objs"], parts)
			p["cost"] = {"draw": int(c.get("draw", 0)), "tris": int(c.get("tris", 0)), "shapes": int(c.get("shapes", 0))}


static func _collect(p: Dictionary, all: Dictionary, depth: int) -> bool:
	if depth > 4:
		return false
	for rid in _refs(p):
		if all.has(rid):
			continue
		if all.size() >= MAX_DEPS:
			return false
		var q := load_part(str(rid))
		if q.is_empty() and PartLib.has_part(str(rid)):
			q = _clean(PartLib.get_part(str(rid)))
		if q.is_empty():
			return false
		all[rid] = q
		if not _collect(q, all, depth + 1):
			return false
	return true


static func _bundle_of(p: Dictionary) -> Dictionary:
	var pid := str(p["id"])
	var all := {pid: p}
	if not _collect(p, all, 0):
		return {}
	_recost(all)
	var deps := all.duplicate()
	deps.erase(pid)
	return {"part": p, "deps": deps, "all": all}


static func _read(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	if ext != EXT_PART and ext != EXT_PACK:
		return {"ok": false, "err": I18nScript.t("Requires a .obipart or .obipack file")}
	if not FileAccess.file_exists(path):
		return {"ok": false, "err": I18nScript.t("File not found")}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "err": I18nScript.t("Failed to open file")}
	if f.get_length() > MAX_FILE:
		f.close()
		return {"ok": false, "err": I18nScript.t("File is too large")}
	var bytes := f.get_buffer(f.get_length())
	f.close()
	if not ObiContainer.is_container(bytes):
		return {"ok": false, "err": I18nScript.t("File is corrupted or not a part")}
	var u: Dictionary = ObiContainer.unpack(bytes)
	if not bool(u.get("ok", false)):
		return {"ok": false, "err": str(u.get("err", I18nScript.t("File is corrupted")))}
	var kind := str(u.get("kind", ""))
	if kind != "part" and kind != "pack":
		return {"ok": false, "err": I18nScript.t("This is neither a part nor a pack")}
	if not (u.get("payload") is Dictionary):
		return {"ok": false, "err": I18nScript.t("Empty contents")}
	return {"ok": true, "err": "", "kind": kind, "payload": u["payload"], "meta": u.get("meta", {}), "sig_status": str(u.get("sig_status", AuthorCrypto.SIG_UNSIGNED)), "author_id": str(u.get("author_id", "")), "content_sha": str(u.get("content_sha", ""))}


static func _parse(path: String) -> Dictionary:
	var r := _read(path)
	if not r["ok"]:
		return r
	var pl: Dictionary = r["payload"]
	var stats := {"lights": 0}
	var raw: Array = []
	if r["kind"] == "part":
		raw = [pl.get("part")]
	elif pl.get("parts") is Array:
		raw = pl["parts"]
	var clean_texs: Array = []
	var tex_raws: Dictionary = {}
	var raw_tex_src = pl.get("textures", [])
	var raw_tex_list: Array = []
	if raw_tex_src is Array:
		raw_tex_list = raw_tex_src as Array
	elif raw_tex_src is Dictionary:
		raw_tex_list = (raw_tex_src as Dictionary).values()
	if raw_tex_list.size() > TextureStore.MAX_PACK_TEX:
		return {"ok": false, "err": I18nScript.t("Too many textures in pack")}
	for rt in raw_tex_list:
		var cln_t := TextureLib.clean_rec(rt)
		if cln_t.is_empty():
			return {"ok": false, "err": I18nScript.t("Texture in pack is corrupted")}
		clean_texs.append(cln_t)
	var raw_obi_map = pl.get("tex_raws", {})
	if raw_obi_map is Dictionary:
		for cln_t in clean_texs:
			var tid := str((cln_t as Dictionary)["id"])
			var rb = (raw_obi_map as Dictionary).get(tid)
			if rb is PackedByteArray and not (rb as PackedByteArray).is_empty():
				tex_raws[tid] = rb as PackedByteArray
	if r["kind"] == "part" and raw.is_empty():
		return {"ok": false, "err": I18nScript.t("File contains no parts")}
	if r["kind"] == "pack" and raw.is_empty() and clean_texs.is_empty():
		return {"ok": false, "err": I18nScript.t("Pack contains no parts or textures")}
	if raw.size() > MAX_PACK:
		return {"ok": false, "err": I18nScript.t("Too many parts in pack")}
	var top: Array = []
	for s in raw:
		var p := _clean(s, stats)
		if p.is_empty():
			return {"ok": false, "err": I18nScript.t("Part is corrupted")}
		top.append(p)
	var deps: Dictionary = {}
	if not top.is_empty() and pl.get("deps") is Dictionary:
		var dd: Dictionary = pl["deps"]
		if dd.size() > MAX_DEPS:
			return {"ok": false, "err": I18nScript.t("Too many nested parts")}
		for k in dd:
			var p2 := _clean(dd[k], stats)
			if p2.is_empty():
				return {"ok": false, "err": I18nScript.t("Nested part is corrupted")}
			deps[p2["id"]] = p2
	var all := deps.duplicate()
	for p in top:
		all[p["id"]] = p
		deps.erase(p["id"])
	for q in all.values():
		for rid in _refs(q):
			if not all.has(rid):
				return {"ok": false, "err": I18nScript.t("Missing nested part")}
	if not all.is_empty():
		var ve: String = PartLib.validate(all)
		if ve != "":
			return {"ok": false, "err": ve}
		_recost(all)
	return {"ok": true, "err": "", "kind": r["kind"], "parts": top, "deps": deps, "all": all, "textures": clean_texs, "tex_raws": tex_raws, "meta": r["meta"], "lights": int(stats["lights"]), "sig_status": str(r.get("sig_status", AuthorCrypto.SIG_UNSIGNED)), "author_id": str(r.get("author_id", "")), "content_sha": str(r.get("content_sha", ""))}


static func _add_file(path: String) -> Dictionary:
	var r := _parse(path)
	if not r["ok"]:
		return _fail(str(r["err"]))
	var top: Array = r["parts"]
	var texs: Array = r.get("textures", [])
	var meta_d: Dictionary = r["meta"] if r.get("meta") is Dictionary else {}
	var p: Dictionary = top[0] if not top.is_empty() else {}
	var cost_pct: float = 0.0
	var p_hash: String = ""
	var p_author: String = str(meta_d.get("author", ""))
	var preview: Array = []
	if not top.is_empty():
		var insts: Array = []
		for q in top:
			insts.append(PartLib.make_inst(str(q["id"]), {"pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [1.0, 1.0, 1.0]}))
		var cost: Dictionary = IO.opt2_cost(insts, r["all"])
		cost_pct = snappedf(float(cost.get("pct", 0.0)), 0.01)
		p_hash = PartLib.content_hash(p)
		if not str(p.get("author", "")).is_empty():
			p_author = str(p["author"])
		preview = preview_part(p, r["all"])
	elif not texs.is_empty():
		var t0: Dictionary = texs[0] as Dictionary
		if p_author.is_empty():
			p_author = str(t0.get("author", ""))
		p_hash = str(t0.get("content_sha", ""))
	return {"ok": true, "err": "", "part": p, "parts": top, "deps": r["deps"], "textures": texs, "tex_raws": r.get("tex_raws", {}), "hash": p_hash, "cost_pct": cost_pct, "author": p_author, "preview": preview, "kind": r["kind"], "lights": r["lights"], "meta": meta_d, "sig_status": str(r.get("sig_status", AuthorCrypto.SIG_UNSIGNED)), "author_id": str(r.get("author_id", "")), "content_sha": str(r.get("content_sha", "")), "protected": bool(meta_d.get("protected", false))}


static func _store_one(part: Dictionary, top: bool) -> String:
	var id := str(part["id"])
	var h := PartLib.content_hash(part)
	var ex := load_part(id)
	if not ex.is_empty():
		if PartLib.content_hash(ex) == h:
			return id
		if not top:
			return ""
		id = PartLib.new_id()
		part = part.duplicate(false)
		part["id"] = id
	var bytes := ObiContainer.pack("part", {"part": part}, {"name": str(part.get("name", "")), "author": str(part.get("author", "")), "remix": bool(part.get("remix", true)), "hash": h})
	if bytes.is_empty() or bytes.size() > MAX_FILE:
		return ""
	var f := FileAccess.open(_path_of(id), FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	_items = _items.filter(func(x): return str(x["id"]) != id)
	_items.append(_index_of(part))
	_prev.erase(id)
	_meta_by_id.erase(id)
	_part_cache.erase(id)
	_last_dir_sig = ""
	return id


static func _write(kind: String, payload: Dictionary, meta: Dictionary, path: String) -> bool:
	var ext := EXT_PART if kind == "part" else EXT_PACK
	if path.get_extension().to_lower() != ext:
		path += "." + ext
	var m := meta.duplicate()
	m["app"] = "obi-fpv"
	var want_protect: bool = bool(m.get("protected", true))
	m["protected"] = want_protect
	var sign_key: CryptoKey = AuthorCrypto.get_or_create_key() if want_protect else null
	var bytes := ObiContainer.pack(kind, payload, m, sign_key)
	if bytes.is_empty() or bytes.size() > MAX_FILE:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true
