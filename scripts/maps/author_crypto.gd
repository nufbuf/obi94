class_name AuthorCrypto extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

## Управление личной парой ключей автора (RSA-2048) и цифровой подписью SHA-256.

const DEFAULT_PRIV_PATH := "user://author_private.key"
const RSA_BITS := 2048
const AUTHOR_ID_LEN := 12

const SIG_UNSIGNED := "unsigned"
const SIG_VALID := "valid"
const SIG_INVALID := "invalid"

static var _cached_key: CryptoKey = null
static var _cached_path: String = ""

## Возвращает приватный ключ автора из файла, или создаёт новый (если его ещё нет).
static func get_or_create_key(priv_path: String = DEFAULT_PRIV_PATH) -> CryptoKey:
	if _cached_key != null and _cached_path == priv_path:
		return _cached_key
	var key := CryptoKey.new()
	if FileAccess.file_exists(priv_path):
		var err: Error = key.load(priv_path, false)
		if err == OK:
			_cached_key = key
			_cached_path = priv_path
			return key
		push_warning("[AuthorCrypto] Failed to load key (%s), generating a new one" % error_string(err))
	var crypto := Crypto.new()
	key = crypto.generate_rsa(RSA_BITS)
	if key == null:
		push_error("[AuthorCrypto] Failed to generate RSA key")
		return null
	var dir_path: String = priv_path.get_base_dir()
	if dir_path != "" and dir_path != "user://" and dir_path != "res://":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var save_err: Error = key.save(priv_path, false)
	if save_err != OK:
		push_warning("[AuthorCrypto] Failed to save key to %s: %s" % [priv_path, error_string(save_err)])
	_cached_key = key
	_cached_path = priv_path
	return key

## Сбрасывает кэш ключа (полезно в тестах).
static func clear_cache() -> void:
	_cached_key = null
	_cached_path = ""

## Извлекает публичный PEM из ключа (приватного или публичного).
static func export_public_pem(key: CryptoKey) -> String:
	if key == null:
		return ""
	return key.save_to_string(true)

## Загружает публичный ключ из PEM-строки.
static func import_public_pem(pub_pem: String) -> CryptoKey:
	if pub_pem.strip_edges().is_empty():
		return null
	var pub := CryptoKey.new()
	var err: Error = pub.load_from_string(pub_pem, true)
	if err != OK:
		return null
	return pub

## Возвращает короткий стабильный ID автора (12 hex-символов SHA-256 от публичного PEM).
static func author_id_from_pub(pub_pem: String) -> String:
	var norm: String = pub_pem.strip_edges()
	if norm.is_empty():
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(norm.to_utf8_buffer())
	return ctx.finish().hex_encode().substr(0, AUTHOR_ID_LEN).to_upper()

## Возвращает короткий ID текущего игрока (создаёт ключ при первом обращении).
static func get_my_author_id(priv_path: String = DEFAULT_PRIV_PATH) -> String:
	var key: CryptoKey = get_or_create_key(priv_path)
	if key == null:
		return ""
	return author_id_from_pub(export_public_pem(key))

## Форматирует длинный hex-код в читаемый вид, например A3F9-8C12.
static func format_code(hex_str: String, group_len: int = 4, max_chars: int = 12) -> String:
	var clean: String = hex_str.strip_edges().to_upper()
	if clean == "OBI-FPV":
		return "OBI-FPV"
	clean = clean.replace("-", "")
	if max_chars > 0 and clean.length() > max_chars:
		clean = clean.substr(0, max_chars)
	if clean.is_empty() or group_len <= 0:
		return clean
	var parts: PackedStringArray = []
	var i: int = 0
	while i < clean.length():
		parts.append(clean.substr(i, group_len))
		i += group_len
	return "-".join(parts)

## Вычисляет 32-байтный SHA-256 дайджест для подписи связки (тип контейнера + хэш содержимого).
static func _make_sign_digest(kind: String, content_sha: String) -> PackedByteArray:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((kind + ":" + content_sha).to_utf8_buffer())
	return ctx.finish()

## Подписывает связку (kind, content_sha) приватным ключом и возвращает base64-подпись.
static func sign_content(kind: String, content_sha: String, priv_key: CryptoKey) -> String:
	if priv_key == null or content_sha.is_empty() or kind.is_empty():
		return ""
	var digest: PackedByteArray = _make_sign_digest(kind, content_sha)
	var crypto := Crypto.new()
	var sig: PackedByteArray = crypto.sign(HashingContext.HASH_SHA256, digest, priv_key)
	if sig.is_empty():
		return ""
	return Marshalls.raw_to_base64(sig)

## Проверяет base64-подпись для (kind, content_sha) с помощью публичного PEM.
static func verify_content(kind: String, content_sha: String, sig_b64: String, pub_pem: String) -> bool:
	if kind.is_empty() or content_sha.is_empty() or sig_b64.is_empty() or pub_pem.is_empty():
		return false
	var pub: CryptoKey = import_public_pem(pub_pem)
	if pub == null:
		return false
	var sig: PackedByteArray = Marshalls.base64_to_raw(sig_b64)
	if sig.is_empty():
		return false
	var digest: PackedByteArray = _make_sign_digest(kind, content_sha)
	var crypto := Crypto.new()
	return crypto.verify(HashingContext.HASH_SHA256, digest, sig, pub)

## Экспортирует личный приватный ключ в выбранный файл (для резервной копии на другой ПК).
static func export_key_file(dst_path: String, priv_path: String = DEFAULT_PRIV_PATH) -> bool:
	var key: CryptoKey = get_or_create_key(priv_path)
	if key == null or dst_path.strip_edges().is_empty():
		return false
	return key.save(dst_path, false) == OK

## Импортирует приватный ключ из резервной копии, проверяя, что он рабочий.
static func import_key_file(src_path: String, priv_path: String = DEFAULT_PRIV_PATH) -> Dictionary:
	if src_path.strip_edges().is_empty() or not FileAccess.file_exists(src_path):
		return {"ok": false, "err": I18nScript.t("Key file not found"), "author_id": ""}
	var test_key := CryptoKey.new()
	if test_key.load(src_path, false) != OK:
		return {"ok": false, "err": I18nScript.t("File is corrupted or not a key"), "author_id": ""}
	var test_sig: String = sign_content("check", "00", test_key)
	if test_sig.is_empty():
		return {"ok": false, "err": I18nScript.t("This is not an author private key"), "author_id": ""}
	if test_key.save(priv_path, false) != OK:
		return {"ok": false, "err": I18nScript.t("Failed to save key to game profile"), "author_id": ""}
	clear_cache()
	_cached_key = test_key
	_cached_path = priv_path
	return {"ok": true, "err": "", "author_id": author_id_from_pub(export_public_pem(test_key))}
