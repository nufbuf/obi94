class_name AvatarService
extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

## Сервис загрузки, валидации, обрезки, сжатия и кэширования аватарок игроков.

const LOCAL_AVATAR_PATH: String = "user://player_avatar.webp"
const ALLOWED_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp"]
const MAX_SOURCE_BYTES: int = 2 * 1024 * 1024 # 2 МБ
const MIN_DIM: int = 32
const MAX_DIM: int = 4096
const LOCAL_SIZE: int = 128
const NET_SIZE: int = 64
const NET_MAX_BYTES: int = 16384 # 16 КБ
const NET_MIN_DIM: int = 16
const NET_MAX_DIM: int = 128
const MAX_CACHE_ENTRIES: int = 64
const MAX_FRAMED_CACHE_ENTRIES: int = 128
const CROP_MIN_ZOOM: float = 1.0
const CROP_MAX_ZOOM: float = 4.0

static var _texture_cache: Dictionary = {} # hash (String) -> ImageTexture
static var _cache_order: Array[String] = []
static var _framed_3d_cache: Dictionary = {} # "hash|hex|bot" -> ImageTexture
static var _framed_cache_order: Array[String] = []

static var _local_loaded: bool = false
static var _local_texture: ImageTexture = null
static var _local_net_bytes: PackedByteArray = PackedByteArray()
static var _local_hash: String = ""

static var _default_player_tex: ImageTexture = null
static var _default_bot_tex: ImageTexture = null


## Вычисляет короткий (16 hex-символов) SHA-256 хэш буфера байт.
static func compute_hash(bytes: PackedByteArray) -> String:
	if bytes.is_empty():
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	var digest: PackedByteArray = ctx.finish()
	return digest.hex_encode().substr(0, 16)


## Безопасно декодирует PNG/JPEG/WEBP по magic bytes без доверия расширению файла.
static func _load_image_from_buffer_safe(bytes: PackedByteArray) -> Image:
	if bytes.size() < 12:
		return null
	var img := Image.new()
	var err: Error = ERR_FILE_UNRECOGNIZED
	# PNG: 89 50 4E 47 0D 0A 1A 0A
	if bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47 \
			and bytes[4] == 0x0D and bytes[5] == 0x0A and bytes[6] == 0x1A and bytes[7] == 0x0A:
		err = img.load_png_from_buffer(bytes)
	# JPEG: FF D8 FF
	elif bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF:
		err = img.load_jpg_from_buffer(bytes)
	# WEBP: "RIFF" + 4 bytes + "WEBP"
	elif bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[2] == 0x46 and bytes[3] == 0x46 \
			and bytes[8] == 0x57 and bytes[9] == 0x45 and bytes[10] == 0x42 and bytes[11] == 0x50:
		err = img.load_webp_from_buffer(bytes)
	else:
		return null
	if err != OK or img.is_empty():
		return null
	return img


## Безопасно ограничивает нормализованный центр области кадрирования [0..1], чтобы квадрат не выходил за края.
static func clamp_crop_center_uv(img_size: Vector2i, zoom: float = 1.0, center_uv: Vector2 = Vector2(0.5, 0.5)) -> Vector2:
	if img_size.x <= 0 or img_size.y <= 0:
		return Vector2(0.5, 0.5)
	var min_side: int = mini(img_size.x, img_size.y)
	var z: float = clampf(zoom, CROP_MIN_ZOOM, CROP_MAX_ZOOM)
	var side: float = clampf(float(min_side) / z, 1.0, float(min_side))
	var half_u: float = clampf((side * 0.5) / float(img_size.x), 0.0, 0.5)
	var half_v: float = clampf((side * 0.5) / float(img_size.y), 0.0, 0.5)
	return Vector2(
		clampf(center_uv.x, half_u, 1.0 - half_u),
		clampf(center_uv.y, half_v, 1.0 - half_v)
	)


## Вычисляет безопасный квадратный Rect2i кадрирования по зуму (1.0..4.0) и нормализованному центру [0..1].
static func compute_crop_rect(img_size: Vector2i, zoom: float = 1.0, center_uv: Vector2 = Vector2(0.5, 0.5)) -> Rect2i:
	if img_size.x <= 0 or img_size.y <= 0:
		return Rect2i()
	var min_side: int = mini(img_size.x, img_size.y)
	var z: float = clampf(zoom, CROP_MIN_ZOOM, CROP_MAX_ZOOM)
	var side: int = clampi(roundi(float(min_side) / z), 1, min_side)
	var cx: float = clampf(center_uv.x, 0.0, 1.0) * float(img_size.x)
	var cy: float = clampf(center_uv.y, 0.0, 1.0) * float(img_size.y)
	var ox: int = clampi(roundi(cx - float(side) * 0.5), 0, img_size.x - side)
	var oy: int = clampi(roundi(cy - float(side) * 0.5), 0, img_size.y - side)
	return Rect2i(ox, oy, side, side)


## Приводит изображение к RGBA8 и обрезает до квадрата (по заданному crop_rect или по центру по умолчанию).
static func _crop_to_square(img: Image, crop_rect: Rect2i = Rect2i()) -> Image:
	if img == null or img.is_empty():
		return null
	var work: Image = img.duplicate() as Image
	if work == null:
		return null
	if work.is_compressed():
		work.decompress()
	if work.get_format() != Image.FORMAT_RGBA8:
		work.convert(Image.FORMAT_RGBA8)
	var w: int = work.get_width()
	var h: int = work.get_height()
	if w <= 0 or h <= 0:
		return null
	if crop_rect.size.x > 0 and crop_rect.size.y > 0:
		var side_custom: int = clampi(mini(crop_rect.size.x, crop_rect.size.y), 1, mini(w, h))
		var ox_custom: int = clampi(crop_rect.position.x, 0, w - side_custom)
		var oy_custom: int = clampi(crop_rect.position.y, 0, h - side_custom)
		if ox_custom == 0 and oy_custom == 0 and side_custom == w and side_custom == h:
			return work
		return work.get_region(Rect2i(ox_custom, oy_custom, side_custom, side_custom))
	if w == h:
		return work
	var side: int = mini(w, h)
	var ox: int = (w - side) / 2
	var oy: int = (h - side) / 2
	return work.get_region(Rect2i(ox, oy, side, side))


## Кодирует квадратное изображение в сетевой WEBP <= 16 КБ (64x64, fallback 48x48).
static func _encode_net_webp(sq: Image) -> PackedByteArray:
	if sq == null or sq.is_empty():
		return PackedByteArray()
	var net_img: Image = sq.duplicate() as Image
	if net_img.get_width() != NET_SIZE or net_img.get_height() != NET_SIZE:
		net_img.resize(NET_SIZE, NET_SIZE, Image.INTERPOLATE_LANCZOS)
	for q: float in [0.82, 0.72, 0.60, 0.48, 0.35, 0.22]:
		var buf: PackedByteArray = net_img.save_webp_to_buffer(true, q)
		if not buf.is_empty() and buf.size() <= NET_MAX_BYTES:
			return buf
	var small_img: Image = sq.duplicate() as Image
	small_img.resize(48, 48, Image.INTERPOLATE_LANCZOS)
	for q2: float in [0.55, 0.35, 0.20]:
		var buf2: PackedByteArray = small_img.save_webp_to_buffer(true, q2)
		if not buf2.is_empty() and buf2.size() <= NET_MAX_BYTES:
			return buf2
	return PackedByteArray()


static func _put_texture_cache(avatar_hash: String, tex: ImageTexture) -> void:
	if avatar_hash.is_empty() or tex == null:
		return
	if not _texture_cache.has(avatar_hash):
		while _cache_order.size() >= MAX_CACHE_ENTRIES:
			var oldest: String = _cache_order.pop_front()
			if oldest != _local_hash:
				_texture_cache.erase(oldest)
		_cache_order.append(avatar_hash)
	_texture_cache[avatar_hash] = tex
	var prefix: String = avatar_hash + "|"
	for fk in _framed_3d_cache.keys():
		if str(fk).begins_with(prefix):
			_framed_3d_cache.erase(fk)
			_framed_cache_order.erase(fk)


## Загружает и валидирует исходный файл изображения (PNG/JPG/WEBP, <= 2 МБ, 32..4096 px) для предпросмотра/кадрирования.
static func load_source_image_for_crop(src_path: String) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"error": "",
		"image": null,
	}
	if src_path.is_empty() or not FileAccess.file_exists(src_path):
		result["error"] = I18nScript.t("File not found.")
		return result
	var ext: String = src_path.get_extension().to_lower()
	if not (ext in ALLOWED_EXTS):
		result["error"] = I18nScript.t("Unsupported format (.%s). Allowed: PNG, JPG, JPEG, WEBP.") % ext
		return result

	var fa: FileAccess = FileAccess.open(src_path, FileAccess.READ)
	if fa == null:
		result["error"] = I18nScript.t("Failed to open file.")
		return result
	var sz: int = fa.get_length()
	if sz <= 0:
		fa.close()
		result["error"] = I18nScript.t("File is empty.")
		return result
	if sz > MAX_SOURCE_BYTES:
		fa.close()
		result["error"] = I18nScript.t("File is too large (%.1f MB). Maximum is 2.0 MB.") % (float(sz) / (1024.0 * 1024.0))
		return result
	var raw_bytes: PackedByteArray = fa.get_buffer(sz)
	fa.close()

	var img: Image = _load_image_from_buffer_safe(raw_bytes)
	if img == null:
		result["error"] = I18nScript.t("File is corrupted or not a valid PNG/JPG/WEBP.")
		return result

	var w: int = img.get_width()
	var h: int = img.get_height()
	if w < MIN_DIM or h < MIN_DIM:
		result["error"] = I18nScript.t("Image is too small (%dx%d). Minimum is %dx%d px.") % [w, h, MIN_DIM, MIN_DIM]
		return result
	if w > MAX_DIM or h > MAX_DIM:
		result["error"] = I18nScript.t("Image is too large (%dx%d). Maximum is %dx%d px.") % [w, h, MAX_DIM, MAX_DIM]
		return result

	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	result["ok"] = true
	result["image"] = img
	return result


## Сжимает готовый квадрат в локальный 128x128 WEBP и сетевой <=16 КБ, сохраняет на диск и обновляет кэш.
static func _finalize_and_save_square_avatar(sq: Image, dst_path: String = LOCAL_AVATAR_PATH) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"error": "",
		"hash": "",
		"net_bytes": PackedByteArray(),
		"texture": null,
	}
	if sq == null or sq.is_empty():
		result["error"] = I18nScript.t("Failed to process image.")
		return result

	var local_img: Image = sq.duplicate() as Image
	if local_img.get_width() != LOCAL_SIZE or local_img.get_height() != LOCAL_SIZE:
		local_img.resize(LOCAL_SIZE, LOCAL_SIZE, Image.INTERPOLATE_LANCZOS)

	var net_bytes: PackedByteArray = _encode_net_webp(sq)
	if net_bytes.is_empty() or net_bytes.size() > NET_MAX_BYTES:
		result["error"] = I18nScript.t("Failed to compress avatar under the 16 KB network limit.")
		return result

	var base_dir: String = dst_path.get_base_dir()
	if not base_dir.is_empty():
		var abs_dir: String = ProjectSettings.globalize_path(base_dir)
		if not DirAccess.dir_exists_absolute(abs_dir):
			DirAccess.make_dir_recursive_absolute(abs_dir)
	var save_err: Error = local_img.save_webp(dst_path, true, 0.88)
	if save_err != OK:
		result["error"] = I18nScript.t("Failed to save avatar (code %d).") % save_err
		return result

	var h_str: String = compute_hash(net_bytes)
	var tex: ImageTexture = ImageTexture.create_from_image(local_img)
	_put_texture_cache(h_str, tex)
	if dst_path == LOCAL_AVATAR_PATH:
		_local_loaded = true
		_local_texture = tex
		_local_net_bytes = net_bytes
		_local_hash = h_str
		_framed_3d_cache.clear()
		_framed_cache_order.clear()

	result["ok"] = true
	result["hash"] = h_str
	result["net_bytes"] = net_bytes
	result["texture"] = tex
	return result


## Кадрирует уже загруженное исходное изображение по crop_rect (или по центру) и сохраняет как локальную аватарку.
static func save_cropped_local_image(src_img: Image, crop_rect: Rect2i = Rect2i(), dst_path: String = LOCAL_AVATAR_PATH) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"error": "",
		"hash": "",
		"net_bytes": PackedByteArray(),
		"texture": null,
	}
	if src_img == null or src_img.is_empty():
		result["error"] = I18nScript.t("Source image is not loaded.")
		return result
	var w: int = src_img.get_width()
	var h: int = src_img.get_height()
	if w < MIN_DIM or h < MIN_DIM or w > MAX_DIM or h > MAX_DIM:
		result["error"] = I18nScript.t("Invalid image size (%dx%d).") % [w, h]
		return result
	var sq: Image = _crop_to_square(src_img, crop_rect)
	if sq == null:
		result["error"] = I18nScript.t("Failed to process image.")
		return result
	return _finalize_and_save_square_avatar(sq, dst_path)


## Загружает, валидирует, обрезает в квадрат (по crop_rect или по центру) и сохраняет локальную аватарку игрока.
static func load_and_save_local_avatar(src_path: String, dst_path: String = LOCAL_AVATAR_PATH, crop_rect: Rect2i = Rect2i()) -> Dictionary:
	var src_res: Dictionary = load_source_image_for_crop(src_path)
	if not bool(src_res.get("ok", false)):
		return {
			"ok": false,
			"error": str(src_res.get("error", I18nScript.t("Failed to load file."))),
			"hash": "",
			"net_bytes": PackedByteArray(),
			"texture": null,
		}
	var img: Image = src_res.get("image") as Image
	return save_cropped_local_image(img, crop_rect, dst_path)


## Ленивая загрузка сохранённой локальной аватарки с диска.
static func ensure_local_loaded(path: String = LOCAL_AVATAR_PATH) -> void:
	if path == LOCAL_AVATAR_PATH and _local_loaded:
		return
	if path == LOCAL_AVATAR_PATH:
		_local_loaded = true
		_local_texture = null
		_local_net_bytes = PackedByteArray()
		_local_hash = ""
	if path.is_empty() or not FileAccess.file_exists(path):
		return

	var fa: FileAccess = FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return
	var sz: int = fa.get_length()
	if sz <= 0 or sz > MAX_SOURCE_BYTES:
		fa.close()
		return
	var raw: PackedByteArray = fa.get_buffer(sz)
	fa.close()

	var img: Image = _load_image_from_buffer_safe(raw)
	if img == null:
		return
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w < NET_MIN_DIM or h < NET_MIN_DIM or w > MAX_DIM or h > MAX_DIM:
		return
	var sq: Image = _crop_to_square(img)
	if sq == null:
		return
	if sq.get_width() != LOCAL_SIZE or sq.get_height() != LOCAL_SIZE:
		sq.resize(LOCAL_SIZE, LOCAL_SIZE, Image.INTERPOLATE_LANCZOS)
	var net_bytes: PackedByteArray = _encode_net_webp(sq)
	if net_bytes.is_empty():
		return
	var h_str: String = compute_hash(net_bytes)
	var tex: ImageTexture = ImageTexture.create_from_image(sq)
	_put_texture_cache(h_str, tex)
	if path == LOCAL_AVATAR_PATH:
		_local_texture = tex
		_local_net_bytes = net_bytes
		_local_hash = h_str


## Удаляет локальную аватарку с диска и сбрасывает локальный кэш.
static func clear_local_avatar(path: String = LOCAL_AVATAR_PATH) -> void:
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if path == LOCAL_AVATAR_PATH:
		_local_loaded = true
		_local_texture = null
		_local_net_bytes = PackedByteArray()
		_local_hash = ""
		_framed_3d_cache.clear()
		_framed_cache_order.clear()


static func has_local_avatar() -> bool:
	ensure_local_loaded()
	return _local_texture != null and not _local_hash.is_empty()


static func get_local_texture() -> ImageTexture:
	ensure_local_loaded()
	if _local_texture != null:
		return _local_texture
	return get_default_texture(false)


static func get_local_hash() -> String:
	ensure_local_loaded()
	return _local_hash


static func get_local_net_bytes() -> PackedByteArray:
	ensure_local_loaded()
	return _local_net_bytes


## Строгая проверка сетевых байт аватарки (<= 16 КБ, корректное изображение 16..128 px, сверка хэша).
static func validate_and_cache_net_bytes(bytes: PackedByteArray, expected_hash: String = "") -> Dictionary:
	var res: Dictionary = {"ok": false, "error": "", "hash": "", "texture": null}
	if bytes.is_empty():
		res["error"] = I18nScript.t("Empty avatar bytes.")
		return res
	if bytes.size() > NET_MAX_BYTES:
		res["error"] = I18nScript.t("Network limit of 16 KB exceeded (%d B).") % bytes.size()
		return res
	var computed: String = compute_hash(bytes)
	if not expected_hash.is_empty() and expected_hash != computed:
		res["error"] = I18nScript.t("Avatar hash mismatch.")
		return res
	var img: Image = _load_image_from_buffer_safe(bytes)
	if img == null:
		res["error"] = I18nScript.t("Corrupted image bytes.")
		return res
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w < NET_MIN_DIM or h < NET_MIN_DIM or w > NET_MAX_DIM or h > NET_MAX_DIM:
		res["error"] = I18nScript.t("Invalid network avatar resolution (%dx%d).") % [w, h]
		return res
	var sq: Image = _crop_to_square(img)
	if sq == null:
		res["error"] = I18nScript.t("Failed to crop to square.")
		return res
	if sq.get_width() != NET_SIZE or sq.get_height() != NET_SIZE:
		sq.resize(NET_SIZE, NET_SIZE, Image.INTERPOLATE_LANCZOS)
	var tex: ImageTexture = ImageTexture.create_from_image(sq)
	_put_texture_cache(computed, tex)
	res["ok"] = true
	res["hash"] = computed
	res["texture"] = tex
	return res


static func has_cached_hash(avatar_hash: String) -> bool:
	if avatar_hash.is_empty():
		return false
	ensure_local_loaded()
	if avatar_hash == _local_hash and _local_texture != null:
		return true
	return _texture_cache.has(avatar_hash)


static func get_texture_for_hash(avatar_hash: String, is_bot: bool = false) -> ImageTexture:
	if is_bot:
		return get_default_texture(true)
	if not avatar_hash.is_empty():
		ensure_local_loaded()
		if avatar_hash == _local_hash and _local_texture != null:
			return _local_texture
		if _texture_cache.has(avatar_hash):
			var cached: ImageTexture = _texture_cache[avatar_hash] as ImageTexture
			if cached != null:
				return cached
	return get_default_texture(false)


## Процедурная аккуратная 64x64 заглушка (для игрока в стиле Acid Volt и для бота).
static func get_default_texture(is_bot: bool = false) -> ImageTexture:
	if is_bot and _default_bot_tex != null:
		return _default_bot_tex
	if not is_bot and _default_player_tex != null:
		return _default_player_tex

	const SZ: int = 64
	var img: Image = Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var bg_top := Color(0.09, 0.11, 0.14, 1.0) if is_bot else Color(0.10, 0.11, 0.09, 1.0)
	var bg_bot := Color(0.05, 0.06, 0.08, 1.0) if is_bot else Color(0.06, 0.07, 0.06, 1.0)
	var accent := Color(0.45, 0.78, 0.96, 1.0) if is_bot else Color(0.78, 1.0, 0.10, 1.0)
	var accent_dim := Color(0.24, 0.42, 0.56, 1.0) if is_bot else Color(0.42, 0.55, 0.08, 1.0)

	for y: int in range(SZ):
		var t: float = float(y) / float(SZ - 1)
		var row_col: Color = bg_top.lerp(bg_bot, t)
		for x: int in range(SZ):
			var dx: float = float(x) - 31.5
			var dy: float = float(y) - 31.5
			var dist_sq: float = dx * dx + dy * dy
			var px: Color = row_col
			if is_bot:
				# Бот: техно-визор и антенна-рамка
				if absf(dx) <= 16.0 and absf(dy - 2.0) <= 13.0:
					px = Color(0.18, 0.22, 0.28, 1.0)
					if absf(dx) >= 14.0 or absf(dy - 2.0) >= 11.0:
						px = accent_dim
				if absf(dx) <= 11.0 and absf(dy - 1.0) <= 3.5:
					px = accent
				if absf(dx) <= 2.0 and dy >= -22.0 and dy <= -11.0:
					px = accent_dim
				if dist_sq <= 14.0 and dy <= -18.0 and dy >= -26.0:
					px = accent
				if (dx + 0.0) * (dx + 0.0) + (dy + 22.0) * (dy + 22.0) <= 10.0:
					px = accent
			else:
				# Пилот: шлем FPV с ярким визором
				if dx * dx + (dy + 6.0) * (dy + 6.0) <= 169.0:
					px = Color(0.19, 0.20, 0.23, 1.0)
				if absf(dx) <= 9.5 and dy >= -10.5 and dy <= -3.5:
					px = accent
				if (dx / 21.0) * (dx / 21.0) + ((dy - 23.0) / 14.0) * ((dy - 23.0) / 14.0) <= 1.0 and y >= 40:
					px = Color(0.22, 0.24, 0.26, 1.0)
					if absf(dx) <= 12.0 and y <= 45:
						px = accent_dim
			img.set_pixel(x, y, px)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	if is_bot:
		_default_bot_tex = tex
	else:
		_default_player_tex = tex
	return tex


## Возвращает кэшированную 72x72 текстуру с 3px рамкой цвета команды для 3D Sprite3D.
static func get_framed_3d_texture(avatar_hash: String, border_color: Color, is_bot: bool = false) -> ImageTexture:
	var hex: String = border_color.to_html(false)
	var h_key: String = "__bot__" if is_bot else (avatar_hash if has_cached_hash(avatar_hash) else "__default__")
	var cache_key: String = "%s|%s|%d" % [h_key, hex, 1 if is_bot else 0]
	if _framed_3d_cache.has(cache_key):
		var cached: ImageTexture = _framed_3d_cache[cache_key] as ImageTexture
		if cached != null:
			return cached

	var base_tex: ImageTexture = get_texture_for_hash(avatar_hash, is_bot)
	var src_img: Image = base_tex.get_image() if base_tex != null else null
	if src_img == null or src_img.is_empty():
		src_img = get_default_texture(is_bot).get_image()
	else:
		src_img = src_img.duplicate() as Image
	if src_img.is_compressed():
		src_img.decompress()
	if src_img.get_format() != Image.FORMAT_RGBA8:
		src_img.convert(Image.FORMAT_RGBA8)
	if src_img.get_width() != NET_SIZE or src_img.get_height() != NET_SIZE:
		src_img.resize(NET_SIZE, NET_SIZE, Image.INTERPOLATE_LANCZOS)

	# Холст 72x72: 1px тёмная внешняя обводка + 3px рамка команды + 64x64 аватарка
	const OUT_SZ: int = 72
	const PAD: int = 4
	var canvas: Image = Image.create(OUT_SZ, OUT_SZ, false, Image.FORMAT_RGBA8)
	var outer_dark := Color(0.03, 0.04, 0.06, 0.96)
	var border_solid := Color(border_color.r, border_color.g, border_color.b, 1.0)
	canvas.fill(border_solid)
	for x: int in range(OUT_SZ):
		canvas.set_pixel(x, 0, outer_dark)
		canvas.set_pixel(x, OUT_SZ - 1, outer_dark)
	for y: int in range(OUT_SZ):
		canvas.set_pixel(0, y, outer_dark)
		canvas.set_pixel(OUT_SZ - 1, y, outer_dark)
	canvas.blit_rect(src_img, Rect2i(0, 0, NET_SIZE, NET_SIZE), Vector2i(PAD, PAD))

	var framed_tex: ImageTexture = ImageTexture.create_from_image(canvas)
	if _framed_cache_order.size() >= MAX_FRAMED_CACHE_ENTRIES:
		var old_k: String = _framed_cache_order.pop_front()
		_framed_3d_cache.erase(old_k)
	_framed_cache_order.append(cache_key)
	_framed_3d_cache[cache_key] = framed_tex
	return framed_tex


## Создаёт компактный UI-виджет аватарки с рамкой цвета команды.
static func build_avatar_widget(tex: Texture2D, size_px: int, border_color: Color) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(size_px, size_px)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.11, 1.0)
	sb.border_color = border_color
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", sb)

	var tr := TextureRect.new()
	tr.name = "AvatarTex"
	tr.texture = tex if tex != null else get_default_texture(false)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(tr)
	return frame


## Точечно обновляет текстуру (и при необходимости рамку) в виджете из build_avatar_widget().
static func update_avatar_widget(widget: PanelContainer, tex: Texture2D, update_border: bool = false, border_color: Color = Color.WHITE) -> void:
	if widget == null or not is_instance_valid(widget):
		return
	var tr: TextureRect = widget.get_node_or_null("AvatarTex") as TextureRect
	if tr != null:
		tr.texture = tex if tex != null else get_default_texture(false)
	if update_border:
		var sb: StyleBoxFlat = widget.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.border_color = border_color
