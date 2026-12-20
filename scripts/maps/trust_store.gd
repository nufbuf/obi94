class_name TrustStore extends RefCounted

const I18nScript = preload("res://scripts/core/i18n.gd")

## Локальная база «доверия при первом контакте» для карт и шаблонов/паков.
## Запоминает (Название + Ник автора) -> (ID автора + SHA-256 содержимого) и предупреждает о подмене.

const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")

const DEFAULT_PATH := "user://trusted_authors.json"

static var _cache: Dictionary = {}
static var _cache_path: String = ""

static func _load_db(store_path: String) -> Dictionary:
	if _cache_path == store_path and not _cache.is_empty():
		return _cache
	var empty := {"maps": {}, "parts": {}}
	if not FileAccess.file_exists(store_path):
		_cache = empty
		_cache_path = store_path
		return _cache
	var f := FileAccess.open(store_path, FileAccess.READ)
	if f == null:
		return empty
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return empty
	var d: Dictionary = parsed
	if not (d.get("maps") is Dictionary):
		d["maps"] = {}
	if not (d.get("parts") is Dictionary):
		d["parts"] = {}
	_cache = d
	_cache_path = store_path
	return _cache

static func _save_db(db: Dictionary, store_path: String) -> void:
	var f := FileAccess.open(store_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(db, "\t"))
	f.close()
	_cache = db
	_cache_path = store_path

static func clear_all(store_path: String = DEFAULT_PATH) -> void:
	_cache = {}
	_cache_path = ""
	if FileAccess.file_exists(store_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(store_path))

static func _make_key(item_name: String, creator_name: String) -> String:
	return item_name.strip_edges().to_lower() + "|" + creator_name.strip_edges().to_lower()

## Проверяет карту/пак по локальной базе и запоминает при первом контакте.
## Возвращает {"conflict": bool, "updated": bool, "first_seen": bool, "reason": String}.
static func check_and_remember(
	kind: String,
	item_name: String,
	creator_name: String,
	sig_status: String,
	author_id: String,
	content_sha: String,
	is_protected: bool = false,
	store_path: String = DEFAULT_PATH
) -> Dictionary:
	if sig_status == AuthorCrypto.SIG_INVALID:
		return {
			"conflict": true,
			"updated": false,
			"first_seen": false,
			"reason": I18nScript.t("WARNING: file signature is invalid — file was modified!")
		}
	var nm: String = item_name.strip_edges()
	if nm.is_empty() or content_sha.is_empty():
		return {"conflict": false, "updated": false, "first_seen": false, "reason": ""}

	var bucket: String = "parts" if kind == "part" else "maps"
	var db: Dictionary = _load_db(store_path)
	var tbl: Dictionary = db[bucket]
	var key: String = _make_key(nm, creator_name)
	var now: int = int(Time.get_unix_time_from_system())
	var verified_aid: String = author_id if sig_status == AuthorCrypto.SIG_VALID else ""

	if not tbl.has(key):
		tbl[key] = {
			"name": nm,
			"creator": creator_name.strip_edges(),
			"author_id": verified_aid,
			"content_sha": content_sha,
			"protected": is_protected,
			"seen_at": now,
		}
		_save_db(db, store_path)
		return {"conflict": false, "updated": false, "first_seen": true, "reason": ""}

	var prev: Dictionary = tbl[key] if tbl[key] is Dictionary else {}
	var prev_aid: String = str(prev.get("author_id", ""))
	var prev_sha: String = str(prev.get("content_sha", ""))

	# 1. Раньше файл был подписан автором, а сейчас подписи нет
	if not prev_aid.is_empty() and verified_aid.is_empty():
		return {
			"conflict": true,
			"updated": false,
			"first_seen": false,
			"reason": I18nScript.t("WARNING: this file was previously signed by author (ID: %s), now signature is missing!") % AuthorCrypto.format_code(prev_aid)
		}

	# 2. Название и автор совпадают, но ID ключа автора другой
	if not prev_aid.is_empty() and not verified_aid.is_empty() and verified_aid != prev_aid:
		return {
			"conflict": true,
			"updated": false,
			"first_seen": false,
			"reason": I18nScript.t("WARNING: name matches, but author ID changed (was %s, now %s)!") % [AuthorCrypto.format_code(prev_aid), AuthorCrypto.format_code(verified_aid)]
		}

	# 3. Содержимое изменилось
	if not prev_sha.is_empty() and content_sha != prev_sha:
		if not verified_aid.is_empty() and verified_aid == prev_aid:
			prev["content_sha"] = content_sha
			prev["seen_at"] = now
			tbl[key] = prev
			_save_db(db, store_path)
			return {
				"conflict": false,
				"updated": true,
				"first_seen": false,
				"reason": I18nScript.t("Updated version from the same author (code: %s)") % AuthorCrypto.format_code(content_sha, 4, 8)
			}
		return {
			"conflict": true,
			"updated": false,
			"first_seen": false,
			"reason": I18nScript.t("WARNING: a file with this name was seen before, but contents changed (code: %s → %s)!") % [AuthorCrypto.format_code(prev_sha, 4, 8), AuthorCrypto.format_code(content_sha, 4, 8)]
		}

	# Если раньше был без подписи, а теперь тот же автор (по содержимому) подписал — обновим запись
	if prev_aid.is_empty() and not verified_aid.is_empty() and content_sha == prev_sha:
		prev["author_id"] = verified_aid
		prev["protected"] = is_protected
		prev["seen_at"] = now
		tbl[key] = prev
		_save_db(db, store_path)

	return {"conflict": false, "updated": false, "first_seen": false, "reason": ""}
