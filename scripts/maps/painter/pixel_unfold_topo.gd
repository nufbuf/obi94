class_name PixelUnfoldTopo
extends RefCounted

# ==============================================================================
# PixelUnfoldTopo: топология меша, сглаженные нормали и развёртка «ковром»
# по общим рёбрам треугольников (Dijkstra-подобный unfold) для Мастерской.
# ==============================================================================

const _BrushMath = preload("res://scripts/maps/painter/pixel_brush_math.gd")

const OVERLAY_SMOOTH_CREASE_COS := 0.45


static func build_mesh_unfold_topology(m: Mesh) -> Dictionary:
	if m == null or m.get_surface_count() == 0:
		return {}
	var arr := m.surface_get_arrays(0)
	if arr.is_empty() or arr.size() <= Mesh.ARRAY_VERTEX:
		return {}
	var raw_verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var raw_idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	if raw_verts.size() < 3:
		return {}

	var has_idx := raw_idx.size() > 0
	var tc := int(raw_idx.size() / 3) if has_idx else int(raw_verts.size() / 3)
	if tc == 0:
		return {}

	var raw_norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
	var tri_w := PackedInt32Array()
	tri_w.resize(tc * 3)
	var tri_centers := PackedVector3Array()
	tri_centers.resize(tc)
	var tri_normals := PackedVector3Array()
	tri_normals.resize(tc)
	var geom_normals := PackedVector3Array()
	geom_normals.resize(tc)
	var corner_angles := PackedFloat32Array()
	corner_angles.resize(tc * 3)

	var weld: Dictionary = {}
	var w_tris: Dictionary = {}
	for t in range(tc):
		var i0 := raw_idx[t * 3] if has_idx else t * 3
		var i1 := raw_idx[t * 3 + 1] if has_idx else t * 3 + 1
		var i2 := raw_idx[t * 3 + 2] if has_idx else t * 3 + 2
		var v0 := raw_verts[i0]
		var v1 := raw_verts[i1]
		var v2 := raw_verts[i2]

		tri_centers[t] = (v0 + v1 + v2) / 3.0
		var fn: Vector3
		if raw_norms.size() > maxi(i0, maxi(i1, i2)):
			fn = (raw_norms[i0] + raw_norms[i1] + raw_norms[i2]).normalized()
		if fn.length_squared() < 0.01:
			fn = Plane(v0, v1, v2).normal
		if fn.length_squared() < 0.01:
			fn = Vector3.UP
		tri_normals[t] = fn

		var gn := (v2 - v0).cross(v1 - v0)
		if gn.length_squared() > 1e-12:
			gn = gn.normalized()
			if gn.dot(fn) < 0.0:
				gn = -gn
		else:
			gn = fn
		geom_normals[t] = gn

		var k0 := Vector3i(roundi(v0.x * 1000.0), roundi(v0.y * 1000.0), roundi(v0.z * 1000.0))
		var k1 := Vector3i(roundi(v1.x * 1000.0), roundi(v1.y * 1000.0), roundi(v1.z * 1000.0))
		var k2 := Vector3i(roundi(v2.x * 1000.0), roundi(v2.y * 1000.0), roundi(v2.z * 1000.0))
		if not weld.has(k0):
			weld[k0] = weld.size()
		if not weld.has(k1):
			weld[k1] = weld.size()
		if not weld.has(k2):
			weld[k2] = weld.size()
		tri_w[t * 3] = weld[k0]
		tri_w[t * 3 + 1] = weld[k1]
		tri_w[t * 3 + 2] = weld[k2]

		var v_tri := [v0, v1, v2]
		for k in range(3):
			var va: Vector3 = v_tri[k]
			var vb: Vector3 = v_tri[(k + 1) % 3]
			var vc: Vector3 = v_tri[(k + 2) % 3]
			var e1 := vb - va
			var e2 := vc - va
			var ang := e1.angle_to(e2) if (e1.length_squared() > 1e-12 and e2.length_squared() > 1e-12) else 0.0
			corner_angles[t * 3 + k] = ang
			var wid := tri_w[t * 3 + k]
			if not w_tris.has(wid):
				w_tris[wid] = PackedInt32Array([(t << 2) | k])
			else:
				var lst: PackedInt32Array = w_tris[wid]
				lst.push_back((t << 2) | k)
				w_tris[wid] = lst

	var smooth_normals := PackedVector3Array()
	smooth_normals.resize(tc * 3)
	for t in range(tc):
		var base_n := geom_normals[t]
		for k in range(3):
			var wid := tri_w[t * 3 + k]
			var acc := Vector3.ZERO
			var inc: PackedInt32Array = w_tris.get(wid, PackedInt32Array())
			for code in inc:
				var nt := code >> 2
				var nk := code & 3
				var nb_n := geom_normals[nt]
				if base_n.dot(nb_n) >= OVERLAY_SMOOTH_CREASE_COS:
					acc += nb_n * corner_angles[nt * 3 + nk]
			smooth_normals[t * 3 + k] = acc.normalized() if acc.length_squared() > 1e-12 else base_n

	var edges: Dictionary = {}
	for t in range(tc):
		for k in range(3):
			var a := tri_w[t * 3 + k]
			var b := tri_w[t * 3 + (k + 1) % 3]
			if a == b:
				continue
			var ek: int = (mini(a, b) << 32) | maxi(a, b)
			var nbrs: PackedInt32Array = edges.get(ek, PackedInt32Array())
			nbrs.append(t)
			edges[ek] = nbrs

	return {
		"tc": tc,
		"verts": raw_verts,
		"indices": raw_idx,
		"tri_w": tri_w,
		"edges": edges,
		"tri_centers": tri_centers,
		"tri_normals": tri_normals,
		"geom_normals": geom_normals,
		"smooth_normals": smooth_normals
	}


static func get_topo_vert(topo: Dictionary, t: int, k: int) -> Vector3:
	var indices: PackedInt32Array = topo.get("indices", PackedInt32Array())
	var verts: PackedVector3Array = topo.get("verts", PackedVector3Array())
	var vi: int = indices[t * 3 + k] if indices.size() > 0 else t * 3 + k
	return verts[vi] if vi < verts.size() else Vector3.ZERO


static func sample_smooth_surface_normal(
	topo: Dictionary,
	local_pos: Vector3,
	face_idx: int = -1,
	fallback_nrm: Vector3 = Vector3.UP
) -> Vector3:
	var fb := fallback_nrm.normalized() if fallback_nrm.length_squared() > 1e-8 else Vector3.UP
	var smooth_normals: PackedVector3Array = topo.get("smooth_normals", PackedVector3Array())
	var tri_normals: PackedVector3Array = topo.get("geom_normals", topo.get("tri_normals", PackedVector3Array()))
	var tc: int = int(topo.get("tc", 0))
	if tc <= 0 or smooth_normals.size() != tc * 3 or tri_normals.size() != tc:
		return fb

	var best_t := -1
	if face_idx >= 0 and face_idx < tc:
		var fv0 := get_topo_vert(topo, face_idx, 0)
		var fv1 := get_topo_vert(topo, face_idx, 1)
		var fv2 := get_topo_vert(topo, face_idx, 2)
		if _uf_tri_dist(local_pos, fv0, fv1, fv2) <= 0.025 and tri_normals[face_idx].dot(fb) > 0.25:
			best_t = face_idx

	if best_t < 0:
		var best_score := INF
		for t in range(tc):
			var tv0 := get_topo_vert(topo, t, 0)
			var tv1 := get_topo_vert(topo, t, 1)
			var tv2 := get_topo_vert(topo, t, 2)
			var d := _uf_tri_dist(local_pos, tv0, tv1, tv2)
			var pen := 0.0 if tri_normals[t].dot(fb) > 0.25 else 50.0
			var score := d + pen
			if score < best_score:
				best_score = score
				best_t = t

	if best_t < 0:
		return fb

	var a := get_topo_vert(topo, best_t, 0)
	var b := get_topo_vert(topo, best_t, 1)
	var c := get_topo_vert(topo, best_t, 2)
	var w := _BrushMath.barycentric_weights(local_pos, a, b, c)
	var sn := smooth_normals[best_t * 3] * w.x + smooth_normals[best_t * 3 + 1] * w.y + smooth_normals[best_t * 3 + 2] * w.z
	if sn.length_squared() > 1e-8 and sn.dot(fb) > 0.0:
		return sn.normalized()
	return fb


static func _uf_tri_dist(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a)
	var nl := n.length()
	if nl > 1e-12:
		n /= nl
		var pp := p - n * (p - a).dot(n)
		var v0 := b - a
		var v1 := c - a
		var v2 := pp - a
		var d00 := v0.dot(v0)
		var d01 := v0.dot(v1)
		var d11 := v1.dot(v1)
		var d20 := v2.dot(v0)
		var d21 := v2.dot(v1)
		var den := d00 * d11 - d01 * d01
		if absf(den) > 1e-12:
			var bv := (d11 * d20 - d01 * d21) / den
			var bw := (d00 * d21 - d01 * d20) / den
			if bv >= 0.0 and bw >= 0.0 and bv + bw <= 1.0:
				return absf((p - a).dot(n))
	return minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)),
		minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)),
		p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a))))


static func _uf_dist_point_to_seg_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-12:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _uf_dist_seg_to_rect_2d(a: Vector2, b: Vector2, rect: Rect2) -> float:
	var min_x := rect.position.x
	var min_y := rect.position.y
	var max_x := min_x + rect.size.x
	var max_y := min_y + rect.size.y
	var s_min_x := minf(a.x, b.x)
	var s_max_x := maxf(a.x, b.x)
	var s_min_y := minf(a.y, b.y)
	var s_max_y := maxf(a.y, b.y)
	var dx := maxf(0.0, maxf(min_x - s_max_x, s_min_x - max_x))
	var dy := maxf(0.0, maxf(min_y - s_max_y, s_min_y - max_y))
	return sqrt(dx * dx + dy * dy)


static func _uf_heap_push(
	h_prio: Array[float],
	h_from: Array[int],
	h_to: Array[int],
	h_wa: Array[int],
	h_wb: Array[int],
	prio: float,
	from_t: int,
	to_t: int,
	wa: int,
	wb: int
) -> void:
	h_prio.push_back(prio)
	h_from.push_back(from_t)
	h_to.push_back(to_t)
	h_wa.push_back(wa)
	h_wb.push_back(wb)
	var idx := h_prio.size() - 1
	while idx > 0:
		var parent := (idx - 1) >> 1
		if h_prio[idx] >= h_prio[parent]:
			break
		var tp := h_prio[parent]; h_prio[parent] = h_prio[idx]; h_prio[idx] = tp
		var tf := h_from[parent]; h_from[parent] = h_from[idx]; h_from[idx] = tf
		var tt := h_to[parent]; h_to[parent] = h_to[idx]; h_to[idx] = tt
		var twa := h_wa[parent]; h_wa[parent] = h_wa[idx]; h_wa[idx] = twa
		var twb := h_wb[parent]; h_wb[parent] = h_wb[idx]; h_wb[idx] = twb
		idx = parent


static func _uf_heap_pop(
	h_prio: Array[float],
	h_from: Array[int],
	h_to: Array[int],
	h_wa: Array[int],
	h_wb: Array[int]
) -> Array:
	var res := [h_prio[0], h_from[0], h_to[0], h_wa[0], h_wb[0]]
	var last := h_prio.size() - 1
	if last > 0:
		h_prio[0] = h_prio[last]
		h_from[0] = h_from[last]
		h_to[0] = h_to[last]
		h_wa[0] = h_wa[last]
		h_wb[0] = h_wb[last]
	h_prio.pop_back()
	h_from.pop_back()
	h_to.pop_back()
	h_wa.pop_back()
	h_wb.pop_back()
	var n := h_prio.size()
	var idx := 0
	while true:
		var l := (idx << 1) + 1
		if l >= n:
			break
		var r := l + 1
		var sm := r if (r < n and h_prio[r] < h_prio[l]) else l
		if h_prio[idx] <= h_prio[sm]:
			break
		var tp := h_prio[sm]; h_prio[sm] = h_prio[idx]; h_prio[idx] = tp
		var tf := h_from[sm]; h_from[sm] = h_from[idx]; h_from[idx] = tf
		var tt := h_to[sm]; h_to[sm] = h_to[idx]; h_to[idx] = tt
		var twa := h_wa[sm]; h_wa[sm] = h_wa[idx]; h_wa[idx] = twa
		var twb := h_wb[sm]; h_wb[sm] = h_wb[idx]; h_wb[idx] = twb
		idx = sm
	return res


static func _uf_compute_axes(an: Vector3, right_l: Vector3, up_l: Vector3) -> Array[Vector3]:
	var ax: Vector3 = (right_l - an * right_l.dot(an)).normalized()
	if ax.length_squared() < 1e-6:
		ax = (up_l - an * up_l.dot(an)).normalized()
	if ax.length_squared() < 1e-6:
		ax = Vector3.RIGHT
	ax = ax.normalized()
	var ay: Vector3 = an.cross(ax).normalized()
	if ay.dot(up_l) < 0.0:
		ay = -ay
		ax = ay.cross(an).normalized()
	return [ax, ay]


static func _uf_tri_dist_2d(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> float:
	var v0 := c - a
	var v1 := b - a
	var v2 := p - a
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d02 := v0.dot(v2)
	var d11 := v1.dot(v1)
	var d12 := v1.dot(v2)
	var den := d00 * d11 - d01 * d01
	if absf(den) > 1e-12:
		var inv := 1.0 / den
		var u := (d11 * d02 - d01 * d12) * inv
		var v := (d00 * d12 - d01 * d02) * inv
		if u >= 0.0 and v >= 0.0 and u + v <= 1.0:
			return 0.0
	return minf(_uf_dist_point_to_seg_2d(p, a, b), minf(_uf_dist_point_to_seg_2d(p, b, c), _uf_dist_point_to_seg_2d(p, c, a)))


static func _uf_unfold_tri_across_edge(
	qa: Vector2, qb: Vector2, qt: Vector2,
	pa: Vector3, pb: Vector3, pc: Vector3
) -> Vector2:
	var e3 := pb - pa
	var el := e3.length()
	var e2 := qb - qa
	var el2 := e2.length()
	if el < 1e-9 or el2 < 1e-9:
		return qa
	var eh := e3 / el
	var cv := pc - pa
	var along := cv.dot(eh)
	var perp := (cv - eh * along).length()
	var eh2 := e2 / el2
	var nrm2 := Vector2(-eh2.y, eh2.x)
	var sgn := -1.0 if (qt - qa).dot(nrm2) > 0.0 else 1.0
	return qa + eh2 * (along * (el2 / el)) + nrm2 * (sgn * perp)


static func _uf_push_edges(
	pl_idx: int,
	t: int,
	q0: Vector2,
	q1: Vector2,
	q2: Vector2,
	tri_w: PackedInt32Array,
	edges: Dictionary,
	is_tile: bool,
	max_radius: float,
	h_prio: Array[float],
	h_from: Array[int],
	h_to: Array[int],
	h_wa: Array[int],
	h_wb: Array[int]
) -> void:
	var qs: Array[Vector2] = [q0, q1, q2]
	for k in range(3):
		var k2 := (k + 1) % 3
		var wa := tri_w[t * 3 + k]
		var wb := tri_w[t * 3 + k2]
		var ek: int = (mini(wa, wb) << 32) | maxi(wa, wb)
		var nbrs: PackedInt32Array = edges.get(ek, PackedInt32Array())
		if nbrs.size() <= 1:
			continue
		var edge_d := _uf_dist_point_to_seg_2d(Vector2.ZERO, qs[k], qs[k2])
		if not is_tile and edge_d > max_radius:
			continue
		for nb in nbrs:
			if nb != t:
				_uf_heap_push(h_prio, h_from, h_to, h_wa, h_wb, edge_d, pl_idx, nb, wa, wb)


static func uf_compute_for_target(
	td: Dictionary,
	pos_pivot: Vector3,
	dir_pivot: Vector3,
	right_pivot: Vector3,
	up_pivot: Vector3,
	max_radius: float,
	is_tile: bool = false,
	overlay_rect: Rect2 = Rect2()
) -> Dictionary:
	var empty := {"q": PackedVector2Array(), "vis": PackedByteArray(), "extras": {}}
	var topo: Dictionary = td.get("unfold_topo", {})
	var tc: int = topo.get("tc", 0)
	if tc == 0:
		return empty

	var mi: MeshInstance3D = td.get("mesh_instance")
	if mi == null:
		return empty

	var m_xf: Transform3D = mi.transform
	var p_inv: Transform3D = m_xf.affine_inverse()

	var p0_l: Vector3 = p_inv * pos_pivot
	var dir_l: Vector3 = (p_inv.basis * dir_pivot).normalized()
	var right_l: Vector3 = (p_inv.basis * right_pivot).normalized()
	var up_l: Vector3 = (p_inv.basis * up_pivot).normalized()

	var tri_normals: PackedVector3Array = topo["tri_normals"]
	var tri_w: PackedInt32Array = topo["tri_w"]
	var edges: Dictionary = topo["edges"]

	# 1. Находим опорный треугольник, на который падает плакат
	var best := -1
	var best_score := INF
	for t in range(tc):
		var a := get_topo_vert(topo, t, 0)
		var b := get_topo_vert(topo, t, 1)
		var c := get_topo_vert(topo, t, 2)
		var d := _uf_tri_dist(p0_l, a, b, c)
		var facing := tri_normals[t].dot(-dir_l)
		var pen := (1.0 - facing) * 0.15 if facing >= -0.05 else 50.0
		var score := d + pen
		if score < best_score:
			best_score = score
			best = t

	if best < 0 or (best_score > 35.0 and not is_tile):
		return empty

	var q := PackedVector2Array()
	q.resize(tc * 3)
	var vis := PackedByteArray()
	vis.resize(tc)
	vis.fill(0)
	var extras: Dictionary = {}
	var placed_c: Dictionary = {}
	var pl_q := PackedVector2Array()
	var pl_tri := PackedInt32Array()

	var has_rect := (not is_tile) and overlay_rect.size.x > 0.0 and overlay_rect.size.y > 0.0
	var rect_g := overlay_rect.grow(0.25)

	var h_prio: Array[float] = []
	var h_from: Array[int] = []
	var h_to: Array[int] = []
	var h_wa: Array[int] = []
	var h_wb: Array[int] = []

	var seed_t := best
	while true:
		var axes := _uf_compute_axes(tri_normals[seed_t], right_l, up_l)
		var s0 := get_topo_vert(topo, seed_t, 0) - p0_l
		var s1 := get_topo_vert(topo, seed_t, 1) - p0_l
		var s2 := get_topo_vert(topo, seed_t, 2) - p0_l
		var sq0 := Vector2(s0.dot(axes[0]), s0.dot(axes[1]))
		var sq1 := Vector2(s1.dot(axes[0]), s1.dot(axes[1]))
		var sq2 := Vector2(s2.dot(axes[0]), s2.dot(axes[1]))
		var s_idx := pl_tri.size()
		pl_tri.append(seed_t)
		pl_q.append(sq0)
		pl_q.append(sq1)
		pl_q.append(sq2)
		q[seed_t * 3] = sq0
		q[seed_t * 3 + 1] = sq1
		q[seed_t * 3 + 2] = sq2
		vis[seed_t] = 1
		placed_c[seed_t] = [(sq0 + sq1 + sq2) / 3.0]
		_uf_push_edges(s_idx, seed_t, sq0, sq1, sq2, tri_w, edges, is_tile, max_radius, h_prio, h_from, h_to, h_wa, h_wb)

		while not h_prio.is_empty():
			var cur := _uf_heap_pop(h_prio, h_from, h_to, h_wa, h_wb)
			var pidx: int = cur[1]
			var to_t: int = cur[2]
			var wa: int = cur[3]
			var wb: int = cur[4]
			var from_t := pl_tri[pidx]

			var ja := -1
			var jb := -1
			var jt := -1
			for j in range(3):
				var w := tri_w[from_t * 3 + j]
				if w == wa and ja < 0:
					ja = j
				elif w == wb and jb < 0:
					jb = j
				else:
					jt = j
			if ja < 0 or jb < 0 or jt < 0:
				continue

			var ia := -1
			var ib := -1
			var ic := -1
			for j in range(3):
				var w := tri_w[to_t * 3 + j]
				if w == wa and ia < 0:
					ia = j
				elif w == wb and ib < 0:
					ib = j
				else:
					ic = j
			if ia < 0 or ib < 0 or ic < 0:
				continue

			var qa: Vector2 = pl_q[pidx * 3 + ja]
			var qb: Vector2 = pl_q[pidx * 3 + jb]
			var qt: Vector2 = pl_q[pidx * 3 + jt]
			var pa := get_topo_vert(topo, to_t, ia)
			var pb := get_topo_vert(topo, to_t, ib)
			var pc := get_topo_vert(topo, to_t, ic)
			var qc := _uf_unfold_tri_across_edge(qa, qb, qt, pa, pb, pc)

			var tq: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
			tq[ia] = qa
			tq[ib] = qb
			tq[ic] = qc

			if not is_tile:
				if _uf_tri_dist_2d(Vector2.ZERO, tq[0], tq[1], tq[2]) > max_radius:
					continue
				if has_rect:
					var bmin := Vector2(minf(tq[0].x, minf(tq[1].x, tq[2].x)), minf(tq[0].y, minf(tq[1].y, tq[2].y)))
					var bmax := Vector2(maxf(tq[0].x, maxf(tq[1].x, tq[2].x)), maxf(tq[0].y, maxf(tq[1].y, tq[2].y)))
					if not Rect2(bmin, bmax - bmin).grow(0.01).intersects(rect_g):
						continue

			var cen := (tq[0] + tq[1] + tq[2]) / 3.0
			var prev: Array = placed_c.get(to_t, [])
			if not prev.is_empty():
				if is_tile or prev.size() >= 4:
					continue
				var longest := maxf(pa.distance_to(pb), maxf(pb.distance_to(pc), pc.distance_to(pa)))
				var is_dup := false
				for pcen in prev:
					if (pcen as Vector2).distance_to(cen) < longest * 0.35:
						is_dup = true
						break
				if is_dup:
					continue

			var n_idx := pl_tri.size()
			pl_tri.append(to_t)
			pl_q.append(tq[0])
			pl_q.append(tq[1])
			pl_q.append(tq[2])
			prev.append(cen)
			placed_c[to_t] = prev
			if vis[to_t] == 0:
				q[to_t * 3] = tq[0]
				q[to_t * 3 + 1] = tq[1]
				q[to_t * 3 + 2] = tq[2]
				vis[to_t] = 1
			else:
				var ex: Array = extras.get(to_t, [])
				ex.append(tq[0])
				ex.append(tq[1])
				ex.append(tq[2])
				extras[to_t] = ex
			_uf_push_edges(n_idx, to_t, tq[0], tq[1], tq[2], tri_w, edges, is_tile, max_radius, h_prio, h_from, h_to, h_wa, h_wb)

		if not is_tile:
			break
		seed_t = -1
		for t in range(tc):
			if vis[t] == 0:
				seed_t = t
				break
		if seed_t < 0:
			break

	return {"q": q, "vis": vis, "extras": extras}
