class_name PartLib
extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

const INST_TYPE := "inst"
const MAX_DEPTH := 4
const MAX_PART_OBJS := 500000
const MAX_PARTS := 10000
const MAX_EXPAND := 2500000
const COLLS := ["auto", "none", "box"]
const D2R := PI / 180.0
const R2D := 180.0 / PI
const SC_MIN := Vector3(0.005, 0.005, 0.005)
const SC_MAX := Vector3(1000.0, 1000.0, 1000.0)
const IO_PATH := "res://scripts/maps/custom_map_io.gd"

static var _parts: Dictionary = {}
static var _io_s: Variant = null
static var _consts: Dictionary = {}
static var _exp_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _glass_mesh_cache: Dictionary = {}
static var _shape_cache: Dictionary = {}

# ---------- служебное ----------

static func _io() -> Variant:
	if _io_s == null:
		_io_s = load(IO_PATH)
	return _io_s

static func _ioc(cname: String, fb: Variant) -> Variant:
	if _consts.is_empty():
		var s: Script = _io()
		_consts = s.get_script_constant_map()
	return _consts.get(cname, fb)

static func _types() -> Array:
	var t = _ioc("TYPES", [])
	if t is Array:
		return t
	return []

static func _v3(a, fb: Vector3 = Vector3.ZERO) -> Vector3:
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fb

static func _arr3(v: Vector3, step: float = 0.001) -> Array:
	return [snappedf(v.x, step), snappedf(v.y, step), snappedf(v.z, step)]

static func _col(a) -> Color:
	if a is Array and a.size() >= 3:
		var al := 1.0
		if a.size() > 3:
			al = float(a[3])
		return Color(float(a[0]), float(a[1]), float(a[2]), al)
	return Color(1.0, 1.0, 1.0, 1.0)

static func _col_arr(c: Color) -> Array:
	var r: Array = [snappedf(c.r, 0.001), snappedf(c.g, 0.001), snappedf(c.b, 0.001)]
	if c.a < 0.999:
		r.append(snappedf(c.a, 0.001))
	return r

static func _prim_xf(o: Dictionary) -> Transform3D:
	var s := _v3(o.get("scale"), Vector3.ONE).clamp(SC_MIN, SC_MAX)
	var b := Basis.from_euler(_v3(o.get("rot")) * D2R)
	return Transform3D(b, _v3(o.get("pos"))) * Transform3D(Basis.from_scale(s), Vector3.ZERO)

static func is_inst(o) -> bool:
	if not (o is Dictionary):
		return false
	return str(o.get("type", "")) == INST_TYPE or str(o.get("t", "")) == INST_TYPE

static func _id_ok(id: String) -> bool:
	return id.length() == 10 and id.begins_with("p_") and id.substr(2).is_valid_hex_number(false)

static func _compose(parent: Dictionary, child: Dictionary, tint: bool = true) -> Dictionary:
	var pb := Basis.from_euler(_v3(parent.get("rot")) * D2R)
	var ps := _v3(parent.get("scale"), Vector3.ONE)
	var pp := _v3(parent.get("pos"))
	var c: Dictionary = child.duplicate()
	var np := pp + pb * (ps * _v3(child.get("pos")))
	var cb := Basis.from_euler(_v3(child.get("rot")) * D2R)
	var nr := (pb * cb).get_euler() * R2D
	var ns := (_v3(child.get("scale"), Vector3.ONE) * ps).clamp(SC_MIN, SC_MAX)
	c["pos"] = [np.x, np.y, np.z]
	c["rot"] = [nr.x, nr.y, nr.z]
	c["scale"] = [ns.x, ns.y, ns.z]
	if bool(parent.get("glass", false)):
		c["glass"] = true
	if tint and parent.has("color"):
		var pc := _col(parent["color"])
		var cc := _col(child.get("color"))
		var out_a := cc.a * pc.a
		if bool(c.get("glass", false)) and out_a >= 0.999:
			out_a = 0.35
		c["color"] = _col_arr(Color(cc.r * pc.r, cc.g * pc.g, cc.b * pc.b, out_a))
	if not (c.get("group") is Array) and parent.get("group") is Array:
		c["group"] = (parent["group"] as Array).duplicate()
	return c

static func _flatten_baked(o: Dictionary, depth: int = 0) -> Array:
	if str(o.get("type", "")) != "baked":
		return [o]
	if depth > 3:
		return []
	var out: Array = []
	var ps = o.get("parts", [])
	if ps is Array:
		for c in ps:
			if c is Dictionary:
				out.append_array(_flatten_baked(_compose(o, c, false), depth + 1))
	return out

# ---------- реестр ----------

static func set_parts(d: Dictionary) -> void:
	_parts = d
	_exp_cache.clear()
	_mesh_cache.clear()
	_glass_mesh_cache.clear()
	_shape_cache.clear()

static func get_part(id: String) -> Dictionary:
	var p = _parts.get(id)
	if p is Dictionary:
		return p
	return {}

static func has_part(id: String) -> bool:
	return _parts.get(id) is Dictionary

static func new_id() -> String:
	var id := "p_%08x" % randi()
	var guard := 0
	while _parts.has(id) and guard < 100:
		id = "p_%08x" % randi()
		guard += 1
	return id

static func invalidate(id: String) -> void:
	if id == "":
		_exp_cache.clear()
		_mesh_cache.clear()
		_glass_mesh_cache.clear()
		_shape_cache.clear()
		return
	var hit := {id: true}
	var changed := true
	while changed:
		changed = false
		for k in _parts:
			if hit.has(k):
				continue
			var po = (_parts[k] as Dictionary).get("objs", [])
			if not (po is Array):
				continue
			for o in po:
				if is_inst(o) and hit.has(str((o as Dictionary).get("part", ""))):
					hit[k] = true
					changed = true
					break
	for k in hit:
		_exp_cache.erase(k)
		_mesh_cache.erase(k)
		_glass_mesh_cache.erase(k)
		_shape_cache.erase(k)

static func content_hash(p: Dictionary) -> String:
	var canon := {"objs": p.get("objs", []), "coll": str(p.get("coll", "auto"))}
	return JSON.stringify(canon, "", true).sha256_text()

# ---------- раскрытие ----------

static func expand(id: String, depth_max: int = MAX_DEPTH) -> Array:
	Opt2Prof.b("part.expand")
	var res := _expand_public(id, depth_max)
	Opt2Prof.e("part.expand")
	return res

static func _expand_public(id: String, depth_max: int) -> Array:
	var p := get_part(id)
	if p.is_empty():
		return []
	var dm := clampi(depth_max, 0, MAX_DEPTH)
	var ver := int(p.get("ver", 1))
	if dm == MAX_DEPTH and _exp_cache.has(id) and int(_exp_cache[id]["ver"]) == ver:
		return _exp_cache[id]["v"]
	var out: Array = []
	var po = p.get("objs", [])
	if po is Array:
		if not _expand_objs(po, 0, dm, [id], out, [0]):
			out = []
	if dm == MAX_DEPTH:
		_exp_cache[id] = {"ver": ver, "v": out}
	return out

static func _expand_objs(objs: Array, depth: int, depth_max: int, stack: Array, out: Array, budget: Array) -> bool:
	for src in objs:
		if not (src is Dictionary):
			continue
		var o: Dictionary = src
		if is_inst(o):
			var pid := str(o.get("part", ""))
			if depth + 1 > depth_max or stack.has(pid) or not has_part(pid):
				return false
			var po = (_parts[pid] as Dictionary).get("objs", [])
			if not (po is Array):
				return false
			var sub: Array = []
			stack.append(pid)
			var ok := _expand_objs(po, depth + 1, depth_max, stack, sub, budget)
			stack.pop_back()
			if not ok:
				return false
			for c in sub:
				out.append(_compose(o, c))
		else:
			budget[0] += 1
			if budget[0] > MAX_EXPAND:
				return false
			out.append(o.duplicate())
	return true

# ---------- меш и коллизия ----------

static func _ensure_part_meshes(id: String) -> Dictionary:
	var p := get_part(id)
	var ver := int(p.get("ver", 1))
	if _mesh_cache.has(id) and int(_mesh_cache[id]["ver"]) == ver and _glass_mesh_cache.has(id) and int(_glass_mesh_cache[id]["ver"]) == ver:
		return {"opaque": _mesh_cache[id]["mesh"], "glass": _glass_mesh_cache[id]["mesh"]}
	var am_op: ArrayMesh = null
	var am_gl: ArrayMesh = null
	if not p.is_empty():
		var io = _io()
		var g_op = io.call("_bake_new")
		var g_gl = io.call("_bake_new")
		for o in expand(id):
			if bool(io.call("is_glass_of", o)):
				io.call("_bake_one", g_gl, o, Transform3D.IDENTITY, true, true)
			else:
				io.call("_bake_one", g_op, o, Transform3D.IDENTITY, true, true)
		var res_op: Dictionary = io.call("_bake_finish", g_op)
		if not res_op.is_empty():
			am_op = res_op["mesh"]
		var res_gl: Dictionary = io.call("_bake_finish", g_gl)
		if not res_gl.is_empty():
			am_gl = res_gl["mesh"]
	if am_op == null:
		am_op = ArrayMesh.new()
	if am_gl == null:
		am_gl = ArrayMesh.new()
	_mesh_cache[id] = {"ver": ver, "mesh": am_op}
	_glass_mesh_cache[id] = {"ver": ver, "mesh": am_gl}
	return {"opaque": am_op, "glass": am_gl}

static func meshes_for(id: String) -> Dictionary:
	Opt2Prof.b("part.mesh")
	var ms := _ensure_part_meshes(id)
	Opt2Prof.e("part.mesh")
	return ms

static func mesh_for(id: String) -> ArrayMesh:
	Opt2Prof.b("part.mesh")
	var ms := _ensure_part_meshes(id)
	var am_op: ArrayMesh = ms["opaque"]
	var am_gl: ArrayMesh = ms["glass"]
	Opt2Prof.e("part.mesh")
	if am_op != null and am_op.get_surface_count() > 0:
		return am_op
	if am_gl != null and am_gl.get_surface_count() > 0:
		return am_gl
	return am_op if am_op != null else ArrayMesh.new()

static func is_all_glass(id: String) -> bool:
	var exp_list := expand(id)
	if exp_list.is_empty():
		return false
	var io = _io()
	for o in exp_list:
		if not (o is Dictionary):
			continue
		if not bool(io.call("is_glass_of", o)):
			return false
	return true

static func shapes_for(id: String) -> Array:
	var p := get_part(id)
	if p.is_empty():
		return []
	var coll := str(p.get("coll", "auto"))
	if coll == "none":
		return []
	var ver := int(p.get("ver", 1))
	if _shape_cache.has(id) and int(_shape_cache[id]["ver"]) == ver:
		return _shape_cache[id]["v"]
	var out: Array = []
	if coll == "box":
		var bb = p.get("bb", [])
		if bb is Array and bb.size() >= 6:
			var sz := Vector3(float(bb[3]), float(bb[4]), float(bb[5])).max(Vector3(0.01, 0.01, 0.01))
			var bx := BoxShape3D.new()
			bx.size = sz
			out.append({"shape": bx, "xf": Transform3D(Basis.IDENTITY, Vector3(float(bb[0]), float(bb[1]), float(bb[2])) + sz * 0.5)})
	else:
		var io = _io()
		var tiny: float = float(_ioc("TINY_COLLIDE", 0.0))
		var tp := _types()
		var exp_list := expand(id)
		var ck: Array = []
		var ct: Array = []
		for src in exp_list:
			var o: Dictionary = src
			var t := str(o.get("type", "block"))
			if t == "text" or not tp.has(t):
				continue
			if t == "carved":
				var c_xf := Transform3D(Basis.from_euler(_v3(o.get("rot")) * D2R), _v3(o.get("pos")))
				var vs: PackedVector3Array = io.call("opt2_carved_verts", o)
				if vs.size() >= 3:
					var clo: Vector3 = c_xf * vs[0]
					var chi: Vector3 = clo
					for iv in range(1, vs.size()):
						var pv: Vector3 = c_xf * vs[iv]
						clo = clo.min(pv)
						chi = chi.max(pv)
					var cext := chi - clo
					var cmax := maxf(cext.x, maxf(cext.y, cext.z))
					if cmax >= tiny:
						ck.append("block")
						ct.append(Transform3D(Basis.from_scale(cext.max(Vector3(0.02, 0.02, 0.02)) * 0.5), (clo + chi) * 0.5))
				continue
			var tr := _prim_xf(o)
			var big := maxf(tr.basis.x.length(), maxf(tr.basis.y.length(), tr.basis.z.length()))
			if big < tiny:
				continue
			ck.append(t)
			ct.append(tr)
		if not ck.is_empty():
			out.append_array(io.call("_opt_build_cols", ck, ct))
		if out.is_empty():
			var min_sz: float = float(_ioc("MIN_MAP_OBJECT_SIZE", 0.11))
			var bb = p.get("bb", [])
			if bb is Array and bb.size() >= 6:
				var sz := Vector3(float(bb[3]), float(bb[4]), float(bb[5])).max(Vector3(min_sz, min_sz, min_sz))
				var bx := BoxShape3D.new()
				bx.size = sz
				out.append({"shape": bx, "xf": Transform3D(Basis.IDENTITY, Vector3(float(bb[0]), float(bb[1]), float(bb[2])) + sz * 0.5)})
			else:
				var bbx: AABB = _bounds(exp_list)
				if bbx.size.length_squared() > 1e-6:
					var sz := bbx.size.max(Vector3(min_sz, min_sz, min_sz))
					var bx := BoxShape3D.new()
					bx.size = sz
					out.append({"shape": bx, "xf": Transform3D(Basis.IDENTITY, bbx.get_center())})
	_shape_cache[id] = {"ver": ver, "v": out}
	return out

# ---------- создание ----------

static func _bounds(flat: Array) -> AABB:
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	var io = _io()
	var tp := _types()
	for src in flat:
		var o: Dictionary = src
		var t := str(o.get("type", "block"))
		var s := _v3(o.get("scale"), Vector3.ONE)
		var h := s * 0.5
		var c := Vector3.ZERO
		if t != "text" and t != "carved" and tp.has(t):
			var m: Mesh = io.call("make_mesh", t, s)
			var ab := m.get_aabb()
			h = ab.size * 0.5
			c = ab.get_center()
		elif t == "carved" and o.has("v"):
			var raw_v = o["v"]
			if (raw_v is Array or raw_v is PackedFloat32Array) and raw_v.size() >= 3:
				var cmn := Vector3(INF, INF, INF)
				var cmx := Vector3(-INF, -INF, -INF)
				for k in range(0, raw_v.size() - 2, 3):
					var pt := Vector3(float(raw_v[k]), float(raw_v[k + 1]), float(raw_v[k + 2])) * s
					cmn = cmn.min(pt)
					cmx = cmx.max(pt)
				if cmn.x != INF:
					h = (cmx - cmn) * 0.5
					c = (cmn + cmx) * 0.5
		var b := Basis.from_euler(_v3(o.get("rot")) * D2R)
		var e := Vector3(
			absf(b.x.x) * h.x + absf(b.y.x) * h.y + absf(b.z.x) * h.z,
			absf(b.x.y) * h.x + absf(b.y.y) * h.y + absf(b.z.y) * h.z,
			absf(b.x.z) * h.x + absf(b.y.z) * h.y + absf(b.z.z) * h.z)
		var p := _v3(o.get("pos")) + b * c
		mn = mn.min(p - e)
		mx = mx.max(p + e)
	if mn.x == INF:
		return AABB(Vector3.ZERO, Vector3.ONE)
	return AABB(mn, mx - mn)

static func calc_cost(flat: Array, coll: String = "auto") -> Dictionary:
	return _calc_cost(flat, coll)

static func _calc_cost(flat: Array, coll: String) -> Dictionary:
	var io = _io()
	var tp := _types()
	var tiny: float = float(_ioc("TINY_COLLIDE", 0.0))
	var tris := 0
	var shapes := 0
	var prims := 0
	var special := 0
	for src in flat:
		var o: Dictionary = src
		var t := str(o.get("type", "block"))
		if t == "text":
			special += 1
			tris += 200
			continue
		if t == "carved":
			special += 1
			var v = o.get("v", [])
			if v is PackedVector3Array:
				tris += maxi(1, v.size() / 3)
			elif v is Array:
				tris += maxi(1, v.size() / 9)
			else:
				tris += 100
			shapes += 1
			continue
		if not tp.has(t):
			continue
		prims += 1
		var s := _v3(o.get("scale"), Vector3.ONE)
		var d_max := maxf(s.x, maxf(s.y, s.z))
		var lod := 0 if d_max < 0.4 else (1 if d_max < 0.9 else (3 if d_max >= 2.0 else 2))
		var tv: PackedVector3Array = (io.call("_unit_tris", t, lod) as Array)[0]
		tris += tv.size() / 3
		if d_max >= tiny:
			shapes += 1
	if coll == "none":
		shapes = 0
	elif coll == "box":
		shapes = 1 if (prims + special) > 0 else 0
	var draw := special
	if prims > 0:
		draw += 1
	return {"draw": draw, "tris": tris, "shapes": shapes}

static func make_part(part_name: String, author: String, objs: Array, origin: Vector3) -> Dictionary:
	var out: Array = []
	var lights := 0
	var cut := 0
	var tp := _types()
	for src in objs:
		if not (src is Dictionary):
			continue
		for fe in _flatten_baked(src):
			var e: Dictionary = (fe as Dictionary).duplicate(true)
			var t := str(e.get("type", "block"))
			if t == "light":
				lights += 1
				continue
			if t == "drone":
				continue
			if is_inst(e):
				e["type"] = INST_TYPE
				e.erase("t")
				if not has_part(str(e.get("part", ""))):
					continue
			elif not tp.has(t):
				continue
			if e.has("lt"):
				e.erase("lt")
				lights += 1
			e.erase("group")
			if out.size() >= MAX_PART_OBJS:
				cut += 1
				continue
			e["pos"] = _arr3(_v3(e.get("pos")) - origin)
			e["rot"] = _arr3(_v3(e.get("rot")))
			e["scale"] = _arr3(_v3(e.get("scale"), Vector3.ONE), 0.0001)
			out.append(e)
	var flat: Array = []
	var warn := ""
	if not _expand_objs(out, 0, MAX_DEPTH, [], flat, [0]):
		flat = []
		warn += I18nScript.t("Failed to expand nested parts. ")
	if lights > 0:
		warn += I18nScript.t("Lamps (%d) were excluded from the part. ") % lights
	if cut > 0:
		warn += I18nScript.t("Trimmed objects over limit: %d. ") % cut
	var bb := _bounds(flat)
	var p := {
		"id": new_id(),
		"name": part_name.substr(0, 32),
		"author": author.substr(0, 32),
		"ver": 1,
		"objs": out,
		"bb": [snappedf(bb.position.x, 0.001), snappedf(bb.position.y, 0.001), snappedf(bb.position.z, 0.001), snappedf(bb.size.x, 0.001), snappedf(bb.size.y, 0.001), snappedf(bb.size.z, 0.001)],
		"coll": "auto",
		"remix": true,
		"cost": _calc_cost(flat, "auto"),
	}
	if warn != "":
		p["warn"] = warn.strip_edges()
	return p

static func from_baked(o: Dictionary, author: String) -> Dictionary:
	var objs: Array = []
	var ps = o.get("parts", [])
	if ps is Array:
		for c in ps:
			if c is Dictionary:
				objs.append_array(_flatten_baked(c))
	var nm := str(o.get("name", ""))
	if nm == "":
		nm = I18nScript.t("Part")
	return make_part(nm, author, objs, Vector3.ZERO)

static func from_bp(bp: Dictionary, author: String) -> Dictionary:
	var flat: Array = []
	var arr = bp.get("objects", [])
	if arr is Array:
		for o in arr:
			if o is Dictionary:
				flat.append_array(_flatten_baked(o))
	var origin := Vector3.ZERO
	if not flat.is_empty():
		var bb := _bounds(flat)
		origin = bb.get_center()
	var nm := str(bp.get("name", ""))
	if nm == "":
		nm = I18nScript.t("Part")
	return make_part(nm, author, flat, origin)

static func make_inst(id: String, src: Dictionary) -> Dictionary:
	var o := {"type": INST_TYPE, "part": id}
	o["pos"] = (src["pos"] as Array).duplicate() if src.get("pos") is Array else [0.0, 0.0, 0.0]
	o["rot"] = (src["rot"] as Array).duplicate() if src.get("rot") is Array else [0.0, 0.0, 0.0]
	o["scale"] = (src["scale"] as Array).duplicate() if src.get("scale") is Array else [1.0, 1.0, 1.0]
	if src.get("group") is Array:
		o["group"] = (src["group"] as Array).duplicate()
	if str(src.get("name", "")) != "":
		o["name"] = str(src["name"]).substr(0, 32)
	return o

static func prune_unused(parts: Dictionary, objs: Array) -> int:
	var keep := {}
	var work: Array = []
	for o in objs:
		if is_inst(o):
			var pid := str((o as Dictionary).get("part", ""))
			if parts.has(pid) and not keep.has(pid):
				keep[pid] = true
				work.append(pid)
	while not work.is_empty():
		var cur: String = work.pop_back()
		var po = (parts[cur] as Dictionary).get("objs", [])
		if not (po is Array):
			continue
		for o in po:
			if is_inst(o):
				var cid := str((o as Dictionary).get("part", ""))
				if parts.has(cid) and not keep.has(cid):
					keep[cid] = true
					work.append(cid)
	var rm: Array = []
	for k in parts:
		if not keep.has(k):
			rm.append(k)
	for k in rm:
		parts.erase(k)
		invalidate(str(k))
	return rm.size()

# ---------- проверка ----------

static func _vec_ok(a) -> bool:
	if not (a is Array) or a.size() < 3:
		return false
	for i in range(3):
		var x = a[i]
		if typeof(x) != TYPE_INT and typeof(x) != TYPE_FLOAT:
			return false
		if typeof(x) == TYPE_FLOAT and not is_finite(x):
			return false
	return true

static func _vdfs(id: String, parts: Dictionary, stack: Array, dm: Dictionary, cm: Dictionary) -> String:
	if dm.has(id):
		if stack.size() + int(dm[id]) > MAX_DEPTH:
			return I18nScript.t("Part nesting exceeds %d") % MAX_DEPTH
		return ""
	if stack.has(id):
		return I18nScript.t("Cycle in parts: %s") % id
	if stack.size() > MAX_DEPTH:
		return I18nScript.t("Part nesting exceeds %d") % MAX_DEPTH
	stack.append(id)
	var depth := 0
	var cnt := 0
	for o in (parts[id] as Dictionary)["objs"]:
		if is_inst(o):
			var cid := str((o as Dictionary).get("part", ""))
			var er := _vdfs(cid, parts, stack, dm, cm)
			if er != "":
				stack.pop_back()
				return er
			depth = maxi(depth, int(dm[cid]) + 1)
			cnt += int(cm[cid])
		else:
			cnt += 1
	stack.pop_back()
	if cnt > MAX_EXPAND:
		return I18nScript.t("Part %s is too large after expansion") % id
	dm[id] = depth
	cm[id] = cnt
	return ""

static func validate(parts: Dictionary) -> String:
	if parts.size() > MAX_PARTS:
		return I18nScript.t("Too many parts: %d (max %d)") % [parts.size(), MAX_PARTS]
	var tp := _types()
	for k in parts:
		var id := str(k)
		if not _id_ok(id):
			return I18nScript.t("Invalid part id: %s") % id.substr(0, 20)
		var p = parts[k]
		if not (p is Dictionary):
			return I18nScript.t("Part %s: invalid format") % id
		if str(p.get("id", id)) != id:
			return I18nScript.t("Part %s: id does not match key") % id
		if not COLLS.has(str(p.get("coll", "auto"))):
			return I18nScript.t("Part %s: invalid collision mode") % id
		if str(p.get("name", "")).length() > 64 or str(p.get("author", "")).length() > 64:
			return I18nScript.t("Part %s: name is too long") % id
		var objs = p.get("objs", [])
		if not (objs is Array):
			return I18nScript.t("Part %s: missing object list") % id
		if objs.size() > MAX_PART_OBJS:
			return I18nScript.t("Part %s: %d objects (max %d)") % [id, objs.size(), MAX_PART_OBJS]
		for i in range(objs.size()):
			var o = objs[i]
			if not (o is Dictionary):
				return I18nScript.t("Part %s: object %d has invalid format") % [id, i]
			var t := str(o.get("type", ""))
			if t == INST_TYPE:
				if not parts.has(str(o.get("part", ""))):
					return I18nScript.t("Part %s: reference to unknown part") % id
			elif t == "light" or t == "drone" or t == "baked" or not tp.has(t):
				return I18nScript.t("Part %s: unsupported type \"%s\"") % [id, t.substr(0, 20)]
			for key in ["pos", "rot", "scale"]:
				if o.has(key) and not _vec_ok(o[key]):
					return I18nScript.t("Part %s: invalid numbers in object %d") % [id, i]
		var c = p.get("cost")
		if c != null:
			if not (c is Dictionary):
				return I18nScript.t("Part %s: invalid cost") % id
			for key in ["draw", "tris", "shapes"]:
				if int(c.get(key, 0)) < 0:
					return I18nScript.t("Part %s: invalid cost") % id
	var dm := {}
	var cm := {}
	for k in parts:
		var er := _vdfs(str(k), parts, [], dm, cm)
		if er != "":
			return er
	return ""

# ---------- самотест ----------

static func selftest() -> String:
	var saved: Dictionary = _parts
	var res := _selftest_run()
	set_parts(saved)
	return res

static func _selftest_run() -> String:
	var parts := {}
	set_parts(parts)
	var objs: Array = [
		{"type": "block", "pos": [10, 0, 5], "rot": [0, 0, 0], "scale": [1, 1, 1], "color": [1, 0, 0]},
		{"type": "block", "pos": [12, 0, 5], "rot": [0, 90, 0], "scale": [1, 2, 1], "color": [0, 1, 0]},
		{"type": "light", "pos": [10, 3, 5]},
	]
	var p := make_part("Test", "t", objs, Vector3(10, 0, 5))
	var pid := str(p["id"])
	if not _id_ok(pid):
		return "id: invalid format"
	if (p["objs"] as Array).size() != 2 or not p.has("warn"):
		return "make_part: lamp was not stripped"
	if _v3(((p["objs"] as Array)[0] as Dictionary)["pos"], Vector3.ONE).length() > 0.001:
		return "make_part: origin"
	parts[pid] = p
	if content_hash(p) != content_hash(p.duplicate(true)):
		return "content_hash is unstable"
	var wrap := make_part("Wrapper", "t", [make_inst(pid, {"pos": [1, 2, 3]}), make_inst(pid, {"pos": [5, 0, 0]})], Vector3.ZERO)
	var wid := str(wrap["id"])
	parts[wid] = wrap
	var flat := expand(wid)
	if flat.size() != 4:
		return "expand: expected 4, got %d" % flat.size()
	if _v3((flat[1] as Dictionary)["pos"]).distance_to(Vector3(3, 2, 3)) > 0.01:
		return "expand: nested position mismatch"
	if validate(parts) != "":
		return "validate: " + validate(parts)
	var m := mesh_for(pid)
	if m == null or m.get_surface_count() != 1:
		return "mesh_for"
	if shapes_for(pid).is_empty():
		return "shapes_for"
	(p["objs"] as Array).append(make_inst(wid, {}))
	invalidate(pid)
	if not expand(pid).is_empty():
		return "cycle: expand must return empty"
	if validate(parts) == "":
		return "cycle: validate missed it"
	(p["objs"] as Array).pop_back()
	invalidate(pid)
	var prev := pid
	for i in range(5):
		var cp := make_part("c%d" % i, "t", [make_inst(prev, {})], Vector3.ZERO)
		parts[cp["id"]] = cp
		prev = str(cp["id"])
	if validate(parts) == "":
		return "depth: validate missed it"
	if not expand(prev).is_empty():
		return "depth: expand must return empty"
	var removed := prune_unused(parts, [make_inst(wid, {})])
	if removed != 5 or parts.size() != 2:
		return "prune_unused: removed %d" % removed
	if validate(parts) != "":
		return "validate after prune failed"
	var bad := {"p_zzzzzzzz": {}}
	if validate(bad) == "":
		return "validate: accepted garbage id"
	var fb := from_bp({"name": "bp", "objects": [{"type": "block", "pos": [4, 1, 4], "scale": [2, 2, 2], "color": [1, 1, 1]}]}, "t")
	if (fb["objs"] as Array).size() != 1:
		return "from_bp"
	return "OK"
