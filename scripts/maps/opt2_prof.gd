class_name Opt2Prof extends RefCounted

## Замеры плана оптимизации №2 (контракт C0).
## Стандартные теги (остальные блоки берут имена ТОЛЬКО отсюда):
## io.read, io.write, build.all, freeze.build, freeze.thaw, freeze.refreeze,
## cost.calc, undo.begin, undo.commit, undo.step, coll.build, ray.pick,
## layers.refresh, pl.step, pl.refine, pl.end, cg.drag, cg.bake,
## part.expand, part.mesh, inst.build, cont.pack, cont.unpack, imp.load, net.chunk

const LOG_PATH := "user://opt2_prof.log"
const BENCH_IO := "res://scripts/maps/custom_map_io.gd"
const BENCH_EXT := "obimap"
const BENCH_KINDS := ["box", "carved", "text", "glow", "mixed"]
const _NX := 70
const _NZ := 120
const _STEP := 0.8

static var enabled: bool = false
static var bench_text_key: String = ""   # ПРОВЕРИТЬ: ключ строки надписи; пусто = вид "text" пропускается

static var _t0: Dictionary = {}
static var _dp: Dictionary = {}
static var _sum: Dictionary = {}
static var _cnt: Dictionary = {}
static var _max: Dictionary = {}
static var _cn: Dictionary = {}

static func b(tag: String) -> void:
	if not enabled:
		return
	var d: int = int(_dp.get(tag, 0))
	if d == 0:
		_t0[tag] = Time.get_ticks_usec()
	_dp[tag] = d + 1

static func e(tag: String) -> void:
	if not enabled:
		return
	var now: int = Time.get_ticks_usec()
	var d: int = int(_dp.get(tag, 0))
	if d <= 0:
		return
	d -= 1
	_dp[tag] = d
	if d > 0:
		return
	var dt: int = now - int(_t0.get(tag, now))
	_sum[tag] = int(_sum.get(tag, 0)) + dt
	_cnt[tag] = int(_cnt.get(tag, 0)) + 1
	if dt > int(_max.get(tag, 0)):
		_max[tag] = dt

static func count(tag: String, n: int = 1) -> void:
	if not enabled:
		return
	_cn[tag] = int(_cn.get(tag, 0)) + n

static func reset() -> void:
	_t0.clear()
	_dp.clear()
	_sum.clear()
	_cnt.clear()
	_max.clear()
	_cn.clear()

static func text(top: int = 8) -> String:
	var rows: Array = []
	for t in _sum:
		rows.append([int(_sum[t]), t])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var lim: int = rows.size() if top <= 0 else mini(top, rows.size())
	var out: PackedStringArray = []
	for i in range(lim):
		var tg: String = str(rows[i][1])
		out.append("%s  %.1f ms / %d / max %.2f" % [tg, float(rows[i][0]) / 1000.0, int(_cnt.get(tg, 0)), float(int(_max.get(tg, 0))) / 1000.0])
	var cl: Array = _cn.keys()
	cl.sort()
	var cmax: int = cl.size() if top <= 0 else mini(3, cl.size())
	for i in range(cmax):
		out.append("%s  x%d" % [str(cl[i]), int(_cn[cl[i]])])
	if out.is_empty():
		return "profile: no data"
	return "\n".join(out)

static func dump() -> String:
	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string("# Opt2Prof %s\n" % Time.get_datetime_string_from_system())
	f.store_string("# tag  total ms / calls / max ms\n")
	f.store_string(text(0) + "\n")
	f.close()
	return ProjectSettings.globalize_path(LOG_PATH)

static func _bench_avail(kind: String) -> Array:
	var all: Array = ["box", "glow"]
	if bench_text_key != "":
		all.append("text")
	if kind == "mixed":
		return all
	if all.has(kind):
		return [kind]
	return []

@warning_ignore("integer_division")
static func _bench_obj(k: String, i: int) -> Dictionary:
	var ix: int = i % _NX
	var iz: int = (i / _NX) % _NZ
	var iy: int = i / (_NX * _NZ)
	var o: Dictionary = {
		"type": "block",
		"pos": [-28.0 + float(ix) * _STEP, 0.5 + float(iy) * _STEP, -48.0 + float(iz) * _STEP],
		"rot": [0.0, float((i * 7) % 90), 0.0],
		"scale": [0.25, 0.25, 0.25],
		"color": [0.72, 0.75, 0.78, 1.0],
	}
	if k == "box":
		if i % 2 == 1:
			o["type"] = "wall"
	elif k == "glow":
		o["color"] = [1.0, 0.6, 0.2, 1.0]
		o["glow"] = 40.0
	elif k == "text":
		o["type"] = "text"
		o[bench_text_key] = "T%d" % i
	return o

static func bench_make(kind: String, n: int) -> String:
	if not BENCH_KINDS.has(kind):
		push_warning("Opt2Prof.bench_make: unknown kind '%s' (box, carved, text, glow, mixed)" % kind)
		return ""
	n = clampi(n, 0, 200000)
	var kinds: Array = _bench_avail(kind)
	if kinds.is_empty():
		push_warning("Opt2Prof.bench_make: kind '%s' is not supported yet, empty map" % kind)
	var objs: Array = []
	if not kinds.is_empty():
		for i in range(n):
			objs.append(_bench_obj(str(kinds[i % kinds.size()]), i))
	var io = load(BENCH_IO)
	if io == null:
		return ""
	var dir: String = str(io.call("maps_dir"))
	if dir == "":
		dir = "user://"
	var path: String = "%s/opt2_bench_%s_%d.%s" % [dir, kind, n, BENCH_EXT]
	var data: Dictionary = io.call("new_map", "Opt2 bench %s %d" % [kind, n], "opt2")
	data["objects"] = objs
	if not bool(io.call("write_map", path, data, true)):
		return ""
	return path
