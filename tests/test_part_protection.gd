extends SceneTree

# ==============================================================================
# test_part_protection.gd: Проверка защиты деталей и паков (Этап 3)
# ==============================================================================

const PartLibScript = preload("res://scripts/maps/part_lib.gd")
const PartStoreScript = preload("res://scripts/maps/part_store.gd")
const AuthorCryptoScript = preload("res://scripts/maps/author_crypto.gd")
const ObiContainerScript = preload("res://scripts/maps/obi_container.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING PART & PACK PROTECTION (STAGE 3)")
	print("=".repeat(50))

	var part_path := "user://test_prot_part.obipart"
	var pack_path := "user://test_prot_pack.obipack"
	var unprot_path := "user://test_unprot_pack.obipack"
	_cleanup(part_path)
	_cleanup(pack_path)
	_cleanup(unprot_path)

	var objs: Array = [{"type": "block", "pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.7, 0.7, 0.7]}]
	var part: Dictionary = PartLibScript.make_part("TestGate", "TestAuthor", objs, Vector3.ZERO)
	if part.is_empty():
		_fail("make_part returned empty")
		return
	var id: String = PartStoreScript.install(part)
	if id.is_empty():
		_fail("PartStore.install failed")
		return

	# 1. Экспорт детали с защитой по умолчанию
	if not PartStoreScript.export_part(id, part_path, {"name": "TestGate", "author": "TestAuthor"}):
		_fail("export_part failed")
		return
	var c_part: Dictionary = PartStoreScript.add_file(part_path)
	if not bool(c_part["ok"]):
		_fail("add_file(part) failed: " + str(c_part["err"]))
		return
	if str(c_part.get("sig_status", "")) != AuthorCryptoScript.SIG_VALID:
		_fail("Expected valid sig on exported part, got: " + str(c_part.get("sig_status", "")))
		return
	if str(c_part.get("author_id", "")) != AuthorCryptoScript.get_my_author_id():
		_fail("author_id mismatch on exported part")
		return
	print("✅ Test 1 PASS: Exported .obipart signed by default")

	# 2. Экспорт пака с защитой по умолчанию
	if not PartStoreScript.export_pack([part], pack_path, {"name": "TestPack", "author": "TestAuthor"}):
		_fail("export_pack failed")
		return
	var c_pack: Dictionary = PartStoreScript.add_file(pack_path)
	if not bool(c_pack["ok"]) or str(c_pack.get("sig_status", "")) != AuthorCryptoScript.SIG_VALID:
		_fail("Expected valid sig on exported pack")
		return
	print("✅ Test 2 PASS: Exported .obipack signed by default (code=" + AuthorCryptoScript.format_code(str(c_pack["content_sha"]), 4, 8) + ")")

	# 3. Экспорт пака с явно отключённой защитой
	if not PartStoreScript.export_pack([part], unprot_path, {"name": "OpenPack", "author": "TestAuthor", "protected": false}):
		_fail("export_pack unprotected failed")
		return
	var c_unprot: Dictionary = PartStoreScript.add_file(unprot_path)
	if not bool(c_unprot["ok"]) or str(c_unprot.get("sig_status", "")) != AuthorCryptoScript.SIG_UNSIGNED:
		_fail("Expected unsigned on unprotected pack")
		return
	print("✅ Test 3 PASS: Exported .obipack with protected=false is unsigned")

	# 4. Проверка, что подмена имени внутри пака с чужой подписью ловится
	var f := FileAccess.open(pack_path, FileAccess.READ)
	var bytes: PackedByteArray = f.get_buffer(f.get_length())
	f.close()
	var u: Dictionary = ObiContainerScript.unpack(bytes)
	var pl_tampered: Dictionary = (u["payload"] as Dictionary).duplicate(true)
	(pl_tampered["parts"] as Array)[0]["name"] = "StolenPack"
	var sha_tampered: String = ObiContainerScript.hash_bytes(var_to_bytes(pl_tampered))
	var v_tampered: Dictionary = ObiContainerScript.verify_meta("pack", sha_tampered, u["meta"])
	if str(v_tampered["sig_status"]) != AuthorCryptoScript.SIG_INVALID:
		_fail("Tampered pack name was not detected")
		return
	print("✅ Test 4 PASS: Tampered pack name detected as invalid")

	PartStoreScript.remove(id)
	_cleanup(part_path)
	_cleanup(pack_path)
	_cleanup(unprot_path)
	print("\n🎉 ALL PART & PACK PROTECTION TESTS PASSED")
	quit(0)

func _cleanup(user_path: String) -> void:
	if FileAccess.file_exists(user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(user_path))
