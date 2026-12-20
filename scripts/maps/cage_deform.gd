extends RefCounted

const N := 3
const NP := 27

static func lattice(box: AABB) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(NP)
	for i in range(3):
		for j in range(3):
			for k in range(3):
				out[i * 9 + j * 3 + k] = box.position + Vector3(box.size.x * i * 0.5, box.size.y * j * 0.5, box.size.z * k * 0.5)
	return out

static func bern(t: float) -> Vector3:
	var u := 1.0 - t
	return Vector3(u * u, 2.0 * t * u, t * t)

static func deform_point(p: Vector3, box: AABB, cage: PackedVector3Array) -> Vector3:
	var sz := box.size.max(Vector3(0.0001, 0.0001, 0.0001))
	var q := ((p - box.position) / sz).clamp(Vector3.ZERO, Vector3.ONE)
	var res := p - (box.position + q * sz)
	var bx := bern(q.x)
	var by := bern(q.y)
	var bz := bern(q.z)
	var r := Vector3.ZERO
	for i in range(3):
		for j in range(3):
			var wij: float = bx[i] * by[j]
			var b := i * 9 + j * 3
			r += cage[b] * (wij * bz.x) + cage[b + 1] * (wij * bz.y) + cage[b + 2] * (wij * bz.z)
	return r + res

static func deform_soup(soup: PackedVector3Array, box: AABB, cage: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(soup.size())
	for k in range(soup.size()):
		out[k] = deform_point(soup[k], box, cage)
	return out

static func is_identity(cage: PackedVector3Array, cage0: PackedVector3Array) -> bool:
	for k in range(cage.size()):
		if cage[k].distance_to(cage0[k]) > 0.0005:
			return false
	return true

static func _longest(s: PackedVector3Array) -> float:
	var m := 0.0
	for t in range(int(s.size() / 3)):
		var a := s[t * 3]
		var b := s[t * 3 + 1]
		var c := s[t * 3 + 2]
		m = maxf(m, maxf(a.distance_squared_to(b), maxf(b.distance_squared_to(c), c.distance_squared_to(a))))
	return sqrt(m)

static func _split4(s: PackedVector3Array) -> PackedVector3Array:
	var tn := int(s.size() / 3)
	var out := PackedVector3Array()
	out.resize(tn * 12)
	for t in range(tn):
		var a := s[t * 3]
		var b := s[t * 3 + 1]
		var c := s[t * 3 + 2]
		var ab := (a + b) * 0.5
		var bc := (b + c) * 0.5
		var ca := (c + a) * 0.5
		var o := t * 12
		out[o] = a
		out[o + 1] = ab
		out[o + 2] = ca
		out[o + 3] = ab
		out[o + 4] = b
		out[o + 5] = bc
		out[o + 6] = ca
		out[o + 7] = bc
		out[o + 8] = c
		out[o + 9] = ab
		out[o + 10] = bc
		out[o + 11] = ca
	return out

static func _split4_uv(uvs: PackedVector2Array) -> PackedVector2Array:
	var tn := int(uvs.size() / 3)
	var out := PackedVector2Array()
	out.resize(tn * 12)
	for t in range(tn):
		var a := uvs[t * 3]
		var b := uvs[t * 3 + 1]
		var c := uvs[t * 3 + 2]
		var ab := (a + b) * 0.5
		var bc := (b + c) * 0.5
		var ca := (c + a) * 0.5
		var o := t * 12
		out[o] = a
		out[o + 1] = ab
		out[o + 2] = ca
		out[o + 3] = ab
		out[o + 4] = b
		out[o + 5] = bc
		out[o + 6] = ca
		out[o + 7] = bc
		out[o + 8] = c
		out[o + 9] = ab
		out[o + 10] = bc
		out[o + 11] = ca
	return out

static func subdivide(soup: PackedVector3Array, max_edge: float, max_tris: int) -> PackedVector3Array:
	var cur := soup
	var guard := 0
	while guard < 4 and int(cur.size() / 3) * 4 <= max_tris and _longest(cur) > max_edge:
		cur = _split4(cur)
		guard += 1
	return cur

static func subdivide_with_uv(soup: PackedVector3Array, uvs: PackedVector2Array, max_edge: float, max_tris: int) -> Array:
	var cur_soup := soup
	var cur_uv := uvs
	var has_uv := (uvs.size() == soup.size() and soup.size() > 0)
	var guard := 0
	while guard < 4 and int(cur_soup.size() / 3) * 4 <= max_tris and _longest(cur_soup) > max_edge:
		cur_soup = _split4(cur_soup)
		if has_uv:
			cur_uv = _split4_uv(cur_uv)
		guard += 1
	return [cur_soup, cur_uv]

static func to_flat(soup: PackedVector3Array, ctr: Vector3) -> PackedFloat32Array:
	var flat := PackedFloat32Array()
	flat.resize(soup.size() * 3)
	for k in range(soup.size()):
		var lv := soup[k] - ctr
		flat[k * 3] = snappedf(lv.x, 0.001)
		flat[k * 3 + 1] = snappedf(lv.y, 0.001)
		flat[k * 3 + 2] = snappedf(lv.z, 0.001)
	return flat

static func selftest() -> String:
	var box := AABB(Vector3(-1.0, 0.0, 2.0), Vector3(2.0, 3.0, 4.0))
	var cg := lattice(box)
	for p in [Vector3(-1.0, 0.0, 2.0), Vector3(0.3, 1.2, 3.7), Vector3(1.0, 3.0, 6.0), Vector3(5.0, 5.0, 5.0)]:
		var q := deform_point(p, box, cg)
		if q.distance_to(p) > 0.0001:
			return "identity fail %s" % [str(p)]
	cg[26] += Vector3(1.0, 0.0, 0.0)
	if deform_point(Vector3(1.0, 3.0, 6.0), box, cg).x < 1.99:
		return "corner fail"
	var s := PackedVector3Array([Vector3.ZERO, Vector3(2.0, 0.0, 0.0), Vector3(0.0, 2.0, 0.0)])
	if subdivide(s, 0.5, 1500).size() != 192:
		return "subdivide fail"
	return "OK"
