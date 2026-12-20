class_name SculptMesh
extends RefCounted

const _IO = preload("res://scripts/maps/custom_map_io.gd")
# Индексированная сетка для лепки. Координаты локальные для объекта (без scale).
# Режимы кисти: 0 толкать (внутрь, против dir), 1 тянуть (наружу, вдоль dir),
# 2 сглаживать, 3 выравнивать.
# dir — нормаль поверхности в точке кисти. Если dir = ZERO, берутся нормали вершин.
# strength: режимы 0/1 — смещение в единицах за вызов; режимы 2/3 — доля 0..1 за вызов.
# Нормаль грани: (c - a).cross(b - a) — как Plane(a, b, c).normal в _build_carved.

const MAX_TRIS := 1000
const REFINE_PASSES := 6
const REFINE_ADD_MAX := 250
const HASH_SCAN_LIMIT := 4096
const KEY_OFF := 1048576

var verts := PackedVector3Array()
var tris := PackedInt32Array()
var norms := PackedVector3Array()
var corner_uvs := PackedVector2Array()
var capped := false

var _vhead := PackedInt32Array()
var _cnext := PackedInt32Array()
var _tstamp := PackedInt32Array()
var _vstamp := PackedInt32Array()
var _stamp := 0
var _cells := {}
var _cell := 0.0
var _inv := 0.0
var _q := PackedInt32Array()
var _tmp := PackedVector3Array()
var _touched := PackedInt32Array()


static func _cell_key(x: int, y: int, z: int) -> Vector3i:
	return Vector3i(x, y, z)


static func _nz(v: Vector3) -> Vector3:
	if v.length_squared() < 1e-20:
		return Vector3.UP
	return v.normalized()


static func _eval_shape(u: float, v: float, shape: int) -> float:
	match shape:
		1:
			return maxf(absf(u), absf(v))
		2:
			return maxf(-v, maxf(0.866025 * u + 0.5 * v, -0.866025 * u + 0.5 * v)) * 2.0
		3:
			return maxf(absf(v), maxf(absf(0.866025 * u + 0.5 * v), absf(0.866025 * u - 0.5 * v))) / 0.866025
	return sqrt(u * u + v * v)


static func _eval_falloff(t: float, method: int) -> float:
	if t >= 1.0:
		return 0.0
	match method:
		1:
			return 1.0 if t < 0.92 else (1.0 - t) / 0.08
		2:
			return 1.0 - t
		3:
			return smoothstep(1.0, 0.45, t)
		4:
			return sin(PI * t)
	var k := 1.0 - t * t
	return k * k


static func _falloff(t2: float) -> float:
	if t2 >= 1.0:
		return 0.0
	var k := 1.0 - t2
	return k * k


func _key_of(p: Vector3) -> Vector3i:
	return _cell_key(floori(p.x * _inv), floori(p.y * _inv), floori(p.z * _inv))


func tri_count() -> int:
	return int(tris.size() / 3)


# ---------- сварка ----------

static func from_soup(fcs: PackedVector3Array, weld_eps: float = 0.001, uvs: PackedVector2Array = PackedVector2Array()) -> SculptMesh:
	var m := SculptMesh.new()
	var n := int(fcs.size() / 3) * 3
	var inv := 1.0 / maxf(weld_eps, 0.000001)
	var map := {}
	var idx := PackedInt32Array()
	idx.resize(n)
	var vs := PackedVector3Array()
	for i in range(n):
		var p: Vector3 = fcs[i]
		var key := _cell_key(floori(p.x * inv), floori(p.y * inv), floori(p.z * inv))
		var vi: int = map.get(key, -1)
		if vi < 0:
			vi = vs.size()
			vs.push_back(p)
			map[key] = vi
		idx[i] = vi
	var ts := PackedInt32Array()
	ts.resize(n)
	var has_uvs := uvs.size() == n
	var c_uvs := PackedVector2Array()
	if has_uvs:
		c_uvs.resize(n)
	var tc := 0
	for t in range(int(n / 3)):
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if a == b or b == c or a == c:
			continue
		ts[tc * 3] = a
		ts[tc * 3 + 1] = b
		ts[tc * 3 + 2] = c
		if has_uvs:
			c_uvs[tc * 3] = uvs[t * 3]
			c_uvs[tc * 3 + 1] = uvs[t * 3 + 1]
			c_uvs[tc * 3 + 2] = uvs[t * 3 + 2]
		tc += 1
	ts.resize(tc * 3)
	if has_uvs:
		c_uvs.resize(tc * 3)
		m.corner_uvs = c_uvs
	m.verts = vs
	m.tris = ts
	m.capped = tc >= MAX_TRIS
	m._rebuild_adj()
	m._normals_all()
	return m


func _rebuild_adj() -> void:
	var vc := verts.size()
	_vhead.resize(vc)
	_vhead.fill(-1)
	_cnext.resize(tris.size())
	for c in range(tris.size()):
		var v := tris[c]
		_cnext[c] = _vhead[v]
		_vhead[v] = c
	_tstamp.resize(tri_count())
	_tstamp.fill(0)
	_vstamp.resize(vc)
	_vstamp.fill(0)
	_stamp = 0


func _link(c: int, v: int) -> void:
	_cnext[c] = _vhead[v]
	_vhead[v] = c


func _set_corner(c: int, v: int) -> void:
	var old := tris[c]
	if old == v:
		return
	var h := _vhead[old]
	if h == c:
		_vhead[old] = _cnext[c]
	else:
		var p := h
		while p >= 0 and _cnext[p] != c:
			p = _cnext[p]
		if p >= 0:
			_cnext[p] = _cnext[c]
	tris[c] = v
	_link(c, v)


func _normals_all() -> void:
	norms.resize(verts.size())
	norms.fill(Vector3.ZERO)
	for t in range(tri_count()):
		var a := tris[t * 3]
		var b := tris[t * 3 + 1]
		var c := tris[t * 3 + 2]
		var fn := (verts[c] - verts[a]).cross(verts[b] - verts[a])
		norms[a] += fn
		norms[b] += fn
		norms[c] += fn
	for i in range(norms.size()):
		norms[i] = _nz(norms[i])


# ---------- пространственный хэш ----------

func build_hash(cell: float) -> void:
	_cell = maxf(cell, 0.01)
	_inv = 1.0 / _cell
	_cells.clear()
	for i in range(verts.size()):
		_hash_put(i, _key_of(verts[i]))


func _hash_put(i: int, k: Vector3i) -> void:
	var a: PackedInt32Array = _cells.get(k, PackedInt32Array())
	a.push_back(i)
	_cells[k] = a


func _hash_move(i: int, ok: Vector3i, nk: Vector3i) -> void:
	var a: PackedInt32Array = _cells.get(ok, PackedInt32Array())
	var j := a.find(i)
	if j >= 0:
		a.remove_at(j)
		if a.is_empty():
			_cells.erase(ok)
		else:
			_cells[ok] = a
	_hash_put(i, nk)


func _query(c: Vector3, r: float) -> void:
	_q.clear()
	if _inv <= 0.0:
		build_hash(maxf(r, 0.2))
	var r2 := r * r
	var x0 := floori((c.x - r) * _inv)
	var x1 := floori((c.x + r) * _inv)
	var y0 := floori((c.y - r) * _inv)
	var y1 := floori((c.y + r) * _inv)
	var z0 := floori((c.z - r) * _inv)
	var z1 := floori((c.z + r) * _inv)
	if (x1 - x0 + 1) * (y1 - y0 + 1) * (z1 - z0 + 1) > HASH_SCAN_LIMIT:
		for i in range(verts.size()):
			if verts[i].distance_squared_to(c) <= r2:
				_q.push_back(i)
		return
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			for z in range(z0, z1 + 1):
				var k := _cell_key(x, y, z)
				if not _cells.has(k):
					continue
				var a: PackedInt32Array = _cells[k]
				for i2 in a:
					if verts[i2].distance_squared_to(c) <= r2:
						_q.push_back(i2)


# ---------- кисть ----------

func apply_brush(center: Vector3, radius: float, strength: float, mode: int, dir: Vector3, shape: int = 0, method: int = 0, axis_u: Vector3 = Vector3.ZERO, axis_v: Vector3 = Vector3.ZERO, front_only: bool = true) -> Dictionary:
	var out := {"dirty": PackedInt32Array(), "aabb": AABB()}
	if radius <= 0.0 or verts.is_empty():
		return out
	_query(center, radius)
	var nq := _q.size()
	if nq == 0:
		return out
	var ir := 1.0 / radius
	var nd := dir.normalized() if dir.length_squared() > 1e-12 else Vector3.ZERO
	var has_dir := nd != Vector3.ZERO
	var has_axes := axis_u.length_squared() > 1e-6 and axis_v.length_squared() > 1e-6
	var au := axis_u.normalized() if has_axes else Vector3.ZERO
	var av := axis_v.normalized() if has_axes else Vector3.ZERO
	_tmp.resize(nq)

	var _calc_w := func(p: Vector3, idx: int) -> float:
		var dp := p - center
		var w := 0.0
		if has_axes:
			var h := dp.dot(nd) * ir if has_dir else 0.0
			if absf(h) < 1.0:
				var u := dp.dot(au) * ir
				var v := dp.dot(av) * ir
				var ts := _eval_shape(u, v, shape)
				if ts < 1.0:
					w = _eval_falloff(ts, method)
		else:
			var d := dp.length() * ir
			if d < 1.0:
				w = _eval_falloff(d, method)
		return w

	if mode == 0 or mode == 1:
		var amt := strength * (-1.0 if mode == 0 else 1.0)
		for k in range(nq):
			var i := _q[k]
			var p := verts[i]
			var w: float = _calc_w.call(p, i)
			if w <= 0.0:
				_tmp[k] = p
				continue
			_tmp[k] = p + (nd if has_dir else norms[i]) * (amt * w)
	elif mode == 2:
		var f2 := clampf(absf(strength), 0.0, 1.0)
		for k2 in range(nq):
			var i2 := _q[k2]
			var p2 := verts[i2]
			var w2: float = _calc_w.call(p2, i2) * f2
			if w2 <= 0.0:
				_tmp[k2] = p2
				continue
			var sum := Vector3.ZERO
			var cnt := 0
			var c := _vhead[i2]
			while c >= 0:
				var base := c - c % 3
				var pos := c - base
				sum += verts[tris[base + (pos + 1) % 3]] + verts[tris[base + (pos + 2) % 3]]
				cnt += 2
				c = _cnext[c]
			_tmp[k2] = p2.lerp(sum / float(cnt), w2) if cnt > 0 else p2
	else:
		var f3 := clampf(absf(strength), 0.0, 1.0)
		var ws := 0.0
		var ps := Vector3.ZERO
		var ns := Vector3.ZERO
		for k3 in range(nq):
			var i3 := _q[k3]
			var w3: float = _calc_w.call(verts[i3], i3)
			if w3 <= 0.0:
				continue
			ws += w3
			ps += verts[i3] * w3
			ns += norms[i3] * w3
		if ws < 1e-9:
			for k4 in range(nq):
				_tmp[k4] = verts[_q[k4]]
		else:
			var p0 := ps / ws
			var pn := nd if has_dir else _nz(ns)
			for k5 in range(nq):
				var i5 := _q[k5]
				var p5 := verts[i5]
				var w5: float = _calc_w.call(p5, i5) * f3
				if w5 <= 0.0:
					_tmp[k5] = p5
					continue
				_tmp[k5] = p5 - pn * ((p5 - p0).dot(pn) * w5)
	var dirty := PackedInt32Array()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for k6 in range(nq):
		var iv := _q[k6]
		var np := _tmp[k6]
		var op := verts[iv]
		if op.distance_squared_to(np) < 1e-14:
			continue
		var okey := _key_of(op)
		var nkey := _key_of(np)
		verts[iv] = np
		if okey != nkey:
			_hash_move(iv, okey, nkey)
		dirty.push_back(iv)
		lo = lo.min(np)
		hi = hi.max(np)
	if dirty.is_empty():
		return out
	out["dirty"] = dirty
	out["aabb"] = AABB(lo, hi - lo)
	return out


static func _dist_sq_to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-12:
		return p.distance_squared_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_squared_to(a + ab * t)


static func _dist_sq_to_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return p.distance_squared_to(a)
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return p.distance_squared_to(b)
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v := d1 / (d1 - d3)
		return p.distance_squared_to(a + ab * v)
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return p.distance_squared_to(c)
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w := d2 / (d2 - d6)
		return p.distance_squared_to(a + ac * w)
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w := (d4 - d3) / ((d4 - d3) + (d5 - d6))
		return p.distance_squared_to(b + (c - b) * w)
	var denom := 1.0 / (va + vb + vc)
	var v := vb * denom
	var w := vc * denom
	var proj := a + ab * v + ac * w
	return p.distance_squared_to(proj)


# ---------- локальное деление рёбер ----------

func refine_in_radius(center: Vector3, radius: float, max_edge: float) -> int:
	if radius <= 0.0 or max_edge <= 0.0 or verts.is_empty():
		return 0
	var me2 := max_edge * max_edge
	var r_margin := radius + max_edge
	var r_margin2 := r_margin * r_margin
	var start := tri_count()
	for _pass in range(REFINE_PASSES):
		if tri_count() + 4 > MAX_TRIS or tri_count() - start >= REFINE_ADD_MAX:
			capped = true
			break
		_query(center, r_margin)
		_stamp += 2
		var s := _stamp
		var cand := PackedInt32Array()
		for i in _q:
			var c := _vhead[i]
			while c >= 0:
				var t := int(c / 3)
				if _tstamp[t] < s:
					_tstamp[t] = s
					cand.push_back(t)
				c = _cnext[c]
		# Если в радиусе мало вершин (крупная грань куба/стены), ищем треугольники через пересечение сферы
		if cand.size() < 4:
			var tc := tri_count()
			for t in range(tc):
				if _tstamp[t] >= s:
					continue
				var b := t * 3
				var pa := verts[tris[b]]
				var pb := verts[tris[b + 1]]
				var pc := verts[tris[b + 2]]
				var mn := pa.min(pb).min(pc)
				var mx := pa.max(pb).max(pc)
				if center.x < mn.x - r_margin or center.x > mx.x + r_margin:
					continue
				if center.y < mn.y - r_margin or center.y > mx.y + r_margin:
					continue
				if center.z < mn.z - r_margin or center.z > mx.z + r_margin:
					continue
				if _dist_sq_to_tri(center, pa, pb, pc) <= r_margin2:
					_tstamp[t] = s
					cand.push_back(t)
		var split_n := 0
		for t2 in cand:
			if _tstamp[t2] > s:
				continue
			var b := t2 * 3
			var pa := verts[tris[b]]
			var pb := verts[tris[b + 1]]
			var pc := verts[tris[b + 2]]
			var lm := pa.distance_squared_to(pb)
			var e := 0
			var l1 := pb.distance_squared_to(pc)
			if l1 > lm:
				lm = l1
				e = 1
			var l2 := pc.distance_squared_to(pa)
			if l2 > lm:
				lm = l2
				e = 2
			if lm <= me2:
				continue
			var ea := tris[b + e]
			var eb := tris[b + (e + 1) % 3]
			# Делим ребро, если оно пересекает радиус кисти, либо если сам треугольник пересекает кисть
			if _dist_sq_to_segment(center, verts[ea], verts[eb]) > r_margin2:
				if _dist_sq_to_tri(center, pa, pb, pc) > r_margin2:
					continue
			if tri_count() + 4 > MAX_TRIS:
				capped = true
				break
			_split_edge(ea, eb, s + 1)
			split_n += 1
		if split_n == 0:
			break
	return tri_count() - start


# ---------- равномерное разбиение всей сетки (один раз перед лепкой) ----------

func surface_area() -> float:
	var s := 0.0
	for t in range(tri_count()):
		var pa := verts[tris[t * 3]]
		s += (verts[tris[t * 3 + 1]] - pa).cross(verts[tris[t * 3 + 2]] - pa).length() * 0.5
	return s


func tessellate(max_edge: float, budget: int) -> int:
	if max_edge <= 0.0 or verts.is_empty():
		return 0
	budget = mini(budget, MAX_TRIS)
	var me2 := max_edge * max_edge
	var start := tri_count()
	for _pass in range(12):
		_stamp += 2
		var s := _stamp
		var n := tri_count()
		var split_n := 0
		for t in range(n):
			if _tstamp[t] > s:
				continue
			var b := t * 3
			var pa := verts[tris[b]]
			var pb := verts[tris[b + 1]]
			var pc := verts[tris[b + 2]]
			var lm := pa.distance_squared_to(pb)
			var e := 0
			var l1 := pb.distance_squared_to(pc)
			if l1 > lm:
				lm = l1
				e = 1
			var l2 := pc.distance_squared_to(pa)
			if l2 > lm:
				lm = l2
				e = 2
			if lm <= me2:
				continue
			if tri_count() + 2 > budget:
				capped = true
				return tri_count() - start
			_split_edge(tris[b + e], tris[b + (e + 1) % 3], s + 1)
			split_n += 1
		if split_n == 0:
			break
	return tri_count() - start


func _split_edge(a: int, b: int, done: int) -> void:
	var m := verts.size()
	var mp := (verts[a] + verts[b]) * 0.5
	verts.push_back(mp)
	norms.push_back(_nz(norms[a] + norms[b]))
	_vhead.push_back(-1)
	_vstamp.push_back(0)
	_hash_put(m, _key_of(mp))
	var hit := PackedInt32Array()
	var c := _vhead[a]
	while c >= 0:
		var t := int(c / 3)
		var tb := t * 3
		if tris[tb] == b or tris[tb + 1] == b or tris[tb + 2] == b:
			if hit.find(t) < 0:
				hit.push_back(t)
		c = _cnext[c]
	for th in hit:
		var b3 := th * 3
		var k := 0
		for kk in range(3):
			var u := tris[b3 + kk]
			var w := tris[b3 + (kk + 1) % 3]
			if (u == a and w == b) or (u == b and w == a):
				k = kk
				break
		var q := tris[b3 + (k + 1) % 3]
		var r := tris[b3 + (k + 2) % 3]
		var has_uvs := not corner_uvs.is_empty() and corner_uvs.size() == tris.size()
		var uv_m := Vector2.ZERO
		var uv_w := Vector2.ZERO
		var uv_r := Vector2.ZERO
		if has_uvs:
			var uv_u := corner_uvs[b3 + k]
			uv_w = corner_uvs[b3 + (k + 1) % 3]
			uv_r = corner_uvs[b3 + (k + 2) % 3]
			uv_m = (uv_u + uv_w) * 0.5
			corner_uvs[b3 + (k + 1) % 3] = uv_m
		_set_corner(b3 + (k + 1) % 3, m)
		var nt := tri_count()
		tris.push_back(m)
		tris.push_back(q)
		tris.push_back(r)
		if has_uvs:
			corner_uvs.push_back(uv_m)
			corner_uvs.push_back(uv_w)
			corner_uvs.push_back(uv_r)
		_cnext.push_back(-1)
		_cnext.push_back(-1)
		_cnext.push_back(-1)
		_link(nt * 3, m)
		_link(nt * 3 + 1, q)
		_link(nt * 3 + 2, r)
		_tstamp[th] = done
		_tstamp.push_back(done)


# ---------- нормали и меш ----------

func update_normals_local(dirty: PackedInt32Array) -> void:
	_stamp += 1
	var s := _stamp
	_touched.clear()
	for v in dirty:
		if _vstamp[v] != s:
			_vstamp[v] = s
			_touched.push_back(v)
		var c := _vhead[v]
		while c >= 0:
			var b := c - c % 3
			for j in range(3):
				var u := tris[b + j]
				if _vstamp[u] != s:
					_vstamp[u] = s
					_touched.push_back(u)
			c = _cnext[c]
	for v2 in _touched:
		var sum := Vector3.ZERO
		var c2 := _vhead[v2]
		while c2 >= 0:
			var b2 := c2 - c2 % 3
			var pa := verts[tris[b2]]
			sum += (verts[tris[b2 + 2]] - pa).cross(verts[tris[b2 + 1]] - pa)
			c2 = _cnext[c2]
		norms[v2] = _nz(sum)


func to_array_mesh(flat: bool = false) -> ArrayMesh:
	var am := ArrayMesh.new()
	var tc := tri_count()
	if tc == 0:
		return am
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	var has_uvs := not corner_uvs.is_empty() and corner_uvs.size() == tc * 3
	if flat or has_uvs:
		var fv := PackedVector3Array()
		var fn := PackedVector3Array()
		fv.resize(tc * 3)
		fn.resize(tc * 3)
		for t in range(tc):
			var a := verts[tris[t * 3]]
			var b := verts[tris[t * 3 + 1]]
			var c := verts[tris[t * 3 + 2]]
			var nn := _nz((c - a).cross(b - a))
			fv[t * 3] = a
			fv[t * 3 + 1] = b
			fv[t * 3 + 2] = c
			fn[t * 3] = nn
			fn[t * 3 + 1] = nn
			fn[t * 3 + 2] = nn
		arr[Mesh.ARRAY_VERTEX] = fv
		arr[Mesh.ARRAY_NORMAL] = fn
		if has_uvs:
			arr[Mesh.ARRAY_TEX_UV] = corner_uvs
		else:
			var aabb := AABB()
			if fv.size() > 0:
				aabb.position = fv[0]
				for p in fv:
					aabb = aabb.expand(p)
			arr[Mesh.ARRAY_TEX_UV] = _IO.generate_box_atlas_uvs(fv, fn, aabb)
	else:
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_INDEX] = tris
		var aabb := AABB()
		if verts.size() > 0:
			aabb.position = verts[0]
			for p in verts:
				aabb = aabb.expand(p)
		arr[Mesh.ARRAY_TEX_UV] = _IO.generate_box_atlas_uvs(verts, norms, aabb)
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


@warning_ignore("unused_parameter")
func update_array_mesh(am: ArrayMesh, dirty: PackedInt32Array) -> bool:
	# ПРОВЕРИТЬ: ArrayMesh.surface_update_vertex_region(surface, offset, bytes) требует флага
	# ARRAY_FLAG_USE_DYNAMIC_UPDATE и точной раскладки буфера 4.7 (позиции, затем сжатые нормали).
	# Раскладка не подтверждена -> всегда false, вызывающий делает to_array_mesh().
	return false


func to_soup() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(tris.size())
	for i in range(tris.size()):
		out[i] = verts[tris[i]]
	return out


func to_soup_uvs() -> PackedVector2Array:
	if not corner_uvs.is_empty() and corner_uvs.size() == tris.size():
		return corner_uvs.duplicate()
	var out := PackedVector2Array()
	out.resize(tris.size())
	return out


# ---------- самопроверка ----------

func _adj_ok() -> bool:
	var total := 0
	for v in range(verts.size()):
		var c := _vhead[v]
		while c >= 0:
			if tris[c] != v:
				return false
			total += 1
			c = _cnext[c]
	return total == tris.size()


func _hash_ok() -> bool:
	for i in range(verts.size()):
		var a: PackedInt32Array = _cells.get(_key_of(verts[i]), PackedInt32Array())
		if a.find(i) < 0:
			return false
	return true


static func _st_cube() -> PackedVector3Array:
	var cs: Array[Vector3] = []
	for i in range(8):
		cs.append(Vector3(float(i & 1) - 0.5, float((i >> 1) & 1) - 0.5, float((i >> 2) & 1) - 0.5))
	var quads := [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
	var out := PackedVector3Array()
	for q in quads:
		out.push_back(cs[q[0]])
		out.push_back(cs[q[1]])
		out.push_back(cs[q[2]])
		out.push_back(cs[q[0]])
		out.push_back(cs[q[2]])
		out.push_back(cs[q[3]])
	return out


static func _st_sub(a: Vector3, b: Vector3, c: Vector3, lv: int, out: PackedVector3Array) -> void:
	if lv == 0:
		out.push_back(a)
		out.push_back(b)
		out.push_back(c)
		return
	var ab := ((a + b) * 0.5).normalized()
	var bc := ((b + c) * 0.5).normalized()
	var ca := ((c + a) * 0.5).normalized()
	_st_sub(a, ab, ca, lv - 1, out)
	_st_sub(ab, b, bc, lv - 1, out)
	_st_sub(ca, bc, c, lv - 1, out)
	_st_sub(ab, bc, ca, lv - 1, out)


static func _st_sphere(lv: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var a := Vector3(sx, 0.0, 0.0)
				var b := Vector3(0.0, sy, 0.0)
				var c := Vector3(0.0, 0.0, sz)
				if sx * sy * sz > 0.0:
					_st_sub(a, c, b, lv, out)
				else:
					_st_sub(a, b, c, lv, out)
	return out


static func selftest() -> String:
	var cube := from_soup(_st_cube())
	if cube.verts.size() != 8 or cube.tri_count() != 12 or cube.capped:
		return "cube: weld gave %d verts, %d tris (expected 8 and 12)" % [cube.verts.size(), cube.tri_count()]
	if not cube._adj_ok():
		return "cube: edge adjacency broken"
	cube.build_hash(0.5)
	var i0 := 0
	var old0 := cube.verts[i0]
	var rc := cube.apply_brush(old0, 0.2, 0.1, 1, Vector3.UP)
	var dc: PackedInt32Array = rc["dirty"]
	if dc.size() != 1 or dc[0] != i0:
		return "cube: brush affected %d verts (expected 1)" % dc.size()
	if absf(cube.verts[i0].y - old0.y - 0.1) > 0.0001:
		return "cube: vertex displacement is not 0.1"
	if not cube._hash_ok():
		return "cube: hash did not update after move"
	var sp := from_soup(_st_sphere(3))
	var ft := sp.tri_count()
	if ft != 512 or sp.verts.size() != int(ft / 2) + 2:
		return "sphere: %d tris, %d verts (expected 512 and 258)" % [ft, sp.verts.size()]
	if not sp._adj_ok():
		return "sphere: edge adjacency broken"
	var back := sp.to_soup()
	if back.size() != ft * 3:
		return "to_soup: size %d instead of %d" % [back.size(), ft * 3]
	if from_soup(back).verts.size() != sp.verts.size():
		return "to_soup -> from_soup: vertex count changed"
	for i in range(sp.verts.size()):
		if sp.norms[i].dot(sp.verts[i]) < 0.9:
			return "sphere: vertex normal %d does not face outward" % i
	sp.build_hash(0.3)
	var c := Vector3(0.0, 0.0, 1.0)
	var r1 := sp.apply_brush(c, 0.4, 0.05, 1, c)
	var d1: PackedInt32Array = r1["dirty"]
	if d1.is_empty() or d1.size() > int(sp.verts.size() / 2):
		return "sphere: brush affected %d of %d verts" % [d1.size(), sp.verts.size()]
	if (r1["aabb"] as AABB).size.length() <= 0.0:
		return "sphere: empty aabb after brush"
	if not sp._hash_ok():
		return "sphere: hash mismatch after brush"
	var r2 := sp.apply_brush(c, 0.5, 0.5, 2, Vector3.ZERO)
	var r3 := sp.apply_brush(c, 0.5, 0.5, 3, c)
	var d2: PackedInt32Array = r2["dirty"]
	var d3: PackedInt32Array = r3["dirty"]
	if d2.is_empty():
		return "sphere: smooth did not change anything"
	for v in d2:
		if not sp.verts[v].is_finite():
			return "sphere: smooth produced NaN"
	for v2 in d3:
		if not sp.verts[v2].is_finite():
			return "sphere: flatten produced NaN"
	var before := sp.tri_count()
	var added := sp.refine_in_radius(c, 0.4, 0.08)
	if added <= 0 or sp.tri_count() != before + added:
		return "refine: added %d, was %d, now %d" % [added, before, sp.tri_count()]
	if not sp._adj_ok():
		return "refine: edge adjacency broken"
	if sp.verts.size() != int(sp.tri_count() / 2) + 2:
		return "refine: mesh is no longer watertight (V=%d, T=%d)" % [sp.verts.size(), sp.tri_count()]
	if sp._tstamp.size() != sp.tri_count() or sp._vstamp.size() != sp.verts.size() or sp.norms.size() != sp.verts.size():
		return "refine: auxiliary array sizes mismatch"
	if not sp._hash_ok():
		return "refine: hash missing new vertices"
	var r4 := sp.apply_brush(c, 0.4, 0.02, 0, c)
	sp.update_normals_local(r4["dirty"])
	for i2 in sp.norms.size():
		if absf(sp.norms[i2].length() - 1.0) > 0.001:
			return "normal %d is not unit length" % i2
	var am := sp.to_array_mesh()
	if am.get_surface_count() != 1:
		return "to_array_mesh: %d surfaces" % am.get_surface_count()
	var af := sp.to_array_mesh(true)
	var fa: Array = af.surface_get_arrays(0)
	if (fa[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() != sp.tri_count() * 3:
		return "to_array_mesh(flat): wrong vertex count"
	var tc := from_soup(_st_cube())
	tc.build_hash(0.3)
	tc.tessellate(0.2, 4000)
	if not tc._adj_ok():
		return "tessellate: edge adjacency broken"
	if tc.verts.size() != int(tc.tri_count() / 2) + 2:
		return "tessellate: cube is no longer watertight (V=%d, T=%d)" % [tc.verts.size(), tc.tri_count()]
	if tc.tri_count() > 4000:
		return "tessellate: budget exceeded (%d)" % tc.tri_count()
	for t in range(tc.tri_count()):
		for e in range(3):
			if tc.verts[tc.tris[t * 3 + e]].distance_to(tc.verts[tc.tris[t * 3 + (e + 1) % 3]]) > 0.2001:
				return "tessellate: long edge remained"
	if absf(tc.surface_area() - 6.0) > 0.001:
		return "surface_area: cube gave %.3f instead of 6" % tc.surface_area()
	var test_uvs := PackedVector2Array()
	test_uvs.resize(36)
	for ui in range(36):
		test_uvs[ui] = Vector2(float(ui) * 0.01, float(ui) * 0.02)
	var cuv := from_soup(_st_cube(), 0.001, test_uvs)
	cuv.build_hash(0.3)
	cuv.tessellate(0.2, 4000)
	var suvs := cuv.to_soup_uvs()
	if suvs.size() != cuv.tri_count() * 3:
		return "UVs: to_soup_uvs size %d != %d" % [suvs.size(), cuv.tri_count() * 3]
	return "OK"
