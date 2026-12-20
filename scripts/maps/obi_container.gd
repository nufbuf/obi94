class_name ObiContainer extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

const AuthorCrypto := preload("res://scripts/maps/author_crypto.gd")

const MAGIC := "OBI2"
const MAX_FILE := 134217728
const MAX_UNPACKED := 536870912
const VERSION := 1
const HEADER := 20
const MAX_META := 65536
const KIND_CODES := {"part": 1, "map": 2, "pack": 3, "tex": 4}

static func _kind_name(code: int) -> String:
	for k in KIND_CODES:
		if int(KIND_CODES[k]) == code:
			return str(k)
	return ""

static func _fail(err: String) -> Dictionary:
	return {"ok": false, "err": err, "kind": "", "ver": 0, "meta": {}, "payload": {}, "sig_status": AuthorCrypto.SIG_UNSIGNED, "author_id": "", "content_sha": ""}

static func is_container(bytes: PackedByteArray) -> bool:
	if bytes.size() < 4:
		return false
	return bytes.slice(0, 4) == MAGIC.to_ascii_buffer()

static func read_file_meta(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var header := f.get_buffer(HEADER)
	if not is_container(header):
		f.close()
		return {}
	var ml: int = header.decode_u32(8)
	if ml < 1 or ml > MAX_META:
		f.close()
		return {}
	var meta_bytes := f.get_buffer(ml)
	f.close()
	var meta = bytes_to_var(meta_bytes)
	return meta if (meta is Dictionary) else {}

static func hash_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

## Формат: [0..3] "OBI2", [4..5] ver u16, [6] kind, [7] 0, [8..11] meta_len u32,
## [12..15] unpacked_len u32, [16..19] comp_len u32, затем meta (var, без сжатия), затем тело (var + zstd).
## Возврат: пустой массив, если не влезло в лимиты или неизвестный kind.
static func pack(kind: String, payload: Dictionary, meta: Dictionary = {}, sign_key: CryptoKey = null) -> PackedByteArray:
	Opt2Prof.b("cont.pack")
	var r: PackedByteArray = _pack_impl(kind, payload, meta, sign_key)
	Opt2Prof.e("cont.pack")
	return r

static func _pack_impl(kind: String, payload: Dictionary, meta: Dictionary, sign_key: CryptoKey = null) -> PackedByteArray:
	var out := PackedByteArray()
	if not KIND_CODES.has(kind):
		return out
	var body: PackedByteArray = var_to_bytes(payload)
	var content_sha: String = hash_bytes(body)
	var m: Dictionary = meta.duplicate()
	m["content_sha"] = content_sha
	if sign_key != null:
		var pub_pem: String = AuthorCrypto.export_public_pem(sign_key)
		var aid: String = AuthorCrypto.author_id_from_pub(pub_pem)
		var sig_b64: String = AuthorCrypto.sign_content(kind, content_sha, sign_key)
		if not pub_pem.is_empty() and not aid.is_empty() and not sig_b64.is_empty():
			m["pub"] = pub_pem
			m["author_id"] = aid
			m["sig"] = sig_b64
	var mb: PackedByteArray = var_to_bytes(m)
	if body.is_empty() or body.size() > MAX_UNPACKED or mb.size() > MAX_META:
		return out
	var comp: PackedByteArray = body.compress(FileAccess.COMPRESSION_ZSTD)
	if comp.is_empty():
		return out
	if HEADER + mb.size() + comp.size() > MAX_FILE:
		return out
	out.resize(HEADER)
	var mg: PackedByteArray = MAGIC.to_ascii_buffer()
	for i in range(4):
		out[i] = mg[i]
	out.encode_u16(4, VERSION)
	out[6] = int(KIND_CODES[kind])
	out[7] = 0
	out.encode_u32(8, mb.size())
	out.encode_u32(12, body.size())
	out.encode_u32(16, comp.size())
	out.append_array(mb)
	out.append_array(comp)
	return out

static func unpack(bytes: PackedByteArray) -> Dictionary:
	Opt2Prof.b("cont.unpack")
	var r: Dictionary = _unpack_impl(bytes)
	Opt2Prof.e("cont.unpack")
	return r

static func _unpack_impl(bytes: PackedByteArray) -> Dictionary:
	var n: int = bytes.size()
	if n < HEADER:
		return _fail(I18nScript.t("File is too short"))
	if n > MAX_FILE:
		return _fail(I18nScript.t("File is too large"))
	if not is_container(bytes):
		return _fail(I18nScript.t("Not an OBI2 file"))
	var ver: int = bytes.decode_u16(4)
	if ver < 1 or ver > VERSION:
		return _fail(I18nScript.t("Unsupported file version: %d") % ver)
	var kind: String = _kind_name(int(bytes[6]))
	if kind == "":
		return _fail(I18nScript.t("Unknown data type"))
	var ml: int = bytes.decode_u32(8)
	var ul: int = bytes.decode_u32(12)
	var cl: int = bytes.decode_u32(16)
	if ml < 1 or ml > MAX_META or ul < 1 or ul > MAX_UNPACKED or cl < 1:
		return _fail(I18nScript.t("Invalid header"))
	if HEADER + ml + cl != n:
		return _fail(I18nScript.t("Invalid data length"))
	var meta = bytes_to_var(bytes.slice(HEADER, HEADER + ml))
	if not (meta is Dictionary):
		return _fail(I18nScript.t("Corrupted metadata"))
	var comp: PackedByteArray = bytes.slice(HEADER + ml, n)
	# ПРОВЕРИТЬ: decompress(buffer_size, mode) при zstd; если метод вернул пусто — считаем файл повреждённым (ветка ниже).
	Opt2Prof.b("unpack.zstd")
	var raw: PackedByteArray = comp.decompress(ul, FileAccess.COMPRESSION_ZSTD)
	Opt2Prof.e("unpack.zstd")
	if raw.size() < ul:
		return _fail(I18nScript.t("Failed to decompress data"))
	if raw.size() > ul:
		raw.resize(ul)
	Opt2Prof.b("unpack.var")
	var pl = bytes_to_var(raw)
	Opt2Prof.e("unpack.var")
	if not (pl is Dictionary):
		return _fail(I18nScript.t("Corrupted file body"))
	Opt2Prof.b("unpack.hash")
	var actual_sha: String = hash_bytes(raw)
	var vres: Dictionary = verify_meta(kind, actual_sha, meta)
	Opt2Prof.e("unpack.hash")
	return {
		"ok": true,
		"err": "",
		"kind": kind,
		"ver": ver,
		"meta": meta,
		"payload": pl,
		"sig_status": vres["sig_status"],
		"author_id": vres["author_id"],
		"content_sha": actual_sha,
	}

## Проверяет подпись и отпечаток содержимого в метаданных контейнера.
static func verify_meta(kind: String, actual_sha: String, meta: Dictionary) -> Dictionary:
	var declared_sha: String = str(meta.get("content_sha", ""))
	if not declared_sha.is_empty() and declared_sha != actual_sha:
		return {"sig_status": AuthorCrypto.SIG_INVALID, "author_id": ""}
	if not meta.has("sig") and not meta.has("pub"):
		return {"sig_status": AuthorCrypto.SIG_UNSIGNED, "author_id": ""}
	var pub_pem: String = str(meta.get("pub", ""))
	var sig_b64: String = str(meta.get("sig", ""))
	var aid: String = str(meta.get("author_id", ""))
	var expected_aid: String = AuthorCrypto.author_id_from_pub(pub_pem)
	if expected_aid.is_empty() or aid != expected_aid:
		return {"sig_status": AuthorCrypto.SIG_INVALID, "author_id": ""}
	if AuthorCrypto.verify_content(kind, actual_sha, sig_b64, pub_pem):
		return {"sig_status": AuthorCrypto.SIG_VALID, "author_id": expected_aid}
	return {"sig_status": AuthorCrypto.SIG_INVALID, "author_id": ""}

## «Суп» вершин → целые 16 бит по AABB. Точность = размер/65535 по каждой оси.
static func quantize_soup(soup: PackedVector3Array) -> Dictionary:
	var n: int = soup.size()
	if n == 0:
		return {"n": 0, "mn": Vector3.ZERO, "st": Vector3.ZERO, "d": PackedByteArray()}
	var mn: Vector3 = soup[0]
	var mx: Vector3 = soup[0]
	for i in range(1, n):
		var p: Vector3 = soup[i]
		mn = Vector3(minf(mn.x, p.x), minf(mn.y, p.y), minf(mn.z, p.z))
		mx = Vector3(maxf(mx.x, p.x), maxf(mx.y, p.y), maxf(mx.z, p.z))
	var st: Vector3 = (mx - mn) / 65535.0
	var inv := Vector3(
		(1.0 / st.x) if st.x > 0.0 else 0.0,
		(1.0 / st.y) if st.y > 0.0 else 0.0,
		(1.0 / st.z) if st.z > 0.0 else 0.0)
	var d := PackedByteArray()
	d.resize(n * 6)
	for i in range(n):
		var q: Vector3 = soup[i]
		var o: int = i * 6
		d.encode_u16(o, clampi(roundi((q.x - mn.x) * inv.x), 0, 65535))
		d.encode_u16(o + 2, clampi(roundi((q.y - mn.y) * inv.y), 0, 65535))
		d.encode_u16(o + 4, clampi(roundi((q.z - mn.z) * inv.z), 0, 65535))
	return {"n": n, "mn": mn, "st": st, "d": d}

static func dequantize_soup(q: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n: int = int(q.get("n", 0))
	var d = q.get("d")
	var mn = q.get("mn")
	var st = q.get("st")
	if n <= 0 or n > MAX_UNPACKED / 6:
		return out
	if not (d is PackedByteArray) or not (mn is Vector3) or not (st is Vector3):
		return out
	if (d as PackedByteArray).size() < n * 6:
		return out
	var db: PackedByteArray = d
	var vmn: Vector3 = mn
	var vst: Vector3 = st
	out.resize(n)
	for i in range(n):
		var o: int = i * 6
		out[i] = Vector3(
			vmn.x + float(db.decode_u16(o)) * vst.x,
			vmn.y + float(db.decode_u16(o + 2)) * vst.y,
			vmn.z + float(db.decode_u16(o + 4)) * vst.z)
	return out

static func selftest() -> String:
	var pl := {"name": "t", "n": 7, "arr": [1, 2.5, "x"], "pf": PackedFloat32Array([1.0, 2.0, 3.5]), "sub": {"a": Vector3(1, 2, 3)}}
	var bytes: PackedByteArray = pack("map", pl, {"k": "v"})
	if bytes.is_empty():
		return "pack returned empty result"
	if not is_container(bytes):
		return "missing OBI2 signature"
	var u: Dictionary = unpack(bytes)
	if not bool(u["ok"]):
		return "unpack failed: " + str(u["err"])
	if str(u["kind"]) != "map" or str((u["meta"] as Dictionary).get("k", "")) != "v":
		return "kind or meta mismatch"
	var rp: Dictionary = u["payload"]
	if int(rp.get("n", 0)) != 7 or (rp["pf"] as PackedFloat32Array).size() != 3 or (rp["pf"] as PackedFloat32Array)[2] != 3.5:
		return "payload mismatch"
	if (rp["sub"] as Dictionary).get("a") != Vector3(1, 2, 3):
		return "nested dictionary mismatch"
	var junk := PackedByteArray()
	for i in range(200):
		junk.append((i * 37 + 11) % 256)
	if bool(unpack(junk)["ok"]):
		return "garbage accepted"
	if bool(unpack(PackedByteArray())["ok"]):
		return "empty file accepted"
	if bool(unpack(MAGIC.to_ascii_buffer())["ok"]):
		return "bare signature accepted"
	var bad: PackedByteArray = bytes.slice(0, HEADER)
	bad.append_array(junk)
	if bool(unpack(bad)["ok"]):
		return "garbage header accepted"
	if bool(unpack(bytes.slice(0, bytes.size() - 5))["ok"]):
		return "truncated file accepted"
	var forged: PackedByteArray = bytes.duplicate()
	forged.encode_u32(12, MAX_UNPACKED + 1)
	if bool(unpack(forged)["ok"]):
		return "MAX_UNPACKED overflow accepted"
	var huge := PackedByteArray()
	huge.resize(MAX_FILE + 1)
	var mg: PackedByteArray = MAGIC.to_ascii_buffer()
	for i in range(4):
		huge[i] = mg[i]
	if bool(unpack(huge)["ok"]):
		return "MAX_FILE overflow accepted"
	var corrupt: PackedByteArray = bytes.duplicate()
	corrupt[corrupt.size() - 3] = int(corrupt[corrupt.size() - 3]) ^ 0xFF
	unpack(corrupt)
	if hash_bytes("abc".to_ascii_buffer()) != "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad":
		return "SHA-256 mismatch"
	var soup := PackedVector3Array()
	for i in range(60):
		soup.append(Vector3(sin(i * 0.7) * 3.0, cos(i * 1.3) * 2.0 - 1.0, float(i) * 0.05))
	var qd: Dictionary = quantize_soup(soup)
	var back: PackedVector3Array = dequantize_soup(qd)
	if back.size() != soup.size():
		return "dequantize: size mismatch"
	var tol: Vector3 = (qd["st"] as Vector3) * 0.51 + Vector3(0.000001, 0.000001, 0.000001)
	for i in range(soup.size()):
		var df: Vector3 = (back[i] - soup[i]).abs()
		if df.x > tol.x or df.y > tol.y or df.z > tol.z:
			return "dequantize: error above tolerance at point %d" % i
	var one: PackedVector3Array = dequantize_soup(quantize_soup(PackedVector3Array([Vector3(1, 2, 3)])))
	if one.size() != 1 or one[0] != Vector3(1, 2, 3):
		return "degenerate soup mismatch"
	if not dequantize_soup({"n": 5, "d": PackedByteArray()}).is_empty():
		return "corrupted quant accepted"
	return "OK"
